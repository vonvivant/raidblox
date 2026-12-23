--!strict
-- GeometraUI: el panel del Geómetra y la vista previa de la construcción
-- rápida. El cliente SOLO muestra y pide: lo que se ve sale de los atributos
-- que publica GeometraManager (GeoModo, GeoConteo, GeoFiguras, GeoSeleccion,
-- GeoCierres, GeoLecturaHasta) y de las piezas de Workspace.
-- GeometraConstrucciones; la construcción se pide por AccionClase
-- ("GeoRapida", {Forma, Centro, Giro, Solicitud}) y el servidor la valida
-- entera (lugar de cada vértice, figura, límites, maná y recargas).
--
-- Controles de la vista previa:
--   Teclado y mouse  P abre/cierra · L cambia la forma · rueda u O gira ·
--                    clic izquierdo confirma · clic derecho o Esc cancela.
--   Táctil           botones del panel (forma, girar, confirmar, cancelar);
--                    el centro es el punto del medio de la pantalla.
--   Mando            R1 + ↓ abre/cierra (ControlesGamepad) · A confirma ·
--                    B cancela · ✚ ←/→ gira · X cambia la forma ·
--                    Y alterna «elegir nodo». R1 + → cancela la selección.
--   «Elegir nodo»    el próximo confirmar elige el nodo propio más cercano
--                    al punto apuntado (GeoSeleccionar).
--
-- La validación del cliente (ReglasGeometria, la misma que el servidor) solo
-- pinta la vista previa de verde o rojo y evita pedidos que el servidor
-- rechazaría seguro; nunca decide nada.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GeometraConfig = require(ReplicatedStorage.Configs.GeometraConfig)
local Balance = require(ReplicatedStorage.Configs.GeometraBalanceConfig)
local ReglasGeometria = require(ReplicatedStorage.Modules.ReglasGeometria)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local EventosCliente = require(ReplicatedStorage.Modules.EventosCliente)
local InterfazModal = require(ReplicatedStorage.Modules.InterfazModal)
local Apuntado = require(ReplicatedStorage.Modules.Apuntado)
local Avisos = require(ReplicatedStorage.Modules.Avisos)
local UIKit = require(ReplicatedStorage.Modules.UIKit)

local jugador = Players.LocalPlayer
local TOL: ReglasGeometria.Tolerancias = Balance.Geometria :: any
local FORMAS = { "Triangulo", "Cuadrilatero", "Hexagono" }
local NOMBRE_FORMA = { Triangulo = "Triángulo", Cuadrilatero = "Cuadrilátero", Hexagono = "Hexágono" }
local NOMBRE_ESTADO = { Valida = "lista", EnUso = "en uso", Suspendida = "deformada" }
local MODAL = "GeometraConstruccion"
local ACCION_TECLAS = "GeometraVistaPrevia"
local ACCION_MANDO = "GeometraVistaPreviaMando"
local ACCION_ABRIR = "GeometraAbrirVista"
local VERDE = Color3.fromRGB(110, 230, 140)
local ROJO = Color3.fromRGB(235, 90, 80)
local DORADO = Color3.fromRGB(255, 200, 70)

local function esGeometra(): boolean
	return jugador:GetAttribute("Clase") == GeometraConfig.ClaseId
end

------------------------------------------------------------------------
-- Panel
------------------------------------------------------------------------

local gui = UIKit.Gui("GeometraUI", 38)

local panel = Instance.new("Frame")
panel.Name = "PanelGeometra"
panel.AnchorPoint = Vector2.new(1, 0)
panel.Position = UDim2.new(1, -12, 0, 150)
panel.Size = UDim2.fromOffset(250, 236)
panel.BackgroundColor3 = UIKit.Colores.Fondo
panel.BackgroundTransparency = 0.2
panel.Visible = false
UIKit.Esquinas(panel, 10)
panel.Parent = gui

