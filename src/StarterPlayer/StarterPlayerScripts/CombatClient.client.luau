--!strict
-- CombatClient: selección de objetivo y uso de habilidades en PC, móvil y consola.
--
-- Objetivo:
--   PC:      Tab (siguiente enemigo), clic sobre un enemigo o aliado, clic en el vacío para limpiar.
--   Móvil:   tocar un enemigo o aliado (tocar el vacío limpia).
--   Consola: R2 / L2 para pasar al siguiente / anterior enemigo.
-- Habilidades:
--   PC:      1 2 3 4 y F (parry).
--   Consola: X Y B y flecha arriba; L1 (parry).
--   Móvil:   tocar los botones de la barra de acción.
--
-- El cliente solo pide; el servidor valida rango, maná, cooldown y estado.
-- HUD (Fase 7): marco del jugador (retrato, nivel, vida, maná, XP), marco del
-- objetivo (vida y buffs/debuffs con cuenta regresiva), barra de casteo y
-- barra centrada de skills y pociones personalizadas (4 o 16 casillas),
-- con recarga circular. Parry, pociones y montura NO ocupan casillas del HUD;
-- sus controles independientes de teclado/mando permanecen disponibles.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local EventosCliente = require(game:GetService("ReplicatedStorage").Modules.EventosCliente)
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local SummonerConfig = require(ReplicatedStorage.Configs.SummonerConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local Avisos = require(ReplicatedStorage.Modules.Avisos)
local Apuntado = require(ReplicatedStorage.Modules.Apuntado)
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local EstadoCliente = require(ReplicatedStorage.Modules.EstadoCliente)
local Hud = require(ReplicatedStorage.Modules.Hud)
local UIKit = require(ReplicatedStorage.Modules.UIKit)
local HabilidadTipos = require(ReplicatedStorage.Configs.HabilidadTipos)
local IconosHabilidad = require(ReplicatedStorage.Modules.IconosHabilidad)
local ItemCatalog = require(ReplicatedStorage.Configs.ItemCatalog)
local ConsumiblesConfig = require(ReplicatedStorage.Configs.ConsumiblesConfig)
local ControlesGamepad = require(ReplicatedStorage.Configs.ControlesGamepad)
local ModificadorGamepad = require(ReplicatedStorage.Modules.ModificadorGamepad)
local AccionesClaseCliente = require(ReplicatedStorage.Modules.AccionesClaseCliente)
local InterfazModal = require(ReplicatedStorage.Modules.InterfazModal)
local BarrasVisuales = require(ReplicatedStorage.Modules.BarrasVisuales)
local ArrastreTarjetas = require(ReplicatedStorage.Modules.ArrastreTarjetas)
local VentanaManager = require(ReplicatedStorage.Modules.VentanaManager)
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")

local jugador = Players.LocalPlayer
local playerGui = jugador:WaitForChild("PlayerGui")

local ALCANCE_TAB = 60

------------------------------------------------------------------------
-- Estado local (solo para mostrar)
------------------------------------------------------------------------

local objetivo: Model? = nil
local companeroSeleccionado: number? = nil
local relacionObjetivo: "Enemigo" | "Aliado" | "Neutral" = "Enemigo"
local cooldowns: { [number]: number } = {} -- índice -> listo en (tiempo de servidor); 0 = parry
local gcdHasta = 0
local casteo: { Hasta: number, Nombre: string, Inicio: number }? = nil

local function ahora(): number
	return Workspace:GetServerTimeNow()
end

local function claseIdActual(): string?
	local clase = jugador:GetAttribute("Clase")
	return if typeof(clase) == "string" then clase else nil
end

-- Clave de vista para las barras y el catálogo: la clase o, para el Mago
-- Elemental, "MagoElemental/<ELEMENTO>" con el elemento que publica el
-- servidor (atributo solo visual; el servidor autoriza con el perfil).
local function claveVistaActual(): string?
	return ClassConfig.ClaveVista(claseIdActual(), jugador:GetAttribute("ElementoActivo"))
end

local function claseActual(): ClassConfig.DefinicionClase?
	local clase = claseIdActual()
	return if clase then ClassConfig.Clases[clase] else nil
end

-- Todas las habilidades del catálogo de la clase están disponibles.
-- La posición visual de una tarjeta NO determina si se puede ejecutar.
-- Summoner conserva las habilidades derivadas de la invocación activa.
local function barrasActuales(): { string }
	-- Summoner: las barras las arma la entidad invocada (el servidor hace lo
	-- mismo con su estado; esto es solo lo que se dibuja).
	if claseIdActual() == "Summoner" then
		local arquetipo = jugador:GetAttribute("InvocacionArquetipo")
		return SummonerConfig.BarrasDerivadas(if typeof(arquetipo) == "string" then arquetipo else nil)
	end
	return ClassConfig.HabilidadesDisponibles(claveVistaActual())
end

local function combatienteVivo(modelo: Model?): boolean
	if not modelo or not modelo.Parent then
		return false
	end
	local h = modelo:FindFirstChildOfClass("Humanoid")
	return h ~= nil and h.Health > 0 and modelo:GetAttribute("Bando") ~= nil
end

------------------------------------------------------------------------
-- Indicador de objetivo
------------------------------------------------------------------------

local resaltado = Instance.new("Highlight")
resaltado.Name = "ObjetivoRaidBlox"
resaltado.FillTransparency = 0.85
resaltado.OutlineTransparency = 0
resaltado.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop

local flecha = Instance.new("BillboardGui")
flecha.Name = "FlechaObjetivo"
flecha.Size = UDim2.fromOffset(40, 40)
flecha.StudsOffset = Vector3.new(0, 3.5, 0)
flecha.AlwaysOnTop = true
local icono = Instance.new("TextLabel")
icono.Size = UDim2.fromScale(1, 1)
icono.BackgroundTransparency = 1
icono.Text = "▼"
icono.TextScaled = true
icono.Font = Enum.Font.GothamBlack
icono.Parent = flecha

local function seleccionar(modelo: Model?)
	companeroSeleccionado = nil
	jugador:SetAttribute("ObjetivoPartyLocal", nil)
	if modelo and not combatienteVivo(modelo) then
		modelo = nil
	end
	objetivo = modelo
	if modelo then
		local enemigo = modelo:GetAttribute("Bando") == "Enemigos"
		relacionObjetivo = if enemigo then "Enemigo" else "Aliado"
		-- Un jugador es enemigo si es de otro bando (y no es Neutral); con un
		-- Neutral de por medio la relación es neutral (no se pueden atacar).
		local otro = Players:GetPlayerFromCharacter(modelo)
		if otro then
			local suyo, mio = otro:GetAttribute("Bando"), jugador:GetAttribute("Bando")
			enemigo = suyo ~= "Neutral" and suyo ~= mio
			relacionObjetivo = if suyo == mio
				then "Aliado"
				elseif suyo == "Neutral" or mio == "Neutral" then "Neutral"
				else "Enemigo"
		end
		local color = if enemigo then Color3.fromRGB(255, 70, 60) else Color3.fromRGB(90, 230, 120)
		resaltado.OutlineColor = color
		resaltado.FillColor = color
		resaltado.Adornee = modelo
		resaltado.Parent = playerGui
		local cabeza = modelo:FindFirstChild("Head") or modelo.PrimaryPart
		if cabeza and cabeza:IsA("BasePart") then
			flecha.Adornee = cabeza
			flecha.Parent = playerGui
		else
			flecha.Parent = nil
		end
		icono.TextColor3 = color
	else
		-- Sacarlos del árbol alcanza para que dejen de verse.
		resaltado.Parent = nil
		flecha.Parent = nil
	end
end

EventosCliente.SeleccionarCompanero:Connect(function(userId: number?)
	local otro = if userId then Players:GetPlayerByUserId(userId) else nil
	seleccionar(if otro then otro.Character else nil)
	companeroSeleccionado = if otro then userId else nil
	jugador:SetAttribute("ObjetivoPartyLocal", companeroSeleccionado)
end)

-- Enemigos vivos cercanos, ordenados por distancia.
local function enemigosCercanos(): { Model }
	local personaje = jugador.Character
	local raiz = personaje and personaje:FindFirstChild("HumanoidRootPart")
	if not raiz or not raiz:IsA("BasePart") then
		return {}
	end
	local lista: { { modelo: Model, d: number } } = {}
	local carpeta = Workspace:FindFirstChild("Enemigos")
	for _, modelo in if carpeta then carpeta:GetChildren() else {} do
		if modelo:IsA("Model") and combatienteVivo(modelo) then
			local otra = modelo:FindFirstChild("HumanoidRootPart")
			if otra and otra:IsA("BasePart") then
				local d = (otra.Position - raiz.Position).Magnitude
				if d <= ALCANCE_TAB then
					table.insert(lista, { modelo = modelo, d = d })
				end
			end
		end
	end
	-- Jugadores de otro bando (el Neutral es intocable). Si vale el PvP en ese
	-- lugar lo decide el servidor al atacar.
	local miBando = jugador:GetAttribute("Bando")
	for _, otro in Players:GetPlayers() do
		local bando = otro:GetAttribute("Bando")
		local personajeOtro = otro.Character
		if
			otro ~= jugador
			and personajeOtro
			and typeof(bando) == "string"
			and bando ~= "Neutral"
			and bando ~= miBando
			and combatienteVivo(personajeOtro)
		then
			local otra = personajeOtro:FindFirstChild("HumanoidRootPart")
			if otra and otra:IsA("BasePart") then
				local d = (otra.Position - raiz.Position).Magnitude
				if d <= ALCANCE_TAB then
					table.insert(lista, { modelo = personajeOtro, d = d })
				end
			end
		end
	end
	table.sort(lista, function(a, b)
		return a.d < b.d
	end)
	local resultado: { Model } = {}
	for _, e in lista do
		table.insert(resultado, e.modelo)
	end
	return resultado
end

local function ciclar(paso: number)
	local lista = enemigosCercanos()
	if #lista == 0 then
		seleccionar(nil)
		return
	end
	local actual = if objetivo then table.find(lista, objetivo) else nil
	local siguiente = if actual then ((actual - 1 + paso) % #lista) + 1 else 1
	seleccionar(lista[siguiente])
end

-- Busca un combatiente bajo una posición de pantalla.
local function combatienteEnPantalla(posicion: Vector2): Model?
	local camara = Workspace.CurrentCamera
	if not camara then
		return nil
	end
	local rayo = camara:ViewportPointToRay(posicion.X, posicion.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if jugador.Character then { jugador.Character } else {}
	local resultado = Workspace:Raycast(rayo.Origin, rayo.Direction * 300, params)
	if resultado then
		local modelo: Instance? = resultado.Instance
		while modelo and modelo ~= Workspace do
			if modelo:IsA("Model") and modelo:GetAttribute("Bando") ~= nil then
				return modelo
			end
			modelo = modelo.Parent
		end
	end
	-- El rayo no tocó a nadie (personajes chicos o lejanos): se elige el
	-- combatiente vivo más cercano al punto tocado en pantalla, hasta 60 px.
	local mejor: Model? = nil
	local mejorDistancia = 60
	for _, modelo in enemigosCercanos() do
		local cabeza = modelo:FindFirstChild("Head") or modelo:FindFirstChild("HumanoidRootPart")
		if cabeza and cabeza:IsA("BasePart") then
			local punto, visible = camara:WorldToViewportPoint(cabeza.Position)
			if visible then
				local d = (Vector2.new(punto.X, punto.Y) - posicion).Magnitude
				if d < mejorDistancia then
					mejor, mejorDistancia = modelo, d
				end
			end
		end
	end
	return mejor
end

------------------------------------------------------------------------
-- Acciones
------------------------------------------------------------------------

-- Suelta una habilidad (o la usa directamente si no se tensa).
local function soltarHabilidad(indice: number)
	-- Modo apuntado: va el punto bajo la mira y el servidor decide a quién le pega.
	local punto = if Apuntado.Activo then Apuntado.Punto() else nil
	local def = claseActual()
	local h = def and def.Habilidades[indice]
	-- Arcanista: va al objetivo SELECCIONADO aunque la mira esté prendida.
	if h and (h.ObjetivoCualquiera or h.ObjetivoLibre) then
		NetworkBridge.Client.Fire("UsarHabilidad", indice, objetivo, nil)
		return
	end
	if h and (h.ObjetivoAliadoEstricto or h.SeleccionCaido) then
		local otro = if companeroSeleccionado then Players:GetPlayerByUserId(companeroSeleccionado) else nil
		local modelo = if companeroSeleccionado then (if otro then otro.Character else nil) else objetivo
		NetworkBridge.Client.Fire("UsarHabilidad", indice, modelo, nil, companeroSeleccionado)
		return
	end
	NetworkBridge.Client.Fire("UsarHabilidad", indice, if punto then nil else objetivo, punto)
end

-- Tiempo de tensión que pide una habilidad del arco (nil si no se tensa).
local function tensionDe(indice: number): number?
	local def = claseActual()
	local hab = def and def.Habilidades[indice]
	local bal = hab and hab.Balistica
	local requisito = bal and bal.Tension
	return if requisito then requisito.Requerida else nil
end

-- Pide al servidor empezar a tensar. El tiempo lo mide el servidor: el
-- cliente solo dice cuándo empieza y cuándo suelta.
local function tensar(indice: number)
	NetworkBridge.Client.Fire("AccionClase", "Tensar", indice)
end

local function usarHabilidad(indice: number)
	local def = claseActual()
	if not def then
		Avisos.Mostrar("Primero elegí una clase.", "Error")
		return
	end
	local hab = def.Habilidades[indice]
	if not hab then
		return
	end
	-- Sin tecla que mantener (botón táctil, clic en la barra): tensa y suelta
	-- solo al completar la tensión. Con teclado se mantiene la tecla.
	local requerida = tensionDe(indice)
	if requerida then
		tensar(indice)
		task.delay(requerida + 0.05, soltarHabilidad, indice)
		return
	end
	soltarHabilidad(indice)
end

local function parry()
	NetworkBridge.Client.Fire("Parry")
end

ContextActionService:BindAction("ParryRaidBlox", function(_, estado: Enum.UserInputState)
	if estado == Enum.UserInputState.Begin then
		parry()
	end
	return Enum.ContextActionResult.Sink
end, false, Enum.KeyCode.F, Enum.KeyCode.ButtonL1)
ContextActionService:BindAction("ObjetivoSiguiente", function(_, estado: Enum.UserInputState)
	if estado == Enum.UserInputState.Begin then
		ciclar(1)
	end
	return Enum.ContextActionResult.Sink
end, false, Enum.KeyCode.Tab, Enum.KeyCode.ButtonR2)
ContextActionService:BindAction("ObjetivoAnterior", function(_, estado: Enum.UserInputState)
	if estado == Enum.UserInputState.Begin then
		ciclar(-1)
	end
	return Enum.ContextActionResult.Sink
end, false, Enum.KeyCode.ButtonL2)

UserInputService.InputBegan:Connect(function(input: InputObject, procesado: boolean)
	if procesado then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 and Apuntado.Activo and not Apuntado.Libre then
		local def = claseActual()
		if def and def.SinAtaquePersonal then
			-- Summoner: no ataca en persona y la habilidad 1 es una invocación.
			-- El clic con mira es la orden «Atacar» a lo que esté bajo la mira
			-- (o al objetivo seleccionado). Lo valida el servidor.
			local bajoMira = combatienteEnPantalla(UserInputService:GetMouseLocation()) or objetivo
			if bajoMira then
				NetworkBridge.Client.Fire("AccionClase", "Atacar", bajoMira)
			end
			return
		end
		usarHabilidad(1) -- con la mira, clic izquierdo = ataque básico
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		-- Clic sobre un combatiente lo selecciona; clic en el vacío limpia el objetivo.
		seleccionar(combatienteEnPantalla(Vector2.new(input.Position.X, input.Position.Y)))
	end
end)

UserInputService.TouchTapInWorld:Connect(function(posicion: Vector2, procesadoPorUI: boolean)
	if procesadoPorUI then
		return
	end
	seleccionar(combatienteEnPantalla(posicion))
end)

-- Tab es la tecla clásica del tab-targeting, pero Roblox la usa para la lista de
-- jugadores: se oculta esa lista para que Tab solo cambie de objetivo.
pcall(function()
	game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
end)

------------------------------------------------------------------------
-- Interfaz
------------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "CombateUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 40
gui.Parent = playerGui

local function etiqueta(padre: Instance, tam: UDim2, pos: UDim2, texto: string?): TextLabel
	local t = Instance.new("TextLabel")
	t.Size = tam
	t.Position = pos
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.5
	t.Text = texto or ""
	t.Parent = padre
	return t
end

-- HUD (Fase 7). Diseñado en píxeles para 1280×720; cada bloque lleva un
-- UIScale (módulo Hud) que lo adapta a la pantalla y al tamaño elegido.

local COLOR_PANEL = Color3.fromRGB(14, 14, 22)
local COLOR_VIDA = Color3.fromRGB(60, 190, 80)
local COLOR_MANA = Color3.fromRGB(60, 120, 230)
local COLOR_XP = Color3.fromRGB(150, 80, 220)
local COLOR_ENEMIGO = Color3.fromRGB(210, 60, 50)
local COLOR_NEUTRAL = Color3.fromRGB(225, 190, 50)

local function panel(padre: Instance, tam: Vector2, nombre: string): Frame
	local f = Instance.new("Frame")
	f.Name = nombre
	f.Size = UDim2.fromOffset(tam.X, tam.Y)
	f.BackgroundColor3 = COLOR_PANEL
	f.BackgroundTransparency = 0.25
	f.BorderSizePixel = 0
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = f
	local borde = Instance.new("UIStroke")
	borde.Color = Color3.fromRGB(70, 70, 95)
	borde.Thickness = 1
	borde.Parent = f
	f.Parent = padre
	Hud.Registrar(f)
	return f
end

local function barraPx(padre: Instance, pos: Vector2, tam: Vector2, color: Color3): (Frame, TextLabel, Frame)
	local fondo = Instance.new("Frame")
	fondo.Position = UDim2.fromOffset(pos.X, pos.Y)
	fondo.Size = UDim2.fromOffset(tam.X, tam.Y)
	fondo.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	fondo.BorderSizePixel = 0
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 4)
	c.Parent = fondo
	fondo.Parent = padre
	local relleno = Instance.new("Frame")
	relleno.Name = "Relleno"
	relleno.Size = UDim2.fromScale(1, 1)
	relleno.BackgroundColor3 = color
	relleno.BorderSizePixel = 0
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(0, 4)
	c2.Parent = relleno
	relleno.Parent = fondo
	local texto = etiqueta(fondo, UDim2.fromScale(1, 0.9), UDim2.fromScale(0, 0.05))
	texto.ZIndex = 2
	return relleno, texto, fondo
end

------------------------------------------------------------------------
-- Marco del jugador (arriba a la izquierda; a la derecha si es zurdo)
------------------------------------------------------------------------

local marcoJugador = panel(gui, Vector2.new(310, 98), "MarcoJugador")
local retrato = Instance.new("ImageLabel")
retrato.Size = UDim2.fromOffset(78, 78)
retrato.Position = UDim2.fromOffset(10, 10)
retrato.BackgroundColor3 = Color3.fromRGB(40, 40, 55)
retrato.Image = `rbxthumb://type=AvatarHeadShot&id={jugador.UserId}&w=150&h=150`
local redondo = Instance.new("UICorner")
redondo.CornerRadius = UDim.new(0.5, 0)
redondo.Parent = retrato
local bordeRetrato = Instance.new("UIStroke")
bordeRetrato.Thickness = 2
bordeRetrato.Parent = retrato
retrato.Parent = marcoJugador
local insignia = Instance.new("Frame")
insignia.AnchorPoint = Vector2.new(0.5, 0.5)
insignia.Position = UDim2.fromOffset(49, 88)
insignia.Size = UDim2.fromOffset(46, 18)
insignia.BackgroundColor3 = Color3.fromRGB(40, 30, 10)
local c3 = Instance.new("UICorner")
c3.CornerRadius = UDim.new(0, 6)
c3.Parent = insignia
insignia.ZIndex = 3
insignia.Parent = marcoJugador
local textoNivel = etiqueta(insignia, UDim2.fromScale(1, 1), UDim2.fromScale(0, 0))
textoNivel.ZIndex = 4
textoNivel.TextColor3 = Color3.fromRGB(255, 215, 90)

local tituloJugador = etiqueta(marcoJugador, UDim2.fromOffset(206, 20), UDim2.fromOffset(98, 6))
tituloJugador.TextXAlignment = Enum.TextXAlignment.Left
local barraVida, textoVida = barraPx(marcoJugador, Vector2.new(98, 30), Vector2.new(202, 20), COLOR_VIDA)
local barraMana, textoMana = barraPx(marcoJugador, Vector2.new(98, 54), Vector2.new(202, 16), COLOR_MANA)
local barraXp, textoXp = barraPx(marcoJugador, Vector2.new(98, 74), Vector2.new(202, 14), COLOR_XP)

------------------------------------------------------------------------
-- Marco del objetivo (arriba al centro) con buffs y debuffs
------------------------------------------------------------------------

local marcoObjetivo = panel(gui, Vector2.new(340, 84), "MarcoObjetivo")
marcoObjetivo.AnchorPoint = Vector2.new(0.5, 0)
marcoObjetivo.Position = UDim2.new(0.5, 0, 0, 8)
marcoObjetivo.Visible = false
local tituloObjetivo = etiqueta(marcoObjetivo, UDim2.fromOffset(320, 20), UDim2.fromOffset(10, 4))
local barraObjetivo, textoObjetivo = barraPx(marcoObjetivo, Vector2.new(10, 28), Vector2.new(320, 22), COLOR_ENEMIGO)
local filaEfectos = Instance.new("Frame")
filaEfectos.Position = UDim2.fromOffset(10, 56)
filaEfectos.Size = UDim2.fromOffset(320, 22)
filaEfectos.BackgroundTransparency = 1
filaEfectos.Parent = marcoObjetivo
local layoutEfectos = Instance.new("UIListLayout")
layoutEfectos.FillDirection = Enum.FillDirection.Horizontal
layoutEfectos.HorizontalAlignment = Enum.HorizontalAlignment.Center
layoutEfectos.Padding = UDim.new(0, 4)
layoutEfectos.Parent = filaEfectos

type Chip = { Hasta: number, Nombre: string, Texto: TextLabel, Marco: Frame }
local chips: { Chip } = {}
local efectosMostrados = ""

local function dibujarEfectos(texto: string)
	efectosMostrados = texto
	for _, h in filaEfectos:GetChildren() do
		if h:IsA("GuiObject") then
			h:Destroy()
		end
	end
	table.clear(chips)
	if texto == "" then
		return
	end
	for _, parte in string.split(texto, ";") do
		local campos = string.split(parte, "|")
		local hasta = tonumber(campos[2])
		if #campos < 3 or not hasta then
			continue
		end
		local bueno = campos[3] == "B"
		local chip = Instance.new("Frame")
		chip.Size = UDim2.fromOffset(76, 20)
		chip.BackgroundColor3 = if bueno then Color3.fromRGB(25, 70, 35) else Color3.fromRGB(80, 25, 25)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 5)
		c.Parent = chip
		local borde = Instance.new("UIStroke")
		borde.Color = if bueno then COLOR_VIDA else COLOR_ENEMIGO
		borde.Parent = chip
		local t = etiqueta(chip, UDim2.new(1, -4, 1, -2), UDim2.fromOffset(2, 1))
		t.Font = Enum.Font.GothamMedium
		chip.Parent = filaEfectos
		table.insert(chips, { Hasta = hasta, Nombre = campos[1], Texto = t, Marco = chip })
		if #chips >= 4 then
			break
		end
	end
end

------------------------------------------------------------------------
-- Barra de casteo
------------------------------------------------------------------------

local marcoCasteo = panel(gui, Vector2.new(300, 22), "Casteo")
marcoCasteo.AnchorPoint = Vector2.new(0.5, 1)
marcoCasteo.Position = UDim2.new(0.5, 0, 1, -100)
marcoCasteo.Visible = false
local barraCasteo, textoCasteo =
	barraPx(marcoCasteo, Vector2.new(3, 3), Vector2.new(294, 16), Color3.fromRGB(230, 190, 60))

------------------------------------------------------------------------
-- Barra de acción con recarga circular.
--   * Clases comunes: 4 habilidades (1 2 3 4).
--   * Clases con barras (Chatarrero, Asesino, Arquero): 4 barras de 4
--     botones, una por categoría de recarga: I = 1 2 3 4, II = Z X C V,
--     III = 7 8 9 0, IV = Y U H J. El botón "⚙ Habilidades" elige cuáles van
--     en cada barra.
--   * Mando: X Y B ↑ usan la barra ACTIVA; R1 + X/Y/B/↑ la eligen (I–IV).
--     Ver ModificadorGamepad y la sección «Mando» más abajo.
--   * SIN bloques de utilidades en la barra: parry/pociones/montura se
--     controlan por sus atajos propios. Las habilidades se centran solas.
------------------------------------------------------------------------

local TECLAS_BARRAS: { { Enum.KeyCode } } = {
	{ Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four },
	{ Enum.KeyCode.Z, Enum.KeyCode.X, Enum.KeyCode.C, Enum.KeyCode.V },
	{ Enum.KeyCode.Seven, Enum.KeyCode.Eight, Enum.KeyCode.Nine, Enum.KeyCode.Zero },
	{ Enum.KeyCode.Y, Enum.KeyCode.U, Enum.KeyCode.H, Enum.KeyCode.J },
}
local NOMBRES_TECLAS: { { string } } = {
	{ "1", "2", "3", "4" },
	{ "Z", "X", "C", "V" },
	{ "7", "8", "9", "0" },
	{ "Y", "U", "H", "J" },
}
local COLORES_BARRA: { Color3 } = {
	Color3.fromRGB(110, 110, 150),
	Color3.fromRGB(80, 150, 255),
	Color3.fromRGB(180, 90, 255),
	Color3.fromRGB(255, 170, 40),
}

local barraAccion = Instance.new("Frame")
barraAccion.Name = "BarraAccion"
barraAccion.BackgroundTransparency = 1
barraAccion.Parent = gui
Hud.Registrar(barraAccion)

type TipoRanura = "Habilidad" | "Parry" | "Pocion" | "Montura"
type Ranura = {
	Tipo: TipoRanura,
	Indice: number, -- índice en las habilidades de la clase
	Barra: number, -- 1..4 (habilidades de la fila 1, con tecla); 0 = sin tecla
	Pos: number, -- 1..4 dentro de la barra
	-- Barras expandibles: fila (1 = la de siempre, 2..6 = extra; 0 =
	-- utilidades), botón dentro de la fila y la tarjeta que muestra.
	Fila: number,
	Slot: number,
	SkillId: string?,
	Ejecutable: boolean, -- comodidad del cliente: el servidor valida igual
	UltimoTexto: string, -- último texto de recarga dibujado (no se reescribe por frame)
	ItemId: string?,
	Boton: TextButton,
	Nombre: TextLabel,
	Tecla: TextLabel,
	Costo: TextLabel,
	Cuenta: TextLabel,
	Derecha: UIGradient,
	Izquierda: UIGradient,
	Velo: Frame,
}
local ranuras: { Ranura } = {}
-- Tarjetas de las filas 2..6 (barras expandibles). Aparte de `ranuras`:
-- no tienen tecla ni entran en el ancho de la barra principal.
local tarjetasExtra: { Ranura } = {}
local tamRanura = 58
local conBarras = false
local pocionLista = 0

-- Velo circular de recarga: dos mitades recortadas, cada una con un círculo
-- y un UIGradient de corte duro que gira (sin imágenes externas).
local function veloCircular(boton: GuiObject): (Frame, UIGradient, UIGradient)
	local velo = Instance.new("Frame")
	velo.Name = "Recarga"
	velo.Size = UDim2.fromScale(1, 1)
	velo.BackgroundTransparency = 1
	velo.ZIndex = 3
	velo.Parent = boton
	local function mitad(derecha: boolean): UIGradient
		local recorte = Instance.new("Frame")
		recorte.BackgroundTransparency = 1
		recorte.ClipsDescendants = true
		recorte.Size = UDim2.fromScale(0.5, 1)
		recorte.Position = UDim2.fromScale(if derecha then 0.5 else 0, 0)
		recorte.ZIndex = 3
		recorte.Parent = velo
		local circulo = Instance.new("Frame")
		circulo.Size = UDim2.fromScale(2, 1)
		circulo.Position = UDim2.fromScale(if derecha then -1 else 0, 0)
		circulo.BackgroundColor3 = Color3.new(0, 0, 0)
		circulo.BorderSizePixel = 0
		circulo.ZIndex = 3
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = circulo
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.3),
			NumberSequenceKeypoint.new(0.499, 0.3),
			NumberSequenceKeypoint.new(0.5, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		g.Parent = circulo
		circulo.Parent = recorte
		return g
	end
	return velo, mitad(true), mitad(false)
end

-- p = fracción que falta (1 = recién usada). Barre en sentido horario desde arriba.
local function fijarRecarga(r: Ranura, p: number)
	if p <= 0 then
		r.Velo.Visible = false
		return
	end
	r.Velo.Visible = true
	local grados = math.clamp(p, 0, 1) * 360
	r.Derecha.Rotation = math.min(grados, 180)
	r.Izquierda.Rotation = 180 + math.clamp(grados - 180, 0, 180)
end

local usarRanura: (Ranura) -> ()
-- Barras expandibles: modo edición (solo aspecto) y elegir una tarjeta en él
-- (definidos en la sección «Barras expandibles»).
local editando = false
local elegirTarjeta: (Ranura) -> ()
local marcarSeleccion: () -> ()
-- Arrastrar y soltar en el editor (sección «Barras expandibles»): empezar a
-- presionar una tarjeta, cancelar un arrastre en curso y cuándo terminó el
-- último (el clic que sigue a soltar no cuenta como elegir).
local presionarTarjeta: (Ranura, InputObject) -> () = function() end
local quitarTarjeta: (Ranura) -> () = function() end
local presionarCatalogo: (string, InputObject) -> () = function() end
local cancelarArrastre: () -> () = function() end
local ultimoSoltado = 0
-- Pinta la barra activa del mando (definida en la sección «Mando»).
local colocarDesdeHabilidades: (string) -> () = function() end
local elegirFilaCatalogo: (string) -> () = function() end
local abrirCatalogoParaCasilla: (Ranura) -> () = function() end
local actualizarMando: () -> ()

local function crearRanura(
	orden: number,
	tipo: TipoRanura,
	indice: number,
	tecla: string,
	colorBorde: Color3,
	itemId: string?,
	padre: Instance?
): Ranura
	local boton = Instance.new("TextButton")
	boton.Name = `Ranura{orden}`
	boton.LayoutOrder = orden
	boton.Size = UDim2.fromOffset(tamRanura, tamRanura)
	boton.BackgroundColor3 = Color3.fromRGB(28, 28, 40)
	boton.AutoButtonColor = true
	boton.Text = ""
	local esquinas = Instance.new("UICorner")
	esquinas.CornerRadius = UDim.new(0, 10)
	esquinas.Parent = boton
	local borde = Instance.new("UIStroke")
	borde.Color = colorBorde
	borde.Thickness = 1.5
	borde.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	borde.Parent = boton
	local nombre = etiqueta(boton, UDim2.fromScale(0.92, 0.42), UDim2.fromScale(0.04, 0.27))
	nombre.Font = Enum.Font.GothamMedium
	nombre.TextWrapped = true
	local etiquetaTecla = etiqueta(boton, UDim2.fromScale(0.45, 0.26), UDim2.fromScale(0.05, 0.02), tecla)
	etiquetaTecla.TextXAlignment = Enum.TextXAlignment.Left
	etiquetaTecla.TextColor3 = Color3.fromRGB(230, 220, 130)
	etiquetaTecla.ZIndex = 5
	local costo = etiqueta(boton, UDim2.fromScale(0.9, 0.24), UDim2.fromScale(0.05, 0.74))
	costo.TextXAlignment = Enum.TextXAlignment.Right
	costo.TextColor3 = Color3.fromRGB(120, 170, 255)
	costo.ZIndex = 5
	local velo, derecha, izquierda = veloCircular(boton)
	local cuenta = etiqueta(boton, UDim2.fromScale(0.7, 0.5), UDim2.fromScale(0.15, 0.25))
	cuenta.ZIndex = 6
	cuenta.TextColor3 = Color3.fromRGB(255, 255, 255)
	boton.Parent = padre or barraAccion
	local r: Ranura = {
		Tipo = tipo,
		Indice = indice,
		Barra = 0,
		Pos = 0,
		Fila = 0,
		Slot = 0,
		SkillId = nil,
		Ejecutable = true,
		UltimoTexto = "",
		ItemId = itemId,
		Boton = boton,
		Nombre = nombre,
		Tecla = etiquetaTecla,
		Costo = costo,
		Cuenta = cuenta,
		Derecha = derecha,
		Izquierda = izquierda,
		Velo = velo,
	}
	boton.Activated:Connect(function()
		usarRanura(r)
	end)
	velo.Visible = false
	return r
end

local function pocionConRecarga(itemId: string): boolean
	-- Mismo criterio que InventarioManager: recuperación directa o
	-- consumible Instantaneo comparte cooldown, una poción temporal no.
	local def = ItemCatalog[itemId]
	local efecto = ConsumiblesConfig.Definiciones[itemId]
	return (def ~= nil and def.Consumo ~= nil) or (efecto ~= nil and efecto.Instantaneo == true)
end

local function usarPocion(itemId: string)
	local inv = EstadoCliente.Get("Inventario")
	if typeof(inv) ~= "table" then
		return
	end
	local mejor: number? = nil
	for clave, item in inv.Slots do
		local n = tonumber(clave)
		if n and item.ItemId == itemId and (not mejor or n < mejor) then
			mejor = n
		end
	end
	if not mejor then
		Avisos.Mostrar("No tenés esa poción.", "Error")
		return
	end
	if pocionConRecarga(itemId) and ahora() < pocionLista then
		return
	end
	NetworkBridge.Client.Fire("UsarItem", mejor)
	if pocionConRecarga(itemId) then
		pocionLista = ahora() + GameConfig.Consumibles.CooldownPociones
	end
end

usarRanura = function(r: Ranura)
	-- En modo bloqueado, ningún hueco permite agregar una tarjeta.
	-- Las teclas vacías tampoco abren K.
	if r.Fila >= 1 and not r.SkillId then
		if editando then
			abrirCatalogoParaCasilla(r)
		end
		return
	end
	-- Editando, tocar una tarjeta la elige: nunca ejecuta nada. El clic que
	-- cierra un arrastre tampoco elige.
	if editando then
		if r.Fila >= 1 and r.SkillId and os.clock() - ultimoSoltado > 0.25 then
			elegirTarjeta(r)
		end
		return
	end
	if r.Tipo == "Habilidad" then
		if r.Indice <= 0 then
			return
		end
		-- Tarjeta de algo no equipado (o de otro arquetipo del Summoner): se ve
		-- pero no se pide. Aunque se pidiera, el servidor la rechaza.
		if not r.Ejecutable then
			Avisos.Mostrar(`{r.Nombre.Text}: no está disponible con tu invocación actual.`, "Error")
			return
		end
		usarHabilidad(r.Indice)
	elseif r.Tipo == "Parry" then
		parry()
	elseif r.Tipo == "Pocion" and r.ItemId then
		usarPocion(r.ItemId)
	elseif r.Tipo == "Montura" then
		local dragon = jugador:GetAttribute("Pase_MonturaDragon") == true
		NetworkBridge.Client.Invoke("MonturaAlternar", if dragon then "Dragon" else "Caballo")
	end
end

-- Una posición de barra: empezar y terminar, igual para teclado y mando.
-- Con una habilidad del arco que se tensa, empezar pide la tensión y
-- devuelve su índice; terminar la suelta (o la cancela). Sin tensión, se usa
-- al empezar y terminar no hace nada.
local function empezarPosicion(b: number, p: number): (boolean, number?)
	for _, r in ranuras do
		if (r.Tipo == "Habilidad" or r.Tipo == "Pocion") and r.Fila == 1 and r.Barra == b and r.Pos == p then
			-- El atajo de una casilla vacía NO debe abrir el catálogo.
			-- K solo se abre al pulsar el + de la interfaz.
			if r.Tipo == "Habilidad" and r.Indice <= 0 then
				return true, nil
			end
			if editando or not r.Ejecutable then
				usarRanura(r) -- elige (editando) o avisa si falta invocación; no tensa
				return true, nil
			end
			if r.Tipo == "Pocion" then
				usarRanura(r)
				return true, nil
			end
			if r.Indice > 0 and tensionDe(r.Indice) then
				tensar(r.Indice)
				return true, r.Indice
			end
			usarRanura(r)
			return true, nil
		end
	end
	return false, nil
end

-- ¿La posición no tiene habilidad puesta? (El mando deja pasar el botón: así
-- no se come, por ejemplo, el de un ProximityPrompt cercano.)
local function posicionVacia(b: number, p: number): boolean
	for _, r in ranuras do
		if (r.Tipo == "Habilidad" or r.Tipo == "Pocion") and r.Fila == 1 and r.Barra == b and r.Pos == p then
			return r.Tipo == "Habilidad" and r.Indice <= 0
		end
	end
	return true
end

local function terminarPosicion(tensando: number?, cancelado: boolean)
	if not tensando then
		return
	end
	if cancelado then
		NetworkBridge.Client.Fire("AccionClase", "Cancelar")
	else
		soltarHabilidad(tensando)
	end
end

-- Teclas de las 4 barras (solo teclado; el mando va por la sección «Mando»).
for b = 1, 4 do
	for p = 1, 4 do
		-- Habilidad del arco que se está tensando con esta tecla: se suelta al
		-- levantarla.
		local tensando: number? = nil
		local function alPulsar(_: string, estado: Enum.UserInputState): Enum.ContextActionResult
			if estado == Enum.UserInputState.End or estado == Enum.UserInputState.Cancel then
				local indice = tensando
				tensando = nil
				if indice then
					terminarPosicion(indice, estado == Enum.UserInputState.Cancel)
					return Enum.ContextActionResult.Sink
				end
				return Enum.ContextActionResult.Pass
			end
			if estado ~= Enum.UserInputState.Begin or UserInputService:GetFocusedTextBox() ~= nil then
				return Enum.ContextActionResult.Pass
			end
			local hay, indice = empezarPosicion(b, p)
			tensando = indice
			return if hay then Enum.ContextActionResult.Sink else Enum.ContextActionResult.Pass
		end
		ContextActionService:BindAction(`HabilidadRaidBlox{b}_{p}`, alPulsar, false, TECLAS_BARRAS[b][p])
	end
end

ContextActionService:BindAction("PocionVidaRaidBlox", function(_, estado: Enum.UserInputState)
	if estado == Enum.UserInputState.Begin then
		usarPocion("PocionVida")
	end
	return Enum.ContextActionResult.Sink
end, false, Enum.KeyCode.Five, Enum.KeyCode.DPadLeft)
ContextActionService:BindAction("PocionManaRaidBlox", function(_, estado: Enum.UserInputState)
	if estado == Enum.UserInputState.Begin then
		usarPocion("PocionMana")
	end
	return Enum.ContextActionResult.Sink
end, false, Enum.KeyCode.Six, Enum.KeyCode.DPadRight)

local function cantidadItem(itemId: string): number
	local inv = EstadoCliente.Get("Inventario")
	local total = 0
	if typeof(inv) == "table" then
		for _, item in inv.Slots do
			if item.ItemId == itemId then
				total += item.Cantidad
			end
		end
	end
	return total
end

local COLOR_COSTO = Color3.fromRGB(120, 170, 255)
local COLOR_NO_EQUIPADA = Color3.fromRGB(230, 110, 100)

local function refrescarRanura(r: Ranura, def: ClassConfig.DefinicionClase?)
	if r.Tipo == "Habilidad" then
		local hab = def and def.Habilidades[r.Indice]
		if r.Fila >= 1 and not hab then
			-- La casilla vacía no muestra + ni toma clics si está
			-- bloqueada. LIBRE habilita +, mouse, tactil y mando.
			r.Nombre.Text = if editando then "+" else ""
			r.Boton.Active = editando
			r.Boton.Selectable = editando
			r.Boton.AutoButtonColor = editando
			r.Costo.Text = ""
			return
		end
		r.Nombre.Text = if hab then hab.Nombre else "-"
		if hab and not r.Ejecutable then
			r.Costo.Text = "No disponible"
			r.Costo.TextColor3 = COLOR_NO_EQUIPADA
		else
			r.Costo.Text = if hab and hab.CostoMana > 0 then tostring(hab.CostoMana) else ""
			r.Costo.TextColor3 = COLOR_COSTO
		end
	elseif r.Tipo == "Pocion" and r.ItemId then
		-- La barra guarda el tipo, nunca la pila: muestra la suma de las
		-- unidades de TODAS las pilas del inventario actual.
		local n = cantidadItem(r.ItemId)
		r.Costo.Text = `x{n}`
		r.Costo.TextColor3 = if n > 0 then Color3.fromRGB(220, 220, 220) else COLOR_NO_EQUIPADA
		r.Boton.BackgroundTransparency = if n > 0 then 0 else 0.5
	end
end

local function refrescarRanuras()
	local def = claseActual()
	for _, r in ranuras do
		refrescarRanura(r, def)
	end
	for _, r in tarjetasExtra do
		refrescarRanura(r, def)
	end
end
EstadoCliente.Cambio:Connect(function(campo: string)
	if campo == "Inventario" or campo == "*" then
		refrescarRanuras()
	end
end)

-- Botón para elegir las habilidades de las barras (solo clases con barras).
local botonBarras = Instance.new("TextButton")
botonBarras.Name = "ElegirHabilidades"
botonBarras.Size = UDim2.fromOffset(150, 24)
botonBarras.BackgroundColor3 = Color3.fromRGB(40, 40, 58)
botonBarras.TextColor3 = Color3.fromRGB(255, 215, 90)
botonBarras.Font = Enum.Font.GothamBold
botonBarras.TextSize = 14
botonBarras.Text = "⚙ Habilidades (K)"
botonBarras.Visible = false
local esquinasBarras = Instance.new("UICorner")
esquinasBarras.CornerRadius = UDim.new(0, 8)
esquinasBarras.Parent = botonBarras
botonBarras.Parent = gui
Hud.Registrar(botonBarras)

local ESPACIO = 5
-- armarBarra, para rearmar desde ubicarHud sin recursión (se define abajo).
local armarBarraDiferida: () -> ()

------------------------------------------------------------------------
-- Barras expandibles (13/12): hasta 6 filas de tarjetas
--
-- La fila 1 es la barra de siempre (con sus teclas); las filas 2..6 se
-- despliegan hacia arriba con «+» y se pliegan con «−» sin borrar nada. Qué
-- tarjeta va en cada botón lo guarda el servidor por clase
-- (BarraVisualEditar → perfil); acá solo se dibuja lo confirmado, sin
-- optimismo local. Una tarjeta no es un permiso: usarla es `UsarHabilidad`,
-- y el servidor valida el uso, las recargas y el maná. La recarga es
-- por habilidad (cooldowns[indice]): la misma tarjeta repetida muestra el
-- mismo contador. Las reglas puras están en BarrasVisuales.
------------------------------------------------------------------------

local TAM_EXTRA = 46 -- tamaño de las tarjetas de las filas 2..6
local ANCHO_FILA_PC = 16 * TAM_EXTRA + 18 * ESPACIO + 3 * 6 -- 16 tarjetas y 3 separadores
local ANCHO_FILA_TACTIL = 4 * TAM_EXTRA + 3 * ESPACIO -- grilla de 4 columnas
local COLOR_VACIA = Color3.fromRGB(90, 90, 110)

-- La disposición guardada de la clase actual (nil = nunca la tocó). Se
-- vuelve a sanear acá: el cliente tampoco confía en lo que llega.
local function disposicionActual(): BarrasVisuales.Disposicion?
	local clase = claveVistaActual()
	local d = EstadoCliente.Get("BarrasVisuales")
	if not clase or typeof(d) ~= "table" or EstadoCliente.Get("BarrasVisualesClase") ~= clase then
		return nil
	end
	local saneada = BarrasVisuales.Sanear(clase, d)
	return saneada
end

local function vistaActual(): BarrasVisuales.Vista
	return BarrasVisuales.Vista(claveVistaActual(), disposicionActual(), barrasActuales())
end

-- Una tarjeta de habilidad (fila 1 o extra) para un SkillId (nil = vacía).
local function ranuraTarjeta(
	orden: number,
	fila: number,
	slot: number,
	id: string?,
	tecla: string,
	colorBase: Color3,
	padre: Instance,
	equipadas: { string }
): Ranura
	local clase = claveVistaActual()
	local def = claseActual()
	local indice = BarrasVisuales.Indice(clase, id)
	local itemId = BarrasVisuales.PocionDeTarjeta(id)
	local hab = if def and indice > 0 then def.Habilidades[indice] else nil
	local calidad = if hab and hab.Calidad then HabilidadTipos.Calidades[hab.Calidad] else nil
	local color = if calidad
		then calidad.Color
		elseif hab and fila >= 2 then COLORES_BARRA[hab.Categoria or 1] or colorBase
		elseif hab then colorBase
		else COLOR_VACIA
	local r = crearRanura(
		orden,
		if itemId then "Pocion" else "Habilidad",
		if hab then indice else 0,
		tecla,
		color,
		itemId,
		padre
	)
	r.Fila, r.Slot, r.SkillId = fila, slot, if hab or itemId then id else nil
	-- Ícono dibujado por código (Profeta): ocupa la tarjeta y reemplaza al nombre.
	if hab and IconosHabilidad.Pintar(r.Boton, hab.Id) then
		r.Nombre.Visible = false
	end
	r.Ejecutable = if itemId then true else hab ~= nil and BarrasVisuales.Ejecutable(clase, id, fila, equipadas)
	if itemId then
		local pocion = ItemCatalog[itemId]
		r.Nombre.Text = if pocion then pocion.Nombre else "Poción"
	end
	if fila >= 2 then
		r.Boton.Size = UDim2.fromOffset(TAM_EXTRA, TAM_EXTRA)
	end
	if not hab and not itemId then
		-- Los huecos permanecen como casillas visuales; solo LIBRE
		-- los convierte en botones + para abrir el catálogo.
		r.Boton.BackgroundTransparency = 0.6
		r.Boton.Active = editando
		r.Boton.Selectable = editando
		r.Boton.AutoButtonColor = editando
	elseif not r.Ejecutable then
		r.Boton.BackgroundTransparency = 0.45
		r.Nombre.TextTransparency = 0.35
	end
	-- Editando: mantener presionado y mover arrastra la tarjeta (la conexión
	-- se va con el botón al rearmar).
	r.Boton.InputBegan:Connect(function(input: InputObject)
		-- Clic derecho y arrastre solo modifican tarjetas en modo LIBRE.
		-- Con candado cerrado tampoco se puede colocar desde + ni desde K.
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			if editando then
				quitarTarjeta(r)
			end
		elseif editando then
			presionarTarjeta(r, input)
		end
	end)
	return r
end

-- Contenedor de las filas 2..6: crece hacia arriba desde la barra principal,
-- con alto máximo y desplazamiento si no entra.
local barrasExtra = Instance.new("ScrollingFrame")
barrasExtra.Name = "BarrasExtra"
barrasExtra.BackgroundTransparency = 1
barrasExtra.BorderSizePixel = 0
barrasExtra.ScrollBarThickness = 4
barrasExtra.ScrollingDirection = Enum.ScrollingDirection.Y
barrasExtra.Visible = false
barrasExtra.Parent = gui
Hud.Registrar(barrasExtra)
local modoExtra: boolean? = nil -- con qué modo (táctil o no) se armaron las filas
local filasExtra = 0 -- filas extra dibujadas
local visiblesActuales = 1 -- lo que confirmó el servidor (1..6)
local desplazamientoExtra = 0 -- cuánto se suben, en píxeles, lo que va encima de la barra

-- Controles de barras: candado, +/- solo al desbloquear y contador.
local controlBarras = Instance.new("Frame")
controlBarras.Name = "ControlBarras"
controlBarras.BackgroundTransparency = 1
controlBarras.Size = UDim2.fromOffset(44, 118)
controlBarras.Visible = false
controlBarras.Parent = gui
Hud.Registrar(controlBarras)
do
	local lista = Instance.new("UIListLayout")
	lista.FillDirection = Enum.FillDirection.Vertical
	lista.VerticalAlignment = Enum.VerticalAlignment.Bottom
	lista.Padding = UDim.new(0, 4)
	lista.SortOrder = Enum.SortOrder.LayoutOrder
	lista.Parent = controlBarras
end
local function botonControl(texto: string, orden: number, alto: number, titulo: string): TextButton
	local b = Instance.new("TextButton")
	b.Name = titulo
	b.LayoutOrder = orden
	b.Size = UDim2.fromOffset(44, alto)
	b.BackgroundColor3 = Color3.fromRGB(28, 28, 40)
	b.BackgroundTransparency = 0.1
	b.TextColor3 = Color3.fromRGB(235, 235, 245)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 20
	b.Text = texto
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = b
	local borde = Instance.new("UIStroke")
	borde.Color = Color3.fromRGB(70, 70, 95)
	borde.Thickness = 1
	borde.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	borde.Parent = b
	b.Parent = controlBarras
	return b
end
-- Candado dibujado con Frames/UIStroke en vez de usar un emoji: evita
-- caracteres cuadrados en fuentes sin glifos de candado.
local botonEditar = botonControl("", 1, 28, "BloquearBarras")
botonEditar.Text = ""
local arcoCandado = Instance.new("Frame")
arcoCandado.Name = "ArcoCandado"
arcoCandado.Size = UDim2.fromOffset(17, 18)
arcoCandado.BackgroundTransparency = 1
arcoCandado.Position = UDim2.new(0.5, -8, 0, 3)
arcoCandado.ZIndex = botonEditar.ZIndex + 1
local curvaCandado = Instance.new("UICorner")
curvaCandado.CornerRadius = UDim.new(0, 8)
curvaCandado.Parent = arcoCandado
local contornoCandado = Instance.new("UIStroke")
contornoCandado.Thickness = 3
contornoCandado.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
contornoCandado.Color = Color3.fromRGB(235, 235, 245)
contornoCandado.Parent = arcoCandado
arcoCandado.Parent = botonEditar
local cuerpoCandado = Instance.new("Frame")
cuerpoCandado.Name = "CuerpoCandado"
cuerpoCandado.Size = UDim2.fromOffset(24, 13)
cuerpoCandado.Position = UDim2.new(0.5, -12, 0, 13)
cuerpoCandado.BorderSizePixel = 0
cuerpoCandado.BackgroundColor3 = Color3.fromRGB(235, 235, 245)
cuerpoCandado.ZIndex = botonEditar.ZIndex + 2
local esquinasCandado = Instance.new("UICorner")
esquinasCandado.CornerRadius = UDim.new(0, 3)
esquinasCandado.Parent = cuerpoCandado
cuerpoCandado.Parent = botonEditar
local ojoCandado = Instance.new("Frame")
ojoCandado.Name = "OjoCandado"
ojoCandado.Size = UDim2.fromOffset(3, 5)
ojoCandado.Position = UDim2.new(0.5, -1, 0.5, -2)
ojoCandado.BorderSizePixel = 0
ojoCandado.BackgroundColor3 = Color3.fromRGB(28, 28, 40)
ojoCandado.ZIndex = cuerpoCandado.ZIndex + 1
ojoCandado.Parent = cuerpoCandado
local botonMenos = botonControl("−", 2, 28, "OcultarBarra")
local botonMas = botonControl("+", 3, 28, "AgregarBarra")
local cuentaBarras = Instance.new("TextLabel")
cuentaBarras.Name = "CuentaBarras"
cuentaBarras.LayoutOrder = 4
cuentaBarras.Size = UDim2.fromOffset(44, 16)
cuentaBarras.BackgroundTransparency = 1
cuentaBarras.TextColor3 = Color3.fromRGB(200, 200, 215)
cuentaBarras.Font = Enum.Font.GothamMedium
cuentaBarras.TextSize = 12
cuentaBarras.Text = "1/6"
cuentaBarras.Parent = controlBarras

local function dibujarControles()
	local hay = claseActual() ~= nil
	controlBarras.Visible = hay
	cuentaBarras.Text = `{visiblesActuales}/{BarrasVisuales.MaxFilas}`
	local lleno = visiblesActuales >= BarrasVisuales.MaxFilas
	-- Con candado cerrado no hay botones para añadir ni ocultar barras.
	botonMas.Visible = editando
	botonMenos.Visible = editando and visiblesActuales > 1
	botonMas.BackgroundTransparency = if lleno then 0.6 else 0.1
	botonMas.TextTransparency = if lleno then 0.5 else 0
	botonEditar.BackgroundColor3 = if editando then Color3.fromRGB(150, 120, 40) else Color3.fromRGB(28, 28, 40)
	botonEditar:SetAttribute("Bloqueada", not editando)
	-- Cerrado: arco alineado y enganchado al cuerpo. Abierto: desplazado
	-- y girado para dejar visualmente libre uno de los extremos.
	arcoCandado.Position = if editando then UDim2.new(0.5, 1, 0, -2) else UDim2.new(0.5, -8, 0, 3)
	arcoCandado.Rotation = if editando then 29 else 0
	local color = if editando then Color3.fromRGB(255, 226, 140) else Color3.fromRGB(235, 235, 245)
	contornoCandado.Color = color
	cuerpoCandado.BackgroundColor3 = color
end

-- Arma las filas 2..vista.Visibles. Las ocultas no se dibujan (sus tarjetas
-- siguen guardadas en el servidor). Solo se llama al cambiar la clase, lo
-- equipado, la disposición o el modo de edición: nunca por frame.
local function armarExtras(vista: BarrasVisuales.Vista, equipadas: { string })
	for _, hijo in barrasExtra:GetChildren() do
		if hijo:IsA("GuiObject") or hijo:IsA("UIListLayout") then
			hijo:Destroy() -- con sus botones se van sus conexiones
		end
	end
	table.clear(tarjetasExtra)
	local tactil = Hud.EsTactil()
	modoExtra = tactil
	visiblesActuales = vista.Visibles
	filasExtra = if claseActual() then math.max(0, vista.Visibles - 1) else 0
	local columna = Instance.new("UIListLayout")
	columna.FillDirection = Enum.FillDirection.Vertical
	columna.Padding = UDim.new(0, ESPACIO)
	columna.SortOrder = Enum.SortOrder.LayoutOrder
	columna.Parent = barrasExtra
	for f = 2, filasExtra + 1 do
		local fila = Instance.new("Frame")
		fila.Name = `Barra{f}`
		fila.BackgroundTransparency = 1
		fila.LayoutOrder = -f -- la 6 arriba, la 2 pegada a la barra principal
		if tactil then
			local grilla = Instance.new("UIGridLayout")
			grilla.CellSize = UDim2.fromOffset(TAM_EXTRA, TAM_EXTRA)
			grilla.CellPadding = UDim2.fromOffset(ESPACIO, ESPACIO)
			grilla.SortOrder = Enum.SortOrder.LayoutOrder
			grilla.FillDirectionMaxCells = 4
			grilla.Parent = fila
			fila.Size = UDim2.fromOffset(ANCHO_FILA_TACTIL, ANCHO_FILA_TACTIL)
		else
			local linea = Instance.new("UIListLayout")
			linea.FillDirection = Enum.FillDirection.Horizontal
			linea.Padding = UDim.new(0, ESPACIO)
			linea.SortOrder = Enum.SortOrder.LayoutOrder
			linea.Parent = fila
			fila.Size = UDim2.fromOffset(ANCHO_FILA_PC, TAM_EXTRA)
		end
		fila.Parent = barrasExtra
		local orden = 0
		for s = 1, BarrasVisuales.SlotsPorFila do
			if not tactil and s > 1 and (s - 1) % 4 == 0 then
				orden += 1
				local sep = Instance.new("Frame")
				sep.Name = "Separador"
				sep.Size = UDim2.fromOffset(6, TAM_EXTRA)
				sep.BackgroundTransparency = 1
				sep.LayoutOrder = orden
				sep.Parent = fila
			end
			orden += 1
			local id = vista.Filas[f][s]
			-- Cada hueco se dibuja como ranura, pero el + solo se muestra
			-- cuando se desbloquea la barra.
			local r =
				ranuraTarjeta(orden, f, s, id, if s == 1 then tostring(f) else "", COLORES_BARRA[1], fila, equipadas)
			r.Tecla.TextColor3 = Color3.fromRGB(150, 150, 170) -- número de fila, discreto
			table.insert(tarjetasExtra, r)
		end
	end
	barrasExtra.Visible = filasExtra > 0
end

-- Ubica las filas extra y los controles; devuelve cuánto hay que subir lo que
-- va encima de la barra principal (en píxeles de pantalla).
local function ubicarExtras(tactil: boolean, zurdo: boolean): number
	local esc = Hud.Escala()
	local anchoFila = if tactil then ANCHO_FILA_TACTIL else ANCHO_FILA_PC
	local altoFila = if tactil then ANCHO_FILA_TACTIL else TAM_EXTRA
	local alto = if filasExtra > 0 then filasExtra * altoFila + (filasExtra - 1) * ESPACIO else 0
	local camara = Workspace.CurrentCamera
	local pantalla = if camara then camara.ViewportSize else Vector2.new(1280, 720)
	-- Tope de alto: que seis barras no tapen el centro de la pantalla.
	local maximo = math.max(altoFila, math.floor(pantalla.Y * (if tactil then 0.4 else 0.42) / esc))
	local visible = math.min(alto, maximo)
	barrasExtra.Size = UDim2.fromOffset(anchoFila + (if alto > visible then 8 else 0), visible)
	barrasExtra.CanvasSize = UDim2.fromOffset(0, alto)
	barrasExtra.CanvasPosition = Vector2.new(0, math.max(0, alto - visible)) -- la fila 2 a la vista
	-- El contenedor desplaza solo cuando hace falta. Cada + es un
	-- TextButton interactivo incluso sin ✎ y abre Habilidades (K).
	barrasExtra.Active = alto > visible
	local anchoBarra = barraAccion.Size.X.Offset * esc
	local altoBarra = barraAccion.Size.Y.Offset * esc
	if tactil then
		barrasExtra.AnchorPoint = barraAccion.AnchorPoint
		barrasExtra.Position = barraAccion.Position - UDim2.fromOffset(0, altoBarra + 6 * esc)
		controlBarras.AnchorPoint = Vector2.new(if zurdo then 0 else 1, 1)
		controlBarras.Position = barraAccion.Position
			+ UDim2.fromOffset(if zurdo then anchoBarra / 2 + 8 * esc else -anchoBarra / 2 - 8 * esc, 0)
	else
		-- Barras superiores alineadas al extremo izquierdo de las
		-- habilidades centradas (sin bloque de utilidades a la derecha).
		-- Las clases de 4 habilidades centran sus barras extra completas.
		barrasExtra.AnchorPoint = Vector2.new(0, 1)
		local izquierda = if conBarras then -anchoBarra / 2 else -anchoFila * esc / 2
		barrasExtra.Position = UDim2.new(0.5, izquierda, 1, -12 - altoBarra - 6 * esc)
		-- Control de barras adyacente a la barra centrada, sin solaparla.
		controlBarras.AnchorPoint = Vector2.new(if zurdo then 0 else 1, 1)
		controlBarras.Position =
			UDim2.new(0.5, if zurdo then anchoBarra / 2 + 8 * esc else -anchoBarra / 2 - 8 * esc, 1, -12)
	end
	dibujarControles()
	return if filasExtra > 0 then (visible + 6) * esc else 0
end

-- Ubicación según dispositivo y mano.
local function ubicarHud()
	local tactil = Hud.EsTactil()
	local zurdo = Hud.Zurdo
	-- Marco del jugador: arriba, del lado contrario al minimapa.
	marcoJugador.AnchorPoint = Vector2.new(if zurdo then 1 else 0, 0)
	marcoJugador.Position = if zurdo then UDim2.new(1, -8, 0, 8) else UDim2.fromOffset(8, 8)

	local viejo = barraAccion:FindFirstChildWhichIsA("UILayout")
	if viejo then
		viejo:Destroy()
	end
	local separadores = 0
	for _, hijo in barraAccion:GetChildren() do
		if hijo.Name == "Separador" and hijo:IsA("GuiObject") then
			hijo.Visible = not tactil
			separadores += 1
		end
	end
	local n = #ranuras
	if tactil then
		-- En táctil se conserva la cuadrícula 4 columnas, pero se centra
		-- horizontalmente como en PC (ya no hay bloque de utilidades).
		local grilla = Instance.new("UIGridLayout")
		grilla.CellSize = UDim2.fromOffset(tamRanura, tamRanura)
		grilla.CellPadding = UDim2.fromOffset(ESPACIO, ESPACIO)
		grilla.SortOrder = Enum.SortOrder.LayoutOrder
		grilla.FillDirectionMaxCells = 4
		grilla.Parent = barraAccion
		local filas = math.ceil(n / 4)
		barraAccion.Size = UDim2.fromOffset(4 * tamRanura + 3 * ESPACIO, filas * tamRanura + (filas - 1) * ESPACIO)
		barraAccion.AnchorPoint = Vector2.new(0.5, 1)
		barraAccion.Position = UDim2.new(0.5, 0, 1, -150)
	else
		-- Una fila centrada, con un espacio entre barra y barra.
		local fila = Instance.new("UIListLayout")
		fila.FillDirection = Enum.FillDirection.Horizontal
		fila.Padding = UDim.new(0, ESPACIO)
		fila.SortOrder = Enum.SortOrder.LayoutOrder
		fila.VerticalAlignment = Enum.VerticalAlignment.Bottom
		fila.Parent = barraAccion
		local ancho = n * tamRanura + (n + separadores - 1) * ESPACIO + separadores * 6
		barraAccion.Size = UDim2.fromOffset(ancho, tamRanura)
		barraAccion.AnchorPoint = Vector2.new(0.5, 1)
		barraAccion.Position = UDim2.new(0.5, 0, 1, -12)
	end
	for _, r in ranuras do
		r.Tecla.Visible = not tactil
	end
	-- Filas extra: si cambió el modo (táctil o no), se rearman fuera de acá.
	if modoExtra ~= nil and modoExtra ~= tactil then
		task.defer(armarBarraDiferida)
	end
	desplazamientoExtra = ubicarExtras(tactil, zurdo)
	-- Barras derivadas (Summoner): no hay nada que elegir.
	local defBarras = claseActual()
	botonBarras.Visible = defBarras ~= nil and not defBarras.BarrasDerivadas
	botonBarras.AnchorPoint = barraAccion.AnchorPoint
	botonBarras.Position = barraAccion.Position
		- UDim2.fromOffset(0, barraAccion.Size.Y.Offset + 8 + desplazamientoExtra)
	-- La barra de casteo queda encima de las filas extra (en táctil van al costado).
	marcoCasteo.Position = UDim2.new(0.5, 0, 1, -100 - (if tactil then 0 else desplazamientoExtra))
end

-- Arma las ranuras según la clase y las posiciones visuales guardadas.
local function armarBarra()
	cancelarArrastre() -- las tarjetas se rehacen: un arrastre en curso no sigue
	for _, hijo in barraAccion:GetChildren() do
		if hijo:IsA("GuiObject") then
			hijo:Destroy()
		end
	end
	table.clear(ranuras)
	local def = claseActual()
	conBarras = def ~= nil and def.Barras ~= nil
	tamRanura = if conBarras then 46 else 58
	local orden = 0
	local function separador()
		orden += 1
		local s = Instance.new("Frame")
		s.Name = "Separador"
		s.Size = UDim2.fromOffset(6, tamRanura)
		s.BackgroundTransparency = 1
		s.LayoutOrder = orden
		s.Parent = barraAccion
	end
	-- Fila 1: la barra de siempre. Cada botón muestra la tarjeta guardada en
	-- esa posición (BarrasVisuales.Vista): sin nada guardado, lo equipado en
	-- el orden del catálogo, como antes del hito de barras expandibles.
	local equipadas = barrasActuales()
	local vista = vistaActual()
	if def and conBarras then
		for b = 1, def.Barras or 4 do
			for pos = 1, 4 do
				local slot = (b - 1) * 4 + pos
				orden += 1
				local r = ranuraTarjeta(
					orden,
					1,
					slot,
					vista.Filas[1][slot],
					NOMBRES_TECLAS[b][pos],
					COLORES_BARRA[b],
					barraAccion,
					equipadas
				)
				r.Barra, r.Pos = b, pos
				table.insert(ranuras, r)
			end
			-- Solo separadores ENTRE categorías; el separador final
			-- desplazaba ligeramente el centro visual de las habilidades.
			if b < (def.Barras or 4) then
				separador()
			end
		end
	elseif def then
		for i = 1, BarrasVisuales.SlotsFila1(claveVistaActual()) do
			orden += 1
			local r =
				ranuraTarjeta(orden, 1, i, vista.Filas[1][i], tostring(i), COLORES_BARRA[1], barraAccion, equipadas)
			r.Barra, r.Pos = 1, i
			table.insert(ranuras, r)
		end
	else
		for i = 1, 4 do
			orden += 1
			local r = crearRanura(orden, "Habilidad", i, tostring(i), COLORES_BARRA[1])
			r.Barra, r.Pos = 1, i
			r.Fila, r.Slot = 1, i
			table.insert(ranuras, r)
		end
	end
	-- El HUD no contiene utilidades fijas; las pociones sí se pueden colocar
	-- individualmente en casillas por Drag & Drop desde el inventario. Parry y
	-- montura siguen siendo acciones independientes fuera de esta barra.
	armarExtras(vista, equipadas)
	refrescarRanuras()
	ubicarHud()
	actualizarMando()
	marcarSeleccion()
end
armarBarraDiferida = armarBarra
Hud.Cambio:Connect(ubicarHud)

------------------------------------------------------------------------
-- Mando: las cuatro barras con el modificador R1
--
--   X Y B ↑            posiciones 1–4 de la barra activa
--   R1 + X / Y / B / ↑ barra I / II / III / IV
--   R1 + ↓ / →         acciones de clase (ControlesGamepad: Sigilo, UNTRAP)
--   R1 solo            mapa, al soltar y solo sin combinación
--   ↓ ← → sin R1       mochila y pociones (sus propios bindings)
--   L1 parry, L2/R2 objetivo, L3 montura, R3 mira: sin cambios
--
-- La decisión es de ModificadorGamepad (puro, con pruebas). Esta acción va a
-- una prioridad apenas mayor que la normal: recibe el botón antes que la
-- mochila y las pociones y, si no le toca, lo deja pasar; las interfaces
-- que toman botones a prioridad alta (cerrar la mochila con B, el
-- minijuego de recolección con X) siguen ganando. La barra elegida es
-- local: no cambia el equipamiento ni las recargas, y cada uso sigue siendo
-- `UsarHabilidad`, validado por el servidor. Teclado y táctil no cambian.
------------------------------------------------------------------------

local estadoMando = ModificadorGamepad.Nuevo()
-- Tensión del arco empezada con el mando, por "barra:pos".
local tensandoMando: { [string]: number } = {}
-- Pulsaciones que el mando dejó pasar (posición vacía): su fin también pasa.
local pasadasMando: { [string]: boolean } = {}

local BOTON_MANDO: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.ButtonR1] = "R1",
	[Enum.KeyCode.ButtonX] = "X",
	[Enum.KeyCode.ButtonY] = "Y",
	[Enum.KeyCode.ButtonB] = "B",
	[Enum.KeyCode.DPadUp] = "Arriba",
	[Enum.KeyCode.DPadDown] = "Abajo",
	[Enum.KeyCode.DPadRight] = "Derecha",
	[Enum.KeyCode.DPadLeft] = "Izquierda",
}

