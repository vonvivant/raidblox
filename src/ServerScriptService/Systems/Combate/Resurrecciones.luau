--!strict
-- Resurrecciones: la ÚNICA autoridad sobre la muerte, la resurrección y la
-- reaparición de los jugadores (docs/combate.md, «Muerte, resurrección y
-- reaparición»). Es el único lugar del juego que llama a LoadCharacterAsync
-- (regla estática 22); todo lo demás le pide la carga.
--
--   * `Players.CharacterAutoLoads` está apagado (Main lo apaga primero): la
--     primera aparición la hace este módulo cuando carga el perfil.
--   * Al morir, una sola caída por muerte (Murio del motor o Humanoid.Died de
--     respaldo, sin duplicar), con DeathId del servidor, posición, hora e
--     instancia. Ventana de 120 s (+30 de la Guardia de los Caídos);
--     «Reaparecer ahora» desde los 5 s; al vencer, reaparece solo.
--   * Resucitar: Reservar (token, vencimiento) → Revivir. La carga la hace
--     CoordinadorVida con exclusión mutua por jugador y generación: dos
--     operaciones nunca cargan el mismo personaje ni consumen la misma muerte.
--   * Lo usan el Chatarrero y el Paladín; el admin, el anticheat y los modos
--     (Guerra, Arena, mazmorras) piden reapariciones por acá.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local ReglasResurreccion = require(ReplicatedStorage.Modules.ReglasResurreccion)
local ReglasVida = require(ReplicatedStorage.Modules.ReglasVida)
local CoordinadorVida = require(ReplicatedStorage.Modules.CoordinadorVida)
local CFG = require(ReplicatedStorage.Configs.ReaparicionConfig)
local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local CombatManager = require(script.Parent.CombatManager)
local AntiCheat = require(script.Parent.Parent.AntiCheat)
local DataManager = require(script.Parent.Parent.DataManager)
local GrupoManager = require(script.Parent.Parent.GrupoManager)

type Combatiente = CombatManager.Combatiente
type Caida = ReglasResurreccion.Caida

local Resurrecciones = {}

local iniciado = false
local activo = false -- Init terminó: hay quien cargue personajes

local function ahora(): number
	return CombatManager.Ahora()
end

local function vivo(player: Player): boolean
	local c = CombatManager.DeJugador(player)
	return c ~= nil and CombatManager.EstaVivo(c) and c.Modelo == player.Character
end

------------------------------------------------------------------------
-- Políticas por lugar (Arena, Guerra)
------------------------------------------------------------------------

local politicas: { (Player) -> ReglasVida.Politica? } = {}

-- Un modo con su propia rotación de muertes registra su política (la primera
-- que responde gana). nil = la normal (ventana de resurrección).
function Resurrecciones.RegistrarPolitica(fn: (Player) -> ReglasVida.Politica?)
	table.insert(politicas, fn)
end

-- La de los modos rápidos (sin resurrección, reaparece a los 5 s).
function Resurrecciones.PoliticaRapida(): ReglasVida.Politica
	return { Ventana = CFG.Rapida, Voluntaria = CFG.Rapida, Revivible = false }
end

local function politicaDe(player: Player): ReglasVida.Politica?
	for _, fn in politicas do
		local ok, pol = pcall(fn, player)
		if ok and pol then
			return pol
		end
	end
	return nil
end

------------------------------------------------------------------------
-- Estado visible (solo para el dueño, por el remote EstadoVida; lo lee
-- MuerteUI). No va en atributos: esos los ven todos los clientes, y un rival
-- sabría quién está caído, hasta cuándo y quién lo está reviviendo.
------------------------------------------------------------------------

-- Nombre y clase de quien tiene la reserva de la caída (estado de rescate).
local function rescateDe(v: ReglasVida.Vida): string?
	local c = v.Caida
	if v.Estado ~= "Caido" or not ReglasVida.Reservada(c, ahora()) or not c then
		return nil
	end
	local ej = c.Ejecutor :: Combatiente?
	if not ej then
		return "Alguien"
	end
	local p = ej.Player
	local datos = if p then DataManager.GetData(p) else nil
	local def = if datos then ClassConfig.Clases[datos.Clase] else nil
	return if def then `{ej.Nombre} ({def.Nombre})` else ej.Nombre
end

-- El último rescate publicado (para avisar cuando una reserva vence sola).
local rescatePublicado: { [Player]: string? } = {}

