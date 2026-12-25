--!strict
-- Barra de casteo sobre la cabeza (pedido del 25/12).
--
-- Cuando alguien castea, se ve una barra sobre su cabeza que se llena de a
-- poco hasta que sale el hechizo. Vale para todos: el propio jugador, los
-- demás y los NPC. Solo dibuja: el servidor manda "Casteo" (con la duración y
-- el nombre) a los jugadores cercanos, "Accion" cuando sale y "CasteoFin"
-- cuando se corta.
--
-- * Sale:        se llena, destella y se apaga.
-- * Se corta:    se pone roja, dice «Interrumpido», tiembla y se apaga.
-- * Murió:      igual que cortada.
-- * Red perdida: si no llega ni lo uno ni lo otro, se apaga sola al terminar.
--
-- El llenado es un Tween lineal (lo mueve el motor, no un bucle). Un solo
-- Heartbeat actualiza los segundos que faltan, a 10 por segundo.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local VisualConfig = require(ReplicatedStorage.Configs.VisualConfig)
local VfxElementalConfig = require(ReplicatedStorage.Configs.VfxElementalConfig)

local jugador = Players.LocalPlayer
local playerGui = jugador:WaitForChild("PlayerGui")

-- Altura sobre el centro de la cabeza. Con el cartel de [VIP] o título
-- (3,6 studs) la barra va por encima de él.
local ALTURA = 2.7
local ALTURA_CON_TITULO = 4.7
local ANCHO, ALTO = 150, 34 -- píxeles: se lee igual de cerca y de lejos
local DISTANCIA_MAX = 100
local ORO = Color3.fromRGB(255, 200, 70)
local ROJO = Color3.fromRGB(235, 60, 50)
local FONDO = Color3.fromRGB(16, 16, 22)

type Barra = {
	Gui: BillboardGui,
	Grupo: CanvasGroup,
	Relleno: Frame,
	Brillo: Frame,
	Nombre: TextLabel,
	Tiempo: TextLabel,
	Tween: Tween?,
	Inicio: number,
	Fin: number,
	Cerrando: boolean,
	Conexion: RBXScriptConnection?,
	Humanoid: Humanoid?,
}

local barras: { [Model]: Barra } = {}

-- Color del casteo: el del elemento en el Mago Elemental, el círculo mágico
-- de VisualConfig en las demás, y oro si no hay ninguno.
local function colorDe(habId: string): Color3
	local elemento = string.match(habId, "^(%u+)_%d+$")
	local paleta = elemento and (VfxElementalConfig.Paletas :: any)[elemento]
	if paleta and typeof(paleta.Principal) == "Color3" then
		return paleta.Principal
	end
	local visual = VisualConfig[habId]
	if visual and visual.Casteo then
		return visual.Casteo
	end
	return ORO
end

local function anclaDe(modelo: Model): (BasePart?, number)
	local cabeza = modelo:FindFirstChild("Head")
	if cabeza and cabeza:IsA("BasePart") then
		local titulo = cabeza:FindFirstChild("CartelJugador")
		return cabeza, if titulo then ALTURA_CON_TITULO else ALTURA
	end
	-- NPC sin cabeza: arriba de todo el modelo.
	local raiz = modelo.PrimaryPart or modelo:FindFirstChild("HumanoidRootPart")
	if raiz and raiz:IsA("BasePart") then
		return raiz, modelo:GetExtentsSize().Y / 2 + 1.2
	end
	return nil, 0
end

local function esquina(padre: GuiObject, radio: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radio)
	c.Parent = padre
end