local indicadorMando = Instance.new("TextLabel")
indicadorMando.Name = "BarraMando"
indicadorMando.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
indicadorMando.BackgroundTransparency = 0.25
indicadorMando.TextColor3 = Color3.fromRGB(255, 215, 90)
indicadorMando.Font = Enum.Font.GothamBold
indicadorMando.TextSize = 14
indicadorMando.Size = UDim2.fromOffset(460, 24)
indicadorMando.AnchorPoint = Vector2.new(0.5, 1)
indicadorMando.Visible = false
local esquinasMando = Instance.new("UICorner")
esquinasMando.CornerRadius = UDim.new(0, 8)
esquinasMando.Parent = indicadorMando
indicadorMando.Parent = gui

local function usandoMando(): boolean
	local tipo = UserInputService:GetLastInputType()
	return tipo.Name:sub(1, 7) == "Gamepad"
end

local function barrasDeClase(): number
	local def = claseActual()
	return if def and def.Barras then def.Barras else 1
end

actualizarMando = function()
	ModificadorGamepad.AjustarBarras(estadoMando, barrasDeClase())
	local mando = usandoMando()
	local activa = estadoMando.Barra
	for _, r in ranuras do
		if r.Tipo ~= "Habilidad" and r.Tipo ~= "Pocion" then
			continue
		end
		local trazo = r.Boton:FindFirstChild("BarraActiva")
		if mando and r.Barra == activa then
			if not trazo then
				local nuevo = Instance.new("UIStroke")
				nuevo.Name = "BarraActiva"
				nuevo.Thickness = 2
				nuevo.Color = Color3.fromRGB(255, 215, 90)
				nuevo.Parent = r.Boton
			end
			r.Tecla.Text = ControlesGamepad.NombresPosiciones[r.Pos] or ""
		else
			if trazo then
				trazo:Destroy()
			end
			r.Tecla.Text = if mando then "" else (NOMBRES_TECLAS[r.Barra] or {})[r.Pos] or ""
		end
	end
	local nombre = ControlesGamepad.NombresBarras[activa] or tostring(activa)
	indicadorMando.Visible = mando
	indicadorMando.Text = if barrasDeClase() > 1
		then `Mando · barra {nombre} · X Y B ↑ usan · R1 + X/Y/B/↑ cambia de barra · R1: mapa`
		else "Mando · X Y B ↑ usan · R1: mapa"
	indicadorMando.Position = barraAccion.Position
		- UDim2.fromOffset(0, barraAccion.Size.Y.Offset + 36 + desplazamientoExtra)