local function publicar(player: Player, v: ReglasVida.Vida)
	if player.Parent ~= Players then
		return
	end
	local caido = v.Estado == "Caido"
	local rescate = rescateDe(v)
	rescatePublicado[player] = rescate
	NetworkBridge.Server.FireClient("EstadoVida", player, {
		Estado = ReglasVida.EstadoVisible(v, ahora()),
		Vence = if caido then v.Vence else nil,
		Voluntaria = if caido then v.Voluntaria else nil,
		Revivible = if caido then v.Revivible else nil,
		Rescate = rescate,
	})
end

------------------------------------------------------------------------
-- Lugar de regreso
------------------------------------------------------------------------

-- Partes marcadas para que nadie aparezca encima (agua mortal, lava, bordes).
local TAG_SIN_REAPARICION = "SinReaparicion"

local paramsSuelo = RaycastParams.new()
paramsSuelo.FilterType = Enum.RaycastFilterType.Exclude
paramsSuelo.RespectCanCollide = true

-- Vuelve cerca de donde cayó solo si el lugar es seguro: por encima del
-- límite del mapa, con suelo sólido debajo (no agua ni zona marcada), con
-- lugar para el cuerpo y en la misma instancia. Si no, queda en el punto de
-- reaparición del mundo donde lo puso LoadCharacterAsync. Nunca una
-- coordenada del cliente: la posición es la que anotó el servidor al morir.
local function lugarDeVuelta(caida: Caida, co: Combatiente): CFrame?
	local pos = caida.Posicion
	if pos.Y < Workspace.FallenPartsDestroyHeight + 20 or pos.Y ~= pos.Y then
		return nil
	end
	if caida.Instancia ~= CombatManager.InstanciaDe(co) then
		return nil
	end
	paramsSuelo.FilterDescendantsInstances = { co.Modelo }
	local suelo = Workspace:Raycast(pos + Vector3.new(0, 4, 0), Vector3.new(0, -40, 0), paramsSuelo)
	if not suelo or suelo.Material == Enum.Material.Water then
		return nil
	end
	if CollectionService:HasTag(suelo.Instance, TAG_SIN_REAPARICION) then
		return nil
	end
	local pie = suelo.Position
	-- Lugar para el cuerpo: nada sólido en 6 studs hacia arriba.
	local techo = Workspace:Raycast(pie + Vector3.new(0, 0.5, 0), Vector3.new(0, 6, 0), paramsSuelo)
	if techo then
		return nil
	end
	return CFrame.new(pie + Vector3.new(0, 3, 0))
end

------------------------------------------------------------------------
-- El coordinador
------------------------------------------------------------------------

local coord: CoordinadorVida.Coordinador

local function comprobar(player: Player, personaje: Model, limite: number): ReglasVida.Chequeo
	local fin = os.clock() + limite
	local co = CombatManager.DeJugador(player)
	while (not co or co.Modelo ~= personaje) and os.clock() < fin and player.Parent == Players do
		task.wait(0.2)
		co = CombatManager.DeJugador(player)
	end
	local h = if co then co.Humanoid else nil
	return {
		Conectado = player.Parent == Players,
		PersonajeEsperado = player.Character == personaje,
		Combatiente = co ~= nil,
		Humanoid = h ~= nil and h.Parent == personaje,
		HumanoidVivo = h ~= nil and h.Health > 0 and co ~= nil and CombatManager.EstaVivo(co),
		DelPersonaje = co ~= nil and co.Modelo == personaje,
	}
end

coord = CoordinadorVida.Nuevo({
	Ahora = ahora,
	Lanzar = function(fn: () -> ())
		task.spawn(fn)
	end,
	CargarPersonaje = function(player: Player): (boolean, any)
		if player.Parent ~= Players then
			return false, nil
		end
		local ok = pcall(function()
			player:LoadCharacterAsync()
		end)
		return ok, if ok then player.Character else nil
	end,
	Comprobar = comprobar,
	Publicar = publicar,
	Politica = politicaDe,
}, CFG :: any)

-- Para diagnóstico y pruebas de Studio.
function Resurrecciones.Coordinador(): CoordinadorVida.Coordinador
	return coord
end

------------------------------------------------------------------------
-- API de resurrección (Paladín, Chatarrero)
------------------------------------------------------------------------

-- La caída vigente y resucitable de un jugador (o nil).
function Resurrecciones.De(player: Player): Caida?
	local v = coord:De(player)
	local c = if v then v.Caida else nil
	if v and c and ReglasVida.Resucitable(v, c, ahora()) then
		return c
	end
	return nil