local function crearGui(ancla: BasePart, altura: number, color: Color3, nombre: string): Barra
	local gui = Instance.new("BillboardGui")
	gui.Name = "BarraCasteo"
	gui.Adornee = ancla
	gui.Size = UDim2.fromOffset(ANCHO, ALTO)
	gui.StudsOffsetWorldSpace = Vector3.new(0, altura, 0)
	gui.MaxDistance = DISTANCIA_MAX
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false

	-- Todo en un CanvasGroup: el fundido es una sola propiedad.
	local grupo = Instance.new("CanvasGroup")
	grupo.Size = UDim2.fromScale(1, 1)
	grupo.BackgroundTransparency = 1
	grupo.GroupTransparency = 1
	grupo.Parent = gui

	local nombreTxt = Instance.new("TextLabel")
	nombreTxt.Name = "Nombre"
	nombreTxt.BackgroundTransparency = 1
	nombreTxt.Size = UDim2.new(1, 0, 0, 15)
	nombreTxt.Font = Enum.Font.GothamBold
	nombreTxt.TextSize = 13
	nombreTxt.TextColor3 = Color3.new(1, 1, 1)
	nombreTxt.TextStrokeTransparency = 0.35
	nombreTxt.TextTruncate = Enum.TextTruncate.AtEnd
	nombreTxt.Text = nombre
	nombreTxt.Parent = grupo

	local marco = Instance.new("Frame")
	marco.Name = "Marco"
	marco.Position = UDim2.fromOffset(0, 17)
	marco.Size = UDim2.new(1, 0, 0, 13)
	marco.BackgroundColor3 = FONDO
	marco.BackgroundTransparency = 0.15
	marco.ClipsDescendants = true
	marco.Parent = grupo
	esquina(marco, 4)
	local borde = Instance.new("UIStroke")
	borde.Color = color:Lerp(Color3.new(1, 1, 1), 0.35)
	borde.Thickness = 1
	borde.Transparency = 0.2
	borde.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	borde.Parent = marco

	local relleno = Instance.new("Frame")
	relleno.Name = "Relleno"
	relleno.Size = UDim2.fromScale(0, 1)
	relleno.BackgroundColor3 = color
	relleno.BorderSizePixel = 0
	relleno.Parent = marco
	esquina(relleno, 4)
	-- Más claro arriba, como una barra con volumen.
	local degradado = Instance.new("UIGradient")
	degradado.Rotation = 90
	degradado.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, color:Lerp(Color3.new(1, 1, 1), 0.55)),
		ColorSequenceKeypoint.new(0.5, color),
		ColorSequenceKeypoint.new(1, color:Lerp(Color3.new(0, 0, 0), 0.35)),
	})
	degradado.Parent = relleno

	-- La punta que avanza: un brillo en el borde del relleno.
	local brillo = Instance.new("Frame")
	brillo.Name = "Brillo"
	brillo.AnchorPoint = Vector2.new(1, 0.5)
	brillo.Position = UDim2.fromScale(1, 0.5)
	brillo.Size = UDim2.new(0, 10, 1, 4)
	brillo.BackgroundColor3 = Color3.new(1, 1, 1)
	brillo.BorderSizePixel = 0
	brillo.Parent = relleno
	local fundidoBrillo = Instance.new("UIGradient")
	fundidoBrillo.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.15),
	})
	fundidoBrillo.Parent = brillo

	local tiempo = Instance.new("TextLabel")
	tiempo.Name = "Tiempo"
	tiempo.BackgroundTransparency = 1
	tiempo.Size = UDim2.new(1, -6, 1, 0)
	tiempo.TextXAlignment = Enum.TextXAlignment.Right
	tiempo.Font = Enum.Font.GothamBold
	tiempo.TextSize = 11
	tiempo.TextColor3 = Color3.new(1, 1, 1)
	tiempo.TextStrokeTransparency = 0.3
	tiempo.ZIndex = 3
	tiempo.Parent = marco

	gui.Parent = playerGui
	return {
		Gui = gui,
		Grupo = grupo,
		Relleno = relleno,
		Brillo = brillo,
		Nombre = nombreTxt,
		Tiempo = tiempo,
		Tween = nil,
		Inicio = os.clock(),
		Fin = os.clock(),
		Cerrando = false,
		Conexion = nil,
		Humanoid = nil,
	}
end

local function destruir(modelo: Model, b: Barra)
	if barras[modelo] == b then
		barras[modelo] = nil
	end
	if b.Conexion then
		b.Conexion:Disconnect()
	end
	if b.Tween then
		b.Tween:Cancel()
	end
	b.Gui:Destroy()
end

local function apagar(modelo: Model, b: Barra, demora: number)
	b.Cerrando = true
	task.delay(demora, function()
		if b.Gui.Parent == nil then
			return
		end
		TweenService:Create(b.Grupo, TweenInfo.new(0.25), { GroupTransparency = 1 }):Play()
		task.delay(0.3, function()
			destruir(modelo, b)
		end)
	end)
end

