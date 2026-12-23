--!strict
-- GrupoUI: grupo (party).
--
-- * Botón "Grupo" (al lado de "Personaje"): tu grupo (expulsar, pasar el
--   liderazgo, salir) y los jugadores del servidor para invitar.
-- * Marcos de Party con vida, recurso, efectos y selección para habilidades de apoyo.
-- * Aviso de invitación con Aceptar / Rechazar (vence a los 30 s).

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local ContextActionService = game:GetService("ContextActionService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local EventosCliente = require(ReplicatedStorage.Modules.EventosCliente)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local UIKit = require(ReplicatedStorage.Modules.UIKit)
local MenuLateral = require(ReplicatedStorage.Modules.MenuLateral)

local jugador = Players.LocalPlayer
local CFG = GameConfig.Grupos

type Estado = { Id: string, Lider: number, Miembros: { { UserId: number, Nombre: string, CaidaHasta: number? } } }

local gui = UIKit.Gui("GrupoUI", 61)
local estado: Estado? = nil

------------------------------------------------------------------------
-- Panel
------------------------------------------------------------------------

local ventana, contenido = UIKit.Ventana(gui, "Grupo", UDim2.fromScale(0.4, 0.66), { Id = "Grupo" })
local tituloGrupo = UIKit.Texto(contenido, "Tu grupo", UDim2.new(1, 0, 0, 22))
tituloGrupo.TextXAlignment = Enum.TextXAlignment.Left
tituloGrupo.TextColor3 = Color3.fromRGB(255, 215, 90)
local listaGrupo = UIKit.Lista(contenido, UDim2.new(1, 0, 0.36, -26), UDim2.fromOffset(0, 26))
local salir = UIKit.Boton(
	contenido,
	"Salir del grupo",
	UDim2.new(0.4, 0, 0, 32),
	UDim2.new(0.6, 0, 0.36, 4),
	UIKit.Colores.BotonPeligro
)
salir.Activated:Connect(function()
	NetworkBridge.Client.Invoke("GrupoSalir")
end)
local tituloJugadores =
	UIKit.Texto(contenido, "Jugadores en el servidor", UDim2.new(1, 0, 0, 22), UDim2.new(0, 0, 0.36, 42))
tituloJugadores.TextXAlignment = Enum.TextXAlignment.Left
tituloJugadores.TextColor3 = Color3.fromRGB(255, 215, 90)
local listaJugadores = UIKit.Lista(contenido, UDim2.new(1, 0, 0.64, -68), UDim2.new(0, 0, 0.36, 68))

local abrir = Instance.new("TextButton")
abrir.Name = "BotonGrupo"
abrir.BackgroundColor3 = UIKit.Colores.Boton
abrir.TextColor3 = Color3.new(1, 1, 1)
abrir.Font = Enum.Font.GothamBold
abrir.TextScaled = true
abrir.Text = "Grupo"
UIKit.Esquinas(abrir, 6)
MenuLateral.Agregar(abrir, 2)

local function fila(lista: ScrollingFrame, orden: number, texto: string, color: Color3): Frame
	local f = Instance.new("Frame")
	f.Size = UDim2.new(1, 0, 0, 38)
	f.BackgroundColor3 = UIKit.Colores.Fondo
	f.LayoutOrder = orden
	UIKit.Esquinas(f, 6)
	local t = UIKit.Texto(f, texto, UDim2.new(0.48, 0, 1, -8), UDim2.fromOffset(8, 4))
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextColor3 = color
	f.Parent = lista
	return f
end

local function esMiembro(userId: number): boolean
	local e = estado
	if not e then
		return false
	end
	for _, m in e.Miembros do
		if m.UserId == userId then
			return true
		end
	end
	return false
end

local function redibujarPanel()
	UIKit.Limpiar(listaGrupo)
	UIKit.Limpiar(listaJugadores)
	local e = estado
	local soyLider = e == nil or e.Lider == jugador.UserId
	salir.Visible = e ~= nil
	if e then
		for i, m in e.Miembros do
			local esLider = m.UserId == e.Lider
			local f = fila(
				listaGrupo,
				i,
				`{if esLider then "👑 " else ""}{m.Nombre}`,
				if m.UserId == jugador.UserId then Color3.fromRGB(130, 230, 130) else Color3.new(1, 1, 1)
			)
			if soyLider and m.UserId ~= jugador.UserId then
				local lider = UIKit.Boton(f, "Hacer líder", UDim2.new(0.24, 0, 1, -8), UDim2.new(0.5, 0, 0, 4))
				local echar = UIKit.Boton(
					f,
					"Expulsar",
					UDim2.new(0.24, 0, 1, -8),
					UDim2.new(0.75, 0, 0, 4),
					UIKit.Colores.BotonPeligro
				)
				local uid = m.UserId
				lider.Activated:Connect(function()
					NetworkBridge.Client.Invoke("GrupoLider", uid)
				end)
				echar.Activated:Connect(function()
					NetworkBridge.Client.Invoke("GrupoExpulsar", uid)
				end)
			end
		end
	else
		fila(listaGrupo, 1, "No estás en un grupo.", UIKit.Colores.TextoSuave)
	end

	local orden = 0
	local lleno = e ~= nil and #e.Miembros >= CFG.MaxMiembros
	for _, otro in Players:GetPlayers() do
		if otro == jugador or esMiembro(otro.UserId) then
			continue
		end
		orden += 1
		local f = fila(listaJugadores, orden, otro.DisplayName, Color3.new(1, 1, 1))
		if soyLider and not lleno and otro:GetAttribute("GrupoId") == nil then
			local b = UIKit.Boton(
				f,
				"Invitar",
				UDim2.new(0.3, 0, 1, -8),
				UDim2.new(0.69, 0, 0, 4),
				UIKit.Colores.BotonPrimario
			)
			local uid = otro.UserId
			b.Activated:Connect(function()
				NetworkBridge.Client.Invoke("GrupoInvitar", uid)
			end)
		elseif otro:GetAttribute("GrupoId") ~= nil then
			local t = UIKit.Texto(f, "En otro grupo", UDim2.new(0.3, 0, 1, -10), UDim2.new(0.69, 0, 0, 5))
			t.TextColor3 = UIKit.Colores.TextoSuave
		end
	end
	if orden == 0 then
		fila(listaJugadores, 1, "No hay otros jugadores.", UIKit.Colores.TextoSuave)
	end
end

abrir.Activated:Connect(function()
	ventana.Visible = not ventana.Visible
	if ventana.Visible then
		redibujarPanel()
		UIKit.EnfocarPrimero(ventana)
	end
end)
Players.PlayerAdded:Connect(function()
	if ventana.Visible then
		redibujarPanel()
	end
end)
Players.PlayerRemoving:Connect(function()
	if ventana.Visible then
		task.defer(redibujarPanel)
	end
end)

------------------------------------------------------------------------
-- Marcos de los compañeros
------------------------------------------------------------------------

local marcos = Instance.new("ScrollingFrame")
marcos.Name = "MarcosGrupo"
marcos.Position = UDim2.fromScale(0.02, 0.42)
marcos.Size = UDim2.fromScale(0.25, 0.26)
marcos.BackgroundTransparency = 1
marcos.BorderSizePixel = 0
marcos.CanvasSize = UDim2.fromScale(0, 0)
marcos.AutomaticCanvasSize = Enum.AutomaticSize.Y
marcos.ScrollBarThickness = 4
marcos.SelectionGroup = true
marcos.Visible = false
marcos.Parent = gui
local limites = Instance.new("UISizeConstraint")
limites.MinSize = Vector2.new(142, 80)
limites.MaxSize = Vector2.new(315, 285)
limites.Parent = marcos
local layoutMarcos = Instance.new("UIListLayout")
layoutMarcos.Padding = UDim.new(0, 4)
layoutMarcos.SortOrder = Enum.SortOrder.LayoutOrder
layoutMarcos.Parent = marcos

type Marco = {
	UserId: number,
	Nombre: string,
	Boton: TextButton,
	Titulo: TextLabel,
	Vida: TextLabel,
	Recurso: TextLabel,
	Efectos: TextLabel,
	Relleno: Frame,
}
local marcosActivos: { Marco } = {}
local caidasHasta: { [number]: number } = {}

local function quitarFoco()
	local seleccionado = GuiService.SelectedObject
	if seleccionado and seleccionado:IsDescendantOf(marcos) then
		GuiService.SelectedObject = nil
	end
end

ContextActionService:BindActionAtPriority("CancelarMarcosGrupo", function(_, fase)
	local foco = GuiService.SelectedObject
	if not foco or not foco:IsDescendantOf(marcos) then
		return Enum.ContextActionResult.Pass
	end
	if fase == Enum.UserInputState.Begin then
		quitarFoco()
	end
	return Enum.ContextActionResult.Sink
end, false, Enum.ContextActionPriority.High.Value + 10, Enum.KeyCode.ButtonB)

EventosCliente.AlternarInterfazClase:Connect(function(panel: string)
	if panel ~= "MarcosGrupo" or #marcosActivos == 0 then
		return
	end
	local foco = GuiService.SelectedObject
	if foco and foco:IsDescendantOf(marcos) then
		quitarFoco()
	else
		GuiService.SelectedObject = marcosActivos[1].Boton
	end
end)

local function etiqueta(padre: Instance, y: number, color: Color3): TextLabel
	local texto = Instance.new("TextLabel")
	texto.Position = UDim2.fromOffset(5, y)
	texto.Size = UDim2.new(1, -10, 0, 14)
	texto.BackgroundTransparency = 1
	texto.Font = Enum.Font.Gotham
	texto.TextSize = 11
	texto.Text = ""
	texto.TextXAlignment = Enum.TextXAlignment.Left
	texto.TextTruncate = Enum.TextTruncate.AtEnd
	texto.TextColor3 = color
	texto.Parent = padre
	return texto
end

local function redibujarMarcos()
	quitarFoco()
	for _, marco in marcosActivos do
		marco.Boton:Destroy()
	end
	table.clear(marcosActivos)
	local elegido = jugador:GetAttribute("ObjetivoPartyLocal")
	local e = estado
	local sigue = false
	if e then
		for i, m in e.Miembros do
			if m.UserId == jugador.UserId then
				continue
			end
			sigue = sigue or m.UserId == elegido
			local boton = Instance.new("TextButton")
			boton.Name = "Companero"
			boton.Text = ""
			boton.Selectable = true
			boton.Size = UDim2.new(1, -5, 0, 56)
			boton.LayoutOrder = i
			boton.BackgroundColor3 = Color3.fromRGB(20, 25, 33)
			UIKit.Esquinas(boton, 5)
			local relleno = Instance.new("Frame")
			relleno.Position = UDim2.fromOffset(0, 15)
			relleno.Size = UDim2.new(1, 0, 0, 13)
			relleno.BackgroundTransparency = 0.64
			relleno.BorderSizePixel = 0
			relleno.Parent = boton
			local blanco = Color3.fromRGB(250, 251, 252)
			local titulo = etiqueta(boton, 1, blanco)
			local vida = etiqueta(boton, 14, blanco)
			local recurso = etiqueta(boton, 27, Color3.fromRGB(158, 212, 255))
			local efectos = etiqueta(boton, 40, Color3.fromRGB(241, 222, 156))
			local nombre = (if m.UserId == e.Lider then "★ " else "") .. m.Nombre
			titulo.Text = nombre
			boton.Activated:Connect(function()
				local actual = jugador:GetAttribute("ObjetivoPartyLocal")
				EventosCliente.SeleccionarCompanero:Fire(if actual == m.UserId then nil else m.UserId)
				quitarFoco()
			end)
			local anterior = marcosActivos[#marcosActivos]
			if anterior then
				boton.NextSelectionUp = anterior.Boton
				anterior.Boton.NextSelectionDown = boton
			end
			boton.Parent = marcos
			table.insert(marcosActivos, {
				UserId = m.UserId,
				Nombre = nombre,
				Boton = boton,
				Titulo = titulo,
				Relleno = relleno,
				Vida = vida,
				Recurso = recurso,
				Efectos = efectos,
			})
		end
	end
	if elegido ~= nil and not sigue then
		EventosCliente.SeleccionarCompanero:Fire(nil)
	end
	marcos.Visible = #marcosActivos > 0
end

local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	acumulado += dt
	if acumulado < 0.2 then
		return
	end
	acumulado = 0
	local t = Workspace:GetServerTimeNow()
	local seleccionado = jugador:GetAttribute("ObjetivoPartyLocal")
	for _, marco in marcosActivos do
		local otro = Players:GetPlayerByUserId(marco.UserId)
		local personaje = otro and otro.Character
		local h = personaje and personaje:FindFirstChildOfClass("Humanoid")
		local fraccion = if h and h.MaxHealth > 0 then math.clamp(h.Health / h.MaxHealth, 0, 1) else 0
		local seleccionadoAhora = seleccionado == marco.UserId
		local clase = otro and otro:GetAttribute("Clase")
		local def = if typeof(clase) == "string" then ClassConfig.Clases[clase] else nil
		marco.Titulo.Text = marco.Nombre .. (if def then " · " .. def.Nombre else "")
		marco.Boton.BackgroundColor3 = if seleccionadoAhora
			then Color3.fromRGB(38, 65, 61)
			else Color3.fromRGB(20, 25, 33)
		marco.Relleno.Size = UDim2.new(fraccion, 0, 0, 13)
		marco.Relleno.BackgroundColor3 = if fraccion > 0.5
			then Color3.fromRGB(60, 190, 80)
			elseif fraccion > 0.25 then Color3.fromRGB(230, 180, 50)
			else Color3.fromRGB(210, 60, 50)
		local vence = caidasHasta[marco.UserId]
		marco.Vida.Text = if h and h.Health > 0
			then ("PV %d/%d · %d%%"):format(h.Health, h.MaxHealth, fraccion * 100)
			elseif typeof(vence) == "number" and vence > t then ("Caído · %d s"):format(math.ceil(vence - t))
			else "Sin personaje vivo"
		local recurso, maximo = otro and otro:GetAttribute("Mana"), otro and otro:GetAttribute("ManaMax")
		marco.Recurso.Text = if typeof(recurso) == "number" and typeof(maximo) == "number"
			then ("%s %d/%d"):format(if def and def.Recurso then def.Recurso else "Maná", recurso, maximo)
			else ""
		local texto = personaje and personaje:GetAttribute("Efectos")
		local efectos: { string } = {}
		if h and h.Health > 0 and typeof(texto) == "string" then
			for entrada in string.gmatch(texto, "[^;]+") do
				local nombre, hasta = string.match(entrada, "^([^|]+)|([^|]+)|")
				local fin = tonumber(hasta)
				if nombre and fin and fin > t then
					table.insert(efectos, ("%s %ds"):format(nombre, math.ceil(fin - t)))
				end
			end
		end
		marco.Efectos.Text = table.concat(efectos, " · ")
	end
end)

------------------------------------------------------------------------
-- Invitación
------------------------------------------------------------------------

local aviso = Instance.new("Frame")
aviso.AnchorPoint = Vector2.new(0.5, 0)
aviso.Position = UDim2.fromScale(0.5, 0.12)
aviso.Size = UDim2.fromScale(0.32, 0.1)
aviso.BackgroundColor3 = UIKit.Colores.Fondo
aviso.Visible = false
UIKit.Esquinas(aviso, 10)
aviso.Parent = gui
local textoAviso = UIKit.Texto(aviso, "", UDim2.new(1, -16, 0.45, 0), UDim2.fromOffset(8, 4))
local aceptar =
	UIKit.Boton(aviso, "Aceptar", UDim2.new(0.45, 0, 0.4, 0), UDim2.fromScale(0.04, 0.54), UIKit.Colores.BotonPrimario)
local rechazar =
	UIKit.Boton(aviso, "Rechazar", UDim2.new(0.45, 0, 0.4, 0), UDim2.fromScale(0.51, 0.54), UIKit.Colores.BotonPeligro)
local invitacionDe: number? = nil
local contadorAviso = 0

local function responder(acepta: boolean)
	local de = invitacionDe
	aviso.Visible = false
	invitacionDe = nil
	if de then
		NetworkBridge.Client.Invoke("GrupoResponder", de, acepta)
	end
end
aceptar.Activated:Connect(function()
	responder(true)
end)
rechazar.Activated:Connect(function()
	responder(false)
end)

NetworkBridge.Client.OnEvent("GrupoInvitacion", function(deUserId: any, nombre: any)
	if typeof(deUserId) ~= "number" or typeof(nombre) ~= "string" then
		return
	end
	invitacionDe = deUserId
	textoAviso.Text = `{nombre} te invita a su grupo`
	aviso.Visible = true
	contadorAviso += 1
	local este = contadorAviso
	task.delay(CFG.ExpiraInvitacion, function()
		if contadorAviso == este then
			aviso.Visible = false
			invitacionDe = nil
		end
	end)
end)

------------------------------------------------------------------------
-- Estado
------------------------------------------------------------------------

NetworkBridge.Client.OnEvent("GrupoEstado", function(nuevo: any)
	estado = if typeof(nuevo) == "table" then nuevo :: Estado else nil
	table.clear(caidasHasta)
	local actual = estado
	if actual then
		for _, m in actual.Miembros do
			if m.CaidaHasta then
				caidasHasta[m.UserId] = m.CaidaHasta
			end
		end
	end
	redibujarMarcos()
	if ventana.Visible then
		redibujarPanel()
	end
end)

NetworkBridge.Client.OnEvent("GrupoCaida", function(grupoId: string, userId: number, vence: number?)
	local actual = estado
	if actual and grupoId == actual.Id then
		if vence then
			caidasHasta[userId] = vence
		else
			caidasHasta[userId] = nil
		end
	end
end)
