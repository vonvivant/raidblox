--!nonstrict
-- (--!nonstrict a propósito: es una herramienta de QA fuera de src/, que lee
-- la interfaz y los remotes sin sus tipos; el juego sigue en --!strict.)
-- Cliente de QA del Paladín (solo en el place de tools/qa-studio). Ejecuta lo
-- que pide el servidor de QA por los remotes REALES del juego (NetworkBridge):
-- elegir clase, equipar, usar habilidades; y lee la interfaz (PaladinUI).
-- Si no aparece QAOrden (partida normal), no hace nada.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
	return
end
local orden = ReplicatedStorage:WaitForChild("QAOrden", 60)
local respuesta = ReplicatedStorage:WaitForChild("QARespuesta", 60)
if not orden or not respuesta then
	return
end

local NetworkBridge = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("NetworkBridge"))
local jugador = Players.LocalPlayer
local DORADO = Color3.fromRGB(255, 210, 90)

local acciones = {}

-- Notificaciones de error del servidor (los motivos de rechazo).
local recibidos: { string } = {}
NetworkBridge.Client.OnEvent("Notificacion", function(texto, tipo)
	print(`[QA] CLIENTE|aviso|{tostring(texto)}|{tostring(tipo)}`)
	if typeof(texto) == "string" and tipo ~= "Info" and #recibidos < 20 then
		table.insert(recibidos, texto)
	end
end)

function acciones.Avisos()
	local lista = recibidos
	recibidos = {}
	return { Lista = lista }
end

function acciones.Hola()
	return { Hola = true }
end

function acciones.ElegirClase(clase)
	return NetworkBridge.Client.Invoke("ElegirClase", clase)
end

function acciones.Equipar(uid)
	return NetworkBridge.Client.Invoke("EquiparItem", uid)
end

function acciones.Usar(indice, objetivo, punto)
	NetworkBridge.Client.Fire("UsarHabilidad", indice, objetivo, punto)
	return { Enviado = true }
end

function acciones.UI()
	local gui = jugador:WaitForChild("PlayerGui"):FindFirstChild("PaladinUI")
	local marco = gui and gui:FindFirstChild("CargasFe", true)
	if not marco then
		return { Visible = false, Segmentos = 0, Encendidos = 0, Error = "no hay PaladinUI.CargasFe" }
	end
	local segmentos, encendidos = 0, 0
	for _, s in marco:GetChildren() do
		if s:IsA("Frame") and string.match(s.Name, "^Carga%d+$") then
			segmentos += 1
			if s.BackgroundColor3 == DORADO then
				encendidos += 1
			end
		end
	end
	return { Visible = marco.Visible and gui.Enabled, Segmentos = segmentos, Encendidos = encendidos }
end

-- Facciones (19/12): lo que ve el cliente de su facción.
function acciones.ElegirBando(bando)
	return NetworkBridge.Client.Invoke("BandoElegir", bando)
end

function acciones.Faccion()
	local aura = workspace:FindFirstChild("AurasBando")
	local modelo = aura and aura:FindFirstChild(`Aura_{jugador.UserId}`)
	local color: Color3? = nil
	if modelo then
		for _, t in modelo:GetChildren() do
			if t:IsA("BasePart") and t.Transparency < 1 then
				color = t.Color
				break
			end
		end
	end
	local personaje = jugador.Character
	local humanoid = personaje and personaje:FindFirstChildOfClass("Humanoid")
	return {
		Bando = jugador:GetAttribute("Bando"),
		Equipo = if jugador.Team then jugador.Team.Name else nil,
		Aura = if color then { math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5) } else nil,
		Nombre = if humanoid then humanoid.DisplayName else nil,
	}
end

-- Intenta fabricar Fe del lado del cliente: el atributo no replica al servidor.
function acciones.FalsificarFe()
	jugador:SetAttribute("FeCargas", 99)
	local leido = jugador:GetAttribute("FeCargas")
	return { Leido = leido }
end

-- Geómetra (20/12): una acción de clase por el remote real y lo que muestra
-- el panel GeometraUI.
function acciones.Accion(nombre, dato)
	NetworkBridge.Client.Fire("AccionClase", nombre, dato)
	return { Enviado = true }
end

function acciones.GeoUI()
	local gui = jugador:WaitForChild("PlayerGui"):FindFirstChild("GeometraUI")
	local panel = gui and gui:FindFirstChild("PanelGeometra", true)
	if not panel then
		return { Visible = false, Error = "no hay GeometraUI.PanelGeometra" }
	end
	local textos = {}
	for _, t in panel:GetDescendants() do
		if t:IsA("TextLabel") and t.Text ~= "" then
			table.insert(textos, t.Text)
		end
	end
	return { Visible = panel.Visible, Textos = table.concat(textos, " / ") }
end

orden.OnClientEvent:Connect(function(id, accion, ...)
	if accion ~= "Avisos" and accion ~= "Hola" then
		print(`[QA] CLIENTE|orden|{tostring(accion)}`)
	end
	local fn = acciones[accion]
	local datos
	if fn then
		local ok, r = pcall(fn, ...)
		datos = if ok then r else { Error = tostring(r) }
	else
		datos = { Error = "acción desconocida " .. tostring(accion) }
	end
	respuesta:FireServer(id, datos)
end)
