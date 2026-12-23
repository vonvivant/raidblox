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
--   * con UN botón ⋮ junto a su X (21/12) que abre la organización rápida:
--     posiciones (izquierda, centro, derecha, original), tamaños (compacto,
--     mediano, pantalla completa) y el modo ajuste con mando o teclado. Lo
--     que se ofrece depende de la pantalla (ReglasVentanas.PresetsDisponibles:
--     en un teléfono nada de mitades). Doble clic (o doble toque) en el título
--     maximiza y restaura;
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
	SinBotones: boolean?, -- no agregar el botón ⋮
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
	BotonMenu: GuiButton?,
	UltimoClic: { T: number, X: number, Y: number }?,
	Agarre: GuiObject?,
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

type Ajuste = {
	V: Ventana,
	Modo: "Mover" | "Tamano",
	Geo0: Geo,
	Max0: boolean,
	Dir: Vector2,
	Teclas: { [Enum.KeyCode]: boolean },
	Preset: string?, -- el último preset elegido en esta sesión de ajuste
	Max: boolean, -- el preset elegido fue pantalla completa
}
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
-- Otra ventana abierta (anterior / siguiente) y presets (anterior / siguiente).
local TECLAS_VENTANA: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.ButtonL1] = -1,
	[Enum.KeyCode.ButtonR1] = 1,
	[Enum.KeyCode.Q] = -1,
	[Enum.KeyCode.E] = 1,
}
local TECLAS_PRESET: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.ButtonL2] = -1,
	[Enum.KeyCode.ButtonR2] = 1,
	[Enum.KeyCode.Z] = -1,
	[Enum.KeyCode.C] = 1,
}
local VELOCIDAD_AJUSTE = 520 -- unidades locales por segundo

local salirAjuste: (confirmar: boolean) -> ()
local restaurarVentana: (v: Ventana) -> ()
local entrarAjuste: (v: Ventana) -> ()
local conexionAjuste: RBXScriptConnection? = nil

-- El dispositivo que el jugador está usando ahora (para las ayudas).
local function dispositivoActual(): ReglasVentanas.Dispositivo
	return ReglasVentanas.Dispositivo(UserInputService:GetLastInputType().Name)
end

local function tactil(): boolean
	return UserInputService.TouchEnabled
end

-- Los presets que tiene sentido ofrecer para esta ventana en esta pantalla.
local function presetsDe(v: Ventana): ({ ReglasVentanas.Preset }, { ReglasVentanas.Preset })
	local area = areaDe(v)
	return ReglasVentanas.PresetsDisponibles(ReglasVentanas.ClasePantalla(area, tactil()), area, limitesDe(v))
end

local function textoAyuda(a: Ajuste): string
	local base = ReglasVentanas.TextoAjuste(a.Modo, dispositivoActual())
	local p = a.Preset
	return if p then `{base} · {ReglasVentanas.NombrePreset[p] or p}` else base
end

local function refrescarAyuda()
	local a = ajuste
	local ayuda = a and a.V.Ayuda
	if a and ayuda then
		ayuda.Text = textoAyuda(a)
	end
end

