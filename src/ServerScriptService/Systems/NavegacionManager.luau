--!strict
-- NavegacionManager: las rutas del Navegante (NPC-022).
--
-- El Guardián de Portales lleva al instante y cobra según el nivel de la zona.
-- El Navegante cobra bastante menos, pero su vehículo **sale cada tanto** y hay
-- que estar en el muelle a esa hora: barato con horario, o caro en el momento.
--
-- Cómo funciona un viaje:
--   1. En la ventana de abordaje (el último minuto antes de la salida) el
--      jugador sube: se le cobra el pasaje ahí mismo y queda en la lista.
--   2. A la hora de la salida, el servidor teleporta a los que estén arriba.
--   3. Quien se bajó del muelle antes de la salida pierde el viaje y se le
--      devuelve el pasaje: no viajó.
--
-- El pasaje **no se guarda en el perfil** a propósito: se paga al subir y se
-- usa en el mismo minuto, así que no hay nada que reconciliar si se corta el
-- servidor. Lo peor que puede pasar es perder un pasaje de 15 de oro, y para
-- eso está la devolución.
--
-- El horario sale del reloj (`os.time()`), no de cuándo arrancó este servidor:
-- "sale cada 5 minutos" significa lo mismo en todos los servidores.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CFG = require(ReplicatedStorage.Configs.NavegacionConfig)
local ZoneConfig = require(ReplicatedStorage.Configs.ZoneConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local Pruebas = require(ReplicatedStorage.Modules.Pruebas)
local Types = require(ReplicatedStorage.Shared.Types)
local DataManager = require(script.Parent.DataManager)
local Buzon = require(script.Parent.Buzon)
local NpcManager = require(script.Parent.NpcManager)
local ZoneManager = require(script.Parent.ZoneManager)
local CombatManager = require(script.Parent.Combate.CombatManager)

type Ruta = CFG.Ruta

local NavegacionManager = {}

local TAG_MUELLE = "MuelleRuta"

local iniciado = false
-- Pasajeros arriba, por ruta: jugador -> lo que pagó (para poder devolverlo).
local arriba: { [string]: { [Player]: number } } = {}
local muelles: { [string]: BasePart } = {}
local carteles: { [string]: TextLabel } = {}
local rutasDeAca: { Ruta } = {}

local function avisar(player: Player, texto: string, tipo: string?)
	if player.Parent == Players then
		NetworkBridge.Server.FireClient("Notificacion", player, texto, tipo or "Error")
	end
end

local function pasajeros(rutaId: string): { [Player]: number }
	local lista = arriba[rutaId]
	if not lista then
		lista = {}
		arriba[rutaId] = lista
	end
	return lista
end

-- ¿Está en el muelle de esa ruta? Un pasajero que se fue camino al muelle no
-- viaja: el muelle es el lugar, no una lista de nombres.
local function enElMuelle(player: Player, ruta: Ruta): boolean
	local muelle = muelles[ruta.Id]
	local personaje = player.Character
	local raiz = personaje and personaje:FindFirstChild("HumanoidRootPart")
	if not muelle or not raiz or not raiz:IsA("BasePart") then
		return false
	end
	return (raiz.Position - muelle.Position).Magnitude <= CFG.DistanciaMuelle
end

-- El pasaje vuelve con red: `AddGold` devuelve false si el jugador se fue o si
-- el monto pasa el tope de oro, y un pasaje perdido en silencio es el tipo de
-- cosa que el jugador vive como un robo aunque sean 15 monedas.
local function devolver(player: Player, ruta: Ruta, monto: number, motivo: string)
	pasajeros(ruta.Id)[player] = nil
	if monto > 0 and not DataManager.AddGold(player, monto) then
		Buzon.EnviarOro(
			player.UserId,
			monto,
			`Pasaje devuelto: {ruta.Nombre}`,
			`ruta:{ruta.Id}:{player.UserId}:{os.time()}`
		)
	end
	avisar(player, motivo, "Info")
end

------------------------------------------------------------------------
-- El muelle en el mundo
------------------------------------------------------------------------

local function carpeta(): Folder
	local existente = Workspace:FindFirstChild("Muelles")
	if existente and existente:IsA("Folder") then
		return existente
	end
	local nueva = Instance.new("Folder")
	nueva.Name = "Muelles"
	nueva.Parent = Workspace
	return nueva
end

-- Dibuja el muelle: una plataforma, el vehículo y un cartel con el horario.
-- Es a propósito simple; cuando existan los mapas reales se reemplaza por el
-- muelle de verdad y lo único que importa es que la plataforma tenga el tag y
-- el atributo con el id de la ruta.
local function construir(ruta: Ruta, indice: number)
	local centro = Vector3.new(-120 + indice * 40, 3, 220)
	local modelo = Instance.new("Model")
	modelo.Name = `Muelle_{ruta.Id}`

	local plataforma = Instance.new("Part")
	plataforma.Name = "Plataforma"
	plataforma.Size = Vector3.new(24, 1, 24)
	plataforma.Position = centro
	plataforma.Anchored = true
	plataforma.Material = Enum.Material.WoodPlanks
	plataforma.Color = Color3.fromRGB(120, 85, 55)
	plataforma:SetAttribute("Ruta", ruta.Id)
	CollectionService:AddTag(plataforma, TAG_MUELLE)
	plataforma.Parent = modelo

	local vehiculo = Instance.new("Part")
	vehiculo.Name = ruta.Vehiculo
	vehiculo.Size = Vector3.new(10, 8, 18)
	vehiculo.Position = centro + Vector3.new(0, 4.5, 16)
	vehiculo.Anchored = true
	vehiculo.Material = Enum.Material.Wood
	vehiculo.Color = Color3.fromRGB(90, 65, 45)
	vehiculo.Parent = modelo

	local letrero = Instance.new("BillboardGui")
	letrero.Size = UDim2.fromScale(16, 3)
	letrero.StudsOffsetWorldSpace = Vector3.new(0, 8, 0)
	letrero.AlwaysOnTop = true
	letrero.Parent = plataforma
	local cartel = Instance.new("TextLabel")
	cartel.Size = UDim2.fromScale(1, 1)
	cartel.BackgroundTransparency = 1
	cartel.Font = Enum.Font.GothamBold
	cartel.TextScaled = true
	cartel.TextColor3 = Color3.fromRGB(230, 240, 255)
	cartel.TextStrokeTransparency = 0.4
	cartel.Text = ruta.Nombre
	cartel.Parent = letrero

	modelo.Parent = carpeta()
	muelles[ruta.Id] = plataforma
	carteles[ruta.Id] = cartel
end

local function refrescarCartel(ruta: Ruta)
	local cartel = carteles[ruta.Id]
	if not cartel then
		return
	end
	local cuantos = 0
	for _ in pasajeros(ruta.Id) do
		cuantos += 1
	end
	cartel.Text = `{ruta.Nombre}\n{CFG.Texto(ruta, os.time())}  ·  {ruta.Costo} de oro`
		.. (if cuantos > 0 then `  ·  {cuantos} a bordo` else "")
end

------------------------------------------------------------------------
-- Subir y salir
------------------------------------------------------------------------

local function subir(player: Player, rutaId: string): Types.Respuesta
	local ruta = CFG.Buscar(rutaId)
	if not ruta then
		return NetworkBridge.Fail("INVALID_ARGS")
	end
	local datos = DataManager.GetData(player)
	if not datos then
		return NetworkBridge.Fail("DATA_NOT_LOADED")
	end
	if pasajeros(ruta.Id)[player] then
		avisar(player, "Ya estás a bordo.", "Info")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	if not enElMuelle(player, ruta) then
		avisar(player, "Tenés que estar en el muelle para subir.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	-- En combate no se sube: sería una forma de escaparse de una pelea perdida.
	if CombatManager.EnCombate(player) then
		avisar(player, "No podés embarcar en combate.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local motivo = CFG.MotivoNoSubir(ruta, datos.Nivel, datos.Oro, os.time())
	if motivo then
		avisar(player, motivo)
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	if not DataManager.SpendGold(player, ruta.Costo) then
		avisar(player, `El pasaje cuesta {ruta.Costo} de oro.`)
		return NetworkBridge.Fail("INSUFFICIENT_FUNDS")
	end
	pasajeros(ruta.Id)[player] = ruta.Costo
	local falta = math.max(1, CFG.FaltaParaSalida(ruta, os.time()))
	avisar(player, `A bordo. Sale en {falta} s. Si te bajás del muelle, te devolvemos el pasaje.`, "Exito")
	refrescarCartel(ruta)
	return NetworkBridge.Ok({ Sale = CFG.ProximaSalida(ruta, os.time()) })
end

local function bajar(player: Player, rutaId: string): Types.Respuesta
	local ruta = CFG.Buscar(rutaId)
	if not ruta then
		return NetworkBridge.Fail("INVALID_ARGS")
	end
	local pagado = pasajeros(ruta.Id)[player]
	if not pagado then
		return NetworkBridge.Fail("NOT_FOUND")
	end
	devolver(player, ruta, pagado, `Bajaste del {string.lower(ruta.Vehiculo)}. Te devolvimos el pasaje.`)
	refrescarCartel(ruta)
	return NetworkBridge.Ok(nil)
end

-- Sale el vehículo: viajan los que siguen en el muelle; a los que se fueron se
-- les devuelve el pasaje.
local function salir(ruta: Ruta)
	local lista = pasajeros(ruta.Id)
	if next(lista) == nil then
		return
	end
	local viajan: { Player } = {}
	for player, pagado in lista do
		if player.Parent ~= Players then
			lista[player] = nil
		elseif not enElMuelle(player, ruta) then
			devolver(player, ruta, pagado, `Te quedaste en tierra. Te devolvimos el pasaje.`)
		else
			table.insert(viajan, player)
		end
	end
	arriba[ruta.Id] = {}
	refrescarCartel(ruta)
	local destino = ZoneConfig.Zonas[ruta.A]
	for _, player in viajan do
		avisar(player, `Zarpando hacia {if destino then destino.Nombre else ruta.A}…`, "Info")
		-- El teleport es el que ya existe: valida nivel y maneja la pantalla de
		-- carga. Si falla (ya está viajando, o el place no está), el pasaje se
		-- devuelve: no llegó a ninguna parte.
		if not ZoneManager.Teleportar(player, ruta.A) then
			if not DataManager.AddGold(player, ruta.Costo) then
				Buzon.EnviarOro(
					player.UserId,
					ruta.Costo,
					`Pasaje devuelto: {ruta.Nombre}`,
					`ruta:{ruta.Id}:fallo:{player.UserId}:{os.time()}`
				)
			end
			avisar(player, "El viaje no pudo salir. Te devolvimos el pasaje.")
		end
	end
end

local function estado(player: Player): Types.Respuesta
	local ahora = os.time()
	local lista: { any } = {}
	for _, ruta in rutasDeAca do
		local destino = ZoneConfig.Zonas[ruta.A]
		table.insert(lista, {
			Id = ruta.Id,
			Nombre = ruta.Nombre,
			Destino = if destino then destino.Nombre else ruta.A,
			NivelMinimo = if destino then destino.NivelMinimo else 1,
			Vehiculo = ruta.Vehiculo,
			Costo = ruta.Costo,
			Sale = CFG.ProximaSalida(ruta, ahora),
			Abordando = CFG.Abordando(ruta, ahora),
			Texto = CFG.Texto(ruta, ahora),
			ABordo = pasajeros(ruta.Id)[player] ~= nil,
			EnElMuelle = enElMuelle(player, ruta),
		})
	end
	return NetworkBridge.Ok({ Rutas = lista, Ventana = CFG.VentanaAbordaje })
end

function NavegacionManager.Init(zona: string?)
	assert(not iniciado, "NavegacionManager.Init() se llamó dos veces")
	iniciado = true

	-- Este servidor solo arma los muelles de las rutas que salen de su zona (en
	-- pruebas, todas, para poder verlas).
	rutasDeAca = if Pruebas.Activas() or not zona then CFG.Rutas else CFG.DesdeZona(zona)
	for indice, ruta in rutasDeAca do
		local ok, err = pcall(construir :: any, ruta, indice)
		if not ok then
			warn(`[Navegacion] No se pudo construir el muelle de {ruta.Id}: {err}`)
		end
	end

	-- NPC-022 Navegante.
	NpcManager.RegistrarAccion("RutasAbrir", function(player: Player): boolean
		NetworkBridge.Server.FireClient("RutasPanel", player, true)
		return true
	end)

	NetworkBridge.Server.OnInvoke("RutasEstado", function(player: Player): Types.Respuesta
		if not DataManager.GetData(player) then
			return NetworkBridge.Fail("DATA_NOT_LOADED")
		end
		return estado(player)
	end)

	NetworkBridge.Server.OnInvoke("RutasSubir", function(player: Player, rutaId: unknown): Types.Respuesta
		local id = NetworkBridge.Guard.String(rutaId, 32)
		if not id then
			return NetworkBridge.Fail("INVALID_ARGS")
		end
		return subir(player, id)
	end)

	NetworkBridge.Server.OnInvoke("RutasBajar", function(player: Player, rutaId: unknown): Types.Respuesta
		local id = NetworkBridge.Guard.String(rutaId, 32)
		if not id then
			return NetworkBridge.Fail("INVALID_ARGS")
		end
		return bajar(player, id)
	end)

	-- Al irse, el pasaje se olvida (no se devuelve: el oro ya salió de un perfil
	-- que se está guardando, y devolverlo ahí sería pelearle al guardado).
	Players.PlayerRemoving:Connect(function(player: Player)
		for _, lista in arriba do
			lista[player] = nil
		end
	end)

	-- El reloj de las salidas. Se mira cada segundo porque una salida es un
	-- instante, no un rango: el resto del tiempo solo refresca los carteles.
	task.spawn(function()
		local ultimaSalida: { [string]: number } = {}
		local tic = 0
		while true do
			task.wait(1)
			local ahora = os.time()
			for _, ruta in rutasDeAca do
				local proxima = CFG.ProximaSalida(ruta, ahora)
				-- La salida de hace un instante: `ProximaSalida` ya devuelve la
				-- siguiente, así que la que acaba de pasar es esa menos `Cada`.
				local acabaDeSalir = proxima - ruta.Cada
				if ahora >= acabaDeSalir and ultimaSalida[ruta.Id] ~= acabaDeSalir then
					ultimaSalida[ruta.Id] = acabaDeSalir
					pcall(salir :: any, ruta)
				end
			end
			tic += 1
			if tic % 5 == 0 then
				for _, ruta in rutasDeAca do
					pcall(refrescarCartel :: any, ruta)
				end
			end
		end
	end)
end

return NavegacionManager
