--!strict
-- VentanaManager: gestor universal de ventanas del cliente (20/12).
--
-- Toda ventana de contenido (Habilidades, Mochila, Personaje, Talentos,
-- Misiones, Comercio, Subastas, Mapa...) se registra acá UNA vez y queda:
--   * movible arrastrando su título (mouse y táctil);
--   * redimensionable desde los cuatro bordes y las cuatro esquinas;
--   * atada al área útil de su ScreenGui (nunca sale, ni con datos viejos ni
--     al cambiar de resolución, orientación o EscalaUI);
--   * con foco: la tocada pasa al frente (banda de DisplayOrder coordinada);
--   * con ✥ (ajustar con mando o teclado), ▢ (maximizar/restaurar), ⟲ (tamaño
--     y lugar originales) junto a su X;
--   * persistente: posición y tamaño normalizados en Ajustes.Ventanas del
--     perfil, por tipo de pantalla, guardados al SOLTAR y como mucho uno por
--     ventana cada 1,5 s (nunca por píxel).
-- UIKit.Ventana registra sola cada ventana que construye. Una ventana hecha a
-- mano se registra con `VentanaManager.Registrar(marco, opciones)` (ver
-- docs/interfaz.md, «Gestor de ventanas»).
--
-- La matemática (límites, bordes, normalización, validación, orden visual y
-- el limitador de guardados) está en ReglasVentanas, que es pura y probada.
-- Todo esto es solo del cliente: el servidor valida lo que se guarda.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ReglasVentanas = require(script.Parent.ReglasVentanas)
local EstadoCliente = require(script.Parent.EstadoCliente)
local Hud = require(script.Parent.Hud)
local InterfazModal = require(script.Parent.InterfazModal)
local NetworkBridge = require(script.Parent.NetworkBridge)

type Geo = ReglasVentanas.Geo
type Area = ReglasVentanas.Area
type Limites = ReglasVentanas.Limites
type Guardada = ReglasVentanas.Guardada

export type Opciones = {
	Id: string, -- estable entre sesiones (ver ReglasVentanas.IdValido)
	Titulo: GuiObject?, -- de dónde se arrastra (si falta, no se mueve con el puntero)
	Cerrar: GuiButton?, -- los botones del gestor van a su izquierda
	MinW: number?, -- unidades locales (sin UIScale)
	MinH: number?,
	MaxW: number?,
	MaxH: number?,
	Proporcion: number?, -- ancho/alto fijo, solo si hace falta
	SinBotones: boolean?, -- no agregar ✥ ▢ ⟲
	AlCambiarTamano: ((ancho: number, alto: number) -> ())?,
}

export type Manejador = {
	Id: string,
	Restaurar: () -> (),
	Maximizar: () -> (),
	Enfocar: () -> (),
	Geometria: () -> Geo?,
}

type Ventana = {
	Id: string,
	Marco: GuiObject,
	Gui: ScreenGui,
	Lim: Limites,
	Inicial: UDim2,
	Norm: Guardada?, -- la de esta sesión (manda sobre la guardada)
	Max: boolean,
	Previa: Guardada?, -- antes de maximizar
	Leida: boolean, -- ya se leyó la guardada del perfil
	Geo: Geo?, -- la aplicada ahora
	Conexiones: { RBXScriptConnection },
	Zonas: { GuiObject },
	AlCambiar: ((number, number) -> ())?,
	Ayuda: TextLabel?,
}

type Grupo = { Gui: ScreenGui, Ventanas: number, Conexion: RBXScriptConnection }

local VentanaManager = {}

-- Banda de DisplayOrder de las ventanas. Por encima (90+) viven lo que nunca
-- debe quedar tapado por una ventana: el arrastre de tarjetas, la pantalla de
-- muerte, la ganzúa, avisos y pantallas de carga.
VentanaManager.Banda = { Base = 50, Tope = 89 }
VentanaManager.IntervaloGuardado = 1.5

local ventanas: { [string]: Ventana } = {}
local grupos: { [ScreenGui]: Grupo } = {}
local pila = ReglasVentanas.NuevaPila(VentanaManager.Banda.Base, VentanaManager.Banda.Tope)
local guardador = ReglasVentanas.NuevoGuardador(VentanaManager.IntervaloGuardado)
local op: (ReglasVentanas.Operacion & { Escala: number })? = nil
local areaForzada: Vector2? = nil -- solo para la QA (simular resoluciones)

