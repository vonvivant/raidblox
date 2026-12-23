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
local EfectosCombate = require(ReplicatedStorage.Modules.EfectosCombate)
local DataManager = require(script.Parent.Parent.DataManager)
local AntiCheat = require(script.Parent.Parent.AntiCheat)
local CombatManager = require(script.Parent.CombatManager)
local AccionesClase = require(script.Parent.AccionesClase)
local ZonasCombate = require(script.Parent.ZonasCombate)
local CerradurasManager = require(script.Parent.Parent.Mecanismos.CerradurasManager)
local TrampasManager = require(script.Parent.Parent.Mecanismos.TrampasManager)
local DesafiosGanzua = require(script.Parent.Parent.Mecanismos.DesafiosGanzua)
local GrupoManager = require(script.Parent.Parent.GrupoManager)

type Combatiente = CombatManager.Combatiente
type Habilidad = ClassConfig.Habilidad

local B = AsesinoConfig.Balance

local AsesinoManager = {}

local combos: { [Player]: Combos.Estado } = {}
local salidaSigilo: { [Player]: number } = {} -- cuándo salió del sigilo por última vez
local agotadoHasta: { [Player]: number } = {} -- Postura Evasiva: hasta cuándo no se puede repetir
-- Hito 5, por combatiente (uno nuevo en cada reaparición: nada pasa de una
-- vida a otra salvo las recargas, que guarda el motor).
local sifonHasta: { [Combatiente]: number } = {}
local legado: { [Combatiente]: EfectosCombate.Proteccion } = {}
local senuelos: { [Combatiente]: { Combatiente } } = {} -- dueño → señuelos vivos
local carpetaSenuelos: Folder? = nil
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
	-- Sifón de Vida: 50 % del daño REAL de los ataques básicos. Un golpe
	-- fallado, absorbido o parado trae Danio 0; los venenos y el daño devuelto
	-- no pasan por acá (no son golpes resueltos de una habilidad).
	if hab and hab.AtaqueBasico and r.Impacto and r.Danio > 0 and (sifonHasta[fuente] or 0) > ahora() then
		local h = fuente.Humanoid
		local cura = EfectosCombate.CuraSifon(r.Danio, B.Sifon.Fraccion, h.Health, h.MaxHealth)
		if cura >= 1 then
			CombatManager.Curar(fuente, fuente, cura)
		end
	end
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

------------------------------------------------------------------------
-- Hito 5: piezas de las habilidades de Categorías III y IV
------------------------------------------------------------------------

-- Para la interfaz: hasta cuándo dura algo (atributo del jugador). El
-- servidor no lo lee nunca.
local function publicarHasta(c: Combatiente, atributo: string, hasta: number?)
	local player = c.Player
	if player then
		player:SetAttribute(atributo, hasta)
	end
end

