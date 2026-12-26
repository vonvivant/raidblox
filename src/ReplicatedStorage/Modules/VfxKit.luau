--!strict
-- VfxKit: piezas para armar efectos visuales de calidad en el CLIENTE
-- (docs/vfx.md). Todo lo que crea es local, sin colisión ni consultas, y se
-- limpia solo.
--
-- * Un solo Heartbeat mueve proyectiles, sigue personajes y anima lo que no se
--   puede expresar con TweenService. Nada de una conexión por efecto.
-- * Presupuesto: un tope de piezas vivas y una distancia máxima a la cámara.
--   Lejos o con el tope lleno, un efecto se dibuja reducido o no se dibuja.
-- * Calidad: sale de la calidad gráfica del jugador (y baja en celular). Escala
--   la cantidad de partículas, no los tiempos: el efecto se lee igual.
-- * Texturas: las que trae Roblox (rbxasset://) y, si están cargadas, las del
--   paquete propio (VfxElementalConfig.Texturas, assets/vfx).
--
-- Solo visual: el daño y los tiempos los decide el servidor.

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local VfxKit = {}

VfxKit.Tex = {
	Fuego = "rbxasset://textures/particles/fire_main.dds",
	Brasas = "rbxasset://textures/particles/fire_sparks_main.dds",
	Humo = "rbxasset://textures/particles/smoke_main.dds",
	HumoDenso = "rbxasset://textures/particles/explosion01_smoke_main.dds",
	Nucleo = "rbxasset://textures/particles/explosion01_core_main.dds",
	Implosion = "rbxasset://textures/particles/explosion01_implosion_main.dds",
	Onda = "rbxasset://textures/particles/explosion01_shockwave_main.dds",
	Chispas = "rbxasset://textures/particles/sparkles_main.dds",
	Brillo = "rbxasset://textures/particles/forcefield_glow_main.dds",
	Vortice = "rbxasset://textures/particles/forcefield_vortex_main.dds",
	Cuadro = "rbxasset://textures/particles/SquareParticle.png",
}

------------------------------------------------------------------------
-- Calidad y presupuesto
------------------------------------------------------------------------

local MAX_PIEZAS = 900
local DISTANCIA_MAX = 320
local piezasVivas = 0

local carpeta: Folder? = nil
function VfxKit.Carpeta(): Folder
	local c = carpeta
	if c and c.Parent then
		return c
	end
	local nueva = Instance.new("Folder")
	nueva.Name = "VfxLocal"
	nueva.Parent = Workspace
	carpeta = nueva
	return nueva
end

local calidadCache = 1
local calidadHasta = 0
-- 0.35..1: cuánto de cada efecto se dibuja.
function VfxKit.Calidad(): number
	local t = os.clock()
	if t < calidadHasta then
		return calidadCache
	end
	calidadHasta = t + 5
	local q = 1
	local ok, nivel = pcall(function()
		return UserSettings().GameSettings.SavedQualityLevel
	end)
	if ok and nivel ~= Enum.SavedQualitySetting.Automatic then
		local n = tonumber(string.match(tostring(nivel), "(%d+)$")) or 10
		q = math.clamp(n / 10, 0.35, 1)
	end
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		q = math.min(q, 0.6)
	end
	calidadCache = q
	return q
end

-- Factor 0..1 por distancia a la cámara (0 = no dibujar).
function VfxKit.Cercania(pos: Vector3): number
	local cam = Workspace.CurrentCamera
	if not cam then
		return 1
	end
	local d = (cam.CFrame.Position - pos).Magnitude
	if d > DISTANCIA_MAX then
		return 0
	end
	if piezasVivas > MAX_PIEZAS then
		return 0
	end
	return if d < 120 then 1 else math.clamp(1 - (d - 120) / (DISTANCIA_MAX - 120), 0.2, 1)
end

-- Cantidad de partículas escalada por calidad y cercanía.
function VfxKit.N(base: number, pos: Vector3?): number
	local f = VfxKit.Calidad() * (if pos then VfxKit.Cercania(pos) else 1)
	return math.max(0, math.floor(base * f + 0.5))
end

-- Registra una pieza viva y la destruye a los `vida` segundos. `peso`: cuántas
-- piezas cuenta para el presupuesto (un rayo son muchas).
function VfxKit.Vida(inst: Instance, vida: number, peso: number?)
	local p = peso or 1
	piezasVivas += p
	local contada = true
	inst.Destroying:Connect(function()
		if contada then
			contada = false
			piezasVivas -= p
		end
	end)
	Debris:AddItem(inst, vida)
end

------------------------------------------------------------------------
-- Bucle único
------------------------------------------------------------------------

-- Cada tarea devuelve false cuando terminó.
type Tarea = (dt: number) -> boolean
local tareas: { Tarea } = {}

local avisados: { [string]: boolean } = {}
RunService.Heartbeat:Connect(function(dt: number)
	local i = 1
	while i <= #tareas do
		local ok, sigue = pcall(tareas[i], dt)
		if ok and sigue then
			i += 1
		else
			if not ok then
				-- Un error en un efecto no corta los demás, pero se avisa (una vez).
				local m = tostring(sigue)
				if not avisados[m] then
					avisados[m] = true
					warn(`[VfxKit] error en un efecto: {m}`)
				end
			end
			-- Quitar sin cortar el orden: cambia por la última.
			tareas[i] = tareas[#tareas]
			tareas[#tareas] = nil
		end
	end
end)

function VfxKit.Cada(fn: Tarea)
	table.insert(tareas, fn)
end

-- Llama fn(t) con t de 0 a 1 durante `segundos`; alTerminar al final.
function VfxKit.Durante(segundos: number, fn: (t: number) -> (), alTerminar: (() -> ())?)
	local pasado = 0
	VfxKit.Cada(function(dt: number): boolean
		pasado += dt
		local t = math.clamp(pasado / segundos, 0, 1)
		fn(t)
		if t >= 1 then
			if alTerminar then
				alTerminar()
			end
			return false
		end
		return true
	end)
end

------------------------------------------------------------------------
-- Piezas básicas
------------------------------------------------------------------------

function VfxKit.Tween(
	obj: Instance,
	segundos: number,
	props: { [string]: any },
	estilo: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
): Tween
	local tw = TweenService:Create(
		obj,
		TweenInfo.new(segundos, estilo or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out),
		props
	)
	tw:Play()
	return tw
end

-- Parte decorativa: anclada, sin colisión, sin sombra.
function VfxKit.Parte(tam: Vector3, color: Color3, material: Enum.Material?, forma: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Locked = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = material or Enum.Material.Neon
	p.Color = color
	p.Size = tam
	p.Shape = forma or Enum.PartType.Block
	return p
end

-- Ancla invisible para colgar emisores, luces y adjuntos.
function VfxKit.Ancla(cf: CFrame, vida: number): Part
	local p = VfxKit.Parte(Vector3.one * 0.2, Color3.new(1, 1, 1))
	p.Transparency = 1
	p.CFrame = cf
	p.Parent = VfxKit.Carpeta()
	VfxKit.Vida(p, vida)
	return p
end

export type Particulas = {
	Textura: string,
	Color: ColorSequence | Color3,
	Tamano: NumberSequence | number,
	Transparencia: NumberSequence?,
	Vida: NumberRange,
	Velocidad: NumberRange?,
	Dispersion: Vector2?,
	Rotacion: NumberRange?,
	Giro: NumberRange?,
	Aceleracion: Vector3?,
	Arrastre: number?,
	Luz: number?, -- LightEmission
	Brillo: number?, -- Brightness
	Sombra: number?, -- LightInfluence
	Forma: Enum.ParticleEmitterShape?,
	Estilo: Enum.ParticleEmitterShapeStyle?,
	Direccion: Enum.NormalId?,
	Orientacion: Enum.ParticleOrientation?,
	Mundo: boolean?, -- LockedToPart = false
	Ritmo: number?, -- Rate (si está encendido)
	Profundidad: number?, -- ZOffset
	Flipbook: { Disposicion: Enum.ParticleFlipbookLayout, Modo: Enum.ParticleFlipbookMode, Cuadros: number }?,
	Squash: NumberSequence?,
	Hacia: boolean?, -- las partículas van hacia el centro de la forma
}

local function secuenciaColor(c: ColorSequence | Color3): ColorSequence
	return if typeof(c) == "Color3" then ColorSequence.new(c) else c
end

local function secuenciaNum(n: NumberSequence | number): NumberSequence
	return if typeof(n) == "number" then NumberSequence.new(n) else n
end

function VfxKit.Emisor(padre: Instance, p: Particulas): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = p.Textura
	e.Color = secuenciaColor(p.Color)
	e.Size = secuenciaNum(p.Tamano)
	e.Transparency = p.Transparencia
		or NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.12, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
	e.Lifetime = p.Vida
	e.Speed = p.Velocidad or NumberRange.new(0)
	e.SpreadAngle = p.Dispersion or Vector2.new(180, 180)
	e.Rotation = p.Rotacion or NumberRange.new(0, 360)
	e.RotSpeed = p.Giro or NumberRange.new(-60, 60)
	e.Acceleration = p.Aceleracion or Vector3.zero
	e.Drag = p.Arrastre or 0
	e.LightEmission = p.Luz or 1
	e.Brightness = p.Brillo or 1
	e.LightInfluence = p.Sombra or 0
	e.Shape = p.Forma or Enum.ParticleEmitterShape.Box
	e.ShapeStyle = p.Estilo or Enum.ParticleEmitterShapeStyle.Volume
	e.EmissionDirection = p.Direccion or Enum.NormalId.Top
	e.Orientation = p.Orientacion or Enum.ParticleOrientation.FacingCamera
	e.LockedToPart = not p.Mundo
	e.ZOffset = p.Profundidad or 0
	if p.Squash then
		e.Squash = p.Squash
	end
	if p.Hacia then
		e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	end
	local fb = p.Flipbook
	if fb then
		e.FlipbookLayout = fb.Disposicion
		e.FlipbookMode = fb.Modo
		e.FlipbookFramerate = NumberRange.new(fb.Cuadros)
	end
	if p.Ritmo then
		e.Rate = p.Ritmo
		e.Enabled = true
	else
		e.Enabled = false
	end
	e.Parent = padre
	return e
end

-- Ráfaga de n partículas en un punto (o colgadas de `padre`).
function VfxKit.Rafaga(donde: Vector3 | BasePart | Attachment, p: Particulas, n: number)
	local padre: Instance
	local vidaMax = p.Vida.Max
	if typeof(donde) == "Vector3" then
		padre = VfxKit.Ancla(CFrame.new(donde), vidaMax + 0.2)
	else
		padre = donde
	end
	local e = VfxKit.Emisor(padre, p)
	local cantidad = VfxKit.N(n, if typeof(donde) == "Vector3" then donde else nil)
	if cantidad > 0 then
		e:Emit(cantidad)
	end
	Debris:AddItem(e, vidaMax + 0.2)
end

-- Emisor encendido durante `segundos` (después se apaga y se va).
function VfxKit.Chorro(padre: Instance, p: Particulas, segundos: number): ParticleEmitter
	local base = p.Ritmo or 20
	local pp = table.clone(p)
	pp.Ritmo = math.max(1, base * VfxKit.Calidad())
	local e = VfxKit.Emisor(padre, pp)
	task.delay(segundos, function()
		e.Enabled = false
	end)
	Debris:AddItem(e, segundos + p.Vida.Max + 0.2)
	return e
end

function VfxKit.Luz(
	padre: Instance,
	color: Color3,
	brillo: number,
	rango: number,
	segundos: number,
	sombras: boolean?
): PointLight
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = brillo
	l.Range = rango
	l.Shadows = sombras == true
	l.Parent = padre
	if segundos > 0 then
		VfxKit.Tween(l, segundos, { Brightness = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Debris:AddItem(l, segundos + 0.1)
	end
	return l
end

-- Destello de luz en un punto.
function VfxKit.Destello(pos: Vector3, color: Color3, brillo: number, rango: number, segundos: number)
	local a = VfxKit.Ancla(CFrame.new(pos), segundos + 0.2)
	VfxKit.Luz(a, color, brillo, rango, segundos)
end

-- Esfera que crece y se desvanece (núcleo de explosión, pulso de energía).
function VfxKit.Esfera(
	pos: Vector3,
	color: Color3,
	desde: number,
	hasta: number,
	segundos: number,
	material: Enum.Material?,
	transparencia: number?
): Part
	local p = VfxKit.Parte(Vector3.one * desde, color, material or Enum.Material.Neon, Enum.PartType.Ball)
	p.CFrame = CFrame.new(pos)
	p.Transparency = transparencia or 0.1
	p.Parent = VfxKit.Carpeta()
	VfxKit.Vida(p, segundos + 0.1)
	VfxKit.Tween(p, segundos, { Size = Vector3.one * hasta, Transparency = 1 }, Enum.EasingStyle.Quart)
	return p
end

export type OpcionesDisco = { Giro: number?, Alfa: number?, Luz: boolean?, Entrada: number?, Altura: number? }
export type OpcionesRayo = { Grosor: number?, Desvio: number?, Vida: number?, Parpadeos: number?, Ramas: number? }

-- Disco en el suelo con una textura arriba (onda, sello, grieta): crece,
-- gira y se desvanece.
function VfxKit.Disco(
	pos: Vector3,
	textura: string,
	color: Color3,
	desde: number,
	hasta: number,
	segundos: number,
	opciones: OpcionesDisco?
): Part
	local o: OpcionesDisco = opciones or ({} :: OpcionesDisco)
	local p = VfxKit.Parte(Vector3.new(desde, 0.05, desde), color)
	p.Transparency = 1
	p.CFrame = CFrame.new(pos + Vector3.new(0, o.Altura or 0.12, 0))
	local d = Instance.new("Decal")
	d.Texture = textura
	d.Face = Enum.NormalId.Top
	d.Color3 = color
	d.Transparency = if o.Entrada then 1 else (o.Alfa or 0)
	d.Parent = p
	p.Parent = VfxKit.Carpeta()
	VfxKit.Vida(p, segundos + 0.1)
	local entrada = o.Entrada or 0
	if entrada > 0 then
		VfxKit.Tween(d, entrada, { Transparency = o.Alfa or 0 })
	end
	VfxKit.Tween(p, segundos, { Size = Vector3.new(hasta, 0.05, hasta) }, Enum.EasingStyle.Quart)
	task.delay(math.max(entrada, segundos * 0.35), function()
		VfxKit.Tween(d, segundos * 0.65, { Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end)
	local giro = o.Giro or 0
	if giro ~= 0 then
		local base = p.CFrame
		VfxKit.Durante(segundos, function(t: number)
			if p.Parent then
				p.CFrame = CFrame.new(base.Position) * CFrame.Angles(0, giro * t * segundos, 0)
			end
		end)
	end
	if o.Luz then
		VfxKit.Luz(p, color, 2, hasta * 0.6, segundos)
	end
	return p
end

-- Anillo de onda expansiva vertical u horizontal, con su textura.
function VfxKit.Onda(pos: Vector3, color: Color3, radio: number, segundos: number, textura: string?)
	VfxKit.Disco(pos, textura or VfxKit.Tex.Onda, color, radio * 0.2, radio * 2.2, segundos, { Alfa = 0 })
end

------------------------------------------------------------------------
-- Haces, estelas y rayos
------------------------------------------------------------------------

function VfxKit.Adjunto(padre: BasePart, offset: Vector3?): Attachment
	local a = Instance.new("Attachment")
	a.Position = offset or Vector3.zero
	a.Parent = padre
	return a
end

export type OpcionesHaz = {
	Ancho: number?,
	AnchoFin: number?,
	Textura: string?,
	Velocidad: number?, -- TextureSpeed
	Largo: number?, -- TextureLength
	Curva: number?,
	Segmentos: number?,
	Luz: number?,
	Transparencia: NumberSequence?,
}

function VfxKit.Haz(a0: Attachment, a1: Attachment, color: ColorSequence | Color3, o: OpcionesHaz?): Beam
	local op: OpcionesHaz = o or ({} :: OpcionesHaz)
	local b = Instance.new("Beam")
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.Color = secuenciaColor(color)
	b.Width0 = op.Ancho or 1
	b.Width1 = op.AnchoFin or op.Ancho or 1
	b.Texture = op.Textura or VfxKit.Tex.Brillo
	b.TextureSpeed = op.Velocidad or 2
	b.TextureLength = op.Largo or 4
	b.TextureMode = Enum.TextureMode.Wrap
	b.LightEmission = op.Luz or 1
	b.LightInfluence = 0
	b.FaceCamera = true
	b.Segments = op.Segmentos or 20
	b.CurveSize0 = op.Curva or 0
	b.CurveSize1 = -(op.Curva or 0)
	b.Transparency = op.Transparencia or NumberSequence.new(0.1)
	b.Parent = a0
	return b
end

function VfxKit.Estela(
	parte: BasePart,
	color: ColorSequence | Color3,
	ancho: number,
	vida: number,
	textura: string?
): Trail
	local a0 = VfxKit.Adjunto(parte, Vector3.new(0, ancho / 2, 0))
	local a1 = VfxKit.Adjunto(parte, Vector3.new(0, -ancho / 2, 0))
	local t = Instance.new("Trail")
	t.Attachment0 = a0
	t.Attachment1 = a1
	t.Color = secuenciaColor(color)
	t.Lifetime = vida
	t.LightEmission = 1
	t.LightInfluence = 0
	t.FaceCamera = true
	t.MinLength = 0.05
	t.Texture = textura or VfxKit.Tex.Brillo
	t.TextureMode = Enum.TextureMode.Stretch
	t.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	t.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	t.Parent = parte
	return t
end

-- Rayo quebrado entre dos puntos: segmentos de neón con zigzag aleatorio, un
-- halo y un parpadeo (se rehace `parpadeos` veces). Ramas opcionales.
function VfxKit.Rayo(desde: Vector3, hasta: Vector3, color: Color3, nucleo: Color3, opciones: OpcionesRayo?)
	local o: OpcionesRayo = opciones or ({} :: OpcionesRayo)
	local grosor = o.Grosor or 0.25
	local vida = o.Vida or 0.25
	local parpadeos = o.Parpadeos or 3
	local largo = (hasta - desde).Magnitude
	if largo < 0.2 or VfxKit.Cercania((desde + hasta) / 2) <= 0 then
		return
	end
	local desvio = o.Desvio or math.clamp(largo * 0.12, 0.4, 4)
	local tramos = math.clamp(math.floor(largo / 3), 3, 12)
	local ramas = if VfxKit.Calidad() >= 0.6 then (o.Ramas or 0) else 0
	local modelo = Instance.new("Model")
	modelo.Name = "Rayo"
	modelo.Parent = VfxKit.Carpeta()
	VfxKit.Vida(modelo, vida + 0.15, tramos * 2)

	-- Las piezas se crean una sola vez y en cada parpadeo se reacomodan.
	local nucleos: { BasePart } = {}
	local halos: { BasePart } = {}
	local function pieza(i: number, g: number): (BasePart, BasePart)
		local existente = nucleos[i]
		if existente then
			return existente, halos[i]
		end
		local nuc = VfxKit.Parte(Vector3.new(g, g, 1), nucleo)
		nuc.Parent = modelo
		nucleos[i] = nuc
		local halo = VfxKit.Parte(Vector3.new(g * 3.2, g * 3.2, 1), color)
		halo.Transparency = 0.72
		halo.Parent = modelo
		halos[i] = halo
		return nuc, halo
	end
	local usadas = 0
	local function tramo(a: Vector3, b: Vector3, g: number)
		local seg = (b - a).Magnitude
		if seg < 0.05 then
			return
		end
		usadas += 1
		local nuc, halo = pieza(usadas, g)
		local cf = CFrame.lookAt((a + b) / 2, b)
		nuc.Size = Vector3.new(g, g, seg)
		nuc.CFrame = cf
		nuc.Transparency = 0
		halo.Size = Vector3.new(g * 3.2, g * 3.2, seg)
		halo.CFrame = cf
		halo.Transparency = 0.72
	end
	local function dibujar(a: Vector3, b: Vector3, n: number, g: number, d: number, nivel: number)
		local dir = b - a
		local cf = CFrame.lookAt(a, b)
		local prev = a
		for i = 1, n do
			local t = i / n
			local punto = a + dir * t
			if i < n then
				local off = (cf.RightVector * (math.random() * 2 - 1) + cf.UpVector * (math.random() * 2 - 1)) * d
				punto += off * math.sin(t * math.pi)
			end
			tramo(prev, punto, g)
			if nivel == 0 and ramas > 0 and i < n and math.random() < 0.2 then
				local lado = (cf.RightVector * (math.random() * 2 - 1) + cf.UpVector * (math.random() - 0.3)).Unit
				dibujar(punto, punto + lado * math.min(largo * 0.25, 5) + dir.Unit * 1.5, 2, g * 0.55, d * 0.5, 1)
			end
			prev = punto
		end
	end

	local hechos = 0
	local function rehacer()
		if not modelo.Parent then
			return
		end
		usadas = 0
		dibujar(desde, hasta, tramos, grosor, desvio, 0)
		-- Lo que sobró del parpadeo anterior (ramas que ya no están) se esconde.
		for i = usadas + 1, #nucleos do
			nucleos[i].Transparency = 1
			halos[i].Transparency = 1
		end
		hechos += 1
		if hechos < parpadeos then
			task.delay(vida / parpadeos, rehacer)
		else
			for _, p in nucleos do
				VfxKit.Tween(p, 0.12, { Transparency = 1 })
			end
			for _, p in halos do
				VfxKit.Tween(p, 0.12, { Transparency = 1 })
			end
		end
	end
	rehacer()
	local medio = VfxKit.Ancla(CFrame.new((desde + hasta) / 2), vida + 0.2)
	VfxKit.Luz(medio, color, 4, math.clamp(largo, 8, 40), vida + 0.1)
end

------------------------------------------------------------------------
-- Escombros, cámara y post-proceso
------------------------------------------------------------------------

-- Trozos que saltan con física local y se hunden.
function VfxKit.Escombros(
	pos: Vector3,
	n: number,
	color: Color3,
	material: Enum.Material,
	fuerza: number,
	tam: NumberRange?
)
	local cantidad = VfxKit.N(n, pos)
	local t = tam or NumberRange.new(0.4, 1.2)
	for _ = 1, cantidad do
		local s = t.Min + math.random() * (t.Max - t.Min)
		local p = VfxKit.Parte(Vector3.new(s, s * (0.6 + math.random() * 0.6), s), color, material)
		p.Anchored = false
		p.CanCollide = true
		p.Massless = true
		p.CFrame = CFrame.new(pos + Vector3.new(math.random() * 2 - 1, 0.5, math.random() * 2 - 1))
			* CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		p.Parent = VfxKit.Carpeta()
		local dir = Vector3.new(math.random() * 2 - 1, 0.8 + math.random() * 0.8, math.random() * 2 - 1).Unit
		p.AssemblyLinearVelocity = dir * fuerza * (0.6 + math.random() * 0.6)
		p.AssemblyAngularVelocity =
			Vector3.new(math.random() * 20 - 10, math.random() * 20 - 10, math.random() * 20 - 10)
		VfxKit.Vida(p, 2.6)
		task.delay(1.6, function()
			if p.Parent then
				p.Anchored = true
				VfxKit.Tween(p, 0.9, { Transparency = 1, Size = p.Size * 0.3 })
			end
		end)
	end
end

-- Sacudida de cámara para el jugador local, más fuerte cuanto más cerca.
local sacudidaHasta = 0
local sacudidaFuerza = 0
local camaraConectada = false
function VfxKit.Sacudir(pos: Vector3, fuerza: number, segundos: number, radio: number?)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local d = (cam.CFrame.Position - pos).Magnitude
	local r = radio or 60
	if d > r then
		return
	end
	local f = fuerza * (1 - d / r)
	sacudidaFuerza = math.max(sacudidaFuerza * math.clamp((sacudidaHasta - os.clock()), 0, 1), f)
	sacudidaHasta = math.max(sacudidaHasta, os.clock() + segundos)
	if camaraConectada then
		return
	end
	camaraConectada = true
	RunService:BindToRenderStep("VfxSacudida", Enum.RenderPriority.Camera.Value + 1, function()
		local resto = sacudidaHasta - os.clock()
		local c = Workspace.CurrentCamera
		if resto <= 0 or not c then
			RunService:UnbindFromRenderStep("VfxSacudida")
			camaraConectada = false
			return
		end
		local k = sacudidaFuerza * math.clamp(resto * 3, 0, 1)
		local t = os.clock() * 40
		c.CFrame = c.CFrame
			* CFrame.Angles(
				math.rad(math.noise(t, 0.3) * k),
				math.rad(math.noise(0.7, t) * k),
				math.rad(math.noise(t, t) * k * 0.4)
			)
	end)
end

-- Pulso de post-proceso local (Bloom y corrección de color), uno a la vez.
local postActivo = 0
function VfxKit.Pulso(color: Color3, intensidad: number, segundos: number, contraste: number?)
	if postActivo >= 2 or VfxKit.Calidad() < 0.5 then
		return
	end
	postActivo += 1
	local cc = Instance.new("ColorCorrectionEffect")
	cc.TintColor = Color3.new(1, 1, 1)
	cc.Brightness = 0
	cc.Contrast = 0
	cc.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0
	bloom.Size = 40
	bloom.Threshold = 0.8
	bloom.Parent = Lighting
	local tinte = Color3.new(1, 1, 1):Lerp(color, math.clamp(intensidad * 0.35, 0, 0.6))
	VfxKit.Tween(
		cc,
		segundos * 0.15,
		{ TintColor = tinte, Brightness = 0.08 * intensidad, Contrast = contraste or 0.1 }
	)
	VfxKit.Tween(bloom, segundos * 0.15, { Intensity = intensidad })
	task.delay(segundos * 0.2, function()
		VfxKit.Tween(cc, segundos * 0.8, { TintColor = Color3.new(1, 1, 1), Brightness = 0, Contrast = 0 })
		VfxKit.Tween(bloom, segundos * 0.8, { Intensity = 0 })
	end)
	task.delay(segundos + 0.1, function()
		cc:Destroy()
		bloom:Destroy()
		postActivo -= 1
	end)
end

-- Resplandor de un modelo (Highlight) que se apaga.
function VfxKit.Resplandor(modelo: Model, color: Color3, segundos: number, relleno: number?)
	local h = Instance.new("Highlight")
	h.FillColor = color
	h.OutlineColor = color
	h.FillTransparency = relleno or 0.5
	h.OutlineTransparency = 0.2
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Adornee = modelo
	h.Parent = VfxKit.Carpeta()
	VfxKit.Vida(h, segundos + 0.1)
	VfxKit.Tween(
		h,
		segundos,
		{ FillTransparency = 1, OutlineTransparency = 1 },
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.In
	)
	return h
end

------------------------------------------------------------------------
-- Modelos
------------------------------------------------------------------------

function VfxKit.Raiz(modelo: Model): BasePart?
	local r = modelo:FindFirstChild("HumanoidRootPart") or modelo.PrimaryPart
	return if r and r:IsA("BasePart") then r else nil
end

function VfxKit.Mano(modelo: Model): BasePart?
	local m = modelo:FindFirstChild("RightHand") or modelo:FindFirstChild("Right Arm")
	if m and m:IsA("BasePart") then
		return m
	end
	return VfxKit.Raiz(modelo)
end

function VfxKit.Pies(modelo: Model): Vector3?
	local r = VfxKit.Raiz(modelo)
	if not r then
		return nil
	end
	local h = modelo:FindFirstChildOfClass("Humanoid")
	local alto = if h then h.HipHeight + r.Size.Y / 2 else 3
	return r.Position - Vector3.new(0, alto, 0)
end

-- Mantiene una pieza sobre un modelo (con offset) mientras ambos existan.
function VfxKit.Seguir(parte: BasePart, modelo: Model, offset: CFrame?, segundos: number)
	local fin = os.clock() + segundos
	local off = offset or CFrame.identity
	VfxKit.Cada(function(): boolean
		local r = VfxKit.Raiz(modelo)
		if not parte.Parent or not r or os.clock() > fin then
			return false
		end
		parte.CFrame = CFrame.new(r.Position) * off
		return true
	end)
end

-- Proyectil: mueve `parte` desde `desde` hasta el objetivo (sigue al modelo
-- si se mueve) a `velocidad`, con una curva opcional; alLlegar(posición).
function VfxKit.Lanzar(
	parte: BasePart,
	desde: Vector3,
	objetivo: Model | Vector3,
	velocidad: number,
	alLlegar: (Vector3) -> (),
	curva: number?,
	giro: Vector3?
)
	local pos = desde
	local t0 = os.clock()
	local lateral = Vector3.new(math.random() * 2 - 1, math.random(), math.random() * 2 - 1).Unit * (curva or 0)
	local recorrido = 0
	local function destino(): Vector3?
		if typeof(objetivo) == "Vector3" then
			return objetivo
		end
		local r = VfxKit.Raiz(objetivo)
		return if r then r.Position else nil
	end
	local inicio = destino() or desde
	local total = math.max((inicio - desde).Magnitude, 0.1)
	VfxKit.Cada(function(dt: number): boolean
		local hacia = destino()
		if not parte.Parent or not hacia or os.clock() - t0 > 4 then
			if parte.Parent then
				parte:Destroy()
			end
			return false
		end
		local falta = hacia - pos
		local paso = velocidad * dt
		if falta.Magnitude <= paso then
			parte:Destroy()
			alLlegar(hacia)
			return false
		end
		pos += falta.Unit * paso
		recorrido += paso
		local arco = math.sin(math.clamp(recorrido / total, 0, 1) * math.pi)
		local cf = CFrame.lookAt(pos + lateral * arco, hacia)
		if giro then
			local t = os.clock() - t0
			cf *= CFrame.Angles(giro.X * t, giro.Y * t, giro.Z * t)
		end
		parte.CFrame = cf
		return true
	end)
end

return VfxKit
