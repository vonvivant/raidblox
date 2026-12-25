--!strict
-- RecoleccionManager: profesiones de recolección (Minería, Herboristería).
--
-- * Nodos: Parts con tag "NodoRecoleccion" y atributo Nodo (id de ProfesionesConfig.Nodos).
-- * Requisitos: herramienta correcta equipada (pico o hoz), nivel de profesión,
--   estar a 12 studs o menos y que el nodo no esté agotado.
-- * Minijuego: una barra se llena en ~2 s y hay que golpear dentro de la zona
--   verde. El servidor sortea la zona y valida el momento del golpe con su propio
--   reloj (con margen por latencia).
-- * Al acertar: recursos (más con nivel alto), XP de profesión y el nodo se
--   agota hasta que reaparece.
-- * Vetas de gema (GemasConfig, 25/12): acertar el minijuego no alcanza. Se
--   sortea la extracción con la chance de la piedra (100% la pómez, 2% el
--   diamante); si falla, la veta se agota igual y da la mitad de la XP. Sale
--   siempre una piedra en bruto, sin el extra por nivel.
-- * Un nodo puede ser una Part o un Model (la etiqueta y el atributo van en el
--   Model; el cartel se pone en su PrimaryPart o en su pieza más grande).

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Pruebas = require(game:GetService("ReplicatedStorage").Modules.Pruebas)
local Workspace = game:GetService("Workspace")