-- Salió el hechizo: la barra queda llena, destella y se apaga.
local function completar(modelo: Model)
	local b = barras[modelo]
	if not b or b.Cerrando then
		return
	end
	b.Gui:SetAttribute("Estado", "Completo")
	if b.Tween then
		b.Tween:Cancel()
	end
	b.Relleno.Size = UDim2.fromScale(1, 1)
	b.Tiempo.Text = ""
	b.Brillo.Visible = false
	local color = b.Relleno.BackgroundColor3
	b.Relleno.BackgroundColor3 = Color3.new(1, 1, 1)
	TweenService:Create(b.Relleno, TweenInfo.new(0.2), { BackgroundColor3 = color }):Play()
	apagar(modelo, b, 0.15)
end

-- Se cortó: roja, «Interrumpido» y un temblor corto.
local function interrumpir(modelo: Model)
	local b = barras[modelo]
	if not b or b.Cerrando then
		return
	end
	b.Gui:SetAttribute("Estado", "Interrumpido")
	if b.Tween then
		b.Tween:Cancel()
	end
	b.Relleno.BackgroundColor3 = ROJO
	local degradado = b.Relleno:FindFirstChildOfClass("UIGradient")
	if degradado then
		degradado.Color = ColorSequence.new(ROJO:Lerp(Color3.new(1, 1, 1), 0.3), ROJO:Lerp(Color3.new(0, 0, 0), 0.3))
	end
	b.Brillo.Visible = false
	b.Tiempo.Text = ""
	b.Nombre.Text = "Interrumpido"
	b.Nombre.TextColor3 = Color3.fromRGB(255, 130, 120)
	local marco = b.Relleno.Parent :: GuiObject
	local i = 0
	b.Conexion = RunService.Heartbeat:Connect(function()
		i += 1
		marco.Position = UDim2.fromOffset(if i < 12 then (if i % 2 == 0 then 3 else -3) * (1 - i / 12) else 0, 17)
	end)
	apagar(modelo, b, 0.5)
end

local function empezar(modelo: Model, habId: string, duracion: number, nombre: string)
	local anterior = barras[modelo]
	if anterior then
		destruir(modelo, anterior)
	end
	local ancla, altura = anclaDe(modelo)
	if not ancla then
		return
	end
	local b = crearGui(ancla, altura, colorDe(habId), nombre)
	b.Inicio = os.clock()
	b.Fin = b.Inicio + duracion
	b.Gui:SetAttribute("Estado", "Casteando")
	b.Gui:SetAttribute("Habilidad", habId)
	b.Humanoid = modelo:FindFirstChildOfClass("Humanoid")
	barras[modelo] = b
	TweenService:Create(b.Grupo, TweenInfo.new(0.12), { GroupTransparency = 0 }):Play()
	local tween = TweenService:Create(
		b.Relleno,
		TweenInfo.new(duracion, Enum.EasingStyle.Linear),
		{ Size = UDim2.fromScale(1, 1) }
	)
	b.Tween = tween
	tween:Play()
	b.Tiempo.Text = string.format("%.1f", duracion)
end

-- Un solo bucle: los segundos que faltan (10 por segundo) y la limpieza de
-- barras sin final (red perdida o el modelo se fue).
local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	acumulado += dt
	if acumulado < 0.1 then
		return
	end
	acumulado = 0
	local t = os.clock()
	for modelo, b in barras do
		if b.Cerrando then
			continue
		end
		local ancla = b.Gui.Adornee
		if modelo.Parent == nil or not ancla or not ancla.Parent then
			destruir(modelo, b)
		elseif b.Humanoid and b.Humanoid.Health <= 0 then
			-- Murió casteando: el servidor no manda CasteoFin en ese caso.
			interrumpir(modelo)
		elseif t >= b.Fin + 0.6 then
			completar(modelo)
		else
			b.Tiempo.Text = string.format("%.1f", math.max(0, b.Fin - t))
		end
	end
end)

NetworkBridge.Client.OnEvent("CombateEvento", function(tipo: any, modelo: any, valor: any, extra: any)
	if typeof(modelo) ~= "Instance" or not modelo:IsA("Model") then
		return
	end
	if tipo == "Casteo" and typeof(valor) == "string" then
		local duracion = if typeof(extra) == "table" and typeof(extra.Duracion) == "number"
			then math.clamp(extra.Duracion, 0.1, 30)
			else 1.5
		local nombre = if typeof(extra) == "table" and typeof(extra.Nombre) == "string" then extra.Nombre else ""
		empezar(modelo, valor, duracion, nombre)
	elseif tipo == "Accion" then
		completar(modelo)
	elseif tipo == "CasteoFin" or (tipo == "Estado" and valor == "Aturdido") then
		interrumpir(modelo)
	end
end)
