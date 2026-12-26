--!strict
-- RespiracionUI: barra de aire bajo el agua (atributo `Respiracion` del
-- jugador, 0..1, que pone el servidor). Solo se ve mientras falta aire.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UIKit = require(ReplicatedStorage.Modules.UIKit)

local jugador = Players.LocalPlayer
local gui = UIKit.Gui("Respiracion", 36)

local fondo = Instance.new("Frame")
fondo.Name = "Aire"
fondo.AnchorPoint = Vector2.new(0.5, 0)
fondo.Position = UDim2.new(0.5, 0, 0, 140)
fondo.Size = UDim2.fromOffset(200, 12)
fondo.BackgroundColor3 = Color3.fromRGB(15, 25, 40)
fondo.Visible = false
UIKit.Esquinas(fondo, 5)
fondo.Parent = gui

local barra = Instance.new("Frame")
barra.Size = UDim2.fromScale(1, 1)
barra.BackgroundColor3 = Color3.fromRGB(110, 200, 255)
barra.BorderSizePixel = 0
UIKit.Esquinas(barra, 5)
barra.Parent = fondo

local function refrescar()
	local v = jugador:GetAttribute("Respiracion")
	if typeof(v) == "number" and v == v then
		fondo.Visible = true
		barra.Size = UDim2.fromScale(math.clamp(v, 0, 1), 1)
		barra.BackgroundColor3 = if v < 0.25 then Color3.fromRGB(255, 110, 90) else Color3.fromRGB(110, 200, 255)
	else
		fondo.Visible = false
	end
end

jugador:GetAttributeChangedSignal("Respiracion"):Connect(refrescar)
refrescar()