-- Ventanas abiertas, en un orden estable (para LB/RB y Q/E).
local function abiertas(): { string }
	local ids: { string } = {}
	for id, v in ventanas do
		if v.Marco.Visible and v.Marco.Parent then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return ids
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
		refrescarAyuda()
	elseif k == Enum.KeyCode.ButtonA or k == Enum.KeyCode.Return or k == Enum.KeyCode.KeypadEnter then
		salirAjuste(true)
	elseif k == Enum.KeyCode.ButtonB or k == Enum.KeyCode.Escape then
		salirAjuste(false)
	elseif k == Enum.KeyCode.ButtonX or k == Enum.KeyCode.R then
		local v = a.V
		salirAjuste(false)
		restaurarVentana(v)
	elseif TECLAS_PRESET[k] then
		-- Recorre los presets de esta pantalla. Es una vista previa: A/Enter
		-- la guarda como cualquier ajuste; B/Esc vuelve a como estaba.
		local pos, tam = presetsDe(a.V)
		local lista: { string } = {}
		for _, p in pos do
			table.insert(lista, p)
		end
		for _, p in tam do
			table.insert(lista, p)
		end
		local p = ReglasVentanas.Siguiente(lista, a.Preset or "", TECLAS_PRESET[k])
		if p then
			local area = areaDe(a.V)
			local geo, max = ReglasVentanas.Preset(p, a.V.Geo or a.Geo0, geoInicial(a.V, area), area, limitesDe(a.V))
			a.Preset = p
			a.Max = max
			aplicar(a.V, geo)
			refrescarAyuda()
		end
	elseif TECLAS_VENTANA[k] then
		-- Otra ventana abierta: lo hecho en esta queda guardado.
		local siguiente = ReglasVentanas.Siguiente(abiertas(), a.V.Id, TECLAS_VENTANA[k])
		local otra = siguiente and ventanas[siguiente]
		if otra and otra ~= a.V then
			salirAjuste(true)
			entrarAjuste(otra)
		end
	end
	return Enum.ContextActionResult.Sink
end

entrarAjuste = function(v: Ventana)
	if op or ajuste or not v.Marco.Visible then
		return
	end
	local geo = v.Geo or geoObjetivo(v)
	local a: Ajuste = {
		V = v,
		Modo = "Mover",
		Geo0 = geo,
		Max0 = v.Max,
		Dir = Vector2.zero,
		Teclas = {},
		Preset = nil,
		Max = v.Max,
	}
	ajuste = a
	enfocar(v)
	InterfazModal.Abrir("Ventanas")
	local ayuda = Instance.new("TextLabel")
	ayuda.Name = "AyudaAjuste"
	ayuda.AnchorPoint = Vector2.new(0.5, 1)
	ayuda.Position = UDim2.new(0.5, 0, 0, -4)
	ayuda.Size = UDim2.new(1, 0, 0, 34)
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
	for kc in TECLAS_VENTANA do
		table.insert(teclas, kc)
	end
	for kc in TECLAS_PRESET do
		table.insert(teclas, kc)
	end
	-- Prioridad alta y Sink: mientras se ajusta, ninguna de estas entradas
	-- lanza habilidades, toma pociones, elige objetivos (LT/RT), hace parry
	-- (LB), mueve tarjetas ni al personaje.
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
		aj.Max = false -- mover o cambiar el tamaño a mano deja de ser pantalla completa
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
		if a.Max then
			-- Pantalla completa: lo mismo que ▢/doble clic (vuelve a lo de antes).
			if not v.Max then
				v.Previa = ReglasVentanas.Normalizar(a.Geo0, areaDe(v))
			end
			v.Max = true
		else
			v.Max = false
			v.Previa = nil
			v.Norm = ReglasVentanas.Normalizar(v.Geo, areaDe(v))
		end
		marcarGuardado(v)
	elseif v.Marco.Visible then
		aplicar(v, a.Geo0)
	end
end

if RunService:IsClient() then
	-- Cambió de mando a teclado (o al revés) a mitad del ajuste: la ayuda sigue
	-- al dispositivo.
	UserInputService.LastInputTypeChanged:Connect(refrescarAyuda)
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

-- Un preset: la misma geometría y el mismo guardado que un arrastre (Norm
-- normalizada y marcarGuardado); pantalla completa y original son ▢ y ⟲.
local function aplicarPreset(v: Ventana, nombre: string)
	if not v.Marco.Visible then
		return
	end
	if nombre == "Completa" then
		if not v.Max then
			alternarMaximizar(v)
		end
		return
	elseif nombre == "Original" then
		restaurarVentana(v)
		return
	end
	local area = areaDe(v)
	local geo = ReglasVentanas.Preset(nombre, v.Geo or geoObjetivo(v), geoInicial(v, area), area, limitesDe(v))
	v.Max = false
	v.Previa = nil
	v.Norm = ReglasVentanas.Normalizar(geo, area)
	refrescar(v)
	marcarGuardado(v)
end

