--!strict
-- MonturaCliente: montar o desmontar desde cualquier control del cliente
-- (la tecla G y el botón de MonturaChatUI, la pulsación corta de L3 en
-- AccionesRadialUI). Una sola función: no hay dos caminos que puedan
-- divergir. El servidor decide (`MonturaAlternar`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MonetizacionConfig = require(ReplicatedStorage.Configs.MonetizacionConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)

local MonturaCliente = {}

-- La montura que se pediría: la mejor que publica el servidor (pase,
-- compradas, alquiler). El servidor la vuelve a validar.
function MonturaCliente.Preferida(jugador: Player): string
	local mejor = jugador:GetAttribute("MonturaMejor")
	if typeof(mejor) == "string" and MonetizacionConfig.Monturas[mejor] then
		return mejor
	end
	return if jugador:GetAttribute("Pase_MonturaDragon") == true then "Dragon" else "Caballo"
end

function MonturaCliente.Alternar(jugador: Player)
	NetworkBridge.Client.Invoke("MonturaAlternar", MonturaCliente.Preferida(jugador))
end

return MonturaCliente
