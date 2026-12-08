--!strict
-- AsesinoManager: las mecánicas propias del Asesino, sobre el motor compartido.
--
-- No es un motor aparte. El daño, las recargas, el maná, el estado, el sigilo y
-- la velocidad son de CombatManager; acá está solo lo que es del Asesino:
--
--   * el sigilo básico (acción de clase, no habilidad del catálogo);
--   * los puntos de combo, atados a un objetivo;
--   * el multiplicador de apertura del primer golpe desde el sigilo;
--   * las mecánicas especiales de sus habilidades (Paso Sombra, el
--     finalizador de combos...);
--   * la daga inicial, para que nadie quede sin poder usar sus habilidades.
--
-- El catálogo, el balance y el estado de cada habilidad: AsesinoConfig y
-- docs/asesino.md.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local AsesinoConfig = require(ReplicatedStorage.Configs.AsesinoConfig)
local ItemCatalog = require(ReplicatedStorage.Configs.ItemCatalog)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local Geometria = require(ReplicatedStorage.Modules.Geometria)
local Combos = require(ReplicatedStorage.Modules.Combos)
local DataManager = require(script.Parent.Parent.DataManager)
local AntiCheat = require(script.Parent.Parent.AntiCheat)
local CombatManager = require(script.Parent.CombatManager)
local AccionesClase = require(script.Parent.AccionesClase)
local ZonasCombate = require(script.Parent.ZonasCombate)
local CerradurasManager = require(script.Parent.Parent.Mecanismos.CerradurasManager)
local TrampasManager = require(script.Parent.Parent.Mecanismos.TrampasManager)

type Combatiente = CombatManager.Combatiente
type Habilidad = ClassConfig.Habilidad

local B = AsesinoConfig.Balance

local AsesinoManager = {}

local combos: { [Player]: Combos.Estado } = {}
local salidaSigilo: { [Player]: number } = {} -- cuándo salió del sigilo por última vez
local agotadoHasta: { [Player]: number } = {} -- Postura Evasiva: hasta cuándo no se puede repetir
local iniciado = false

local function ahora(): number
	return CombatManager.Ahora()
end

local function avisar(player: Player, texto: string, tipo: string?)
	NetworkBridge.Server.FireClient("Notificacion", player, texto, tipo or "Error")
end

local function esAsesino(player: Player?): boolean
	if not player then
		return false
	end
	local datos = DataManager.GetData(player)
	return datos ~= nil and datos.Clase == "Asesino"
end

------------------------------------------------------------------------
-- Puntos de combo
------------------------------------------------------------------------

local function estadoCombos(player: Player): Combos.Estado
	local e = combos[player]
	if not e then
		e = Combos.Nuevo()
		combos[player] = e
	end
	return e
end

-- Los atributos son solo para que la interfaz los muestre: el servidor no los
-- lee nunca. Los puntos de verdad están en `combos`.
local function sincronizarCombos(player: Player)
	local e = combos[player]
	local puntos = if e then e.Puntos else 0
	player:SetAttribute("Combos", puntos)
	player:SetAttribute("CombosHasta", if e and puntos > 0 then e.Ultimo + B.Combos.Expiracion else nil)
	local objetivo = if e and puntos > 0 then e.Objetivo else nil
	player:SetAttribute("CombosObjetivo", if objetivo then (objetivo :: Combatiente).Modelo.Name else nil)
end

local function descartarCombos(player: Player)
	local e = combos[player]
	if e and e.Puntos > 0 then
		Combos.Descartar(e)
		sincronizarCombos(player)
	end
end

-- Antes de calcular un golpe del Asesino: la apertura desde el sigilo y el
-- finalizador. No consume nada: consumir es al confirmar que pegó, más abajo.
local function modificarGolpe(fuente: Combatiente, objetivo: Combatiente, hab: Habilidad?): (number, boolean)
	local player = fuente.Player
	if not player or not esAsesino(player) then
		return 1, false
	end
	local consume = if hab then hab.ConsumeCombo else nil
	local e = combos[player]
	local n = if consume and e then Combos.Vigentes(e, objetivo, ahora(), B.Combos.Expiracion) else 0
	return Combos.Multiplicador(
		fuente.AtaqueDesdeSigilo == true,
		B.Sigilo.MultiplicadorApertura,
		n,
		if consume then consume.PorPunto else nil
	)
end

