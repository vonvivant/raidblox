--!strict
-- TemplosElementales: la consagración del Mago Elemental en el altar de un
-- templo (docs/mago-elemental.md §4). Es el ÚNICO lugar que cambia el
-- elemento de un jugador.
--
-- Flujo (todo en el servidor):
--   1. ProximityPrompt.Triggered de un altar registrado → se valida todo:
--      clase, personaje vivo, perfil, altar legítimo para este place,
--      distancia real de la raíz, visión, combate, viaje y una sola
--      consagración por jugador a la vez.
--   2. Oferta: un token de un solo uso con vencimiento, ligado al jugador,
--      al altar, al elemento y a la generación del perfil
--      (ReglasElementales.Ofrecer). Al cliente solo le llega la oferta.
--   3. ConsagracionResponder(token, aceptar): se revalida TODO de nuevo
--      (ubicación, altar, clase, estado, generación, vencimiento) y, sin
--      ceder el hilo: se corta el casteo, se limpia lo que dejó el elemento
--      anterior, se escribe el perfil (DataManager.Consagrar, atómico contra
--      la generación) y se avisa. El guardado se pide después, en otro hilo,
--      y su resultado se registra (no se finge éxito del DataStore).
-- No hay remote para elegir un elemento ni se lee ningún atributo del
-- cliente: el atributo `ElementoActivo` del jugador es solo visual.
--
-- Altares: los del mapa llevan la etiqueta `AltarElemental` y se validan con
-- ElementalTempleConfig.ValidarAltar (hoy los ocho templos están
-- deshabilitados: no hay ciudades ni places). En la zona "Pruebas" el
-- servidor crea ocho altares TEMPORALES solo para probadores.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ElementalTempleConfig = require(ReplicatedStorage.Configs.ElementalTempleConfig)
local MagoElementalConfig = require(ReplicatedStorage.Configs.MagoElementalConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local Pruebas = require(ReplicatedStorage.Modules.Pruebas)
local ReglasElementales = require(ReplicatedStorage.Modules.ReglasElementales)
local DataManager = require(script.Parent.DataManager)
local ZoneManager = require(script.Parent.ZoneManager)
local CombatManager = require(script.Parent.Combate.CombatManager)
local MagoElementalManager = require(script.Parent.Combate.MagoElementalManager)
local NpcsPrueba = require(script.Parent.Pruebas.NpcsPrueba)

type Templo = ElementalTempleConfig.Templo
type Proceso = ReglasElementales.Proceso

local TemplosElementales = {}

local CLASE = MagoElementalConfig.ClaseId

type Altar = { Templo: Templo, Prueba: boolean, Radio: number }

local altares: { [BasePart]: Altar } = {}
local procesos: { [Player]: Proceso } = {}
local altarDeProceso: { [Player]: BasePart } = {}
local ultimoUso: { [Player]: number } = {}
local iniciado = false

local function avisar(player: Player, texto: string, tipo: string?)
	NetworkBridge.Server.FireClient("Notificacion", player, texto, tipo or "Error")
end

local function ahora(): number
	return CombatManager.Ahora()
end

local paramsVision = RaycastParams.new()
paramsVision.FilterType = Enum.RaycastFilterType.Exclude
paramsVision.RespectCanCollide = true

-- ¿Puede consagrarse ACÁ y AHORA? nil = sí; si no, el motivo para el jugador.
-- Se llama al activar el altar y otra vez al confirmar.
local function validar(player: Player, parte: BasePart, altar: Altar): string?
	if parte.Parent == nil or altares[parte] ~= altar then
		return "Ese altar ya no está disponible."
	end
	local datos = DataManager.GetData(player)
	if not datos then
		return "Tus datos todavía no cargaron."
	end
	if datos.Clase ~= CLASE then
		return "Solo un Mago Elemental puede consagrarse en un templo."
	end
	if altar.Prueba then
		-- Altares de software: solo en la zona de pruebas y para probadores.
		if ZoneManager.ZonaActual() ~= "Pruebas" or not NpcsPrueba.Permitido(player) then
			return "Este altar es solo para los probadores del juego."
		end
	else
		-- Un altar del mapa se revalida con su contrato y este place cada vez.
		local _, motivo = ElementalTempleConfig.ValidarAltar({
			TempleId = parte:GetAttribute("TempleId"),
			ElementId = parte:GetAttribute("ElementId"),
			ZoneId = parte:GetAttribute("ZoneId"),
		}, ZoneManager.ZonaActual(), game.PlaceId)
		if motivo then
			return "Este altar no está habilitado."
		end
	end
	if ZoneManager.Viajando(player) then
		return "Estás viajando."
	end
	local c = CombatManager.DeJugador(player)
	if not c or not CombatManager.EstaVivo(c) then
		return "Tenés que estar vivo para consagrarte."
	end
	if not altar.Templo.PermiteEnCombate and CombatManager.EnCombate(player) then
		return "No podés consagrarte en combate."
	end
	-- Distancia real de la raíz del personaje del servidor (no la del prompt).
	local raiz = c.Raiz
	if (raiz.Position - parte.Position).Magnitude > altar.Radio + 2 then
		return "Acercate al altar."
	end
	if altar.Templo.RequiereVision then
		-- Ni el propio altar (ni su modelo) ni otros personajes tapan la vista.
		local excluir: { Instance } = { c.Modelo, parte }
		local modeloAltar = parte:FindFirstAncestorOfClass("Model")
		if modeloAltar then
			table.insert(excluir, modeloAltar)
		end
		for _ = 1, 8 do
			paramsVision.FilterDescendantsInstances = excluir
			local r = Workspace:Raycast(raiz.Position, parte.Position - raiz.Position, paramsVision)
			if not r then
				break
			end
			local modelo = r.Instance:FindFirstAncestorOfClass("Model")
			if modelo and modelo:FindFirstChildOfClass("Humanoid") then
				table.insert(excluir, modelo)
				continue
			end
			return "No llegás a ver el altar."
		end
	end
	return nil
end

local function cerrarOferta(player: Player)
	NetworkBridge.Server.FireClient("ConsagracionOferta", player, { Cerrar = true })
end

local function alActivar(player: Player, parte: BasePart)
	local altar = altares[parte]
	if not altar then
		return
	end
	local t = ahora()
	if t - (ultimoUso[player] or -math.huge) < altar.Templo.Enfriamiento then
		return
	end
	ultimoUso[player] = t
	local motivo = validar(player, parte, altar)
	if motivo then
		avisar(player, motivo)
		return
	end
	local datos = DataManager.GetData(player)
	if not datos then
		return
	end
	local estado = DataManager.EstadoElemental(datos)
	local token = HttpService:GenerateGUID(false)
	local proceso, rechazo =
		ReglasElementales.Ofrecer(procesos[player], estado, altar.Templo.TempleId, altar.Templo.ElementId, token, t)
	if not proceso then
		avisar(player, rechazo or "No se pudo abrir la consagración.")
		return
	end
	procesos[player] = proceso
	altarDeProceso[player] = parte
	NetworkBridge.Server.FireClient("ConsagracionOferta", player, {
		Token = token,
		TempleId = altar.Templo.TempleId,
		Templo = altar.Templo.Nombre,
		Elemento = proceso.Elemento,
		Nombre = ReglasElementales.NombreElemento(proceso.Elemento),
		Actual = ReglasElementales.NombreElemento(estado.Elemento),
		Hasta = proceso.Hasta,
	})
end

local function alResponder(player: Player, tokenCrudo: unknown, aceptarCrudo: unknown)
	local token = NetworkBridge.Guard.String(tokenCrudo, 64)
	if not token or typeof(aceptarCrudo) ~= "boolean" then
		return
	end
	local p = procesos[player]
	if not p or p.Token ~= token then
		return -- de otra oferta, vieja o inventada: nada
	end
	if not aceptarCrudo then
		if p.Fase == "Consecrating" then
			p.Fase = "Cancelled"
			p.Motivo = "Rechazada"
		end
		procesos[player] = nil
		altarDeProceso[player] = nil
		return
	end
	local parte = altarDeProceso[player]
	local altar = if parte then altares[parte] else nil
	if not parte or not altar or altar.Templo.TempleId ~= p.TempleId then
		p.Fase = "Failed"
		procesos[player] = nil
		altarDeProceso[player] = nil
		avisar(player, "Ese altar ya no está disponible.")
		cerrarOferta(player)
		return
	end
	-- Revalidación completa antes del commit.
	local motivo = validar(player, parte, altar)
	if motivo then
		p.Fase = "Failed"
		p.Motivo = motivo
		procesos[player] = nil
		altarDeProceso[player] = nil
		avisar(player, motivo)
		cerrarOferta(player)
		return
	end
	local datos = DataManager.GetData(player)
	if not datos then
		procesos[player] = nil
		altarDeProceso[player] = nil
		return
	end
	local rechazo = ReglasElementales.Confirmar(p, token, DataManager.EstadoElemental(datos), ahora())
	if rechazo then
		procesos[player] = nil
		altarDeProceso[player] = nil
		avisar(player, rechazo)
		cerrarOferta(player)
		return
	end
	-- Committing: sin ceder el hilo desde acá hasta escribir el perfil.
	local c = CombatManager.DeJugador(player)
	if c then
		CombatManager.CancelarCasteo(c, "Te consagraste: se canceló el hechizo.")
	end
	MagoElementalManager.Limpiar(player)
	local nuevo = DataManager.Consagrar(player, p.Elemento, p.Generacion)
	if not nuevo then
		p.Fase = "Failed"
		p.Motivo = "Perfil"
		procesos[player] = nil
		altarDeProceso[player] = nil
		avisar(player, "No se pudo registrar la consagración: probá de nuevo.")
		cerrarOferta(player)
		return
	end
	p.Fase = "Completed"
	procesos[player] = nil
	altarDeProceso[player] = nil
	player:SetAttribute("ElementoActivo", nuevo.Elemento)
	avisar(player, `Te consagraste al {ReglasElementales.NombreElemento(nuevo.Elemento)}.`, "Info")
	cerrarOferta(player)
	print(`[Templos] {player.Name} → {nuevo.Elemento} (generación {nuevo.Generacion}) en {p.TempleId}`)
	-- Guardado pedido aparte: ProfileStore igual lo guarda en el autosave y al
	-- salir. Se registra el resultado; si falla, el perfil en memoria ya tiene
	-- el cambio y se reintenta en el próximo guardado.
	task.spawn(function()
		local ok = DataManager.SaveNowAsync(player)
		if not ok then
			warn(`[Templos] guardado inmediato de {player.Name} sin confirmar: queda para el autosave`)
		end
	end)
end

------------------------------------------------------------------------
-- Altares
------------------------------------------------------------------------

local function ponerPrompt(parte: BasePart, templo: Templo, radio: number)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PromptConsagracion"
	prompt.ActionText = "Consagrarse"
	prompt.ObjectText = templo.Nombre
	prompt.MaxActivationDistance = radio
	prompt.HoldDuration = 0.5
	prompt.RequiresLineOfSight = templo.RequiereVision
	prompt:SetAttribute("Temporal", true)
	prompt.Parent = parte
	prompt.Triggered:Connect(function(player: Player)
		alActivar(player, parte)
	end)
end

local function registrarDelMapa(inst: Instance)
	if not inst:IsA("BasePart") or altares[inst] then
		return
	end
	local parte = inst :: BasePart
	local templo, motivo = ElementalTempleConfig.ValidarAltar({
		TempleId = parte:GetAttribute("TempleId"),
		ElementId = parte:GetAttribute("ElementId"),
		ZoneId = parte:GetAttribute("ZoneId"),
	}, ZoneManager.ZonaActual(), game.PlaceId)
	if not templo then
		-- Diagnóstico claro; el altar queda sin función (una etiqueta sola no
		-- legitima nada).
		warn(`[Templos] altar ignorado {parte:GetFullName()}: {motivo}`)
		return
	end
	altares[parte] = { Templo = templo, Prueba = false, Radio = templo.RadioInteraccion }
	ponerPrompt(parte, templo, templo.RadioInteraccion)
end

local function quitarDelMapa(inst: Instance)
	if inst:IsA("BasePart") then
		altares[inst] = nil
		-- El prompt lo puso el software: se va con el registro (si vuelve la
		-- etiqueta, se pone uno nuevo, nunca dos).
		local prompt = inst:FindFirstChild("PromptConsagracion")
		if prompt then
			prompt:Destroy()
		end
	end
end

local paramsSuelo = RaycastParams.new()
paramsSuelo.FilterType = Enum.RaycastFilterType.Exclude
paramsSuelo.RespectCanCollide = true

-- Altares temporales de la zona de pruebas: software, no mapa. Se crean en
-- una carpeta propia con `Temporal = true` y no llevan la etiqueta del mapa.
local function crearAltaresPrueba()
	local P = ElementalTempleConfig.Pruebas
	if not P.Habilitado or not Pruebas.Activas() then
		return
	end
	local carpeta = Instance.new("Folder")
	carpeta.Name = "AltaresElementalesPrueba"
	carpeta:SetAttribute("Temporal", true)
	carpeta.Parent = Workspace
	for i, id in ElementalTempleConfig.Orden do
		local templo = ElementalTempleConfig.Templos[id]
		local info = MagoElementalConfig.Elementos[templo.ElementId]
		local base = P.Origen + Vector3.new((i - 1) * P.Separacion, 0, 0)
		local suelo = Workspace:Raycast(base + Vector3.new(0, 40, 0), Vector3.new(0, -80, 0), paramsSuelo)
		local y = if suelo then suelo.Position.Y else base.Y
		local parte = Instance.new("Part")
		parte.Name = `AltarPrueba_{templo.ElementId}`
		parte.Anchored = true
		parte.CanCollide = true
		parte.Size = Vector3.new(4, 3, 4)
		parte.CFrame = CFrame.new(base.X, y + 1.5, base.Z)
		parte.Material = Enum.Material.Marble
		parte.Color = info.Color
		parte:SetAttribute("Temporal", true)
		parte:SetAttribute("TempleId", templo.TempleId)
		parte:SetAttribute("ElementId", templo.ElementId)
		parte.Parent = carpeta
		local cartel = Instance.new("BillboardGui")
		cartel.Size = UDim2.fromOffset(170, 34)
		cartel.StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0)
		cartel.AlwaysOnTop = false
		cartel.MaxDistance = 60
		cartel.Parent = parte
		local texto = Instance.new("TextLabel")
		texto.Size = UDim2.fromScale(1, 1)
		texto.BackgroundTransparency = 0.3
		texto.BackgroundColor3 = Color3.fromRGB(14, 14, 22)
		texto.TextColor3 = info.Color
		texto.Font = Enum.Font.GothamBold
		texto.TextScaled = true
		texto.Text = `Altar de {info.Nombre} (pruebas)`
		texto.Parent = cartel
		altares[parte] = { Templo = templo, Prueba = true, Radio = P.Radio }
		ponerPrompt(parte, templo, P.Radio)
	end
