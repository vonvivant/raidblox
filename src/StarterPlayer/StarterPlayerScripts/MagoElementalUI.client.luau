--!strict
-- MagoElementalUI: lo que ve el Mago Elemental además de sus barras (las
-- barras son las del HUD de siempre, en CombatClient: no hay otra barra).
--   * Insignia del elemento consagrado (o «sin consagración»), arriba al
--     centro, solo para la clase. La lee del atributo `ElementoActivo`, que
--     es solo visual: el servidor autoriza con el perfil.
--   * Panel de confirmación de la consagración: llega una OFERTA del servidor
--     (tras usar el altar) y el jugador acepta o rechaza esa oferta con su
--     token. No hay forma de pedir un elemento desde acá.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MagoElementalConfig = require(ReplicatedStorage.Configs.MagoElementalConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local UIKit = require(ReplicatedStorage.Modules.UIKit)

local jugador = Players.LocalPlayer
local gui = UIKit.Gui("MagoElementalUI", 40)

------------------------------------------------------------------------
-- Insignia
------------------------------------------------------------------------

local insignia = Instance.new("TextLabel")
insignia.Name = "ElementoActivo"
insignia.AnchorPoint = Vector2.new(0.5, 0)
insignia.Position = UDim2.new(0.5, 0, 0, 92)
insignia.Size = UDim2.fromOffset(300, 24)
insignia.BackgroundColor3 = Color3.fromRGB(14, 14, 22)
insignia.BackgroundTransparency = 0.25
insignia.Font = Enum.Font.GothamBold
insignia.TextScaled = true
insignia.Visible = false
UIKit.Esquinas(insignia, 8)
insignia.Parent = gui

local function refrescarInsignia()
	local clase = jugador:GetAttribute("Clase")
	if clase ~= MagoElementalConfig.ClaseId then
		insignia.Visible = false
		return
	end
	insignia.Visible = true
	local elemento = jugador:GetAttribute("ElementoActivo")
	local info = if typeof(elemento) == "string" then MagoElementalConfig.Elementos[elemento] else nil
	if info then
		insignia.Text = `Consagrado: {info.Nombre}`
		insignia.TextColor3 = info.Color
	else
		insignia.Text = "Sin consagración · visitá un templo"
		insignia.TextColor3 = Color3.fromRGB(200, 200, 210)
	end
end

jugador:GetAttributeChangedSignal("Clase"):Connect(refrescarInsignia)
jugador:GetAttributeChangedSignal("ElementoActivo"):Connect(refrescarInsignia)
refrescarInsignia()

------------------------------------------------------------------------
-- Confirmación de la consagración
------------------------------------------------------------------------

local ventana, contenido = UIKit.Ventana(gui, "Consagración", UDim2.fromOffset(420, 250), {
	-- Confirmación (no un panel de contenido): queda fija y centrada.
	Fija = true,
})
local texto = UIKit.Texto(contenido, "", UDim2.new(1, 0, 0, 110))
texto.TextWrapped = true
texto.TextScaled = false
texto.TextSize = 17
local restante = UIKit.Texto(contenido, "", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 114))
restante.TextColor3 = Color3.fromRGB(180, 180, 195)
local aceptar = UIKit.Boton(
	contenido,
	"Consagrarme",
	UDim2.new(0.48, 0, 0, 40),
	UDim2.new(0, 0, 1, -44),
	Color3.fromRGB(60, 140, 80)
)
local rechazar = UIKit.Boton(
	contenido,
	"Ahora no",
	UDim2.new(0.48, 0, 0, 40),
	UDim2.new(0.52, 0, 1, -44),
	UIKit.Colores.BotonPeligro
)

local tokenActual: string? = nil
local hastaActual = 0

local function cerrar()
	tokenActual = nil
	ventana.Visible = false
end

local function responder(si: boolean)
	local token = tokenActual
	if not token then
		return
	end
	cerrar()
	NetworkBridge.Client.Fire("ConsagracionResponder", token, si)
end

aceptar.Activated:Connect(function()
	responder(true)
end)
rechazar.Activated:Connect(function()
	responder(false)
end)
ventana:GetPropertyChangedSignal("Visible"):Connect(function()
	-- Cerrar con la X equivale a rechazar.
	if not ventana.Visible and tokenActual then
		responder(false)
	end
end)

NetworkBridge.Client.OnEvent("ConsagracionOferta", function(oferta: unknown)
	if typeof(oferta) ~= "table" then
		return
	end
	local o = oferta :: { [string]: any }
	if o.Cerrar then
		cerrar()
		return
	end
	if typeof(o.Token) ~= "string" or typeof(o.Hasta) ~= "number" then
		return
	end
	local info = if typeof(o.Elemento) == "string" then MagoElementalConfig.Elementos[o.Elemento] else nil
	tokenActual = o.Token
	hastaActual = o.Hasta
	texto.Text = `{o.Templo or "Templo"}\n\nConsagrarte a {o.Nombre or "?"} reemplaza tu elemento actual ({o.Actual or "ninguno"}). `
		.. "Tus barras pasan a las de ese elemento; vida, maná, recargas, ítems y pociones no cambian."
	texto.TextColor3 = if info then info.Color else UIKit.Colores.Texto
	ventana.Visible = true
	task.spawn(function()
		while tokenActual == o.Token and ventana.Visible do
			local quedan = math.max(0, math.floor(hastaActual - Workspace:GetServerTimeNow()))
			restante.Text = `La oferta vence en {quedan} s`
			if quedan <= 0 then
				cerrar()
				break
			end
			task.wait(0.5)
		end
	end)
end)