-- Después de un golpe: ganar o consumir combos, solo si pegó y sobre el
-- objetivo principal (en un área no se gana uno por cada alcanzado).
--
-- Invariante: este manejador no cede el hilo. Signal lo corre con task.spawn,
-- que lo ejecuta en el acto hasta que cede; sin ceder, termina antes de que el
-- golpe vuelva, así que dos finalizadores no pueden ver los mismos puntos.
local function alResolverGolpe(
	fuente: Combatiente,
	objetivo: Combatiente,
	hab: Habilidad?,
	r: CombatManager.ResultadoGolpe
)
	local player = fuente.Player
	if not player or not hab or not r.Impacto or not r.Principal or not esAsesino(player) then
		return
	end
	local e = estadoCombos(player)
	local t = ahora()
	if hab.ConsumeCombo then
		Combos.Consumir(e, objetivo, t, B.Combos.Expiracion)
		sincronizarCombos(player)
	elseif hab.GeneraCombo then
		local n = hab.GeneraCombo + (if r.Espalda then hab.ComboEspalda or 0 else 0)
		Combos.Sumar(e, objetivo, n, t, B.Combos.Maximo, B.Combos.Expiracion)
		sincronizarCombos(player)
	end
end

------------------------------------------------------------------------
-- Sigilo básico
------------------------------------------------------------------------

-- La acción de clase. Ver docs/asesino.md, sección 5.
local function alternarSigilo(player: Player)
	local c = CombatManager.DeJugador(player)
	if not c or not CombatManager.EstaVivo(c) then
		return
	end
	-- La misma tecla lo apaga.
	if c.SigiloModo == "Basico" and CombatManager.EsInvisible(c) then
		CombatManager.Revelar(c, "Voluntad")
		return
	end
	if CombatManager.EsInvisible(c) then
		avisar(player, "Ya estás oculto.")
		return
	end
	if not CombatManager.PuedeActuar(c) or c.Estado == "Casting" then
		avisar(player, "No podés ocultarte ahora.")
		return
	end
	local t = ahora()
	-- Fuera de combate: es la diferencia de fondo con Vanish, que se usa en
	-- medio de la pelea. Mismo umbral que la regeneración.
	if t - c.UltimoCombate < ClassConfig.SegundosParaFueraDeCombate then
		avisar(player, "Solo podés ocultarte fuera de combate. Para desaparecer peleando está Vanish.")
		return
	end
	local espera = (salidaSigilo[player] or 0) + B.Sigilo.EsperaReentrada - t
	if espera > 0 then
		avisar(player, `Esperá {math.ceil(espera)} s para volver a ocultarte.`)
		return
	end
	CombatManager.EntrarSigilo(c, B.Sigilo.DuracionMaxima, {
		Modo = "Basico",
		RompeConDanio = B.Sigilo.RompeAlRecibirDanio,
		FactorVelocidad = B.Sigilo.FactorVelocidad,
	})
	avisar(player, "Estás en las sombras.", "Info")
end

------------------------------------------------------------------------
-- Paso Sombra: aparecer detrás del objetivo, en un lugar seguro
------------------------------------------------------------------------

local paramsEscena = RaycastParams.new()
paramsEscena.FilterType = Enum.RaycastFilterType.Exclude
paramsEscena.RespectCanCollide = true
local paramsCaja = OverlapParams.new()
paramsCaja.FilterType = Enum.RaycastFilterType.Exclude
paramsCaja.RespectCanCollide = true

-- El primer punto seguro detrás del objetivo: sin pared en el medio, con
-- suelo debajo y sin nada ocupando el lugar del cuerpo. Si no hay ninguno, nil
-- (y la habilidad no se lanza ni cobra).
local function lugarDetras(c: Combatiente, objetivo: Combatiente): CFrame?
	local pos = objetivo.Raiz.Position
	local excluir: { Instance } = { c.Modelo, objetivo.Modelo }
	paramsEscena.FilterDescendantsInstances = excluir
	paramsCaja.FilterDescendantsInstances = excluir
	for _, punto in Geometria.PuntosDetras(pos, objetivo.Raiz.CFrame.LookVector, B.PasoSombra.Distancia) do
		-- Ni paredes ni puertas cerradas entre el objetivo y el destino.
		if Workspace:Raycast(pos, punto - pos, paramsEscena) then
			continue
		end
		local suelo = Workspace:Raycast(punto + Vector3.new(0, 4, 0), Vector3.new(0, -12, 0), paramsEscena)
		if not suelo then
			continue
		end
		local centro = suelo.Position + Vector3.new(0, 3, 0)
		if #Workspace:GetPartBoundsInBox(CFrame.new(centro), Vector3.new(2, 4.5, 2), paramsCaja) > 0 then
			continue
		end
		return CFrame.lookAt(centro, Vector3.new(pos.X, centro.Y, pos.Z))
	end
	return nil
