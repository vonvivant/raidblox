--!strict
-- ProductosManager: compras repetibles (Developer Products) y cajas.
--
-- ProcessReceipt atómico e idempotente:
--   1. Si el PurchaseId ya está en el perfil -> se confirma el guardado y
--      PurchaseGranted (no se entrega dos veces).
--   2. Si no: se entrega en memoria (sin pausas) y se anota el PurchaseId.
--   3. PurchaseGranted SOLO si SaveNowAsync confirma; si no, NotProcessedYet y
--      Roblox reintenta (en este servidor ya está anotado: no se duplica).
-- Lo que no entra en la mochila va por buzón con id fijo (recibo:<id>:<n>).
--
-- Productos: Booster de 2× experiencia (1 h, se encadena), Pack de Inicio
-- (una vez), fichas de Re-roll y de Cambio de Bando, y 5 cajas aleatorias. Las
-- probabilidades de las cajas se calculan de los pesos y se muestran antes de
-- comprar; donde Roblox restringe los ítems aleatorios pagos
-- (PolicyService.ArePaidRandomItemsRestricted) no se ofrecen.
-- Modo pruebas: con Id = 0, el creador y los probadores pueden simular.

local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local AparienciaEquipoConfig = require(ReplicatedStorage.Configs.AparienciaEquipoConfig)
local ItemCatalog = require(ReplicatedStorage.Configs.ItemCatalog)
local ItemRarityConfig = require(ReplicatedStorage.Configs.ItemRarityConfig)
local MonetizacionConfig = require(ReplicatedStorage.Configs.MonetizacionConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local Pruebas = require(ReplicatedStorage.Modules.Pruebas)
local DataManager = require(script.Parent.Parent.DataManager)
local LootManager = require(script.Parent.Parent.Combate.LootManager)
local NpcsPrueba = require(script.Parent.Parent.Pruebas.NpcsPrueba)
local Bonos = require(script.Parent.Bonos)

type Respuesta = Types.Respuesta
type ItemInstancia = Types.ItemInstancia

local CFG = MonetizacionConfig
local BANDOS: { [string]: Types.Faccion } = { Rojo = "Rojo", Azul = "Azul", Neutral = "Neutral" }

local ProductosManager = {}

local restringidas: { [Player]: boolean } = {}
local precios: { [number]: number? } = {}
local reintentarPrecio: { [number]: number } = {}
local ultimoUso: { [Player]: number } = {}
local azar = Random.new()
local iniciado = false

local function avisar(player: Player, texto: string, tipo: string?)
	NetworkBridge.Server.FireClient("Notificacion", player, texto, tipo or "Info")
end

local function claveDeId(id: number): string?
	for clave, p in CFG.Productos do
		if p.Id == id and id ~= 0 then
			return clave
		end
	end
	return nil
end

------------------------------------------------------------------------
-- Cajas
------------------------------------------------------------------------

-- Probabilidad (0-1) de cada entrada y de cada rareza, para mostrar.
local function probabilidades(caja: MonetizacionConfig.Caja)
	local total = 0
	for _, e in caja.Contenido do
		total += e.Peso
	end
	local items = {}
	for _, e in caja.Contenido do
		local def = ItemCatalog[e.ItemId]
		table.insert(items, {
			Nombre = if def then def.Nombre else e.ItemId,
			Probabilidad = e.Peso / total,
			Min = e.Min,
			Max = e.Max,
		})
	end
	local rarezas = {}
	if caja.Rarezas then
		local totalR = 0
		for _, peso in caja.Rarezas do
			totalR += peso
		end
		for rareza, peso in caja.Rarezas do
			local def = ItemRarityConfig.Rarezas[rareza :: any]
			table.insert(rarezas, { Nombre = if def then def.Nombre else rareza, Probabilidad = peso / totalR })
		end
		table.sort(rarezas, function(a: any, b: any): boolean
			return a.Probabilidad > b.Probabilidad
		end)
	end
	return { Items = items, Rarezas = rarezas, Tiradas = caja.Tiradas }
end

local function sortear<T>(lista: { T }, peso: (T) -> number): T
	local total = 0
	for _, e in lista do
		total += peso(e)
	end
	local tirada = azar:NextNumber() * total
	for _, e in lista do
		tirada -= peso(e)
		if tirada <= 0 then
			return e
		end
	end
	return lista[#lista]
end

local function abrirCaja(caja: MonetizacionConfig.Caja): { ItemInstancia }
	local salida: { ItemInstancia } = {}
	for _ = 1, caja.Tiradas do
		local e = sortear(caja.Contenido, function(x: MonetizacionConfig.EntradaCaja): number
			return x.Peso
		end)
		local rareza: string? = nil
		local pesosRareza = caja.Rarezas
		if pesosRareza then
			type Peso = { Nombre: string, Peso: number }
			local lista: { Peso } = {}
			for nombre, peso in pesosRareza do
				table.insert(lista, { Nombre = nombre, Peso = peso })
			end
			table.sort(lista, function(a: Peso, b: Peso): boolean
				return a.Nombre < b.Nombre
			end)
			rareza = sortear(lista, function(x: Peso): number
				return x.Peso
			end).Nombre
		end
		local g = LootManager.GenerarItem(e.ItemId, azar:NextInteger(e.Min, e.Max), rareza)
		if g then
			table.insert(salida, {
				Uid = HttpService:GenerateGUID(false),
				ItemId = g.ItemId,
				Cantidad = g.Cantidad,
				Rareza = g.Rareza,
				Meta = g.Meta,
			})
		end
	end
	return salida
end

------------------------------------------------------------------------
-- Entrega (sin pausas: corre dentro de ProcessReceipt antes de guardar)
------------------------------------------------------------------------

-- Nada durable antes de que el recibo esté marcado y guardado.
--
-- Esto **no** manda nada al buzón, a propósito. Antes lo hacía cuando la mochila
-- estaba llena, y el envío al buzón es una escritura durable: si después fallaba
-- el guardado del perfil y el servidor se caía, el recibo quedaba sin marcar.
-- Roblox lo reintentaba en la sesión siguiente, la caja se volvía a sortear
-- (azar sin semilla) y salía un lote **distinto**, con otros ids de buzón que
-- nada deduplica: una compra de Robux, dos lotes de ítems.
--
-- Ahora, si no hay lugar, no se entrega nada y el recibo queda sin consumir:
-- Roblox lo reintenta cuando el jugador haga espacio. El pedido se revisa antes
-- de tocar el perfil, así que no puede quedar a medias.
local function darItem(player: Player, item: ItemInstancia): boolean
	if DataManager.AgregarInstancia(player, item) then
		return true
	end
	warn(`[Productos] no entró {item.ItemId} para {player.UserId} pese al chequeo de lugar`)
	return false
end

-- ¿El jugador ya tiene lo que este producto entrega? `UnaVez` lo declaran cuatro
-- productos: el Pack de Inicio y las **tres skins**, pero el chequeo miraba solo
-- `PackInicio`, así que la tienda ofrecía una skin ya desbloqueada, `comprar` la
-- dejaba pasar y el jugador pagaba Robux por nada (la entrega es idempotente, no
-- duplica la apariencia). Ahora cada tipo sabe cómo responder.
local function yaLoTiene(player: Player, p: MonetizacionConfig.Producto): boolean
	if not p.UnaVez then
		return false
	end
	local datos = DataManager.GetData(player)
	if not datos then
		return false
	end
	if p.Tipo == "Pack" then
		return datos.PackInicio == true
	end
	if p.Tipo == "Skin" and p.Apariencia then
		local lista: { string } = datos.Apariencias or {}
		return table.find(lista, p.Apariencia) ~= nil
	end
	return false
end

-- ¿Entran `cuantos` ítems nuevos? Conservador: no cuenta que algunos podrían
-- apilarse sobre una pila que ya está, porque equivocarse para el otro lado deja
-- una entrega a medias.
local function hayLugar(player: Player, cuantos: number): boolean
	return DataManager.RanurasLibres(player) >= cuantos
end

local function entregar(player: Player, clave: string): boolean
	local p = CFG.Productos[clave]
	if not p or not DataManager.PerfilActivo(player) then
		return false
	end
	if p.Tipo == "Booster" then
		local hasta = DataManager.ExtenderBoosterXp(player, CFG.Booster.Segundos)
		if hasta then
			Bonos.SetBoosterXp(player, hasta, CFG.Booster.Multiplicador)
		end
		avisar(player, "¡Booster de experiencia activo! 2× durante 1 hora.", "Oro")
	elseif p.Tipo == "Pack" then
		-- Todo se arma y se revisa antes de tocar el perfil: lugar en la mochila
		-- y margen para el oro. Si algo no entra, no se entrega nada y el recibo
		-- queda sin consumir para reintentarlo después.
		local lote: { ItemInstancia } = {}
		for _, e in CFG.PackInicio.Items do
			local g = LootManager.GenerarItem(e.ItemId, e.Cantidad, e.Rareza)
			if g then
				table.insert(lote, {
					Uid = HttpService:GenerateGUID(false),
					ItemId = g.ItemId,
					Cantidad = g.Cantidad,
					Rareza = g.Rareza,
					Meta = g.Meta,
				})
			end
		end
		if not hayLugar(player, #lote) then
			avisar(player, `Hacé {#lote} lugares en la mochila y volvé a entrar: el Pack te espera.`, "Error")
			return false
		end
		if not DataManager.AddGold(player, CFG.PackInicio.Oro) then
			avisar(player, "Llegaste al tope de oro: gastá un poco y volvé a entrar.", "Error")
			return false
		end
		DataManager.MarcarPackInicio(player)
		for _, item in lote do
			darItem(player, item)
		end
		avisar(player, "¡Pack de Inicio entregado!", "Oro")
	elseif p.Tipo == "Ficha" and p.Ficha then
		DataManager.AgregarFicha(player, p.Ficha, 1)
		avisar(player, `+1 {p.Nombre}. Usala desde la Tienda.`, "Oro")
	elseif p.Tipo == "Skin" and p.Apariencia then
		-- La skin desbloquea una apariencia para siempre; se usa desde el NPC
		-- Cosméticos (pestaña Visual) y no toca ninguna estadística.
		local apariencia = p.Apariencia
		if not AparienciaEquipoConfig.Apariencias[apariencia] then
			return false
		end
		DataManager.Mutar(player, "Cosmeticos", function(d)
			local lista: { string } = d.Apariencias or {}
			if not table.find(lista, apariencia) then
				table.insert(lista, apariencia)
			end
			d.Apariencias = lista
		end)
		avisar(player, `¡{p.Nombre} desbloqueada! Aplicala en el NPC de Cosméticos.`, "Oro")
	elseif p.Tipo == "Caja" and p.Caja then
		local caja = CFG.Cajas[p.Caja]
		if not caja then
			return false
		end
		local items = abrirCaja(caja)
		if not hayLugar(player, #items) then
			avisar(player, `Hacé {#items} lugares en la mochila y volvé a entrar: la caja te espera.`, "Error")
			return false
		end
		for _, item in items do
			darItem(player, item)
		end
		NetworkBridge.Server.FireClient("TiendaCajaAbierta", player, caja.Nombre, items)
	else
		return false
	end
	return true
end

local function procesarRecibo(recibo: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(recibo.PlayerId)
	if not player or not DataManager.PerfilActivo(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local id = `recibo:{recibo.PurchaseId}`
	if DataManager.ReciboYaProcesado(player, id) then
		-- Ya se entregó; se asegura que esté guardado antes de confirmar.
		return if DataManager.SaveNowAsync(player, 15)
			then Enum.ProductPurchaseDecision.PurchaseGranted
			else Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local clave = claveDeId(recibo.ProductId)
	if not clave then
		-- Producto que ya no está en el catálogo. **No** se concede: conceder
		-- consumiría una compra que no podemos entregar. Queda reintentándose,
		-- que es el lado seguro, pero el problema era que nadie se enteraba: el
		-- único rastro era este warn. Ahora también se lo dice al jugador, así
		-- el reporte llega en vez de quedar en un bucle invisible.
		warn(
			`[Productos] el producto {recibo.ProductId} no está en MonetizacionConfig: `
				.. `la compra de {player.UserId} no se puede entregar y se va a reintentar`
		)
		avisar(player, "Tu compra quedó pendiente: avisale a un administrador.", "Error")
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	-- `PromptProductPurchase` también lo puede disparar el cliente para sí mismo,
	-- así que el tope de "una sola vez" tiene que hacerse cumplir también acá y
	-- no solo en `comprar`. Si ya lo tiene no se entrega de nuevo, pero el recibo
	-- se concede: si no, Roblox lo reintentaría para siempre.
	local producto = CFG.Productos[clave]
	if producto and yaLoTiene(player, producto) then
		warn(`[Productos] {player.UserId} pagó {clave} teniéndolo ya: no se reentrega`)
		avisar(player, `Ya tenías {producto.Nombre}: no se entregó de nuevo.`, "Error")
		DataManager.MarcarRecibo(player, id)
		return if DataManager.SaveNowAsync(player, 15)
			then Enum.ProductPurchaseDecision.PurchaseGranted
			else Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if not entregar(player, clave) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	DataManager.MarcarRecibo(player, id)
	if DataManager.SaveNowAsync(player, 15) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

------------------------------------------------------------------------
-- Tienda (lo que ve el cliente)
------------------------------------------------------------------------

local function precio(id: number): number?
	if id == 0 then
		return nil
	end
	-- Si la consulta falla, no se reintenta hasta dentro de un minuto: así abrir
	-- la tienda no dispara un pedido por producto cada vez.
	if precios[id] == nil and os.clock() >= (reintentarPrecio[id] or 0) then
		local ok, info = pcall(function(): any
			return MarketplaceService:GetProductInfo(id, Enum.InfoType.Product)
		end)
		if ok and typeof(info) == "table" and typeof(info.PriceInRobux) == "number" then
			precios[id] = info.PriceInRobux
		else
			reintentarPrecio[id] = os.clock() + 60
		end
	end
	return precios[id]
end

local function consultarPolitica(player: Player)
	local ok, info = pcall(function(): any
		return PolicyService:GetPolicyInfoForPlayerAsync(player)
	end)
	-- Si no se puede saber, se asume restringido (lo seguro).
	restringidas[player] = not ok or typeof(info) ~= "table" or info.ArePaidRandomItemsRestricted == true
end

local function info(player: Player): Respuesta
	if restringidas[player] == nil then
		consultarPolitica(player)
	end
	local datos = DataManager.GetData(player)
	local simular = Pruebas.Activas() and NpcsPrueba.Permitido(player)
	local lista = {}
	for clave, p in CFG.Productos do
		if p.Tipo == "Caja" and restringidas[player] then
			continue
		end
		local caja = if p.Caja then CFG.Cajas[p.Caja] else nil
		table.insert(lista, {
			Clave = clave,
			Nombre = p.Nombre,
			Descripcion = p.Descripcion,
			Orden = p.Orden,
			Tipo = p.Tipo,
			ALaVenta = p.Id ~= 0,
			Precio = precio(p.Id),
			Simulable = simular and p.Id == 0,
			Agotado = yaLoTiene(player, p),
			Probabilidades = if caja then probabilidades(caja) else nil,
		})
	end
	return NetworkBridge.Ok({
		Productos = lista,
		CajasRestringidas = restringidas[player] == true,
		BoosterHasta = if datos then datos.BoosterXpHasta else nil,
		Ahora = os.time(),
		Fichas = { Reroll = DataManager.Fichas(player, "Reroll"), Bando = DataManager.Fichas(player, "Bando") },
		Reroll = CFG.Reroll,
	})
end

local function comprar(player: Player, clave: string): Respuesta
	local p = CFG.Productos[clave]
	if not p then
		return NetworkBridge.Fail("NOT_FOUND")
	end
	if p.Tipo == "Caja" then
		if restringidas[player] == nil then
			consultarPolitica(player)
		end
		if restringidas[player] then
			avisar(player, "Las cajas no están disponibles en tu país.", "Error")
			return NetworkBridge.Fail("NOT_ALLOWED")
		end
	end
	if yaLoTiene(player, p) then
		avisar(player, `Ya tenés {p.Nombre}: no hace falta comprarlo otra vez.`, "Error")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	if p.Id ~= 0 then
		MarketplaceService:PromptProductPurchase(player, p.Id)
		return NetworkBridge.Ok(nil)
	end
	if Pruebas.Activas() and NpcsPrueba.Permitido(player) then
		local ok = entregar(player, clave)
		return if ok then NetworkBridge.Ok(nil) else NetworkBridge.Fail("INTERNAL_ERROR")
	end
	avisar(player, "Todavía no está a la venta.", "Error")
	return NetworkBridge.Fail("NOT_ALLOWED")
end

-- Re-roll: nueva calidad y nuevos valores de efectos, dentro de la rareza.
local function reroll(player: Player, clave: string): Respuesta
	local item = DataManager.ItemEnRanura(player, clave)
	local def = item and ItemCatalog[item.ItemId]
	if not item or not def or def.Tipo ~= "Equipo" then
		avisar(player, "Elegí un equipo de tu mochila.", "Error")
		return NetworkBridge.Fail("NOT_FOUND")
	end
	if not DataManager.UsarFicha(player, "Reroll") then
		avisar(player, "No tenés fichas de re-roll.", "Error")
		return NetworkBridge.Fail("INSUFFICIENT_FUNDS")
	end
	local rareza = ItemRarityConfig.Rarezas[item.Rareza]
	local base = if rareza then rareza.Multiplicador else 1
	local meta: Types.ItemMeta = if item.Meta then table.clone(item.Meta) else {}
	if meta.Masterpiece == true then
		base *= 1.1
	end
	meta.Mult = math.round(base * azar:NextNumber(CFG.Reroll.MinFactor, CFG.Reroll.MaxFactor) * 100) / 100
	for k in meta do
		local efecto = if string.sub(k, 1, 7) == "Efecto_" then ItemRarityConfig.Efectos[string.sub(k, 8)] else nil
		if efecto then
			meta[k] = azar:NextInteger(efecto.Min, efecto.Max)
		end
	end
	DataManager.SetMetaRanura(player, clave, meta)
	avisar(player, `{def.Nombre}: nueva calidad x{meta.Mult}.`, "Oro")
	return NetworkBridge.Ok(meta)
end

local function cambiarBando(player: Player, bando: Types.Faccion): Respuesta
	if player:GetAttribute("EnGuerra") == true then
		avisar(player, "No podés cambiar de bando durante la Guerra.", "Error")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local datos = DataManager.GetData(player)
	if datos and datos.Faccion == bando then
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	if not DataManager.UsarFicha(player, "Bando") then
		avisar(player, "No tenés fichas de cambio de bando.", "Error")
		return NetworkBridge.Fail("INSUFFICIENT_FUNDS")
	end
	DataManager.SetFaccion(player, bando)
	avisar(player, `Ahora sos del bando {bando}.`, "Oro")
	return NetworkBridge.Ok(nil)
end

------------------------------------------------------------------------
-- Inicio
------------------------------------------------------------------------

function ProductosManager.Init()
	assert(not iniciado, "ProductosManager.Init() se llamó dos veces")
	iniciado = true

	MarketplaceService.ProcessReceipt = procesarRecibo

	DataManager.PerfilCargado:Connect(function(player: Player)
		local datos = DataManager.GetData(player)
		local hasta = datos and datos.BoosterXpHasta
		if hasta and hasta > os.time() then
			Bonos.SetBoosterXp(player, hasta, CFG.Booster.Multiplicador)
		end
		task.spawn(consultarPolitica, player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		restringidas[player] = nil
		ultimoUso[player] = nil
	end)

	local function conEspera(player: Player): boolean
		local ahora = os.clock()
		if ahora - (ultimoUso[player] or -math.huge) < 1 then
			return false
		end
		ultimoUso[player] = ahora
		return true
	end

	NetworkBridge.Server.OnInvoke("TiendaProductos", function(player: Player): Respuesta
		return info(player)
	end)
	NetworkBridge.Server.OnInvoke("TiendaComprarProducto", function(player: Player, clave: unknown): Respuesta
		local c = NetworkBridge.Guard.OneOf(clave, CFG.Productos)
		if not c then
			return NetworkBridge.Fail("INVALID_ARGS")
		end
		if not conEspera(player) then
			return NetworkBridge.Fail("RATE_LIMITED")
		end
		return comprar(player, c)
	end)
	NetworkBridge.Server.OnInvoke("TiendaUsarReroll", function(player: Player, clave: unknown): Respuesta
		local c = NetworkBridge.Guard.String(clave, 6)
		if not c then
			return NetworkBridge.Fail("INVALID_ARGS")
		end
		if not conEspera(player) then
			return NetworkBridge.Fail("RATE_LIMITED")
		end
		return reroll(player, c)
	end)
	NetworkBridge.Server.OnInvoke("TiendaUsarBando", function(player: Player, bando: unknown): Respuesta
		local b = NetworkBridge.Guard.OneOf(bando, BANDOS)
		if not b then
			return NetworkBridge.Fail("INVALID_ARGS")
		end
		if not conEspera(player) then
			return NetworkBridge.Fail("RATE_LIMITED")
		end
		return cambiarBando(player, BANDOS[b])
	end)
end

return ProductosManager
