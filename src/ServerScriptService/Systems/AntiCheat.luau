--!strict
-- AntiCheat: detección de movimiento imposible en el servidor.
--
-- El cliente simula su propio personaje, así que speedhack y vuelo no se
-- pueden impedir del todo: se detectan y se corrigen. Lo valioso (oro, ítems,
-- daño) ya está protegido porque el servidor valida distancias en cada acción.
--
-- Todo se decide con lo que el SERVIDOR observa (posiciones muestreadas y
-- raycasts). Velocidad, FloorMaterial y estado del Humanoid los reporta el
-- cliente dueño del personaje, así que un exploit puede falsearlos.
--
-- * Speedhack: cada segundo compara la distancia horizontal recorrida con la
--   velocidad permitida (+ margen por latencia). Si se pasa, rubberbanding:
--   vuelve a la última posición válida.
-- * Vuelo/levitación: si pasa más de 3 s lejos del suelo sin bajar (según las
--   posiciones observadas) y sin montura/vuelo legítimo, vuelve al último
--   punto apoyado. Tras varias infracciones seguidas, respawn forzado.
-- * Nunca banea automáticamente: solo registra.
--
-- Otros sistemas deben avisar cuando mueven al jugador a propósito:
--   AntiCheat.Gracia(player, segundos)         -- teleports, empujones, dashes
--   AntiCheat.SetVelocidadPermitida(player, n) -- monturas, buffs de velocidad
--   player:SetAttribute("Montura", "<id>")      -- montura activa (exime del chequeo de vuelo)
--   player:SetAttribute("Volando", true)       -- vuelo legítimo (habilidad, evento)
-- Los atributos que pone el cliente no se replican al servidor, así que no los puede falsear.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Ancla = require(ReplicatedStorage.Modules.Ancla)
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local Signal = require(ReplicatedStorage.Modules.Signal)

local CFG = GameConfig.AntiCheat

type TipoInfraccion = "Velocidad" | "Vuelo"

type Estado = {
	ultimaPosValida: Vector3?,
	ultimaPosSuelo: Vector3?,
	ultimaY: number?,
	ultimaMuestra: number,
	graciaHasta: number,
	velocidadExtra: number?, -- velocidad permitida fijada por otro sistema
	tiempoEnAire: number,
	strikesVuelo: { number }, -- timestamps de infracciones recientes
	totalInfracciones: number,
	conexiones: { RBXScriptConnection },
	-- Movimiento decidido por el servidor (MoverAnclado): durante la gracia,
	-- el personaje tiene que quedarse cerca de `Pos` (se acepta lo que pueda
	-- caminar desde ahí); si aparece lejos, se lo devuelve.
	ancla: Ancla.Ancla?,
}

local AntiCheat = {}

-- Se dispara en cada infracción detectada (para logs, Discord, panel admin).
AntiCheat.Infraccion = Signal.new() :: Signal.Signal<Player, TipoInfraccion, string>

local estados: { [Player]: Estado } = {}
local iniciado = false

-- Devuelve el estado o nil si el jugador ya no está (no crea estado huérfano).
local function estadoDe(player: Player): Estado?
	local estado = estados[player]
	if not estado and player.Parent == Players then
		estado = {
			ultimaPosValida = nil,
			ultimaPosSuelo = nil,
			ultimaY = nil,
			ultimaMuestra = os.clock(),
			graciaHasta = 0,
			velocidadExtra = nil,
			tiempoEnAire = 0,
			strikesVuelo = {},
			totalInfracciones = 0,
			conexiones = {},
			ancla = nil,
		}
		estados[player] = estado
	end
	return estado
end

local function partesDelPersonaje(player: Player): (Model?, BasePart?, Humanoid?)
	local personaje = player.Character
	if not personaje then
		return nil, nil, nil
	end
	local raiz = personaje:FindFirstChild("HumanoidRootPart")
	local humanoid = personaje:FindFirstChildOfClass("Humanoid")
	if not raiz or not raiz:IsA("BasePart") or not humanoid then
		return nil, nil, nil
	end
	return personaje, raiz, humanoid
