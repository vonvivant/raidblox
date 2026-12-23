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
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local ReglasResurreccion = require(ReplicatedStorage.Modules.ReglasResurreccion)
local ReglasPosicion = require(ReplicatedStorage.Modules.ReglasPosicion)
local ReglasVida = require(ReplicatedStorage.Modules.ReglasVida)
local SeleccionEspectador = require(ReplicatedStorage.Modules.SeleccionEspectador)
local CoordinadorVida = require(ReplicatedStorage.Modules.CoordinadorVida)
local CFG = require(ReplicatedStorage.Configs.ReaparicionConfig)
local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local CombatManager = require(script.Parent.CombatManager)
local AntiCheat = require(script.Parent.Parent.AntiCheat)
local DataManager = require(script.Parent.Parent.DataManager)
local GrupoManager = require(script.Parent.Parent.GrupoManager)
local SimuladorCargas = require(script.Parent.Parent.Pruebas.SimuladorCargas)

type Combatiente = CombatManager.Combatiente
type Caida = ReglasResurreccion.Caida

local Resurrecciones = {}

-- Espectador (definidas más abajo; publicar ya las usa).
local dejarDeEspectar: (Player) -> ()
local espectar: (Player, unknown) -> boolean
local revisarFocos: () -> ()

local iniciado = false
local activo = false -- Init terminó: hay quien cargue personajes
local degradado = false -- Emergencia: Roblox volvió a cargar solo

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
	-- Estado informativo para los marcos de Party. El token se queda en el coordinador.
	GrupoManager.PublicarCaida(player, if caido and v.Revivible then v.Vence else nil)
	if not caido then
		dejarDeEspectar(player) -- revive o reaparece: el foco vuelve a él
	end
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

-- Partes y volúmenes marcados para que nadie aparezca encima ni adentro
-- (agua mortal, lava, bordes, zonas restringidas).
local TAG_SIN_REAPARICION = "SinReaparicion"

local paramsSuelo = RaycastParams.new()
paramsSuelo.FilterType = Enum.RaycastFilterType.Exclude
paramsSuelo.RespectCanCollide = true
local paramsCuerpo = OverlapParams.new()
paramsCuerpo.FilterType = Enum.RaycastFilterType.Exclude
paramsCuerpo.RespectCanCollide = true
local paramsZona = OverlapParams.new()
paramsZona.FilterType = Enum.RaycastFilterType.Exclude

-- Peligros que registran otros sistemas (TrampasManager: trampas armadas).
local peligros: { (Vector3, string?) -> string? } = {}
function Resurrecciones.RegistrarPeligro(fn: (Vector3, string?) -> string?)
	table.insert(peligros, fn)
end

-- Vetos de resurrección del lugar (MazmorraManager: una mazmorra derrotada
-- ya no admite revivir adentro). Se consultan en la validación final.
local vetos: { (Player) -> boolean } = {}
function Resurrecciones.RegistrarVeto(fn: (Player) -> boolean)
	table.insert(vetos, fn)
end
local function vetado(player: Player): boolean
	for _, fn in vetos do
		local ok, si = pcall(fn, player)
		if ok and si then
			return true
		end
	end
	return false
end

-- Punto legítimo de la instancia (MazmorraManager: el punto de control),
-- para cuando no hay lugar seguro cerca de la caída.
local ubicadores: { (Player) -> boolean } = {}
function Resurrecciones.RegistrarUbicador(fn: (Player) -> boolean)
	table.insert(ubicadores, fn)
end

local function etiquetada(parte: Instance): boolean
	local x: Instance? = parte
	while x and x ~= Workspace do
		if CollectionService:HasTag(x, TAG_SIN_REAPARICION) then
			return true
		end
		x = x.Parent
	end
	return false
end

