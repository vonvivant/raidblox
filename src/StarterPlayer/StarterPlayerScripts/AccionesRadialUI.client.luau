--!strict
-- AccionesRadialUI: el botón L3 del gamepad.
--
--   * Pulsación corta (< 0,5 s): montar o desmontar (MonturaCliente, el mismo
--     camino que la tecla G).
--   * Mantener 0,5 s: menú radial con las acciones de clase disponibles
--     (AccionesClaseConfig). Se elige con el stick derecho y se ejecuta al
--     soltar L3; con el stick al centro, soltar cancela.
--   * Mantener sin acciones disponibles: soltar no hace nada (nunca una
--     montura por accidente).
--
-- La lógica es del módulo puro RadialL3 (probado). Lo que se elige viaja por
-- el remote `AccionClase`, como desde el teclado: el servidor valida y decide.
-- Teclado (G, B, N) y móvil (botones en pantalla) no cambian.
--
-- Para otra clase: agregar sus acciones en AccionesClaseConfig y registrar
-- sus manejadores en el servidor. Este archivo no cambia.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local AccionesClaseConfig = require(ReplicatedStorage.Configs.AccionesClaseConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local RadialL3 = require(ReplicatedStorage.Modules.RadialL3)
local MonturaCliente = require(ReplicatedStorage.Modules.MonturaCliente)
local UIKit = require(ReplicatedStorage.Modules.UIKit)

type Accion = AccionesClaseConfig.Accion

local jugador = Players.LocalPlayer
local R = AccionesClaseConfig.Radial
local estado = RadialL3.Nuevo()

-- Las acciones que se ofrecen ahora, para la clase actual.
local function disponibles(): { Accion }
	local clase = jugador:GetAttribute("Clase")
	local lista = if typeof(clase) == "string" then AccionesClaseConfig.PorClase[clase] else nil
	if not lista then
		return {}
	end
	-- Requisitos de interfaz: atributos LOCALES del jugador (los escribe la
	-- interfaz de la clase; por ejemplo AsesinoUI, «TrampasDetectadas»).
	local hay: { [string]: boolean } = {}
	for _, a in lista do
		local r = a.Requiere
		if r then
			hay[r] = jugador:GetAttribute(r) == true
		end
	end
	return RadialL3.Disponibles(lista, hay, function(a: Accion): string?
		return a.Requiere
	end)
end

------------------------------------------------------------------------
-- Menú
------------------------------------------------------------------------

local gui = UIKit.Gui("AccionesRadialUI", 70)
gui.Enabled = false

local centro = Instance.new("Frame")
centro.AnchorPoint = Vector2.new(0.5, 0.5)
centro.Position = UDim2.fromScale(0.5, 0.5)
centro.Size = UDim2.fromOffset(300, 300)
centro.BackgroundTransparency = 1
centro.Parent = gui

local ayuda =
	UIKit.Texto(centro, "Stick derecho para elegir · soltá L3", UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 139))
ayuda.TextXAlignment = Enum.TextXAlignment.Center

local opciones: { Accion } = {}
local botones: { TextLabel } = {}
local elegida: number? = nil

local function pintar()
	for i, b in botones do
		b.BackgroundColor3 = if i == elegida then Color3.fromRGB(120, 70, 170) else Color3.fromRGB(35, 30, 45)
	end
	ayuda.Text = if elegida
		then `Soltá L3: {opciones[elegida :: number].Nombre}`
		else "Stick derecho para elegir · centro cancela"
end

local function abrir()
	opciones = disponibles()
	for _, b in botones do
		b:Destroy()
	end
	table.clear(botones)
	local n = #opciones
	for i, a in opciones do
		-- Misma geometría que RadialL3.Sector: la 1 arriba, en sentido horario.
		local angulo = (i - 1) * 2 * math.pi / n
		local b = Instance.new("TextLabel")
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.Position = UDim2.new(0.5, math.sin(angulo) * 100, 0.5, -math.cos(angulo) * 100)
		b.Size = UDim2.fromOffset(120, 44)
		b.Text = `{a.Icono} {a.Nombre}`
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = Enum.Font.GothamBold
		b.TextScaled = true
		b.Parent = centro
		UIKit.Esquinas(b, 8)
		table.insert(botones, b)
	end
	elegida = nil
	pintar()
	gui.Enabled = true
	-- Mientras el menú está abierto, el stick derecho elige (y no mueve la
	-- cámara).
	ContextActionService:BindActionAtPriority(
		"RadialStick",
		function(_, _e: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
			local nueva = RadialL3.Sector(#opciones, input.Position.X, input.Position.Y, R.ZonaMuerta)
			if nueva ~= elegida then
				elegida = nueva
				pintar()
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.Thumbstick2
	)
end

local function cerrar()
	gui.Enabled = false
	elegida = nil
	ContextActionService:UnbindAction("RadialStick")
end

------------------------------------------------------------------------
-- L3
------------------------------------------------------------------------

local function ahora(): number
	return os.clock()
end

ContextActionService:BindActionAtPriority("RadialL3", function(_, e: Enum.UserInputState): Enum.ContextActionResult
	if e == Enum.UserInputState.Begin then
		if UserInputService:GetFocusedTextBox() == nil then
			RadialL3.Presionar(estado, ahora())
		end
	elseif e == Enum.UserInputState.End then
		local resultado = RadialL3.Soltar(estado, ahora(), R.Umbral, elegida)
		local accion = if elegida then opciones[elegida :: number] else nil
		cerrar()
		if resultado == "Montura" then
			MonturaCliente.Alternar(jugador)
		elseif resultado == "Accion" and accion then
			NetworkBridge.Client.Fire("AccionClase", accion.Id)
		end
	elseif e == Enum.UserInputState.Cancel then
		RadialL3.Cancelar(estado)
		cerrar()
	end
	return Enum.ContextActionResult.Sink
end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonL3)

RunService.Heartbeat:Connect(function()
	if not estado.Presionado then
		return
	end
	-- Escribir en el chat o cambiar de clase interrumpe sin ejecutar nada.
	if UserInputService:GetFocusedTextBox() ~= nil then
		RadialL3.Cancelar(estado)
		cerrar()
		return
	end
	if RadialL3.Tick(estado, ahora(), R.Umbral, #disponibles() > 0) then
		abrir()
	end
end)

jugador:GetAttributeChangedSignal("Clase"):Connect(function()
	RadialL3.Cancelar(estado)
	cerrar()
end)
