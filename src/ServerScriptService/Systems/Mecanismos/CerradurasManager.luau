--!strict
-- CerradurasManager: el registro compartido de cerraduras y cofres.
--
-- Una cerradura es una puerta, un cofre o un mecanismo de una instancia de
-- mazmorra. Sus reglas (estados, reservas, reclamos) son del módulo puro
-- Mecanismos; acá vive lo que necesita Roblox: la posición, la pieza temporal
-- que la representa, su ProximityPrompt, las distancias y el botín.
--
-- Quién abre qué:
--   * UNLOCK (DesbloqueoMaestro): minijuego de precisión. Cobra maná y recarga
--     cuando el servidor confirma la apertura, no al empezar.
--   * Cripto-Análisis: abre al instante lo épico y lo legendario.
--   * Las alternativas sin Asesino (`Alternativa` en la definición): morir el
--     jefe, despejar la sala. Una cerradura necesaria para terminar la
--     mazmorra siempre tiene una (lo exige Mecanismos.Validar), salvo que la
--     instancia exija la clase a propósito.
--
-- Abrir un cofre no entrega nada: el botín se reclama aparte, una vez por
-- jugador de la instancia, y lo genera y entrega LootManager.
--
-- El prompt de una cerradura llama a la habilidad real por el mismo camino que
-- la barra (CombatManager.IntentarPorId): barras, arma, recarga y maná valen
-- igual. No hay apertura «por el prompt».

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Mecanismos = require(ReplicatedStorage.Modules.Mecanismos)
local MecanismosConfig = require(ReplicatedStorage.Configs.MecanismosConfig)
local AsesinoConfig = require(ReplicatedStorage.Configs.AsesinoConfig)
local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local EnemigosConfig = require(ReplicatedStorage.Configs.EnemigosConfig)
local ItemRarityConfig = require(ReplicatedStorage.Configs.ItemRarityConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local Signal = require(ReplicatedStorage.Modules.Signal)
local DataManager = require(script.Parent.Parent.DataManager)
local CombatManager = require(script.Parent.Parent.Combate.CombatManager)
local LootManager = require(script.Parent.Parent.Combate.LootManager)
local MecanismosComun = require(script.Parent.MecanismosComun)
local DesafiosGanzua = require(script.Parent.DesafiosGanzua)

type Combatiente = CombatManager.Combatiente

export type Opciones = {
	Posicion: Vector3,
	Pieza: BasePart?, -- la pieza temporal que la representa (la crea quien registra)
	Botin: { EnemigosConfig.EntradaBotin }?, -- cofres
	Sala: number?, -- para la alternativa "Sala"
	Nombre: string?, -- lo que ve el jugador («Cofre de la Antesala»)
}

type Entrada = {
	Datos: Mecanismos.Cerradura,
	Posicion: Vector3,
	Pieza: BasePart?,
	Prompt: ProximityPrompt?,
	Botin: { EnemigosConfig.EntradaBotin },
	Sala: number?,
	Nombre: string,
}

local CerradurasManager = {}

-- (id, abiertaPor: Player?) — se abrió una cerradura.
CerradurasManager.Abierta = Signal.new() :: Signal.Signal<string, Player?>

local entradas: { [string]: Entrada } = {}
-- La cerradura que un jugador eligió en un prompt, para la habilidad que ese
-- prompt acaba de lanzar. Se consume en el mismo paso.
local pedido: { [Player]: string } = {}
local iniciado = false

local ID_UNLOCK = "DesbloqueoMaestro"
local ID_CRIPTO = "CriptoAnalisis"

local function ahora(): number
	return Workspace:GetServerTimeNow()
end

local function avisar(player: Player, texto: string, tipo: string?)
	NetworkBridge.Server.FireClient("Notificacion", player, texto, tipo or "Error")
end

local function nombreDificultad(d: string): string
	local r = (ItemRarityConfig.Rarezas :: any)[d]
	return if r then r.Nombre else d
end

local function raiz(player: Player): BasePart?
	local c = CombatManager.DeJugador(player)
	return if c then c.Raiz else nil
end

local function distanciaA(player: Player, e: Entrada): number
	local r = raiz(player)
	return if r then (r.Position - e.Posicion).Magnitude else math.huge
end

------------------------------------------------------------------------
-- Prompt
------------------------------------------------------------------------

local function textoPrompt(e: Entrada): (string, boolean)
	local d = e.Datos
	if d.Estado == "Desbloqueada" then
		return "Reclamar", d.Tipo == "Cofre"
	end
	if not MecanismosConfig.Metodos.Ganzua[d.Dificultad] then
		return "Descifrar", true
	end
	return "Forzar", true
end

local function actualizarPrompt(e: Entrada)
	local prompt = e.Prompt
	if not prompt then
		return
	end
	local texto, visible = textoPrompt(e)
	prompt.ActionText = texto
	prompt.ObjectText = `{e.Nombre} ({nombreDificultad(e.Datos.Dificultad)})`
	prompt.Enabled = visible
end

------------------------------------------------------------------------
-- Abrir
------------------------------------------------------------------------

local function abrir(e: Entrada, por: Player?)
	local pieza = e.Pieza
	if e.Datos.Tipo == "Puerta" and pieza then
		-- La puerta es una pieza temporal de la instancia: deja de cerrar el paso.
		pieza.CanCollide = false
		pieza.Transparency = 0.85
	end
	if pieza then
		pieza:SetAttribute("Estado", e.Datos.Estado)
	end
	actualizarPrompt(e)
	CerradurasManager.Abierta:Fire(e.Datos.Id, por)
end

------------------------------------------------------------------------
-- Elegir qué forzar
------------------------------------------------------------------------

-- La cerradura que este jugador forzaría con este método: la que eligió en un
-- prompt (si sigue cerca) o la más cercana de su instancia que pueda forzar.
-- Devuelve (entrada, nil) o (nil, motivo).
local function elegir(player: Player, metodo: string): (Entrada?, string?)
	local radio = AsesinoConfig.Balance.Desbloqueo.Radio
	local uid = player.UserId
	local t = ahora()
	local fallos = MecanismosComun.Fallos
	local idPedido = pedido[player]
	pedido[player] = nil
	if idPedido then
		local e = entradas[idPedido]
		if e then
			if not MecanismosComun.Autorizado(player, e.Datos.Instancia) then
				return nil, "No es de tu instancia."
			end
			if distanciaA(player, e) > radio then
				return nil, "Estás demasiado lejos."
			end
			Mecanismos.Vencer(e.Datos, t)
			local motivo = Mecanismos.PuedeForzar(e.Datos, metodo, uid, t, fallos)
			if motivo then
				return nil, motivo
			end
			return e, nil
		end
	end
	local mejor: Entrada? = nil
	local mejorD = math.huge
	local motivoCercana: string? = nil
	local dCercana = math.huge
	for _, e in entradas do
		if not MecanismosComun.Autorizado(player, e.Datos.Instancia) or e.Datos.Estado == "Desbloqueada" then
			continue
		end
		local d = distanciaA(player, e)
		if d > radio then
			continue
		end
		Mecanismos.Vencer(e.Datos, t)
		local motivo = Mecanismos.PuedeForzar(e.Datos, metodo, uid, t, fallos)
		if not motivo and d < mejorD then
			mejor, mejorD = e, d
		elseif motivo and d < dCercana then
			motivoCercana, dCercana = motivo, d
		end
	end
	if mejor then
		return mejor, nil
	end
	return nil, motivoCercana or "No hay ninguna cerradura cerca."
end

-- Para el `Puede` de las habilidades: por qué no se podría forzar nada ahora.
-- No consume el pedido del prompt.
function CerradurasManager.MotivoNoForzar(player: Player, metodo: string): string?
	local guardado = pedido[player]
	local e, motivo = elegir(player, metodo)
	pedido[player] = guardado
	return if e then nil else motivo
end

------------------------------------------------------------------------
-- UNLOCK y Cripto-Análisis
------------------------------------------------------------------------

-- UNLOCK: reserva la cerradura y le pide al jugador el minijuego. No cobra:
-- el cobro es al confirmar (CombatManager.CobrarDiferido).
function CerradurasManager.Forzar(c: Combatiente)
	local player = c.Player
	if not player then
		return
	end
	local e, motivo = elegir(player, "Ganzua")
	if not e then
		avisar(player, motivo or "No hay nada que forzar.")
		return
	end
	local entrada = e :: Entrada
	local datos = entrada.Datos
	local uid = player.UserId
	local p = (MecanismosConfig.Ganzua :: any)[datos.Dificultad] :: MecanismosConfig.ParametrosGanzua
	local t = ahora()
	local hasta = t + 0.5 + p.Tiempo + MecanismosConfig.Desafio.Tolerancia + MecanismosConfig.Desafio.MargenReserva
	if not Mecanismos.Reservar(datos, uid, t, hasta) then
		avisar(player, "Otro jugador la está forzando.")
		return
	end
	local emitido = DesafiosGanzua.Emitir(
		player,
		datos.Dificultad,
		`Forzando {entrada.Nombre}`,
		function(resultado: DesafiosGanzua.Resultado, motivoFallo: string?)
			-- Todo se vuelve a comprobar: pasaron segundos desde que empezó.
			local vivo = CombatManager.DeJugador(player)
			local cerca = distanciaA(player, entrada) <= AsesinoConfig.Balance.Desbloqueo.Radio + 2
			local autorizado = MecanismosComun.Autorizado(player, datos.Instancia)
			if resultado == "Acierto" and vivo and cerca and autorizado then
				-- Cobrar y confirmar, sin ceder el hilo entre las dos cosas.
				if not CombatManager.CobrarDiferido(vivo, ID_UNLOCK) then
					Mecanismos.Liberar(datos, uid)
					avisar(player, "Te faltó maná o la habilidad está en recarga: no se abrió.")
					return
				end
				if Mecanismos.Confirmar(datos, uid, ahora()) then
					avisar(player, `Abriste {entrada.Nombre}.`, "Oro")
					abrir(entrada, player)
				else
					avisar(player, "Se te escapó la cerradura.")
				end
				return
			end
			Mecanismos.Liberar(datos, uid)
			if resultado == "Fallo" then
				Mecanismos.RegistrarFallo(MecanismosComun.Fallos, uid, ahora())
				avisar(player, motivoFallo or "La ganzúa se resbaló.")
			elseif resultado == "Acierto" then
				avisar(player, if not cerca then "Te alejaste de la cerradura." else "No se pudo abrir.")
			end
		end
	)
	if not emitido then
		Mecanismos.Liberar(datos, uid)
	end
end

-- Cripto-Análisis: abre al instante una cerradura épica o legendaria. La
-- habilidad ya cobró (es de cobro normal); su `Puede` comprobó que había algo
-- que abrir, y esto corre en el mismo paso.
function CerradurasManager.Descifrar(c: Combatiente)
	local player = c.Player
	if not player then
		return
	end
	local e, motivo = elegir(player, "Cripto")
	if not e then
		avisar(player, motivo or "No hay nada que descifrar.")
		return
	end
	local entrada = e :: Entrada
	local ok, motivoAbrir = Mecanismos.AbrirAlInstante(entrada.Datos, player.UserId, ahora(), MecanismosComun.Fallos)
	if ok then
		avisar(player, `Descifraste {entrada.Nombre}.`, "Oro")
		abrir(entrada, player)
	else
		avisar(player, motivoAbrir or "No se pudo descifrar.")
	end
end

------------------------------------------------------------------------
-- Cofres: reclamar el botín
------------------------------------------------------------------------

function CerradurasManager.Reclamar(player: Player, id: string): boolean
	local e = entradas[id]
	if not e then
		return false
	end
	if distanciaA(player, e) > MecanismosConfig.Distancias.Reclamar then
		avisar(player, "Acercate al cofre.")
		return false
	end
	local autorizado = MecanismosComun.Autorizado(player, e.Datos.Instancia)
	local ok, motivo = Mecanismos.Reclamar(e.Datos, player.UserId, autorizado)
	if not ok then
		avisar(player, motivo or "No podés reclamarlo.")
		return false
	end
	-- Marcado antes de generar: un segundo reclamo (doble clic, dos prompts)
	-- ya encuentra la marca. El botín personal lo maneja LootManager, con su
	-- propia protección contra recoger dos veces.
	local items = LootManager.TirarTabla(e.Botin)
	if #items == 0 then
		avisar(player, "El cofre estaba vacío... esta vez.", "Info")
	else
		LootManager.Soltar(player, e.Posicion + Vector3.new(0, 1, 0), items, e.Nombre)
	end
	return true
end

------------------------------------------------------------------------
-- Registro
------------------------------------------------------------------------

local function alPrompt(player: Player, id: string)
	local e = entradas[id]
	if not e then
		return
	end
	if e.Datos.Estado == "Desbloqueada" then
		if e.Datos.Tipo == "Cofre" then
			CerradurasManager.Reclamar(player, id)
		end
		return
	end
	local datos = DataManager.GetData(player)
	if not datos or datos.Clase ~= "Asesino" then
		avisar(player, "Está cerrado. Un Asesino podría abrirlo.", "Info")
		return
	end
	-- Lo épico: Cripto si la tiene equipada, si no la ganzúa. Lo legendario:
	-- solo Cripto. La habilidad se lanza por el camino de la barra.
	local dificultad = e.Datos.Dificultad
	local tieneCripto = table.find(DataManager.Barras(datos), ID_CRIPTO) ~= nil
	local usarCripto = MecanismosConfig.Metodos.Cripto[dificultad]
		and (tieneCripto or not MecanismosConfig.Metodos.Ganzua[dificultad])
	pedido[player] = id
	CombatManager.IntentarPorId(player, if usarCripto then ID_CRIPTO else ID_UNLOCK)
	pedido[player] = nil
end

-- Registra una cerradura. Devuelve nil y el motivo si la definición es
-- inválida (por ejemplo, una puerta necesaria sin vía sin Asesino).
function CerradurasManager.Registrar(def: Mecanismos.DefCerradura, o: Opciones): (boolean, string?)
	if entradas[def.Id] then
		return false, `{def.Id}: ya registrada`
	end
	local datos, motivo = Mecanismos.NuevaCerradura(def)
	if not datos then
		return false, motivo
	end
	local e: Entrada = {
		Datos = datos,
		Posicion = o.Posicion,
		Pieza = o.Pieza,
		Prompt = nil,
		Botin = o.Botin or {},
		Sala = o.Sala,
		Nombre = o.Nombre or def.Tipo,
	}
	local pieza = o.Pieza
	if pieza then
		-- Identificada por atributos, no por el nombre de la pieza.
		pieza:SetAttribute("Cerradura", def.Id)
		pieza:SetAttribute("Estado", datos.Estado)
		local prompt = Instance.new("ProximityPrompt")
		prompt.RequiresLineOfSight = false
		prompt.MaxActivationDistance = math.min(AsesinoConfig.Balance.Desbloqueo.Radio, 8)
		prompt.HoldDuration = 0
		prompt.Parent = pieza
		prompt.Triggered:Connect(function(player: Player)
			alPrompt(player, def.Id)
		end)
		e.Prompt = prompt
	end
	entradas[def.Id] = e
	actualizarPrompt(e)
	return true, nil
end

-- Una vía sin Asesino se cumplió en una instancia ("Jefe", "Sala"). Para
-- "Sala", solo las cerraduras de esa sala.
function CerradurasManager.AlternativaCumplida(instancia: string, alternativa: string, sala: number?)
	for _, e in entradas do
		if e.Datos.Instancia ~= instancia then
			continue
		end
		if alternativa == "Sala" and e.Sala ~= sala then
			continue
		end
		if Mecanismos.AlternativaCumplida(e.Datos, alternativa) then
			abrir(e, nil)
		else
			actualizarPrompt(e)
		end
	end
end

-- ¿Hay una puerta registrada (cerrada o abierta) a menos de `radio` de
-- `posicion`? El Muro de Estacas no se pone en una puerta: no puede trabar
-- el paso de una mazmorra.
function CerradurasManager.CercaDePuerta(posicion: Vector3, radio: number): boolean
	for _, e in entradas do
		local pieza = e.Pieza
		if e.Datos.Tipo == "Puerta" and pieza and (pieza.Position - posicion).Magnitude <= radio then
			return true
		end
	end
	return false
end

function CerradurasManager.Estado(id: string): Mecanismos.EstadoCerradura?
	local e = entradas[id]
	return if e then e.Datos.Estado else nil
end

function CerradurasManager.Init()
	assert(not iniciado, "CerradurasManager.Init() se llamó dos veces")
	iniciado = true

	-- Al cerrarse una instancia se borran sus cerraduras (las piezas son de la
	-- carpeta de la instancia, que la mazmorra destruye).
	MecanismosComun.InstanciaCerrada:Connect(function(clave: string)
		for id, e in entradas do
			if e.Datos.Instancia == clave then
				entradas[id] = nil
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		pedido[player] = nil
	end)

	-- Los nombres de las clases que pueden abrir quedan documentados acá: hoy,
	-- solo el Asesino tiene UNLOCK y Cripto-Análisis.
	assert(ClassConfig.Clases.Asesino ~= nil, "CerradurasManager: falta la clase Asesino")
end

return CerradurasManager