-- Los hechos del mundo en `pos` (los decide ReglasPosicion).
local function sondear(
	pos: Vector3,
	co: Combatiente,
	instancia: string?,
	origen: Vector3,
	pieOrigen: number
): ReglasPosicion.Sondeo
	local excluir: { Instance } = { co.Modelo }
	paramsSuelo.FilterDescendantsInstances = excluir
	paramsCuerpo.FilterDescendantsInstances = excluir
	paramsZona.FilterDescendantsInstances = excluir
	local s: ReglasPosicion.Sondeo = {
		Altura = pos.Y,
		LimiteInferior = Workspace.FallenPartsDestroyHeight + 20,
		MismaInstancia = instancia == CombatManager.InstanciaDe(co),
		Suelo = nil,
		TechoBajo = false,
		SinEspacio = false,
		ZonaProhibida = false,
		Peligros = {},
		Visible = true,
		Desnivel = 0,
	}
	-- Un lugar alternativo: a la vista desde la caída (sin atravesar puertas,
	-- rejas ni paredes).
	if (pos - origen).Magnitude > 0.01 then
		local alto = Vector3.new(0, 3, 0)
		s.Visible = Workspace:Raycast(origen + alto, (pos - origen), paramsSuelo) == nil
	end
	local hit = Workspace:Raycast(pos + Vector3.new(0, 4, 0), Vector3.new(0, -40, 0), paramsSuelo)
	if not hit then
		return s
	end
	s.Desnivel = math.abs(hit.Position.Y - pieOrigen)
	local parte = hit.Instance
	local terreno = parte:IsA("Terrain")
	s.Suelo = {
		Material = hit.Material.Name,
		Etiquetado = etiquetada(parte),
		Anclado = terreno or (parte:IsA("BasePart") and parte.Anchored),
		Velocidad = if parte:IsA("BasePart") and not terreno then parte.AssemblyLinearVelocity.Magnitude else 0,
	}
	local pie = hit.Position
	s.TechoBajo = Workspace:Raycast(pie + Vector3.new(0, 0.5, 0), Vector3.new(0, 6, 0), paramsSuelo) ~= nil
	s.SinEspacio = #Workspace:GetPartBoundsInBox(
		CFrame.new(pie + Vector3.new(0, 3, 0)),
		Vector3.new(2.5, 4.5, 1.5),
		paramsCuerpo
	) > 0
	for _, p in Workspace:GetPartBoundsInRadius(pie, 3, paramsZona) do
		if etiquetada(p) then
			s.ZonaProhibida = true
			break
		end
	end
	for _, fn in peligros do
		local ok, motivo = pcall(fn, pie, instancia)
		if ok and motivo then
			table.insert(s.Peligros, motivo)
		end
	end
	return s
end

-- ¿Dónde vuelve un revivido? Solo posiciones del servidor (la caída anotada
-- con la posición validada por el AntiCheat; nunca una del cliente). Prueba
-- el lugar de la caída y anillos cercanos (ReglasPosicion.Candidatos); si
-- ninguno es seguro, nil: el que llama usa el punto legítimo de la instancia
-- o el spawn donde lo puso LoadCharacterAsync. Nunca otro mapa.
function Resurrecciones.PosicionSeguraParaReaparecer(
	pos: Vector3,
	co: Combatiente,
	instancia: string?
): (CFrame?, string?)
	paramsSuelo.FilterDescendantsInstances = { co.Modelo }
	local suelo = Workspace:Raycast(pos + Vector3.new(0, 4, 0), Vector3.new(0, -40, 0), paramsSuelo)
	local pieOrigen = if suelo then suelo.Position.Y else pos.Y - 3
	local elegido, motivo = ReglasPosicion.Elegir(ReglasPosicion.Candidatos(pos, CFG), function(p: Vector3)
		return sondear(p, co, instancia, pos, pieOrigen)
	end, CFG)
	if not elegido then
		return nil, motivo
	end
	paramsSuelo.FilterDescendantsInstances = { co.Modelo }
	local hit = Workspace:Raycast(elegido + Vector3.new(0, 4, 0), Vector3.new(0, -40, 0), paramsSuelo)
	local pie = if hit then hit.Position else elegido
	return CFrame.new(pie + Vector3.new(0, 3, 0)), motivo
end

local function lugarDeVuelta(caida: Caida, co: Combatiente): CFrame?
	local destino = Resurrecciones.PosicionSeguraParaReaparecer(caida.Posicion, co, caida.Instancia)
	return destino
end

------------------------------------------------------------------------
-- El coordinador
------------------------------------------------------------------------

local coord: CoordinadorVida.Coordinador

local function comprobar(
	player: Player,
	personaje: Model,
	limite: number,
	op: ReglasVida.Operacion?
): ReglasVida.Chequeo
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
		-- Una resurrección vuelve a la instancia donde cayó (la mazmorra pudo
		-- haber terminado o el jugador salido de ella mientras tanto).
		InstanciaCorrecta = op == nil
			or op.Tipo ~= "Revivir"
			or (
				co ~= nil
				and op.Caida ~= nil
				and (op.Caida :: Caida).Instancia == CombatManager.InstanciaDe(co)
				and not vetado(player)
			),
	}
end