------------------------------------------------------------------------
-- Menú de organización rápida (⋮)
------------------------------------------------------------------------

local ACCION_MENU = "VentanaMenu"
local menu: { V: Ventana, Marco: Frame, Items: { [string]: TextButton } }? = nil
local conexionMenu: RBXScriptConnection? = nil

local function cerrarMenu()
	local m = menu
	if not m then
		return
	end
	menu = nil
	ContextActionService:UnbindAction(ACCION_MENU)
	local c = conexionMenu
	if c then
		c:Disconnect()
		conexionMenu = nil
	end
	if m.Marco.Parent then
		m.Marco:Destroy()
	end
	-- Con el mando, la selección vuelve al ⋮ (no queda en el aire).
	local b = m.V.BotonMenu
	if b and GuiService.SelectedObject ~= nil and b.Parent and m.V.Marco.Visible then
		GuiService.SelectedObject = b
	end
end

local function itemMenu(padre: Instance, texto: string, nombre: string, alto: number, orden: number): TextButton
	local b = Instance.new("TextButton")
	b.Name = nombre
	b.Text = texto
	b.Font = Enum.Font.GothamBold
	b.TextSize = if alto >= 40 then 16 else 14
	b.TextColor3 = Color3.fromRGB(235, 235, 245)
	b.BackgroundColor3 = Color3.fromRGB(44, 44, 62)
	b.AutoButtonColor = true
	b.Selectable = true
	b.Size = UDim2.new(1, 0, 0, alto)
	b.LayoutOrder = orden
	b.ZIndex = 101
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = b
	b.Parent = padre
	return b
end

local function rotuloMenu(padre: Instance, texto: string, orden: number)
	local t = Instance.new("TextLabel")
	t.Name = "Rotulo" .. texto
	t.Text = texto
	t.Font = Enum.Font.GothamBold
	t.TextSize = 12
	t.TextColor3 = Color3.fromRGB(160, 160, 185)
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.BackgroundTransparency = 1
	t.Size = UDim2.new(1, 0, 0, 16)
	t.LayoutOrder = orden
	t.ZIndex = 101
	t.Parent = padre
end