local ItemCatalog = require(ReplicatedStorage.Configs.ItemCatalog)
local ProfesionesConfig = require(ReplicatedStorage.Configs.ProfesionesConfig)
local GemasConfig = require(ReplicatedStorage.Configs.GemasConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local DataManager = require(script.Parent.Parent.DataManager)
local CraftingManager = require(script.Parent.CraftingManager)
local NpcManager = require(script.Parent.Parent.NpcManager)

type DefinicionNodo = ProfesionesConfig.DefinicionNodo

local RecoleccionManager = {}

local TAG_NODO = "NodoRecoleccion"
local AREA_PRUEBA = Vector3.new(100, 0, -60)
local MJ = ProfesionesConfig.Minijuego

type Intento = {
	Token: string,
	Nodo: BasePart,
	Def: DefinicionNodo,
	Inicio: number, -- cuándo empieza a correr la barra (hora de servidor)
	ZonaInicio: number,
	ZonaFin: number,
	Fin: number,
}

local intentos: { [Player]: Intento } = {}
local agotados: { [BasePart]: boolean } = {}
local azar = Random.new()
local iniciado = false

local function ahora(): number
	return Workspace:GetServerTimeNow()
end

local function avisar(player: Player, texto: string, tipo: string?)
	NetworkBridge.Server.FireClient("Notificacion", player, texto, tipo or "Error")
end

local function cerca(player: Player, nodo: BasePart): boolean
	local personaje = player.Character
	local raiz = personaje and personaje:FindFirstChild("HumanoidRootPart")
	if not raiz or not raiz:IsA("BasePart") then
		return false
	end
	return (raiz.Position - nodo.Position).Magnitude <= ProfesionesConfig.DistanciaNodo + nodo.Size.Magnitude / 2
end

local function herramientaEquipada(player: Player): string?
	local datos = DataManager.GetData(player)
	local item = datos and datos.Equipamiento.Herramienta
	local def = item and ItemCatalog[item.ItemId]
	return if def then def.Herramienta else nil
end

-- Hay un solo slot de herramienta y tres profesiones de recolección, así que
-- pedirle al jugador que entre al inventario a cambiar de pico a hoz en cada
-- nodo es fricción pura. Si tiene la herramienta correcta en la mochila, se la
-- equipa sola. Devuelve si quedó equipada y si hubo que cambiarla.
local function asegurarHerramienta(player: Player, requerida: string): (boolean, boolean)
	if herramientaEquipada(player) == requerida then
		return true, false
	end
	local datos = DataManager.GetData(player)
	if not datos then
		return false, false
	end
	local inv = datos.Inventario
	for i = 1, inv.MaxSlots do
		local item = inv.Slots[tostring(i)]
		local def = item and ItemCatalog[item.ItemId]
		if item and def and def.Herramienta == requerida then
			if DataManager.EquiparItem(player, item.Uid) then
				return true, true
			end
		end
	end
	return false, false
end

-- Las orillas se dibujan semitransparentes; al agotarse y volver, hay que
-- devolverles la suya y no un 0 fijo.
local TRANSPARENCIA_AGUA = 0.3
local transparenciaOriginal: { [BasePart]: number } = {}
-- Nodos que ya tienen su cartel y su conexión, para no conectarlos dos veces.
local preparados: { [BasePart]: boolean } = {}

-- Model del nodo (si el nodo es la pieza principal de un Model etiquetado).
local modeloDe: { [BasePart]: Model } = {}

local function piezasVisibles(nodo: BasePart): { BasePart }
	local modelo = modeloDe[nodo]
	if not modelo then
		return { nodo }
	end
	local res: { BasePart } = {}
	for _, d in modelo:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(res, d)
		end
	end
	return res
end

local function agotar(nodo: BasePart, segundos: number)
	agotados[nodo] = true
	local piezas = piezasVisibles(nodo)
	for _, p in piezas do
		transparenciaOriginal[p] = transparenciaOriginal[p] or p.Transparency
		p.Transparency = math.max(p.Transparency, 0.75)
	end
	local pp = nodo:FindFirstChildOfClass("ProximityPrompt")
	if pp then
		pp.Enabled = false
	end
	task.delay(segundos, function()
		agotados[nodo] = nil
		-- Un nodo que se fue del mundo (mapa nuevo, limpieza) no se reconstruye,
		-- y su entrada en las tablas se suelta: eran dos mapas indexados por
		-- Part que nunca se podaban.
		if not nodo.Parent then
			for _, p in piezas do
				transparenciaOriginal[p] = nil
			end
			return
		end
		for _, p in piezas do
			p.Transparency = transparenciaOriginal[p] or 0
			transparenciaOriginal[p] = nil
		end
		local prompt = nodo:FindFirstChildOfClass("ProximityPrompt")
		if prompt then
			prompt.Enabled = true
		end
	end)
end

-- Qué sale del nodo: lo de siempre, o una captura sorteada por peso entre las
-- que el nivel de profesión del jugador habilita (pesca).
-- Devuelve (itemId, cantidadMinima, cantidadMaxima).
local function sortearCaptura(def: DefinicionNodo, nivel: number): (string, number, number)
	local botin = def.Botin
	if not botin then
		return def.ItemId, def.CantidadMin, def.CantidadMax
	end
	local total = 0
	for _, captura in botin do
		if nivel >= (captura.NivelMinimo or 0) then
			total += math.max(0, captura.Peso)
		end
	end
	if total <= 0 then
		return def.ItemId, def.CantidadMin, def.CantidadMax
	end
	local tirada = azar:NextNumber() * total
	for _, captura in botin do
		if nivel < (captura.NivelMinimo or 0) then
			continue
		end
		tirada -= math.max(0, captura.Peso)
		if tirada <= 0 then
			return captura.ItemId, captura.Min or 1, captura.Max or captura.Min or 1
		end
	end
	return def.ItemId, def.CantidadMin, def.CantidadMax
end

local function iniciarMinijuego(player: Player, nodo: BasePart, def: DefinicionNodo)
	-- Un intento vencido no puede bloquear los siguientes. Antes bastaba con que
	-- un intento quedara colgado (por ejemplo si el aviso al cliente fallaba) para
	-- que el jugador no pudiera recolectar nunca más: el prompt seguía mostrando
	-- la E y cada apretada salía por acá, sin recompensa y sin un solo mensaje.
	local enCurso = intentos[player]
	if enCurso then
		if ahora() <= enCurso.Fin + 1.5 then
			return -- de verdad está en medio de un minijuego
		end
		intentos[player] = nil
	end
	if agotados[nodo] then
		avisar(player, `{def.Nombre} está agotado: esperá a que vuelva a crecer.`)
		return
	end
	if not cerca(player, nodo) then
		avisar(player, "Estás demasiado lejos del nodo.")
		return
	end
	local tiene, cambiada = asegurarHerramienta(player, def.Herramienta)
	if not tiene then
		local falta = if def.Herramienta == "Pico"
			then "un pico"
			elseif def.Herramienta == "Cana" then "una caña de pescar"
			else "una hoz"
		avisar(player, `Necesitás {falta}: compralo en la tienda o fabricalo en el yunque.`)
		return
	end
	if cambiada then
		local datos = DataManager.GetData(player)
		local equipada = datos and datos.Equipamiento.Herramienta
		local defHerr = equipada and ItemCatalog[equipada.ItemId]
		avisar(player, `Equipaste {if defHerr then defHerr.Nombre else "la herramienta"}.`, "Info")
	end
	if DataManager.NivelProfesion(player, def.Profesion) < def.NivelRequerido then
		local piedra = if def.NivelPiedra then ` (piedra de nivel {def.NivelPiedra})` else ""
		avisar(
			player,
			`Necesitás nivel {def.NivelRequerido} de {ProfesionesConfig.Profesiones[def.Profesion].Nombre}{piedra}.`
		)
		return
	end

	-- El servidor sortea dónde cae la zona verde.
	local inicio = ahora() + 0.3 -- margen para que el cliente reciba el evento
	local zonaInicio = inicio + azar:NextNumber(MJ.InicioZonaMin, MJ.InicioZonaMax)
	local intento: Intento = {
		Token = HttpService:GenerateGUID(false),
		Nodo = nodo,
		Def = def,
		Inicio = inicio,
		ZonaInicio = zonaInicio,
		ZonaFin = zonaInicio + MJ.AnchoZona,
		Fin = inicio + MJ.DuracionBarra,
	}
	intentos[player] = intento
	-- El vencimiento se agenda ANTES de avisarle al cliente: si el aviso falla,
	-- el intento igual se limpia solo y el jugador puede volver a intentar.
	task.delay(MJ.DuracionBarra + 1.5, function()
		if intentos[player] == intento then
			intentos[player] = nil
			if player.Parent == Players then
				avisar(player, "Se te pasó el momento.")
			end
		end
	end)
	local ok, err = pcall(function()
		NetworkBridge.Server.FireClient("MinijuegoRecoleccion", player, {
			Token = intento.Token,
			Nombre = def.Nombre,
			Inicio = inicio,
			ZonaInicio = intento.ZonaInicio,
			ZonaFin = intento.ZonaFin,
			Fin = intento.Fin,
		})
	end)
	if not ok then
		intentos[player] = nil
		warn(`[Recoleccion] no se pudo abrir el minijuego de {player.Name}: {err}`)
		avisar(player, "No se pudo abrir la recolección. Probá de nuevo.")
	end
end

-- El cliente manda la hora de servidor que veía al tocar. Se usa esa hora para
-- juzgar el acierto (así la latencia no castiga a nadie), pero solo si es
-- creíble: no puede ser del futuro ni de hace más de LatenciaMaxima segundos.
local function golpe(player: Player, token: string, tiempoCliente: number?)
	local intento = intentos[player]
	if not intento or intento.Token ~= token then
		return
	end
	local t = ahora()
	-- Golpe antes de que la barra arranque: es la misma apretada de E que abrió
	-- el prompt, o un jugador haciendo tecleo nervioso. No gasta el intento.
	if t < intento.Inicio then
		return
	end
	intentos[player] = nil
	local tol = MJ.ToleranciaLatencia
	local momento = t
	if tiempoCliente then
		local retraso = t - tiempoCliente
		if retraso >= -0.2 and retraso <= MJ.LatenciaMaxima then
			-- La hora del cliente no puede ser más vieja que su latencia real
			-- (medida por el servidor): así no se "estira" la zona verde.
			local ida = math.clamp(player:GetNetworkPing(), 0, MJ.LatenciaMaxima)
			momento = math.max(tiempoCliente, t - (ida * 2 + 0.08))
			tol = 0.05 -- solo el error de sincronización del reloj
		end
	end
	local acierto = momento >= intento.ZonaInicio - tol and momento <= intento.ZonaFin + tol
	if not acierto then
		avisar(player, "¡Fallaste! Probá de nuevo.")
		return
	end
	local nodo, def = intento.Nodo, intento.Def
	-- Revalida: el nodo pudo agotarse, el jugador alejarse o cambiar de
	-- herramienta mientras corría la barra. Cada motivo se avisa: un golpe
	-- acertado que no paga y no dice nada se lee como un juego roto.
	if agotados[nodo] then
		avisar(player, `Alguien se te adelantó: {def.Nombre} quedó agotado.`)
		return
	end
	if not cerca(player, nodo) then
		avisar(player, "Te alejaste del nodo antes de terminar.")
		return
	end
	local tieneHerramienta = asegurarHerramienta(player, def.Herramienta)
	if not tieneHerramienta then
		avisar(player, "Te quedaste sin la herramienta equipada.")
		return
	end
	RecoleccionManager.Entregar(player, nodo, def)
end

-- Para las pruebas de Studio: fija el resultado de la próxima tirada de
-- extracción de gemas (true = sale, false = falla, nil = azar).
local tiradaForzada: boolean? = nil
function RecoleccionManager.ForzarExtraccion(valor: boolean?)
	if Pruebas.Activas() then
		tiradaForzada = valor
	end
end

local function extraccionSale(def: DefinicionNodo): boolean
	local p = def.ProbabilidadExito
	if p == nil then
		return true
	end
	if tiradaForzada ~= nil then
		local v = tiradaForzada
		tiradaForzada = nil
		return v
	end
	return azar:NextNumber() < p
end

local function formatoPorcentaje(p: number): string
	local v = p * 100
	return if v >= 10 or v == math.floor(v) then `{math.floor(v + 0.5)}%` else string.format("%.1f%%", v)
end

-- Lo que pasa después de acertar el minijuego (las validaciones ya se hicieron):
-- da el recurso (o, en una veta de gema, sortea si la extracción sale), agota
-- el nodo y suma XP. Lo usan el golpe del cliente y las pruebas de Studio.
function RecoleccionManager.Entregar(player: Player, nodo: BasePart, def: DefinicionNodo)
	local nivel = DataManager.NivelProfesion(player, def.Profesion)
	local esGema = def.ProbabilidadExito ~= nil
	local xp = def.Xp
	if esGema and not extraccionSale(def) then
		agotar(nodo, def.Respawn)
		xp = math.floor(def.Xp * GemasConfig.Extraccion.XpSiFalla)
		avisar(
			player,
			`La extracción falló y la veta se deshizo (chance de {formatoPorcentaje(def.ProbabilidadExito :: number)}).`
		)
	else
		local itemId, minimo, maximo = sortearCaptura(def, nivel)
		local extra = if esGema then 0 else math.floor(nivel / 10)
		local cantidad = azar:NextInteger(minimo, maximo) + extra
		if not DataManager.AddItem(player, itemId, cantidad, "Comun", nil) then
			avisar(player, "Inventario lleno.")
			return
		end
		agotar(nodo, def.Respawn)
		avisar(player, `+{ItemCatalog[itemId].Nombre} x{cantidad}`, "Info")
	end
	local niveles =
		DataManager.AddXpProfesion(player, def.Profesion, xp, ProfesionesConfig.NivelMaximo, CraftingManager.XpPorNivel)
	if niveles > 0 then
		avisar(
			player,
			`¡{ProfesionesConfig.Profesiones[def.Profesion].Nombre} subió al nivel {DataManager.NivelProfesion(
				player,
				def.Profesion
			)}!`,
			"Oro"
		)
	end
end

------------------------------------------------------------------------
-- Nodos
------------------------------------------------------------------------

-- Devuelve true si el nodo quedó con su ProximityPrompt listo.
local function piezaPrincipal(modelo: Model): BasePart?
	if modelo.PrimaryPart then
		return modelo.PrimaryPart
	end
	local mejor: BasePart? = nil
	for _, d in modelo:GetDescendants() do
		if d:IsA("BasePart") and (not mejor or d.Size.Magnitude > mejor.Size.Magnitude) then
			mejor = d
		end
	end
	return mejor
end

local function prepararNodo(etiquetado: Instance): boolean
	local objeto: BasePart
	if etiquetado:IsA("BasePart") then
		objeto = etiquetado
	elseif etiquetado:IsA("Model") then
		local pieza = piezaPrincipal(etiquetado)
		if not pieza then
			warn(`[Recoleccion] {etiquetado:GetFullName()} tiene la etiqueta de nodo pero el Model no tiene piezas`)
			return false
		end
		objeto = pieza
		modeloDe[pieza] = etiquetado
	else
		warn(`[Recoleccion] {etiquetado:GetFullName()} tiene la etiqueta de nodo pero no es una Part ni un Model`)
		return false
	end
	local id = etiquetado:GetAttribute("Nodo")
	local def = if typeof(id) == "string" then ProfesionesConfig.Nodos[id] else nil
	if not def then
		warn(
			`[Recoleccion] {etiquetado:GetFullName()} tiene la etiqueta de nodo pero su atributo Nodo ({tostring(id)}) no está en ProfesionesConfig.Nodos`
		)
		return false
	end
	local nodo = objeto
	-- Preparar dos veces el mismo nodo (volver a ponerle la etiqueta) dejaba
	-- dos conexiones al Triggered: una apretada abría dos minijuegos, el
	-- segundo rebotaba contra el primero y la recolección se trababa.
	if preparados[nodo] then
		return true
	end
	preparados[nodo] = true
	nodo.Destroying:Connect(function()
		preparados[nodo] = nil
		agotados[nodo] = nil
		transparenciaOriginal[nodo] = nil
		modeloDe[nodo] = nil
	end)
	local prompt = nodo:FindFirstChildOfClass("ProximityPrompt") or Instance.new("ProximityPrompt")
	prompt.Parent = nodo
	prompt.ActionText = "Recolectar"
	prompt.ObjectText = if def.NivelPiedra then `{def.Nombre} · nivel {def.NivelPiedra}` else def.Nombre
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = ProfesionesConfig.DistanciaNodo
	prompt.RequiresLineOfSight = false
	prompt.Enabled = not agotados[nodo]
	prompt.Triggered:Connect(function(player: Player)
		iniciarMinijuego(player, nodo, def)
	end)
	return true
end

local function crearNodoPrueba(id: string, offset: Vector3)
	local def = ProfesionesConfig.Nodos[id]
	local parte = Instance.new("Part")
	parte.Name = def.Nombre
	parte.Anchored = true
	local esMineral = def.Herramienta == "Pico"
	local esAgua = def.Herramienta == "Cana"
	parte.Size = if esMineral
		then Vector3.new(4, 3, 4)
		elseif esAgua then Vector3.new(10, 1, 10)
		else Vector3.new(2, 2.5, 2)
	parte.Shape = if esMineral or esAgua then Enum.PartType.Block else Enum.PartType.Ball
	-- Ojo: `Enum.Material.Water` (y Air) son materiales de **terreno**: asignarlos
	-- a una Part tira error. Para que la orilla parezca agua se usa Glass con
	-- transparencia.
	parte.Material = if esMineral then Enum.Material.Rock elseif esAgua then Enum.Material.Glass else Enum.Material.Grass
	if esAgua then
		parte.Transparency = TRANSPARENCIA_AGUA
		parte.Reflectance = 0.2
	end
	parte.Color = def.Color
	parte.Position = AREA_PRUEBA + offset + Vector3.new(0, parte.Size.Y / 2, 0)
	parte:SetAttribute("Nodo", id)
	parte.Parent = Workspace
	CollectionService:AddTag(parte, TAG_NODO)
end

function RecoleccionManager.Init()
	assert(not iniciado, "RecoleccionManager.Init() se llamó dos veces")
	iniciado = true

	-- Cada nodo de prueba se crea aislado: si uno falla (un material o un id
	-- inválido), se avisa y los demás se crean igual. Antes, un error acá
	-- cortaba el Init y ningún nodo quedaba con su cartel: nada era
	-- recolectable, ni en Studio ni en el servidor publicado.
	local function crear(id: string, offset: Vector3)
		local ok, err = pcall(crearNodoPrueba :: any, id, offset)
		if not ok then
			warn(`[Recoleccion] no se pudo crear el nodo de prueba {id}: {err}`)
		end
	end
	if Pruebas.Activas() and #CollectionService:GetTagged(TAG_NODO) == 0 then
		crear("VetaHierro", Vector3.new(0, 0, 0))
		crear("VetaHierro", Vector3.new(8, 0, -6))
		crear("VetaPlata", Vector3.new(16, 0, 0))
		crear("HierbaSanadora", Vector3.new(0, 0, -16))
		crear("HierbaSanadora", Vector3.new(6, 0, -20))
		crear("FlorLunar", Vector3.new(12, 0, -18))
		crear("Lino", Vector3.new(-6, 0, -12))
		crear("Lino", Vector3.new(-10, 0, -18))
		crear("OrillaRio", Vector3.new(-22, 0, 0))
		crear("OrillaRio", Vector3.new(-22, 0, 14))
		crear("LagoProfundo", Vector3.new(-36, 0, 7))
		-- Una veta de gema por grupo (la menos valiosa de cada uno) y el
		-- diamante, en dos filas al norte del área, a 12 studs entre sí: más
		-- juntas, la E de la vecina tapaba la propia (Roblox muestra una sola
		-- por tecla, la más cercana).
		for i, id in
			{
				"PiedraPomez",
				"Travertino",
				"Hematita",
				"CuarzoRosa",
				"Azabache",
				"OjoTigre",
				"Apatito",
				"Moldavita",
				"Peridoto",
				"Crisoberilo",
				"Diamante",
			}
		do
			crear(GemasConfig.IdVeta(id), Vector3.new(-30 + ((i - 1) % 6) * 12, 0, 34 + math.floor((i - 1) / 6) * 14))
		end
	end
	-- El conteo va al log de arranque: si alguna vez "los nodos no dan nada",
	-- lo primero que hay que saber es cuántos quedaron con su cartel puesto.
	local listos = 0
	for _, nodo in CollectionService:GetTagged(TAG_NODO) do
		if prepararNodo(nodo) then
			listos += 1
		end
	end
	print(`[Recoleccion] {listos} de {#CollectionService:GetTagged(TAG_NODO)} nodos listos para recolectar`)
	CollectionService:GetInstanceAddedSignal(TAG_NODO):Connect(prepararNodo)

	NetworkBridge.Server.OnEvent("RecoleccionGolpe", function(player: Player, token: unknown, tiempo: unknown)
		local t = NetworkBridge.Guard.String(token, 64)
		local momento = if tiempo == nil then nil else NetworkBridge.Guard.Number(tiempo, 0, math.huge)
		if t then
			golpe(player, t, momento)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		intentos[player] = nil
	end)

	-- Maestro de Pesca (NPC-035): dice qué orillas hay cerca y qué piden.
	NpcManager.RegistrarAccion("DondePescar", function(player: Player): boolean
		local personaje = player.Character
		local raiz = personaje and personaje:FindFirstChild("HumanoidRootPart")
		if not raiz or not raiz:IsA("BasePart") then
			return false
		end
		local nivel = DataManager.NivelProfesion(player, "Pesca")
		-- Agrupa por tipo de orilla: la más cercana de cada una.
		local cercanas: { [string]: number } = {}
		for _, nodo in CollectionService:GetTagged(TAG_NODO) do
			if not nodo:IsA("BasePart") then
				continue
			end
			local id = nodo:GetAttribute("Nodo")
			local def = if typeof(id) == "string" then ProfesionesConfig.Nodos[id] else nil
			if not def or def.Profesion ~= "Pesca" then
				continue
			end
			local distancia = math.floor((nodo.Position - raiz.Position).Magnitude)
			local clave = id :: string
			if cercanas[clave] == nil or distancia < cercanas[clave] then
				cercanas[clave] = distancia
			end
		end
		if next(cercanas) == nil then
			avisar(player, "Por acá no hay dónde tirar la caña. Probá en otra zona.", "Aviso")
			return true
		end
		avisar(player, `Pesca nivel {nivel}. Esto es lo que hay cerca:`, "Info")
		for id, distancia in cercanas do
			local def = ProfesionesConfig.Nodos[id]
			local falta = if nivel < def.NivelRequerido then ` (te falta nivel {def.NivelRequerido})` else ""
			avisar(player, `{def.Nombre}: a {distancia} studs{falta}`, "Info")
		end
		return true
	end)
end

return RecoleccionManager
