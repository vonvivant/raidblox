--!strict
-- InventarioManager: acciones del jugador sobre su inventario.
--
-- * MoverItem(desde, hacia): mover, combinar pilas o intercambiar (drag & drop).
-- * DividirPila(desde, cantidad): separar una pila en una ranura libre.
-- * UsarItem(ranura): consumibles (pociones con cooldown compartido).
-- * DestruirItem(ranura): borrar un ítem (el cliente pide confirmación antes).
-- * Equipar/desequipar ya están en CombatManager (afectan las estadísticas).
-- * Kit inicial: herramientas de recolección para cada jugador nuevo.
--
-- Todo lo valida y lo ejecuta DataManager de forma síncrona: no hay estados a medias.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local ItemCatalog = require(ReplicatedStorage.Configs.ItemCatalog)
local ProfesionesConfig = require(ReplicatedStorage.Configs.ProfesionesConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local DataManager = require(script.Parent.Parent.DataManager)
local CombatManager = require(script.Parent.Parent.Combate.CombatManager)
local BuffManager = require(script.Parent.Parent.Combate.BuffManager)

local InventarioManager = {}

local MAX_RANURA = 500 -- techo de validación; la cantidad real la limita MaxSlots
local proximaPocion: { [Player]: number } = {}
local iniciado = false

local function ranura(valor: unknown): string?
	local n = NetworkBridge.Guard.Integer(valor, 1, MAX_RANURA)
	return if n then tostring(n) else nil
end

local function avisar(player: Player, texto: string, tipo: string?)
	NetworkBridge.Server.FireClient("Notificacion", player, texto, tipo or "Error")
end

-- Usos a medida que registran otros sistemas (los pergaminos, por ejemplo).
-- La función devuelve (hizoAlgo, motivo); el ítem se gasta solo si hizo algo.
local usosPropios: { [string]: (Player) -> (boolean, string?) } = {}

-- Uids con un uso propio en vuelo. Los usos propios SÍ ceden el hilo (el rezo
-- de un pergamino dura segundos), así que sin esto dos `UsarItem` seguidos
-- aplicaban el efecto dos veces gastando un solo ítem.
local enUso: { [string]: true } = {}

function InventarioManager.RegistrarUso(itemId: string, fn: (Player) -> (boolean, string?))
	usosPropios[itemId] = fn
end

local function usar(player: Player, clave: string)
	local item = DataManager.ItemEnRanura(player, clave)
	local def = item and ItemCatalog[item.ItemId]
	if not item or not def then
		return
	end
	local propio = usosPropios[item.ItemId]
	if propio then
		local uid = item.Uid
		if enUso[uid] then
			return -- ya se está usando ese mismo ítem
		end
		enUso[uid] = true
		-- En pcall para que un error del uso propio no deje el Uid trabado para
		-- siempre: sin esto, un error ahí adentro inutilizaba ese ítem.
		local resultado = table.pack(pcall(propio, player))
		enUso[uid] = nil
		if not resultado[1] then
			warn(`[Inventario] el uso de {item.ItemId} falló: {resultado[2]}`)
			avisar(player, "No se pudo usar.")
			return
		end
		if not resultado[2] then
			local motivo = resultado[3]
			if typeof(motivo) == "string" then
				avisar(player, motivo)
			end
			return
		end
		-- Se gasta recién cuando el efecto se aplicó, y se gasta ESE ítem: el uso
		-- propio cede el hilo, y en esos segundos el jugador puede mover el ítem
		-- de ranura con `MoverItem`. Mirar solo "¿hay algo en la ranura?" se
		-- comía lo que hubiera quedado ahí — poner Madera en la ranura del
		-- pergamino durante el rezo daba el buff gratis y gastaba la Madera.
		-- Si el Uid ya no está (lo destruyó, lo vendió), no hay nada que gastar:
		-- el ítem ya se fue por otro lado.
		local claveAhora = DataManager.BuscarPorUid(player, uid)
		if claveAhora then
			DataManager.QuitarDeRanura(player, claveAhora, 1)
		end
		return
	end
	local consumo = def.Consumo
	local conEfecto, instantaneo = BuffManager.Maneja(item.ItemId)
	if def.Tipo ~= "Consumible" or (not consumo and not conEfecto) then
		avisar(player, "Ese objeto no se puede usar.")
		return
	end
	local t = Workspace:GetServerTimeNow()
	-- Pociones y consumibles instantáneos comparten recarga; los temporales
	-- (elixires, tónicos, infusiones) no la usan.
	if (consumo or instantaneo) and t < (proximaPocion[player] or 0) then
		avisar(player, `Esperá {math.ceil((proximaPocion[player] or 0) - t)} s para otra poción.`)
		return
	end
	-- Los dos caminos que siguen (`BuffManager.Usar` y `RecuperarJugador`) no
	-- ceden el hilo: aplican el efecto y vuelven. Por eso acá sí alcanza con
	-- consumir por ranura, sin el baile del Uid de arriba.
	if conEfecto then
		local ok, motivo = BuffManager.Usar(player, item.ItemId)
		if not ok then
			avisar(player, motivo or "No podés usarlo ahora.")
			return
		end
		-- Se consume recién cuando el efecto se aplicó.
		DataManager.QuitarDeRanura(player, clave, 1)
		if instantaneo then
			proximaPocion[player] = t + GameConfig.Consumibles.CooldownPociones
		end
		return
	end
	if not consumo then
		return
	end
	if not CombatManager.RecuperarJugador(player, consumo.Recurso, consumo.Porcentaje) then
		avisar(player, if consumo.Recurso == "Vida" then "Tu vida ya está llena." else "Tu maná ya está lleno.")
		return
	end
	-- Se consume recién cuando el efecto se aplicó.
	DataManager.QuitarDeRanura(player, clave, 1)
	proximaPocion[player] = t + GameConfig.Consumibles.CooldownPociones
end

-- Qué tipos de herramienta ya tiene el jugador, en la mochila o puestos.
local function tiposQueTiene(player: Player): { [string]: boolean }
	local tipos: { [string]: boolean } = {}
	local datos = DataManager.GetData(player)
	if not datos then
		return tipos
	end
	local equipada = datos.Equipamiento.Herramienta
	local defEquipada = equipada and ItemCatalog[equipada.ItemId]
	if defEquipada and defEquipada.Herramienta then
		tipos[defEquipada.Herramienta] = true
	end
	local inv = datos.Inventario
	for i = 1, inv.MaxSlots do
		local item = inv.Slots[tostring(i)]
		local def = item and ItemCatalog[item.ItemId]
		if def and def.Herramienta then
			tipos[def.Herramienta] = true
		end
	end
	return tipos
end

-- El kit se entrega una sola vez, pero las piezas que falten se reponen en cada
-- sesión: si el kit crece (pasó con la caña de pescar) o el jugador vendió su
-- pico, quedaría sin forma de recolectar y los nodos se leerían como rotos.
-- Reponer una herramienta de 8 de oro vale menos que ese dead-end.
local function entregarKit(player: Player)
	local primeraVez = DataManager.MarcarKitInicial(player)
	local tipos = tiposQueTiene(player)
	local entregados = 0
	for _, itemId in ProfesionesConfig.KitInicial do
		local def = ItemCatalog[itemId]
		local tipo = def and def.Herramienta
		if primeraVez or (tipo and not tipos[tipo]) then
			if DataManager.AddItem(player, itemId, 1, "Comun", nil) then
				entregados += 1
				if tipo then
					tipos[tipo] = true
				end
			else
				warn(`[Inventario] No entró el kit inicial ({itemId}) para {player.UserId}`)
			end
		end
	end
	if entregados == 0 then
		return
	end
	if primeraVez then
		avisar(player, "Recibiste tus herramientas: apretá E en un nodo y se equipa la que haga falta.", "Oro")
	else
		avisar(player, `Te faltaban herramientas de recolección: te repusimos {entregados}.`, "Oro")
	end
end

function InventarioManager.Init()
	assert(not iniciado, "InventarioManager.Init() se llamó dos veces")
	iniciado = true

	NetworkBridge.Server.OnEvent("MoverItem", function(player: Player, desde: unknown, hacia: unknown)
		local a, b = ranura(desde), ranura(hacia)
		if a and b then
			DataManager.MoverRanura(player, a, b)
		end
	end)

	NetworkBridge.Server.OnEvent("DividirPila", function(player: Player, desde: unknown, cantidad: unknown)
		local a = ranura(desde)
		local n = NetworkBridge.Guard.Integer(cantidad, 1, 999)
		if a and n then
			local ok, codigo = DataManager.DividirPila(player, a, n)
			if not ok and codigo == "INVENTORY_FULL" then
				avisar(player, "No hay ranuras libres para dividir la pila.")
			end
		end
	end)

	NetworkBridge.Server.OnEvent("UsarItem", function(player: Player, valor: unknown)
		local clave = ranura(valor)
		if clave then
			usar(player, clave)
		end
	end)

	NetworkBridge.Server.OnInvoke("DestruirItem", function(player: Player, valor: unknown): Types.Respuesta
		local clave = ranura(valor)
		local item = clave and DataManager.ItemEnRanura(player, clave)
		if not clave or not item then
			return NetworkBridge.Fail("NOT_FOUND")
		end
		DataManager.QuitarDeRanura(player, clave, item.Cantidad)
		return NetworkBridge.Ok(nil)
	end)

	DataManager.PerfilCargado:Connect(entregarKit)
	for _, player in game:GetService("Players"):GetPlayers() do
		if DataManager.IsLoaded(player) then
			task.spawn(entregarKit, player)
		end
	end
	game:GetService("Players").PlayerRemoving:Connect(function(player: Player)
		proximaPocion[player] = nil
	end)
end

return InventarioManager