type Ajuste = { V: Ventana, Modo: "Mover" | "Tamano", Geo0: Geo, Dir: Vector2, Teclas: { [Enum.KeyCode]: boolean } }
local ajuste: Ajuste? = nil
local ACCION_AJUSTE = "VentanaAjuste"

------------------------------------------------------------------------
-- Geometría en unidades locales
------------------------------------------------------------------------

-- UIScale efectivo: el producto de los UIScale de la ventana y sus ancestros.
local function escalaDe(obj: Instance): number
	local e = 1
	local x: Instance? = obj
	while x do
		local s = x:FindFirstChildOfClass("UIScale")
		if s then
			e *= s.Scale
		end
		if x:IsA("LayerCollector") then
			break
		end
		x = x.Parent
	end
	return if e > 0 and e == e then e else 1
end

local function areaDe(v: Ventana): Area
	local e = escalaDe(v.Gui)
	local tam = areaForzada or v.Gui.AbsoluteSize
	return { W = math.max(1, tam.X / e), H = math.max(1, tam.Y / e) }
end

local function limitesDe(v: Ventana): Limites
	return v.Lim
end

-- Lo que se ve por defecto: el tamaño con el que se construyó, centrado.
local function geoInicial(v: Ventana, area: Area): Geo
	local s = v.Inicial
	local w = s.X.Scale * area.W + s.X.Offset
	local h = s.Y.Scale * area.H + s.Y.Offset
	return ReglasVentanas.Ajustar(ReglasVentanas.Centrada(w, h, area), area, limitesDe(v))
end

local function geoObjetivo(v: Ventana): Geo
	local area = areaDe(v)
	if v.Max then
		return ReglasVentanas.Maximizada(area, limitesDe(v))
	end
	local n = v.Norm
	if n then
		return ReglasVentanas.Desnormalizar(n, area, limitesDe(v))
	end
	return geoInicial(v, area)
end

-- Escribe la geometría en el marco (relativa a su padre, en unidades locales).
local function aplicar(v: Ventana, geo: Geo)
	local ox, oy = 0, 0
	local padre = v.Marco.Parent
	if padre and padre:IsA("GuiObject") then
		local e = escalaDe(v.Gui)
		local rel = padre.AbsolutePosition - v.Gui.AbsolutePosition
		ox, oy = rel.X / e, rel.Y / e
	end
	v.Marco.AnchorPoint = Vector2.zero
	v.Marco.Position = UDim2.fromOffset(math.round(geo.X - ox), math.round(geo.Y - oy))
	v.Marco.Size = UDim2.fromOffset(math.round(geo.W), math.round(geo.H))
	v.Geo = geo
	local cb = v.AlCambiar
	if cb then
		cb(geo.W, geo.H)
	end
end

local function refrescar(v: Ventana)
	if v.Marco.Visible then
		aplicar(v, geoObjetivo(v))
	end
end

local function perfilActual(): string
	return ReglasVentanas.PerfilPantalla(Hud.EsTactil())
end

local function guardadaDelPerfil(id: string): Guardada?
	local a = EstadoCliente.Get("Ajustes")
	local todas = if typeof(a) == "table" then a.Ventanas else nil
	local delPerfil = if typeof(todas) == "table" then todas[perfilActual()] else nil
	if typeof(delPerfil) ~= "table" then
		return nil
	end
	return ReglasVentanas.ValidarGuardada(delPerfil[id])
end

------------------------------------------------------------------------
-- Guardado (al soltar, limitado)
------------------------------------------------------------------------

local function marcarGuardado(v: Ventana)
	local valor: Guardada? = nil
	if v.Max then
		local base = v.Previa or v.Norm
		local area = areaDe(v)
		valor = base and table.clone(base) or ReglasVentanas.Normalizar(geoInicial(v, area), area)
		if valor then
			valor.Max = true
		end
	else
		valor = v.Norm
	end
	ReglasVentanas.Marcar(guardador, perfilActual() .. "/" .. v.Id, valor, os.clock())
end

