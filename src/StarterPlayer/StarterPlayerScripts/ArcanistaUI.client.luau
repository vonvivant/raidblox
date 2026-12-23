--!strict
-- ArcanistaUI: la barra de Energía Arcana del Arcanista, junto a vida y maná
-- (dentro del marco del jugador, debajo de la experiencia). Solo muestra lo
-- que publica el servidor (atributos EnergiaArcana, EnergiaArcanaEstado,
-- SobrecargaRestante): el cliente no calcula ni guarda energía.
--
-- Al llegar al 100 %: la barra se resalta y suena un aviso breve. Tocar o
-- hacer clic en la barra lista, o R1 + ↓ con mando, pide «Activar Sobrecarga
-- Arcana» (ARC_008) por el remote normal de habilidades: el servidor valida
-- todo (100 %, vivo, sin silencio ni aturdimiento).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local ArcanistaConfig = require(ReplicatedStorage.Configs.ArcanistaConfig)
local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local EventosCliente = require(ReplicatedStorage.Modules.EventosCliente)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)

local jugador = Players.LocalPlayer
local CLASE = ArcanistaConfig.ClaseId
local MORADO = Color3.fromRGB(140, 80, 240)
local AZUL = Color3.fromRGB(80, 150, 255)
local LISTA = Color3.fromRGB(200, 150, 255)

local indiceSobrecarga = 0
for i, h in ClassConfig.Clases[CLASE].Habilidades do
	if h.Id == "ARC_008" then
		indiceSobrecarga = i
	end
end

local hud = jugador:WaitForChild("PlayerGui"):WaitForChild("CombateUI")
local marco = hud:WaitForChild("MarcoJugador") :: Frame
local ALTO_NORMAL = 98
local ALTO_ARCANISTA = 114

local fondo = Instance.new("Frame")
fondo.Name = "EnergiaArcana"
fondo.Position = UDim2.fromOffset(98, 92)
fondo.Size = UDim2.fromOffset(202, 14)
fondo.BackgroundColor3 = Color3.fromRGB(30, 26, 44)
fondo.BorderSizePixel = 0
fondo.Visible = false
local esquinas = Instance.new("UICorner")
esquinas.CornerRadius = UDim.new(0, 4)
esquinas.Parent = fondo
local borde = Instance.new("UIStroke")
borde.Color = LISTA
borde.Thickness = 2
borde.Transparency = 1
borde.Parent = fondo
fondo.Parent = marco

local relleno = Instance.new("Frame")
relleno.Name = "Relleno"
relleno.Size = UDim2.fromScale(0, 1)
relleno.BackgroundColor3 = MORADO
relleno.BorderSizePixel = 0
local esq2 = Instance.new("UICorner")
esq2.CornerRadius = UDim.new(0, 4)
esq2.Parent = relleno
local degradado = Instance.new("UIGradient")
degradado.Color = ColorSequence.new(MORADO, AZUL)
degradado.Parent = relleno
relleno.Parent = fondo

-- Un botón transparente encima: activar con clic o toque cuando está lista.
local boton = Instance.new("TextButton")
boton.Name = "Activar"
boton.Size = UDim2.fromScale(1, 1)
boton.BackgroundTransparency = 1
boton.Font = Enum.Font.GothamBold
boton.TextScaled = true
boton.TextColor3 = Color3.fromRGB(240, 235, 255)
boton.TextStrokeTransparency = 0.6
boton.Text = ""
boton.ZIndex = 3
boton.Parent = fondo

local aviso = Instance.new("Sound")
aviso.Name = "EnergiaLista"
aviso.SoundId = "rbxasset://sounds/electronicpingshort.wav"
aviso.Volume = 0.5
aviso.Parent = SoundService

local estadoAnterior = ""

local function activar()
	if jugador:GetAttribute("EnergiaArcanaEstado") ~= "Lista" or indiceSobrecarga == 0 then
		return
	end
	NetworkBridge.Client.Fire("UsarHabilidad", indiceSobrecarga, nil, nil)
end
boton.Activated:Connect(activar)
EventosCliente.AlternarInterfazClase:Connect(function(panel: string)
	if panel == "SobrecargaArcana" then
		activar()
	end
end)

local function refrescar()
	local esArcanista = jugador:GetAttribute("Clase") == CLASE
	fondo.Visible = esArcanista
	-- El Chamán usa la misma línea extra para su estado (ChamanUI).
	local conLinea = esArcanista or jugador:GetAttribute("Clase") == "Chaman"
	marco.Size = UDim2.fromOffset(310, if conLinea then ALTO_ARCANISTA else ALTO_NORMAL)
	if not esArcanista then
		estadoAnterior = ""
		return
	end
	local pct = jugador:GetAttribute("EnergiaArcana")
	local estado = jugador:GetAttribute("EnergiaArcanaEstado")
	local valor = if typeof(pct) == "number" then math.clamp(pct, 0, 100) else 0
	local e = if typeof(estado) == "string" then estado else "Inactiva"
	if e == "Sobrecarga" then
		local resta = jugador:GetAttribute("SobrecargaRestante")
		relleno.Size = UDim2.fromScale(1, 1)
		boton.Text = `SOBRECARGA {if typeof(resta) == "number" then resta else ""} s`
		borde.Transparency = 0
		borde.Color = AZUL
	elseif e == "Lista" then
		relleno.Size = UDim2.fromScale(1, 1)
		boton.Text = "SOBRECARGA LISTA · activar"
		borde.Transparency = 0
		borde.Color = LISTA
		if estadoAnterior ~= "Lista" then
			aviso:Play()
		end
	else
		relleno.Size = UDim2.fromScale(valor / 100, 1)
		boton.Text = ("Energía Arcana %.2f %%"):format(valor)
		borde.Transparency = 1
	end
	boton.Active = e == "Lista"
	boton.AutoButtonColor = false
	estadoAnterior = e
end

for _, nombre in { "Clase", "EnergiaArcana", "EnergiaArcanaEstado", "SobrecargaRestante" } do
	jugador:GetAttributeChangedSignal(nombre):Connect(refrescar)
end
refrescar()