end

local function accionClaseMando(ranura: number)
	local clase = claseIdActual()
	local acciones = if clase then ControlesGamepad.AccionesClase[clase] else nil
	local a = if acciones then acciones[ranura] else nil
	if not a then
		return -- la clase no tiene acción en esa ranura: nada
	end
	local interfaz = a.Interfaz
	if interfaz then
		-- Un panel de la clase (Summoner): solo se abre, no se ejecuta nada.
		EventosCliente.AlternarInterfazClase:Fire(interfaz)
		return
	end
	local accion = a.Accion
	if not accion then
		return
	end
	if a.RequiereDisponible and not AccionesClaseCliente.Disponible(accion) then
		Avisos.Mostrar(`{a.Nombre}: no hay nada cerca.`)
		return
	end
	NetworkBridge.Client.Fire("AccionClase", accion)
end

local function ejecutarMando(a: ModificadorGamepad.Accion): Enum.ContextActionResult
	if a.Tipo == "Pasar" then
		return Enum.ContextActionResult.Pass
	elseif a.Tipo == "Usar" then
		local clave = `{a.Barra}:{a.Pos}`
		if posicionVacia(a.Barra, a.Pos) then
			pasadasMando[clave] = true
			return Enum.ContextActionResult.Pass
		end
		local _, indice = empezarPosicion(a.Barra, a.Pos)
		if indice then
			tensandoMando[clave] = indice
		end
	elseif a.Tipo == "Soltar" or a.Tipo == "Cancelar" then
		local clave = `{a.Barra}:{a.Pos}`
		if pasadasMando[clave] then
			pasadasMando[clave] = nil
			return Enum.ContextActionResult.Pass
		end
		local indice = tensandoMando[clave]
		tensandoMando[clave] = nil
		terminarPosicion(indice, a.Tipo == "Cancelar")
	elseif a.Tipo == "Barra" then
		actualizarMando()
	elseif a.Tipo == "AccionClase" then
		accionClaseMando(a.Ranura)
	elseif a.Tipo == "AlternarMapa" then
		EventosCliente.AlternarMapa:Fire()
	end
	return Enum.ContextActionResult.Sink