local function enviarPendientes()
	for _, s in ReglasVentanas.ParaEnviar(guardador, os.clock()) do
		local perfil, id = string.match(s.Clave, "^([^/]+)/(.+)$")
		if perfil and id then
			task.spawn(function()
				-- Si falla, la ventana queda donde el jugador la dejó; la
				-- próxima vez que la suelte se vuelve a intentar.
				local r = NetworkBridge.Client.Invoke("GuardarVentana", perfil, id, s.Valor)
				if not r.Success then
					warn(`[Ventanas] no se pudo guardar {id}: {tostring(r.ErrorCode)}`)
				end
			end)
		end
	end
end

------------------------------------------------------------------------
-- Foco y orden visual
------------------------------------------------------------------------

local function enfocar(v: Ventana)
	local ordenes = ReglasVentanas.Enfocar(pila, v.Gui:GetFullName())
	for gui in grupos do
		local orden = ordenes[gui:GetFullName()]
		if orden and gui.DisplayOrder ~= orden then
			gui.DisplayOrder = orden
		end
	end
	-- Dos ventanas en la misma ScreenGui: la enfocada arriba de su hermana.
	for _, otra in ventanas do
		if otra.Gui == v.Gui and otra ~= v and otra.Marco.ZIndex > 1 then
			otra.Marco.ZIndex = 1
		end
	end
	v.Marco.ZIndex = 2
end

------------------------------------------------------------------------
-- Operación de puntero (una a la vez)
------------------------------------------------------------------------

local function cancelarOp()
	local o = op
	if not o then
		return
	end
	op = nil
	local v = ventanas[o.Ventana]
	if v and v.Marco.Parent and v.Marco.Visible then
		aplicar(v, o.Geo0)
	end
end

local function terminarOp()
	local o = op
	if not o then
		return
	end
	op = nil
	local v = ventanas[o.Ventana]
	local geo = v and v.Geo
	if not v or not geo then
		return
	end
	-- Un clic sin mover (o un toque) no cambia nada ni guarda.
	if
		math.abs(geo.X - o.Geo0.X) < 0.5
		and math.abs(geo.Y - o.Geo0.Y) < 0.5
		and math.abs(geo.W - o.Geo0.W) < 0.5
		and math.abs(geo.H - o.Geo0.H) < 0.5
	then
		return
	end
	v.Max = false
	v.Previa = nil
	v.Norm = ReglasVentanas.Normalizar(geo, areaDe(v))
	marcarGuardado(v)
end

local function empezarOp(v: Ventana, tipo: "Mover" | ReglasVentanas.Borde, input: InputObject)
	if op or ajuste or not v.Marco.Visible then
		return
	end
	local esToque = input.UserInputType == Enum.UserInputType.Touch
	if not esToque and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
		return
	end
	local geo = v.Geo or geoObjetivo(v)
	op = {
		Ventana = v.Id,
		Tipo = tipo,
		Puntero = if esToque then input else "Mouse",
		InicioX = input.Position.X,
		InicioY = input.Position.Y,
		Geo0 = geo,
		Escala = escalaDe(v.Gui),
	}
	enfocar(v)
end

local function moverOp(x: number, y: number)
	local o = op
	if not o then
		return
	end
	local v = ventanas[o.Ventana]
	if not v or not v.Marco.Parent or not v.Marco.Visible then
		cancelarOp()
		return
	end
	aplicar(v, ReglasVentanas.Aplicar(o, x, y, o.Escala, areaDe(v), limitesDe(v)))
end

local function esDeOp(input: InputObject): boolean
	local o = op
	if not o then
		return false
	end
	if o.Puntero == "Mouse" then
		return input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.MouseButton1
	end
	return input == o.Puntero
end

if RunService:IsClient() then
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if op and esDeOp(input) then
			moverOp(input.Position.X, input.Position.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if op and esDeOp(input) and input.UserInputType ~= Enum.UserInputType.MouseMovement then
			terminarOp()
		end
	end)
	-- Perder el foco de la ventana de Roblox o abrir el menú: se cancela.
	UserInputService.WindowFocusReleased:Connect(cancelarOp)
	GuiService.MenuOpened:Connect(cancelarOp)
	-- Cambió la escala del HUD o la pantalla: cada ventana abierta se reubica
	-- desde su disposición normalizada (nunca queda afuera).
	Hud.Cambio:Connect(function()
		for _, v in ventanas do
			if not (op and op.Ventana == v.Id) then
				refrescar(v)
			end
		end
	end)
	-- Llegó el perfil (o volvió a llegar): lo no tocado en esta sesión se
	-- vuelve a leer al abrir.
	EstadoCliente.Cambio:Connect(function(campo: string)
		if campo == "*" then
			for _, v in ventanas do
				if v.Norm == nil and not v.Max then
					v.Leida = false
				end
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			enviarPendientes()
		end
	end)
