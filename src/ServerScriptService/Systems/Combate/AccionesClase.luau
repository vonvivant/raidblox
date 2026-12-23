--!strict
-- AccionesClase: acciones de una clase que no son habilidades del catálogo.
--
-- La primera es el sigilo básico del Asesino: no ocupa barra ni tiene número,
-- y el catálogo sigue teniendo exactamente treinta habilidades. Una sola puerta
-- de red (el remote `AccionClase`) para todas las clases: cada una registra sus
-- acciones acá y el servidor despacha según la clase del jugador, que la saca
-- de su perfil y nunca de lo que mande el cliente.
--
-- Un dato opcional acompaña a la acción (el Arquero manda el índice de la
-- habilidad que tensa). Llega sin tipo: cada manejador lo valida.
--
-- Espera entre pedidos: por defecto una sola para todas las acciones del
-- jugador (0,3 s, la del sigilo). Una acción que se registra con su propia
-- espera lleva un reloj aparte: tensar y cancelar el arco van seguidos y no
-- pueden comerse el uno al otro.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local DataManager = require(script.Parent.Parent.DataManager)

type Manejador = (player: Player, dato: unknown) -> ()

local AccionesClase = {}

local manejadores: { [string]: { [string]: Manejador } } = {}
local esperas: { [string]: { [string]: number } } = {}
local ultimo: { [Player]: number } = {}
local ultimoPorAccion: { [Player]: { [string]: number } } = {}
local iniciado = false

local ESPERA = 0.3 -- s entre pedidos: alternar el sigilo no necesita más

-- Registra una acción para una clase. Una acción con el mismo nombre en otra
-- clase es otra acción.
function AccionesClase.Registrar(clase: string, accion: string, fn: Manejador, espera: number?)
	local deClase = manejadores[clase] or {}
	manejadores[clase] = deClase
	assert(deClase[accion] == nil, `la acción {accion} de {clase} ya estaba registrada`)
	deClase[accion] = fn
	if espera then
		local e = esperas[clase] or {}
		esperas[clase] = e
		e[accion] = espera
	end
end

function AccionesClase.Init()
	assert(not iniciado, "AccionesClase.Init() se llamó dos veces")
	iniciado = true

	NetworkBridge.Server.OnEvent("AccionClase", function(player: Player, accion: unknown, dato: unknown)
		local nombre = NetworkBridge.Guard.String(accion, 24)
		if not nombre then
			return
		end
		local datos = DataManager.GetData(player)
		if not datos then
			return
		end
		local t = os.clock()
		local propia = esperas[datos.Clase] and esperas[datos.Clase][nombre]
		if propia then
			local relojes = ultimoPorAccion[player] or {}
			ultimoPorAccion[player] = relojes
			if t - (relojes[nombre] or 0) < propia then
				return
			end
			relojes[nombre] = t
		else
			if t - (ultimo[player] or 0) < ESPERA then
				return
			end
			ultimo[player] = t
		end
		local deClase = manejadores[datos.Clase]
		local fn = deClase and deClase[nombre]
		if fn then
			fn(player, dato)
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		ultimo[player] = nil
		ultimoPorAccion[player] = nil
	end)
end

return AccionesClase