local titulo = UIKit.Texto(panel, "Geómetra", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 4))
titulo.TextXAlignment = Enum.TextXAlignment.Left
local lineaModo = UIKit.Texto(panel, "", UDim2.new(1, -16, 0, 18), UDim2.fromOffset(8, 28))
lineaModo.TextXAlignment = Enum.TextXAlignment.Left
local lineaConteo = UIKit.Texto(panel, "", UDim2.new(1, -16, 0, 16), UDim2.fromOffset(8, 48))
lineaConteo.TextXAlignment = Enum.TextXAlignment.Left
lineaConteo.TextColor3 = UIKit.Colores.TextoSuave
local lineaFiguras = UIKit.Texto(panel, "", UDim2.new(1, -16, 0, 48), UDim2.fromOffset(8, 66))
lineaFiguras.TextXAlignment = Enum.TextXAlignment.Left
lineaFiguras.TextYAlignment = Enum.TextYAlignment.Top
lineaFiguras.TextWrapped = true
local lineaLectura = UIKit.Texto(panel, "", UDim2.new(1, -16, 0, 16), UDim2.fromOffset(8, 116))
lineaLectura.TextXAlignment = Enum.TextXAlignment.Left
lineaLectura.TextColor3 = DORADO

-- Botones (táctil y mouse). Fila 1: formas. Fila 2: girar, elegir nodo.
-- Fila 3: confirmar, cancelar.
local botonesForma: { TextButton } = {}
for i, forma in FORMAS do
	local b = UIKit.Boton(panel, NOMBRE_FORMA[forma], UDim2.fromOffset(74, 28), UDim2.fromOffset(8 + (i - 1) * 80, 138))
	b.Name = `Forma{forma}`
	botonesForma[i] = b
end
local botonGirar = UIKit.Boton(panel, "Girar ⟳", UDim2.fromOffset(114, 28), UDim2.fromOffset(8, 170))
local botonElegir = UIKit.Boton(panel, "Elegir nodo", UDim2.fromOffset(114, 28), UDim2.fromOffset(128, 170))
local botonConfirmar =
	UIKit.Boton(panel, "Construir", UDim2.fromOffset(114, 28), UDim2.fromOffset(8, 202), Color3.fromRGB(45, 110, 60))
local botonCancelar =
	UIKit.Boton(panel, "Cancelar", UDim2.fromOffset(114, 28), UDim2.fromOffset(128, 202), UIKit.Colores.BotonPeligro)

local ayuda = UIKit.Texto(gui, "", UDim2.fromOffset(520, 20), UDim2.new(0.5, -260, 1, -150))
ayuda.TextColor3 = UIKit.Colores.TextoSuave
ayuda.Visible = false

------------------------------------------------------------------------
-- Estado de la vista previa
------------------------------------------------------------------------

type Vista = {
	Modo: "Construir" | "Elegir",
	Forma: string,
	Giro: number,
	Valida: boolean,
	Motivo: string?,
	Centro: Vector3?,
}

local vista: Vista? = nil
local fantasmas: { Part } = {}
local carpetaFantasmas: Folder? = nil
local enlazado = false
local usandoMando = false

local function limpiarFantasmas()
	for _, p in fantasmas do
		p:Destroy()
	end
	table.clear(fantasmas)
end

local function pieza(): Part
	local carpeta = carpetaFantasmas
	if not carpeta or not carpeta.Parent then
		local nueva = Instance.new("Folder")
		nueva.Name = "GeometraVistaPrevia"
		nueva.Parent = Workspace.CurrentCamera or Workspace -- solo local: nunca replica
		carpeta = nueva
		carpetaFantasmas = nueva
	end
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Transparency = 0.35
	p.Parent = carpeta
	table.insert(fantasmas, p)
	return p
end

local parametros = RaycastParams.new()
parametros.FilterType = Enum.RaycastFilterType.Exclude
parametros.RespectCanCollide = true

local function excluir(): { Instance }
	local lista: { Instance } = {}
	local ch = jugador.Character
	if ch then
		table.insert(lista, ch)
	end
	local c = Workspace:FindFirstChild("GeometraConstrucciones")
	if c then
		table.insert(lista, c)
	end
	local f = carpetaFantasmas
	if f then
		table.insert(lista, f)
	end
	return lista
end

-- El punto apuntado: con mouse, el del cursor; con mando, táctil o modo
-- apuntado, el del medio de la pantalla.
local function puntoApuntado(): Vector3?
	local camara = Workspace.CurrentCamera
	if not camara then
		return nil
	end
	if Apuntado.Activo then
		return Apuntado.Punto()
	end
	local pantalla: Vector2
	if usandoMando or UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		pantalla = camara.ViewportSize / 2
	else
		pantalla = UserInputService:GetMouseLocation()
	end
	local r = camara:ViewportPointToRay(pantalla.X, pantalla.Y)
	parametros.FilterDescendantsInstances = excluir()
	local impacto = Workspace:Raycast(r.Origin, r.Direction * 300, parametros)
	return if impacto then impacto.Position else nil