end

-- Escribiendo en el chat, navegando una interfaz con el mando o con el menú
-- de Roblox abierto, los botones son de la interfaz.
local function mandoBloqueado(): boolean
	return UserInputService:GetFocusedTextBox() ~= nil
		or GuiService.SelectedObject ~= nil
		or GuiService.MenuIsOpen
		-- Un panel abierto con el mando (selector u órdenes del Summoner).
		or InterfazModal.Activa() ~= nil
end

ContextActionService:BindActionAtPriority(
	"MandoRaidBlox",
	function(_, estado: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		local boton = BOTON_MANDO[input.KeyCode]
		local fase: ModificadorGamepad.Fase? = if estado == Enum.UserInputState.Begin
			then "Begin"
			elseif estado == Enum.UserInputState.End then "End"
			elseif estado == Enum.UserInputState.Cancel then "Cancel"
			else nil
		if not boton or not fase then
			return Enum.ContextActionResult.Pass
		end
		local ctx = { Bloqueado = mandoBloqueado(), Barras = barrasDeClase() }
		return ejecutarMando(ModificadorGamepad.Entrada(estadoMando, boton :: ModificadorGamepad.Boton, fase, ctx))
	end,
	false,
	Enum.ContextActionPriority.Medium.Value + 10,
	Enum.KeyCode.ButtonR1,
	Enum.KeyCode.ButtonX,
	Enum.KeyCode.ButtonY,
	Enum.KeyCode.ButtonB,
	Enum.KeyCode.DPadUp,
	Enum.KeyCode.DPadDown,
	Enum.KeyCode.DPadRight,
	Enum.KeyCode.DPadLeft
)

-- Mando desconectado o ventana sin foco: nada queda apretado ni tensado, y
-- soltar R1 después no abre el mapa.
local function reiniciarMando()
	for _, a in ModificadorGamepad.Reiniciar(estadoMando) do
		ejecutarMando(a)
	end
	table.clear(tensandoMando)
	table.clear(pasadasMando)
end
UserInputService.GamepadDisconnected:Connect(reiniciarMando)
UserInputService.WindowFocusReleased:Connect(reiniciarMando)
UserInputService.LastInputTypeChanged:Connect(function()
	actualizarMando()
end)

------------------------------------------------------------------------
-- Ventana Habilidades (K): catálogo completo, sin equipamiento manual
------------------------------------------------------------------------

local firmaBarras = ""
local guiHabilidades = UIKit.Gui("HabilidadesUI", 64)
local ventanaHab, contenidoHab = UIKit.Ventana(guiHabilidades, "Habilidades", UDim2.fromScale(0.6, 0.84), {
	Id = "Habilidades",
	MinW = 340,
	MinH = 280,
})
local listaHab = UIKit.Lista(contenidoHab, UDim2.fromScale(1, 1))

-- Filas responsivas: ancha = nombre y descripción a la izquierda, recarga y
-- costo en una columna, «Colocar» a la derecha; angosta (por debajo de
-- ANCHO_COMPACTO) = todo en columna con «Colocar» abajo a la derecha, sin
-- superponer textos. Solo se reacomoda al cruzar el umbral, no por píxel.
local ANCHO_COMPACTO = 520
local compactoHab = false

local function disponerFila(fila: GuiObject, compacto: boolean)
	local nombre = fila:FindFirstChild("Nombre") :: GuiObject?
	local datos = fila:FindFirstChild("Datos") :: GuiObject?
	local desc = fila:FindFirstChild("Descripcion") :: GuiObject?
	local colocar = fila:FindFirstChild("Colocar") :: GuiObject?
	if not (nombre and datos and desc and colocar) then
		return
	end
	-- Con ícono a la izquierda, el texto arranca después de él.
	local x = if fila:GetAttribute("ConIcono") then 56 else 10
	if compacto then
		fila.Size = UDim2.new(1, 0, 0, if colocar.Visible then 118 else 84)
		nombre.Size, nombre.Position = UDim2.new(1, -10 - x, 0, 20), UDim2.fromOffset(x, 4)
		datos.Size, datos.Position = UDim2.new(1, -10 - x, 0, 16), UDim2.fromOffset(x, 25)
		desc.Size, desc.Position = UDim2.new(1, -10 - x, 0, 38), UDim2.fromOffset(x, 43)
		colocar.Size, colocar.Position = UDim2.fromOffset(110, 30), UDim2.new(1, -120, 0, 82)
	else
		fila.Size = UDim2.new(1, 0, 0, 58)
		nombre.Size, nombre.Position = UDim2.new(0.5, 10 - x, 0, 20), UDim2.fromOffset(x, 4)
		datos.Size, datos.Position = UDim2.new(0.26, 0, 0, 18), UDim2.new(0.5, 10, 0, 5)
		desc.Size, desc.Position = UDim2.new(0.78, -x, 0, 30), UDim2.fromOffset(x, 25)
		colocar.Size, colocar.Position = UDim2.new(0.2, -10, 0, 34), UDim2.new(0.8, 0, 0, 12)
	end
end

listaHab:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	local compacto = listaHab.AbsoluteSize.X < ANCHO_COMPACTO
	if compacto == compactoHab then
		return
	end
	compactoHab = compacto
	for _, fila in listaHab:GetChildren() do
		if fila:IsA("GuiObject") and fila.Name == "HabilidadCatalogo" then
			disponerFila(fila, compacto)
		end
	end
end)

