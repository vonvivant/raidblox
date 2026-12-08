--!strict
-- AsesinoUI: lo que el Asesino necesita ver y apretar además de sus barras.
--
--   * El sigilo básico: tecla B, un botón táctil en móvil y el menú radial
--     de L3 en gamepad (AccionesRadialUI) (lo crea ContextActionService). Solo existe si la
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
local AccionesClaseConfig = require(ReplicatedStorage.Configs.AccionesClaseConfig)
local AsesinoConfig = require(ReplicatedStorage.Configs.AsesinoConfig)
local RadialL3 = require(ReplicatedStorage.Modules.RadialL3)

local jugador = Players.LocalPlayer

-- Las teclas salen de la misma lista que usa el menú radial de L3.
local function tecla(id: string): Enum.KeyCode
	for _, a in AccionesClaseConfig.PorClase.Asesino do
		if a.Id == id and a.Tecla then
			return a.Tecla
		end
	end
	error(`AsesinoUI: la acción {id} no tiene tecla en AccionesClaseConfig`)
end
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
		-- Teclado: B. Táctil: el botón en pantalla. Gamepad: mantener L3
		-- (menú radial, AccionesRadialUI).
		ContextActionService:BindAction(ACCION, alternar, true, tecla("Sigilo"))
		ContextActionService:SetTitle(ACCION, "Sigilo")
		ContextActionService:SetPosition(ACCION, UDim2.new(1, -170, 1, -150))
		enlazada = true
	elseif not esAsesino and enlazada then
		ContextActionService:UnbindAction(ACCION)
		enlazada = false
	end
end

------------------------------------------------------------------------
-- Trampas detectadas (UNTRAP)
------------------------------------------------------------------------

-- Las marcas son piezas LOCALES: las crea este cliente con lo que le mandó el
-- servidor (solo a quien detectó y a su grupo). No se replican a nadie.
local ACCION_DESARMAR = "DesarmarTrampa"
local carpetaMarcas = Instance.new("Folder")
carpetaMarcas.Name = "TrampasDetectadas"
carpetaMarcas.Parent = Workspace.CurrentCamera

type Marca = { Pieza: Part, Posicion: Vector3, Hasta: number, DesarmeDesde: number? }
local marcas: { [string]: Marca } = {}

RadialL3.RegistrarRequisito("DesarmeDisponible", function(): boolean
	local personaje = jugador.Character
	local raiz = personaje and personaje:FindFirstChild("HumanoidRootPart")
	if not raiz or not raiz:IsA("BasePart") then
		return false
	end
	local ahora = Workspace:GetServerTimeNow()
	local alcance = AsesinoConfig.Balance.Desarme.DistanciaDesarme
	for _, marca in marcas do
		if
			marca.DesarmeDesde
			and ahora >= marca.DesarmeDesde
			and ahora < marca.Hasta
			and (raiz.Position - marca.Posicion).Magnitude <= alcance
		then
			return true
		end
	end
	return false
end)

local function desarmar(_n: string, estado: Enum.UserInputState): Enum.ContextActionResult
	if estado == Enum.UserInputState.Begin and UserInputService:GetFocusedTextBox() == nil then
		NetworkBridge.Client.Fire("AccionClase", "Desarmar")
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end

local desarmeEnlazado = false
local function actualizarDesarme()
	local hay = next(marcas) ~= nil and jugador:GetAttribute("Clase") == "Asesino"
	if hay and not desarmeEnlazado then
		-- Teclado: N (G es la montura). Gamepad: menú radial de L3.
		ContextActionService:BindAction(ACCION_DESARMAR, desarmar, true, tecla("Desarmar"))
		ContextActionService:SetTitle(ACCION_DESARMAR, "Desarmar")
		desarmeEnlazado = true
	elseif not hay and desarmeEnlazado then
		ContextActionService:UnbindAction(ACCION_DESARMAR)
		desarmeEnlazado = false
	end
end

NetworkBridge.Client.OnEvent("TrampasDetectadas", function(lista: any)
	if typeof(lista) ~= "table" then
		return
	end
	local vigentes: { [string]: boolean } = {}
	for _, tr in lista do
		if typeof(tr) ~= "table" or typeof(tr.Id) ~= "string" or typeof(tr.Posicion) ~= "Vector3" then
			continue
		end
		vigentes[tr.Id] = true
		local m = marcas[tr.Id]
		if not m then
			local pieza = Instance.new("Part")
			pieza.Shape = Enum.PartType.Cylinder
			pieza.Anchored = true
			pieza.CanCollide = false
			pieza.CanQuery = false
			pieza.CanTouch = false
			pieza.Material = Enum.Material.Neon
			pieza.Color = Color3.fromRGB(230, 60, 50)
			pieza.Transparency = 0.5
			local radio = tonumber(tr.Radio) or 4
			pieza.Size = Vector3.new(0.2, radio * 2, radio * 2)
			pieza.CFrame = CFrame.new(tr.Posicion + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90))
			pieza.Parent = carpetaMarcas
			m = { Pieza = pieza, Posicion = tr.Posicion, Hasta = 0 }
			marcas[tr.Id] = m
		end
		(m :: Marca).Hasta = tonumber(tr.Hasta) or 0
		(m :: Marca).DesarmeDesde = if typeof(tr.DesarmeDesde) == "number" then tr.DesarmeDesde else nil
	end
	for id, m in marcas do
		if not vigentes[id] then
			m.Pieza:Destroy()
			marcas[id] = nil
		end
	end
	actualizarDesarme()
end)

local function vencerMarcas()
	local t = Workspace:GetServerTimeNow()
	local cambio = false
	for id, m in marcas do
		if t > m.Hasta then
			m.Pieza:Destroy()
			marcas[id] = nil
			cambio = true
		end
	end
	if cambio then
		actualizarDesarme()
	end
end

jugador:GetAttributeChangedSignal("Clase"):Connect(actualizarDesarme)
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
	acumulado += dt
	if acumulado < 0.25 then
		return
	end
	acumulado = 0
	-- Las marcas de trampas las ve también el grupo, sea de la clase que sea.
	vencerMarcas()
	if not gui.Enabled then
		return
	end
	pintarSigilo()
	pintarCombos()
end)
