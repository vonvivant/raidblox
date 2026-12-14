--!strict
-- MuerteUI: la pantalla de muerte (docs/interfaz.md, «Pantalla de muerte»).
-- Solo muestra lo que el servidor le manda a este jugador por el remote
-- EstadoVida (estado, vencimiento, voluntaria, rescate) y pide cosas sin
-- argumentos: «Reaparecer ahora» y la lista de compañeros a
-- espectar. El cliente nunca carga personajes ni decide tiempos; la cámara de
-- espectador no autoriza nada (el personaje muerto no actúa).

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local UIKit = require(ReplicatedStorage.Modules.UIKit)

local jugador = Players.LocalPlayer
local C = UIKit.Colores

local AVISO_REAPARECER = "Si reaparecés ahora, perderás la oportunidad de ser resucitado en el lugar donde caíste."

local gui = UIKit.Gui("MuerteUI", 60)

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 0)
panel.Position = UDim2.fromScale(0.5, 0.12)
panel.Size = UDim2.fromScale(0.34, 0.3)
panel.BackgroundColor3 = C.Fondo
panel.BackgroundTransparency = 0.12
panel.Visible = false
panel:SetAttribute("Ventana", true) -- el modo apuntado suelta el mouse
UIKit.Esquinas(panel, 12)
local tope = Instance.new("UISizeConstraint")
tope.MinSize = Vector2.new(300, 190)
tope.MaxSize = Vector2.new(520, 300)
tope.Parent = panel
panel.Parent = gui

local titulo = UIKit.Texto(panel, "Has muerto", UDim2.new(1, -24, 0.2, 0), UDim2.new(0, 12, 0.04, 0))
titulo.Font = Enum.Font.GothamBlack
titulo.TextColor3 = Color3.fromRGB(230, 80, 70)

local reloj = UIKit.Texto(panel, "", UDim2.new(1, -24, 0.14, 0), UDim2.new(0, 12, 0.25, 0))
reloj.TextColor3 = C.TextoSuave

local rescate = UIKit.Texto(panel, "", UDim2.new(1, -24, 0.13, 0), UDim2.new(0, 12, 0.41, 0))
rescate.TextColor3 = C.Oro

local espectar = UIKit.Boton(panel, "Espectar Party", UDim2.new(0.46, -14, 0.2, 0), UDim2.new(0, 12, 0.6, 0))
espectar.LayoutOrder = 1
local reaparecer =
	UIKit.Boton(panel, "Reaparecer ahora", UDim2.new(0.54, -14, 0.2, 0), UDim2.new(0.46, 2, 0.6, 0), C.BotonPeligro)
reaparecer.LayoutOrder = 2

local observado = UIKit.Texto(panel, "", UDim2.new(1, -24, 0.12, 0), UDim2.new(0, 12, 0.84, 0))
observado.TextColor3 = C.TextoSuave

-- Confirmación de «Reaparecer ahora».
local confirmar = Instance.new("Frame")
confirmar.Name = "Confirmar"
confirmar.Size = UDim2.fromScale(1, 1)
confirmar.BackgroundColor3 = C.Panel
confirmar.Visible = false
UIKit.Esquinas(confirmar, 12)
confirmar.Parent = panel
local textoConf = UIKit.Texto(confirmar, AVISO_REAPARECER, UDim2.new(1, -24, 0.5, 0), UDim2.new(0, 12, 0.06, 0))
textoConf.TextWrapped = true
local si =
	UIKit.Boton(confirmar, "Reaparecer", UDim2.new(0.46, -14, 0.24, 0), UDim2.new(0, 12, 0.66, 0), C.BotonPeligro)
si.LayoutOrder = 1
local no = UIKit.Boton(confirmar, "Esperar", UDim2.new(0.54, -14, 0.24, 0), UDim2.new(0.46, 2, 0.66, 0))
no.LayoutOrder = 2

------------------------------------------------------------------------
-- Estado publicado por el servidor
------------------------------------------------------------------------

type Info = { Estado: string, Vence: number?, Voluntaria: number?, Revivible: boolean, Rescate: string? }
local info: Info = { Estado = "Vivo", Vence = nil, Voluntaria = nil, Revivible = false, Rescate = nil }