local function formatoRecarga(s: number): string
	return if s >= 60 then `{s // 60} min` else `{s} s`
end

local function dibujarHabilidades()
	UIKit.Limpiar(listaHab)
	local def = claseActual()
	if not def or def.BarrasDerivadas then
		return
	end
	local recurso = def.Recurso or "Maná"
	local orden = 0
	if def.Elemental and not jugador:GetAttribute("ElementoActivo") then
		local aviso = UIKit.Texto(
			listaHab,
			"Sin consagración: visitá el altar de un templo para usar las habilidades de su elemento.",
			UDim2.new(1, 0, 0, 40)
		)
		aviso.TextWrapped = true
		aviso.LayoutOrder = 0
		orden += 1
	end
	-- Las barras y, después, las categorías sin barra propia (Profeta).
	local bloques: { number } = {}
	for b = 1, def.Barras or 1 do
		table.insert(bloques, b)
	end
	local extra = def.CategoriasExtra
	if extra then
		local claves: { number } = {}
		for k in extra do
			table.insert(claves, k)
		end
		table.sort(claves)
		for _, k in claves do
			table.insert(bloques, k)
		end
	end
	for _, b in bloques do
		orden += 1
		local cat = ClassConfig.Categorias(claveVistaActual())[b] or (if extra then extra[b] else nil)
		local teclas = NOMBRES_TECLAS[b]
		local titulo = UIKit.Texto(
			listaHab,
			`{if teclas then "Barra " else ""}{if cat then cat.Nombre else tostring(b)}  ·  recarga {if cat
				then cat.Recarga
				else "?"}  ·  {if teclas then "teclas " .. table.concat(teclas, " ") else "en las barras 2 a 6"}`,
			UDim2.new(1, 0, 0, 24)
		)
		titulo.TextXAlignment = Enum.TextXAlignment.Left
		titulo.TextColor3 = COLORES_BARRA[b] or Color3.fromRGB(120, 210, 255)
		titulo.LayoutOrder = orden
		-- Mago Elemental: solo las diez de su elemento consagrado (las otras
		-- setenta no se dibujan ni se pueden colocar).
		for _, hab in ClassConfig.HabilidadesVista(claveVistaActual()) do
			if (hab.Categoria or 1) ~= b then
				continue
			end
			orden += 1
			local fila = Instance.new("TextButton")
			fila.Name = "HabilidadCatalogo"
			fila:SetAttribute("SkillId", hab.Id)
			fila.Text = ""
			fila.AutoButtonColor = false
			fila.Active = editando
			fila.Selectable = editando
			fila.Size = UDim2.new(1, 0, 0, 58)
			fila.BackgroundColor3 = UIKit.Colores.Fondo
			fila.BackgroundTransparency = 0
			fila.LayoutOrder = orden
			UIKit.Esquinas(fila, 8)
			fila.Parent = listaHab
			local calidad = if hab.Calidad then HabilidadTipos.Calidades[hab.Calidad] else nil
			local nombre = UIKit.Texto(
				fila,
				`{hab.Numero or ""}. {hab.Nombre}{if calidad then `  ({calidad.Nombre})` else ""}`,
				UDim2.new(0.5, 0, 0, 20),
				UDim2.fromOffset(10, 4)
			)
			nombre.Name = "Nombre"
			nombre.TextXAlignment = Enum.TextXAlignment.Left
			nombre.TextColor3 = if calidad then calidad.Color else UIKit.Colores.Texto
			local datos = UIKit.Texto(
				fila,
				`{formatoRecarga(hab.Cooldown)}  ·  {hab.CostoMana} {recurso}`,
				UDim2.new(0.26, 0, 0, 18),
				UDim2.new(0.5, 10, 0, 5)
			)
			datos.Name = "Datos"
			datos.TextXAlignment = Enum.TextXAlignment.Left
			datos.Font = Enum.Font.GothamMedium
			datos.TextColor3 = UIKit.Colores.TextoSuave
			local desc = UIKit.Texto(fila, hab.Descripcion, UDim2.new(0.78, -10, 0, 30), UDim2.fromOffset(10, 25))
			desc.Name = "Descripcion"
			desc.TextXAlignment = Enum.TextXAlignment.Left
			desc.TextYAlignment = Enum.TextYAlignment.Top
			desc.TextWrapped = true
			desc.Font = Enum.Font.Gotham
			desc.TextColor3 = UIKit.Colores.TextoSuave
			-- Todas las habilidades de esta clase están disponibles automáticamente;
			-- K solo coloca tarjetas visuales en una casilla seleccionada.
			local id = hab.Id
			-- Si se abrió K desde un +, tocar cualquier parte de la fila
			-- coloca la habilidad en ese hueco y cierra el catálogo.
			fila.Activated:Connect(function()
				if os.clock() - ultimoSoltado > 0.25 then
					elegirFilaCatalogo(id)
				end
			end)
			-- Arrastrar la fila hasta una casilla de las barras (candado
			-- abierto): la misma regla y el mismo pedido que una tarjeta.
			fila.InputBegan:Connect(function(input: InputObject)
				presionarCatalogo(id, input)
			end)
			local colocar = UIKit.Boton(
				fila,
				"Colocar",
				UDim2.new(0.2, -10, 0, 34),
				UDim2.new(0.8, 0, 0, 12),
				UIKit.Colores.BotonPrimario
			)
			colocar.Name = "Colocar"
			colocar.Visible = editando
			colocar.Active = editando
			colocar.Selectable = editando
			disponerFila(fila, compactoHab)
			-- Ícono de la habilidad a la izquierda (Profeta).
			local marcoIcono = Instance.new("Frame")
			marcoIcono.Name = "MarcoIcono"
			marcoIcono.BackgroundTransparency = 1
			marcoIcono.Size = UDim2.fromOffset(44, 44)
			marcoIcono.Position = UDim2.fromOffset(6, 7)
			marcoIcono.Parent = fila
			if IconosHabilidad.Pintar(marcoIcono, hab.Id) then
				fila:SetAttribute("ConIcono", true)
				disponerFila(fila, compactoHab)
			else
				marcoIcono:Destroy()
			end
			colocar.Activated:Connect(function()
				if editando then
					colocarDesdeHabilidades(id)
				end
			end)
		end
	end