end

-- Caídas que `reanimador` puede resucitar desde `centro`, de la más cercana a
-- la más lejana. `permitido(player)` decide Party, bandos y encuentro.
-- Devuelve también el motivo de la más cercana descartada (para avisar).
function Resurrecciones.Candidatas(
	reanimador: Combatiente,
	centro: Vector3,
	radio: number,
	ventana: number,
	permitido: (Player) -> boolean
): ({ Caida }, string?)
	local t = ahora()
	local salida: { Caida } = {}
	local motivo: string? = nil
	local menor = math.huge
	local instancia = CombatManager.InstanciaDe(reanimador)
	for player, v in coord.Vidas do
		local caida = v.Caida
		if player == reanimador.Player or not caida or v.Estado ~= "Caido" then
			continue
		end
		local d = (caida.Posicion - centro).Magnitude
		local m = ReglasResurreccion.Elegible(caida, t, ventana, {
			Conectado = player.Parent == Players,
			Vivo = vivo(player),
			MismaInstancia = caida.Instancia == instancia,
			Distancia = d,
			Radio = radio,
			Permitido = permitido(player),
		})
		if not m and not ReglasVida.Resucitable(v, caida, t) then
			m = if v.Revivible then "Pasó demasiado tiempo desde que cayó." else "No se lo puede resucitar acá."
		end
		if m then
			if d < menor and d <= radio * 2 then
				menor, motivo = d, m
			end
		else
			table.insert(salida, caida)
		end
	end
	table.sort(salida, function(a, b)
		return (a.Posicion - centro).Magnitude < (b.Posicion - centro).Magnitude
	end)
	return salida, motivo
end

-- Reserva una caída (devuelve el token o nil).
function Resurrecciones.Reservar(caida: Caida, ejecutor: Combatiente, ttl: number): string?
	local player = caida.Jugador :: Player
	local v = coord:De(player)
	if not v or not ReglasVida.Resucitable(v, caida, ahora()) then
		return nil
	end
	local token = HttpService:GenerateGUID(false)
	if ReglasResurreccion.Reservar(caida, token, ejecutor, ahora(), ttl, CFG.MaxReservas) then
		publicar(player, v)
		return token
	end
	return nil
end

function Resurrecciones.Liberar(caida: Caida, token: string?)
	ReglasResurreccion.Liberar(caida, token)
	local player = caida.Jugador :: Player
	local v = coord:De(player)
	if v then
		publicar(player, v)
	end
end

-- Más tiempo para resucitar la próxima caída de `player` (Guardia de los
-- Caídos): se aplica a la caída que se anote mientras dure, con tope
-- `ReaparicionConfig.ExtraMax`.
local ventanasExtra: { [Player]: { Segundos: number, Hasta: number } } = {}
function Resurrecciones.ExtenderVentana(player: Player, segundos: number, duracion: number)
	ventanasExtra[player] = { Segundos = math.clamp(segundos, 0, CFG.ExtraMax), Hasta = ahora() + duracion }
end

-- `AlTerminar(ok)`: el resultado real, cuando termina la recarga del
-- personaje (para devolver lo cobrado si no volvió nadie).
export type Opciones = { Vida: number, Recurso: number?, Aviso: string?, AlTerminar: ((boolean) -> ())? }

-- Resucita con la reserva `token`. Devuelve si arrancó (el resto es
-- asíncrono; el resultado llega por AlTerminar exactamente una vez). Si el
-- jugador ya está vivo, se fue, reaparece o ya lo están cargando, no arranca.
function Resurrecciones.Revivir(caida: Caida, token: string, op: Opciones): boolean
	local player = caida.Jugador :: Player
	if player.Parent ~= Players or vivo(player) then
		return false
	end
	local arranco = coord:Revivir(player, caida, token, {
		Restaurar = function(personaje: Model)
			local co = CombatManager.DeJugador(player)
			if not co or co.Modelo ~= personaje then
				return
			end
			AntiCheat.Gracia(player, 3)
			local destino = lugarDeVuelta(caida, co)
			if destino then
				personaje:PivotTo(destino)
			end
			co.Humanoid.Health = math.max(1, co.Humanoid.MaxHealth * math.clamp(op.Vida, 0.05, 1))
			local rec = op.Recurso
			if rec then
				CombatManager.FijarRecurso(co, rec)
			end
		end,
		AlTerminar = function(ok: boolean)
			if ok then
				local co = CombatManager.DeJugador(player)
				if co then
					CombatManager.Anunciar(co, "¡Revivido!")
				end
				local aviso = op.Aviso
				if aviso then
					NetworkBridge.Server.FireClient("Notificacion", player, aviso, "Oro")
				end
			end
			local cb = op.AlTerminar
			if cb then
				task.spawn(cb, ok)
			end
		end,
	})
	return arranco