end

local function alSuelo(p: Vector3): Vector3?
	parametros.FilterDescendantsInstances = excluir()
	local caida = Balance.Colocacion.SueloMax
	local r = Workspace:Raycast(p + Vector3.new(0, 3, 0), Vector3.new(0, -(caida + 3), 0), parametros)
	if not r then
		return nil
	end
	return r.Position + Vector3.new(0, Balance.Colocacion.NodoSobreSuelo, 0)
end

local function raiz(): BasePart?
	local ch = jugador.Character
	local r = ch and ch:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

local function radioDe(forma: string): number
	local r = (Balance.Rapida.Radio :: any)[forma] or 7
	return math.clamp(r, Balance.Rapida.RadioMin, Balance.Rapida.RadioMax)
end

-- Recalcula y dibuja la vista previa (un frame).
local function dibujar()
	local v = vista
	limpiarFantasmas()
	if not v then
		return
	end
	local centro = puntoApuntado()
	v.Centro = centro
	if not centro then
		v.Valida, v.Motivo = false, "Apuntá al suelo."
		return
	end
	if v.Modo == "Elegir" then
		local marca = pieza()
		marca.Shape = Enum.PartType.Ball
		marca.Size = Vector3.one * 2
		marca.Color = DORADO
		marca.CFrame = CFrame.new(centro)
		v.Valida, v.Motivo = true, nil
		return
	end
	local n = ReglasGeometria.Formas[v.Forma]
	local puntos: { Vector3 } = {}
	local motivo: string? = nil
	for _, p in ReglasGeometria.PoligonoRegular(centro, radioDe(v.Forma), n, v.Giro) do
		local s = alSuelo(p)
		if not s then
			motivo = "Un vértice no tiene suelo."
			table.insert(puntos, p)
		else
			table.insert(puntos, s)
		end
	end
	if not motivo then
		motivo = ReglasGeometria.ValidarPoligono(puntos, TOL, true)
	end
	local r = raiz()
	if not motivo and r and ReglasGeometria.Largo(centro, r.Position) > Balance.Colocacion.Rango + 2 then
		motivo = "Está demasiado lejos."
	end
	v.Valida, v.Motivo = motivo == nil, motivo
	local color = if motivo then ROJO else VERDE
	for i, p in puntos do
		local q = puntos[i % #puntos + 1]
		local nodo = pieza()
		nodo.Shape = Enum.PartType.Ball
		nodo.Size = Vector3.one * 1.4
		nodo.Color = color
		nodo.CFrame = CFrame.new(p)
		local arista = pieza()
		local largo = (q - p).Magnitude
		arista.Size = Vector3.new(0.25, 0.25, math.max(0.1, largo))
		arista.Color = color
		arista.CFrame = CFrame.lookAt((p + q) / 2, q)
	end
	ayuda.Text = if motivo
		then `{NOMBRE_FORMA[v.Forma]}: {motivo}`
		else `{NOMBRE_FORMA[v.Forma]} · costo: {n} anclajes + {n} conexiones`
end

------------------------------------------------------------------------
-- Acciones
------------------------------------------------------------------------

local cerrarVista: () -> ()

local function confirmar()
	local v = vista
	if not v then
		return
	end
	dibujar()
	if not v.Valida or not v.Centro then
		Avisos.Mostrar(v.Motivo or "No se puede construir ahí.")
		return
	end
	if v.Modo == "Elegir" then
		-- El nodo propio más cercano al punto (las piezas las pone el servidor).
		local carpeta = Workspace:FindFirstChild("GeometraConstrucciones")
		local mejor: string? = nil
		local dist = 6
		if carpeta then
			for _, p in carpeta:GetChildren() do
				if
					p:IsA("BasePart")
					and p:GetAttribute("Duenio") == jugador.UserId
					and typeof(p:GetAttribute("NodeId")) == "string"
				then
					local d = (p.Position - (v.Centro :: Vector3)).Magnitude
					if d < dist then
						mejor, dist = p:GetAttribute("NodeId") :: string, d
					end
				end
			end
		end
		if not mejor then
			Avisos.Mostrar("Apuntá a un nodo tuyo.")
			return
		end
		NetworkBridge.Client.Fire("AccionClase", "GeoSeleccionar", mejor)
		cerrarVista()
		return
	end
	local giro = v.Giro % 360
	NetworkBridge.Client.Fire("AccionClase", "GeoRapida", {
		Forma = v.Forma,
		Centro = v.Centro,
		Giro = giro,
		-- Identificador de la solicitud: el servidor no confirma dos veces la
		-- misma (doble clic, reenvío).
		Solicitud = HttpService:GenerateGUID(false),
	})
	cerrarVista()
end

local function girar(grados: number)
	local v = vista
	if v then
		v.Giro = (v.Giro + grados) % 360
	end
end

local function cambiarForma(forma: string?)
	local v = vista
	if not v then
		return
	end
	if forma then
		v.Forma = forma
	else
		local i = table.find(FORMAS, v.Forma) or 1
		v.Forma = FORMAS[i % #FORMAS + 1]
	end
	v.Modo = "Construir"
end

local function alTeclado(_: string, estado: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	if estado ~= Enum.UserInputState.Begin and input.UserInputType ~= Enum.UserInputType.MouseWheel then
		return Enum.ContextActionResult.Sink
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		usandoMando = false
		confirmar()
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.Escape then
		cerrarVista()
	elseif input.UserInputType == Enum.UserInputType.MouseWheel then
		girar(if input.Position.Z > 0 then 15 else -15)
	elseif input.KeyCode == Enum.KeyCode.O then
		girar(15)
	elseif input.KeyCode == Enum.KeyCode.L then
		cambiarForma(nil)
	end
	return Enum.ContextActionResult.Sink
end

local function alMando(_: string, estado: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	if estado ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Sink
	end
	usandoMando = true
	local k = input.KeyCode
	if k == Enum.KeyCode.ButtonA then
		confirmar()
	elseif k == Enum.KeyCode.ButtonB then
		cerrarVista()
	elseif k == Enum.KeyCode.DPadLeft then
		girar(-15)
	elseif k == Enum.KeyCode.DPadRight then
		girar(15)
	elseif k == Enum.KeyCode.ButtonX then
		cambiarForma(nil)
	elseif k == Enum.KeyCode.ButtonY then
		local v = vista
		if v then
			v.Modo = if v.Modo == "Elegir" then "Construir" else "Elegir"
		end
	end
	return Enum.ContextActionResult.Sink
end

local conexionFrame: RBXScriptConnection? = nil

local function abrirVista(forma: string?, modo: ("Construir" | "Elegir")?)
	if not esGeometra() then
		return
	end
	if InterfazModal.Activa() and InterfazModal.Activa() ~= MODAL then
		return -- otra ventana con el mando o el teclado
	end
	local v = vista
	if v then
		if forma then
			cambiarForma(forma)
		end
		if modo then
			v.Modo = modo
		end
		return
	end
	vista = {
		Modo = modo or "Construir",
		Forma = forma or "Triangulo",
		Giro = 0,
		Valida = false,
		Motivo = nil,
		Centro = nil,
	}
	InterfazModal.Abrir(MODAL)
	ayuda.Visible = true
	if not enlazado then
		enlazado = true
		-- Alta prioridad: mientras se construye, el clic no ataca y los
		-- botones del mando no lanzan habilidades.
		ContextActionService:BindActionAtPriority(
			ACCION_TECLAS,
			alTeclado,
			false,
			Enum.ContextActionPriority.High.Value + 10,
			Enum.UserInputType.MouseButton1,
			Enum.UserInputType.MouseButton2,
			Enum.UserInputType.MouseWheel,
			Enum.KeyCode.Escape,
			Enum.KeyCode.O,
			Enum.KeyCode.L
		)
		ContextActionService:BindActionAtPriority(
			ACCION_MANDO,
			alMando,
			false,
			Enum.ContextActionPriority.High.Value + 10,
			Enum.KeyCode.ButtonA,
			Enum.KeyCode.ButtonB,
			Enum.KeyCode.ButtonX,
			Enum.KeyCode.ButtonY,
			Enum.KeyCode.DPadLeft,
			Enum.KeyCode.DPadRight
		)
	end
	if not conexionFrame then
		conexionFrame = RunService.RenderStepped:Connect(dibujar)
	end
end

cerrarVista = function()
	vista = nil
	limpiarFantasmas()
	ayuda.Visible = false
	InterfazModal.Cerrar(MODAL)
	if enlazado then
		enlazado = false
		ContextActionService:UnbindAction(ACCION_TECLAS)
		ContextActionService:UnbindAction(ACCION_MANDO)
	end
	local c = conexionFrame
	if c then
		c:Disconnect()
		conexionFrame = nil
	end
end

-- Botones del panel (táctil y mouse: con el panel, el clic va al botón y no
-- al mundo porque la interfaz lo procesa primero).
for i, forma in FORMAS do
	botonesForma[i].Activated:Connect(function()
		usandoMando = false
		abrirVista(forma, "Construir")
	end)
end
botonGirar.Activated:Connect(function()
	girar(30)
end)
botonElegir.Activated:Connect(function()
	abrirVista(nil, "Elegir")
end)
botonConfirmar.Activated:Connect(confirmar)
botonCancelar.Activated:Connect(function()
	if vista then
		cerrarVista()
	else
		NetworkBridge.Client.Fire("AccionClase", "GeoCancelar")
	end
end)

-- P: abrir o cerrar la vista previa (solo si no se está escribiendo).
ContextActionService:BindAction(ACCION_ABRIR, function(_, estado, _input)
	if estado == Enum.UserInputState.Begin and esGeometra() then
		if UserInputService:GetFocusedTextBox() then
			return Enum.ContextActionResult.Pass
		end
		usandoMando = false
		if vista then
			cerrarVista()
		else
			abrirVista(nil, nil)
		end
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.KeyCode.P)

-- Mando: R1 + ↓ (ControlesGamepad.AccionesClase.Geometra[1]).
EventosCliente.AlternarInterfazClase:Connect(function(nombre: string)
	if nombre ~= "Construccion" or not esGeometra() then
		return
	end
	usandoMando = true
	if vista then
		cerrarVista()
	else
		abrirVista(nil, nil)
	end
end)

UserInputService.WindowFocusReleased:Connect(function()
	if vista then
		cerrarVista()
	end
end)
GuiService.MenuOpened:Connect(function()
	if vista then
		cerrarVista()
	end
end)

------------------------------------------------------------------------
-- Estado publicado por el servidor
------------------------------------------------------------------------

local function texto(nombre: string): string
	local v = jugador:GetAttribute(nombre)
	return if typeof(v) == "string" then v else ""
end

local function refrescar()
	local geo = esGeometra()
	panel.Visible = geo
	if not geo then
		if vista then
			cerrarVista()
		end
		return
	end
	local modo = texto("GeoModo")
	lineaModo.Text = if modo == "PHYSICAL"
		then "Runa física (Ataque)"
		elseif modo == "MAGICAL" then "Runa mágica (Poder)"
		else "Sin runa: equipá espada, daga o báculo"
	lineaModo.TextColor3 = if modo == "" then ROJO else UIKit.Colores.Texto
	local conteo = string.split(texto("GeoConteo"), "|")
	lineaConteo.Text = if #conteo == 3
		then `Nodos {conteo[1]} · Conexiones {conteo[2]} · Figuras {conteo[3]}`
		else "Sin construcciones"
	local partes: { string } = {}
	for _, f in string.split(texto("GeoFiguras"), ";") do
		local x = string.split(f, "|")
		if #x >= 5 then
			local runa = if x[4] == "MAGICAL" then "mág." else "fís."
			local hastaFig = tonumber(x[5]) or 0
			local restan = math.max(0, math.floor(hastaFig - Workspace:GetServerTimeNow()))
			table.insert(partes, `{NOMBRE_FORMA[x[2]] or x[2]} ({runa}) {NOMBRE_ESTADO[x[3]] or x[3]} · {restan} s`)
		end
	end
	lineaFiguras.Text = if #partes > 0 then table.concat(partes, "\n") else "Sin figuras"
	local hasta = jugador:GetAttribute("GeoLecturaHasta")
	local leyendo = typeof(hasta) == "number" and hasta > Workspace:GetServerTimeNow()
	local cierres = texto("GeoCierres")
	lineaLectura.Text = if leyendo and cierres ~= ""
		then `Lectura: {#string.split(cierres, ";")} cierres posibles`
		elseif leyendo then "Lectura del Plano activa"
		else ""
end

for _, nombre in { "Clase", "GeoModo", "GeoConteo", "GeoFiguras", "GeoSeleccion", "GeoCierres", "GeoLecturaHasta" } do
	jugador:GetAttributeChangedSignal(nombre):Connect(refrescar)
end
-- Los segundos que les quedan a las figuras se ven bajar sin esperar a otro
-- cambio del servidor (un refresco por segundo; nada por frame).
task.spawn(function()
	while true do
		task.wait(1)
		if esGeometra() then
			refrescar()
		end
	end
end)
refrescar()