end

local function alternarVentanaHabilidades()
	local defVentana = claseActual()
	if not defVentana or defVentana.BarrasDerivadas then
		return
	end
	ventanaHab.Visible = not ventanaHab.Visible
	if ventanaHab.Visible then
		dibujarHabilidades()
	end
end
botonBarras.Activated:Connect(alternarVentanaHabilidades)
ContextActionService:BindAction("HabilidadesRaidBlox", function(_, estado: Enum.UserInputState)
	if estado == Enum.UserInputState.Begin and UserInputService:GetFocusedTextBox() == nil and claseActual() ~= nil then
		alternarVentanaHabilidades()
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.KeyCode.K)

-- Mago Elemental: una consagración legítima cambia el catálogo y la
-- disposición (una por elemento). Se redibuja aunque el candado esté
-- cerrado: no es una edición del jugador. Las recargas siguen (son por
-- habilidad y no se reinician al cambiar de elemento).
jugador:GetAttributeChangedSignal("ElementoActivo"):Connect(function()
	local def = claseActual()
	if def and def.Elemental then
		armarBarra()
		if ventanaHab.Visible then
			dibujarHabilidades()
		end
	end
end)

-- Summoner: invocar, reemplazar o perder la entidad cambia las barras.
jugador:GetAttributeChangedSignal("InvocacionArquetipo"):Connect(function()
	if claseIdActual() == "Summoner" then
		armarBarra()
	end
end)

-- Firma de la disposición visual: para rearmar solo si cambió algo.
local function firmaVisual(): string
	local d = disposicionActual()
	if not d then
		return ""
	end
	local partes = { tostring(d.Visibles) }
	for f = 1, BarrasVisuales.MaxFilas do
		local fila = d.Barras[tostring(f)]
		if fila then
			for s = 1, BarrasVisuales.SlotsPorFila do
				local id = fila[tostring(s)]
				if id then
					table.insert(partes, `{f}.{s}={id}`)
				end
			end
		end
	end
	return table.concat(partes, ",")
end

EstadoCliente.Cambio:Connect(function(campo: string)
	-- "Cosmeticos" llega seguido (cada XP del pase de batalla): las barras solo
	-- se rehacen si cambió el catálogo sincronizado o la posición visual
	-- se ve cada tarjeta (barras expandibles).
	if campo == "Cosmeticos" or campo == "*" then
		local equipadas = EstadoCliente.Get("Barras")
		local firma = (if typeof(equipadas) == "table" and conBarras then table.concat(equipadas, ",") else "")
			.. "|"
			.. firmaVisual()
		if firma ~= firmaBarras then
			firmaBarras = firma
			armarBarra()
			if ventanaHab.Visible then
				dibujarHabilidades()
			end
		end
	end
end)

------------------------------------------------------------------------
-- Barras expandibles: «+», «−» y el editor de tarjetas (solo aspecto)
--
-- Candado abierto: habilita +, K/Colocar, clic derecho y Drag & Drop.
-- Candado cerrado: uso normal de habilidades, sin modificar el HUD.
-- K en modo cerrado permite consultar el catálogo, nunca colocar tarjetas.
-- La barra es solo presentación; las habilidades están siempre disponibles.
-- Mando: foco con GuiService.SelectedObject; A elige y B cancela.
------------------------------------------------------------------------

-- Editor sobre el HUD, sin modal ni lista duplicada.
type Seleccion = { Fila: number, Slot: number, SkillId: string? }
local seleccion: Seleccion? = nil
local seleccionParaCatalogo = false
local enVuelo = false

-- Pide un cambio al servidor. No se cambia nada en pantalla hasta que llegue
-- lo guardado (DataSync); si falla, el servidor ya avisó el motivo.
local function pedir(accion: string, ...: any): boolean
	local clase = claveVistaActual()
	if not editando or enVuelo or not clase then
		return false
	end
	enVuelo = true
	local args = table.pack(...)
	task.spawn(function()
		NetworkBridge.Client.Invoke("BarraVisualEditar", clase, accion, table.unpack(args, 1, args.n))
		enVuelo = false
	end)
	return true
end

------------------------------------------------------------------------
-- Arrastrar y soltar (editor ✎). Mouse: clic sostenido y arrastre; táctil:
-- el dedo (empieza sobre un botón, así la cámara no lo toma); mando: sigue
-- el elegir con A y tocar otra (no hay cursor). El estado es de
-- ArrastreTarjetas y la validez de BarrasVisuales.Arrastre, la misma regla
-- que aplica el servidor; soltar pide por BarraVisualEditar y la pantalla
-- cambia cuando llega lo guardado. Nada se guarda solo en el cliente.
------------------------------------------------------------------------

type OrigenArrastre = BarrasVisuales.Origen
local arrastre: ArrastreTarjetas.Estado<OrigenArrastre> = ArrastreTarjetas.Nuevo()
-- 96: la tarjeta que se arrastra va por encima de cualquier ventana
-- enfocada (banda 50–89 de VentanaManager), incluida Habilidades (K).
local guiArrastre = UIKit.Gui("ArrastreTarjetasUI", 96)
local fantasma: TextLabel? = nil -- la tarjeta flotante (una sola, se destruye al terminar)
local conexionesArrastre: { RBXScriptConnection } = {}
local bajoCursor: Ranura? = nil
local MARCA_VALIDA = "DestinoValido"
local MARCA_ENCIMA = "DestinoEncima"
local MARCA_ORIGEN = "OrigenArrastre"
local COLOR_VALIDO = Color3.fromRGB(90, 210, 120)
local COLOR_INVALIDO = Color3.fromRGB(220, 70, 60)
local COLOR_ORIGEN = Color3.fromRGB(255, 205, 80)

-- Todas las tarjetas que pueden recibir: la fila 1 y las extra (las vacías
-- existen como tarjeta solo editando).
local function tarjetasDeBarras(): { Ranura }
	local todas: { Ranura } = {}
	for _, r in ranuras do
		if (r.Tipo == "Habilidad" or r.Tipo == "Pocion") and r.Fila == 1 then
			table.insert(todas, r)
		end
	end
	for _, r in tarjetasExtra do
		table.insert(todas, r)
	end
	return todas
end

-- La tarjeta bajo el punto (en el espacio de InputObject.Position, el mismo
-- de AbsolutePosition). Las de las filas extra cuentan solo si se ven dentro
-- del contenedor desplazable.
local function tarjetaEn(x: number, y: number): Ranura?
	-- Lo que está debajo de la ventana Habilidades (K) no es una casilla: K
	-- tapa la barra. Soltar una tarjeta de la barra sobre K la devuelve
	-- (vacía su casilla); soltar una del catálogo sobre K no hace nada.
	if ventanaHab.Visible then
		local pk, tk = ventanaHab.AbsolutePosition, ventanaHab.AbsoluteSize
		if ArrastreTarjetas.Dentro(x, y, pk.X, pk.Y, tk.X, tk.Y) then
			return nil
		end
	end
	local pc, tc = barrasExtra.AbsolutePosition, barrasExtra.AbsoluteSize
	for _, r in tarjetasDeBarras() do
		local b = r.Boton
		local pos, tam = b.AbsolutePosition, b.AbsoluteSize
		if b.Visible and ArrastreTarjetas.Dentro(x, y, pos.X, pos.Y, tam.X, tam.Y) then
			if r.Fila == 1 or ArrastreTarjetas.Dentro(x, y, pc.X, pc.Y, tc.X, tc.Y) then
				return r
			end
		end
	end
	return nil
end

-- Velo de color sobre una tarjeta (no es un UIStroke: no pisa sus bordes).
local function marcar(r: Ranura, nombre: string, color: Color3, transparencia: number)
	local velo = r.Boton:FindFirstChild(nombre)
	if not velo then
		local nuevo = Instance.new("Frame")
		nuevo.Name = nombre
		nuevo.Size = UDim2.fromScale(1, 1)
		nuevo.BorderSizePixel = 0
		nuevo.Active = false
		nuevo.ZIndex = 8
		local esquinas = Instance.new("UICorner")
		esquinas.CornerRadius = UDim.new(0, 10)
		esquinas.Parent = nuevo
		nuevo.Parent = r.Boton
		velo = nuevo
	end
	local f = velo :: Frame
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparencia
end

local function desmarcar(nombre: string)
	for _, r in tarjetasDeBarras() do
		local velo = r.Boton:FindFirstChild(nombre)
		if velo then
			velo:Destroy()
		end
	end
end

local function evaluarArrastre(origen: OrigenArrastre, r: Ranura): (BarrasVisuales.ResultadoArrastre, { any }?, string?)
	return BarrasVisuales.Arrastre(claveVistaActual(), disposicionActual(), barrasActuales(), origen, r.Fila, r.Slot)
end

-- La mochila avisa localmente cuando se suelta una poción fuera de ella.
-- Solo con candado abierto se puede crear/reemplazar una tarjeta. El inventario
-- no se mueve ni consume; el servidor valida existencia y asigna una referencia.
EventosCliente.SoltarPocionEnBarra:Connect(function(referencia: string, posicion: Vector2)
	local destino = tarjetaEn(posicion.X, posicion.Y)
	if not destino then
		return
	end
	if not editando then
		Avisos.Mostrar("Abrí el candado de las barras para colocar una poción.", "Error")
		return
	end
	local resultado, args, motivo = BarrasVisuales.Arrastre(
		claveVistaActual(),
		disposicionActual(),
		barrasActuales(),
		{ Tipo = "Catalogo", SkillId = referencia },
		destino.Fila,
		destino.Slot
	)
	if resultado == "Pedir" and args then
		seleccion = nil
		pedir(table.unpack(args))
		marcarSeleccion()
	elseif resultado == "Invalido" then
		local mensaje = (BarrasVisuales.Motivos :: { [string]: string })[motivo or ""]
		Avisos.Mostrar(mensaje or "No se pudo colocar esa poción.", "Error")
	end
end)

-- Corta el arrastre sin pedir nada: estado, tarjeta flotante, velos y
-- conexiones. Idempotente.
local function limpiarArrastre()
	ArrastreTarjetas.Cancelar(arrastre)
	for _, c in conexionesArrastre do
		c:Disconnect()
	end
	table.clear(conexionesArrastre)
	local f = fantasma
	if f then
		f:Destroy()
		fantasma = nil
	end
	bajoCursor = nil
	desmarcar(MARCA_VALIDA)
	desmarcar(MARCA_ENCIMA)
	desmarcar(MARCA_ORIGEN)
	barrasExtra.ScrollingEnabled = true
	listaHab.ScrollingEnabled = true
end
cancelarArrastre = limpiarArrastre

-- Pasó el umbral: aparece la tarjeta flotante, se marca el origen y se
-- iluminan los destinos válidos.
local function empezarVisual(origen: OrigenArrastre)
	local def = claseActual()
	local id = origen.SkillId
	if origen.Tipo == "Tarjeta" then
		for _, r in tarjetasDeBarras() do
			if r.Fila == origen.Fila and r.Slot == origen.Slot then
				id = r.SkillId
				marcar(r, MARCA_ORIGEN, COLOR_ORIGEN, 0.55)
			end
		end
	end
	local indice = BarrasVisuales.Indice(claveVistaActual(), id)
	local itemId = BarrasVisuales.PocionDeTarjeta(id)
	local hab = if def and indice > 0 then def.Habilidades[indice] else nil
	local calidad = if hab and hab.Calidad then HabilidadTipos.Calidades[hab.Calidad] else nil
	local esc = Hud.Escala()
	local f = Instance.new("TextLabel")
	f.Name = "TarjetaFlotante"
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = UDim2.fromOffset(TAM_EXTRA * esc, TAM_EXTRA * esc)
	f.BackgroundColor3 = Color3.fromRGB(28, 28, 40)
	f.BackgroundTransparency = 0.15
	f.TextColor3 = Color3.fromRGB(235, 235, 245)
	f.Font = Enum.Font.GothamMedium
	f.TextScaled = true
	f.TextWrapped = true
	f.Text = if hab then hab.Nombre elseif itemId then ItemCatalog[itemId].Nombre else ""
	f.Active = false
	f.ZIndex = 20
	local esquinas = Instance.new("UICorner")
	esquinas.CornerRadius = UDim.new(0, 10)
	esquinas.Parent = f
	local borde = Instance.new("UIStroke")
	borde.Color = if calidad then calidad.Color else COLOR_VACIA
	borde.Thickness = 2
	borde.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	borde.Parent = f
	f.Position = UDim2.fromOffset(arrastre.X, arrastre.Y)
	f.Parent = guiArrastre
	fantasma = f
	for _, r in tarjetasDeBarras() do
		if evaluarArrastre(origen, r) == "Pedir" then
			marcar(r, MARCA_VALIDA, COLOR_VALIDO, 0.8)
		end
	end
	-- Ni la lista del catálogo ni el contenedor de las barras se desplazan con
	-- el dedo mientras se arrastra (el contenedor lo mueve el código, abajo).
	barrasExtra.ScrollingEnabled = false
	listaHab.ScrollingEnabled = false
	-- Desplazamiento automático del contenedor al acercarse a sus bordes.
	table.insert(
		conexionesArrastre,
		RunService.RenderStepped:Connect(function(dt: number)
			if not ArrastreTarjetas.Activo(arrastre) or not barrasExtra.Visible or not barrasExtra.Active then
				return
			end
			local pc, tc = barrasExtra.AbsolutePosition, barrasExtra.AbsoluteSize
			if arrastre.X < pc.X or arrastre.X > pc.X + tc.X then
				return
			end
			local d = ArrastreTarjetas.AutoDesplazar(arrastre.Y, pc.Y, pc.Y + tc.Y, dt)
			if d ~= 0 then
				local maximo = math.max(0, barrasExtra.AbsoluteCanvasSize.Y - tc.Y)
				barrasExtra.CanvasPosition = Vector2.new(0, math.clamp(barrasExtra.CanvasPosition.Y + d, 0, maximo))
			end
		end)
	)