end

------------------------------------------------------------------------
-- API de reaparición (admin, anticheat, modos)
------------------------------------------------------------------------

-- Reaparece aunque esté vivo (admin, anticheat, inicio de una partida). No
-- pisa una carga en curso.
function Resurrecciones.Forzar(player: Player): boolean
	return (coord:Forzar(player))
end

-- Adelanta la reaparición automática de un caído (mazmorra caída entera).
function Resurrecciones.Acortar(player: Player, segundos: number)
	coord:Acortar(player, segundos)
end

-- Hay una resurrección cargando su personaje ahora mismo (los sistemas que
-- reubican en CharacterAdded, como las mazmorras, no lo mueven: vuelve donde
-- cayó).
function Resurrecciones.Reviviendo(player: Player): boolean
	local v = coord:De(player)
	local carga = if v then v.Carga else nil
	return carga ~= nil and carga.Tipo == "Revivir"
end

-- El jugador está muerto según el coordinador.
function Resurrecciones.EstaCaido(player: Player): boolean
	local v = coord:De(player)
	return v ~= nil and v.Estado == "Caido"
end

------------------------------------------------------------------------
-- Muerte
------------------------------------------------------------------------

local function alMorir(player: Player, personaje: Model?, informada: Vector3)
	if personaje == nil then
		return
	end
	-- La posición del personaje la decide el cliente: se usa la última que
	-- validó el AntiCheat si la informada se aleja (teleport a través de una
	-- reja y reset, para que lo revivan adentro).
	local validada = AntiCheat.UltimaPosicionValida(player)
	local posicion = informada
	if validada and (informada ~= informada or (informada - validada).Magnitude > CFG.DesvioPosicionMax) then
		posicion = validada
	end
	local co = CombatManager.DeJugador(player)
	local instancia = if co and co.Modelo == personaje then CombatManager.InstanciaDe(co) else nil
	local caida = ReglasResurreccion.Nueva(HttpService:GenerateGUID(false), player, posicion, ahora(), instancia)
	local extra = ventanasExtra[player]
	if extra and extra.Hasta > ahora() then
		caida.VentanaExtra = extra.Segundos
	end
	if coord:Morir(player, personaje, player.Character, caida) then
		ventanasExtra[player] = nil
	end
end

------------------------------------------------------------------------
-- Remotes
------------------------------------------------------------------------

local MOTIVOS: { [string]: string } = {
	Pronto = "Todavía no podés reaparecer.",
	Rescate = "Te están resucitando: esperá a que termine.",
	Ocupado = "Ya estás reapareciendo.",
	Vivo = "Ya estás vivo.",
	NoCaido = "No estás caído.",
	Desconectado = "No estás conectado.",
}

-- Compañeros vivos de la Party a los que se puede mirar: misma instancia,
-- personaje vivo, sin sigilo. Lo decide el servidor (nada de enemigos ni
-- ocultos).
local function espectables(player: Player): { number }
	local lista: { number } = {}
	local yo = CombatManager.DeJugador(player)
	if not yo then
		return lista
	end
	for _, otro in GrupoManager.MiembrosDe(player) do
		if otro == player or otro.Parent ~= Players or otro:GetAttribute("Sigilo") ~= nil then
			continue
		end
		local c = CombatManager.DeJugador(otro)
		if c and CombatManager.EstaVivo(c) and c.Modelo == otro.Character and CombatManager.MismaInstancia(c, yo) then
			table.insert(lista, otro.UserId)
		end
	end
	return lista
end
Resurrecciones.Espectables = espectables

------------------------------------------------------------------------
-- Init
------------------------------------------------------------------------

function Resurrecciones.Activo(): boolean
	return activo
end

-- Si este módulo no pudo arrancar, nadie cargaría personajes nunca (con
-- CharacterAutoLoads apagado). Main llama a esto en ese caso: vuelve al
-- comportamiento de Roblox (aparición y reaparición automáticas, sin
-- ventana de resurrección) y carga a los que ya están sin personaje.
function Resurrecciones.Emergencia()
	if activo then
		return
	end
	warn("[Resurrecciones] NO ARRANCÓ: se vuelve a la reaparición automática de Roblox")
	Players.CharacterAutoLoads = true
	for _, player in Players:GetPlayers() do
		if not player.Character then
			task.spawn(function()
				pcall(function()
					player:LoadCharacterAsync()
				end)
			end)
		end
	end
