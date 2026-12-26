--!strict
-- GuerreroUI: la Furia (0..100) y los combos (0..5) del Guerrero, arriba al
-- centro (no toca la barra principal ni sus clics). Solo lee los atributos
-- `FuriaGuerrero` y `CombosGuerrero` que publica el servidor: el cliente no
-- decide ni guarda nada.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GuerreroConfig = require(ReplicatedStorage.Configs.GuerreroConfig)
local UIKit = require(ReplicatedStorage.Modules.UIKit)

local jugador = Players.LocalPlayer
local B = GuerreroConfig.Balance
local MAX_FURIA = B.Furia.Maximo
local MAX_COMBO = B.Combo.Maximo
local FURIA = Color3.fromRGB(235, 70, 35)
local COMBO = Color3.fromRGB(255, 205, 90)
local APAGADO = Color3.fromRGB(55, 45, 45)

local gui = UIKit.Gui("GuerreroUI", 40)

local marco = Instance.new("Frame")
marco.Name = "FuriaGuerrero"
marco.AnchorPoint = Vector2.new(0.5, 0)
marco.Position = UDim2.new(0.5, 0, 0, 92)
marco.Size = UDim2.fromOffset(260, 40)
marco.BackgroundColor3 = Color3.fromRGB(14, 12, 14)
marco.BackgroundTransparency = 0.25
marco.Active = false
marco.Visible = false
UIKit.Esquinas(marco, 8)
marco.Parent = gui

local etiqueta = Instance.new("TextLabel")
etiqueta.BackgroundTransparency = 1
etiqueta.Position = UDim2.fromOffset(8, 3)
etiqueta.Size = UDim2.fromOffset(60, 16)
etiqueta.Font = Enum.Font.GothamBold
etiqueta.TextSize = 13
etiqueta.TextXAlignment = Enum.TextXAlignment.Left
etiqueta.TextColor3 = FURIA
etiqueta.Text = "Furia"
etiqueta.Parent = marco

local fondo = Instance.new("Frame")
fondo.Position = UDim2.fromOffset(66, 6)
fondo.Size = UDim2.fromOffset(150, 11)
fondo.BackgroundColor3 = APAGADO
fondo.BorderSizePixel = 0
UIKit.Esquinas(fondo, 4)
fondo.Parent = marco

local barra = Instance.new("Frame")
barra.Size = UDim2.fromScale(0, 1)
barra.BackgroundColor3 = FURIA
barra.BorderSizePixel = 0
UIKit.Esquinas(barra, 4)
barra.Parent = fondo

local numero = Instance.new("TextLabel")
numero.BackgroundTransparency = 1
numero.Position = UDim2.fromOffset(220, 3)
numero.Size = UDim2.fromOffset(34, 16)
numero.Font = Enum.Font.GothamBold
numero.TextSize = 13
numero.TextColor3 = Color3.new(1, 1, 1)
numero.Text = "0"
numero.Parent = marco

local pips: { Frame } = {}
for i = 1, MAX_COMBO do
	local p = Instance.new("Frame")
	p.Name = `Combo{i}`
	p.Size = UDim2.fromOffset(26, 9)
	p.Position = UDim2.fromOffset(66 + (i - 1) * 30, 24)
	p.BackgroundColor3 = APAGADO
	p.BorderSizePixel = 0
	UIKit.Esquinas(p, 3)
	p.Parent = marco
	pips[i] = p
end

local function numeroDe(nombre: string, maximo: number): number
	local v = jugador:GetAttribute(nombre)
	return if typeof(v) == "number" and v == v then math.clamp(v, 0, maximo) else 0
end

local function refrescar()
	local es = jugador:GetAttribute("Clase") == GuerreroConfig.ClaseId
	marco.Visible = es
	if not es then
		return
	end
	local f = numeroDe("FuriaGuerrero", MAX_FURIA)
	TweenService:Create(barra, TweenInfo.new(0.15), { Size = UDim2.fromScale(f / MAX_FURIA, 1) }):Play()
	numero.Text = tostring(math.floor(f))
	local c = math.floor(numeroDe("CombosGuerrero", MAX_COMBO))
	for i, p in pips do
		p.BackgroundColor3 = if i <= c then COMBO else APAGADO
	end
end

jugador:GetAttributeChangedSignal("Clase"):Connect(refrescar)
jugador:GetAttributeChangedSignal("FuriaGuerrero"):Connect(refrescar)
jugador:GetAttributeChangedSignal("CombosGuerrero"):Connect(refrescar)
refrescar()