end

------------------------------------------------------------------------
-- API para otros sistemas
------------------------------------------------------------------------

-- Suspende los chequeos durante `segundos` (teleports, knockbacks, dashes).
function AntiCheat.Gracia(player: Player, segundos: number)
	local estado = estadoDe(player)
	if not estado then
		return
	end
	estado.graciaHasta = math.max(estado.graciaHasta, os.clock() + segundos)
	-- Un movimiento nuevo (teletransporte, reaparición) reemplaza al ancla de
	-- un desplazamiento anterior: si no, la reaparición lo devolvería al
	-- destino viejo. MoverAnclado vuelve a anclar justo después.
	estado.ancla = nil
	estado.ultimaPosValida = nil
	estado.ultimaPosSuelo = nil -- no devolverlo a un punto de antes del teleport
	estado.ultimaY = nil
	estado.tiempoEnAire = 0
end

-- Mueve a un jugador y avisa en el mismo paso. **Es la única forma correcta de
-- teletransportar a alguien dentro de la misma zona**: mover el personaje a mano
-- sin pedir gracia hace que el chequeo de velocidad lo lea como un salto
-- imposible, lo **devuelva al punto de partida** y además le anote una
-- infracción. Pasó con las piedras y con dos de los tres pergaminos: el jugador
-- viajaba y aparecía de nuevo donde había salido.
function AntiCheat.Mover(player: Player, destino: CFrame, segundos: number?): boolean
	local personaje = player.Character
	if not personaje then
		return false
	end
	-- `PivotTo` sin PrimaryPart usa el centro de la caja envolvente y deja al
	-- personaje descolocado, así que se prefiere la raíz.
	local raiz = personaje.PrimaryPart or personaje:FindFirstChild("HumanoidRootPart")
	if not raiz or not raiz:IsA("BasePart") then
		return false
	end
	-- La gracia va **antes** de mover: si fuera después, el chequeo podría
	-- correr en el medio y devolver al jugador al punto de partida.
	AntiCheat.Gracia(player, segundos or 2)
	raiz.AssemblyLinearVelocity = Vector3.zero
	if personaje.PrimaryPart then
		-- El pivote es la PrimaryPart, así que queda justo en `destino`.
		personaje:PivotTo(destino)
	else
		raiz.CFrame = destino
	end
	return true
end

-- Gracia sin movimiento (montarse, bajarse: cambia la altura y la velocidad,
-- no el lugar). Antes era una `Gracia` común, que borraba el ancla de un
-- desplazamiento en curso y aceptaba cualquier posición durante 1 s: montar
-- o desmontar justo después de un Paso Sombra, un gancho o una voltereta (o
-- en cualquier momento) dejaba aparecer detrás de una pared. Ahora conserva
-- el ancla vigente o ancla en el lugar donde está.
function AntiCheat.GraciaEnSitio(player: Player, segundos: number)
	local estado = estadoDe(player)
	if not estado then
		return
	end
	local anterior = estado.ancla
	local _, raiz = partesDelPersonaje(player)
	AntiCheat.Gracia(player, segundos)
	local ahora = os.clock()
	if anterior and ahora < anterior.Hasta then
		anterior.Hasta = math.max(anterior.Hasta, ahora + segundos)
		estado.ancla = anterior
	elseif raiz then
		estado.ancla = Ancla.Nueva(raiz.Position, ahora, segundos)
	end
end

-- Como Mover, pero el servidor sabe a dónde lo mandó: durante la gracia no
-- acepta cualquier posición (la gracia común borra la última válida y
-- aceptaría un teletransporte del cliente en esa ventana), sino lo que se
-- pueda caminar desde el destino (regla pura en Modules/Ancla). Para
-- desplazamientos cortos decididos por el servidor: Voltereta y Retroceso
-- del Arquero, Paso Sombra y Asesinato en Cadena del Asesino. Los viajes
-- largos (piedras, portales, zonas, reaparición) siguen con `Mover`.
-- Desplazamientos seguidos: cada uno reemplaza el ancla del anterior.
function AntiCheat.MoverAnclado(player: Player, destino: CFrame, segundos: number?): boolean
	if not AntiCheat.Mover(player, destino, segundos) then
		return false
	end
	local estado = estadoDe(player)
	if estado then
		estado.ancla = Ancla.Nueva(destino.Position, os.clock(), segundos or 2)
	end
	return true
