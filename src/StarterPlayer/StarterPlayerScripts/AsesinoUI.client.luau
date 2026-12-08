--!strict
-- AsesinoUI: lo que el Asesino necesita ver y apretar además de sus barras.
--
--   * El sigilo básico: tecla B, botón del stick izquierdo en gamepad, y un
--     botón táctil en móvil (lo crea ContextActionService). Solo existe si la
--     clase es Asesino.
--   * Los puntos de combo y el estado del sigilo, leídos de atributos que
--     escribe el servidor. Esta interfaz no crea puntos ni pide nada: muestra.
--
-- La apariencia es provisional y funcional: el diseño definitivo de la
-- interfaz es del diseñador (docs/asesino.md, sección 8 de la integración).

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local UIKit = require(ReplicatedStorage.Modules.UIKit)

local jugador = Players.LocalPlayer
local ACCION = "SigiloAsesino"
local MAX_PIPS = 5

------------------------------------------------------------------------
-- Interfaz
------------------------------------------------------------------------

local gui = UIKit.Gui("AsesinoUI", 41)
gui.Enabled = false

local marco = Instance.new("Frame")
marco.Name = "Asesino"
marco.AnchorPoint = Vector2.new(0.5, 1)
marco.Position = UDim2.new(0.5, 0, 1, -150)
marco.Size = UDim2.fromOffset(220, 46)
marco.BackgroundTransparency = 1
marco.Parent = gui

local pips: { Frame } = {}
for i = 1, MAX_PIPS do
	local pip = Instance.new("Frame")
	pip.Name = `Combo{i}`
	pip.Size = UDim2.fromOffset(26, 12)
	pip.Position = UDim2.fromOffset(20 + (i - 1) * 38, 0)
	pip.BackgroundColor3 = Color3.fromRGB(45, 40, 55)
	pip.BorderSizePixel = 0
	pip.Parent = marco
	UIKit.Esquinas(pip, 4)
	pips[i] = pip
end

local estadoSigilo = UIKit.Texto(marco, "", UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 18))
estadoSigilo.Name = "Sigilo"
estadoSigilo.TextColor3 = Color3.fromRGB(190, 170, 230)

local function pintarCombos()
	local puntos = jugador:GetAttribute("Combos")
	local hasta = jugador:GetAttribute("CombosHasta")
	local n = if typeof(puntos) == "number" then puntos else 0
	-- Vencidos en el servidor: la interfaz no espera a que llegue el cero.
	if typeof(hasta) == "number" and Workspace:GetServerTimeNow() > hasta then
		n = 0
	end
	for i, pip in pips do
		pip.BackgroundColor3 = if i <= n then Color3.fromRGB(235, 70, 80) else Color3.fromRGB(45, 40, 55)
	end
end

local function pintarSigilo()
	local modo = jugador:GetAttribute("Sigilo")
	local hasta = jugador:GetAttribute("SigiloHasta")
	if typeof(modo) ~= "string" then
		estadoSigilo.Text = "B: sigilo"
		estadoSigilo.TextTransparency = 0.45
		return
	end
	local resta = if typeof(hasta) == "number" then math.max(0, hasta - Workspace:GetServerTimeNow()) else 0
	local nombre = if modo == "Vanish" then "Vanish" elseif modo == "Basico" then "En las sombras" else "Invisible"
	estadoSigilo.Text = `{nombre} · {math.ceil(resta)} s`
	estadoSigilo.TextTransparency = 0
end

------------------------------------------------------------------------
-- La acción
------------------------------------------------------------------------

local function alternar(_nombre: string, estado: Enum.UserInputState): Enum.ContextActionResult
	if estado ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	if UserInputService:GetFocusedTextBox() ~= nil then
		return Enum.ContextActionResult.Pass -- escribiendo en el chat
	end
	NetworkBridge.Client.Fire("AccionClase", "Sigilo")
	return Enum.ContextActionResult.Sink
end

local enlazada = false
local function actualizarClase()
	local esAsesino = jugador:GetAttribute("Clase") == "Asesino"
	gui.Enabled = esAsesino
	if esAsesino and not enlazada then
		ContextActionService:BindAction(ACCION, alternar, true, Enum.KeyCode.B, Enum.KeyCode.ButtonL3)
		ContextActionService:SetTitle(ACCION, "Sigilo")
		ContextActionService:SetPosition(ACCION, UDim2.new(1, -170, 1, -150))
		enlazada = true
	elseif not esAsesino and enlazada then
		ContextActionService:UnbindAction(ACCION)
		enlazada = false
	end
end

jugador:GetAttributeChangedSignal("Clase"):Connect(actualizarClase)
jugador:GetAttributeChangedSignal("Combos"):Connect(pintarCombos)
jugador:GetAttributeChangedSignal("Sigilo"):Connect(pintarSigilo)
actualizarClase()
pintarCombos()
pintarSigilo()

-- Las cuentas regresivas: cuatro veces por segundo alcanza para un número
-- entero de segundos, y no hace falta hacerlo en cada cuadro.
local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	if not gui.Enabled then
		return
	end
	acumulado += dt
	if acumulado < 0.25 then
		return
	end
	acumulado = 0
	pintarSigilo()
	pintarCombos()
end)