------------------------------------------------------------------------
-- Diagnóstico (eventos estructurados, sin datos del perfil)
------------------------------------------------------------------------

-- Simulador de cargas lentas (docs/combate.md, «Simulador de cargas
-- lentas»): SOLO Studio. Fuera de Studio la envoltura es la llamada real.
local simulador = SimuladorCargas.Nuevo({
	EsStudio = function(): boolean
		return RunService:IsStudio()
	end,
	Ahora = ahora,
	Esperar = function(segundos: number)
		task.wait(segundos)
	end,
	Conectado = function(player: any): boolean
		return typeof(player) == "Instance" and player.Parent == Players
	end,
	-- (Se llaman recién durante una carga, con el coordinador ya creado.)
	FisicaPendiente = function(player: any): boolean
		return coord:FisicaPendiente(player)
	end,
	EstadoDe = function(player: any): string
		local v = coord:De(player)
		return if v then `{v.Estado} (generación {v.Generacion})` else "sin registro"
	end,
})

local MAX_EVENTOS = 200
local eventos: { { T: number, Evento: string, Jugador: number?, Datos: { [string]: any } } } = {}
local CRITICOS: { [string]: boolean } = {
	TimeoutLogico = true,
	SesionIrrecuperable = true,
	InvarianteRota = true,
	ReconciliacionFallida = true,
	Degradado = true,
	-- Una vez por episodio (y cada DiagnosticoIncidente s mientras sigue).
	IncidentePlataformaIniciado = true,
	IncidentePlataformaPersiste = true,
	IncidentePlataformaResuelto = true,
}
local function registrarEvento(evento: string, datos: { [string]: any })
	-- El coordinador pasa el jugador en `datos.Jugador`: se guarda solo su
	-- UserId (nada del perfil).
	local quien = datos.Jugador
	datos.Jugador = nil
	local j: Player? = if typeof(quien) == "Instance" and quien:IsA("Player") then quien else nil
	table.insert(eventos, { T = ahora(), Evento = evento, Jugador = if j then j.UserId else nil, Datos = datos })
	if #eventos > MAX_EVENTOS then
		table.remove(eventos, 1)
	end
	if CRITICOS[evento] then
		local partes = {}
		for k, v in datos do
			table.insert(partes, `{k}={v}`)
		end
		warn(`[Resurrecciones] {evento} {if j then j.UserId else "-"} {table.concat(partes, " ")}`)
	end
	-- Herramienta de Studio: copia los eventos de los jugadores que observa.
	simulador:Observar(evento, datos, j)
end

coord = CoordinadorVida.Nuevo({
	Ahora = ahora,
	Lanzar = function(fn: () -> ())
		task.spawn(fn)
	end,
	-- La llamada real, envuelta por el simulador de Studio (fuera de Studio
	-- la envoltura llama directo a esta función).
	CargarPersonaje = simulador:Envolver(function(player: Player): (boolean, any)
		if player.Parent ~= Players then
			return false, nil
		end
		local ok = pcall(function()
			player:LoadCharacterAsync()
		end)
		return ok, if ok then player.Character else nil
	end),
	Comprobar = comprobar,
	Publicar = publicar,
	Politica = politicaDe,
	Registrar = registrarEvento,
	-- Una LoadCharacterAsync que no vuelve en `CargaIrrecuperable` s: Roblox no
	-- deja cancelarla y lanzar otra encima rompería la exclusión. La vía
	-- oficial es una sesión nueva: se expulsa con un aviso para que vuelva a
	-- entrar (ProfileStore suelta el perfil al salir).
	SesionIrrecuperable = function(player: Player)
		if player.Parent == Players then
			player:Kick("Tu personaje no pudo cargarse. Volvé a entrar para seguir jugando.")
		end
	end,
}, CFG)

-- Para diagnóstico y pruebas de Studio.
function Resurrecciones.Coordinador(): CoordinadorVida.Coordinador
	return coord
end

-- El simulador de cargas (solo en Studio; en un servidor publicado, nil).
function Resurrecciones.SimuladorCargas(): SimuladorCargas.Simulador?
	if not RunService:IsStudio() then
		return nil
	end
	return simulador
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

