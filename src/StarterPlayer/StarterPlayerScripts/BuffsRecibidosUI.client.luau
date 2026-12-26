--!strict
-- BuffsRecibidosUI: la ventana de buffs recibidos (pedido del 25/12). Muestra
-- con su ícono y su tiempo cada efecto que tiene tu personaje: los del
-- Profeta (tuyos, de otro Profeta o de cualquiera) con el ícono de su
-- habilidad; los demás con un ícono genérico (verde si es bueno, rojo si es
-- malo). Pasando el mouse (o tocando) se ve el nombre.
--
-- Solo muestra lo que publica el servidor en el atributo `Efectos` del
-- personaje; no decide nada. Se mueve arrastrando su título.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local IconosHabilidad = require(ReplicatedStorage.Modules.IconosHabilidad)
local UIKit = require(ReplicatedStorage.Modules.UIKit)

local jugador = Players.LocalPlayer
local TAM = 34
local POR_FILA = 10

local gui = UIKit.Gui("BuffsRecibidos", 35)

local marco = Instance.new("Frame")
marco.Name = "BuffsRecibidos"
marco.Position = UDim2.fromOffset(12, 150)
marco.Size = UDim2.fromOffset(POR_FILA * (TAM + 4) + 8, 22)
marco.AutomaticSize = Enum.AutomaticSize.Y
marco.BackgroundColor3 = Color3.fromRGB(12, 12, 18)
marco.BackgroundTransparency = 0.35
marco.Visible = false
UIKit.Esquinas(marco, 6)
marco.Parent = gui

local titulo = Instance.new("TextLabel")
titulo.Name = "Titulo"
titulo.BackgroundTransparency = 1
titulo.Size = UDim2.new(1, -8, 0, 18)
titulo.Position = UDim2.fromOffset(6, 2)
titulo.Font = Enum.Font.GothamBold
titulo.TextSize = 12
titulo.TextXAlignment = Enum.TextXAlignment.Left
titulo.TextColor3 = Color3.fromRGB(255, 225, 140)
titulo.Text = "Buffs recibidos"
titulo.Active = true
titulo.Parent = marco

local grilla = Instance.new("Frame")
grilla.Name = "Grilla"
grilla.BackgroundTransparency = 1
grilla.Position = UDim2.fromOffset(4, 22)
grilla.Size = UDim2.new(1, -8, 0, 0)
grilla.AutomaticSize = Enum.AutomaticSize.Y
grilla.Parent = marco
local layout = Instance.new("UIGridLayout")
layout.CellSize = UDim2.fromOffset(TAM, TAM + 12)
layout.CellPadding = UDim2.fromOffset(4, 2)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = grilla
local relleno = Instance.new("UIPadding")
relleno.PaddingBottom = UDim.new(0, 4)
relleno.Parent = marco

local ayuda = Instance.new("TextLabel")
ayuda.Name = "Ayuda"
ayuda.Visible = false
ayuda.AutomaticSize = Enum.AutomaticSize.XY
ayuda.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
ayuda.BackgroundTransparency = 0.1
ayuda.TextColor3 = Color3.new(1, 1, 1)
ayuda.Font = Enum.Font.GothamMedium
ayuda.TextSize = 13
ayuda.ZIndex = 20
local pad = Instance.new("UIPadding")
pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom =
	UDim.new(0, 6), UDim.new(0, 6), UDim.new(0, 3), UDim.new(0, 3)
pad.Parent = ayuda
ayuda.Parent = gui

type Efecto = { Nombre: string, Hasta: number, Bueno: boolean }

local function leer(texto: any): { Efecto }
	local salida: { Efecto } = {}
	if typeof(texto) ~= "string" then
		return salida
	end
	for parte in string.gmatch(texto, "[^;]+") do
		local nombre, hasta, bueno = string.match(parte, "^([^|]+)|([^|]+)|([BD])")
		local h = tonumber(hasta)
		if nombre and h then
			-- "Nombre · Disipable N": el ícono va por el nombre limpio.
			local limpio = string.match(nombre, "^(.-) · Disipable") or nombre
			table.insert(salida, { Nombre = limpio, Hasta = h, Bueno = bueno == "B" })
		end
	end
	-- Buenos primero, después por lo que les queda.
	table.sort(salida, function(a, b)
		if a.Bueno ~= b.Bueno then
			return a.Bueno
		end
		return a.Hasta < b.Hasta
	end)
	return salida
end

local function formato(s: number): string
	if s >= 60 then
		return `{math.floor(s / 60)}m`
	end
	return `{math.max(0, math.floor(s))}s`
end

local celdas: { [string]: { Marco: Frame, Tiempo: TextLabel, Hasta: number } } = {}
local actuales: { Efecto } = {}