end

-- Fija una velocidad máxima permitida mayor a la del Humanoid (montura +15%,
-- buffs). nil vuelve al valor normal.
function AntiCheat.SetVelocidadPermitida(player: Player, velocidad: number?)
	local estado = estadoDe(player)
	if estado then
		estado.velocidadExtra = velocidad
	end
end

-- Qué permiso está puesto ahora. Hay un solo cupo, así que escribe el último
-- que llega (montura, adrenalina, buff): quien quiera **devolverlo** tiene que
-- mirar primero si el que está puesto sigue siendo el suyo. Si no, apagar la
-- adrenalina le saca el permiso a la montura y el anti-cheat empieza a
-- rubberbandear a un jugador montado que no hizo nada.
function AntiCheat.VelocidadPermitida(player: Player): number?
	local estado = estadoDe(player)
	return if estado then estado.velocidadExtra else nil
end

------------------------------------------------------------------------
-- Correcciones
------------------------------------------------------------------------

local function registrar(player: Player, estado: Estado, tipo: TipoInfraccion, detalle: string)
	estado.totalInfracciones += 1
	warn(`[AntiCheat] {tipo} - {player.Name} ({player.UserId}): {detalle} [total {estado.totalInfracciones}]`)
	AntiCheat.Infraccion:Fire(player, tipo, detalle)
end

-- La reaparición forzada la hace el coordinador de personajes
-- (Resurrecciones, que depende de este módulo: por eso se engancha acá y no
-- se requiere). Sin coordinador, no se recarga nada.
local reaparecer: (Player) -> boolean = function(_player: Player): boolean
	return false
end
function AntiCheat.SetReaparecer(fn: (Player) -> boolean)
	reaparecer = fn
end

-- La última posición que el servidor dio por buena (suelo o movimiento
-- válido). La usa Resurrecciones para anotar dónde cayó alguien sin creerle
-- al cliente, que es dueño de la física de su personaje.
function AntiCheat.UltimaPosicionValida(player: Player): Vector3?
	local estado = estados[player]
	if not estado then
		return nil
	end
	return estado.ultimaPosSuelo or estado.ultimaPosValida
end

local function devolverA(raiz: BasePart, posicion: Vector3)
	raiz.AssemblyLinearVelocity = Vector3.zero
	-- Mantiene la orientación actual, solo corrige la posición.
	raiz.CFrame = CFrame.new(posicion) * raiz.CFrame.Rotation
end

------------------------------------------------------------------------
-- Observación del entorno (todo calculado por el servidor)
------------------------------------------------------------------------

local paramsRayo = RaycastParams.new()
paramsRayo.FilterType = Enum.RaycastFilterType.Exclude
paramsRayo.IgnoreWater = false

type Suelo = {
	altura: number, -- distancia hasta el suelo (math.huge si no hay nada cerca)
	parte: BasePart?, -- parte sobre la que está parado
}

local function observarSuelo(raiz: BasePart, personaje: Model): Suelo
	paramsRayo.FilterDescendantsInstances = { personaje }
	local alcance = CFG.AlturaMinimaSospechosa * 3
	local resultado = Workspace:Raycast(raiz.Position, Vector3.new(0, -alcance, 0), paramsRayo)
	if not resultado then
		return { altura = math.huge, parte = nil }
	end
	local parte = resultado.Instance
	return {
		altura = (raiz.Position - resultado.Position).Magnitude,
		parte = if parte:IsA("BasePart") then parte else nil,
	}
end

-- Plataformas móviles y vehículos arrastran al jugador más rápido que su WalkSpeed.
local function sobrePlataformaMovil(suelo: Suelo): boolean
	local parte = suelo.parte
	if not parte or suelo.altura > CFG.AlturaEnSuelo then
		return false
	end
	return not parte.Anchored or parte.AssemblyLinearVelocity.Magnitude > 1