local function abrirMenu(v: Ventana)
	if menu and menu.V == v then
		cerrarMenu()
		return
	end
	cerrarMenu()
	if op or ajuste or not v.Marco.Visible then
		return
	end
	enfocar(v)
	local disp: ReglasVentanas.Dispositivo = dispositivoActual()
	local alto = if tactil() then 40 else 30
	local ancho = 230
	local m = Instance.new("Frame")
	m.Name = "MenuVentana"
	m.BackgroundColor3 = Color3.fromRGB(22, 22, 32)
	m.BackgroundTransparency = 0.02
	m.BorderSizePixel = 0
	m.Active = true -- el toque en el menú no llega al mundo
	m.ZIndex = 100
	m.AutomaticSize = Enum.AutomaticSize.Y
	m.Size = UDim2.fromOffset(ancho, 0)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = m
	local pad = Instance.new("UIPadding")
	for _, lado in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		(pad :: any)[lado] = UDim.new(0, 8)
	end
	pad.Parent = m
	local lista = Instance.new("UIListLayout")
	lista.SortOrder = Enum.SortOrder.LayoutOrder
	lista.Padding = UDim.new(0, 4)
	lista.Parent = m
	local items: { [string]: TextButton } = {}
	local pos, tam = presetsDe(v)
	local orden = 0
	local function seccion(nombre: string, presets: { ReglasVentanas.Preset })
		orden += 1
		rotuloMenu(m, nombre, orden)
		for _, p in presets do
			orden += 1
			local texto = ReglasVentanas.NombrePreset[p] or p
			if p == "Completa" and v.Max then
				texto = "Salir de pantalla completa"
			end
			local b = itemMenu(m, texto, "Preset" .. p, alto, orden)
			items[p] = b
			b.Activated:Connect(function()
				cerrarMenu()
				if p == "Completa" and v.Max then
					alternarMaximizar(v)
				else
					aplicarPreset(v, p)
				end
			end)
		end
	end
	seccion("Posición", pos)
	seccion("Tamaño", tam)
	local etiqueta = ReglasVentanas.EtiquetaAjuste(disp)
	if etiqueta then
		orden += 1
		local b = itemMenu(m, etiqueta, "Ajustar", alto, orden)
		items.Ajustar = b
		b.Activated:Connect(function()
			cerrarMenu()
			entrarAjuste(v)
		end)
	end
	-- Lugar: debajo del ⋮, en la ScreenGui de la ventana (encima de todo lo de
	-- ella) y siempre entero dentro del área.
	local e = escalaDe(v.Gui)
	local area = areaDe(v)
	local boton = v.BotonMenu
	local x, y = area.W - ancho - 8, 8
	if boton then
		local rel = boton.AbsolutePosition - v.Gui.AbsolutePosition
		x = (rel.X + boton.AbsoluteSize.X) / e - ancho
		y = (rel.Y + boton.AbsoluteSize.Y) / e + 4
	end
	m.Parent = v.Gui
	local altoMenu = m.AbsoluteSize.Y / e
	x = math.max(4, math.min(x, area.W - ancho - 4))
	y = math.max(4, math.min(y, area.H - altoMenu - 4))
	m.Position = UDim2.fromOffset(math.round(x), math.round(y))
	menu = { V = v, Marco = m, Items = items }
	-- Con el mando, la selección entra al menú; B lo cierra.
	if disp == "Mando" then
		local primero = items[pos[1]] or items[tam[1]]
		if primero then
			GuiService.SelectedObject = primero
		end
	end
	ContextActionService:BindActionAtPriority(ACCION_MENU, function(_, estado: Enum.UserInputState)
		if estado == Enum.UserInputState.Begin then
			cerrarMenu()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 20, Enum.KeyCode.ButtonB, Enum.KeyCode.Escape)
	-- Tocar o hacer clic fuera del menú lo cierra (sin tragarse ese toque).
	conexionMenu = UserInputService.InputBegan:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then
			return
		end
		local mm = menu
		if not mm then
			return
		end
		local p = Vector2.new(input.Position.X, input.Position.Y)
		local function sobre(o: GuiObject?): boolean
			if not o then
				return false
			end
			local a0, t0 = o.AbsolutePosition, o.AbsoluteSize
			return p.X >= a0.X and p.Y >= a0.Y and p.X <= a0.X + t0.X and p.Y <= a0.Y + t0.Y
		end
		if not sobre(mm.Marco) and not sobre(mm.V.BotonMenu) then
			cerrarMenu()
		end
	end)
end

------------------------------------------------------------------------
-- Clic en el título: arrastrar, o doble clic para maximizar
------------------------------------------------------------------------