local function numero(x: any): number?
	return if typeof(x) == "number" and x == x then x else nil
end

local function estado(): string
	return info.Estado
end

local function caido(): boolean
	local e = estado()
	return e == "Caido" or e == "Reservado"
end

------------------------------------------------------------------------
-- Espectador
------------------------------------------------------------------------

local lista: { number } = {}
local indice = 0
local espectando = false
local ACCION_CAMBIAR = "MuerteCambiarObservado"

local function camara(): Camera?
	return Workspace.CurrentCamera
end

local function restaurarCamara()
	espectando = false
	indice = 0
	observado.Text = ""
	ContextActionService:UnbindAction(ACCION_CAMBIAR)
	local cam = camara()
	local h = jugador.Character and jugador.Character:FindFirstChildOfClass("Humanoid")
	if cam then
		cam.CameraType = Enum.CameraType.Custom
		if h then
			cam.CameraSubject = h
		end
	end
end

-- Vivo y visible (un compañero que entra en sigilo deja de ser espectable).
local function humanoidDe(userId: number): Humanoid?
	local p = Players:GetPlayerByUserId(userId)
	if not p or p:GetAttribute("Sigilo") ~= nil then
		return nil
	end
	local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
	return if h and h.Health > 0 then h else nil
end

local function pedirLista(): { number }
	local r = NetworkBridge.Client.Invoke("EspectarLista")
	local salida: { number } = {}
	if r.Success and typeof(r.Data) == "table" then
		for _, id in r.Data :: { any } do
			if typeof(id) == "number" and humanoidDe(id) then
				table.insert(salida, id)
			end
		end
	end
	return salida
end