end

function Resurrecciones.Init()
	assert(not iniciado, "Resurrecciones.Init() se llamó dos veces")
	iniciado = true
	-- Main ya lo apagó antes que nada; acá también por si se inicia suelto.
	Players.CharacterAutoLoads = false
	AntiCheat.SetReaparecer(function(player: Player): boolean
		return Resurrecciones.Forzar(player)
	end)

	local function seguirPersonaje(player: Player, personaje: Model)
		local h = personaje:WaitForChild("Humanoid", 10)
		if not h or not h:IsA("Humanoid") then
			return
		end
		-- Respaldo de la muerte (ambiental, reset, o antes de que el motor
		-- registre al combatiente). Murio y esto no anotan dos: la primera
		-- gana y un evento de un personaje anterior se descarta.
		local conexion = h.Died:Connect(function()
			local raiz = personaje:FindFirstChild("HumanoidRootPart")
			local pos = if raiz and raiz:IsA("BasePart") then raiz.Position else personaje:GetPivot().Position
			alMorir(player, personaje, pos)
		end)
		-- Un personaje viejo puede quedar fuera del mundo sin destruirse: la
		-- conexión se suelta igual.
		personaje.AncestryChanged:Connect(function(_, padre: Instance?)
			if padre == nil then
				conexion:Disconnect()
			end
		end)
	end

	local function alEntrar(player: Player)
		coord:Registrar(player)
		player.CharacterAdded:Connect(function(personaje: Model)
			seguirPersonaje(player, personaje)
		end)
		local personaje = player.Character
		if personaje then
			-- Ya tenía personaje (arranque en Studio): cuenta como aparición.
			task.spawn(seguirPersonaje, player, personaje)
		end
		if DataManager.GetData(player) then
			coord:PerfilListo(player)
		end
	end
	for _, player in Players:GetPlayers() do
		alEntrar(player)
	end
	Players.PlayerAdded:Connect(alEntrar)
	-- Primera aparición: con el perfil cargado (nunca antes; si el perfil no
	-- carga, DataManager expulsa y no hay nada que cargar).
	DataManager.PerfilCargado:Connect(function(player: Player)
		coord:PerfilListo(player)
	end)

	CombatManager.Murio:Connect(function(c: Combatiente)
		local player = c.Player
		if player and not c.Duenio then
			alMorir(player, c.Modelo, c.Raiz.Position)
		end
	end)
	-- Un personaje registrado sin carga del coordinador (no debería pasar)
	-- cuenta como vivo; con una carga en curso, confirma la carga.
	CombatManager.JugadorListo:Connect(function(player: Player, c: Combatiente)
		coord:AparicionExterna(player, CombatManager.EstaVivo(c) and c.Humanoid.Health > 0)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		coord:Olvidar(player)
		ventanasExtra[player] = nil
		rescatePublicado[player] = nil
	end)

	NetworkBridge.Server.OnInvoke("Reaparecer", function(player: Player): any
		local ok, motivo = coord:Voluntaria(player)
		if not ok then
			NetworkBridge.Server.FireClient(
				"Notificacion",
				player,
				MOTIVOS[motivo or ""] or "No se puede reaparecer ahora.",
				"Rojo"
			)
		end
		return NetworkBridge.Ok({ Ok = ok, Motivo = motivo })
	end)
	NetworkBridge.Server.OnInvoke("EspectarLista", function(player: Player): any
		local v = coord:De(player)
		if not v or v.Estado ~= "Caido" then
			return NetworkBridge.Ok({})
		end
		return NetworkBridge.Ok(espectables(player))
	end)

	task.spawn(function()
		while true do
			task.wait(CFG.Pulso)
			-- Protegido: un error acá no puede dejar a nadie muerto para siempre.
			local ok, err = pcall(function()
				coord:Pulso()
				-- Una reserva que venció sola: el cartel de rescate se actualiza.
				local t = ahora()
				for player, v in coord.Vidas do
					if
						v.Estado == "Caido"
						and rescatePublicado[player] ~= nil
						and not ReglasVida.Reservada(v.Caida, t)
					then
						publicar(player, v)
					end
				end
			end)
			if not ok then
				warn(`[Resurrecciones] pulso: {err}`)
			end
		end
	end)
	activo = true
end

return Resurrecciones
