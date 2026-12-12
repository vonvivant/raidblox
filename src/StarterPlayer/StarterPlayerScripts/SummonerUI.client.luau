--!strict
-- SummonerUI: la interfaz del Summoner (docs/summoner.md §4.6 y §8.1).
--
--   · Estado de la entidad (hito K.3): nombre, arquetipo, skin, vida, maná,
--     nivel, IA y orden, objetivo, distancia al dueño, efectos y ciclo de
--     vida. Llega del servidor por el remote `EstadoInvocacion` (foto +
--     cambios); EstadoInvocacion.Aplicar descarta lo viejo (otra entidad, otra
--     generación, secuencia repetida). Acá no se calcula ninguna estadística.
--   · Selector de invocaciones (fuera de las barras): `UsarHabilidad` 1–4.
--   · Las ocho órdenes por `AccionClase`. «Atacar» y «Def. aliado» usan el
--     objetivo seleccionado.
--   · Modo de la Transferencia Vital.
--   · Apariencias (hito K.4): la skin efectiva de cada arquetipo (validada,
--     del perfil) y elegir otra junto al Gran Maestro (`ElegirSkin`; el
--     servidor valida cercanía, clase y skin). Las de arte pendiente se ven
--     bloqueadas.
--   · Mando (hito K.2): R1 + ↓ abre/cierra el selector y R1 + → las órdenes
--     (CombatClient lo manda por EventosCliente.AlternarInterfazClase). Con un
--     panel abierto: cruceta o stick mueven el foco, A confirma, B cierra.
--     Mientras tanto InterfazModal avisa a CombatClient y el mando no usa
--     habilidades. La navegación la decide PanelGamepad (puro, con pruebas).
--     Este script no enlaza R1 (lo lee con IsGamepadButtonDown).
--
-- Estado: Implementado sin verificar en Studio.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local SummonerConfig = require(ReplicatedStorage.Configs.SummonerConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local UIKit = require(ReplicatedStorage.Modules.UIKit)
local Hud = require(ReplicatedStorage.Modules.Hud)
local EstadoCliente = require(ReplicatedStorage.Modules.EstadoCliente)
local EventosCliente = require(ReplicatedStorage.Modules.EventosCliente)
local EstadoInvocacion = require(ReplicatedStorage.Modules.EstadoInvocacion)
local PanelGamepad = require(ReplicatedStorage.Modules.PanelGamepad)
local InterfazModal = require(ReplicatedStorage.Modules.InterfazModal)

local jugador = Players.LocalPlayer
local playerGui = jugador:WaitForChild("PlayerGui")

local gui = UIKit.Gui("SummonerUI", 42)
gui.Enabled = false
Hud.Registrar(gui)

local MODAL = "SummonerPanel"
local ANCHO = 300

local NOMBRES: { [string]: string } = {
	PHYSICAL = "Física",
	MAGICAL = "Mágica",
	BUFFER = "Buffer",
	DEBUFFER = "Debuffer",
}
local COLORES: { [string]: Color3 } = {
	PHYSICAL = Color3.fromRGB(150, 90, 50),
	MAGICAL = Color3.fromRGB(90, 120, 230),
	BUFFER = Color3.fromRGB(200, 170, 70),
	DEBUFFER = Color3.fromRGB(120, 60, 150),
}
local TEXTO_CICLO: { [string]: string } = {
	None = "Sin entidad",
	Summoning = "Invocando…",
	Replacing = "Reemplazando…",
	Active = "Activa",
	Dismissing = "Retirando…",
	Dead = "Caída",
	Destroyed = "—",
}

local function esSummoner(): boolean
	return jugador:GetAttribute("Clase") == "Summoner"
end

local function marco(nombre: string, alto: number): Frame
	local f = Instance.new("Frame")
	f.Name = nombre
	f.Size = UDim2.fromOffset(ANCHO, alto)
	f.BackgroundColor3 = Color3.fromRGB(24, 22, 34)
	f.BackgroundTransparency = 0.2
	UIKit.Esquinas(f, 8)
	return f
end

-- Columna abajo a la izquierda (a la derecha con «Zurdo»); en táctil sube
-- para no tapar el bloque de la barra de acción.
local columna = Instance.new("Frame")
columna.Name = "Columna"
columna.BackgroundTransparency = 1
columna.Size = UDim2.fromOffset(ANCHO, 420)
columna.AnchorPoint = Vector2.new(0, 1)
columna.Parent = gui
local orden = Instance.new("UIListLayout")
orden.FillDirection = Enum.FillDirection.Vertical
orden.VerticalAlignment = Enum.VerticalAlignment.Bottom
orden.Padding = UDim.new(0, 6)
orden.SortOrder = Enum.SortOrder.LayoutOrder
orden.Parent = columna

local function ubicar()
	local ajustes = EstadoCliente.Get("Ajustes")
	local zurdo = type(ajustes) == "table" and ajustes.Zurdo == true
	local abajo = if Hud.EsTactil() then 260 else 150
	if zurdo then
		columna.AnchorPoint = Vector2.new(1, 1)
		columna.Position = UDim2.new(1, -12, 1, -abajo)
	else
		columna.AnchorPoint = Vector2.new(0, 1)
		columna.Position = UDim2.new(0, 12, 1, -abajo)
	end
end

------------------------------------------------------------------------
-- Estado de la entidad (K.3)
------------------------------------------------------------------------

local panelEstado = marco("Estado", 132)
panelEstado.LayoutOrder = 1
panelEstado.Parent = columna

local titulo = UIKit.Texto(panelEstado, "", UDim2.fromOffset(ANCHO - 12, 20), UDim2.fromOffset(6, 4))
titulo.TextXAlignment = Enum.TextXAlignment.Left
titulo.Font = Enum.Font.GothamBold

local function barra(y: number, color: Color3): (Frame, TextLabel)
	local fondo = Instance.new("Frame")
	fondo.Size = UDim2.fromOffset(ANCHO - 12, 14)
	fondo.Position = UDim2.fromOffset(6, y)
	fondo.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
	fondo.Parent = panelEstado
	UIKit.Esquinas(fondo, 4)
	local relleno = Instance.new("Frame")
	relleno.Name = "Relleno"
	relleno.BackgroundColor3 = color
	relleno.Size = UDim2.fromScale(0, 1)
	relleno.Parent = fondo
	UIKit.Esquinas(relleno, 4)
	local texto = UIKit.Texto(fondo, "", UDim2.fromScale(1, 1))
	texto.TextSize = 11
	return relleno, texto
end

local vidaRelleno, vidaTexto = barra(26, Color3.fromRGB(70, 180, 90))
local manaRelleno, manaTexto = barra(44, Color3.fromRGB(70, 120, 220))
local detalle = UIKit.Texto(panelEstado, "", UDim2.fromOffset(ANCHO - 12, 36), UDim2.fromOffset(6, 62))
detalle.TextXAlignment = Enum.TextXAlignment.Left
detalle.TextYAlignment = Enum.TextYAlignment.Top
detalle.TextSize = 12
detalle.TextWrapped = true
local efectosTexto = UIKit.Texto(panelEstado, "", UDim2.fromOffset(ANCHO - 12, 30), UDim2.fromOffset(6, 98))
efectosTexto.TextXAlignment = Enum.TextXAlignment.Left
efectosTexto.TextYAlignment = Enum.TextYAlignment.Top
efectosTexto.TextSize = 11
efectosTexto.TextWrapped = true

local vista = EstadoInvocacion.NuevaVista()

local function nombreSkin(id: string?): string
	for _, s in SummonerConfig.Skins do
		if s.Id == id then
			return s.Nombre
		end
	end
	return id or "—"
end

local function dibujarEstado()
	local c = vista.Campos
	if not vista.SummonId then
		titulo.Text = TEXTO_CICLO[vista.Ciclo or "None"] or "Sin entidad"
		titulo.TextColor3 = Color3.new(1, 1, 1)
		vidaRelleno.Size = UDim2.fromScale(0, 1)
		manaRelleno.Size = UDim2.fromScale(0, 1)
		vidaTexto.Text = ""
		manaTexto.Text = ""
		detalle.Text = "Elegí una entidad en el selector."
		efectosTexto.Text = ""
		return
	end
	local arq = c.Arquetipo or ""
	titulo.Text = `{c.Nombre or "Entidad"} · Nv {c.Nivel or "?"} · {nombreSkin(c.Skin)}`
	titulo.TextColor3 = COLORES[arq] or Color3.new(1, 1, 1)
	local vida, vidaMax = c.Vida or 0, math.max(1, c.VidaMax or 1)
	vidaRelleno.Size = UDim2.fromScale(math.clamp(vida / vidaMax, 0, 1), 1)
	vidaTexto.Text = `{vida} / {vidaMax}`
	local manaMax = c.ManaMax or 0
	manaRelleno.Size = UDim2.fromScale(if manaMax > 0 then math.clamp((c.Mana or 0) / manaMax, 0, 1) else 0, 1)
	manaTexto.Text = if manaMax > 0 then `{c.Mana or 0} / {manaMax}` else ""
	detalle.Text = `{c.EstadoIA or "—"} · orden: {c.Orden or "—"} · {TEXTO_CICLO[c.Ciclo or ""] or ""}\n`
		.. `objetivo: {c.Objetivo or "ninguno"} · a {c.DistanciaDuenio or "?"} studs de vos`
	local partes: { string } = {}
	local t = Workspace:GetServerTimeNow()
	local efectos: { EstadoInvocacion.Efecto } = c.Efectos or {}
	for _, e in efectos do
		local resto = math.max(0, math.ceil(e.Hasta - t))
		local pct = if e.Porcentaje then ` {if e.Porcentaje > 0 then "+" else ""}{e.Porcentaje}%` else ""
		table.insert(partes, `{e.Nombre}{pct} {resto}s`)
	end
	efectosTexto.Text = table.concat(partes, " · ")
end

NetworkBridge.Client.OnEvent("EstadoInvocacion", function(paquete: any)
	if EstadoInvocacion.Aplicar(vista, paquete) then
		dibujarEstado()
	end
end)

------------------------------------------------------------------------
-- Selector y órdenes (con foco para el mando)
------------------------------------------------------------------------

local panelSelector = marco("Selector", 42)
panelSelector.LayoutOrder = 2
panelSelector.Parent = columna
local panelOrdenes = marco("Ordenes", 64)
panelOrdenes.LayoutOrder = 3
panelOrdenes.Parent = columna
local panelModo = marco("Modo", 36)
panelModo.LayoutOrder = 4
panelModo.Parent = columna

local ayudaMando = UIKit.Texto(columna, "", UDim2.fromOffset(ANCHO, 18))
ayudaMando.LayoutOrder = 0
ayudaMando.TextSize = 12
ayudaMando.TextColor3 = Color3.fromRGB(255, 215, 90)
ayudaMando.Visible = false

-- Índice de cada invocación en el catálogo (orden fijo).
local indicePorArquetipo: { [string]: number } = {}
for i, h in SummonerConfig.Habilidades do
	local arq = h.Invoca
	if arq then
		indicePorArquetipo[arq] = i
	end
end

local function objetivoSeleccionado(): Model?
	local resaltado = playerGui:FindFirstChild("ObjetivoRaidBlox")
	if resaltado and resaltado:IsA("Highlight") then
		local a = resaltado.Adornee
		if a and a:IsA("Model") then
			return a
		end
	end
	return nil
end

local function invocar(arq: string)
	local indice = indicePorArquetipo[arq]
	if indice then
		NetworkBridge.Client.Fire("UsarHabilidad", indice)
	end
end

local ORDENES: { { Orden: string, Texto: string } } = {
	{ Orden = "Seguir", Texto = "Seguir" },
	{ Orden = "Atacar", Texto = "Atacar" },
	{ Orden = "DefenderDuenio", Texto = "Defender" },
	{ Orden = "DefenderAliado", Texto = "Def. aliado" },
	{ Orden = "Mantener", Texto = "Mantener" },
	{ Orden = "Pasivo", Texto = "Pasivo" },
	{ Orden = "Volver", Texto = "Volver" },
	{ Orden = "Retirar", Texto = "Retirar" },
}

local function ordenar(o: string)
	local dato: Model? = nil
	if o == "Atacar" or o == "DefenderAliado" then
		dato = objetivoSeleccionado()
		if not dato then
			return
		end
	end
	NetworkBridge.Client.Fire("AccionClase", o, dato)
end

local botonesSelector: { TextButton } = {}
for i, arq in SummonerConfig.OrdenArquetipos do
	local b = UIKit.Boton(
		panelSelector,
		NOMBRES[arq],
		UDim2.fromOffset(68, 30),
		UDim2.fromOffset(6 + (i - 1) * 73, 6),
		COLORES[arq]
	)
	b.Name = `Invocar{arq}`
	b.Activated:Connect(function()
		invocar(arq)
	end)
	botonesSelector[i] = b
end

local botonesOrdenes: { TextButton } = {}
for i, o in ORDENES do
	local fila = if i <= 4 then 0 else 1
	local b = UIKit.Boton(
		panelOrdenes,
		o.Texto,
		UDim2.fromOffset(68, 24),
		UDim2.fromOffset(6 + ((i - 1) % 4) * 73, 6 + fila * 28),
		Color3.fromRGB(50, 50, 70)
	)
	b.Name = `Orden{o.Orden}`
	b.TextSize = 13
	b.Activated:Connect(function()
		ordenar(o.Orden)
	end)
	botonesOrdenes[i] = b
end

local botonModo =
	UIKit.Boton(panelModo, "", UDim2.fromOffset(196, 24), UDim2.fromOffset(6, 6), Color3.fromRGB(70, 40, 50))
botonModo.Name = "ModoTransferencia"
botonModo.TextSize = 12
local botonApariencias = UIKit.Boton(
	panelModo,
	"Apariencias",
	UDim2.fromOffset(86, 24),
	UDim2.fromOffset(208, 6),
	Color3.fromRGB(60, 50, 90)
)
botonApariencias.TextSize = 12

local function modoActual(): string
	return if jugador:GetAttribute("ModoTransferencia") == "Sacrificio" then "Sacrificio" else "Cura"
end

botonModo.Activated:Connect(function()
	NetworkBridge.Client.Fire(
		"AccionClase",
		"ModoTransferencia",
		if modoActual() == "Cura" then "Sacrificio" else "Cura"
	)
end)

------------------------------------------------------------------------
-- Apariencias (K.4)
------------------------------------------------------------------------

local guiSkins = UIKit.Gui("SummonerSkinsUI", 60)
local ventanaSkins, contenidoSkins = UIKit.Ventana(guiSkins, "Apariencias de las entidades", UDim2.fromScale(0.5, 0.7))
ventanaSkins.Visible = false
local listaSkins = UIKit.Lista(contenidoSkins, UDim2.fromScale(1, 1))

local function dibujarSkins()
	UIKit.Limpiar(listaSkins)
	-- Lo del perfil se vuelve a validar acá solo para mostrar (el primer
	-- snapshot trae lo guardado crudo; las secciones, lo efectivo).
	local efectivas = SummonerConfig.SkinsEfectivas(EstadoCliente.Get("SummonerSkins"))
	for _, arq in SummonerConfig.OrdenArquetipos do
		local cab =
			UIKit.Texto(listaSkins, `{NOMBRES[arq]} — actual: {nombreSkin(efectivas[arq])}`, UDim2.new(1, -8, 0, 22))
		cab.Font = Enum.Font.GothamBold
		cab.TextColor3 = COLORES[arq]
		cab.TextXAlignment = Enum.TextXAlignment.Left
		for _, s in SummonerConfig.Skins do
			if s.Arquetipo ~= arq then
				continue
			end
			local actual = efectivas[arq] == s.Id
			local texto = if actual
				then `✔ {s.Nombre}`
				elseif s.Habilitada then `{s.Nombre} (elegir)`
				else `🔒 {s.Nombre} — arte pendiente`
			local color = if s.Habilitada then Color3.fromRGB(55, 55, 75) else Color3.fromRGB(40, 40, 45)
			local b = UIKit.Boton(listaSkins, texto, UDim2.new(1, -8, 0, 26), nil, color)
			b.TextSize = 13
			b.AutoButtonColor = s.Habilitada and not actual
			if s.Habilitada and not actual then
				local id = s.Id
				b.Activated:Connect(function()
					NetworkBridge.Client.Fire("AccionClase", "ElegirSkin", `{arq}:{id}`)
				end)
			end
		end
	end
	local nota = UIKit.Texto(
		listaSkins,
		"Se elige junto al Gran Maestro Invocador y se ve en la próxima invocación.",
		UDim2.new(1, -8, 0, 36)
	)
	nota.TextWrapped = true
end

botonApariencias.Activated:Connect(function()
	ventanaSkins.Visible = not ventanaSkins.Visible
	if ventanaSkins.Visible then
		dibujarSkins()
	end
end)

EstadoCliente.Cambio:Connect(function(campo: string)
	if campo == "Cosmeticos" or campo == "*" then
		if ventanaSkins.Visible then
			dibujarSkins()
		end
	elseif campo == "Ajustes" then
		ubicar()
	end
end)

------------------------------------------------------------------------
-- Mando (K.2)
------------------------------------------------------------------------

local estadoPanel = PanelGamepad.Nuevo()
local ACCION_MANDO = "SummonerPanelMando"
local enlazado = false
local ultimoStick: PanelGamepad.Boton? = nil

local MAPA_MANDO: { [Enum.KeyCode]: PanelGamepad.Boton } = {
	[Enum.KeyCode.DPadUp] = "Arriba",
	[Enum.KeyCode.DPadDown] = "Abajo",
	[Enum.KeyCode.DPadLeft] = "Izquierda",
	[Enum.KeyCode.DPadRight] = "Derecha",
	[Enum.KeyCode.ButtonA] = "A",
	[Enum.KeyCode.ButtonB] = "B",
}

local function botonesDe(panel: PanelGamepad.Panel?): { TextButton }
	return if panel == "Selector" then botonesSelector elseif panel == "Ordenes" then botonesOrdenes else {}
end

local function pintarFoco()
	for _, grupo in { botonesSelector, botonesOrdenes } do
		for _, b in grupo do
			local trazo = b:FindFirstChild("FocoMando")
			if trazo then
				trazo:Destroy()
			end
		end
	end
	local panel = estadoPanel.Abierto
	local b = botonesDe(panel)[estadoPanel.Foco]
	if b then
		local trazo = Instance.new("UIStroke")
		trazo.Name = "FocoMando"
		trazo.Thickness = 3
		trazo.Color = Color3.fromRGB(255, 215, 90)
		trazo.Parent = b
	end
	ayudaMando.Visible = panel ~= nil
	ayudaMando.Text = if panel == "Selector"
		then "Selector · ✚/stick mover · A invocar · B cerrar · R1+→ órdenes"
		elseif panel == "Ordenes" then "Órdenes · ✚/stick mover · A dar orden · B cerrar · R1+↓ selector"
		else ""
end

local function contexto(): PanelGamepad.Contexto
	return {
		EsSummoner = esSummoner(),
		-- Otra interfaz con el mando: chat, menú de Roblox, otra ventana
		-- navegándose (con selección nativa).
		OtraInterfaz = UserInputService:GetFocusedTextBox() ~= nil
			or GuiService.MenuIsOpen
			or GuiService.SelectedObject ~= nil,
	}
end

local manejarBoton: (PanelGamepad.Boton, string) -> ()

local function alMando(_: string, estado: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then
		if estado == Enum.UserInputState.Change or estado == Enum.UserInputState.End then
			local dir = PanelGamepad.DireccionStick(input.Position.X, input.Position.Y, 0.6)
			if dir and dir ~= ultimoStick then
				manejarBoton(dir, "Begin")
			end
			ultimoStick = dir
		end
		return Enum.ContextActionResult.Sink
	end
	local boton = MAPA_MANDO[input.KeyCode]
	if boton then
		if estado == Enum.UserInputState.Begin then
			manejarBoton(boton, "Begin")
		elseif estado == Enum.UserInputState.End or estado == Enum.UserInputState.Cancel then
			manejarBoton(boton, "End")
		end
	end
	-- X e Y también se toman: con el panel abierto no disparan nada.
	return Enum.ContextActionResult.Sink
end

local function aplicar(a: PanelGamepad.Accion)
	if a.Tipo == "Abrir" then
		InterfazModal.Abrir(MODAL)
		if not enlazado then
			enlazado = true
			ultimoStick = nil
			-- Alta prioridad: los botones van al panel y no llegan a las
			-- habilidades, la mochila ni las pociones. R1 no se enlaza (es de
			-- CombatClient); se lee con IsGamepadButtonDown.
			ContextActionService:BindActionAtPriority(
				ACCION_MANDO,
				alMando,
				false,
				Enum.ContextActionPriority.High.Value + 10,
				Enum.KeyCode.DPadUp,
				Enum.KeyCode.DPadDown,
				Enum.KeyCode.DPadLeft,
				Enum.KeyCode.DPadRight,
				Enum.KeyCode.ButtonA,
				Enum.KeyCode.ButtonB,
				Enum.KeyCode.ButtonX,
				Enum.KeyCode.ButtonY,
				Enum.KeyCode.Thumbstick1
			)
		end
	elseif a.Tipo == "Cerrar" then
		InterfazModal.Cerrar(MODAL)
		if enlazado then
			enlazado = false
			ContextActionService:UnbindAction(ACCION_MANDO)
		end
	elseif a.Tipo == "Confirmar" then
		local indice = a.Indice or 0
		if a.Panel == "Selector" then
			local arq = SummonerConfig.OrdenArquetipos[indice]
			if arq then
				invocar(arq)
			end
		else
			local o = ORDENES[indice]
			if o then
				ordenar(o.Orden)
			end
		end
	end
	pintarFoco()
end

manejarBoton = function(boton: PanelGamepad.Boton, fase: string)
	-- Con el panel abierto, R1 + ↓ / → los alternan (R1 es de CombatClient:
	-- acá solo se lee su estado).
	local r1 = UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonR1)
	if r1 and fase == "Begin" and (boton == "Abajo" or boton == "Derecha") then
		aplicar(PanelGamepad.Alternar(estadoPanel, if boton == "Abajo" then "Selector" else "Ordenes", contexto()))
		return
	end
	aplicar(PanelGamepad.Entrada(estadoPanel, boton, fase, contexto()))
end

EventosCliente.AlternarInterfazClase:Connect(function(nombre: string)
	if nombre == "Selector" or nombre == "Ordenes" then
		aplicar(PanelGamepad.Alternar(estadoPanel, nombre, contexto()))
	end
end)

local function cerrarMando()
	aplicar(PanelGamepad.Reiniciar(estadoPanel))
end
UserInputService.GamepadDisconnected:Connect(cerrarMando)
UserInputService.WindowFocusReleased:Connect(cerrarMando)
GuiService.MenuOpened:Connect(cerrarMando)

------------------------------------------------------------------------
-- Visibilidad y arranque
------------------------------------------------------------------------

local function refrescar()
	local summoner = esSummoner()
	gui.Enabled = summoner
	guiSkins.Enabled = summoner
	if not summoner then
		cerrarMando()
		vista = EstadoInvocacion.NuevaVista()
	end
	local activa = jugador:GetAttribute("InvocacionArquetipo")
	for i, arq in SummonerConfig.OrdenArquetipos do
		botonesSelector[i].BackgroundTransparency = if arq == activa then 0 else 0.45
	end
	botonModo.Text = if modoActual() == "Cura" then "Transferencia: dar vida" else "Transferencia: sacrificar"
	ubicar()
	dibujarEstado()
end

jugador:GetAttributeChangedSignal("Clase"):Connect(function()
	refrescar()
	if esSummoner() then
		NetworkBridge.Client.Fire("AccionClase", "PedirEstado")
	end
end)
jugador:GetAttributeChangedSignal("InvocacionArquetipo"):Connect(refrescar)
jugador:GetAttributeChangedSignal("ModoTransferencia"):Connect(refrescar)
refrescar()
-- Foto inicial: si ya había una entidad cuando se armó este panel.
if esSummoner() then
	NetworkBridge.Client.Fire("AccionClase", "PedirEstado")
end