end

-- Atributo visual del elemento (lo lee el HUD para elegir la vista). No
-- autoriza nada: el servidor siempre usa el perfil.
local function publicarElemento(player: Player)
	local datos = DataManager.GetData(player)
	if not datos then
		return
	end
	player:SetAttribute("ElementoActivo", DataManager.EstadoElemental(datos).Elemento)
end

function TemplosElementales.Init()
	assert(not iniciado, "TemplosElementales.Init() se llamó dos veces")
	iniciado = true

	NetworkBridge.Server.OnEvent("ConsagracionResponder", alResponder)

	for _, inst in CollectionService:GetTagged(ElementalTempleConfig.Etiqueta) do
		registrarDelMapa(inst)
	end
	CollectionService:GetInstanceAddedSignal(ElementalTempleConfig.Etiqueta):Connect(registrarDelMapa)
	CollectionService:GetInstanceRemovedSignal(ElementalTempleConfig.Etiqueta):Connect(quitarDelMapa)
	crearAltaresPrueba()

	DataManager.PerfilCargado:Connect(function(player: Player)
		publicarElemento(player)
	end)
	for _, player in Players:GetPlayers() do
		publicarElemento(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		procesos[player] = nil
		altarDeProceso[player] = nil
		ultimoUso[player] = nil
	end)
end

-- Cuántos altares hay funcionando (autodiagnóstico): (del mapa, de prueba).
function TemplosElementales.Resumen(): (number, number)
	local mapa, prueba = 0, 0
	for _, a in altares do
		if a.Prueba then
			prueba += 1
		else
			mapa += 1
		end
	end
	return mapa, prueba
end

return TemplosElementales
