--!strict
-- AccionesClase: acciones de una clase que no son habilidades del catálogo.
--
-- La primera es el sigilo básico del Asesino: no ocupa barra ni tiene número,
-- y el catálogo sigue teniendo exactamente treinta habilidades. Una sola puerta
-- de red (el remote `AccionClase`) para todas las clases: cada una registra sus
-- acciones acá y el servidor despacha según la clase del jugador, que la saca
-- de su perfil y nunca de lo que mande el cliente.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local DataManager = require(script.Parent.Parent.DataManager)

type Manejador = (player: Player) -> ()

local AccionesClase = {}

local manejadores: { [string]: { [string]: Manejador } } = {}
local ultimo: { [Player]: number } = {}
local iniciado = false

local ESPERA = 0.3 -- s entre pedidos: alternar el sigilo no necesita más

-- Registra una acción para una clase. Una acción con el mismo nombre en otra
-- clase es otra acción.
function AccionesClase.Registrar(clase: string, accion: string, fn: Manejador)
	local deClase = manejadores[clase] or {}
	manejadores[clase] = deClase
	assert(deClase[accion] == nil, `la acción {accion} de {clase} ya estaba registrada`)
	deClase[accion] = fn
end

function AccionesClase.Init()
	assert(not iniciado, "AccionesClase.Init() se llamó dos veces")
	iniciado = true

	NetworkBridge.Server.OnEvent("AccionClase", function(player: Player, accion: unknown)
		local nombre = NetworkBridge.Guard.String(accion, 24)
		if not nombre then
			return
		end
		local t = os.clock()
		if t - (ultimo[player] or 0) < ESPERA then
			return
		end
		ultimo[player] = t
		local datos = DataManager.GetData(player)
		local deClase = datos and manejadores[datos.Clase]
		local fn = deClase and deClase[nombre]
		if fn then
			fn(player)
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		ultimo[player] = nil
	end)
end

return AccionesClase
