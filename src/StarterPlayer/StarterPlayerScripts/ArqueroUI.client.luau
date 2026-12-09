--!strict
-- ArqueroUI: lo que el cliente del Arquero muestra de su Instinto de Cazador.
--
-- Solo visual. El alcance real del ataque básico lo estira el servidor
-- (ArqueroManager, modificador de alcance); acá se muestra el tiempo que
-- queda y se estira la «visión»: la distancia máxima de la cámara, ×1,2
-- durante el Instinto, y vuelve a la de antes al terminar. El servidor nunca
-- lee nada de esto.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ArqueroConfig = require(ReplicatedStorage.Configs.ArqueroConfig)
local UIKit = require(ReplicatedStorage.Modules.UIKit)

local jugador = Players.LocalPlayer
local FACTOR = ArqueroConfig.Balance.Instinto.Factor

local gui = UIKit.Gui("ArqueroUI", 41)
gui.Enabled = false

local texto = UIKit.Texto(gui, "", UDim2.fromOffset(240, 22), UDim2.new(0.5, -120, 1, -176))
texto.Name = "Instinto"
texto.TextColor3 = Color3.fromRGB(150, 230, 140)

-- Zoom de antes del Instinto (nil = no hay Instinto aplicado).
local zoomBase: number? = nil

local function aplicar()
	local hasta = jugador:GetAttribute("InstintoCazadorHasta")
	local resta = if typeof(hasta) == "number" then hasta - Workspace:GetServerTimeNow() else 0
	if resta > 0 then
		if not zoomBase then
			local base = jugador.CameraMaxZoomDistance
			zoomBase = base
			jugador.CameraMaxZoomDistance = base * FACTOR
		end
		gui.Enabled = true
		texto.Text =
			string.format("Instinto de Cazador: alcance +%d %% · %.0f s", math.floor((FACTOR - 1) * 100 + 0.5), resta)
	else
		if zoomBase then
			jugador.CameraMaxZoomDistance = zoomBase
			zoomBase = nil
		end
		gui.Enabled = false
	end
end

jugador:GetAttributeChangedSignal("InstintoCazadorHasta"):Connect(aplicar)
-- Una vez por cuarto de segundo alcanza para el contador.
local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	acumulado += dt
	if acumulado >= 0.25 then
		acumulado = 0
		if gui.Enabled or zoomBase then
			aplicar()
		end
	end
end)
aplicar()