end

------------------------------------------------------------------------
-- Daga inicial
------------------------------------------------------------------------

local function esDaga(itemId: string): boolean
	local def = ItemCatalog[itemId]
	return def ~= nil and def.TipoArma ~= nil and table.find(AsesinoConfig.Dagas, def.TipoArma) ~= nil
end

local function tieneDaga(player: Player): boolean
	local datos = DataManager.GetData(player)
	if not datos then
		return true -- sin datos no se regala nada
	end
	local arma = datos.Equipamiento.ArmaPrincipal
	if arma and esDaga(arma.ItemId) then
		return true
	end
	for _, item in datos.Inventario.Slots do
		if esDaga(item.ItemId) then
			return true
		end
	end
	return false
end

-- A todo Asesino que no tenga ninguna daga: una de hierro, y equipada si la
-- mano principal está vacía. Idempotente: mira si ya tiene una antes de dar.
local function darDagaInicial(player: Player)
	if not esAsesino(player) or tieneDaga(player) then
		return
	end
	local ok = DataManager.AddItem(player, "DagaHierro", 1)
	if not ok then
		return
	end
	local datos = DataManager.GetData(player)
	if datos and datos.Equipamiento.ArmaPrincipal == nil then
		for _, item in datos.Inventario.Slots do
			if item.ItemId == "DagaHierro" then
				DataManager.EquiparItem(player, item.Uid)
				break
			end
		end
		avisar(player, "Te dimos una Daga de Hierro y te la equipamos: el Asesino pelea con dagas.", "Oro")
	else
		avisar(player, "Te dimos una Daga de Hierro: equipala para usar las habilidades del Asesino.", "Oro")
	end
end

------------------------------------------------------------------------
-- Mecánicas especiales de las habilidades
------------------------------------------------------------------------

-- Duración del bono de una habilidad (Postura Evasiva): se lee del efecto, no
-- se repite el número.
local function duracionBono(hab: Habilidad): number
	for _, e in hab.Efectos do
		if e.Tipo == "Bono" then
			return e.Duracion
		end
	end
	return 0
end