end

-- La tarjeta flotante sigue al cursor o al dedo; la casilla de abajo se
-- ilumina en verde (válida) o rojo (no permitida).
local function moverVisual(origen: OrigenArrastre, x: number, y: number)
	local f = fantasma
	if f then
		f.Position = UDim2.fromOffset(x, y)
	end
	local r = tarjetaEn(x, y)
	if r == bajoCursor then
		return
	end
	local antes = bajoCursor
	if antes then
		local velo = antes.Boton:FindFirstChild(MARCA_ENCIMA)
		if velo then
			velo:Destroy()
		end
	end
	bajoCursor = r
	local borde = f and f:FindFirstChildOfClass("UIStroke")
	if r then
		local resultado = evaluarArrastre(origen, r)
		if resultado == "Pedir" then
			marcar(r, MARCA_ENCIMA, COLOR_VALIDO, 0.45)
		elseif resultado == "Invalido" then
			marcar(r, MARCA_ENCIMA, COLOR_INVALIDO, 0.4)
		end
		if f then
			f.BackgroundColor3 = if resultado == "Invalido"
				then Color3.fromRGB(70, 24, 24)
				else Color3.fromRGB(28, 28, 40)
		end
	elseif f then
		f.BackgroundColor3 = Color3.fromRGB(28, 28, 40)
	end
	if borde then
		borde.Transparency = 0
	end
end

-- Vacía una casilla usando exactamente el mismo pedido validado en el
-- servidor que el clic derecho. Se preserva el SkillId esperado.
local function solicitarVaciado(fila: number, slot: number, skillId: string)
	-- Comprobación también en el último paso, por si se bloqueó mientras
	-- terminaba una entrada. Solo es un bloqueo local de la UI.
	if not editando or enVuelo then
		return
	end
	local resultado, args, motivo =
		BarrasVisuales.VaciarTarjeta(claveVistaActual(), disposicionActual(), barrasActuales(), fila, slot, skillId)
	if resultado == "Pedir" and args then
		seleccion = nil
		pedir(table.unpack(args))
		marcarSeleccion()
	elseif resultado == "Invalido" then
		local texto = (BarrasVisuales.Motivos :: { [string]: string })[motivo or ""]
		Avisos.Mostrar(texto or "No se puede quitar esa tarjeta.", "Error")
	end
end

-- Un clic sin arrastre no hace nada acá: lo maneja Activated. Soltar una
-- tarjeta fuera de las barras la quita; cancelar el toque o perder el foco
-- nunca la quita. Soltar una habilidad de catálogo afuera sigue cancelando.
local function soltarArrastre(x: number, y: number, cancelado: boolean)
	local era, origen = ArrastreTarjetas.Soltar(arrastre)
	local destino = if era and not cancelado then tarjetaEn(x, y) else nil
	limpiarArrastre()
	if not era then
		return
	end
	ultimoSoltado = os.clock()
	if cancelado or not editando or not origen then
		return
	end
	if not destino then
		if origen.Tipo == "Tarjeta" and origen.Fila and origen.Slot and origen.SkillId then
			solicitarVaciado(origen.Fila, origen.Slot, origen.SkillId)
		end
		return
	end
	local resultado, args, motivo = evaluarArrastre(origen, destino)
	if resultado == "Pedir" and args then
		seleccion = nil
		pedir(table.unpack(args))
		marcarSeleccion()
	elseif resultado == "Invalido" then
		local texto = (BarrasVisuales.Motivos :: { [string]: string })[motivo or ""]
		Avisos.Mostrar(texto or "No se puede soltar ahí.", "Error")
	end
end

