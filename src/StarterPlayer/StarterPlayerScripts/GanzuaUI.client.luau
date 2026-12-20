--!strict
-- GanzuaUI: el minijuego de precisión de UNLOCK y UNTRAP, del lado del cliente.
--
-- Solo dibuja y mide. Recibe el desafío del servidor (`CerraduraDesafio`),
-- mueve el indicador con la misma cuenta que usa el servidor (Ganzua.Posicion)
-- y, por cada pulsación, anota el instante en el reloj del servidor
-- (`Workspace:GetServerTimeNow()`). Al completar las clavijas manda esos
-- instantes (`CerraduraRespuesta`). No decide si acertó: lo decide el
-- servidor, que además manda el final del desafío.
--
-- Teclas: Espacio, clic o toque en la barra, botón A en gamepad.
-- La apariencia es provisional y funcional: el diseño es del diseñador.

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local UIKit = require(ReplicatedStorage.Modules.UIKit)
local Ganzua = require(ReplicatedStorage.Modules.Ganzua)

local ACCION = "PulsarGanzua"

-- 94: minijuego por encima de la banda de ventanas (VentanaManager).
local gui = UIKit.Gui("GanzuaUI", 94)
gui.Enabled = false

local marco = Instance.new("Frame")
marco.AnchorPoint = Vector2.new(0.5, 0.5)
marco.Position = UDim2.fromScale(0.5, 0.62)
marco.Size = UDim2.fromOffset(420, 110)
marco.BackgroundColor3 = UIKit.Colores.Fondo
marco.BackgroundTransparency = 0.1
marco.Parent = gui
UIKit.Esquinas(marco, 10)

local titulo = UIKit.Texto(marco, "", UDim2.new(1, -20, 0, 24), UDim2.fromOffset(10, 6))
local barra = Instance.new("TextButton")
barra.Text = ""
barra.AutoButtonColor = false
barra.Position = UDim2.fromOffset(20, 40)
barra.Size = UDim2.new(1, -40, 0, 26)
barra.BackgroundColor3 = Color3.fromRGB(40, 38, 48)
barra.Parent = marco
UIKit.Esquinas(barra, 6)

local indicador = Instance.new("Frame")
indicador.AnchorPoint = Vector2.new(0.5, 0.5)
indicador.Size = UDim2.new(0, 4, 1, 8)
indicador.Position = UDim2.fromScale(0, 0.5)
indicador.BackgroundColor3 = Color3.new(1, 1, 1)
indicador.BorderSizePixel = 0
indicador.ZIndex = 3
indicador.Parent = barra

local ayuda = UIKit.Texto(marco, "Espacio / clic / A", UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 76))
ayuda.TextTransparency = 0.4

type Activo = {
	Desafio: Ganzua.Desafio,
	Tiempos: { number },
	Ventanas: { Frame },
}
local activo: Activo? = nil

local function limpiarVentanas()
	for _, hijo in barra:GetChildren() do
		if hijo:IsA("Frame") and hijo ~= indicador then
			hijo:Destroy()
		end
	end
end

local function pintar()
	local a = activo
	if not a then
		return
	end
	local siguiente = #a.Tiempos + 1
	for i, v in a.Ventanas do
		v.BackgroundColor3 = if i < siguiente
			then Color3.fromRGB(90, 200, 110)
			elseif i == siguiente then Color3.fromRGB(240, 190, 60)
			else Color3.fromRGB(110, 100, 80)
		v.BackgroundTransparency = if i == siguiente then 0.1 else 0.5
	end
end

local function cerrar(texto: string?)
	activo = nil
	ContextActionService:UnbindAction(ACCION)
	if texto then
		titulo.Text = texto
		task.delay(1.2, function()
			if not activo then
				gui.Enabled = false
			end
		end)
	else
		gui.Enabled = false
	end
end

local function pulsar()
	local a = activo
	if not a then
		return
	end
	local t = Workspace:GetServerTimeNow()
	if t < a.Desafio.Inicio then
		return -- todavía no arrancó
	end
	table.insert(a.Tiempos, t)
	pintar()
	if #a.Tiempos >= #a.Desafio.Clavijas then
		NetworkBridge.Client.Fire("CerraduraRespuesta", a.Desafio.Id, a.Tiempos)
		titulo.Text = "..."
		ContextActionService:UnbindAction(ACCION)
	end
end

barra.Activated:Connect(pulsar)

NetworkBridge.Client.OnEvent("CerraduraDesafio", function(datos: any)
	if typeof(datos) ~= "table" or typeof(datos.Id) ~= "string" then
		return
	end
	-- El final de un desafío (lo decide el servidor).
	if datos.Fin ~= nil then
		local a = activo
		if a and a.Desafio.Id ~= datos.Id then
			return -- de uno anterior
		end
		local texto = if datos.Fin == "Acierto"
			then "¡Listo!"
			elseif typeof(datos.Motivo) == "string" then datos.Motivo
			else "Falló."
		cerrar(texto)
		return
	end
	if typeof(datos.Clavijas) ~= "table" then
		return
	end
	local d: Ganzua.Desafio = {
		Id = datos.Id,
		Dificultad = tostring(datos.Dificultad),
		Inicio = tonumber(datos.Inicio) or 0,
		Vence = tonumber(datos.Vence) or 0,
		Velocidad = tonumber(datos.Velocidad) or 1,
		Fase = tonumber(datos.Fase) or 0,
		Clavijas = {},
	}
	limpiarVentanas()
	local ventanas: { Frame } = {}
	for i, c in datos.Clavijas do
		local centro = tonumber(c.Centro) or 0.5
		local ancho = tonumber(c.Ancho) or 0.1
		d.Clavijas[i] = { Centro = centro, Ancho = ancho }
		local v = Instance.new("Frame")
		v.AnchorPoint = Vector2.new(0.5, 0)
		v.Position = UDim2.fromScale(centro, 0)
		v.Size = UDim2.fromScale(ancho, 1)
		v.BorderSizePixel = 0
		v.ZIndex = 2
		v.Parent = barra
		ventanas[i] = v
	end
	activo = { Desafio = d, Tiempos = {}, Ventanas = ventanas }
	titulo.Text = if typeof(datos.Titulo) == "string" then datos.Titulo else "Ganzúa"
	gui.Enabled = true
	pintar()
	ContextActionService:BindActionAtPriority(ACCION, function(_, estado: Enum.UserInputState)
		if estado == Enum.UserInputState.Begin then
			pulsar()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
end)

RunService.RenderStepped:Connect(function()
	local a = activo
	if not a then
		return
	end
	local t = Workspace:GetServerTimeNow()
	indicador.Position = UDim2.fromScale(Ganzua.Posicion(a.Desafio, math.max(t, a.Desafio.Inicio)), 0.5)
	if t > a.Desafio.Vence then
		-- El servidor lo va a dar por vencido; acá solo se deja de dibujar.
		ContextActionService:UnbindAction(ACCION)
	end
end)
