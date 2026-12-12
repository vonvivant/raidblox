--!strict
-- SummonerUI: el selector de invocaciones, las órdenes y el modo de la
-- Transferencia Vital del Summoner (docs/summoner.md §4.6, hito H).
--
-- Solo pide: el servidor decide todo. Las invocaciones van por
-- `UsarHabilidad` con su índice (1–4, fuera de las barras); las órdenes y el
-- modo, por `AccionClase`. El objetivo de «Atacar» y «Defender aliado» es el
-- que el jugador tiene seleccionado (o el de la mira, desde CombatClient).
--
-- Sin teclas ni botones del mando nuevos: no pisa ningún atajo existente
-- (las barras usan 1–4, Z/X/C/V, 7–0 e Y/U/H/J; R1 es el modificador del
-- mando). El clic con mira ya da la orden «Atacar» (CombatClient).
--
-- Estado: Implementado sin verificar en Studio.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SummonerConfig = require(ReplicatedStorage.Configs.SummonerConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local UIKit = require(ReplicatedStorage.Modules.UIKit)
local Hud = require(ReplicatedStorage.Modules.Hud)

local jugador = Players.LocalPlayer
local playerGui = jugador:WaitForChild("PlayerGui")

local gui = UIKit.Gui("SummonerUI", 42)
gui.Enabled = false
Hud.Registrar(gui)

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.Size = UDim2.fromOffset(300, 128)
panel.AnchorPoint = Vector2.new(0, 1)
panel.Position = UDim2.new(0, 12, 1, -150)
panel.BackgroundColor3 = Color3.fromRGB(24, 22, 34)
panel.BackgroundTransparency = 0.2
panel.Parent = gui
UIKit.Esquinas(panel, 8)

local NOMBRES: { [string]: string } = {
	PHYSICAL = "Física",
	MAGICAL = "Mágica",
	BUFFER = "Buffer",
	DEBUFFER = "Debuffer",
}
local COLORES: { [string]: Color3 } = {
	PHYSICAL = Color3.fromRGB(150, 90, 50),
	MAGICAL = Color3.fromRGB(90, 120, 230),
	BUFFER = Color3.fromRGB(200, 170, 70),
	DEBUFFER = Color3.fromRGB(120, 60, 150),
}

-- Índice de cada invocación en el catálogo de la clase (el servidor lo usa
-- para encontrarla: el orden es fijo).
local indicePorArquetipo: { [string]: number } = {}
for i, h in SummonerConfig.Habilidades do
	local arq = h.Invoca
	if arq then
		indicePorArquetipo[arq] = i
	end
end

local function objetivoSeleccionado(): Model?
	local resaltado = playerGui:FindFirstChild("ObjetivoRaidBlox")
	if resaltado and resaltado:IsA("Highlight") then
		local a = resaltado.Adornee
		if a and a:IsA("Model") then
			return a
		end
	end
	return nil
end

-- Fila 1: el selector.
local botonesInvocar: { [string]: TextButton } = {}
for i, arq in SummonerConfig.OrdenArquetipos do
	local b =
		UIKit.Boton(panel, NOMBRES[arq], UDim2.fromOffset(68, 30), UDim2.fromOffset(6 + (i - 1) * 73, 6), COLORES[arq])
	b.Name = `Invocar{arq}`
	b.Activated:Connect(function()
		local indice = indicePorArquetipo[arq]
		if indice then
			NetworkBridge.Client.Fire("UsarHabilidad", indice)
		end
	end)
	botonesInvocar[arq] = b
end

-- Filas 2 y 3: las ocho órdenes.
local ORDENES: { { Orden: string, Texto: string } } = {
	{ Orden = "Seguir", Texto = "Seguir" },
	{ Orden = "Atacar", Texto = "Atacar" },
	{ Orden = "DefenderDuenio", Texto = "Defender" },
	{ Orden = "DefenderAliado", Texto = "Def. aliado" },
	{ Orden = "Mantener", Texto = "Mantener" },
	{ Orden = "Pasivo", Texto = "Pasivo" },
	{ Orden = "Volver", Texto = "Volver" },
	{ Orden = "Retirar", Texto = "Retirar" },
}
for i, o in ORDENES do
	local fila = if i <= 4 then 0 else 1
	local col = (i - 1) % 4
	local b = UIKit.Boton(
		panel,
		o.Texto,
		UDim2.fromOffset(68, 24),
		UDim2.fromOffset(6 + col * 73, 42 + fila * 28),
		Color3.fromRGB(50, 50, 70)
	)
	b.Name = `Orden{o.Orden}`
	b.TextSize = 13
	b.Activated:Connect(function()
		local dato: Model? = nil
		if o.Orden == "Atacar" or o.Orden == "DefenderAliado" then
			dato = objetivoSeleccionado()
			if not dato then
				return
			end
		end
		NetworkBridge.Client.Fire("AccionClase", o.Orden, dato)
	end)
end

-- Fila 4: modo de la Transferencia Vital.
local botonModo = UIKit.Boton(panel, "", UDim2.fromOffset(288, 24), UDim2.fromOffset(6, 98), Color3.fromRGB(70, 40, 50))
botonModo.Name = "ModoTransferencia"
botonModo.TextSize = 13

local function modoActual(): string
	local m = jugador:GetAttribute("ModoTransferencia")
	return if m == "Sacrificio" then "Sacrificio" else "Cura"
end

botonModo.Activated:Connect(function()
	NetworkBridge.Client.Fire(
		"AccionClase",
		"ModoTransferencia",
		if modoActual() == "Cura" then "Sacrificio" else "Cura"
	)
end)

local function refrescar()
	gui.Enabled = jugador:GetAttribute("Clase") == "Summoner"
	local activa = jugador:GetAttribute("InvocacionArquetipo")
	for arq, b in botonesInvocar do
		b.BackgroundTransparency = if arq == activa then 0 else 0.45
	end
	botonModo.Text = if modoActual() == "Cura"
		then "Transferencia: dar vida a la entidad (cambiar)"
		else "Transferencia: sacrificar la entidad por maná (cambiar)"
end

jugador:GetAttributeChangedSignal("Clase"):Connect(refrescar)
jugador:GetAttributeChangedSignal("InvocacionArquetipo"):Connect(refrescar)
jugador:GetAttributeChangedSignal("ModoTransferencia"):Connect(refrescar)
refrescar()