end

local paramsCerca = OverlapParams.new()
paramsCerca.FilterType = Enum.RaycastFilterType.Exclude

-- Escaleras y trusses: el estado Climbing lo reporta el cliente, así que solo
-- se acepta si además hay algo sólido pegado al personaje donde trepar.
local function trepandoDeVerdad(raiz: BasePart, humanoid: Humanoid): boolean
	if humanoid:GetState() ~= Enum.HumanoidStateType.Climbing then
		return false
	end
	local personaje = raiz:FindFirstAncestorWhichIsA("Model")
	paramsCerca.FilterDescendantsInstances = if personaje then { personaje } else {}
	return #Workspace:GetPartBoundsInRadius(raiz.Position, 3, paramsCerca) > 0
end

------------------------------------------------------------------------
-- Chequeos
------------------------------------------------------------------------

local function chequearVelocidad(
	player: Player,
	estado: Estado,
	raiz: BasePart,
	humanoid: Humanoid,
	suelo: Suelo,
	dt: number
)
	local posActual = raiz.Position
	local anterior = estado.ultimaPosValida

	-- Sentado (asientos, vehículos) o sobre algo que se mueve: no se mide.
	if anterior == nil or humanoid.SeatPart ~= nil or sobrePlataformaMovil(suelo) then
		estado.ultimaPosValida = posActual
		return
	end

	-- Solo distancia horizontal: caer rápido es legítimo.
	local delta = posActual - anterior
	local distancia = Vector3.new(delta.X, 0, delta.Z).Magnitude

	-- humanoid.WalkSpeed leído en el servidor es el valor que fijó el servidor;
	-- si el exploit lo cambia en su cliente, acá no se ve.
	local velocidad = math.max(humanoid.WalkSpeed, CFG.VelocidadBase, estado.velocidadExtra or 0)
	local permitida = velocidad * dt * CFG.MultiplicadorTolerancia + CFG.ToleranciaFijaStuds

	if distancia > permitida then
		registrar(
			player,
			estado,
			"Velocidad",
			`recorrió {math.floor(distancia)} studs en {string.format("%.2f", dt)}s (máx {math.floor(permitida)})`
		)
		devolverA(raiz, anterior)
		return
	end
	estado.ultimaPosValida = posActual
end