-- Reserva una caída (devuelve el token o nil). Solo con la ventana abierta:
-- después de `Vence` no se crean reservas (ReglasVida.Reservar); una tomada
-- antes puede terminar durante la espera acotada (ReglasVida.LimiteReserva).
function Resurrecciones.Reservar(caida: Caida, ejecutor: Combatiente, ttl: number): string?
	local player = caida.Jugador :: Player
	local v = coord:De(player)
	if not v then
		return nil
	end
	local token = HttpService:GenerateGUID(false)
	if ReglasVida.Reservar(v, caida, token, ejecutor, ahora(), ttl, CFG.MaxReservas) then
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
			else
				-- Sin lugar seguro cerca: el punto legítimo de su instancia
				-- (mazmorra) o, si no hay, el spawn donde lo dejó la carga.
				for _, fn in ubicadores do
					local ok, ubicado = pcall(fn, player)
					if ok and ubicado then
						break
					end
				end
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

-- ¿Puede quien reservó esta caída terminar la resurrección? Vivo, conectado
-- y en la misma instancia donde cayó (si no, su reserva solo demoraría la
-- reaparición).
local function reanimadorPuedeTerminar(caida: Caida): boolean
	local e = caida.Ejecutor
	if type(e) ~= "table" then
		return false
	end
	local co = e :: Combatiente
	local p = co.Player
	return p ~= nil
		and p.Parent == Players
		and CombatManager.EstaVivo(co)
		and CombatManager.InstanciaDe(co) == caida.Instancia
end

-- Avisa a cada reanimador una sola vez, con los nombres de los caídos.
local function avisarReanimadores(porEjecutor: { [any]: { string } }, porque: string)
	for ejecutor, nombres in porEjecutor do
		local p = if type(ejecutor) == "table" then (ejecutor :: Combatiente).Player else nil
		if p and p.Parent == Players then
			NetworkBridge.Server.FireClient(
				"Notificacion",
				p,
				`Se canceló la resurrección de {table.concat(nombres, ", ")}: {porque}`,
				"Rojo"
			)
		end
	end
end

-- Cayó el grupo entero de una mazmorra y todavía quedan intentos: reaparición
-- rápida (`Rapida`, 5 s) y se cancelan SOLO las reservas que ya no se pueden
-- completar (reanimador muerto, desconectado o fuera de la instancia), para
-- que no posterguen la reaparición. La muerte sigue siendo la misma (DeathId)
-- y la resurrección ya en curso, si la hay, sigue. El reembolso lo hace quien
-- reservó, una vez, cuando su casteo termina sin reserva.
function Resurrecciones.CaidaTotal(jugadores: { Player })
	local porEjecutor: { [any]: { string } } = {}
	for _, player in jugadores do
		local v = coord:De(player)
		local c = if v then v.Caida else nil
		if c and c.Estado == "Reservado" and not reanimadorPuedeTerminar(c) then
			local a = coord:CancelarReserva(player, "CaidaTotal")
			if a and a.Ejecutor ~= nil then
				local lista = porEjecutor[a.Ejecutor] or {}
				table.insert(lista, player.Name)
				porEjecutor[a.Ejecutor] = lista
			end
		end
		coord:Acortar(player, CFG.Rapida)
	end
	avisarReanimadores(porEjecutor, "cayó todo el grupo.")
end

-- La instancia `instancia` pasó a Derrota: ninguna muerte de ella se puede
-- resucitar (Invalida, mismo DeathId), se cancelan sus reservas, se avisa a
-- los reanimadores y todos reaparecen en `Rapida` (5 s), fuera de la
-- instancia. Una resurrección que ya cargaba el personaje no se cancela con
-- otra carga: su validación final la rechaza y quien la pidió recibe su
-- resultado (y su reembolso) una vez. Solo toca caídas de esa instancia.
function Resurrecciones.DerrotaDeInstancia(jugadores: { Player }, instancia: string)
	local porEjecutor: { [any]: { string } } = {}
	for _, player in jugadores do
		local a = coord:AnularResurreccion(player, instancia, CFG.Rapida)
		if a and a.Ejecutor ~= nil and (a.Token ~= nil or a.EnCurso) then
			local lista = porEjecutor[a.Ejecutor] or {}
			table.insert(lista, player.Name)
			porEjecutor[a.Ejecutor] = lista
		end
	end
	avisarReanimadores(porEjecutor, "la mazmorra fue derrotada.")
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

-- Foco de replicación del espectador (StreamingEnabled): el servidor mueve
-- Player.ReplicationFocus al compañero autorizado para que su zona se
-- transmita, y pide una vez RequestStreamAroundAsync al elegirlo. Se suelta al
-- dejar de espectar, al revivir o reaparecer, y si el compañero deja de ser
-- válido. Con frecuencia limitada: un cambio por segundo.
local focos: { [Player]: Player? } = {}
local ultimoFoco: { [Player]: number } = {}