local function alApretarTitulo(v: Ventana, input: InputObject)
	local t = input.UserInputType
	if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then
		return
	end
	local ahora = os.clock()
	local u = v.UltimoClic
	-- Un aviso repetido en el mismo instante y lugar no cuenta. OJO: no se
	-- compara el InputObject, porque Roblox REUSA el mismo objeto en cada clic
	-- del mouse (así se rompió el arrastre el 21/12: tras el primer clic se
	-- ignoraban todos los demás).
	if
		u
		and ahora - u.T < ReglasVentanas.DobleClic.MinSegundos
		and math.abs(input.Position.X - u.X) <= 1
		and math.abs(input.Position.Y - u.Y) <= 1
	then
		return
	end
	if u and ReglasVentanas.EsDobleClic(u.T, u.X, u.Y, ahora, input.Position.X, input.Position.Y) then
		v.UltimoClic = nil
		cancelarOp()
		alternarMaximizar(v)
		return
	end
	v.UltimoClic = { T = ahora, X = input.Position.X, Y = input.Position.Y }
	empezarOp(v, "Mover", input)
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
	if menu and menu.V == v then
		cerrarMenu()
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
		BotonMenu = nil,
		UltimoClic = nil,
		Agarre = nil,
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
	local cerrar = opciones.Cerrar
	if titulo then
		-- UN solo receptor del clic en el título: la franja de agarre, que
		-- tapa el texto. Si el texto también escuchara, un clic llegaría dos
		-- veces en el mismo instante y se tomaría como doble clic (maximizaba
		-- la ventana y cortaba el arrastre: reporte del 21/12).
		titulo.Active = false
		-- Franja de agarre: toda la barra de título (44 de alto) hasta los
		-- botones, no solo el texto. Con el dedo se agarra cómodo.
		local reservado = if cerrar then (cerrar.Size.X.Offset + 4) * 2 + 12 else 12
		local agarre = Instance.new("Frame")
		agarre.Name = "AgarreTitulo"
		agarre.BackgroundTransparency = 1
		agarre.Active = true
		agarre.Size = UDim2.new(1, -reservado, 0, 44)
		agarre.ZIndex = 40
		agarre.Parent = marco
		v.Agarre = agarre
		table.insert(
			v.Conexiones,
			agarre.InputBegan:Connect(function(input: InputObject)
				alApretarTitulo(v, input)
			end)
		)
	end
	-- Bordes y esquinas.
	local grosor = ReglasVentanas.GrosorBorde(UserInputService.TouchEnabled)
	for _, b: ReglasVentanas.Borde in ReglasVentanas.Bordes do
		local z = zona(v, b, grosor)
		if b == "BD" and UserInputService.TouchEnabled then
			-- En táctil, la esquina para cambiar el tamaño se ve.
			local marca = Instance.new("TextLabel")
			marca.Name = "MarcaEsquina"
			marca.BackgroundTransparency = 1
			marca.Text = "◢"
			marca.TextScaled = true
			marca.TextColor3 = Color3.fromRGB(255, 210, 60)
			marca.TextTransparency = 0.25
			marca.Size = UDim2.fromOffset(18, 18)
			marca.AnchorPoint = Vector2.new(1, 1)
			marca.Position = UDim2.fromScale(0.5, 0.5)
			marca.ZIndex = 51
			marca.Parent = z
		end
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

	-- Un solo botón ⋮ a la izquierda de la X: la organización rápida.
	if cerrar and not opciones.SinBotones then
		-- Los tres puntos se dibujan con marcos: el carácter ⋮ no está en la
		-- fuente y se veía como un rectángulo vacío.
		local bMenu = boton(marco, "", "BotonOrganizar")
		for i = -1, 1 do
			local punto = Instance.new("Frame")
			punto.Name = "Punto"
			punto.AnchorPoint = Vector2.new(0.5, 0.5)
			punto.Position = UDim2.new(0.5, 0, 0.5, i * 7)
			punto.Size = UDim2.fromOffset(4, 4)
			punto.BorderSizePixel = 0
			punto.BackgroundColor3 = Color3.fromRGB(235, 235, 245)
			punto.Active = false
			local redondo = Instance.new("UICorner")
			redondo.CornerRadius = UDim.new(1, 0)
			redondo.Parent = punto
			punto.Parent = bMenu
		end
		bMenu.AnchorPoint = cerrar.AnchorPoint
		bMenu.Size = cerrar.Size
		bMenu.Position = cerrar.Position - UDim2.fromOffset(cerrar.Size.X.Offset + 4, 0)
		bMenu.ZIndex = math.max(cerrar.ZIndex, 41)
		v.BotonMenu = bMenu
		table.insert(
			v.Conexiones,
			bMenu.Activated:Connect(function()
				abrirMenu(v)
			end)
		)
	end
	-- La X queda por encima de la franja de agarre.
	if cerrar and cerrar.ZIndex <= 40 then
		cerrar.ZIndex = 41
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
				if menu and menu.V == v then
					cerrarMenu()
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
	elseif accion == "CancelarAjuste" then
		salirAjuste(false)
	elseif accion == "Menu" then
		abrirMenu(v)
	elseif accion == "CerrarMenu" then
		cerrarMenu()
	elseif string.sub(accion, 1, 7) == "Preset:" then
		aplicarPreset(v, string.sub(accion, 8))
	else
		return false
	end
	return true
