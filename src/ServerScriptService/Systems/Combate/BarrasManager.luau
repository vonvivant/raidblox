--!strict
-- BarrasManager: gestiona únicamente la disposición visual del HUD.
-- Todas las habilidades de cada clase están disponibles automáticamente;
-- no hay botón, remote, lista ni límite de equipamiento manual.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local BarrasVisuales = require(ReplicatedStorage.Modules.BarrasVisuales)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local DataManager = require(script.Parent.Parent.DataManager)

type Respuesta = Types.Respuesta

local BarrasManager = {}

local ultimoVisual: { [Player]: number } = {}
local iniciado = false

local function avisar(player: Player, texto: string)
	NetworkBridge.Server.FireClient("Notificacion", player, texto, "Error")
end

-- Barras expandibles: edita SOLO la presentación (fila y botón de cada
-- tarjeta). Seguridad:
--   * El jugador y la clase salen de la sesión; el cliente solo manda la
--     clase que cree tener, y si no coincide (cambió de clase con el pedido
--     en vuelo) se rechaza: nunca se guarda en otra clase.
--   * Toda la validación es de BarrasVisuales.Aplicar (pura, con pruebas):
--     filas 1-6, botones 1-16, SkillId propio o referencia a poción
--     real del catálogo e inventario (nunca el selector),
--     Visibles 1-6, pedidos repetidos seguros.
--   * Una tarjeta ubica una habilidad o una poción del inventario. El servidor sigue
--     validando maná, recargas y requisitos propios; no hay equipamiento.
--   * Se guarda con DataManager.Mutar (ProfileStore) y solo se replica al
--     dueño (DataSync, sección Cosmeticos).
function BarrasManager.EditarVisual(player: Player, claseEsperada: string, pedido: BarrasVisuales.Pedido): Respuesta
	local datos = DataManager.GetData(player)
	if not datos then
		return NetworkBridge.Fail("DATA_NOT_LOADED")
	end
	-- Clave de vista: la clase, o "MagoElemental/<ELEMENTO>" (una disposición
	-- por elemento). Si el cliente pidió con otra (cambió de clase o de
	-- elemento con el pedido en vuelo), se descarta: nunca se guarda en otra.
	local clase = DataManager.ClaveBarras(datos)
	if claseEsperada ~= clase then
		avisar(player, "Cambiaste de clase o de elemento: ese cambio de barras se descartó.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	-- Asignar una poción crea un acceso rápido, NO añade objetos al
	-- inventario. El servidor exige que el jugador tenga al menos una al
	-- momento de crear el acceso; después puede permanecer con cantidad 0.
	-- Mover/quitar una tarjeta existente no exige todavía tener unidades.
	if pedido.Accion == "Asignar" or pedido.Accion == "AsignarVacia" or pedido.Accion == "ColocarPrimera" then
		local itemId = BarrasVisuales.PocionDeTarjeta(pedido.SkillId)
		if itemId then
			local existe = false
			local inventario = datos.Inventario
			if typeof(inventario) == "table" and typeof(inventario.Slots) == "table" then
				for _, item in inventario.Slots do
					if
						typeof(item) == "table"
						and item.ItemId == itemId
						and typeof(item.Cantidad) == "number"
						and item.Cantidad > 0
					then
						existe = true
						break
					end
				end
			end
			if not existe then
				avisar(player, (BarrasVisuales.Motivos :: { [string]: string }).POCION)
				return NetworkBridge.Fail("NOT_ALLOWED")
			end
		end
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
		ultimoVisual[player] = nil
	end)
end

return BarrasManager
