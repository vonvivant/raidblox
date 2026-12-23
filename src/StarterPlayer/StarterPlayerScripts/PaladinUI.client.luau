--!strict
-- PaladinUI: el contador de Cargas de Fe (0..5) del Paladín, en cinco
-- segmentos arriba al centro (no toca la barra principal ni sus clics). Lo
-- único que lee es el atributo `FeCargas` que publica el servidor: el
-- cliente no decide ni guarda Fe. Escudos, vínculos y protecciones se ven en
-- el marco del objetivo (Efectos del motor); los rechazos llegan como avisos.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PaladinConfig = require(ReplicatedStorage.Configs.PaladinConfig)
local UIKit = require(ReplicatedStorage.Modules.UIKit)

local jugador = Players.LocalPlayer
local MAX = PaladinConfig.Balance.MaxFe
local DORADO = Color3.fromRGB(255, 210, 90)
local APAGADO = Color3.fromRGB(60, 55, 45)

local gui = UIKit.Gui("PaladinUI", 40)

local marco = Instance.new("Frame")
marco.Name = "CargasFe"
marco.AnchorPoint = Vector2.new(0.5, 0)
marco.Position = UDim2.new(0.5, 0, 0, 92)
marco.Size = UDim2.fromOffset(230, 26)
marco.BackgroundColor3 = Color3.fromRGB(14, 14, 22)
marco.BackgroundTransparency = 0.25
marco.Active = false -- no toma clics
marco.Visible = false
UIKit.Esquinas(marco, 8)
marco.Parent = gui

local etiqueta = Instance.new("TextLabel")
etiqueta.BackgroundTransparency = 1
etiqueta.Size = UDim2.fromOffset(40, 26)
etiqueta.Position = UDim2.fromOffset(6, 0)
etiqueta.Font = Enum.Font.GothamBold
etiqueta.TextScaled = true
etiqueta.TextColor3 = DORADO
etiqueta.Text = "Fe"
etiqueta.Parent = marco

local segmentos: { Frame } = {}
for i = 1, MAX do
	local s = Instance.new("Frame")
	s.Name = `Carga{i}`
	s.Size = UDim2.fromOffset(30, 14)
	s.Position = UDim2.fromOffset(44 + (i - 1) * 36, 6)
	s.BackgroundColor3 = APAGADO
	s.BorderSizePixel = 0
	UIKit.Esquinas(s, 4)
	s.Parent = marco
	segmentos[i] = s
end

local function refrescar()
	local esPaladin = jugador:GetAttribute("Clase") == PaladinConfig.ClaseId
	marco.Visible = esPaladin
	if not esPaladin then
		return
	end
	local n = jugador:GetAttribute("FeCargas")
	local cargas = if typeof(n) == "number" and n == n then math.clamp(math.floor(n), 0, MAX) else 0
	for i, s in segmentos do
		s.BackgroundColor3 = if i <= cargas then DORADO else APAGADO
	end
end

jugador:GetAttributeChangedSignal("Clase"):Connect(refrescar)
jugador:GetAttributeChangedSignal("FeCargas"):Connect(refrescar)
refrescar()