end

------------------------------------------------------------------------
-- Modo ajuste (mando y teclado): mover o cambiar el tamaño sin puntero
------------------------------------------------------------------------

local TECLAS_DIR: { [Enum.KeyCode]: Vector2 } = {
	[Enum.KeyCode.Left] = Vector2.new(-1, 0),
	[Enum.KeyCode.Right] = Vector2.new(1, 0),
	[Enum.KeyCode.Up] = Vector2.new(0, -1),
	[Enum.KeyCode.Down] = Vector2.new(0, 1),
	[Enum.KeyCode.A] = Vector2.new(-1, 0),
	[Enum.KeyCode.D] = Vector2.new(1, 0),
	[Enum.KeyCode.W] = Vector2.new(0, -1),
	[Enum.KeyCode.S] = Vector2.new(0, 1),
	[Enum.KeyCode.DPadLeft] = Vector2.new(-1, 0),
	[Enum.KeyCode.DPadRight] = Vector2.new(1, 0),
	[Enum.KeyCode.DPadUp] = Vector2.new(0, -1),
	[Enum.KeyCode.DPadDown] = Vector2.new(0, 1),
}
local VELOCIDAD_AJUSTE = 520 -- unidades locales por segundo

local salirAjuste: (confirmar: boolean) -> ()
local restaurarVentana: (v: Ventana) -> ()
local conexionAjuste: RBXScriptConnection? = nil

local function textoAyuda(a: Ajuste): string
	return if a.Modo == "Mover"
		then "MOVER · ✚/flechas · Y/Tab: tamaño · A/Enter: listo · B/Esc: cancelar · X/R: original"
		else "TAMAÑO · ✚/flechas · Y/Tab: mover · A/Enter: listo · B/Esc: cancelar · X/R: original"
end