end

-- Para la QA: el menú abierto (sus entradas y si entra en pantalla).
function VentanaManager.Menu(): { Ventana: string, Items: { string }, Dentro: boolean, Ancho: number, Alto: number }?
	local m = menu
	if not m then
		return nil
	end
	local items: { string } = {}
	for _, hijo in m.Marco:GetChildren() do
		if hijo:IsA("TextButton") then
			table.insert(items, hijo.Name .. "=" .. hijo.Text)
		end
	end
	table.sort(items)
	local g = m.V.Gui
	local a0, t0 = m.Marco.AbsolutePosition - g.AbsolutePosition, m.Marco.AbsoluteSize
	local tam = g.AbsoluteSize
	return {
		Ventana = m.V.Id,
		Items = items,
		Dentro = a0.X >= -1 and a0.Y >= -1 and a0.X + t0.X <= tam.X + 1 and a0.Y + t0.Y <= tam.Y + 1,
		Ancho = t0.X,
		Alto = t0.Y,
	}
end

-- Para la QA: una tecla del modo ajuste por el mismo manejador que el mando
-- (no es entrada real: la suite no puede pulsar botones físicos).
function VentanaManager.TeclaAjuste(tecla: Enum.KeyCode): boolean
	if not ajuste then
		return false
	end
	local falso = { KeyCode = tecla, Position = Vector3.zero, UserInputState = Enum.UserInputState.Begin }
	alAjuste(ACCION_AJUSTE, Enum.UserInputState.Begin, falso :: any)
	return true
end

function VentanaManager.EnAjuste(): string?
	local a = ajuste
	return if a then a.V.Id else nil
end

-- Para la QA: un clic en el título por el mismo manejador. `repetir` entrega
-- el MISMO aviso dos veces (como si dos receptores lo recibieran).
function VentanaManager.ClicTitulo(id: string, x: number, y: number, repetir: boolean?): boolean
	local v = ventanas[id]
	if not v then
		return false
	end
	local falso = { UserInputType = Enum.UserInputType.MouseButton1, Position = Vector3.new(x, y, 0) }
	alApretarTitulo(v, falso :: any)
	if repetir then
		alApretarTitulo(v, falso :: any)
	end
	cancelarOp()
	return true
end

-- Para la QA: varias pulsaciones separadas con UN MISMO objeto de entrada,
-- como hace Roblox con el mouse. Devuelve cuántas empezaron un arrastre.
local entradaReusada = {
	UserInputType = Enum.UserInputType.MouseButton1,
	UserInputState = Enum.UserInputState.Begin,
	Position = Vector3.new(0, 0, 0),
}
function VentanaManager.ArrastresConEntradaReusada(id: string, veces: number, x: number, y: number): number
	local v = ventanas[id]
	if not v then
		return -1
	end
	local empezados = 0
	for i = 1, veces do
		entradaReusada.Position = Vector3.new(x + i * 40, y, 0)
		alApretarTitulo(v, entradaReusada :: any)
		local o = op
		if o ~= nil and o.Ventana == v.Id then
			empezados += 1
		end
		cancelarOp()
		v.UltimoClic = nil
		task.wait(0.1)
	end
	return empezados
end

-- Para la QA: cuántos objetos del gestor escuchan el clic del título en ese
-- punto de la pantalla, según lo que Roblox tiene realmente debajo.
function VentanaManager.ReceptoresTitulo(id: string, x: number, y: number): (number, number)
	local v = ventanas[id]
	local jugador = game:GetService("Players").LocalPlayer
	local pg = jugador and jugador:FindFirstChildOfClass("PlayerGui")
	if not v or not pg then
		return -1, -1
	end
	local receptores, total = 0, 0
	for _, o in pg:GetGuiObjectsAtPosition(x, y) do
		if o:IsDescendantOf(v.Marco) then
			total += 1
			if o == v.Agarre then
				receptores += 1
			end
		end
	end
	return receptores, total
end

function VentanaManager.Dispositivo(): string
	return dispositivoActual()
end

return VentanaManager