-- Asesinato en Cadena. Corre en su propio hilo (hay pausas entre saltos), y
-- por eso cada salto vuelve a validar todo: que el Asesino siga vivo y
-- pudiendo actuar, que el objetivo siga vivo y en su instancia, que haya un
-- lugar seguro detrás, que no haya paredes ni puertas cerradas en el camino
-- y que no se aleje del punto de partida más de lo que permite la cadena.
-- Cada enemigo recibe un solo golpe.
local function cadena(c: Combatiente, hab: Habilidad, primero: Combatiente)
	local player = c.Player
	if not player then
		return
	end
	local C = B.Cadena
	local origen = c.Raiz.Position
	local tope = C.Objetivos * C.Alcance + B.PasoSombra.Distancia
	-- Recorrido: el primero y, desde él, el más cercano no golpeado.
	local porId: { [string]: Combatiente } = {}
	local candidatos: { EfectosCombate.Candidato } = {}
	for i, e in CombatManager.EnemigosEnRadio(c, origen, tope) do
		local id = tostring(i)
		porId[id] = e
		table.insert(candidatos, {
			Id = id,
			Posicion = e.Raiz.Position,
			Valido = CombatManager.MismaInstancia(c, e),
		})
		if e == primero then
			porId["primero"] = e
			candidatos[#candidatos].Id = "primero"
		end
	end
	local camino = EfectosCombate.RecorridoCadena(candidatos, "primero", C.Objetivos, C.Alcance)
	local golpe: ClassConfig.Efecto = {
		Tipo = "Danio",
		Escuela = "Fisico",
		Base = C.Danio.Base,
		Escala = "Ataque",
		Factor = C.Danio.Factor,
	}
	local golpeados: { [Combatiente]: boolean } = {}
	for n, id in camino do
		local o = porId[id]
		if not o or golpeados[o] then
			continue
		end
		if not CombatManager.EstaVivo(c) or not CombatManager.PuedeActuar(c) then
			break -- lo aturdieron o murió a mitad de la cadena
		end
		if not CombatManager.EstaVivo(o) or not CombatManager.MismaInstancia(c, o) then
			continue
		end
		local destino = lugarDetras(c, o)
		if not destino then
			continue
		end
		local desde = c.Raiz.Position
		local hacia = (destino :: CFrame).Position
		if (hacia - origen).Magnitude > tope or (hacia - desde).Magnitude > C.Alcance + B.PasoSombra.Distancia + 2 then
			continue
		end
		-- Ni paredes ni puertas cerradas entre donde está y adonde va: una
		-- puerta de mazmorra bloquea hasta que se abre (CanCollide).
		local excluir: { Instance } = { c.Modelo, o.Modelo }
		paramsEscena.FilterDescendantsInstances = excluir
		if Workspace:Raycast(desde, hacia - desde, paramsEscena) then
			continue
		end
		-- Gracia anclada: en la ventana del salto, el cliente no puede aparecer
		-- en otro lado (cada salto de la cadena reemplaza el ancla anterior).
		AntiCheat.MoverAnclado(player, destino :: CFrame, 1)
		golpeados[o] = true
		CombatManager.AplicarEfecto(c, o, golpe, hab.Id)
		if n < #camino then
			task.wait(C.Pausa)
		end
	end
end

------------------------------------------------------------------------
-- Señuelos (Sombra Persistente)
------------------------------------------------------------------------

local function quitarSenuelo(duenio: Combatiente, s: Combatiente)
	local lista = senuelos[duenio]
	if lista then
		local i = table.find(lista, s)
		if i then
			table.remove(lista, i)
		end
		if #lista == 0 then
			senuelos[duenio] = nil
		end
	end
	CombatManager.QuitarSenuelo(s)
end

local function quitarSenuelos(duenio: Combatiente)
	local lista = senuelos[duenio]
	if not lista then
		return
	end
	for _, s in table.clone(lista) do
		quitarSenuelo(duenio, s)
	end
end

local function carpetaTemporal(): Folder
	local c = carpetaSenuelos
	if c and c.Parent then
		return c
	end
	local nueva = Instance.new("Folder")
	nueva.Name = "SombrasAsesino"
	nueva:SetAttribute("Temporal", true) -- creada por el software, no es del mapa
	nueva.Parent = Workspace
	carpetaSenuelos = nueva
	return nueva
end

-- El modelo es simple y propio (no un clon del personaje: un clon arrastra
-- scripts). Anclado: no camina, solo está y aguanta.
local function modeloSenuelo(c: Combatiente): Model
	local m = Instance.new("Model")
	m.Name = "SombraPersistente"
	local raiz = Instance.new("Part")
	raiz.Name = "HumanoidRootPart"
	raiz.Size = Vector3.new(2, 2, 1)
	raiz.Transparency = 1
	raiz.Anchored = true
	raiz.CanCollide = false
	raiz.CFrame = c.Raiz.CFrame
	raiz.Parent = m
	local torso = Instance.new("Part")
	torso.Name = "Torso"
	torso.Size = Vector3.new(2, 3, 1)
	torso.Color = Color3.fromRGB(25, 15, 40)
	torso.Material = Enum.Material.Neon
	torso.Transparency = 0.35
	torso.Anchored = true
	torso.CanCollide = false
	torso.CFrame = c.Raiz.CFrame
	torso.Parent = m
	local cabeza = Instance.new("Part")
	cabeza.Name = "Head"
	cabeza.Size = Vector3.new(1.2, 1.2, 1.2)
	cabeza.Color = torso.Color
	cabeza.Material = Enum.Material.Neon
	cabeza.Transparency = 0.35
	cabeza.Anchored = true
	cabeza.CanCollide = false
	cabeza.CFrame = c.Raiz.CFrame * CFrame.new(0, 2.1, 0)
	cabeza.Parent = m
	local h = Instance.new("Humanoid")
	h.RequiresNeck = false
	h.BreakJointsOnDeath = false
	h.Parent = m
	m.PrimaryPart = raiz
	m:SetAttribute("Senuelo", true)
	return m
end

local function crearSenuelo(c: Combatiente, hab: Habilidad)
	local S = B.SombraPersistente
	local modelo = modeloSenuelo(c)
	modelo.Parent = carpetaTemporal()
	local s = CombatManager.RegistrarSenuelo(c, modelo, c.Humanoid.MaxHealth * S.Vida)
	if not s then
		modelo:Destroy()
		return
	end
	local senuelo = s :: Combatiente
	local lista = senuelos[c] or {}
	senuelos[c] = lista
	table.insert(lista, senuelo)
	-- Provoca a los monstruos cercanos de su instancia. Los Raid Bosses con
	-- TrueSight no caen en la ilusión.
	local provocar: ClassConfig.Efecto = { Tipo = "Provocar", Duracion = S.Duracion }
	for _, e in CombatManager.EnemigosEnRadio(c, c.Raiz.Position, S.Radio) do
		if e.Player == nil and CombatManager.MismaInstancia(c, e) then
			if not (S.IgnoranTrueSight and e.Modelo:GetAttribute("TrueSight") == true) then
				CombatManager.AplicarEfecto(senuelo, e, provocar, hab.Id)
			end
		end
	end
	-- Siempre se va: a los 5 s, o antes si lo matan o si su dueño muere,
	-- cambia de clase o se desconecta (ver Init).
	task.delay(S.Duracion, function()
		quitarSenuelo(c, senuelo)
	end)
end

------------------------------------------------------------------------
-- Festín de los Mil Venenos
------------------------------------------------------------------------

-- ¿Es de esta fuente un veneno que el Festín puede detonar? Por defecto solo
-- los propios; con la política "Grupo", también los del grupo del Asesino.
local victimasFestin: (Combatiente) -> { Combatiente }
local festin: (Combatiente) -> ()

local function venenoDetonable(c: Combatiente, fuente: Combatiente): boolean
	local pa, pb = c.Player, fuente.Player
	local mismoGrupo = pa ~= nil and pb ~= nil and pa ~= pb and GrupoManager.MismoGrupo(pa, pb)
	return EfectosCombate.VenenoDetonable(B.Festin.Politica, fuente == c, mismoGrupo)
end

-- Enemigos cerca, de la misma instancia, con algún veneno detonable.
victimasFestin = function(c: Combatiente): { Combatiente }
	local lista: { Combatiente } = {}
	for _, e in CombatManager.EnemigosEnRadio(c, c.Raiz.Position, B.Festin.RadioSinMazmorra) do
		if not CombatManager.MismaInstancia(c, e) then
			continue
		end
		for _, p in e.Periodicos do
			local f = p.Fuente
			if p.Veneno and f and venenoDetonable(c, f) then
				table.insert(lista, e)
				break
			end
		end
	end
	return lista
end

-- Primero se sacan TODOS los venenos detonables de todas las víctimas (en
-- un solo paso, sin ceder el hilo) y después se aplica el daño. Así el
-- consumo y el daño son coherentes, nadie detona lo mismo dos veces y el
-- daño de la detonación no puede encadenar otra (no crea venenos).
festin = function(c: Combatiente)
	local cuentas: { { Victima: Combatiente, Danio: number, Escuela: "Fisico" | "Magico" } } = {}
	for _, e in victimasFestin(c) do
		for _, v in
			CombatManager.ConsumirVenenos(e, function(fuente: Combatiente): boolean
				return venenoDetonable(c, fuente)
			end)
		do
			local danio = EfectosCombate.DanioDetonacion(v.Restante, 1, B.Festin.Factor)
			if danio > 0 then
				table.insert(cuentas, { Victima = e, Danio = danio, Escuela = v.Escuela })
			end
		end
	end
	for _, k in cuentas do
		CombatManager.DanioDirecto(c, k.Victima, k.Danio, k.Escuela, false)
	end
end

------------------------------------------------------------------------
-- El Legado: prevención de muerte
------------------------------------------------------------------------

-- Registrada en el motor: corre dentro de aplicarDanio, antes de que la vida
-- llegue a 0. Consume la protección en el mismo paso (un segundo golpe letal
-- del mismo instante ya no la encuentra), devuelve la vida nueva y oculta al
-- Asesino. No cede el hilo.
local function prevenirMuerte(objetivo: Combatiente, _fuente: Combatiente?, _danio: number): number?
	local p = legado[objetivo]
	if not EfectosCombate.ConsumirProteccion(p, ahora()) then
		return nil
	end
	legado[objetivo] = nil
	publicarHasta(objetivo, "LegadoHasta", nil)
	CombatManager.EntrarSigilo(objetivo, B.Legado.Invisibilidad, {
		Modo = "Legado",
		AmenazaJefe = 0.5,
		Indetectable = true,
	})
	CombatManager.Anunciar(objetivo, "¡Legado del Asesino!")
	return objetivo.Humanoid.MaxHealth * B.Legado.VidaRecuperada
end

-- Todo lo del hito 5 que no debe sobrevivir a un cambio de clase, a la
-- muerte o a la desconexión. Las recargas no se tocan: las guarda el motor.
local function limpiarSupremas(c: Combatiente)
	sifonHasta[c] = nil
	legado[c] = nil
	quitarSenuelos(c)
	ZonasCombate.TerminarDe(c)
	if CombatManager.EstaVivo(c) then
		CombatManager.OtorgarEstado(c, "CriticoGarantizado", 0)
		CombatManager.OtorgarEstado(c, "InmuneControl", 0)
		CombatManager.AcelerarAtaques(c, 1, 0)
	end
	for _, atributo in { "SifonHasta", "LegadoHasta", "DanzaHasta" } do
		publicarHasta(c, atributo, nil)
	end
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
				-- salto se ve como teletransporte ilegal. Anclado: durante la
				-- gracia no puede aparecer lejos del destino.
				AntiCheat.MoverAnclado(player, destino, 1)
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
			if objetivo and CombatManager.Rango(objetivo) ~= "Comun" then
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

	--------------------------------------------------------------------
	-- Hito 5: Categorías III y IV
	--------------------------------------------------------------------

	-- Asesinato en Cadena: hasta tres enemigos distintos, uno tras otro.
	R("Cadena", {
		Puede = function(c, _hab, objetivo): string?
			if not objetivo then
				return "Necesitás un objetivo."
			end
			if not CombatManager.MismaInstancia(c, objetivo) then
				return "Ese enemigo no está en tu instancia."
			end
			if not lugarDetras(c, objetivo) then
				return "No hay un lugar seguro detrás del objetivo."
			end
			return nil
		end,
		Hacer = function(c, hab, objetivo)
			if objetivo then
				task.spawn(cadena, c, hab, objetivo)
			end
		end,
	})

	-- Sifón de Vida: la cura vive en alResolverGolpe, solo con ataques básicos.
	R("Sifon", {
		Hacer = function(c, _hab, _objetivo)
			sifonHasta[c] = ahora() + B.Sifon.Duracion
			publicarHasta(c, "SifonHasta", sifonHasta[c])
			CombatManager.Anunciar(c, "Sifón de Vida")
		end,
	})

	-- Sombra Persistente: un señuelo de 5 s que provoca a los monstruos.
	R("SombraPersistente", {
		Puede = function(c, _hab, _objetivo): string?
			if #(senuelos[c] or {}) >= B.SombraPersistente.Maximo then
				return "Ya tenés una sombra en pie."
			end
			return nil
		end,
		Hacer = function(c, hab, _objetivo)
			crearSenuelo(c, hab)
		end,
	})

	-- Danza de Sombras: 25 s de ataques al doble de ritmo (con piso), críticos
	-- garantizados e inmunidad al control. Son estados por tiempo del motor:
	-- vencen solos y no tocan las estadísticas base.
	R("Danza", {
		Hacer = function(c, _hab, _objetivo)
			local d = B.Danza.Duracion
			CombatManager.OtorgarEstado(c, "CriticoGarantizado", d)
			CombatManager.OtorgarEstado(c, "InmuneControl", d)
			CombatManager.AcelerarAtaques(c, B.Danza.FactorAtaque, d)
			-- Lo que ya lo controlaba, se va (la inmunidad es desde ahora).
			CombatManager.LimpiarRalentizaciones(c)
			CombatManager.Liberar(c)
			publicarHasta(c, "DanzaHasta", ahora() + d)
			CombatManager.Anunciar(c, "Danza de Sombras")
		end,
	})

	-- Asesinato Eclipse: una fracción de la vida MÁXIMA según la categoría.
	R("Eclipse", {
		Puede = function(c, _hab, objetivo): string?
			if not objetivo then
				return "Necesitás un objetivo."
			end
			if not CombatManager.MismaInstancia(c, objetivo) then
				return "Ese enemigo no está en tu instancia."
			end
			return nil
		end,
		Hacer = function(c, _hab, objetivo)
			if not objetivo then
				return
			end
			local rango = CombatManager.Rango(objetivo)
			local categoria = EfectosCombate.CategoriaEclipse({
				Jugador = objetivo.Player ~= nil,
				RaidBoss = rango == "RaidBoss",
				Jefe = rango == "Jefe",
				Elite = rango == "Elite",
			})
			local danio = EfectosCombate.DanioEclipse(objetivo.Humanoid.MaxHealth, B.Eclipse.Fracciones, categoria)
			CombatManager.DanioDirecto(c, objetivo, danio, "Magico", false)
		end,
	})

	-- Campo de Ejecución: una cúpula de ZonasCombate; ciega y corta en cada
	-- pulso a los enemigos de la misma instancia que están adentro.
	R("Campo", {
		Hacer = function(c, hab, _objetivo)
			local Z = B.Zonas
			local cegar: ClassConfig.Efecto = { Tipo = "Cegar", Duracion = Z.CampoCeguera }
			local cortar: ClassConfig.Efecto = {
				Tipo = "Danio",
				Escuela = "Fisico",
				Base = Z.CampoDanio.Base,
				Escala = "Ataque",
				Factor = Z.CampoDanio.Factor,
			}
			ZonasCombate.Crear({
				Duenio = c,
				Centro = c.Raiz.Position,
				Radio = Z.CampoRadio,
				Duracion = Z.CampoDuracion,
				Intervalo = Z.CampoIntervalo,
				Nombre = "CampoEjecucion",
				Color = Color3.fromRGB(70, 30, 110),
				Forma = "Cupula",
				AlPulso = function(enemigos)
					for _, e in enemigos do
						if CombatManager.MismaInstancia(c, e) then
							CombatManager.AplicarEfecto(c, e, cegar, hab.Id)
							CombatManager.AplicarEfecto(c, e, cortar, hab.Id)
						end
					end
				end,
			})
		end,
	})

	-- Festín de los Mil Venenos: detona los venenos con nombre.
	R("Festin", {
		Puede = function(c, _hab, _objetivo): string?
			if #victimasFestin(c) == 0 then
				return "No hay venenos tuyos que detonar cerca."
			end
			return nil
		end,
		Hacer = function(c, _hab, _objetivo)
			festin(c)
		end,
	})

	-- El Legado: 30 s de protección; el primer golpe letal la consume (ver
	-- prevenirMuerte, registrada en el motor).
	R("Legado", {
		Hacer = function(c, _hab, _objetivo)
			legado[c] = { Hasta = ahora() + B.Legado.Proteccion, Usada = false }
			publicarHasta(c, "LegadoHasta", legado[c].Hasta)
			CombatManager.Anunciar(c, "Legado del Asesino")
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
	CombatManager.RegistrarPrevencionMuerte(prevenirMuerte)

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
			limpiarSupremas(c)
			-- Un minijuego a medias no sobrevive a la muerte (se libera la reserva).
			DesafiosGanzua.Cancelar(muerto, "Moriste.")
		end
		-- Un señuelo que matan sale de la lista de su dueño (y del mundo).
		local duenio = c.Duenio
		if c.EsSenuelo and duenio and senuelos[duenio] then
			task.defer(quitarSenuelo, duenio, c)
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
			local c = CombatManager.DeJugador(player)
			if c then
				limpiarSupremas(c)
			end
			-- Ni un UNLOCK o un desarme a medias: la habilidad ya no es suya.
			DesafiosGanzua.Cancelar(player, "Cambiaste de clase.")
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		combos[player] = nil
		salidaSigilo[player] = nil
		agotadoHasta[player] = nil
		for c in table.clone(sifonHasta) do
			if c.Player == player then
				sifonHasta[c] = nil
			end
		end
		for c in table.clone(legado) do
			if c.Player == player then
				legado[c] = nil
			end
		end
		for c in table.clone(senuelos) do
			if c.Player == player then
				quitarSenuelos(c)
			end
		end
	end)
end

return AsesinoManager