local function alAjuste(_: string, estado: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	local a = ajuste
	if not a then
		return Enum.ContextActionResult.Pass
	end
	local k = input.KeyCode
	if k == Enum.KeyCode.Thumbstick1 then
		local p = input.Position
		a.Dir = if p.Magnitude > 0.3 then Vector2.new(p.X, -p.Y) else Vector2.zero
		return Enum.ContextActionResult.Sink
	end
	if TECLAS_DIR[k] then
		a.Teclas[k] = estado == Enum.UserInputState.Begin
		return Enum.ContextActionResult.Sink
	end
	if estado ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Sink
	end
	if k == Enum.KeyCode.ButtonY or k == Enum.KeyCode.Tab then
		a.Modo = if a.Modo == "Mover" then "Tamano" else "Mover"
		local ayuda = a.V.Ayuda
		if ayuda then
			ayuda.Text = textoAyuda(a)
		end
	elseif k == Enum.KeyCode.ButtonA or k == Enum.KeyCode.Return or k == Enum.KeyCode.KeypadEnter then
		salirAjuste(true)
	elseif k == Enum.KeyCode.ButtonB or k == Enum.KeyCode.Escape then
		salirAjuste(false)
	elseif k == Enum.KeyCode.ButtonX or k == Enum.KeyCode.R then
		local v = a.V
		salirAjuste(false)
		restaurarVentana(v)
	end
	return Enum.ContextActionResult.Sink
end

local function entrarAjuste(v: Ventana)
	if op or ajuste or not v.Marco.Visible then
		return
	end
	local geo = v.Geo or geoObjetivo(v)
	local a: Ajuste = { V = v, Modo = "Mover", Geo0 = geo, Dir = Vector2.zero, Teclas = {} }
	ajuste = a
	enfocar(v)
	InterfazModal.Abrir("Ventanas")
	local ayuda = Instance.new("TextLabel")
	ayuda.Name = "AyudaAjuste"
	ayuda.AnchorPoint = Vector2.new(0.5, 1)
	ayuda.Position = UDim2.new(0.5, 0, 0, -4)
	ayuda.Size = UDim2.new(1, 0, 0, 22)
	ayuda.BackgroundColor3 = Color3.fromRGB(16, 16, 24)
	ayuda.BackgroundTransparency = 0.1
	ayuda.TextColor3 = Color3.fromRGB(255, 210, 60)
	ayuda.Font = Enum.Font.GothamBold
	ayuda.TextSize = 13
	ayuda.TextWrapped = true
	ayuda.Text = textoAyuda(a)
	ayuda.ZIndex = 60
	ayuda.Parent = v.Marco
	v.Ayuda = ayuda
	local teclas: { Enum.KeyCode } = {
		Enum.KeyCode.Thumbstick1,
		Enum.KeyCode.ButtonA,
		Enum.KeyCode.ButtonB,
		Enum.KeyCode.ButtonX,
		Enum.KeyCode.ButtonY,
		Enum.KeyCode.Return,
		Enum.KeyCode.KeypadEnter,
		Enum.KeyCode.Escape,
		Enum.KeyCode.Tab,
		Enum.KeyCode.R,
	}
	for kc in TECLAS_DIR do
		table.insert(teclas, kc)
	end
	-- Prioridad alta y Sink: mientras se ajusta, ninguna de estas entradas
	-- lanza habilidades, toma pociones, mueve tarjetas ni al personaje.
	ContextActionService:BindActionAtPriority(
		ACCION_AJUSTE,
		alAjuste,
		false,
		Enum.ContextActionPriority.High.Value + 20,
		table.unpack(teclas)
	)
	conexionAjuste = RunService.Heartbeat:Connect(function(dt: number)
		local aj = ajuste
		if not aj then
			return
		end
		if not aj.V.Marco.Parent or not aj.V.Marco.Visible then
			salirAjuste(false)
			return
		end
		local d = aj.Dir
		for kc, abajo in aj.Teclas do
			if abajo then
				d += TECLAS_DIR[kc]
			end
		end
		if d.Magnitude < 0.01 then
			return
		end
		local actual = aj.V.Geo or aj.Geo0
		local paso = d * VELOCIDAD_AJUSTE * dt
		local area = areaDe(aj.V)
		local nueva = if aj.Modo == "Mover"
			then ReglasVentanas.Mover(actual, paso.X, paso.Y, area, limitesDe(aj.V))
			else ReglasVentanas.Redimensionar(actual, "BD", paso.X, paso.Y, area, limitesDe(aj.V))
		aplicar(aj.V, nueva)
	end)
end

salirAjuste = function(confirmar: boolean)
	local a = ajuste
	if not a then
		return
	end
	ajuste = nil
	ContextActionService:UnbindAction(ACCION_AJUSTE)
	local c = conexionAjuste
	if c then
		c:Disconnect()
		conexionAjuste = nil
	end
	InterfazModal.Cerrar("Ventanas")
	local ayuda = a.V.Ayuda
	if ayuda then
		ayuda:Destroy()
		a.V.Ayuda = nil
	end
	local v = a.V
	if not v.Marco.Parent then
		return
	end
	if confirmar and v.Geo then
		v.Max = false
		v.Previa = nil
		v.Norm = ReglasVentanas.Normalizar(v.Geo, areaDe(v))
		marcarGuardado(v)
	elseif v.Marco.Visible then
		aplicar(v, a.Geo0)
	end
end

------------------------------------------------------------------------
-- Acciones de la ventana
------------------------------------------------------------------------

restaurarVentana = function(v: Ventana)
	v.Norm = nil
	v.Max = false
	v.Previa = nil
	refrescar(v)
	ReglasVentanas.Marcar(guardador, perfilActual() .. "/" .. v.Id, nil, os.clock())
end

local function alternarMaximizar(v: Ventana)
	if v.Max then
		v.Max = false
		v.Norm = v.Previa
		v.Previa = nil
	else
		local geo = v.Geo or geoObjetivo(v)
		v.Previa = ReglasVentanas.Normalizar(geo, areaDe(v))
		v.Max = true
	end
	refrescar(v)
	marcarGuardado(v)
end

------------------------------------------------------------------------
-- Registro
------------------------------------------------------------------------

local function boton(padre: Instance, texto: string, nombre: string): TextButton
	local b = Instance.new("TextButton")
	b.Name = nombre
	b.Text = texto
	b.Font = Enum.Font.GothamBold
	b.TextScaled = true
	b.TextColor3 = Color3.fromRGB(235, 235, 245)
	b.BackgroundColor3 = Color3.fromRGB(44, 44, 62)
	b.AutoButtonColor = true
	b.Selectable = true
	b.LayoutOrder = 1000 -- EnfocarPrimero prefiere el contenido
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = b
	local m = Instance.new("UIPadding")
	m.PaddingTop = UDim.new(0, 4)
	m.PaddingBottom = UDim.new(0, 4)
	m.Parent = b
	b.Parent = padre
	return b
end

local function zona(v: Ventana, borde: ReglasVentanas.Borde, grosor: number): Frame
	local z = Instance.new("Frame")
	z.Name = "Borde" .. borde
	z.BackgroundTransparency = 1
	z.Active = true -- el toque o clic en el borde no llega al mundo
	z.ZIndex = 50
	local g = grosor
	local izq = string.find(borde, "I") ~= nil
	local der = string.find(borde, "D") ~= nil
	local arr = string.sub(borde, 1, 1) == "A"
	local aba = string.sub(borde, 1, 1) == "B"
	local ax = if izq then 0 elseif der then 1 else 0.5
	local ay = if arr then 0 elseif aba then 1 else 0.5
	-- Centrada sobre el borde: mitad afuera, mitad adentro (no tapa el
	-- contenido, que tiene su margen).
	z.AnchorPoint = Vector2.new(0.5, 0.5)
	z.Position = UDim2.fromScale(ax, ay)
	local esquina = (izq or der) and (arr or aba)
	if esquina then
		z.Size = UDim2.fromOffset(g * 2, g * 2)
	elseif izq or der then
		z.Size = UDim2.new(0, g, 1, -g * 2)
	else
		z.Size = UDim2.new(1, -g * 2, 0, g)
	end
	z.Parent = v.Marco
	table.insert(
		v.Conexiones,
		z.InputBegan:Connect(function(input: InputObject)
			empezarOp(v, borde, input)
		end)
	)
	table.insert(v.Zonas, z)
	return z
end

local function limpiar(v: Ventana)
	if op and op.Ventana == v.Id then
		op = nil
	end
	if ajuste and ajuste.V == v then
		salirAjuste(false)
	end
	for _, c in v.Conexiones do
		c:Disconnect()
	end
	table.clear(v.Conexiones)
	if ventanas[v.Id] == v then
		ventanas[v.Id] = nil
	end
	local g = grupos[v.Gui]
	if g then
		g.Ventanas -= 1
		if g.Ventanas <= 0 then
			g.Conexion:Disconnect()
			grupos[v.Gui] = nil
			ReglasVentanas.Quitar(pila, v.Gui:GetFullName())
		end
	end
end

local function guiDe(marco: GuiObject): ScreenGui?
	local x = marco:FindFirstAncestorOfClass("ScreenGui")
	return x
end

-- Registra una ventana. Se llama UNA vez por ventana (al construirla): abrir
-- y cerrar no crea conexiones nuevas. Si el id ya está en uso por otra
-- ventana viva, se le agrega un sufijo (varias instancias del mismo tipo).
function VentanaManager.Registrar(marco: GuiObject, opciones: Opciones): Manejador?
	if not RunService:IsClient() then
		return nil
	end
	local gui = guiDe(marco)
	if not gui then
		warn(`[Ventanas] {marco:GetFullName()} no está dentro de una ScreenGui: no se registra`)
		return nil
	end
	local id = if ReglasVentanas.IdValido(opciones.Id) then opciones.Id else "Ventana"
	if ventanas[id] then
		local n = 2
		while ventanas[string.sub(id, 1, 29) .. "_" .. n] do
			n += 1
		end
		id = string.sub(id, 1, 29) .. "_" .. n
	end
	local v: Ventana = {
		Id = id,
		Marco = marco,
		Gui = gui,
		Lim = {
			MinW = opciones.MinW or 300,
			MinH = opciones.MinH or 220,
			MaxW = opciones.MaxW,
			MaxH = opciones.MaxH,
			Proporcion = opciones.Proporcion,
		},
		Inicial = marco.Size,
		Norm = nil,
		Max = false,
		Previa = nil,
		Leida = false,
		Geo = nil,
		Conexiones = {},
		Zonas = {},
		AlCambiar = opciones.AlCambiarTamano,
		Ayuda = nil,
	}
	ventanas[id] = v
	-- El tamaño mínimo lo maneja el gestor (en unidades locales); un
	-- UISizeConstraint propio de la ventana se lo pisaría.
	local viejo = marco:FindFirstChild("TamanoMinimo")
	if viejo then
		viejo:Destroy()
	end
	local g = grupos[gui]
	if g then
		g.Ventanas += 1
	else
		grupos[gui] = {
			Gui = gui,
			Ventanas = 1,
			Conexion = gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
				for _, otra in ventanas do
					if otra.Gui == gui and not (op and op.Ventana == otra.Id) then
						refrescar(otra)
					end
				end
			end),
		}
	end

	-- Título: de acá se arrastra. Active para que el clic no llegue al mundo.
	local titulo = opciones.Titulo
	if titulo then
		titulo.Active = true
		table.insert(
			v.Conexiones,
			titulo.InputBegan:Connect(function(input: InputObject)
				empezarOp(v, "Mover", input)
			end)
		)
	end
	-- Bordes y esquinas.
	local grosor = ReglasVentanas.GrosorBorde(UserInputService.TouchEnabled)
	for _, b: ReglasVentanas.Borde in ReglasVentanas.Bordes do
		zona(v, b, grosor)
	end
	-- Tocar cualquier parte de la ventana la trae al frente.
	table.insert(
		v.Conexiones,
		marco.InputBegan:Connect(function(input: InputObject)
			local t = input.UserInputType
			if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
				enfocar(v)
			end
		end)
	)

	-- ✥ ▢ ⟲ a la izquierda de la X.
	local cerrar = opciones.Cerrar
	if cerrar and not opciones.SinBotones then
		local paso = cerrar.Size.X.Offset + 4
		local function junto(k: number, b: TextButton)
			b.AnchorPoint = cerrar.AnchorPoint
			b.Size = cerrar.Size
			b.Position = cerrar.Position - UDim2.fromOffset(paso * k, 0)
			b.ZIndex = cerrar.ZIndex
		end
		local bMax = boton(marco, "▢", "BotonMaximizar")
		junto(1, bMax)
		local bRest = boton(marco, "⟲", "BotonRestaurar")
		junto(2, bRest)
		local bAjuste = boton(marco, "✥", "BotonAjustar")
		junto(3, bAjuste)
		table.insert(
			v.Conexiones,
			bMax.Activated:Connect(function()
				alternarMaximizar(v)
			end)
		)
		table.insert(
			v.Conexiones,
			bRest.Activated:Connect(function()
				restaurarVentana(v)
			end)
		)
		table.insert(
			v.Conexiones,
			bAjuste.Activated:Connect(function()
				entrarAjuste(v)
			end)
		)
	end

	-- Abrir: lugar guardado (o el de esta sesión), ajustado a la pantalla de
	-- ahora, y al frente. Cerrar: se cancela cualquier operación en curso.
	table.insert(
		v.Conexiones,
		marco:GetPropertyChangedSignal("Visible"):Connect(function()
			if marco.Visible then
				if not v.Leida and v.Norm == nil and not v.Max then
					v.Leida = true
					local g2 = guardadaDelPerfil(v.Id)
					if g2 then
						v.Max = g2.Max == true
						local sinMax = table.clone(g2)
						sinMax.Max = nil
						if v.Max then
							v.Previa = sinMax
						else
							v.Norm = sinMax
						end
					end
				end
				refrescar(v)
				enfocar(v)
			else
				if op and op.Ventana == v.Id then
					op = nil -- se cerró durante el arrastre: no se guarda nada
				end
				if ajuste and ajuste.V == v then
					salirAjuste(false)
				end
			end
		end)
	)
	table.insert(
		v.Conexiones,
		marco.Destroying:Connect(function()
			limpiar(v)
		end)
	)
	table.insert(
		v.Conexiones,
		marco.AncestryChanged:Connect(function()
			if not marco:IsDescendantOf(game) then
				limpiar(v)
			end
		end)
	)
	refrescar(v)

	return {
		Id = id,
		Restaurar = function()
			restaurarVentana(v)
		end,
		Maximizar = function()
			alternarMaximizar(v)
		end,
		Enfocar = function()
			enfocar(v)
		end,
		Geometria = function(): Geo?
			return v.Geo
		end,
	}
