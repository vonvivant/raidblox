--!strict
-- IconosHabilidad: los íconos de las habilidades del Profeta y de los efectos
-- que se ven en la ventana de buffs recibidos, sin imágenes subidas.
--   * Se dibujan en vector fuera del juego (tools/iconos) y sus píxeles viajan
--     en IconosDatos; el cliente los arma con EditableImage (uno por
--     habilidad, compartido por todas las tarjetas que lo muestran).
--   * Si EditableImage no está disponible (un juego publicado sin la opción
--     de las APIs de imagen), cae al ícono simple de siempre: degradé, borde,
--     anillo y símbolo.
--
-- Solo presentación: no decide nada. Lo usan la ventana de Habilidades (K),
-- las tarjetas de las barras y BuffsRecibidosUI.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AssetService = game:GetService("AssetService")

local IconosDatos = require(script.Parent.IconosDatos)
local ProfetaConfig = require(ReplicatedStorage.Configs.ProfetaConfig)

local IconosHabilidad = {}

export type Icono = { Glifo: string, A: Color3, B: Color3 }

local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Paletas por tipo de efecto.
local ROJO = { c(255, 120, 80), c(120, 20, 20) }
local AZUL = { c(120, 190, 255), c(20, 40, 110) }
local VERDE = { c(140, 255, 160), c(20, 90, 40) }
local ORO = { c(255, 225, 130), c(140, 90, 10) }
local VIOLETA = { c(210, 150, 255), c(60, 20, 110) }
local CIAN = { c(140, 255, 245), c(10, 80, 100) }
local GRIS = { c(220, 220, 230), c(60, 60, 80) }
local OSCURO = { c(170, 120, 255), c(20, 10, 40) }

local function i(glifo: string, paleta: { Color3 }): Icono
	return { Glifo = glifo, A = paleta[1], B = paleta[2] }
end

local POR_ID: { [string]: Icono } = {
	PROFETA_001 = i("ᚱ", AZUL),
	PROFETA_002 = i("⚔", ROJO),
	PROFETA_003 = i("✦", VIOLETA),
	PROFETA_004 = i("⛨", GRIS),
	PROFETA_005 = i("◈", AZUL),
	PROFETA_006 = i("➶", CIAN),
	PROFETA_007 = i("◎", ORO),
	PROFETA_008 = i("♥", VERDE),
	PROFETA_009 = i("⚔", ORO),
	PROFETA_010 = i("⛨", ORO),
	PROFETA_011 = i("✧", VIOLETA),
	PROFETA_012 = i("»", CIAN),
	PROFETA_013 = i("☯", AZUL),
	PROFETA_014 = i("❖", CIAN),
	PROFETA_015 = i("⚒", ROJO),
	PROFETA_016 = i("✺", VIOLETA),
	PROFETA_017 = i("♛", ROJO),
	PROFETA_018 = i("♛", VIOLETA),
	PROFETA_019 = i("⛫", GRIS),
	PROFETA_020 = i("❀", VERDE),
	PROFETA_021 = i("☼", ORO),
	PROFETA_022 = i("✠", ORO),
	PROFETA_023 = i("☥", VERDE),
	PROFETA_024 = i("☉", VIOLETA),
	PROFETA_025 = i("✪", ORO),
	PROFETA_026 = i("♔", ROJO),
	PROFETA_027 = i("✚", GRIS),
	PROFETA_028 = i("✶", AZUL),
	PROFETA_029 = i("∞", VIOLETA),
	PROFETA_030 = i("♕", ORO),
	-- Bendiciones de 10 min
	PROFETA_031 = i("⚔", ROJO), -- Might
	PROFETA_032 = i("⛨", GRIS), -- Shield
	PROFETA_033 = i("➳", CIAN), -- Wind Walk
	PROFETA_034 = i("◉", AZUL), -- Concentration
	PROFETA_035 = i("⌖", ROJO), -- Focus
	PROFETA_036 = i("☊", VIOLETA), -- Mental Shield
	PROFETA_037 = i("≈", CIAN), -- Kiss of Eva
	PROFETA_038 = i("✚", VERDE), -- Regeneration
	PROFETA_039 = i("☂", AZUL), -- Resist Aqua
	PROFETA_040 = i("✴", VIOLETA), -- Acumen
	PROFETA_041 = i("⚡", ORO), -- Haste
	PROFETA_042 = i("☠", OSCURO), -- Death Whisper
	PROFETA_043 = i("⊕", ORO), -- Guidance
	PROFETA_044 = i("♥", ROJO), -- Bless the Body
	PROFETA_045 = i("♦", AZUL), -- Bless the Soul
	PROFETA_046 = i("☄", ROJO), -- Berserker Spirit
	PROFETA_047 = i("❂", VIOLETA), -- Magic Barrier
	PROFETA_048 = i("➹", VERDE), -- Agility
	PROFETA_049 = i("✜", ROJO), -- Invigor
	PROFETA_050 = i("✙", VERDE), -- Vitalize
	PROFETA_051 = i("⌂", ORO), -- Return
	PROFETA_052 = i("♨", ROJO), -- Resist Fire
	PROFETA_053 = i("༄", CIAN), -- Resist Wind
	PROFETA_054 = i("☣", VERDE), -- Resist Poison
	PROFETA_055 = i("⚡", GRIS), -- Resist Shock
	PROFETA_056 = i("✝", ORO), -- Holy Weapon
	PROFETA_057 = i("⚔", ORO), -- Greater Might
	PROFETA_058 = i("⛨", ORO), -- Greater Shield
	PROFETA_059 = i("✥", CIAN), -- Elemental Protection
	PROFETA_060 = i("✡", VIOLETA), -- Arcane Protection
	PROFETA_061 = i("☩", ORO), -- Divine Protection
	PROFETA_062 = i("⤺", ROJO), -- Counter Critical
}