local function mirar(paso: number)
	lista = pedirLista()
	if #lista == 0 then
		restaurarCamara()
		espectar.Text = "Espectar Party (sin compañeros)"
		return
	end
	indice = ((indice - 1 + paso) % #lista) + 1
	local id = lista[indice]
	local h = humanoidDe(id)
	local cam = camara()
	if not h or not cam then
		restaurarCamara()
		return
	end
	espectando = true
	cam.CameraType = Enum.CameraType.Custom
	cam.CameraSubject = h
	local p = Players:GetPlayerByUserId(id)
	observado.Text = `Mirando a {if p then p.DisplayName else "?"}  ({indice}/{#lista})  ◀ ▶`
	espectar.Text = "Siguiente compañero"
end

local function cambiar(_nombre: string, estadoInput: Enum.UserInputState, objeto: InputObject): Enum.ContextActionResult
	if estadoInput ~= Enum.UserInputState.Begin or not espectando then
		return Enum.ContextActionResult.Pass
	end
	local izquierda = objeto.KeyCode == Enum.KeyCode.Left
		or objeto.KeyCode == Enum.KeyCode.DPadLeft
		or objeto.KeyCode == Enum.KeyCode.Q
	mirar(if izquierda then -1 else 1)
	return Enum.ContextActionResult.Sink
end

espectar.Activated:Connect(function()
	if not caido() then
		return
	end
	mirar(1)
	if espectando then
		ContextActionService:BindActionAtPriority(
			ACCION_CAMBIAR,
			cambiar,
			false,
			Enum.ContextActionPriority.High.Value,
			Enum.KeyCode.Left,
			Enum.KeyCode.Right,
			Enum.KeyCode.Q,
			Enum.KeyCode.E,
			Enum.KeyCode.DPadLeft,
			Enum.KeyCode.DPadRight
		)
	end
end)

------------------------------------------------------------------------
-- Reaparecer ahora
------------------------------------------------------------------------

local pidiendo = false

local function enfocar(b: GuiObject)
	if game:GetService("UserInputService").GamepadEnabled then
		GuiService.SelectedObject = b
	end
end

reaparecer.Activated:Connect(function()
	if reaparecer.AutoButtonColor and caido() then
		confirmar.Visible = true
		enfocar(no) -- con mando, el foco arranca en la opción segura
	end
end)
no.Activated:Connect(function()
	confirmar.Visible = false
	enfocar(espectar)
end)
si.Activated:Connect(function()
	confirmar.Visible = false
	if pidiendo then
		return
	end
	pidiendo = true
	-- El servidor decide; el resultado llega como cambio de VidaEstado.
	NetworkBridge.Client.Invoke("Reaparecer")
	pidiendo = false
end)

------------------------------------------------------------------------
-- Refresco
------------------------------------------------------------------------

local function habilitar(b: TextButton, si_: boolean)
	b.AutoButtonColor = si_
	b.Active = si_
	b.Selectable = si_
	b.BackgroundTransparency = if si_ then 0 else 0.55
	b.TextTransparency = if si_ then 0 else 0.45
end

local visibleAntes = false
local buscando = false

local function refrescar()
	local e = estado()
	-- Reviviendo/Reapareciendo solo siguen mostrando el panel si el jugador
	-- venía de estar caído (a un vivo al que se fuerza a reaparecer, por el
	-- inicio de una Guerra o un admin, no se le dice «Has muerto»).
	local mostrar = e == "Caido" or e == "Reservado" or ((e == "Reviviendo" or e == "Reapareciendo") and visibleAntes)
	panel.Visible = mostrar
	if not mostrar then
		confirmar.Visible = false
		if espectando then
			restaurarCamara()
		end
		if visibleAntes then
			local sel = GuiService.SelectedObject
			if sel and sel:IsDescendantOf(panel) then
				GuiService.SelectedObject = nil
			end
		end
		visibleAntes = false
		return
	end
	if not visibleAntes then
		visibleAntes = true
		espectar.Text = "Espectar Party"
		enfocar(espectar)
	end
	local t = Workspace:GetServerTimeNow()
	if e == "Reviviendo" then
		reloj.Text = "Volviendo a la vida…"
	elseif e == "Reapareciendo" then
		reloj.Text = "Reapareciendo…"
	else
		local vence = info.Vence or t
		local resta = math.max(0, math.ceil(vence - t))
		local revivible = info.Revivible
		reloj.Text = if revivible then `Pueden resucitarte durante {resta} s` else `Reaparecés en {resta} s`
	end
	local quien = info.Rescate
	rescate.Text = if e == "Reservado" and quien ~= nil
		then `{quien} está intentando resucitarte`
		elseif e == "Reviviendo" then "¡Te están resucitando!"
		else ""
	local desde = info.Voluntaria or math.huge
	local puede = e == "Caido" and t >= desde and not pidiendo
	habilitar(reaparecer, puede)
	if e == "Caido" and t < desde then
		reaparecer.Text = `Reaparecer ahora ({math.ceil(desde - t)})`
	elseif e == "Reservado" then
		reaparecer.Text = "Te están resucitando"
	else
		reaparecer.Text = "Reaparecer ahora"
	end
	habilitar(espectar, e == "Caido" or e == "Reservado")
	if not puede then
		confirmar.Visible = false
	end
	-- El observado murió, salió o dejó de ser válido: al siguiente.
	if espectando and not buscando then
		local id = lista[indice]
		if not id or not humanoidDe(id) then
			buscando = true
			task.spawn(function()
				mirar(1)
				buscando = false
			end)
		end
	end
end

NetworkBridge.Client.OnEvent("EstadoVida", function(datos: any)
	if typeof(datos) ~= "table" then
		return
	end
	local e = datos.Estado
	info = {
		Estado = if typeof(e) == "string" then e else "Vivo",
		Vence = numero(datos.Vence),
		Voluntaria = numero(datos.Voluntaria),
		Revivible = datos.Revivible == true,
		Rescate = if typeof(datos.Rescate) == "string" then datos.Rescate else nil,
	}
	refrescar()
end)

-- Al reaparecer o revivir: la cámara vuelve al personaje propio.
jugador.CharacterAdded:Connect(function(personaje: Model)
	personaje:WaitForChild("Humanoid", 10)
	restaurarCamara()
	refrescar()
end)

local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	acumulado += dt
	if acumulado < 0.25 then
		return
	end
	acumulado = 0
	if panel.Visible then
		refrescar()
	end
end)

refrescar()