end

-- ¿Hay una ventana siendo movida, redimensionada o ajustada? Quien arrastra
-- otras cosas (tarjetas de habilidad, objetos) no empieza mientras tanto.
function VentanaManager.Ocupado(): boolean
	return op ~= nil or ajuste ~= nil
end

-- «Restablecer posiciones y tamaños de ventanas»: todas a su lugar inicial,
-- y el servidor borra solo esa parte de los ajustes.
function VentanaManager.RestablecerTodas(): boolean
	cancelarOp()
	salirAjuste(false)
	for _, v in ventanas do
		v.Norm = nil
		v.Max = false
		v.Previa = nil
		v.Leida = true
		refrescar(v)
	end
	-- Lo pendiente de guardar ya no vale.
	table.clear(guardador.Pendientes)
	local r = NetworkBridge.Client.Invoke("GuardarVentana", "*Restablecer*")
	return r.Success
end

------------------------------------------------------------------------
-- Para la QA en Studio (no lo usa ninguna interfaz)
------------------------------------------------------------------------

export type Estado = {
	Id: string,
	Visible: boolean,
	Geo: Geo?,
	Area: Area,
	Orden: number,
	Max: boolean,
	Zonas: number,
	Conexiones: number,
}

function VentanaManager.Estado(): { Estado }
	local out: { Estado } = {}
	for _, v in ventanas do
		table.insert(out, {
			Id = v.Id,
			Visible = v.Marco.Visible,
			Geo = v.Geo,
			Area = areaDe(v),
			Orden = v.Gui.DisplayOrder,
			Max = v.Max,
			Zonas = #v.Zonas,
			Conexiones = #v.Conexiones,
		})
	end
	table.sort(out, function(a, b)
		return a.Id < b.Id
	end)
	return out