local function registrarEspeciales()
	local R = CombatManager.RegistrarEspecial

	R("PasoSombra", {
		Puede = function(c, _hab, objetivo): string?
			if not objetivo then
				return "Necesitás un objetivo."
			end
			if not lugarDetras(c, objetivo) then
				return "No hay un lugar seguro detrás del objetivo."
			end
			return nil
		end,
		Hacer = function(c, _hab, objetivo)
			local player = c.Player
			if not player or not objetivo then
				return
			end
			local destino = lugarDetras(c, objetivo)
			if destino then
				-- Mover a un jugador pasa siempre por el anti-cheat: si no, el
				-- salto se ve como teletransporte ilegal.
				AntiCheat.Mover(player, destino, 1)
			end
		end,
	})

	R("PuntosVitales", {
		Puede = function(c, _hab, objetivo): string?
			local player = c.Player
			local e = if player then combos[player] else nil
			if not objetivo or not e or Combos.Vigentes(e, objetivo, ahora(), B.Combos.Expiracion) == 0 then
				return "No tenés puntos de combo sobre ese objetivo."
			end
			return nil
		end,
		-- El daño, el multiplicador por punto y el consumo los hacen el motor
		-- y los ganchos de arriba: acá no hay nada más que hacer.
		Hacer = function(_c, _hab, _objetivo) end,
	})

	-- Postura Evasiva: el bono de esquiva es un efecto normal del motor; lo
	-- propio es el agotamiento. Termina la postura (4 s) y quedan 6 s más sin
	-- poder repetirla, aunque la recarga de 3 s ya haya pasado.
	R("PosturaEvasiva", {
		Puede = function(c, _hab, _objetivo): string?
			local player = c.Player
			local hasta = if player then agotadoHasta[player] else nil
			if hasta and hasta > ahora() then
				return `Estás agotado: {math.ceil(hasta - ahora())} s.`
			end
			return nil
		end,
		Hacer = function(c, hab, _objetivo)
			local player = c.Player
			if player then
				agotadoHasta[player] = ahora() + duracionBono(hab) + B.PosturaEvasiva.Agotamiento
			end
		end,
	})

	-- Toxina Paralizante: solo enemigos menores. Se rechaza antes de lanzar,
	-- así que contra un jefe o un élite no cobra ni gasta la recarga de 120 s.
	R("ToxinaParalizante", {
		Puede = function(_c, _hab, objetivo): string?
			if objetivo and (objetivo.ReduccionAturdir < 1 or objetivo.Modelo:GetAttribute("Elite") == true) then
				return "Los jefes y los élites resisten la toxina."
			end
			return nil
		end,
		Hacer = function(_c, _hab, _objetivo) end,
	})

	-- UNLOCK: cobro diferido. `Puede` comprueba que haya una cerradura que
	-- forzar (si no, ni empieza); `Hacer` la reserva y le pide el minijuego.
	-- Maná y recarga se cobran al confirmar la apertura (CerradurasManager).
	R("Desbloqueo", {
		Puede = function(c, _hab, _objetivo): string?
			local player = c.Player
			return if player then CerradurasManager.MotivoNoForzar(player, "Ganzua") else "Solo jugadores."
		end,
		Hacer = function(c, _hab, _objetivo)
			CerradurasManager.Forzar(c)
		end,
	})

	-- Cripto-Análisis: abre al instante lo épico y lo legendario, con el mismo
	-- registro y las mismas autorizaciones que UNLOCK. Cobra como siempre.
	R("Cripto", {
		Puede = function(c, _hab, _objetivo): string?
			local player = c.Player
			return if player then CerradurasManager.MotivoNoForzar(player, "Cripto") else "Solo jugadores."
		end,
		Hacer = function(c, _hab, _objetivo)
			CerradurasManager.Descifrar(c)
		end,
	})

	-- UNTRAP: detecta y abre la ventana para desarmar (acción "Desarmar").
	R("Desarme", {
		Hacer = function(c, _hab, _objetivo)
			TrampasManager.Detectar(c)
		end,
	})

	-- Pozo de Ácido: una zona del motor compartido de zonas. En cada pulso,
	-- los enemigos adentro renuevan un -30 % de defensa que dura apenas más
	-- que el intervalo: al salir, lo pierden enseguida.
	R("PozoAcido", {
		Hacer = function(c, hab, objetivo)
			local Z = B.Zonas
			local base = if objetivo then objetivo.Raiz.Position else c.Raiz.Position
			local excluir: { Instance } = { c.Modelo }
			if objetivo then
				table.insert(excluir, objetivo.Modelo)
			end
			local debilitar: ClassConfig.Efecto = {
				Tipo = "Aura",
				Stat = "Defensa",
				Porcentaje = Z.PozoDefensa,
				Duracion = Z.PozoIntervalo + 0.25,
			}
			ZonasCombate.Crear({
				Duenio = c,
				Centro = ZonasCombate.AlSuelo(base, excluir),
				Radio = Z.PozoRadio,
				Duracion = Z.PozoDuracion,
				Intervalo = Z.PozoIntervalo,
				Nombre = "PozoAcido",
				Color = Color3.fromRGB(120, 220, 60),
				AlPulso = function(enemigos)
					for _, e in enemigos do
						CombatManager.AplicarEfecto(c, e, debilitar, hab.Id)
					end
				end,
			})
		end,
	})
end

------------------------------------------------------------------------
-- Inicio
------------------------------------------------------------------------

function AsesinoManager.Init()
	assert(not iniciado, "AsesinoManager.Init() se llamó dos veces")
	iniciado = true

	registrarEspeciales()
	CombatManager.RegistrarModificadorGolpe(modificarGolpe)
	CombatManager.GolpeResuelto:Connect(alResolverGolpe)
	AccionesClase.Registrar("Asesino", "Sigilo", alternarSigilo)
	AccionesClase.Registrar("Asesino", "Desarmar", TrampasManager.Desarmar)

	CombatManager.SigiloTerminado:Connect(function(c: Combatiente, _motivo: string)
		local player = c.Player
		if player then
			salidaSigilo[player] = ahora()
		end
	end)

	-- Los combos no sobreviven al objetivo, ni a la muerte del Asesino.
	CombatManager.Murio:Connect(function(c: Combatiente, _asesino: Combatiente?)
		local muerto = c.Player
		if muerto then
			descartarCombos(muerto)
		end
		for player, e in combos do
			if e.Objetivo == c then
				Combos.Descartar(e)
				sincronizarCombos(player)
			end
		end
	end)

	CombatManager.JugadorListo:Connect(function(player: Player, _c: Combatiente)
		darDagaInicial(player)
		descartarCombos(player)
	end)
	DataManager.DatosCambiados:Connect(function(player: Player, seccion: string)
		if seccion == "Clase" then
			descartarCombos(player)
			darDagaInicial(player)
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		combos[player] = nil
		salidaSigilo[player] = nil
		agotadoHasta[player] = nil
	end)
end

return AsesinoManager