local COLOR_CATEGORIA: { [number]: Color3 } = {
	c(150, 150, 190),
	c(80, 150, 255),
	c(180, 90, 255),
	c(255, 190, 60),
	c(120, 220, 255),
}

-- Nombre visible -> id (la ventana de buffs recibe nombres).
local POR_NOMBRE: { [string]: string } = {}
local CATEGORIA: { [string]: number } = {}
for _, h in ProfetaConfig.Habilidades do
	POR_NOMBRE[h.Nombre] = h.Id
	CATEGORIA[h.Id] = h.Categoria or 1
end

-- Base64 -> buffer.
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local VALOR: { [number]: number } = {}
for k = 1, #B64 do
	VALOR[string.byte(B64, k)] = k - 1
end

local function decodificar(texto: string): buffer
	local largo = #texto
	local relleno = 0
	if string.sub(texto, -2) == "==" then
		relleno = 2
	elseif string.sub(texto, -1) == "=" then
		relleno = 1
	end
	local salida = buffer.create(largo // 4 * 3 - relleno)
	local o = 0
	for k = 1, largo, 4 do
		local a = VALOR[string.byte(texto, k)] or 0
		local b = VALOR[string.byte(texto, k + 1)] or 0
		local c3 = VALOR[string.byte(texto, k + 2)] or 0
		local d = VALOR[string.byte(texto, k + 3)] or 0
		local n = a * 262144 + b * 4096 + c3 * 64 + d
		for _, v in { n // 65536, (n // 256) % 256, n % 256 } do
			if o < buffer.len(salida) then
				buffer.writeu8(salida, o, v)
				o += 1
			end
		end
	end
	return salida
end

local LADO = 64
local imagenes: { [string]: EditableImage | false } = {}
local sinImagenes = false

-- La imagen de un ícono (armada una vez). nil si no hay píxeles o no se
-- puede usar EditableImage.
local function imagenDe(id: string): EditableImage?
	if sinImagenes then
		return nil
	end
	local hecha = imagenes[id]
	if hecha == false then
		return nil
	elseif hecha then
		return hecha :: EditableImage
	end
	local texto = IconosDatos[id]
	if not texto then
		imagenes[id] = false
		return nil
	end
	local ok, img = pcall(function(): EditableImage
		local datos = decodificar(texto)
		local n = buffer.readu8(datos, 0) + 1
		local base = 1 + n * 4
		local pixeles = buffer.create(LADO * LADO * 4)
		for k = 0, LADO * LADO - 1 do
			local color = buffer.readu8(datos, base + k)
			buffer.writeu32(pixeles, k * 4, buffer.readu32(datos, 1 + color * 4))
		end
		local e = AssetService:CreateEditableImage({ Size = Vector2.new(LADO, LADO) })
		e:WritePixelsBuffer(Vector2.zero, Vector2.new(LADO, LADO), pixeles)
		return e
	end)
	if ok and img then
		imagenes[id] = img
		return img
	end
	-- Una vez que falla (APIs de imagen apagadas), no se vuelve a intentar.
	sinImagenes = true
	warn(`[Iconos] sin EditableImage, se usan los íconos simples: {tostring(img)}`)
	return nil
end

function IconosHabilidad.Tiene(id: string): boolean
	return POR_ID[id] ~= nil
end

-- Id de la habilidad del Profeta con ese nombre (o con ese nombre seguido de
-- ": etiqueta", como el Legado). nil si no es del Profeta.
function IconosHabilidad.IdPorNombre(nombre: string): string?
	local exacto = POR_NOMBRE[nombre]
	if exacto then
		return exacto
	end
	local base = string.match(nombre, "^(.-):")
	return if base then POR_NOMBRE[base] else nil
end

-- Dibuja el ícono dentro de `padre`, ocupándolo entero (detrás de lo que ya
-- tenga: ZIndex 0). Devuelve el marco o nil si no hay ícono para ese id.
function IconosHabilidad.Pintar(padre: GuiObject, id: string): GuiObject?
	local d = POR_ID[id]
	if not d then
		return nil
	end
	local viejo = padre:FindFirstChild("Icono")
	if viejo then
		viejo:Destroy()
	end
	local img = imagenDe(id)
	if img then
		local foto = Instance.new("ImageLabel")
		foto.Name = "Icono"
		foto.Size = UDim2.fromScale(1, 1)
		foto.BackgroundTransparency = 1
		foto.ZIndex = 0
		foto.Active = false
		foto.ScaleType = Enum.ScaleType.Fit
		foto.ImageContent = Content.fromObject(img)
		foto:SetAttribute("Fuente", "Pixeles")
		foto.Parent = padre
		return foto :: any
	end
	local marco = Instance.new("Frame")
	marco.Name = "Icono"
	marco:SetAttribute("Fuente", "Simple")
	marco.Size = UDim2.fromScale(1, 1)
	marco.BackgroundColor3 = Color3.new(1, 1, 1)
	marco.BorderSizePixel = 0
	marco.ZIndex = 0
	marco.Active = false
	local esquinas = Instance.new("UICorner")
	esquinas.CornerRadius = UDim.new(0.18, 0)
	esquinas.Parent = marco
	local degrade = Instance.new("UIGradient")
	degrade.Color = ColorSequence.new(d.A, d.B)
	degrade.Rotation = 45
	degrade.Parent = marco
	local borde = Instance.new("UIStroke")
	borde.Color = COLOR_CATEGORIA[CATEGORIA[id] or 1] or COLOR_CATEGORIA[1]
	borde.Thickness = 2
	borde.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	borde.Parent = marco
	-- Anillo de runas: un círculo translúcido detrás del símbolo.
	local anillo = Instance.new("Frame")
	anillo.Name = "Anillo"
	anillo.AnchorPoint = Vector2.new(0.5, 0.5)
	anillo.Position = UDim2.fromScale(0.5, 0.5)
	anillo.Size = UDim2.fromScale(0.78, 0.78)
	anillo.BackgroundTransparency = 1
	anillo.ZIndex = 0
	local redondo = Instance.new("UICorner")
	redondo.CornerRadius = UDim.new(1, 0)
	redondo.Parent = anillo
	local trazo = Instance.new("UIStroke")
	trazo.Color = Color3.new(1, 1, 1)
	trazo.Transparency = 0.55
	trazo.Thickness = 1.5
	trazo.Parent = anillo
	anillo.Parent = marco
	local glifo = Instance.new("TextLabel")
	glifo.Name = "Glifo"
	glifo.BackgroundTransparency = 1
	glifo.AnchorPoint = Vector2.new(0.5, 0.5)
	glifo.Position = UDim2.fromScale(0.5, 0.5)
	glifo.Size = UDim2.fromScale(0.72, 0.72)
	glifo.Text = d.Glifo
	glifo.TextScaled = true
	glifo.Font = Enum.Font.GothamBold
	glifo.TextColor3 = Color3.new(1, 1, 1)
	glifo.TextStrokeTransparency = 0.4
	glifo.ZIndex = 0
	glifo.Parent = marco
	marco.Parent = padre
	return marco
end

-- Ícono genérico de un efecto que no es del Profeta: iniciales y color
-- según sea bueno o malo.
function IconosHabilidad.PintarGenerico(padre: GuiObject, nombre: string, bueno: boolean): Frame
	local viejo = padre:FindFirstChild("Icono")
	if viejo then
		viejo:Destroy()
	end
	local marco = Instance.new("Frame")
	marco.Name = "Icono"
	marco.Size = UDim2.fromScale(1, 1)
	marco.BackgroundColor3 = Color3.new(1, 1, 1)
	marco.BorderSizePixel = 0
	marco.ZIndex = 0
	local esquinas = Instance.new("UICorner")
	esquinas.CornerRadius = UDim.new(0.18, 0)
	esquinas.Parent = marco
	local degrade = Instance.new("UIGradient")
	degrade.Color = if bueno
		then ColorSequence.new(c(120, 220, 140), c(20, 70, 40))
		else ColorSequence.new(c(240, 110, 110), c(80, 15, 15))
	degrade.Rotation = 45
	degrade.Parent = marco
	local texto = Instance.new("TextLabel")
	texto.BackgroundTransparency = 1
	texto.Size = UDim2.fromScale(1, 1)
	local limpio = string.gsub(nombre, "[^%a]", "")
	texto.Text = string.upper(string.sub(limpio, 1, 2))
	texto.TextScaled = true
	texto.Font = Enum.Font.GothamBold
	texto.TextColor3 = Color3.new(1, 1, 1)
	texto.ZIndex = 0
	texto.Parent = marco
	marco.Parent = padre
	return marco
end

return IconosHabilidad
