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
local GuiService = game:GetService("GuiService")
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
local mando: Enum.UserInputType? = nil

local function admiteEntrada(): boolean
	local personaje = jugador.Character
	local humanoide = personaje and personaje:FindFirstChildOfClass("Humanoid")
	return humanoide ~= nil
		and humanoide.Health > 0
		and not GuiService.MenuIsOpen
		and UserInputService:GetFocusedTextBox() == nil
end

-- Las acciones que se ofrecen ahora, para la clase actual.
local function disponibles(): { Accion }
	local clase = jugador:GetAttribute("Clase")
	local lista = if typeof(clase) == "string" then AccionesClaseConfig.PorClase[clase] else nil
	if not lista then
		return {}
	end
	return RadialL3.Disponibles(lista, function(a: Accion): string?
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

local function accionElegida(): Accion?
	local accion = if elegida then opciones[elegida] else nil
	return if accion and RadialL3.Cumple(accion.Requiere) then accion else nil
end

local function pintar()
	local hay = false
	for i, b in botones do
		b.Visible = RadialL3.Cumple(opciones[i].Requiere)
		hay = hay or b.Visible
		b.BackgroundColor3 = if i == elegida then Color3.fromRGB(120, 70, 170) else Color3.fromRGB(35, 30, 45)
	end
	local accion = accionElegida()
	ayuda.Text = if accion
		then `Soltá L3: {accion.Nombre}`
		elseif hay then "Stick derecho para elegir · centro cancela"
		else "Sin acciones disponibles"
end

local function abrir(dispositivo: Enum.UserInputType)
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
	if n == 0 then
		return
	end
	-- La posición que ya usaba la cámara al abrir no elige una acción.
	local centrado = true
	for _, entrada in UserInputService:GetGamepadState(dispositivo) do
		if entrada.KeyCode == Enum.KeyCode.Thumbstick2 then
			centrado = RadialL3.Centrado(entrada.Position.X, entrada.Position.Y, R.ZonaMuerta)
			break
		end
	end
	-- Mientras el menú está abierto, el stick derecho elige (y no mueve la
	-- cámara).
	ContextActionService:BindActionAtPriority(
		"RadialStick",
		function(_, e: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
			if input.UserInputType ~= dispositivo then
				return Enum.ContextActionResult.Pass
			end
			local p = input.Position
			if e == Enum.UserInputState.End or e == Enum.UserInputState.Cancel then
				elegida = nil
				centrado = e == Enum.UserInputState.End
			elseif centrado then
				elegida = RadialL3.Sector(#opciones, p.X, p.Y, R.ZonaMuerta)
			else
				centrado = RadialL3.Centrado(p.X, p.Y, R.ZonaMuerta)
				return Enum.ContextActionResult.Pass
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
	mando = nil
	ContextActionService:UnbindAction("RadialStick")
end

local function cancelar()
	RadialL3.Cancelar(estado)
	cerrar()
end

------------------------------------------------------------------------
-- L3
------------------------------------------------------------------------

local function ahora(): number
	return os.clock()
end

ContextActionService:BindActionAtPriority(
	"RadialL3",
	function(_, e: Enum.UserInputState, entrada: InputObject): Enum.ContextActionResult
		if e == Enum.UserInputState.Begin then
			if not estado.Presionado and admiteEntrada() then
				RadialL3.Presionar(estado, ahora())
				mando = entrada.UserInputType
			end
		elseif e == Enum.UserInputState.End and entrada.UserInputType == mando then
			if not admiteEntrada() then
				cancelar()
				return Enum.ContextActionResult.Sink
			end
			local accion = accionElegida()
			local resultado = RadialL3.Soltar(estado, ahora(), R.Umbral, if accion then elegida else nil)
			cerrar()
			if resultado == "Montura" then
				MonturaCliente.Alternar(jugador)
			elseif resultado == "Accion" and accion then
				NetworkBridge.Client.Fire("AccionClase", accion.Id)
			end
		elseif e == Enum.UserInputState.Cancel then
			cancelar()
		end
		return Enum.ContextActionResult.Sink
	end,
	false,
	Enum.ContextActionPriority.High.Value,
	Enum.KeyCode.ButtonL3
)

RunService.Heartbeat:Connect(function()
	local dispositivo = mando
	if not estado.Presionado or not dispositivo then
		return
	end
	if not admiteEntrada() then
		cancelar()
		return
	end
	if RadialL3.Tick(estado, ahora(), R.Umbral) then
		abrir(dispositivo)
	elseif estado.Abierto then
		pintar()
	end
end)

UserInputService.GamepadDisconnected:Connect(function(dispositivo)
	if dispositivo == mando then
		cancelar()
	end
end)
UserInputService.WindowFocusReleased:Connect(cancelar)
UserInputService.TextBoxFocused:Connect(cancelar)
GuiService.MenuOpened:Connect(cancelar)
jugador.CharacterRemoving:Connect(cancelar)
jugador:GetAttributeChangedSignal("Clase"):Connect(cancelar)