dejarDeEspectar = function(player: Player)
	if focos[player] == nil then
		return
	end
	focos[player] = nil
	if player.Parent == Players then
		player.ReplicationFocus = nil
	end
end

espectar = function(player: Player, objetivo: unknown): boolean
	local v = coord:De(player)
	if not v or v.Estado ~= "Caido" then
		dejarDeEspectar(player)
		return false
	end
	local t = ahora()
	if t - (ultimoFoco[player] or -math.huge) < 1 then
		return false
	end
	local ok, id = SeleccionEspectador.ValidarObjetivo(objetivo, espectables(player))
	if not ok then
		return false
	end
	ultimoFoco[player] = t
	if id == nil then
		dejarDeEspectar(player)
		return true
	end
	local otro = Players:GetPlayerByUserId(id)
	local co = if otro then CombatManager.DeJugador(otro) else nil
	if not otro or not co then
		return false
	end
	focos[player] = otro
	player.ReplicationFocus = co.Raiz
	local pos = co.Raiz.Position
	task.spawn(function()
		pcall(function()
			player:RequestStreamAroundAsync(pos, 3)
		end)
	end)
	return true
end

-- Revalida cada pulso: un compañero que murió, se fue de la Party o de la
-- instancia, o entró en sigilo deja de ser foco; un espectador que volvió a
-- la vida deja de espectar.
revisarFocos = function()
	for espectador, objetivo in focos do
		local v = coord:De(espectador)
		if
			not v
			or v.Estado ~= "Caido"
			or not objetivo
			or not table.find(espectables(espectador), (objetivo :: Player).UserId)
		then
			dejarDeEspectar(espectador)
		end
	end
end

------------------------------------------------------------------------
-- Init
------------------------------------------------------------------------

function Resurrecciones.Activo(): boolean
	return activo
end

-- "Activo", "Degradado" (reaparición automática de Roblox) o "SinIniciar".
function Resurrecciones.Estado(): string
	return if activo then "Activo" elseif degradado then "Degradado" else "SinIniciar"
end

function Resurrecciones.Diagnostico(): { [string]: any }
	local inc = coord.Incidente
	return {
		Estado = Resurrecciones.Estado(),
		Metricas = table.clone(coord.Metricas),
		Eventos = table.clone(eventos),
		Incidente = coord:EstadoIncidente(),
		IncidenteAbierto = if inc
			then {
				Id = inc.Id,
				Inicio = inc.Inicio,
				Afectados = inc.Afectados,
				MaxColgadas = inc.MaxColgadas,
				CalmaDesde = inc.CalmaDesde,
				Reactivaciones = inc.Reactivaciones,
			}
			else nil,
		UltimoIncidente = coord.UltimoIncidente,
	}
end

-- Si este módulo no pudo arrancar, nadie cargaría personajes nunca (con
-- CharacterAutoLoads apagado). Main llama a esto en ese caso: MODO DEGRADADO
-- explícito, nunca una segunda autoridad. Solo se activa si el coordinador no
-- operó nunca: Init arranca cargas recién en su último paso, así que si falló
-- antes no hay ninguna operación ni invocación física suya en curso. Si las
-- hubiera, no se activa (mezclar la recarga de Roblox con cargas propias
-- rompería la exclusión) y queda registrado para recuperar a mano.
function Resurrecciones.Emergencia(): boolean
	if activo or degradado then
		return false
	end
	for player, v in coord.Vidas do
		if v.Carga ~= nil or coord:FisicaPendiente(player) then
			registrarEvento("Degradado", { Activado = false, Motivo = "CargaEnCurso" })
			warn(
				"[Resurrecciones] NO ARRANCÓ y hay cargas propias en curso: no se activa la reaparición automática."
					.. " Reiniciá el servidor (docs/combate.md, «Recuperación de emergencia»)."
			)
			return false
		end
	end
	degradado = true
	registrarEvento("Degradado", { Activado = true })
	warn(
		"[Resurrecciones] NO ARRANCÓ: MODO DEGRADADO. Roblox vuelve a cargar los personajes solo"
			.. " (sin ventana de resurrección, sin «Reaparecer ahora», sin revive del Paladín ni del Chatarrero)."
	)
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
	return true
end