local function mostrarAyuda(texto: string, pos: Vector2)
	ayuda.Text = texto
	ayuda.Position = UDim2.fromOffset(pos.X + 14, pos.Y + 10)
	ayuda.Visible = true
end

local function celda(e: Efecto, orden: number)
	local clave = e.Nombre
	local x = celdas[clave]
	if not x then
		local m = Instance.new("Frame")
		m.Name = "Buff"
		m.BackgroundTransparency = 1
		m.Active = true
		local icono = Instance.new("Frame")
		icono.Name = "Caja"
		icono.BackgroundTransparency = 1
		icono.Size = UDim2.fromOffset(TAM, TAM)
		icono.Parent = m
		local id = IconosHabilidad.IdPorNombre(e.Nombre)
		if not (id and IconosHabilidad.Pintar(icono, id)) then
			IconosHabilidad.PintarGenerico(icono, e.Nombre, e.Bueno)
		end
		local tiempo = Instance.new("TextLabel")
		tiempo.Name = "Tiempo"
		tiempo.BackgroundTransparency = 1
		tiempo.Position = UDim2.fromOffset(0, TAM)
		tiempo.Size = UDim2.fromOffset(TAM, 12)
		tiempo.Font = Enum.Font.GothamMedium
		tiempo.TextSize = 11
		tiempo.TextColor3 = Color3.fromRGB(230, 230, 230)
		tiempo.Parent = m
		m.MouseEnter:Connect(function()
			mostrarAyuda(e.Nombre, UserInputService:GetMouseLocation())
		end)
		m.MouseLeave:Connect(function()
			ayuda.Visible = false
		end)
		m.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch then
				mostrarAyuda(e.Nombre, Vector2.new(input.Position.X, input.Position.Y))
				task.delay(2, function()
					ayuda.Visible = false
				end)
			end
		end)
		m.Parent = grilla
		x = { Marco = m, Tiempo = tiempo, Hasta = e.Hasta }
		celdas[clave] = x
	end
	x.Hasta = e.Hasta
	x.Marco.LayoutOrder = orden
end

local function redibujar()
	local personaje = jugador.Character
	actuales = leer(personaje and personaje:GetAttribute("Efectos"))
	local vistos: { [string]: boolean } = {}
	for i, e in actuales do
		vistos[e.Nombre] = true
		celda(e, i)
	end
	for clave, x in celdas do
		if not vistos[clave] then
			x.Marco:Destroy()
			celdas[clave] = nil
		end
	end
	marco.Visible = #actuales > 0
	if not marco.Visible then
		ayuda.Visible = false
	end
end

local conexion: RBXScriptConnection? = nil
local function engancharPersonaje(personaje: Model?)
	if conexion then
		conexion:Disconnect()
		conexion = nil
	end
	if personaje then
		conexion = personaje:GetAttributeChangedSignal("Efectos"):Connect(redibujar)
	end
	redibujar()
end
jugador.CharacterAdded:Connect(engancharPersonaje)
engancharPersonaje(jugador.Character)

-- Tiempos: 4 veces por segundo, sin rearmar nada.
local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	acumulado += dt
	if acumulado < 0.25 or not marco.Visible then
		return
	end
	acumulado = 0
	local t = Workspace:GetServerTimeNow()
	local vencio = false
	for _, x in celdas do
		local resto = x.Hasta - t
		x.Tiempo.Text = formato(resto)
		x.Tiempo.TextColor3 = if resto < 10 then Color3.fromRGB(255, 150, 120) else Color3.fromRGB(230, 230, 230)
		if resto <= 0 then
			vencio = true
		end
	end
	if vencio then
		redibujar()
	end
end)

-- Arrastrar por el título (mouse o dedo), siempre dentro de la pantalla.
local arrastrando: InputObject? = nil
local inicio = Vector2.zero
local origen = UDim2.new()
titulo.InputBegan:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		arrastrando = input
		inicio = Vector2.new(input.Position.X, input.Position.Y)
		origen = marco.Position
	end
end)
UserInputService.InputChanged:Connect(function(input: InputObject)
	if not arrastrando then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.MouseMovement and input ~= arrastrando then
		return
	end
	local d = Vector2.new(input.Position.X, input.Position.Y) - inicio
	local pantalla = gui.AbsoluteSize
	local tam = marco.AbsoluteSize
	local x = math.clamp(origen.X.Offset + d.X, 0, math.max(0, pantalla.X - tam.X))
	local y = math.clamp(origen.Y.Offset + d.Y, 0, math.max(0, pantalla.Y - tam.Y))
	marco.Position = UDim2.fromOffset(x, y)
end)
UserInputService.InputEnded:Connect(function(input: InputObject)
	if
		input == arrastrando
		or input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
	then
		arrastrando = nil
	end
end)