end

-- Simula un arrastre (Mover o un borde) por el MISMO camino que el puntero:
-- empezar, moverse en `pasos` eventos y soltar (o cancelar).
function VentanaManager.Simular(id: string, tipo: string, dx: number, dy: number, pasos: number, final: string): boolean
	local v = ventanas[id]
	if not v or op or ajuste or not v.Marco.Visible then
		return false
	end
	local geo = v.Geo or geoObjetivo(v)
	op = {
		Ventana = id,
		Tipo = tipo :: any,
		Puntero = "Mouse",
		InicioX = 500,
		InicioY = 400,
		Geo0 = geo,
		Escala = escalaDe(v.Gui),
	}
	enfocar(v)
	for i = 1, math.max(1, pasos) do
		moverOp(500 + dx * i / pasos, 400 + dy * i / pasos)
	end
	if final == "Cancelar" then
		cancelarOp()
	elseif final == "Cerrar" then
		v.Marco.Visible = false
	elseif final == "Destruir" then
		v.Marco:Destroy()
	else
		terminarOp()
	end
	return true
end

-- Simula otra resolución (área útil en píxeles); nil vuelve a la real.
function VentanaManager.ForzarArea(tam: Vector2?)
	areaForzada = tam
	for _, v in ventanas do
		refrescar(v)
	end
end

function VentanaManager.Pendientes(): number
	local n = 0
	for _ in guardador.Pendientes do
		n += 1
	end
	return n
end

function VentanaManager.Accion(id: string, accion: string): boolean
	local v = ventanas[id]
	if not v then
		return false
	end
	if accion == "Maximizar" then
		alternarMaximizar(v)
	elseif accion == "Restaurar" then
		restaurarVentana(v)
	elseif accion == "Enfocar" then
		enfocar(v)
	elseif accion == "Ajustar" then
		entrarAjuste(v)
	elseif accion == "SalirAjuste" then
		salirAjuste(true)
	else
		return false
	end
	return true
end

return VentanaManager