function Resurrecciones.Init()
	assert(not iniciado, "Resurrecciones.Init() se llamó dos veces")
	iniciado = true
	-- Main ya lo apagó antes que nada; acá también por si se inicia suelto.
	Players.CharacterAutoLoads = false

	-- FASE 1: preparar todo lo que puede fallar (conexiones, remotes,
	-- enganches). Ningún handler carga personajes mientras `activo` sea
	-- false: si algo de acá falla, no hay ninguna carga propia en curso y el
	-- modo degradado (Emergencia) es seguro.
	local seguidos: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local function seguirPersonaje(player: Player, personaje: Model)
		if seguidos[personaje] then
			return -- CharacterAdded duplicado o el personaje ya seguido
		end
		seguidos[personaje] = true
		local h = personaje:WaitForChild("Humanoid", 10)
		if not h or not h:IsA("Humanoid") then
			return
		end
		-- Respaldo de la muerte (ambiental, reset, o antes de que el motor
		-- registre al combatiente). Murio y esto no anotan dos: la primera
		-- gana y un evento de un personaje anterior se descarta.
		local conexion = h.Died:Connect(function()
			if not activo then
				return
			end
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

	local entrados: { [Player]: boolean } = {}
	local function alEntrar(player: Player)
		if not activo or entrados[player] or player.Parent ~= Players then
			return
		end
		entrados[player] = true
		coord:Registrar(player)
		player.CharacterAdded:Connect(function(personaje: Model)
			seguirPersonaje(player, personaje)
		end)
		local personaje = player.Character
		if personaje then
			-- Ya tenía personaje (arranque en Studio): cuenta como aparición.
			task.spawn(seguirPersonaje, player, personaje)
		end
		-- Perfil ya cargado antes de engancharse: primera aparición ya.
		if DataManager.GetData(player) then
			coord:PerfilListo(player)
		end
	end
	Players.PlayerAdded:Connect(alEntrar)
	-- Primera aparición: con el perfil cargado (nunca antes; si el perfil no
	-- carga, DataManager expulsa y no hay nada que cargar). Un PerfilCargado
	-- repetido no hace dos (el coordinador solo acepta SinPersonaje).
	DataManager.PerfilCargado:Connect(function(player: Player)
		if activo then
			coord:PerfilListo(player)
		end
	end)

	CombatManager.Murio:Connect(function(c: Combatiente)
		local player = c.Player
		if activo and player and not c.Duenio then
			alMorir(player, c.Modelo, c.Raiz.Position)
		end
	end)
	-- Un personaje registrado sin carga del coordinador (no debería pasar)
	-- cuenta como vivo; con una carga en curso, decide la carga.
	CombatManager.JugadorListo:Connect(function(player: Player, c: Combatiente)
		if activo then
			coord:AparicionExterna(player, CombatManager.EstaVivo(c) and c.Humanoid.Health > 0)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		coord:Olvidar(player)
		simulador:Olvidar(player)
		ventanasExtra[player] = nil
		rescatePublicado[player] = nil
		entrados[player] = nil
		dejarDeEspectar(player)
		ultimoFoco[player] = nil
		for espectador, objetivo in focos do
			if objetivo == player then
				dejarDeEspectar(espectador)
			end
		end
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
	NetworkBridge.Server.OnInvoke("EspectarObjetivo", function(player: Player, objetivo: unknown): any
		return NetworkBridge.Ok({ Ok = espectar(player, objetivo) })
	end)

	AntiCheat.SetReaparecer(function(player: Player): boolean
		return Resurrecciones.Forzar(player)
	end)

	task.spawn(function()
		while true do
			task.wait(CFG.Pulso)
			if not activo then
				continue
			end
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
				revisarFocos()
				-- Conectados que quedaron sin registrar (un error al entrar).
				for _, player in Players:GetPlayers() do
					if not entrados[player] then
						pcall(alEntrar, player)
					end
				end
			end)
			if not ok then
				warn(`[Resurrecciones] pulso: {err}`)
			end
		end
	end)

	-- FASE 2: recién ahora el coordinador opera y empiezan las cargas. Cada
	-- jugador protegido: un error con uno no deja a los demás sin personaje
	-- (y el pulso vuelve a intentar con quien haya quedado afuera).
	activo = true
	for _, player in Players:GetPlayers() do
		local err: any = nil
		local ok = xpcall(alEntrar, function(e: any)
			err = e
		end, player)
		if not ok then
			registrarEvento("ErrorAlEntrar", { Jugador = player, Error = tostring(err) })
		end
	end
	registrarEvento("Activo", { Jugadores = #Players:GetPlayers() })
end

return Resurrecciones