local function esPuntero(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

-- Empieza a seguir una presión (tarjeta o catálogo). Las conexiones globales
-- viven solo mientras dura y se cortan en limpiarArrastre.
-- Empieza a seguir una presión: la condición de siempre (candado abierto,
-- sin operación del gestor de ventanas) y el estado de ArrastreTarjetas.
local function iniciarArrastre(origen: OrigenArrastre, x: number, y: number, entrada: any): boolean
	-- Mover o redimensionar una ventana (Habilidades incluida) nunca arrastra
	-- una tarjeta: mientras el gestor tiene una operación, no se empieza otra.
	if not editando or VentanaManager.Ocupado() then
		return false
	end
	return ArrastreTarjetas.Presionar(arrastre, origen, x, y, entrada)
end

-- El puntero se movió: pasado el umbral aparece la tarjeta flotante.
local function pasoArrastre(origen: OrigenArrastre, x: number, y: number)
	local paso = ArrastreTarjetas.Mover(arrastre, x, y)
	if paso == "Empezo" then
		empezarVisual(origen)
	end
	if ArrastreTarjetas.Activo(arrastre) then
		moverVisual(origen, x, y)
	end
end

local function presionar(origen: OrigenArrastre, input: InputObject)
	if not esPuntero(input) or not iniciarArrastre(origen, input.Position.X, input.Position.Y, input) then
		return
	end
	local tactil = input.UserInputType == Enum.UserInputType.Touch
	table.insert(
		conexionesArrastre,
		UserInputService.InputChanged:Connect(function(i: InputObject)
			local mismo = if tactil then i == input else i.UserInputType == Enum.UserInputType.MouseMovement
			if not mismo then
				return
			end
			pasoArrastre(origen, i.Position.X, i.Position.Y)
		end)
	)
	table.insert(
		conexionesArrastre,
		UserInputService.InputEnded:Connect(function(i: InputObject)
			local mismo = if tactil then i == input else i.UserInputType == Enum.UserInputType.MouseButton1
			if mismo then
				soltarArrastre(i.Position.X, i.Position.Y, i.UserInputState == Enum.UserInputState.Cancel)
			end
		end)
	)
end

presionarTarjeta = function(r: Ranura, input: InputObject)
	local def = claseActual()
	if not r.SkillId or (r.Fila == 1 and def and def.BarrasDerivadas) then
		return -- casilla vacía o fila 1 del Summoner: no hay nada que arrastrar
	end
	presionar({ Tipo = "Tarjeta", Fila = r.Fila, Slot = r.Slot, SkillId = r.SkillId }, input)
end

-- Una fila del catálogo K: se arrastra como una tarjeta sin casilla de
-- origen (soltarla afuera de las barras no hace nada).
presionarCatalogo = function(id: string, input: InputObject)
	presionar({ Tipo = "Catalogo", SkillId = id }, input)
end

quitarTarjeta = function(r: Ranura)
	if not editando or not r.SkillId then
		return
	end
	local def = claseActual()
	if r.Fila == 1 and def and def.BarrasDerivadas then
		Avisos.Mostrar("La barra principal del Summoner la arma la entidad invocada.", "Error")
		return
	end
	solicitarVaciado(r.Fila, r.Slot, r.SkillId)
end

-- Morir o perder el foco de la ventana cancela el arrastre (cambiar de clase
-- cierra el editor, que también lo cancela).
UserInputService.WindowFocusReleased:Connect(limpiarArrastre)
local function vigilarMuerte(personaje: Model)
	local humanoid = personaje:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(limpiarArrastre)
	end
end
jugador.CharacterAdded:Connect(vigilarMuerte)
if jugador.Character then
	task.spawn(vigilarMuerte, jugador.Character)
end

local SELECCION = "SeleccionTarjeta"

-- Marca la tarjeta elegida y, tras un rearmado (lo guardado llegó), toma lo
-- que hay ahora en esa posición; si la fila se ocultó, suelta la selección.
marcarSeleccion = function()
	local encontrada = false
	for _, lista in { ranuras, tarjetasExtra } do
		for _, r in lista do
			local marca = r.Boton:FindFirstChild(SELECCION)
			local sel = seleccion
			local elegida = (editando or seleccionParaCatalogo)
				and sel ~= nil
				and r.Fila == sel.Fila
				and r.Slot == sel.Slot
			if elegida and sel then
				encontrada = true
				sel.SkillId = r.SkillId
			end
			if elegida and not marca then
				local trazo = Instance.new("UIStroke")
				trazo.Name = SELECCION
				trazo.Thickness = 3
				trazo.Color = Color3.fromRGB(120, 220, 255)
				trazo.Parent = r.Boton
			elseif not elegida and marca then
				marca:Destroy()
			end
		end
	end
	if seleccion and not encontrada then
		seleccion = nil
	end
end

elegirTarjeta = function(r: Ranura)
	if not editando then
		return
	end
	local def = claseActual()
	if r.Fila == 1 and def and def.BarrasDerivadas then
		Avisos.Mostrar("La barra principal del Summoner la arma la entidad invocada.", "Error")
		return
	end
	local sel = seleccion
	if not sel then
		seleccion = { Fila = r.Fila, Slot = r.Slot, SkillId = r.SkillId }
	elseif sel.Fila == r.Fila and sel.Slot == r.Slot then
		seleccion = nil
	else
		local origen = sel
		local destinoFila, destinoSlot, destinoId = r.Fila, r.Slot, r.SkillId
		if not sel.SkillId and r.SkillId then
			origen = { Fila = r.Fila, Slot = r.Slot, SkillId = r.SkillId }
			destinoFila, destinoSlot, destinoId = sel.Fila, sel.Slot, nil
		end
		if origen.SkillId then
			pedir("Mover", origen.Fila, origen.Slot, origen.SkillId, destinoFila, destinoSlot, destinoId or "")
		end
		seleccion = nil
	end
	marcarSeleccion()
end

-- Click en +: abre K con un destino concreto aunque ✎ esté desactivado.
-- No reemplaza una tarjeta ocupada ni concede permisos de combate.
abrirCatalogoParaCasilla = function(r: Ranura)
	local def = claseActual()
	if not editando or not def or def.BarrasDerivadas or r.SkillId ~= nil or r.Fila < 1 then
		return
	end
	seleccion = { Fila = r.Fila, Slot = r.Slot, SkillId = nil }
	seleccionParaCatalogo = true
	marcarSeleccion()
	ventanaHab.Visible = true
	dibujarHabilidades()
end

local function cerrarCatalogoDespuesDeColocar()
	seleccionParaCatalogo = false
	seleccion = nil
	ventanaHab.Visible = false
	marcarSeleccion()
end

-- Desde un +, un clic en la FILA de una habilidad la asigna al hueco
-- seleccionado y cierra K. El servidor exige que siga estando vacío.
elegirFilaCatalogo = function(id: string)
	if not editando or not seleccionParaCatalogo then
		return
	end
	local destino = seleccion
	if not destino or destino.SkillId ~= nil then
		return
	end
	if pedir("AsignarVacia", destino.Fila, destino.Slot, id) then
		cerrarCatalogoDespuesDeColocar()
	end
end

-- K abierto directamente: Colocar usa la primera casilla vacía entre las
-- barras visibles (1 a 6, en orden). El servidor vuelve a buscar ese hueco
-- al aplicar el pedido: no sobrescribe tarjetas con estado desactualizado.
colocarDesdeHabilidades = function(id: string)
	if not editando then
		return
	end
	local fila, slot = BarrasVisuales.PrimerHueco(claveVistaActual(), disposicionActual(), barrasActuales())
	if not fila or not slot then
		Avisos.Mostrar("No hay casillas vacías disponibles en las barras visibles.", "Error")
		return
	end
	if pedir("ColocarPrimera", id) then
		cerrarCatalogoDespuesDeColocar()
	end
end

-- La X o la tecla K descartan una selección iniciada desde + sin tocar
-- la disposición guardada. La selección del editor ✎ sigue siendo propia.
ventanaHab:GetPropertyChangedSignal("Visible"):Connect(function()
	-- Abierta por cualquier camino (K, el +, el gestor de ventanas o la QA)
	-- y todavía vacía: se dibuja el catálogo.
	if ventanaHab.Visible and not listaHab:FindFirstChild("HabilidadCatalogo") then
		dibujarHabilidades()
	end
	if not ventanaHab.Visible and seleccionParaCatalogo then
		seleccionParaCatalogo = false
		seleccion = nil
		marcarSeleccion()
	end
end)

local ACCION_B_EDITOR = "EditorBarrasB"
local function cerrarEditor()
	if not editando then
		return
	end
	-- Bloquear cancela el drag y la selección de dos clics. Nunca deja
	-- operaciones pendientes desde la interfaz mientras está en FIJA.
	limpiarArrastre()
	editando = false
	seleccion = nil
	seleccionParaCatalogo = false
	ventanaHab.Visible = false
	ContextActionService:UnbindAction(ACCION_B_EDITOR)
	armarBarra()
end

local function abrirEditor()
	if editando or not claseActual() then
		return
	end
	editando = true
	seleccion = nil
	ContextActionService:BindActionAtPriority(ACCION_B_EDITOR, function(_, estado: Enum.UserInputState)
		if estado == Enum.UserInputState.Begin then
			if seleccion then
				seleccion = nil
				marcarSeleccion()
			else
				cerrarEditor()
			end
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB, Enum.KeyCode.Escape)
	armarBarra()
	if ventanaHab.Visible then
		dibujarHabilidades()
	end
end

botonEditar.Activated:Connect(function()
	if editando then
		cerrarEditor()
	else
		abrirEditor()
	end
end)
botonMas.Activated:Connect(function()
	if editando and visiblesActuales < BarrasVisuales.MaxFilas then
		pedir("Agregar", visiblesActuales)
	end
end)
botonMenos.Activated:Connect(function()
	if editando and visiblesActuales > 1 then
		-- Oculta la última fila; sus tarjetas quedan guardadas.
		local sel = seleccion
		if sel and sel.Fila == visiblesActuales then
			seleccion = nil
		end
		pedir("Ocultar", visiblesActuales)
	end
end)

------------------------------------------------------------------------
-- Olfato de Chatarrero: resalta metales y restos cercanos por un rato
------------------------------------------------------------------------

NetworkBridge.Client.OnEvent("ChatarreroOlfato", function(segundos: any, radio: any)
	local personaje = jugador.Character
	local raiz = personaje and personaje:FindFirstChild("HumanoidRootPart")
	if typeof(segundos) ~= "number" or typeof(radio) ~= "number" or not raiz or not raiz:IsA("BasePart") then
		return
	end
	local candidatos: { { Objeto: Instance, D: number, Resto: boolean } } = {}
	local function sumar(objeto: Instance, resto: boolean)
		local pos: Vector3? = if objeto:IsA("BasePart")
			then objeto.Position
			elseif objeto:IsA("Model") then objeto:GetPivot().Position
			else nil
		if pos then
			local d = (pos - raiz.Position).Magnitude
			if d <= radio then
				table.insert(candidatos, { Objeto = objeto, D = d, Resto = resto })
			end
		end
	end
	for _, nodo in CollectionService:GetTagged("NodoRecoleccion") do
		local recurso = nodo:GetAttribute("Nodo")
		-- Solo vetas de metal (los nodos de mineral).
		if typeof(recurso) == "string" and string.find(string.lower(recurso), "mineral") then
			sumar(nodo, false)
		end
	end
	for _, resto in CollectionService:GetTagged("RestosSpoil") do
		sumar(resto, true)
	end
	table.sort(candidatos, function(a, b)
		return a.D < b.D
	end)
	local encontrados = math.min(#candidatos, 20) -- Roblox dibuja pocos Highlights a la vez
	for i = 1, encontrados do
		local c = candidatos[i]
		local brillo = Instance.new("Highlight")
		brillo.Adornee = c.Objeto
		brillo.FillColor = if c.Resto then Color3.fromRGB(190, 230, 60) else Color3.fromRGB(255, 200, 60)
		brillo.OutlineColor = Color3.fromRGB(255, 240, 150)
		brillo.FillTransparency = 0.5
		brillo.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		brillo.Parent = playerGui
		task.delay(segundos, function()
			brillo:Destroy()
		end)
	end
	Avisos.Mostrar(
		if encontrados > 0 then `Olfato: {encontrados} hallazgos cerca.` else "Olfato: no hay metales ni restos cerca.",
		"Info"
	)
end)

-- Selector de clase.
local selector = Instance.new("Frame")
selector.AnchorPoint = Vector2.new(0.5, 0.5)
selector.Position = UDim2.fromScale(0.5, 0.5)
selector.Size = UDim2.fromScale(0.6, 0.62)
selector.BackgroundColor3 = Color3.fromRGB(16, 16, 24)
selector.BackgroundTransparency = 0.1
selector.Visible = false
selector.ZIndex = 10
selector.Parent = gui
local esquinasSelector = Instance.new("UICorner")
esquinasSelector.CornerRadius = UDim.new(0.03, 0)
esquinasSelector.Parent = selector
local tituloSelector = etiqueta(selector, UDim2.fromScale(0.9, 0.08), UDim2.fromScale(0.05, 0.02), "Elegí tu clase")
tituloSelector.ZIndex = 11
local grilla = Instance.new("Frame")
grilla.Position = UDim2.fromScale(0.03, 0.12)
grilla.Size = UDim2.fromScale(0.94, 0.85)
grilla.BackgroundTransparency = 1
grilla.ZIndex = 11
grilla.Parent = selector
local layoutGrilla = Instance.new("UIGridLayout")
layoutGrilla.CellSize = UDim2.fromScale(0.188, 0.47) -- 5 columnas: 9 clases
layoutGrilla.CellPadding = UDim2.fromScale(0.015, 0.03)
layoutGrilla.SortOrder = Enum.SortOrder.LayoutOrder
layoutGrilla.Parent = grilla

for orden, id in ClassConfig.Orden do
	local def = ClassConfig.Clases[id]
	local boton = Instance.new("TextButton")
	boton.LayoutOrder = orden
	boton.BackgroundColor3 = Color3.fromRGB(34, 34, 48)
	boton.Text = ""
	boton.ZIndex = 12
	local esquinas = Instance.new("UICorner")
	esquinas.CornerRadius = UDim.new(0.06, 0)
	esquinas.Parent = boton
	local nombre = etiqueta(boton, UDim2.fromScale(0.9, 0.2), UDim2.fromScale(0.05, 0.05), def.Nombre)
	nombre.ZIndex = 13
	local rol = etiqueta(boton, UDim2.fromScale(0.9, 0.12), UDim2.fromScale(0.05, 0.27), def.Rol)
	rol.ZIndex = 13
	rol.TextColor3 = Color3.fromRGB(230, 200, 110)
	local descripcion = etiqueta(boton, UDim2.fromScale(0.9, 0.5), UDim2.fromScale(0.05, 0.43), def.Descripcion)
	descripcion.ZIndex = 13
	descripcion.Font = Enum.Font.Gotham
	descripcion.TextWrapped = true
	boton.Activated:Connect(function()
		local respuesta = NetworkBridge.Client.Invoke("ElegirClase", id)
		if respuesta.Success then
			selector.Visible = false
			Avisos.Mostrar(`Ahora sos {def.Nombre}.`, "Oro")
		else
			Avisos.Mostrar(`No se pudo elegir la clase ({respuesta.ErrorCode}).`, "Error")
		end
	end)
	boton.Parent = grilla
end

-- El panel Personaje abre el selector (en pruebas se puede cambiar libremente;
-- fuera de pruebas el servidor solo deja elegir la primera vez).
EventosCliente.AbrirSelectorClase:Connect(function()
	selector.Visible = not selector.Visible
end)

local claseMostrada: any = false

local function revisarClase()
	local clase = jugador:GetAttribute("Clase")
	if clase == "SinClase" then
		selector.Visible = true
	elseif typeof(clase) == "string" then
		selector.Visible = false
	end
	-- Otra clase: otras habilidades y otras recargas (el servidor reenvía las largas).
	if clase ~= claseMostrada then
		claseMostrada = clase
		table.clear(cooldowns)
		ventanaHab.Visible = false
		if editando then
			cerrarEditor() -- otra clase, otras barras: lo elegido ya no vale
		end
		armarBarra()
	end
	refrescarRanuras()
end
jugador:GetAttributeChangedSignal("Clase"):Connect(revisarClase)
revisarClase()

------------------------------------------------------------------------
-- Estado del servidor
------------------------------------------------------------------------

NetworkBridge.Client.OnEvent("HabilidadEstado", function(estado: any)
	if typeof(estado) ~= "table" then
		return
	end
	if estado.Cancelado then
		casteo = nil
		return
	end
	local indice = estado.Indice
	if typeof(indice) ~= "number" then
		return
	end
	if typeof(estado.CasteoHasta) == "number" then
		casteo = {
			Hasta = estado.CasteoHasta,
			Nombre = if typeof(estado.Nombre) == "string" then estado.Nombre else "",
			Inicio = ahora(),
		}
		return
	end
	casteo = nil
	if typeof(estado.ListoEn) == "number" then
		cooldowns[indice] = estado.ListoEn
	end
	if typeof(estado.GcdHasta) == "number" then
		gcdHasta = estado.GcdHasta
	end
end)

------------------------------------------------------------------------
-- Actualización por frame
------------------------------------------------------------------------

local function duracionCooldown(r: Ranura): number
	if r.Tipo == "Parry" then
		return ClassConfig.CooldownParry
	elseif r.Tipo == "Pocion" then
		return GameConfig.Consumibles.CooldownPociones
	end
	local def = claseActual()
	local hab = def and def.Habilidades[r.Indice]
	return if hab then hab.Cooldown else 1
end

local function listoEn(r: Ranura): number
	if r.Tipo == "Habilidad" then
		return math.max(cooldowns[r.Indice] or 0, gcdHasta)
	elseif r.Tipo == "Parry" then
		return cooldowns[0] or 0
	elseif r.Tipo == "Pocion" then
		return if r.ItemId and pocionConRecarga(r.ItemId) then pocionLista else 0
	end
	return 0
end

local function formatoSegundos(s: number): string
	return if s >= 60 then `{math.ceil(s / 60)}m` elseif s >= 1 then tostring(math.ceil(s)) else ""
end

local function dibujarRecarga(r: Ranura, t: number)
	local restante = listoEn(r) - t
	local texto = ""
	if restante > 0 then
		local total = math.max(duracionCooldown(r), restante)
		fijarRecarga(r, restante / total)
		texto = formatoSegundos(restante)
	elseif r.Velo.Visible then
		fijarRecarga(r, 0)
	end
	if texto ~= r.UltimoTexto then
		r.UltimoTexto = texto
		r.Cuenta.Text = texto
	end
end

-- Últimos valores dibujados en el marco del jugador.
local visto: { [string]: any } = {}

RunService.RenderStepped:Connect(function()
	local t = ahora()

	-- Vida, maná y experiencia propios. Corre en cada frame: los textos solo se
	-- rearman cuando cambia el valor (así no se crea un string por frame).
	local personaje = jugador.Character
	local h = personaje and personaje:FindFirstChildOfClass("Humanoid")
	if h and h.MaxHealth > 0 then
		local vida, vidaMax = math.floor(h.Health), math.floor(h.MaxHealth)
		if vida ~= visto.Vida or vidaMax ~= visto.VidaMax then
			visto.Vida, visto.VidaMax = vida, vidaMax
			barraVida.Size = UDim2.fromScale(math.clamp(h.Health / h.MaxHealth, 0, 1), 1)
			textoVida.Text = `{vida} / {vidaMax}`
		end
	end
	local mana = jugador:GetAttribute("Mana")
	local manaMax = jugador:GetAttribute("ManaMax")
	if
		typeof(mana) == "number"
		and typeof(manaMax) == "number"
		and manaMax > 0
		and (mana ~= visto.Mana or manaMax ~= visto.ManaMax)
	then
		visto.Mana, visto.ManaMax = mana, manaMax
		barraMana.Size = UDim2.fromScale(math.clamp(mana / manaMax, 0, 1), 1)
		textoMana.Text = `{mana} / {manaMax}`
	end
	local nivel = EstadoCliente.Get("Nivel")
	local xp = EstadoCliente.Get("Experiencia")
	if typeof(nivel) == "number" and typeof(xp) == "number" and (nivel ~= visto.Nivel or xp ~= visto.Xp) then
		visto.Nivel, visto.Xp = nivel, xp
		local cfg = GameConfig.Progresion
		if nivel >= cfg.NivelMaximo then
			barraXp.Size = UDim2.fromScale(1, 1)
			textoXp.Text = "Nivel máximo"
		else
			local necesaria = math.floor(cfg.XpBase * nivel ^ cfg.XpExponente)
			barraXp.Size = UDim2.fromScale(math.clamp(xp / math.max(1, necesaria), 0, 1), 1)
			textoXp.Text = `{xp} / {necesaria} XP`
		end
		textoNivel.Text = tostring(nivel)
	end
	local def = claseActual()
	local clase = jugador:GetAttribute("Clase")
	local bando = jugador:GetAttribute("Bando")
	if clase ~= visto.Clase or bando ~= visto.Bando then
		visto.Clase, visto.Bando = clase, bando
		barraMana.BackgroundColor3 = if def and def.ColorRecurso then def.ColorRecurso else COLOR_MANA
		tituloJugador.Text = `{jugador.DisplayName} · {if def then def.Nombre else "Sin clase"}`
		local colorBando = if typeof(bando) == "string" then (GameConfig.Bandos.Colores :: any)[bando] else nil
		bordeRetrato.Color = if colorBando then colorBando else Color3.new(1, 1, 1)
	end

	-- Objetivo.
	if objetivo and not combatienteVivo(objetivo) then
		seleccionar(nil)
	end
	local o = objetivo
	marcoObjetivo.Visible = o ~= nil
	if o then
		local ho = o:FindFirstChildOfClass("Humanoid")
		if ho and ho.MaxHealth > 0 then
			barraObjetivo.Size = UDim2.fromScale(math.clamp(ho.Health / ho.MaxHealth, 0, 1), 1)
			textoObjetivo.Text = `{math.floor(ho.Health)} / {math.floor(ho.MaxHealth)}`
		end
		barraObjetivo.BackgroundColor3 = if relacionObjetivo == "Enemigo"
			then COLOR_ENEMIGO
			elseif relacionObjetivo == "Neutral" then COLOR_NEUTRAL
			else COLOR_VIDA
		tituloObjetivo.Text = `{o:GetAttribute("NombreCombate") or o.Name}  ·  Nv. {o:GetAttribute("Nivel") or "?"}`
		local efectos = o:GetAttribute("Efectos")
		local texto = if typeof(efectos) == "string" then efectos else ""
		if texto ~= efectosMostrados then
			dibujarEfectos(texto)
		end
		for _, chip in chips do
			local resta = chip.Hasta - t
			chip.Texto.Text = if resta > 0 then `{chip.Nombre} {formatoSegundos(resta)}` else chip.Nombre
			chip.Marco.Visible = resta > 0
		end
	elseif efectosMostrados ~= "" then
		dibujarEfectos("")
	end

	-- Casteo.
	local c = casteo
	if c and t < c.Hasta then
		marcoCasteo.Visible = true
		local total = math.max(0.01, c.Hasta - c.Inicio)
		barraCasteo.Size = UDim2.fromScale(math.clamp((t - c.Inicio) / total, 0, 1), 1)
		textoCasteo.Text = c.Nombre
	else
		marcoCasteo.Visible = false
	end

	-- Recargas (barrido circular + segundos). El texto solo se reescribe
	-- cuando cambia lo que se muestra; las filas extra ocultas no existen y
	-- las vacías no se miran. La recarga es por habilidad (cooldowns[indice]):
	-- una tarjeta repetida muestra el mismo contador.
	for _, r in ranuras do
		dibujarRecarga(r, t)
	end
	if barrasExtra.Visible then
		for _, r in tarjetasExtra do
			if r.Indice > 0 or r.Tipo == "Pocion" then
				dibujarRecarga(r, t)
			end
		end
	end
end)

-- Con la mira, el marco de objetivo muestra al combatiente que tengas en la mira
-- (se mantiene el último hasta que apuntes a otro).
task.spawn(function()
	while true do
		task.wait(0.15)
		if Apuntado.Activo and not Apuntado.Libre then
			local modelo = Apuntado.ModeloEnMira()
			if modelo and modelo ~= jugador.Character and modelo ~= objetivo and combatienteVivo(modelo) then
				seleccionar(modelo)
			end
		end
	end
end)

------------------------------------------------------------------------
-- QA en Studio (22/12): arrastrar entre Habilidades (K) y las barras por el
-- MISMO camino del código (iniciarArrastre → pasoArrastre → soltarArrastre,
-- con la geometría real de la pantalla y el pedido real al servidor). No
-- existe fuera de Studio. Lo único que no cubre es el puntero físico.
------------------------------------------------------------------------
if RunService:IsStudio() then
	local function centro(g: GuiObject): (number, number)
		local p, t = g.AbsolutePosition, g.AbsoluteSize
		return p.X + t.X / 2, p.Y + t.Y / 2
	end
	local function casilla(fila: number, slot: number): Ranura?
		for _, r in tarjetasDeBarras() do
			if r.Fila == fila and r.Slot == slot then
				return r
			end
		end
		return nil
	end
	-- Recorrido de 8 pasos desde (x0, y0) hasta (x1, y1) y soltar.
	local function gesto(origen: OrigenArrastre, x0: number, y0: number, x1: number, y1: number): boolean
		if not iniciarArrastre(origen, x0, y0, "QA") then
			return false
		end
		for i = 1, 8 do
			pasoArrastre(origen, x0 + (x1 - x0) * i / 8, y0 + (y1 - y0) * i / 8)
			task.wait()
		end
		soltarArrastre(x1, y1, false)
		return true
	end
	local qa = Instance.new("BindableFunction")
	qa.Name = "QABarras"
	qa.OnInvoke = function(accion: string, a: any, b: any, c: any): any
		if accion == "Preparar" then
			abrirEditor()
			ventanaHab.Visible = true
			task.wait(0.3)
			-- Compacta y centrada: K no tapa la barra de abajo.
			VentanaManager.Accion("Habilidades", "Preset:Compacto")
			task.wait(0.3)
			return { Editando = editando, K = ventanaHab.Visible }
		elseif accion == "Bloquear" then
			cerrarEditor()
			return { Editando = editando }
		elseif accion == "Abrir" then
			abrirEditor()
			ventanaHab.Visible = true
			task.wait(0.3)
			VentanaManager.Accion("Habilidades", "Preset:Compacto")
			task.wait(0.3)
			return { Editando = editando }
		elseif accion == "Casillas" then
			-- Las casillas de la fila 1 que se ven y no quedan bajo K.
			local lista = {}
			for _, r in tarjetasDeBarras() do
				if r.Fila == 1 and r.Boton.Visible then
					local x, y = centro(r.Boton)
					table.insert(lista, { Slot = r.Slot, SkillId = r.SkillId or "", BajoK = tarjetaEn(x, y) == nil })
				end
			end
			return lista
		elseif accion == "Casilla" then
			local r = casilla(a, b)
			return if r then (r.SkillId or "") else nil
		elseif accion == "Catalogo" then
			local ids = {}
			for _, f in listaHab:GetChildren() do
				local id = f:GetAttribute("SkillId")
				if typeof(id) == "string" then
					table.insert(ids, id)
				end
			end
			table.sort(ids)
			return ids
		elseif accion == "CatalogoA" or accion == "CatalogoAK" then
			-- a = SkillId; b, c = fila y casilla de destino (CatalogoA).
			local fila: GuiObject? = nil
			for _, f in listaHab:GetChildren() do
				if f:IsA("GuiObject") and f:GetAttribute("SkillId") == a then
					fila = f
				end
			end
			if not fila then
				return { Error = "sin fila en K" }
			end
			local x0, y0 = centro(fila)
			local x1, y1 = centro(ventanaHab)
			if accion == "CatalogoA" then
				local r = casilla(b, c)
				if not r then
					return { Error = "sin casilla" }
				end
				x1, y1 = centro(r.Boton)
			end
			return { Empezo = gesto({ Tipo = "Catalogo", SkillId = a }, x0, y0, x1, y1) }
		elseif accion == "TarjetaAK" then
			local r = casilla(a, b)
			if not r or not r.SkillId then
				return { Error = "casilla vacía" }
			end
			local x0, y0 = centro(r.Boton)
			local x1, y1 = centro(ventanaHab)
			return { Empezo = gesto({ Tipo = "Tarjeta", Fila = a, Slot = b, SkillId = r.SkillId }, x0, y0, x1, y1) }
		end
		return nil
	end
	qa.Parent = jugador
end
