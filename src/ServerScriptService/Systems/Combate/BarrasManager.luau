--!strict
-- BarrasManager: poner y sacar habilidades de las barras, para cualquier clase
-- con barras (hoy el Chatarrero y el Asesino).
--
-- Vivía en ChatarreroManager cuando el Chatarrero era la única clase de 30, y
-- guardaba una sola lista para todas las clases. Ahora guarda por clase
-- (DataManager.SetBarras) y la regla de qué es una barra válida está en
-- ClassConfig.BarrasDe, que es pura y tiene pruebas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local BarrasVisuales = require(ReplicatedStorage.Modules.BarrasVisuales)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local DataManager = require(script.Parent.Parent.DataManager)
local CombatManager = require(script.Parent.CombatManager)

type Respuesta = Types.Respuesta

local BarrasManager = {}

local ultimoPedido: { [Player]: number } = {}
local ultimoVisual: { [Player]: number } = {}
local iniciado = false

local function avisar(player: Player, texto: string)
	NetworkBridge.Server.FireClient("Notificacion", player, texto, "Error")
end

-- Pone la habilidad si no está, la saca si está.
function BarrasManager.Alternar(player: Player, id: string): Respuesta
	local datos = DataManager.GetData(player)
	local def = datos and ClassConfig.Clases[datos.Clase]
	if not datos or not def or not def.Barras then
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	-- Barras derivadas (Summoner): las arma la invocación activa en sesión;
	-- no hay lista que editar ni guardar (docs/summoner.md H10).
	if def.BarrasDerivadas then
		avisar(player, "Las barras del Summoner las arma la entidad invocada.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local hab: ClassConfig.Habilidad? = nil
	for _, h in def.Habilidades do
		if h.Id == id then
			hab = h
		end
	end
	if not hab then
		return NetworkBridge.Fail("NOT_FOUND")
	end
	-- Sin esto, se podría usar una ulti, sacarla y poner otra lista en su lugar.
	-- La recarga es del jugador y de la habilidad, no del botón: mover una
	-- habilidad no la reinicia.
	if CombatManager.EnRecarga(player, id) then
		avisar(player, "No podés mover una habilidad que está en recarga.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local barras = table.clone(DataManager.Barras(datos))
	local puesto = table.find(barras, id)
	if puesto then
		table.remove(barras, puesto)
	else
		local enCategoria = 0
		for _, otro in barras do
			for _, h in def.Habilidades do
				if h.Id == otro and h.Categoria == hab.Categoria then
					enCategoria += 1
				end
			end
		end
		if enCategoria >= ClassConfig.RanurasPorBarra then
			avisar(player, "Esa barra ya tiene 4 habilidades: sacá una primero.")
			return NetworkBridge.Fail("NOT_ALLOWED")
		end
		table.insert(barras, id)
	end
	DataManager.SetBarras(player, datos.Clase, barras)
	return NetworkBridge.Ok(DataManager.Barras(datos))
end

-- Barras expandibles: edita SOLO la presentación (fila y botón de cada
-- tarjeta). Seguridad:
--   * El jugador y la clase salen de la sesión; el cliente solo manda la
--     clase que cree tener, y si no coincide (cambió de clase con el pedido
--     en vuelo) se rechaza: nunca se guarda en otra clase.
--   * Toda la validación es de BarrasVisuales.Aplicar (pura, con pruebas):
--     filas 1-6, botones 1-16, SkillId de la clase y no del selector, fila 1
--     por bloque de categoría, Visibles 1-6, pedidos repetidos seguros.
--   * Una tarjeta no es un permiso: `CombatManager` sigue rechazando lo no
--     equipado, en recarga, sin maná o no autorizado.
--   * Se guarda con DataManager.Mutar (ProfileStore) y solo se replica al
--     dueño (DataSync, sección Cosmeticos).
function BarrasManager.EditarVisual(player: Player, claseEsperada: string, pedido: BarrasVisuales.Pedido): Respuesta
	local datos = DataManager.GetData(player)
	if not datos then
		return NetworkBridge.Fail("DATA_NOT_LOADED")
	end
	local clase = datos.Clase
	if claseEsperada ~= clase then
		avisar(player, "Cambiaste de clase: ese cambio de barras se descartó.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local mapa = datos.BarrasVisualesPorClase
	local crudo = if typeof(mapa) == "table" then (mapa :: any)[clase] else nil
	local nueva, motivo = BarrasVisuales.Aplicar(clase, crudo, DataManager.Barras(datos), pedido)
	if not nueva then
		local textoMotivo = (BarrasVisuales.Motivos :: { [string]: string })[motivo or ""]
		avisar(player, textoMotivo or "No se pudo cambiar la barra.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	if not DataManager.SetBarrasVisuales(player, clase, nueva) then
		return NetworkBridge.Fail("DATA_NOT_LOADED")
	end
	return NetworkBridge.Ok(nueva)
end

function BarrasManager.Init()
	assert(not iniciado, "BarrasManager.Init() se llamó dos veces")
	iniciado = true

	NetworkBridge.Server.OnInvoke("BarraAlternar", function(player: Player, id: unknown): Respuesta
		local s = NetworkBridge.Guard.String(id, 40)
		if not s then
			return NetworkBridge.Fail("INVALID_ARGS")
		end
		local t = os.clock()
		if t - (ultimoPedido[player] or 0) < 0.2 then
			return NetworkBridge.Fail("RATE_LIMITED")
		end
		ultimoPedido[player] = t
		return BarrasManager.Alternar(player, s)
	end)

	NetworkBridge.Server.OnInvoke(
		"BarraVisualEditar",
		function(
			player: Player,
			clase: unknown,
			accion: unknown,
			a: unknown,
			b: unknown,
			c: unknown,
			d: unknown,
			e: unknown,
			f: unknown
		): Respuesta
			local claseEsperada = NetworkBridge.Guard.String(clase, 40)
			local pedido = BarrasVisuales.LeerPedido(accion, a, b, c, d, e, f)
			if not claseEsperada or not pedido then
				return NetworkBridge.Fail("INVALID_ARGS")
			end
			local t = os.clock()
			if t - (ultimoVisual[player] or 0) < 0.15 then
				return NetworkBridge.Fail("RATE_LIMITED")
			end
			ultimoVisual[player] = t
			return BarrasManager.EditarVisual(player, claseEsperada, pedido)
		end
	)

	Players.PlayerRemoving:Connect(function(player: Player)
		ultimoPedido[player] = nil
		ultimoVisual[player] = nil
	end)
end

return BarrasManager