local function chequearVuelo(
	player: Player,
	estado: Estado,
	raiz: BasePart,
	humanoid: Humanoid,
	suelo: Suelo,
	dt: number
)
	local posActual = raiz.Position
	local yAnterior = estado.ultimaY
	estado.ultimaY = posActual.Y

	-- Cerca del suelo: punto seguro para devolverlo más adelante.
	if suelo.altura <= CFG.AlturaEnSuelo then
		estado.ultimaPosSuelo = posActual
	end

	-- `Montura` guarda el id de la montura mientras está activa, y es el atributo
	-- que MonturaManager escribe de verdad. La exención miraba `Montado`, que
	-- **ningún** sistema escribe: nunca se activaba. Casi no molestaba en
	-- terreno plano, pero la montura sube 1,8 studs de cadera y come margen, así
	-- que sobre un puente o un barranco el jugador montado quedaba sin la
	-- excepción escrita justamente para él.
	local exento = typeof(player:GetAttribute("Montura")) == "string"
		or player:GetAttribute("Volando") == true
		or humanoid.SeatPart ~= nil
		or trepandoDeVerdad(raiz, humanoid)

	-- Cayendo según las posiciones que vio el servidor (no la velocidad reportada).
	local cayendo = yAnterior ~= nil and (yAnterior - posActual.Y) >= CFG.CaidaMinimaPorSegundo * dt
	local lejosDelSuelo = suelo.altura >= CFG.AlturaMinimaSospechosa

	if exento or cayendo or not lejosDelSuelo then
		estado.tiempoEnAire = 0
		return
	end

	estado.tiempoEnAire += dt
	if estado.tiempoEnAire < CFG.TiempoMaxEnAire then
		return
	end

	-- Infracción de vuelo.
	estado.tiempoEnAire = 0
	local ahora = os.clock()
	local recientes: { number } = {}
	for _, t in estado.strikesVuelo do
		if ahora - t < CFG.VentanaStrikes then
			table.insert(recientes, t)
		end
	end
	table.insert(recientes, ahora)
	estado.strikesVuelo = recientes

	registrar(
		player,
		estado,
		"Vuelo",
		`suspendido más de {CFG.TiempoMaxEnAire}s ({#recientes} en {CFG.VentanaStrikes}s)`
	)

	local destino = estado.ultimaPosSuelo
	-- Respawn forzado por el coordinador (CharacterAdded da gracia). Si lo
	-- rechaza (ya hay una carga en curso), se corrige devolviéndolo al suelo
	-- y los strikes siguen contando.
	if (#recientes >= CFG.StrikesParaReaparecer or destino == nil) and reaparecer(player) then
		estado.strikesVuelo = {}
	elseif destino then
		devolverA(raiz, destino)
		estado.ultimaPosValida = destino
		estado.ultimaY = destino.Y
	end
end

local function muestrear(): nil
	local ahora = os.clock()
	for _, player in Players:GetPlayers() do
		local estado = estadoDe(player)
		if not estado then
			continue
		end
		local dt = ahora - estado.ultimaMuestra
		estado.ultimaMuestra = ahora

		local personaje, raiz, humanoid = partesDelPersonaje(player)
		if not personaje or not raiz or not humanoid or humanoid.Health <= 0 then
			estado.ultimaPosValida = nil
			estado.ultimaY = nil
			continue
		end
		local ancla = estado.ancla
		if ancla then
			-- Gracia anclada: lo que pudo caminar desde el destino, con margen.
			local velocidad = math.max(humanoid.WalkSpeed, estado.velocidadExtra or 0)
			local r = Ancla.Revisar(
				ancla,
				raiz.Position,
				ahora,
				velocidad,
				CFG.ToleranciaFijaStuds,
				CFG.MultiplicadorTolerancia
			)
			if r == "Fuera" then
				registrar(player, estado, "Velocidad", "se alejó del destino de un desplazamiento del servidor")
				devolverA(raiz, ancla.Pos)
				estado.ultimaPosValida = ancla.Pos
				estado.ultimaY = ancla.Pos.Y
				continue
			elseif r == "Vencida" then
				estado.ancla = nil
			end
		end
		if ahora < estado.graciaHasta then
			estado.ultimaPosValida = raiz.Position
			estado.ultimaY = raiz.Position.Y
			continue
		end

		local suelo = observarSuelo(raiz, personaje)
		chequearVelocidad(player, estado, raiz, humanoid, suelo, dt)
		chequearVuelo(player, estado, raiz, humanoid, suelo, dt)
	end
	return nil
end

------------------------------------------------------------------------
-- Inicio
------------------------------------------------------------------------

local function alEntrar(player: Player)
	local estado = estadoDe(player)
	if not estado then
		return
	end
	table.insert(
		estado.conexiones,
		player.CharacterAdded:Connect(function()
			AntiCheat.Gracia(player, CFG.GraciaTrasReaparecer)
		end)
	)
	if player.Character then
		AntiCheat.Gracia(player, CFG.GraciaTrasReaparecer)
	end
end

function AntiCheat.Init()
	assert(not iniciado, "AntiCheat.Init() se llamó dos veces")
	iniciado = true

	for _, player in Players:GetPlayers() do
		alEntrar(player)
	end
	Players.PlayerAdded:Connect(alEntrar)
	Players.PlayerRemoving:Connect(function(player: Player)
		local estado = estados[player]
		if estado then
			for _, conexion in estado.conexiones do
				conexion:Disconnect()
			end
		end
		estados[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(CFG.IntervaloMuestreo)
			local ok, err = pcall(muestrear)
			if not ok then
				warn(`[AntiCheat] Error en muestreo: {err}`)
			end
		end
	end)
end

return AntiCheat
