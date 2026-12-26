--!strict
-- VfxMagoElemental: los efectos visuales de las 80 habilidades del Mago
-- Elemental (docs/vfx.md). Todo es local y solo visual.
--
-- Tres entradas:
-- * "Casteo": la carga mientras castea (runa en el suelo, energía que se junta
--   en la mano, luz que crece).
-- * "Accion": el efecto de la habilidad (proyectil, área, haz, impacto, aura o
--   el de la Party), según VfxElementalConfig.Recetas.
-- * Las piezas temporales que pone el servidor (zonas, rayos de cadena y de
--   línea, meteorito, ola, sombras, muro, árbol, reacción): se ocultan solo en
--   este cliente (LocalTransparencyModifier) y se visten con el efecto. Si este
--   script fallara, la pieza del servidor se seguiría viendo.
--
-- La animación del cuerpo la sigue haciendo VisualesCombate (VisualConfig).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local K = require(ReplicatedStorage.Modules.VfxKit)
local Cfg = require(ReplicatedStorage.Configs.VfxElementalConfig)
local MagoElementalConfig = require(ReplicatedStorage.Configs.MagoElementalConfig)
local ArchimagoConfig = require(ReplicatedStorage.Configs.ArchimagoConfig)

type Paleta = Cfg.Paleta
type Receta = Cfg.Receta
type P = K.Particulas

local jugador = Players.LocalPlayer
local Tex = K.Tex

local habilidades: { [string]: any } = {}
for _, h in MagoElementalConfig.Habilidades do
	habilidades[h.Id] = h
end
for _, h in ArchimagoConfig.Habilidades do
	habilidades[h.Id] = h
end

-- Archimago: su elemento sale del catálogo (no del prefijo del id).
local function elementoArchimago(id: string): string?
	local base = string.match(id, "^(ARCHIMAGO_%d+)")
	return if base then ArchimagoConfig.Elementos[base] else nil
end

local function elementoDe(id: string): string
	local a = elementoArchimago(id)
	if a then
		return (Cfg.ArchimagoParticulas :: any)[a] or "LIGHTNING"
	end
	return string.match(id, "^(%u+)_") or "FIRE"
end

local function paletaDe(id: string): Paleta
	local a = elementoArchimago(id)
	if a then
		return Cfg.Paletas[(Cfg.ArchimagoPaleta :: any)[a] or "ARCANE"] or Cfg.Paletas.FIRE
	end
	return Cfg.Paletas[elementoDe(id)] or Cfg.Paletas.FIRE
end

local function categoriaDe(id: string): number
	local h = habilidades[id]
	return math.clamp(if h and typeof(h.Categoria) == "number" then h.Categoria else 1, 1, 4)
end

local function escalaDe(id: string): number
	return Cfg.PorCategoria[categoriaDe(id)].Escala
end

local T = Cfg.Textura

local function seq(...: Color3): ColorSequence
	local c = { ... }
	if #c == 1 then
		return ColorSequence.new(c[1])
	end
	local k = {}
	for i, col in c do
		table.insert(k, ColorSequenceKeypoint.new((i - 1) / (#c - 1), col))
	end
	return ColorSequence.new(k)
end

local function num(...: number): NumberSequence
	local v = { ... }
	if #v == 1 then
		return NumberSequence.new(v[1])
	end
	local k = {}
	for i, n in v do
		table.insert(k, NumberSequenceKeypoint.new((i - 1) / (#v - 1), n))
	end
	return NumberSequence.new(k)
end

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true
local function suelo(pos: Vector3): Vector3
	params.FilterDescendantsInstances = { K.Carpeta() }
	local r = Workspace:Raycast(pos + Vector3.new(0, 4, 0), Vector3.new(0, -40, 0), params)
	return if r then r.Position else pos - Vector3.new(0, 3, 0)
end

local function sonido(nombre: string, pos: Vector3, volumen: number?, tono: number?)
	local id = Cfg.Sonidos[nombre]
	if not id or id == "" then
		return
	end
	local a = K.Ancla(CFrame.new(pos), 4)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volumen or 0.5
	s.PlaybackSpeed = (tono or 1) * (0.92 + math.random() * 0.16)
	s.RollOffMaxDistance = 140
	s.RollOffMinDistance = 12
	s.Parent = a
	s:Play()
end

local SONIDO_ELEMENTO: { [string]: string } = {
	FIRE = "Explosion",
	AIR = "Viento",
	EARTH = "Roca",
	WATER = "Agua",
	LIGHTNING = "Rayo",
	LIFE = "Curacion",
	DEATH = "Sombra",
	POISON = "Veneno",
}

------------------------------------------------------------------------
-- Partículas por elemento
------------------------------------------------------------------------

-- Lo principal de cada elemento (llama, viento, polvo, gotas, chispas…).
local function principal(e: string, pal: Paleta, esc: number): P
	if e == "FIRE" then
		return {
			Textura = T("Llama"),
			Color = seq(pal.Nucleo, pal.Principal, pal.Acento, pal.Oscuro),
			Tamano = num(1.2 * esc, 2.6 * esc, 0.4 * esc),
			Vida = NumberRange.new(0.35, 0.75),
			Velocidad = NumberRange.new(8 * esc, 22 * esc),
			Aceleracion = Vector3.new(0, 10, 0),
			Arrastre = 3,
			Luz = 1,
			Brillo = 2,
			Mundo = true,
			Flipbook = if Cfg.EsFlipbook("Llama")
				then {
					Disposicion = Enum.ParticleFlipbookLayout.Grid4x4,
					Modo = Enum.ParticleFlipbookMode.OneShot,
					Cuadros = 24,
				}
				else nil,
		}
	elseif e == "AIR" then
		return {
			Textura = T("Viento"),
			Color = seq(pal.Nucleo, pal.Principal),
			Tamano = num(1.5 * esc, 4 * esc),
			Transparencia = num(1, 0.55, 1),
			Vida = NumberRange.new(0.3, 0.6),
			Velocidad = NumberRange.new(14 * esc, 30 * esc),
			Giro = NumberRange.new(-400, 400),
			Arrastre = 4,
			Luz = 0.7,
			Mundo = true,
		}
	elseif e == "EARTH" then
		return {
			Textura = T("Humo"),
			Color = seq(pal.Principal, pal.Oscuro),
			Tamano = num(2 * esc, 5 * esc),
			Transparencia = num(1, 0.35, 1),
			Vida = NumberRange.new(0.8, 1.6),
			Velocidad = NumberRange.new(6 * esc, 14 * esc),
			Aceleracion = Vector3.new(0, 2, 0),
			Arrastre = 3,
			Luz = 0,
			Sombra = 1,
			Mundo = true,
		}
	elseif e == "WATER" then
		return {
			Textura = T("Gota"),
			Color = seq(pal.Nucleo, pal.Acento, pal.Principal),
			Tamano = num(0.6 * esc, 0.35 * esc),
			Transparencia = num(0.1, 0.2, 1),
			Vida = NumberRange.new(0.5, 1),
			Velocidad = NumberRange.new(12 * esc, 26 * esc),
			Aceleracion = Vector3.new(0, -45, 0),
			Luz = 0.6,
			Brillo = 1.5,
			Orientacion = Enum.ParticleOrientation.VelocityParallel,
			Squash = num(0, 1.2, 0.4),
			Mundo = true,
		}
	elseif e == "LIGHTNING" then
		return {
			Textura = T("Chispa"),
			Color = seq(pal.Nucleo, pal.Acento, pal.Principal),
			Tamano = num(0.5 * esc, 0.1),
			Transparencia = num(0, 0, 1),
			Vida = NumberRange.new(0.12, 0.35),
			Velocidad = NumberRange.new(25 * esc, 55 * esc),
			Arrastre = 6,
			Luz = 1,
			Brillo = 4,
			Orientacion = Enum.ParticleOrientation.VelocityParallel,
			Squash = num(1.5, 0.5),
			Mundo = true,
		}
	elseif e == "LIFE" then
		return {
			Textura = T("Hoja"),
			Color = seq(pal.Principal, pal.Acento),
			Tamano = num(0.35 * esc, 0.5 * esc, 0),
			Transparencia = num(0, 0.1, 1),
			Vida = NumberRange.new(1, 1.8),
			Velocidad = NumberRange.new(5 * esc, 12 * esc),
			Aceleracion = Vector3.new(0, -3, 0),
			Giro = NumberRange.new(-220, 220),
			Arrastre = 2,
			Luz = 0.4,
			Mundo = true,
		}
	elseif e == "DEATH" then
		return {
			Textura = T("Humo"),
			Color = seq(pal.Principal, pal.Oscuro),
			Tamano = num(1.5 * esc, 4 * esc),
			Transparencia = num(1, 0.25, 1),
			Vida = NumberRange.new(0.7, 1.3),
			Velocidad = NumberRange.new(5 * esc, 12 * esc),
			Aceleracion = Vector3.new(0, 4, 0),
			Arrastre = 3,
			Luz = 0.15,
			Sombra = 0.4,
			Mundo = true,
		}
	end
	-- POISON
	return {
		Textura = T("Burbuja"),
		Color = seq(pal.Nucleo, pal.Principal),
		Tamano = num(0.3 * esc, 0.8 * esc, 0),
		Transparencia = num(0.2, 0.3, 1),
		Vida = NumberRange.new(0.6, 1.4),
		Velocidad = NumberRange.new(4 * esc, 12 * esc),
		Aceleracion = Vector3.new(0, 5, 0),
		Arrastre = 2,
		Luz = 0.6,
		Mundo = true,
	}
end

-- Lo secundario (brasas, polvo, burbujas, motas, almas…).
local function secundaria(e: string, pal: Paleta, esc: number): P
	if e == "FIRE" then
		return {
			Textura = T("Chispa"),
			Color = seq(pal.Nucleo, pal.Principal),
			Tamano = num(0.25 * esc, 0),
			Transparencia = num(0, 0, 1),
			Vida = NumberRange.new(0.8, 1.6),
			Velocidad = NumberRange.new(18 * esc, 40 * esc),
			Aceleracion = Vector3.new(0, -18, 0),
			Arrastre = 1.5,
			Luz = 1,
			Brillo = 3,
			Orientacion = Enum.ParticleOrientation.VelocityParallel,
			Squash = num(1, 0.3),
			Mundo = true,
		}
	elseif e == "AIR" or e == "EARTH" then
		return {
			Textura = Tex.Cuadro,
			Color = if e == "AIR" then seq(pal.Principal) else seq(pal.Principal, pal.Oscuro),
			Tamano = num(0.25 * esc, 0.1),
			Transparencia = num(0.2, 1),
			Vida = NumberRange.new(0.6, 1.2),
			Velocidad = NumberRange.new(12 * esc, 26 * esc),
			Aceleracion = Vector3.new(0, if e == "EARTH" then -30 else -2, 0),
			Arrastre = 2,
			Luz = if e == "AIR" then 0.5 else 0,
			Sombra = if e == "AIR" then 0 else 1,
			Mundo = true,
		}
	elseif e == "WATER" then
		return {
			Textura = T("Burbuja"),
			Color = seq(pal.Nucleo),
			Tamano = num(0.2 * esc, 0.5 * esc),
			Transparencia = num(0.3, 1),
			Vida = NumberRange.new(0.6, 1.2),
			Velocidad = NumberRange.new(3, 8),
			Aceleracion = Vector3.new(0, 6, 0),
			Luz = 0.6,
			Mundo = true,
		}
	elseif e == "LIGHTNING" then
		return {
			Textura = T("Brillo"),
			Color = seq(pal.Nucleo, pal.Acento),
			Tamano = num(1.5 * esc, 0),
			Transparencia = num(0, 1),
			Vida = NumberRange.new(0.08, 0.2),
			Velocidad = NumberRange.new(0),
			Luz = 1,
			Brillo = 5,
			Mundo = true,
		}
	elseif e == "LIFE" then
		return {
			Textura = T("Brillo"),
			Color = seq(pal.Acento, pal.Nucleo),
			Tamano = num(0, 0.5 * esc, 0),
			Transparencia = num(0.1, 1),
			Vida = NumberRange.new(1.2, 2.2),
			Velocidad = NumberRange.new(1, 4),
			Aceleracion = Vector3.new(0, 4, 0),
			Luz = 1,
			Brillo = 2,
			Mundo = true,
		}
	elseif e == "DEATH" then
		return {
			Textura = T("Calavera"),
			Color = seq(pal.Nucleo, pal.Principal),
			Tamano = num(0.8 * esc, 1.4 * esc, 0),
			Transparencia = num(1, 0.2, 1),
			Vida = NumberRange.new(0.9, 1.6),
			Velocidad = NumberRange.new(3, 8),
			Aceleracion = Vector3.new(0, 6, 0),
			Giro = NumberRange.new(-40, 40),
			Luz = 0.8,
			Brillo = 1.5,
			Mundo = true,
		}
	end
	return {
		Textura = T("Humo"),
		Color = seq(pal.Principal, pal.Oscuro),
		Tamano = num(1.2 * esc, 3.5 * esc),
		Transparencia = num(1, 0.45, 1),
		Vida = NumberRange.new(1, 2),
		Velocidad = NumberRange.new(2, 6),
		Aceleracion = Vector3.new(0, 2, 0),
		Arrastre = 1,
		Luz = 0.3,
		Mundo = true,
	}
end

-- Humo o bruma que queda (más lento y largo).
local function humo(e: string, pal: Paleta, esc: number): P
	local claro = e == "AIR" or e == "WATER" or e == "LIFE"
	return {
		Textura = if Cfg.EsFlipbook("Humo") then T("Humo") else Tex.HumoDenso,
		Color = if e == "FIRE"
			then seq(Color3.fromRGB(60, 50, 45), Color3.fromRGB(25, 22, 22))
			elseif claro then seq(pal.Nucleo, pal.Principal)
			else seq(pal.Principal, pal.Oscuro),
		Tamano = num(2.5 * esc, 7 * esc),
		Transparencia = if claro then num(1, 0.7, 1) else num(1, 0.4, 1),
		Vida = NumberRange.new(1.4, 2.8),
		Velocidad = NumberRange.new(2 * esc, 6 * esc),
		Aceleracion = Vector3.new(0, 3, 0),
		Arrastre = 1.5,
		Giro = NumberRange.new(-25, 25),
		Luz = if claro then 0.3 else 0,
		Sombra = if claro then 0.3 else 1,
		Mundo = true,
		Flipbook = if Cfg.EsFlipbook("Humo")
			then {
				Disposicion = Enum.ParticleFlipbookLayout.Grid4x4,
				Modo = Enum.ParticleFlipbookMode.OneShot,
				Cuadros = 12,
			}
			else nil,
	}
end

------------------------------------------------------------------------
-- Piezas compuestas
------------------------------------------------------------------------

local MATERIAL_ESCOMBRO: { [string]: Enum.Material } = {
	EARTH = Enum.Material.Slate,
	FIRE = Enum.Material.Basalt,
	WATER = Enum.Material.Glass,
	POISON = Enum.Material.Slate,
}

-- Impacto de un elemento en un punto. `esc` ~1 para un golpe chico.
local function estallido(e: string, pal: Paleta, pos: Vector3, esc: number)
	if K.Cercania(pos) <= 0 then
		return
	end
	K.Esfera(pos, pal.Nucleo, 0.5 * esc, 3.2 * esc, 0.18)
	K.Esfera(pos, pal.Principal, 1 * esc, 5.5 * esc, 0.35, Enum.Material.Neon, 0.55)
	K.Rafaga(pos, principal(e, pal, esc), 18 * esc)
	K.Rafaga(pos, secundaria(e, pal, esc), 22 * esc)
	if e ~= "LIGHTNING" and e ~= "LIFE" then
		K.Rafaga(pos, humo(e, pal, esc * 0.7), 5 * esc)
	end
	K.Destello(pos, pal.Principal, 5, 14 * esc, 0.35)
	local mat = MATERIAL_ESCOMBRO[e]
	if mat and esc >= 1.2 then
		K.Escombros(pos, 6 * esc, pal.Oscuro, mat, 25, NumberRange.new(0.3 * esc, 0.8 * esc))
	end
	if e == "LIGHTNING" then
		for _ = 1, math.max(1, math.floor(2 * esc)) do
			local dir = Vector3.new(math.random() * 2 - 1, math.random() * 0.6, math.random() * 2 - 1).Unit
			K.Rayo(pos, pos + dir * 4 * esc, pal.Principal, pal.Nucleo, { Grosor = 0.12, Vida = 0.18, Parpadeos = 2 })
		end
	end
	sonido(SONIDO_ELEMENTO[e], pos, 0.35 + 0.1 * esc)
end

-- Explosión grande en el suelo (áreas): núcleo, ondas, columna, escombros.
local function explosion(e: string, pal: Paleta, centro: Vector3, radio: number, esc: number)
	if K.Cercania(centro) <= 0 then
		return
	end
	local piso = suelo(centro)
	local alto = piso + Vector3.new(0, 1.5, 0)
	K.Esfera(alto, pal.Nucleo, 1, radio * 0.9, 0.22)
	K.Esfera(alto, pal.Principal, radio * 0.4, radio * 1.8, 0.5, Enum.Material.Neon, 0.6)
	K.Esfera(alto, pal.Acento, radio * 0.6, radio * 2.2, 0.7, Enum.Material.ForceField, 0.2)
	K.Onda(piso, pal.Principal, radio, 0.55, T("Anillo"))
	task.delay(0.1, function()
		K.Onda(piso, pal.Nucleo, radio * 0.7, 0.45, T("Anillo"))
	end)
	K.Disco(piso, T("Grieta"), pal.Oscuro, radio * 1.2, radio * 1.6, 2.2, { Alfa = 0.25, Altura = 0.08 })
	K.Rafaga(alto, principal(e, pal, esc * 1.4), 40 * esc)
	K.Rafaga(alto, secundaria(e, pal, esc * 1.2), 55 * esc)
	K.Rafaga(alto, humo(e, pal, esc * 1.3), 16 * esc)
	K.Destello(alto, pal.Principal, 9, radio * 3.5, 0.6)
	local mat = MATERIAL_ESCOMBRO[e]
	if mat then
		K.Escombros(piso, 10 * esc, pal.Oscuro, mat, 35 + radio, NumberRange.new(0.4, 1.3 * esc))
	end
	sonido(SONIDO_ELEMENTO[e], centro, 0.7, 0.9)
	sonido("Explosion", centro, 0.25 * esc, 1.1)
end

-- Runa en el suelo que gira (casteo, invocaciones, zonas).
local function runa(pal: Paleta, pos: Vector3, radio: number, segundos: number, giro: number?)
	K.Disco(suelo(pos), T("Runa"), pal.Principal, radio * 1.7, radio * 2, segundos, {
		Giro = giro or 1.2,
		Alfa = 0.1,
		Entrada = math.min(0.3, segundos * 0.3),
		Luz = true,
	})
end

-- Ancla que sigue a un modelo (para lo que queda sobre un objetivo).
local function sobre(modelo: Model, segundos: number, offset: Vector3?): Part?
	local r = K.Raiz(modelo)
	if not r then
		return nil
	end
	local a = K.Ancla(CFrame.new(r.Position + (offset or Vector3.zero)), segundos + 2)
	K.Seguir(a, modelo, CFrame.new(offset or Vector3.zero), segundos)
	return a
end

local function anclaZona(cf: CFrame, tam: Vector3): Part
	local a = K.Parte(tam, Color3.new(1, 1, 1))
	a.Transparency = 1
	a.CFrame = cf
	a.Parent = K.Carpeta()
	return a
end

------------------------------------------------------------------------
-- Casteo
------------------------------------------------------------------------

local cargas: { [Model]: { Instance } } = {}

local function terminarCarga(modelo: Model)
	local lista = cargas[modelo]
	if not lista then
		return
	end
	cargas[modelo] = nil
	for _, inst in lista do
		if inst:IsA("ParticleEmitter") then
			inst.Enabled = false
		elseif inst:IsA("BasePart") then
			K.Tween(inst, 0.2, { Transparency = 1 })
		end
		task.delay(1.2, function()
			if inst.Parent then
				inst:Destroy()
			end
		end)
	end
end

------------------------------------------------------------------------
-- Manos del que castea (pedido del 25/12: «algo en las manos, como en
-- Lineage 2 o WoW»). Todo va pegado a las manos del personaje, así sigue la
-- animación: un núcleo de energía que late, un halo que gira, el elemento
-- saliendo de los dedos, una estela al mover el brazo y luz. Con las dos
-- manos, un arco de energía entre ellas. Lo usan el casteo (lo que dure) y
-- la salida del hechizo (un destello y un resto que se apaga), así toda
-- habilidad tiene algo en el que la lanza, también las instantáneas.
------------------------------------------------------------------------

-- Devuelve true como mucho una vez cada `seg` segundos (para chispas que
-- quedan sobre un objetivo sin crear piezas en cada cuadro).
local function cadaTantoSeg(seg: number): () -> boolean
	local ultimo = 0
	return function(): boolean
		local t = os.clock()
		if t - ultimo >= seg then
			ultimo = t
			return true
		end
		return false
	end
end

type Mano = { Parte: BasePart, Offset: Vector3 }

local function manosDe(modelo: Model): { Mano }
	local lista: { Mano } = {}
	-- R15: la mano; R6: la punta del brazo.
	for _, par in { { "RightHand", "Right Arm" }, { "LeftHand", "Left Arm" } } do
		local r15 = modelo:FindFirstChild(par[1])
		local r6 = modelo:FindFirstChild(par[2])
		if r15 and r15:IsA("BasePart") then
			table.insert(lista, { Parte = r15, Offset = Vector3.new(0, -0.25, 0) })
		elseif r6 and r6:IsA("BasePart") then
			table.insert(lista, { Parte = r6, Offset = Vector3.new(0, -r6.Size.Y / 2 - 0.1, 0) })
		end
	end
	return lista
end

-- Lo que sale de los dedos de cada elemento, en chico.
local function motas(e: string, pal: Paleta, fuerza: number): { P }
	local a = principal(e, pal, 0.32)
	a.Velocidad = NumberRange.new(1, 3.5)
	a.Ritmo = 26 * fuerza
	a.Arrastre = 2
	local b = secundaria(e, pal, 0.45)
	b.Ritmo = 14 * fuerza
	if e == "FIRE" then
		a.Aceleracion = Vector3.new(0, 9, 0) -- la llama sube de la palma
		b.Velocidad = NumberRange.new(3, 8)
		b.Aceleracion = Vector3.new(0, 4, 0)
	elseif e == "WATER" then
		a.Aceleracion = Vector3.new(0, -22, 0) -- gotas que caen de los dedos
		a.Ritmo = 16 * fuerza
		b.Velocidad = NumberRange.new(0.5, 2)
	elseif e == "EARTH" then
		a.Ritmo = 8 * fuerza
		b.Velocidad = NumberRange.new(1, 4) -- piedritas que se desprenden
		b.Aceleracion = Vector3.new(0, -28, 0)
	elseif e == "AIR" then
		a.Velocidad = NumberRange.new(2, 5) -- remolino en la palma
		a.Giro = NumberRange.new(-600, 600)
		a.Ritmo = 14 * fuerza
		b.Velocidad = NumberRange.new(2, 6)
	elseif e == "LIGHTNING" then
		a.Velocidad = NumberRange.new(6, 16) -- chisporroteo
		a.Ritmo = 40 * fuerza
		b.Ritmo = 10 * fuerza
	elseif e == "LIFE" then
		a.Velocidad = NumberRange.new(1, 3)
		a.Aceleracion = Vector3.new(0, 2, 0) -- hojas que flotan
		a.Ritmo = 8 * fuerza
		b.Ritmo = 16 * fuerza
	elseif e == "DEATH" then
		a.Aceleracion = Vector3.new(0, -3, 0) -- humo negro que chorrea
		a.Ritmo = 18 * fuerza
		b.Ritmo = 3 * fuerza
	else -- POISON
		a.Ritmo = 14 * fuerza
		b.Ritmo = 8 * fuerza
	end
	return { a, b }
end

-- Enciende las manos `segundos`. `fuerza` ~1 en un casteo, menos en el resto
-- que queda al soltar. Devuelve lo creado (para apagarlo antes si se corta).
local function manosEncendidas(modelo: Model, id: string, segundos: number, fuerza: number): { Instance }
	local creadas: { Instance } = {}
	local manos = manosDe(modelo)
	if #manos == 0 or K.Cercania(manos[1].Parte.Position) <= 0 then
		return creadas
	end
	local e, pal = elementoDe(id), paletaDe(id)
	local cat = categoriaDe(id)
	local tam = 0.85 + 0.15 * cat
	local adjuntos: { Attachment } = {}
	for i, m in manos do
		local a = K.Adjunto(m.Parte, m.Offset)
		a.Name = "VfxMano"
		K.Vida(a, segundos + 1.5, 2)
		table.insert(creadas, a)
		table.insert(adjuntos, a)
		-- Núcleo que late, pegado a la mano.
		table.insert(
			creadas,
			K.Chorro(a, {
				Textura = T("Brillo"),
				Color = seq(pal.Nucleo, pal.Principal),
				Tamano = num(0.7 * tam, 1.25 * tam, 0.8 * tam),
				Transparencia = num(0.4, 0.05, 1),
				Vida = NumberRange.new(0.22, 0.32),
				Velocidad = NumberRange.new(0),
				Rotacion = NumberRange.new(0, 360),
				Giro = NumberRange.new(-90, 90),
				Luz = 1,
				Brillo = 3,
				Ritmo = 22,
				Profundidad = 0.6,
			}, segundos)
		)
		-- Halo que gira alrededor de la palma.
		table.insert(
			creadas,
			K.Chorro(a, {
				Textura = T("Anillo"),
				Color = seq(pal.Acento, pal.Principal),
				Tamano = num(1.1 * tam, 1.7 * tam),
				Transparencia = num(1, 0.35, 1),
				Vida = NumberRange.new(0.5, 0.7),
				Velocidad = NumberRange.new(0),
				Giro = NumberRange.new(150, 260),
				Luz = 1,
				Brillo = 2,
				Ritmo = 5 * fuerza,
				Profundidad = 0.4,
			}, segundos)
		)
		-- El elemento saliendo de los dedos.
		for _, mota in motas(e, pal, fuerza * (if i == 1 then 1 else 0.7)) do
			table.insert(creadas, K.Chorro(a, mota, segundos))
		end
		-- Estela: al mover el brazo deja un trazo del color del elemento.
		local a0 = K.Adjunto(m.Parte, m.Offset + Vector3.new(0, 0.22, 0))
		local a1 = K.Adjunto(m.Parte, m.Offset - Vector3.new(0, 0.22, 0))
		K.Vida(a0, segundos + 1.5, 0)
		K.Vida(a1, segundos + 1.5, 0)
		local estela = Instance.new("Trail")
		estela.Attachment0 = a0
		estela.Attachment1 = a1
		estela.Color = seq(pal.Nucleo, pal.Principal)
		estela.Lifetime = 0.22
		estela.LightEmission = 1
		estela.LightInfluence = 0
		estela.FaceCamera = true
		estela.MinLength = 0.05
		estela.Texture = Tex.Brillo
		estela.Transparency = num(0.25, 1)
		estela.WidthScale = num(1, 0.2)
		-- Colgada del adjunto: se va con él (en la mano quedaba para siempre).
		estela.Parent = a0
		table.insert(creadas, a0)
		table.insert(creadas, a1)
		table.insert(creadas, estela)
	end
	-- Luz en la mano principal: crece con la carga.
	local luz = K.Luz(adjuntos[1], pal.Principal, 0.6, 6, segundos + 0.3)
	K.Tween(luz, math.max(0.1, segundos * 0.8), { Brightness = 1.6 + cat * 0.6, Range = 8 + cat * 2 })
	table.insert(creadas, luz)
	-- Con dos manos, energía entre ellas. El rayo, con arcos que saltan.
	if #adjuntos >= 2 and fuerza >= 0.8 then
		if e == "LIGHTNING" then
			local proximo = cadaTantoSeg(0.14)
			local fin = os.clock() + segundos
			K.Cada(function(): boolean
				local a, b = adjuntos[1], adjuntos[2]
				if os.clock() > fin or not a.Parent or not b.Parent or not cargas[modelo] then
					return false
				end
				if proximo() then
					K.Rayo(a.WorldPosition, b.WorldPosition, pal.Principal, pal.Nucleo, {
						Grosor = 0.08,
						Desvio = 0.5,
						Vida = 0.12,
						Parpadeos = 1,
					})
				end
				return true
			end)
		elseif cat >= 2 then
			local haz = K.Haz(adjuntos[1], adjuntos[2], seq(pal.Nucleo, pal.Principal, pal.Nucleo), {
				Ancho = 0.35,
				Textura = T("Viento"),
				Velocidad = 3,
				Largo = 2,
				Curva = 0.8,
				Segmentos = 12,
				Transparencia = num(0.35, 0.6, 0.35),
			})
			table.insert(creadas, haz)
		end
	end
	return creadas
end

-- Sale el hechizo: destello y onda en la mano, chispas hacia afuera y un
-- resto encendido que se apaga solo.
local function soltarManos(modelo: Model, id: string)
	local manos = manosDe(modelo)
	if #manos == 0 or K.Cercania(manos[1].Parte.Position) <= 0 then
		return
	end
	local e, pal = elementoDe(id), paletaDe(id)
	local cat = categoriaDe(id)
	for i, m in manos do
		if i > 1 and cat < 2 then
			break -- las chicas salen de una mano
		end
		local pos = (m.Parte.CFrame * CFrame.new(m.Offset)).Position
		K.Esfera(pos, pal.Nucleo, 0.3, 1.4 + 0.35 * cat, 0.16)
		K.Disco(pos, T("Anillo"), pal.Principal, 0.3, 2.5 + 0.6 * cat, 0.25, { Alfa = 0.1, Giro = 2 })
		local chispas = secundaria(e, pal, 0.5)
		chispas.Velocidad = NumberRange.new(8, 18)
		K.Rafaga(pos, chispas, 8 + 3 * cat)
	end
	K.Destello(
		(manos[1].Parte.CFrame * CFrame.new(manos[1].Offset)).Position,
		pal.Principal,
		3 + cat,
		10 + 2 * cat,
		0.2
	)
	manosEncendidas(modelo, id, 0.45, 0.5)
end

local function carga(modelo: Model, id: string, duracion: number)
	terminarCarga(modelo)
	local e, pal, esc = elementoDe(id), paletaDe(id), escalaDe(id)
	local cat = categoriaDe(id)
	local pies = K.Pies(modelo)
	local mano = K.Mano(modelo)
	if not pies or not mano or K.Cercania(pies) <= 0 then
		return
	end
	local lista: { Instance } = {}
	cargas[modelo] = lista
	runa(pal, pies, 3.5 * esc, duracion + 0.5, if cat >= 3 then 2.2 else 1.2)
	-- Las manos encendidas, y energía del elemento que se junta en la
	-- principal.
	for _, inst in manosEncendidas(modelo, id, duracion + 0.3, 1) do
		table.insert(lista, inst)
	end
	local foco = K.Ancla(mano.CFrame, duracion + 3)
	foco.Size = Vector3.one * 4 * esc
	table.insert(lista, foco)
	local finFoco = os.clock() + duracion + 0.3
	K.Cada(function(): boolean
		if not foco.Parent or not mano.Parent or os.clock() > finFoco then
			return false
		end
		foco.CFrame = mano.CFrame
		return true
	end)
	local junta: P = secundaria(e, pal, 0.7)
	junta.Mundo = false
	junta.Hacia = true
	junta.Forma = Enum.ParticleEmitterShape.Sphere
	junta.Estilo = Enum.ParticleEmitterShapeStyle.Surface
	junta.Velocidad = NumberRange.new(5 * esc, 9 * esc)
	junta.Aceleracion = Vector3.zero
	junta.Vida = NumberRange.new(0.35, 0.5)
	junta.Ritmo = 35 * esc
	table.insert(lista, K.Chorro(foco, junta, duracion + 0.2))
	-- Las grandes: columna que sube alrededor y el cuerpo brilla.
	if cat >= 3 then
		local base = K.Ancla(CFrame.new(pies), duracion + 3)
		base.Size = Vector3.new(6 * esc, 0.5, 6 * esc)
		table.insert(lista, base)
		local col = principal(e, pal, 0.8)
		col.Mundo = true
		col.Velocidad = NumberRange.new(10, 20)
		col.Dispersion = Vector2.new(8, 8)
		col.Aceleracion = Vector3.new(0, 8, 0)
		col.Ritmo = 50 * esc
		table.insert(lista, K.Chorro(base, col, duracion))
		local h = K.Resplandor(modelo, pal.Principal, duracion + 0.4, 0.7)
		table.insert(lista, h)
		if cat >= 4 then
			K.Sacudir(pies, 0.6, duracion, 50)
		end
	end
end

------------------------------------------------------------------------
-- Proyectiles
------------------------------------------------------------------------

local function persistir(e: string, pal: Paleta, estilo: string, modelo: Model, segundos: number)
	local a = sobre(modelo, segundos)
	if not a then
		return
	end
	if estilo == "Ascua" or estilo == "Marca" then
		local f = principal("FIRE", Cfg.Paletas.FIRE, 0.45)
		f.Ritmo = 22
		f.Mundo = true
		f.Velocidad = NumberRange.new(2, 5)
		a.Size = Vector3.new(2, 4, 2)
		K.Chorro(a, f, segundos)
		K.Luz(a, pal.Principal, 1.5, 8, segundos)
	elseif estilo == "Silencio" then
		-- Anillos de sonido que se cierran sobre la cabeza.
		local cab = sobre(modelo, segundos, Vector3.new(0, 2.5, 0))
		if cab then
			K.Durante(segundos, function(t: number)
				if math.floor(t * segundos * 3) ~= math.floor((t * segundos - 0.016) * 3) then
					K.Disco(cab.Position, T("Anillo"), pal.Nucleo, 4, 0.5, 0.35, { Alfa = 0.2, Altura = 0 })
				end
			end)
		end
	elseif estilo == "Paralisis" or estilo == "Descarga" then
		local cada = cadaTantoSeg(0.12)
		K.Durante(segundos, function(t: number)
			if cada() and a.Parent then
				local p = a.Position
					+ Vector3.new(math.random() * 3 - 1.5, math.random() * 4 - 1.5, math.random() * 3 - 1.5)
				local pp = if estilo == "Descarga" then pal else Cfg.Paletas.LIGHTNING
				K.Rayo(a.Position, p, pp.Principal, pp.Nucleo, { Grosor = 0.08, Vida = 0.1, Parpadeos = 1 })
			end
			local _ = t
		end)
	else
		-- Veneno, debilidad, ácido: vapor que sale del cuerpo.
		local v = secundaria(e, pal, 0.5)
		v.Ritmo = 10
		a.Size = Vector3.new(2, 4, 2)
		K.Chorro(a, v, segundos)
		if estilo == "Debilidad" or estilo == "Acido" then
			local b = principal(e, pal, 0.6)
			b.Ritmo = 12
			K.Chorro(a, b, segundos)
		end
	end
end

local function cuerpoProyectil(e: string, pal: Paleta, estilo: string, tam: number): BasePart
	local carpeta = K.Carpeta()
	local nucleo: BasePart
	if estilo == "Cuchilla" then
		nucleo = K.Parte(Vector3.new(tam * 2.4, 0.12, tam * 0.9), pal.Nucleo, Enum.Material.Neon)
		nucleo.Transparency = 0.15
	elseif estilo == "Roca" then
		nucleo = K.Parte(Vector3.one * tam * 1.3, pal.Oscuro, Enum.Material.Slate)
		local brillo = K.Parte(Vector3.one * tam * 1.1, pal.Acento, Enum.Material.Neon, Enum.PartType.Ball)
		brillo.Transparency = 0.5
		brillo.Parent = nucleo
		local w = Instance.new("WeldConstraint")
		w.Part0 = nucleo
		w.Part1 = brillo
		w.Parent = nucleo
	elseif estilo == "Aguja" or estilo == "Dardo" then
		nucleo = K.Parte(Vector3.new(tam * 0.25, tam * 0.25, tam * 3.5), pal.Nucleo, Enum.Material.Neon)
	elseif estilo == "Chorro" then
		nucleo = K.Parte(Vector3.new(tam, tam, tam * 2.6), pal.Acento, Enum.Material.Glass, Enum.PartType.Ball)
		nucleo.Transparency = 0.3
		nucleo.Reflectance = 0.3
	else
		nucleo = K.Parte(Vector3.one * tam, pal.Nucleo, Enum.Material.Neon, Enum.PartType.Ball)
	end
	nucleo.Parent = carpeta
	K.Vida(nucleo, 5)
	-- Halo, luz, estela y partículas propias.
	if estilo ~= "Roca" and estilo ~= "Cuchilla" and estilo ~= "Aguja" and estilo ~= "Dardo" then
		local halo = K.Parte(Vector3.one * tam * 2.2, pal.Principal, Enum.Material.Neon, Enum.PartType.Ball)
		halo.Transparency = 0.7
		halo.Parent = nucleo
		local w = Instance.new("WeldConstraint")
		w.Part0 = nucleo
		w.Part1 = halo
		w.Parent = nucleo
	end
	K.Luz(nucleo, pal.Principal, 3, 10 * tam, 0)
	K.Estela(nucleo, seq(pal.Nucleo, pal.Principal, pal.Oscuro), tam * 1.2, if estilo == "Aguja" then 0.12 else 0.25)
	local p = principal(e, pal, tam * 0.5)
	p.Ritmo = 60
	p.Velocidad = NumberRange.new(1, 3)
	p.Vida = NumberRange.new(0.2, 0.45)
	nucleo.Size = nucleo.Size -- el emisor usa el tamaño de la pieza
	K.Emisor(nucleo, p)
	if estilo == "Remolino" or estilo == "Rafaga" then
		local giro = secundaria(e, pal, tam * 0.6)
		giro.Ritmo = 40
		giro.Mundo = false
		giro.Forma = Enum.ParticleEmitterShape.Sphere
		giro.Estilo = Enum.ParticleEmitterShapeStyle.Surface
		K.Emisor(nucleo, giro)
	end
	return nucleo
end

local function proyectil(lanzador: Model, objetivo: Model, id: string, r: Receta)
	local e, pal = elementoDe(id), paletaDe(id)
	local mano = K.Mano(lanzador)
	if not mano or K.Cercania(mano.Position) <= 0 then
		return
	end
	local tam = (r.Tam or 1) * (if categoriaDe(id) >= 2 then 1.15 else 1)
	local estilo = r.Estilo
	task.delay(0.12, function()
		if not mano.Parent then
			return
		end
		-- Destello de salida.
		K.Esfera(mano.Position, pal.Nucleo, 0.4, 2.2 * tam, 0.15)
		K.Rafaga(mano.Position, secundaria(e, pal, 0.6), 8)
		local cuerpo = cuerpoProyectil(e, pal, estilo, tam)
		cuerpo.CFrame = CFrame.new(mano.Position)
		local giro = if estilo == "Cuchilla"
			then Vector3.new(0, 25, 0)
			elseif estilo == "Roca" then Vector3.new(8, 5, 3)
			else nil
		K.Lanzar(cuerpo, mano.Position, objetivo, r.Vel or 110, function(pos: Vector3)
			local esc = tam * (if estilo == "Rafaga" or estilo == "Remolino" then 1.3 else 1)
			estallido(e, pal, pos, esc)
			if estilo == "Rafaga" then
				K.Onda(pos - Vector3.new(0, 1.5, 0), pal.Principal, 5, 0.4, T("Viento"))
			elseif estilo == "Acido" then
				K.Disco(suelo(pos), T("Grieta"), pal.Principal, 3, 4, 2.5, { Alfa = 0.3, Altura = 0.08 })
			elseif estilo == "Chorro" then
				sonido("Chapoteo", pos, 0.5)
			end
			if r.Persiste then
				persistir(e, pal, estilo, objetivo, r.Persiste)
			end
			K.Resplandor(objetivo, pal.Principal, 0.35, 0.3)
		end, if estilo == "Cuchilla" or estilo == "Aguja" then 0 else 1.2, giro)
	end)
	sonido("Magia", mano.Position, 0.35)
end

------------------------------------------------------------------------
-- Áreas
------------------------------------------------------------------------

local function area(lanzador: Model, id: string, r: Receta, centro: Vector3, radio: number)
	local e, pal, esc = elementoDe(id), paletaDe(id), escalaDe(id)
	local cat = categoriaDe(id)
	local estilo = r.Estilo
	local piso = suelo(centro)
	local raiz = K.Raiz(lanzador)
	if estilo == "Abanico" and raiz then
		-- Cono de chispas hacia adelante.
		local a = K.Ancla(raiz.CFrame * CFrame.new(0, 0, -1.5) * CFrame.Angles(-math.pi / 2, 0, 0), 2)
		local p = principal(e, pal, 1)
		p.Dispersion = Vector2.new(35, 35)
		p.Velocidad = NumberRange.new(30, 55)
		p.Mundo = true
		K.Rafaga(a, p, 50)
		local s = secundaria(e, pal, 1)
		s.Dispersion = Vector2.new(40, 40)
		K.Rafaga(a, s, 60)
		K.Destello(raiz.Position, pal.Principal, 6, radio * 1.5, 0.4)
		sonido("Explosion", raiz.Position, 0.3, 1.4)
	elseif estilo == "Supernova" then
		-- Implosión (lo que absorbe) y después el estallido enorme.
		K.Esfera(piso + Vector3.new(0, 3, 0), pal.Nucleo, radio * 2.5, 0.5, 0.35, Enum.Material.ForceField, 0.3)
		task.delay(0.3, function()
			explosion(e, pal, centro, radio, esc)
			for i = 1, 3 do
				task.delay(i * 0.12, function()
					K.Onda(piso, if i == 2 then pal.Nucleo else pal.Acento, radio * (1 + i * 0.35), 0.6, T("Anillo"))
				end)
			end
			local col = K.Parte(
				Vector3.new(radio * 0.8, 1, radio * 0.8),
				pal.Nucleo,
				Enum.Material.Neon,
				Enum.PartType.Cylinder
			)
			col.CFrame = CFrame.new(piso + Vector3.new(0, 20, 0)) * CFrame.Angles(0, 0, math.pi / 2)
			col.Size = Vector3.new(40, radio * 0.6, radio * 0.6)
			col.Transparency = 0.2
			col.Parent = K.Carpeta()
			K.Vida(col, 0.8)
			K.Tween(col, 0.7, { Transparency = 1, Size = Vector3.new(60, radio * 1.4, radio * 1.4) })
		end)
	elseif estilo == "Explosion" then
		explosion(e, pal, centro, radio, esc)
	elseif estilo == "Vendaval" or estilo == "Oleada" or estilo == "Pisoton" or estilo == "Prisma" then
		local c = if raiz and estilo ~= "Prisma" then suelo(raiz.Position) else piso
		for i = 0, 2 do
			task.delay(i * 0.09, function()
				K.Onda(
					c,
					if i == 1 then pal.Nucleo else pal.Principal,
					radio * (0.7 + i * 0.25),
					0.55,
					T(if e == "AIR" then "Viento" else "Anillo")
				)
			end)
		end
		local p = principal(e, pal, esc)
		p.Dispersion = Vector2.new(90, 10)
		p.Direccion = Enum.NormalId.Top
		local a = K.Ancla(CFrame.new(c + Vector3.new(0, 1, 0)), 3)
		a.Size = Vector3.new(radio, 1, radio)
		K.Rafaga(a, p, 50 * esc)
		K.Rafaga(a, secundaria(e, pal, esc), 40 * esc)
		if e == "WATER" then
			sonido("Agua", c, 0.6)
		end
		if estilo == "Prisma" or estilo == "Pisoton" then
			-- Púas de roca que asoman en anillo.
			local n = math.floor(10 * esc)
			for i = 1, n do
				local ang = i / n * math.pi * 2
				local pos = c + Vector3.new(math.cos(ang), 0, math.sin(ang)) * radio * (0.55 + math.random() * 0.35)
				local alto = 2 + math.random() * 3 * esc
				local pua = K.Parte(Vector3.new(1.2, alto, 1.2), pal.Oscuro, Enum.Material.Slate, Enum.PartType.Block)
				pua.CFrame = CFrame.new(pos - Vector3.new(0, alto / 2, 0))
					* CFrame.Angles(math.random() * 0.5, ang, math.random() * 0.5)
				pua.Parent = K.Carpeta()
				K.Vida(pua, 2.6)
				K.Tween(pua, 0.12, { CFrame = pua.CFrame + Vector3.new(0, alto * 0.9, 0) }, Enum.EasingStyle.Back)
				task.delay(1.6, function()
					K.Tween(pua, 0.8, { CFrame = pua.CFrame - Vector3.new(0, alto, 0), Transparency = 1 })
				end)
			end
			K.Escombros(c, 10 * esc, pal.Oscuro, Enum.Material.Slate, 30)
			K.Disco(c, T("Grieta"), pal.Oscuro, radio * 1.4, radio * 1.8, 2.5, { Alfa = 0.2, Altura = 0.08 })
		end
		K.Destello(c + Vector3.new(0, 2, 0), pal.Principal, 5, radio * 2, 0.5)
	elseif estilo == "Vacio" then
		-- Esfera que se cierra hacia adentro.
		local c = piso + Vector3.new(0, 3, 0)
		K.Esfera(c, pal.Oscuro, radio * 2.2, 1, 0.5, Enum.Material.ForceField, 0.1)
		local p = secundaria(e, pal, 1)
		p.Hacia = true
		p.Mundo = false
		p.Forma = Enum.ParticleEmitterShape.Sphere
		p.Estilo = Enum.ParticleEmitterShapeStyle.Surface
		p.Velocidad = NumberRange.new(radio * 2, radio * 2.5)
		p.Vida = NumberRange.new(0.4, 0.5)
		p.Aceleracion = Vector3.zero
		local a = K.Ancla(CFrame.new(c), 2)
		a.Size = Vector3.one * radio * 2
		K.Rafaga(a, p, 80)
		task.delay(0.45, function()
			K.Esfera(c, pal.Nucleo, 1, radio * 0.8, 0.25)
			K.Onda(piso, pal.Principal, radio * 0.8, 0.4, T("Anillo"))
		end)
	elseif estilo == "Sepultura" then
		-- Rocas que caen desde arriba sobre el centro.
		local n = math.floor(9 * esc)
		for i = 1, n do
			task.delay(i * 0.05, function()
				local off = Vector3.new(math.random() * 2 - 1, 0, math.random() * 2 - 1) * radio * 0.6
				local dest = piso + off
				local s = 1.5 + math.random() * 2.5
				local roca = K.Parte(Vector3.one * s, pal.Oscuro, Enum.Material.Slate)
				roca.CFrame = CFrame.new(dest + Vector3.new(0, 26, 0))
					* CFrame.Angles(math.random() * 6, math.random() * 6, 0)
				roca.Parent = K.Carpeta()
				K.Vida(roca, 3)
				K.Tween(
					roca,
					0.35,
					{ CFrame = CFrame.new(dest + Vector3.new(0, s / 2, 0)) },
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.In
				)
				task.delay(0.35, function()
					K.Rafaga(dest, principal("EARTH", pal, 0.8), 8)
					K.Escombros(dest, 3, pal.Oscuro, Enum.Material.Slate, 18)
					K.Sacudir(dest, 0.5, 0.15)
				end)
				task.delay(2, function()
					K.Tween(roca, 0.8, { Transparency = 1, CFrame = roca.CFrame - Vector3.new(0, s, 0) })
				end)
			end)
		end
		task.delay(0.4, function()
			explosion(e, pal, centro, radio, esc * 0.8)
		end)
	elseif estilo == "Conductividad" then
		K.Disco(piso, T("Runa"), pal.Acento, radio * 2, radio * 2.1, 1.6, { Giro = 3, Alfa = 0.15, Luz = true })
		for i = 1, 10 do
			task.delay(i * 0.12, function()
				local a = piso + Vector3.new(math.random() * 2 - 1, 0.5, math.random() * 2 - 1) * radio
				local b = piso + Vector3.new(math.random() * 2 - 1, 0.5, math.random() * 2 - 1) * radio
				K.Rayo(a, b, pal.Principal, pal.Nucleo, { Grosor = 0.12, Vida = 0.15, Parpadeos = 2 })
			end)
		end
		K.Destello(piso, pal.Acento, 4, radio * 2, 1.2)
	elseif estilo == "Cosecha" and raiz then
		-- Almas que salen de alrededor y vuelven al mago.
		for i = 1, 10 do
			local ang = i / 10 * math.pi * 2
			local desde = raiz.Position + Vector3.new(math.cos(ang), 0, math.sin(ang)) * radio * 0.8
			local alma = K.Parte(Vector3.one * 0.6, pal.Nucleo, Enum.Material.Neon, Enum.PartType.Ball)
			alma.CFrame = CFrame.new(desde)
			alma.Parent = K.Carpeta()
			K.Vida(alma, 3)
			K.Estela(alma, seq(pal.Nucleo, pal.Principal), 0.5, 0.35)
			task.delay(0.1 + i * 0.04, function()
				K.Lanzar(alma, desde, lanzador, 40, function(pos: Vector3)
					K.Rafaga(pos, secundaria(e, pal, 0.5), 3)
				end, 3)
			end)
		end
		K.Rafaga(raiz.Position, humo(e, pal, esc), 14)
		task.delay(0.6, function()
			K.Resplandor(lanzador, pal.Acento, 0.6, 0.4)
		end)
	elseif estilo == "Sudario" or estilo == "Esporas" then
		local a = K.Ancla(CFrame.new(piso + Vector3.new(0, 2, 0)), 4)
		a.Size = Vector3.new(radio * 1.6, 3, radio * 1.6)
		local h = humo(e, pal, esc * 1.1)
		h.Mundo = true
		K.Rafaga(a, h, 28 * esc)
		K.Rafaga(a, principal(e, pal, esc), 30 * esc)
		K.Onda(piso, pal.Principal, radio * 0.8, 0.6, T("Anillo"))
	elseif estilo == "Invocacion" then
		runa(pal, centro, radio, 1.5, 2.5)
		K.Destello(piso + Vector3.new(0, 2, 0), pal.Principal, 6, radio * 2, 1)
		K.Rafaga(piso, secundaria(e, pal, esc), 40)
	else -- "Encendido": la zona aparece (la viste vestirZona)
		K.Onda(piso, pal.Principal, radio * 0.9, 0.5, T("Anillo"))
		K.Rafaga(piso + Vector3.new(0, 1, 0), principal(e, pal, esc * 0.8), 18 * esc)
	end
	local por = Cfg.PorCategoria[cat]
	if por.Sacudida > 0 then
		K.Sacudir(centro, por.Sacudida, 0.35 + cat * 0.08, radio * 4)
	end
	if por.Pulso > 0 and estilo ~= "Encendido" then
		local cam = Workspace.CurrentCamera
		if cam and (cam.CFrame.Position - centro).Magnitude < radio * 5 then
			K.Pulso(pal.Principal, por.Pulso, 0.9)
		end
	end
end

------------------------------------------------------------------------
-- Haces (del mago al objetivo)
------------------------------------------------------------------------

local function haz(lanzador: Model, objetivo: Model, id: string, r: Receta)
	local e, pal = elementoDe(id), paletaDe(id)
	local mano = K.Mano(lanzador)
	local destino = K.Raiz(objetivo)
	if not mano or not destino or K.Cercania(destino.Position) <= 0 then
		return
	end
	local estilo = r.Estilo
	local dur = if estilo == "Lazo" then (r.Persiste or 3) else 0.45
	local inverso = estilo == "Drenaje"
	local a = K.Ancla(mano.CFrame, dur + 0.5)
	K.Seguir(a, lanzador, CFrame.new(1.2, 0.5, -0.6), dur + 0.3)
	local b = K.Ancla(destino.CFrame, dur + 0.5)
	K.Seguir(b, objetivo, nil, dur + 0.3)
	local a0, a1 = K.Adjunto(a), K.Adjunto(b)
	if inverso then
		a0, a1 = a1, a0
	end
	if e == "LIGHTNING" then
		local grueso = estilo == "Descarga"
		for i = 0, (if grueso then 2 else 1) do
			task.delay(i * 0.08, function()
				if a.Parent and b.Parent then
					K.Rayo(a.Position, b.Position, pal.Principal, pal.Nucleo, {
						Grosor = if grueso then 0.35 else 0.18,
						Vida = 0.2,
						Parpadeos = 3,
						Ramas = if grueso then 2 else 1,
					})
				end
			end)
		end
		sonido("Rayo", destino.Position, 0.6)
	else
		local tex = if e == "WATER" or e == "AIR" then T("Viento") elseif e == "DEATH" then T("Humo") else T("Brillo")
		local h1 = K.Haz(a0, a1, seq(pal.Nucleo, pal.Principal), {
			Ancho = if estilo == "Lazo" then 0.35 else 0.9,
			AnchoFin = if estilo == "Lazo" then 0.35 else 0.5,
			Textura = tex,
			Velocidad = if inverso then 3 else 2.5,
			Largo = 5,
			Curva = if estilo == "Lazo" then 2 else 0,
		})
		local h2 = K.Haz(a0, a1, seq(pal.Principal, pal.Oscuro), {
			Ancho = if estilo == "Lazo" then 1 else 2.2,
			Textura = T("Brillo"),
			Velocidad = 1,
			Transparencia = num(0.55),
		})
		task.delay(dur, function()
			K.Tween(h1, 0.25, { Width0 = 0, Width1 = 0 })
			K.Tween(h2, 0.25, { Width0 = 0, Width1 = 0 })
		end)
		-- Partículas que viajan por el haz.
		local viaje = secundaria(e, pal, 0.6)
		viaje.Ritmo = 40
		viaje.Mundo = true
		K.Chorro(if inverso then b else a, viaje, dur)
	end
	-- Sobre el objetivo.
	task.delay(0.12, function()
		if estilo == "Brote" or estilo == "Bruma" or estilo == "Savia" then
			K.Rafaga(destino.Position, principal(e, pal, 0.8), 18)
			K.Rafaga(destino.Position, secundaria(e, pal, 0.8), 16)
			K.Resplandor(objetivo, pal.Principal, 0.6, 0.55)
			K.Onda(suelo(destino.Position), pal.Principal, 3, 0.5, T("Anillo"))
			sonido("Curacion", destino.Position, 0.4)
		elseif estilo == "Semilla" then
			local esfera = K.Parte(Vector3.one * 6, pal.Principal, Enum.Material.ForceField, Enum.PartType.Ball)
			esfera.Transparency = 0.2
			esfera.CFrame = destino.CFrame
			esfera.Parent = K.Carpeta()
			K.Vida(esfera, (r.Persiste or 5) + 0.5)
			K.Seguir(esfera, objetivo, nil, r.Persiste or 5)
			task.delay((r.Persiste or 5) - 0.4, function()
				K.Tween(esfera, 0.4, { Transparency = 1, Size = Vector3.one * 8 })
			end)
			local hojas = principal("LIFE", pal, 0.6)
			hojas.Ritmo = 6
			hojas.Mundo = false
			esfera.Size = Vector3.one * 6
			K.Chorro(esfera, hojas, r.Persiste or 5)
		elseif estilo == "Depuracion" then
			local col = K.Parte(Vector3.new(30, 4, 4), pal.Acento, Enum.Material.Neon, Enum.PartType.Cylinder)
			col.CFrame = CFrame.new(destino.Position + Vector3.new(0, 12, 0)) * CFrame.Angles(0, 0, math.pi / 2)
			col.Transparency = 0.35
			col.Parent = K.Carpeta()
			K.Vida(col, 1)
			K.Tween(col, 0.8, { Transparency = 1, Size = Vector3.new(30, 0.5, 0.5) })
			K.Rafaga(destino.Position, secundaria("LIFE", pal, 1), 30)
			K.Resplandor(objetivo, pal.Acento, 0.7, 0.3)
		elseif estilo == "Marca" or estilo == "Sello" then
			local cab = sobre(objetivo, r.Persiste or 5, Vector3.new(0, 3.2, 0))
			if cab then
				local d = K.Parte(Vector3.new(2.6, 0.05, 2.6), pal.Principal)
				d.Transparency = 1
				local dec = Instance.new("Decal")
				dec.Texture = T("Runa")
				dec.Color3 = pal.Principal
				dec.Face = Enum.NormalId.Top
				dec.Parent = d
				d.CFrame = cab.CFrame
				d.Parent = K.Carpeta()
				K.Vida(d, (r.Persiste or 5) + 0.3)
				local fin = os.clock() + (r.Persiste or 5)
				K.Cada(function(): boolean
					if not d.Parent or not cab.Parent or os.clock() > fin then
						return false
					end
					d.CFrame = CFrame.new(cab.Position) * CFrame.Angles(0, os.clock() * 2, 0)
					return true
				end)
				persistir(e, pal, estilo, objetivo, r.Persiste or 5)
			end
			estallido(e, pal, destino.Position, 0.7)
		elseif estilo == "Susurro" then
			persistir(e, pal, estilo, objetivo, r.Persiste or 4)
			estallido(e, pal, destino.Position, 0.6)
		elseif estilo == "Drenaje" then
			K.Rafaga(destino.Position, secundaria(e, pal, 1), 12)
			task.delay(0.35, function()
				K.Resplandor(lanzador, pal.Acento, 0.5, 0.5)
			end)
		elseif estilo == "Descarga" then
			estallido(e, pal, destino.Position, 1.2)
			persistir(e, pal, estilo, objetivo, r.Persiste or 2)
		else
			estallido(e, pal, destino.Position, 0.8)
		end
	end)
end

------------------------------------------------------------------------
-- Sobre el objetivo, sobre uno mismo y sobre la Party
------------------------------------------------------------------------

local function enObjetivo(objetivo: Model, id: string, r: Receta)
	local pal = paletaDe(id)
	local raiz = K.Raiz(objetivo)
	if not raiz or K.Cercania(raiz.Position) <= 0 then
		return
	end
	local dur = r.Persiste or 3
	local estilo = r.Estilo
	local piso = suelo(raiz.Position)
	if estilo == "Grilletes" then
		for i = 1, 6 do
			local ang = i / 6 * math.pi * 2
			local pos = piso + Vector3.new(math.cos(ang), 0, math.sin(ang)) * 1.6
			local roca = K.Parte(Vector3.new(1, 2.4, 1), pal.Oscuro, Enum.Material.Slate)
			roca.CFrame = CFrame.new(pos - Vector3.new(0, 1.2, 0)) * CFrame.Angles(0.3, ang, 0)
			roca.Parent = K.Carpeta()
			K.Vida(roca, dur + 1)
			K.Tween(roca, 0.15, { CFrame = roca.CFrame + Vector3.new(0, 2, 0) }, Enum.EasingStyle.Back)
			task.delay(dur, function()
				K.Tween(roca, 0.5, { CFrame = roca.CFrame - Vector3.new(0, 2.4, 0), Transparency = 1 })
			end)
		end
		K.Rafaga(piso, principal("EARTH", pal, 0.8), 14)
		K.Escombros(piso, 4, pal.Oscuro, Enum.Material.Slate, 15)
	elseif estilo == "Escarcha" then
		for _ = 1, 7 do
			local cristal = K.Parte(Vector3.new(0.6, 1.5 + math.random() * 1.5, 0.6), pal.Nucleo, Enum.Material.Ice)
			cristal.Transparency = 0.25
			local off = Vector3.new(math.random() * 2 - 1, 0, math.random() * 2 - 1) * 1.6
			cristal.CFrame = CFrame.new(piso + off)
				* CFrame.Angles(math.random() - 0.5, math.random() * 6, math.random() - 0.5)
			cristal.Size *= 0.1
			cristal.Parent = K.Carpeta()
			K.Vida(cristal, dur + 1)
			K.Tween(cristal, 0.2, { Size = cristal.Size * 10 }, Enum.EasingStyle.Back)
			task.delay(dur, function()
				K.Tween(cristal, 0.6, { Transparency = 1 })
			end)
		end
		local a = sobre(objetivo, dur)
		if a then
			a.Size = Vector3.new(2, 4, 2)
			local frio = humo("WATER", pal, 0.4)
			frio.Ritmo = 8
			K.Chorro(a, frio, dur)
		end
		K.Resplandor(objetivo, pal.Nucleo, dur, 0.6)
	elseif estilo == "Prision" or estilo == "Jaula" then
		local burbuja = K.Parte(
			Vector3.one * 7,
			if estilo == "Prision" then pal.Acento else pal.Principal,
			if estilo == "Prision" then Enum.Material.Glass else Enum.Material.ForceField,
			Enum.PartType.Ball
		)
		burbuja.Transparency = if estilo == "Prision" then 0.55 else 0.1
		burbuja.Reflectance = 0.2
		burbuja.CFrame = raiz.CFrame
		burbuja.Size = Vector3.one
		burbuja.Parent = K.Carpeta()
		K.Vida(burbuja, dur + 0.6)
		K.Seguir(burbuja, objetivo, nil, dur)
		K.Tween(burbuja, 0.25, { Size = Vector3.one * 7 }, Enum.EasingStyle.Back)
		task.delay(dur, function()
			K.Tween(burbuja, 0.3, { Size = Vector3.one * 9, Transparency = 1 })
			if estilo == "Prision" then
				K.Rafaga(burbuja.Position, principal("WATER", pal, 1.2), 40)
				sonido("Agua", burbuja.Position, 0.6)
			end
		end)
		if estilo == "Prision" then
			local bur = secundaria("WATER", pal, 0.8)
			bur.Ritmo = 14
			bur.Mundo = false
			K.Chorro(burbuja, bur, dur)
		else
			-- Barrotes de electricidad.
			local fin = os.clock() + dur
			local acum = 0
			K.Cada(function(dt: number): boolean
				if not burbuja.Parent or os.clock() > fin then
					return false
				end
				acum += dt
				if acum > 0.12 then
					acum = 0
					local ang = math.random() * math.pi * 2
					local base = burbuja.Position + Vector3.new(math.cos(ang) * 3, -3, math.sin(ang) * 3)
					K.Rayo(
						base,
						base + Vector3.new(0, 6, 0),
						pal.Principal,
						pal.Nucleo,
						{ Grosor = 0.12, Vida = 0.12, Parpadeos = 1, Desvio = 0.5 }
					)
				end
				return true
			end)
		end
	end
end

local function aura(lanzador: Model, id: string, r: Receta)
	local e, pal = elementoDe(id), paletaDe(id)
	local raiz = K.Raiz(lanzador)
	if not raiz or K.Cercania(raiz.Position) <= 0 then
		return
	end
	local dur = r.Persiste or 5
	local estilo = r.Estilo
	if estilo == "Pacto" then
		-- Guadaña: un arco rojo y negro que corta alrededor, y un aura que queda.
		local arco = K.Parte(Vector3.new(0.2, 9, 9), pal.Acento, Enum.Material.Neon, Enum.PartType.Cylinder)
		arco.Transparency = 0.3
		arco.CFrame = raiz.CFrame * CFrame.Angles(0, 0, math.pi / 2)
		arco.Parent = K.Carpeta()
		K.Vida(arco, 0.6)
		K.Tween(arco, 0.5, { Size = Vector3.new(0.2, 16, 16), Transparency = 1 })
		local sangre = Color3.fromRGB(170, 20, 40)
		local h = K.Resplandor(lanzador, sangre, dur, 0.75)
		h.FillTransparency = 0.75
		local a = sobre(lanzador, dur)
		if a then
			a.Size = Vector3.new(3, 5, 3)
			local p = humo(e, pal, 0.6)
			p.Ritmo = 14
			p.Color = seq(sangre, pal.Oscuro)
			K.Chorro(a, p, dur)
		end
		K.Pulso(sangre, 0.8, 0.8, 0.25)
		return
	end
	-- Granito y Obsidiana: un caparazón de roca o vidrio negro.
	local material = if estilo == "Granito" then Enum.Material.Slate else Enum.Material.Glass
	local color = if estilo == "Granito" then pal.Principal else Color3.fromRGB(20, 18, 26)
	for i = 1, 8 do
		local ang = i / 8 * math.pi * 2
		local placa = K.Parte(Vector3.new(1.6, 2.2, 0.35), color, material)
		placa.Reflectance = if estilo == "Obsidiana" then 0.4 else 0
		placa.Transparency = if estilo == "Obsidiana" then 0.2 else 0
		placa.Parent = K.Carpeta()
		K.Vida(placa, dur + 1)
		local off = CFrame.Angles(0, ang, 0) * CFrame.new(0, (i % 2) * 1.6 - 0.8, -1.9)
		placa.CFrame = raiz.CFrame * off * CFrame.new(0, 0, -4)
		K.Tween(placa, 0.25, { CFrame = raiz.CFrame * off }, Enum.EasingStyle.Back)
		task.delay(0.25, function()
			K.Seguir(placa, lanzador, off, dur - 0.25)
		end)
		task.delay(dur, function()
			K.Tween(placa, 0.4, { Transparency = 1 })
		end)
	end
	K.Resplandor(lanzador, if estilo == "Granito" then pal.Acento else Color3.fromRGB(120, 60, 200), 0.8, 0.4)
	K.Rafaga(raiz.Position, principal("EARTH", pal, 1), 16)
	K.Escombros(suelo(raiz.Position), 5, pal.Oscuro, Enum.Material.Slate, 18)
end

local function aliadosCerca(centro: Vector3, radio: number): { Model }
	local res: { Model } = {}
	for _, p in Players:GetPlayers() do
		local m = p.Character
		local r = m and K.Raiz(m)
		if m and r and (r.Position - centro).Magnitude <= radio then
			table.insert(res, m)
		end
	end
	return res
end

local function party(lanzador: Model, id: string, r: Receta)
	local e, pal, esc = elementoDe(id), paletaDe(id), escalaDe(id)
	local raiz = K.Raiz(lanzador)
	if not raiz or K.Cercania(raiz.Position) <= 0 then
		return
	end
	local radio = r.Radio or 18
	local piso = suelo(raiz.Position)
	local estilo = r.Estilo
	local veces = if estilo == "Latido" then 2 else 1
	for v = 1, veces do
		task.delay((v - 1) * 0.35, function()
			K.Onda(piso, pal.Principal, radio, 0.8, T("Anillo"))
			K.Onda(piso, pal.Acento, radio * 0.6, 0.6, T("Anillo"))
		end)
	end
	runa(pal, piso, radio * 0.35, 1.6, 1.5)
	for _, m in aliadosCerca(raiz.Position, radio) do
		local ra = K.Raiz(m)
		if not ra then
			continue
		end
		local dist = (ra.Position - raiz.Position).Magnitude
		task.delay(dist / 40, function()
			local pie = suelo(ra.Position)
			if estilo == "Bastion" then
				for i = 1, 4 do
					local ang = i / 4 * math.pi * 2
					local pilar = K.Parte(Vector3.new(1, 5, 1), pal.Principal, Enum.Material.Slate)
					pilar.CFrame = CFrame.new(pie + Vector3.new(math.cos(ang) * 2, -2.5, math.sin(ang) * 2))
					pilar.Parent = K.Carpeta()
					K.Vida(pilar, 3)
					K.Tween(pilar, 0.2, { CFrame = pilar.CFrame + Vector3.new(0, 4, 0) }, Enum.EasingStyle.Back)
					task.delay(1.8, function()
						K.Tween(pilar, 0.8, { CFrame = pilar.CFrame - Vector3.new(0, 5, 0) })
					end)
				end
				K.Resplandor(m, pal.Acento, 1, 0.5)
			elseif estilo == "Raices" then
				for i = 1, 5 do
					local ang = i / 5 * math.pi * 2
					local raizP = K.Parte(Vector3.new(0.4, 3.5, 0.4), Color3.fromRGB(95, 70, 45), Enum.Material.Wood)
					raizP.CFrame = CFrame.new(pie + Vector3.new(math.cos(ang) * 1.6, -1.7, math.sin(ang) * 1.6))
						* CFrame.Angles(0.5, ang, 0)
					raizP.Parent = K.Carpeta()
					K.Vida(raizP, 4)
					K.Tween(raizP, 0.4, { CFrame = raizP.CFrame + Vector3.new(0, 2.2, 0) }, Enum.EasingStyle.Back)
					task.delay(3, function()
						K.Tween(raizP, 0.8, { Transparency = 1 })
					end)
				end
				K.Rafaga(pie, principal("LIFE", pal, 0.7), 10)
			else
				K.Rafaga(ra.Position, principal(e, pal, 0.8), 14)
				K.Rafaga(ra.Position, secundaria(e, pal, 0.8), 18)
				K.Resplandor(m, pal.Principal, 0.7, 0.5)
			end
		end)
	end
	if estilo == "Resurgimiento" then
		local col =
			K.Parte(Vector3.new(60, radio * 0.6, radio * 0.6), pal.Acento, Enum.Material.Neon, Enum.PartType.Cylinder)
		col.CFrame = CFrame.new(piso + Vector3.new(0, 30, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		col.Transparency = 0.4
		col.Parent = K.Carpeta()
		K.Vida(col, 1.6)
		K.Tween(col, 1.5, { Transparency = 1, Size = Vector3.new(80, radio * 1.2, radio * 1.2) })
		local a = K.Ancla(CFrame.new(piso + Vector3.new(0, 6, 0)), 4)
		a.Size = Vector3.new(radio * 1.5, 10, radio * 1.5)
		K.Rafaga(a, principal("LIFE", pal, 1.4), 80)
		K.Rafaga(a, secundaria("LIFE", pal, 1.4), 80)
		K.Pulso(pal.Acento, 1.4, 1.2)
	end
	local por = Cfg.PorCategoria[categoriaDe(id)]
	if por.Sacudida > 0 then
		K.Sacudir(piso, por.Sacudida * 0.5, 0.4, radio * 2)
	end
	local _ = esc
	sonido(SONIDO_ELEMENTO[e], piso, 0.5)
end

------------------------------------------------------------------------
-- Piezas del servidor: zonas
------------------------------------------------------------------------

-- Oculta una pieza del servidor solo en este cliente (y lo que cuelga de ella).
local function ocultar(inst: Instance)
	if inst:IsA("BasePart") then
		inst.LocalTransparencyModifier = 1
	end
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 1
		end
	end
end

local function radioPieza(p: BasePart): number
	if p:IsA("Part") and p.Shape == Enum.PartType.Ball then
		return p.Size.X / 2
	end
	return math.max(p.Size.Y, p.Size.Z) / 2
end

-- Llama `cada(dt, centro, t)` mientras la pieza exista; `fin` al irse.
local function mientras(pieza: BasePart, cada: (dt: number, centro: Vector3, t: number) -> (), fin: (() -> ())?)
	local t = 0
	K.Cada(function(dt: number): boolean
		if not pieza.Parent then
			if fin then
				fin()
			end
			return false
		end
		t += dt
		cada(dt, pieza.Position, t)
		return true
	end)
end

-- Cada `seg` segundos dentro de `mientras`.
local function cadaTanto(seg: number): (dt: number) -> boolean
	local acum = seg
	return function(dt: number): boolean
		acum += dt
		if acum >= seg then
			acum -= seg
			return true
		end
		return false
	end
end

local function puntoEn(centro: Vector3, radio: number): Vector3
	local ang = math.random() * math.pi * 2
	local d = math.sqrt(math.random()) * radio
	return centro + Vector3.new(math.cos(ang) * d, 0, math.sin(ang) * d)
end

-- Post-proceso mientras el jugador local está adentro de una zona.
local function tinteDentro(pieza: BasePart, radio: number, tinte: Color3, saturacion: number, brillo: number)
	local cc: ColorCorrectionEffect? = nil
	mientras(pieza, function(_dt: number, centro: Vector3)
		local ch = jugador.Character
		local r = ch and K.Raiz(ch)
		local dentro = r ~= nil and (r.Position - centro).Magnitude <= radio
		if dentro and not cc then
			local nuevo = Instance.new("ColorCorrectionEffect")
			nuevo.TintColor = Color3.new(1, 1, 1)
			nuevo.Parent = game:GetService("Lighting")
			K.Tween(nuevo, 0.4, { TintColor = tinte, Saturation = saturacion, Brightness = brillo })
			cc = nuevo
		elseif not dentro and cc then
			local viejo = cc
			cc = nil
			K.Tween(viejo, 0.4, { TintColor = Color3.new(1, 1, 1), Saturation = 0, Brightness = 0 })
			task.delay(0.45, function()
				viejo:Destroy()
			end)
		end
	end, function()
		local c = cc
		if c then
			K.Tween(c, 0.4, { TintColor = Color3.new(1, 1, 1), Saturation = 0, Brightness = 0 })
			task.delay(0.45, function()
				c:Destroy()
			end)
		end
	end)
end

local function vestirZona(pieza: BasePart, id: string, estilo: string)
	local e, pal = elementoDe(id), paletaDe(id)
	local radio = radioPieza(pieza)
	local piso = suelo(pieza.Position)
	ocultar(pieza)
	local alturaBase = piso.Y - pieza.Position.Y
	-- Un ancla del tamaño de la zona, a ras del suelo, que la sigue.
	local base = anclaZona(CFrame.new(piso + Vector3.new(0, 0.6, 0)), Vector3.new(radio * 1.8, 1, radio * 1.8))
	local alto = anclaZona(CFrame.new(piso + Vector3.new(0, 16, 0)), Vector3.new(radio * 1.8, 2, radio * 1.8))
	local suaves: { ParticleEmitter } = {}
	local function chorro(padre: BasePart, p: P, ritmo: number)
		p.Ritmo = ritmo
		local em = K.Emisor(padre, p)
		em.Rate = ritmo * K.Calidad()
		table.insert(suaves, em)
		return em
	end
	-- Siempre: un círculo en el suelo y su luz.
	local disco = K.Parte(Vector3.new(radio * 2, 0.05, radio * 2), pal.Principal)
	disco.Transparency = 1
	local dec = Instance.new("Decal")
	dec.Texture = T(if estilo == "Noche" or estilo == "Ejercito" or estilo == "Plaga" then "Runa" else "Anillo")
	dec.Color3 = pal.Principal
	dec.Face = Enum.NormalId.Top
	dec.Transparency = 0.35
	dec.Parent = disco
	disco.Parent = K.Carpeta()
	local luz = K.Luz(base, pal.Principal, 1.5, radio * 1.6, 0)
	local orbitas: { BasePart } = {}

	if estilo == "Corona" then
		for i = 1, 8 do
			local brasa = K.Parte(Vector3.one * 0.8, pal.Nucleo, Enum.Material.Neon, Enum.PartType.Ball)
			brasa.Parent = K.Carpeta()
			K.Estela(brasa, seq(pal.Nucleo, pal.Principal), 0.6, 0.4)
			local f = principal(e, pal, 0.35)
			f.Ritmo = 25
			K.Emisor(brasa, f)
			brasa:SetAttribute("Fase", i / 8 * math.pi * 2)
			table.insert(orbitas, brasa)
		end
		chorro(base, principal(e, pal, 0.5), 30)
	elseif estilo == "TormentaFuego" or estilo == "Brasero" then
		local f = principal(e, pal, 1.1)
		f.Velocidad = NumberRange.new(4, 10)
		chorro(base, f, if estilo == "Brasero" then 35 else 55)
		chorro(base, humo(e, pal, 1.2), 10)
		local brasas = secundaria(e, pal, 0.8)
		brasas.Aceleracion = Vector3.new(0, -25, 0)
		chorro(alto, brasas, if estilo == "Brasero" then 0 else 30)
		dec.Texture = T("Grieta")
		dec.Color3 = pal.Acento
	elseif estilo == "Cuchillas" then
		for i = 1, 5 do
			local hoja = K.Parte(Vector3.new(radio * 0.7, 0.15, 0.7), pal.Nucleo, Enum.Material.Neon)
			hoja.Transparency = 0.25
			hoja.Parent = K.Carpeta()
			K.Estela(hoja, seq(pal.Nucleo, pal.Principal), 0.5, 0.25)
			hoja:SetAttribute("Fase", i / 5 * math.pi * 2)
			table.insert(orbitas, hoja)
		end
		chorro(base, principal(e, pal, 0.8), 30)
	elseif estilo == "Ciclon" or estilo == "Tornado" then
		local niveles = if estilo == "Tornado" then 9 else 4
		for i = 1, niveles do
			local anillo = K.Parte(Vector3.new(1, 0.05, 1), pal.Principal)
			anillo.Transparency = 1
			local d = Instance.new("Decal")
			d.Texture = T("Viento")
			d.Color3 = if i % 2 == 0 then pal.Nucleo else pal.Principal
			d.Transparency = 0.3 + i * 0.03
			d.Face = Enum.NormalId.Top
			d.Parent = anillo
			local d2 = d:Clone()
			d2.Face = Enum.NormalId.Bottom
			d2.Parent = anillo
			anillo:SetAttribute("Nivel", i)
			anillo.Parent = K.Carpeta()
			table.insert(orbitas, anillo)
		end
		chorro(base, secundaria(e, pal, 1), 40)
		chorro(base, humo("EARTH", Cfg.Paletas.EARTH, 0.8), 8)
		if estilo == "Tornado" then
			for i = 1, 10 do
				local resto =
					K.Parte(Vector3.one * (0.5 + math.random()), Cfg.Paletas.EARTH.Oscuro, Enum.Material.Slate)
				resto.Parent = K.Carpeta()
				resto:SetAttribute("Escombro", i)
				table.insert(orbitas, resto)
			end
		end
	elseif estilo == "Terremoto" then
		dec.Texture = T("Grieta")
		dec.Color3 = pal.Oscuro
		dec.Transparency = 0.15
		chorro(base, principal(e, pal, 1), 18)
	elseif estilo == "Lluvia" then
		chorro(alto, humo("WATER", pal, 1.6), 10)
		local gotas: P = {
			Textura = Tex.Cuadro,
			Color = seq(pal.Nucleo, pal.Acento),
			Tamano = num(0.12),
			Transparencia = num(0.3, 0.4),
			Vida = NumberRange.new(0.5, 0.6),
			Velocidad = NumberRange.new(30, 34),
			Dispersion = Vector2.new(3, 3),
			Direccion = Enum.NormalId.Bottom,
			Orientacion = Enum.ParticleOrientation.VelocityParallel,
			Squash = num(4),
			Luz = 0.6,
			Mundo = true,
		}
		chorro(alto, gotas, 160)
	elseif estilo == "Abismo" then
		for i = 1, 3 do
			local remolino = K.Parte(Vector3.new(radio * (2.2 - i * 0.5), 0.05, radio * (2.2 - i * 0.5)), pal.Principal)
			remolino.Transparency = 1
			local d = Instance.new("Decal")
			d.Texture = T(if i == 2 then "Anillo" else "Viento")
			d.Color3 = if i == 3 then pal.Oscuro else pal.Acento
			d.Transparency = 0.25
			d.Face = Enum.NormalId.Top
			d.Parent = remolino
			remolino:SetAttribute("Nivel", i)
			remolino.Parent = K.Carpeta()
			table.insert(orbitas, remolino)
		end
		local hacia = secundaria("WATER", pal, 1)
		hacia.Hacia = true
		hacia.Forma = Enum.ParticleEmitterShape.Cylinder
		hacia.Mundo = false
		chorro(base, hacia, 40)
	elseif estilo == "Tempestad" or estilo == "Orbital" then
		local nube = humo("LIGHTNING", pal, if estilo == "Orbital" then 3 else 2)
		nube.Color = seq(pal.Oscuro, Color3.fromRGB(25, 22, 40))
		nube.Luz = 0
		nube.Sombra = 1
		nube.Transparencia = num(1, 0.2, 1)
		nube.Velocidad = NumberRange.new(1, 3)
		nube.Aceleracion = Vector3.zero
		chorro(alto, nube, if estilo == "Orbital" then 24 else 14)
		if estilo == "Orbital" then
			alto.CFrame = CFrame.new(piso + Vector3.new(0, 30, 0))
		end
	elseif estilo == "Jardin" or estilo == "Arbol" then
		chorro(base, secundaria("LIFE", pal, 1), 25)
		local hojas = principal("LIFE", pal, 0.8)
		hojas.Velocidad = NumberRange.new(1, 3)
		chorro(alto, hojas, if estilo == "Arbol" then 18 else 6)
		dec.Texture = T("Runa")
		-- Brotes que crecen por la zona.
		for _ = 1, math.floor(radio * 1.2 * K.Calidad()) do
			local pos = puntoEn(piso, radio * 0.9)
			local tallo = K.Parte(Vector3.new(0.15, 1 + math.random(), 0.15), pal.Principal, Enum.Material.Grass)
			tallo.CFrame = CFrame.new(pos) * CFrame.Angles(math.random() * 0.4 - 0.2, 0, math.random() * 0.4 - 0.2)
			tallo.Size = Vector3.new(0.15, 0.05, 0.15)
			tallo.Parent = K.Carpeta()
			local altoT = 1 + math.random()
			K.Tween(
				tallo,
				0.6 + math.random() * 0.6,
				{ Size = Vector3.new(0.15, altoT, 0.15), CFrame = tallo.CFrame + Vector3.new(0, altoT / 2, 0) },
				Enum.EasingStyle.Back
			)
			local flor = K.Parte(
				Vector3.one * 0.45,
				if math.random() < 0.5 then pal.Acento else pal.Nucleo,
				Enum.Material.Neon,
				Enum.PartType.Ball
			)
			flor.CFrame = CFrame.new(pos + Vector3.new(0, altoT, 0))
			flor.Size = Vector3.one * 0.05
			flor.Parent = K.Carpeta()
			K.Tween(flor, 0.9, { Size = Vector3.one * 0.45 }, Enum.EasingStyle.Back)
			table.insert(orbitas, tallo)
			table.insert(orbitas, flor)
			tallo:SetAttribute("Quieto", true)
			flor:SetAttribute("Quieto", true)
		end
		if estilo == "Arbol" then
			-- El árbol: tronco, copa de varias esferas y luz cálida.
			local tronco = K.Parte(Vector3.new(1.8, 8, 1.8), Color3.fromRGB(105, 75, 50), Enum.Material.Wood)
			tronco.CFrame = CFrame.new(piso + Vector3.new(0, 4, 0))
			tronco.Parent = K.Carpeta()
			tronco:SetAttribute("Quieto", true)
			table.insert(orbitas, tronco)
			for i = 1, 6 do
				local ang = i / 6 * math.pi * 2
				local copa = K.Parte(
					Vector3.one * (3.5 + math.random() * 1.5),
					pal.Principal,
					Enum.Material.Neon,
					Enum.PartType.Ball
				)
				copa.Transparency = 0.35
				copa.CFrame =
					CFrame.new(piso + Vector3.new(math.cos(ang) * 2, 8.5 + math.random() * 1.5, math.sin(ang) * 2))
				copa.Parent = K.Carpeta()
				copa:SetAttribute("Quieto", true)
				table.insert(orbitas, copa)
			end
			K.Luz(tronco, pal.Acento, 2, radio * 1.5, 0)
		end
	elseif estilo == "Noche" or estilo == "Ejercito" then
		local oscuridad = humo("DEATH", pal, 1.6)
		oscuridad.Color = seq(pal.Oscuro, Color3.fromRGB(8, 4, 14))
		oscuridad.Luz = 0
		oscuridad.Sombra = 1
		oscuridad.Transparencia = num(1, 0.3, 1)
		chorro(base, oscuridad, 22)
		chorro(base, secundaria("DEATH", pal, 1), 8)
		tinteDentro(pieza, radio, Color3.fromRGB(190, 170, 230), -0.5, -0.12)
		if estilo == "Ejercito" then
			local cupula = K.Parte(Vector3.one * radio * 2, pal.Oscuro, Enum.Material.ForceField, Enum.PartType.Ball)
			cupula.CFrame = CFrame.new(pieza.Position)
			cupula.Transparency = 0.3
			cupula.Parent = K.Carpeta()
			cupula:SetAttribute("Quieto", true)
			table.insert(orbitas, cupula)
		end
	elseif estilo == "Charco" or estilo == "Plaga" then
		if estilo == "Charco" then
			local charco = K.Parte(
				Vector3.new(0.12, radio * 2, radio * 2),
				pal.Oscuro,
				Enum.Material.Glass,
				Enum.PartType.Cylinder
			)
			charco.Transparency = 0.15
			charco.Reflectance = 0.25
			charco.CFrame = CFrame.new(piso + Vector3.new(0, 0.07, 0)) * CFrame.Angles(0, 0, math.pi / 2)
			charco.Parent = K.Carpeta()
			charco:SetAttribute("Quieto", true)
			table.insert(orbitas, charco)
			chorro(base, principal("POISON", pal, 1), 30)
			chorro(base, secundaria("POISON", pal, 0.8), 6)
		else
			local niebla = humo("POISON", pal, 2.4)
			niebla.Transparencia = num(1, 0.45, 1)
			chorro(base, niebla, 30)
			local moscas: P = {
				Textura = Tex.Cuadro,
				Color = seq(Color3.fromRGB(20, 25, 10)),
				Tamano = num(0.12),
				Transparencia = num(0.1),
				Vida = NumberRange.new(1, 2),
				Velocidad = NumberRange.new(3, 6),
				Arrastre = 0,
				Giro = NumberRange.new(0),
				Luz = 0,
				Sombra = 1,
				Mundo = true,
			}
			chorro(base, moscas, 40)
			chorro(base, principal("POISON", pal, 1.2), 20)
			tinteDentro(pieza, radio, Color3.fromRGB(200, 240, 160), -0.25, -0.05)
		end
	end

	-- Golpes y ráfagas periódicas según el estilo.
	local pulsoLento = cadaTanto(0.45)
	local pulsoRapido = cadaTanto(0.2)
	mientras(pieza, function(dt: number, centroPieza: Vector3, t: number)
		local c = centroPieza + Vector3.new(0, alturaBase, 0)
		base.CFrame = CFrame.new(c + Vector3.new(0, 0.6, 0))
		alto.CFrame = CFrame.new(c + Vector3.new(0, if estilo == "Orbital" then 30 else 16, 0))
		disco.CFrame = CFrame.new(c + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, t * 0.4, 0)
		luz.Brightness = 1.2 + math.sin(t * 7) * 0.4
		for i, o in orbitas do
			if o:GetAttribute("Quieto") then
				continue
			end
			local fase = o:GetAttribute("Fase")
			local nivel = o:GetAttribute("Nivel")
			local escombro = o:GetAttribute("Escombro")
			if typeof(fase) == "number" then
				local vel = if estilo == "Cuchillas" then 4 else 2.2
				local ang = fase + t * vel
				local r = radio * (if estilo == "Cuchillas" then 0.55 else 0.9)
				o.CFrame = CFrame.new(
					c + Vector3.new(math.cos(ang) * r, 1.5 + math.sin(t * 3 + i) * 0.4, math.sin(ang) * r)
				) * CFrame.Angles(0, -ang, 0)
			elseif typeof(nivel) == "number" then
				local h = if estilo == "Tornado"
					then nivel * 2.6
					elseif estilo == "Abismo" then 0.12 + nivel * 0.02
					else nivel * 1.6
				local r = if estilo == "Tornado"
					then radio * (0.25 + nivel * 0.09)
					elseif estilo == "Abismo" then radio * (2.2 - nivel * 0.5) / 2
					else radio * 0.95
				local giro = if nivel % 2 == 0 then -1 else 1
				o.Size = Vector3.new(r * 2, 0.05, r * 2)
				o.CFrame = CFrame.new(c + Vector3.new(0, h, 0)) * CFrame.Angles(0, t * (3 + nivel * 0.4) * giro, 0)
			elseif typeof(escombro) == "number" then
				local ang = escombro + t * 3
				local h = ((t * 4 + escombro * 2.3) % 20)
				local r = radio * (0.3 + h / 20 * 0.7)
				o.CFrame = CFrame.new(c + Vector3.new(math.cos(ang) * r, h, math.sin(ang) * r))
					* CFrame.Angles(t * 3, t * 2, 0)
			end
		end
		-- Eventos periódicos.
		if estilo == "TormentaFuego" and pulsoLento(dt) then
			local p = suelo(puntoEn(c, radio * 0.85))
			local pilar = K.Parte(Vector3.new(10, 2.2, 2.2), pal.Nucleo, Enum.Material.Neon, Enum.PartType.Cylinder)
			pilar.CFrame = CFrame.new(p + Vector3.new(0, 5, 0)) * CFrame.Angles(0, 0, math.pi / 2)
			pilar.Transparency = 0.25
			pilar.Parent = K.Carpeta()
			K.Vida(pilar, 0.6)
			K.Tween(pilar, 0.5, { Size = Vector3.new(14, 0.3, 0.3), Transparency = 1 })
			K.Rafaga(p, principal(e, pal, 1.2), 20)
			K.Destello(p, pal.Principal, 4, 14, 0.3)
		elseif
			(estilo == "Tempestad" or estilo == "Orbital")
			and pulsoRapido(dt)
			and math.random() < (if estilo == "Orbital" then 0.9 else 0.55)
		then
			local p = suelo(puntoEn(c, radio * 0.9))
			local desde = p
				+ Vector3.new(math.random() * 6 - 3, if estilo == "Orbital" then 30 else 16, math.random() * 6 - 3)
			K.Rayo(
				desde,
				p,
				pal.Principal,
				pal.Nucleo,
				{ Grosor = if estilo == "Orbital" then 0.4 else 0.25, Vida = 0.22, Parpadeos = 3, Ramas = 2 }
			)
			K.Rafaga(p, principal("LIGHTNING", pal, 1), 14)
			K.Disco(p, T("Anillo"), pal.Acento, 1, 5, 0.3, { Alfa = 0 })
			if estilo == "Orbital" and math.random() < 0.15 then
				K.Pulso(pal.Nucleo, 0.7, 0.35, 0.2)
				K.Sacudir(p, 0.8, 0.2, 70)
			end
			sonido("Rayo", p, 0.4)
		elseif estilo == "Terremoto" and pulsoLento(dt) then
			K.Onda(c, pal.Principal, radio * 0.9, 0.5, T("Anillo"))
			K.Escombros(suelo(puntoEn(c, radio * 0.8)), 3, pal.Oscuro, Enum.Material.Slate, 22)
			K.Rafaga(suelo(puntoEn(c, radio * 0.8)), principal("EARTH", pal, 1), 8)
			K.Sacudir(c, 0.9, 0.3, radio * 3)
		elseif estilo == "Lluvia" and pulsoRapido(dt) then
			K.Disco(
				suelo(puntoEn(c, radio * 0.9)),
				T("Anillo"),
				pal.Nucleo,
				0.3,
				2.4,
				0.6,
				{ Alfa = 0.3, Altura = 0.06 }
			)
		elseif estilo == "Corona" and pulsoLento(dt) then
			K.Rafaga(c + Vector3.new(0, 1, 0), secundaria(e, pal, 0.8), 8)
		elseif estilo == "Tornado" and pulsoLento(dt) then
			K.Sacudir(c, 0.5, 0.3, radio * 3)
		elseif estilo == "Charco" and pulsoRapido(dt) then
			K.Disco(
				suelo(puntoEn(c, radio * 0.8)),
				T("Anillo"),
				pal.Nucleo,
				0.2,
				1.4,
				0.4,
				{ Alfa = 0.3, Altura = 0.08 }
			)
		elseif estilo == "Jardin" and pulsoLento(dt) then
			K.Rafaga(suelo(puntoEn(c, radio * 0.8)) + Vector3.new(0, 0.5, 0), secundaria("LIFE", pal, 0.7), 4)
		end
	end, function()
		-- La zona terminó: todo se apaga suave.
		for _, em in suaves do
			em.Enabled = false
		end
		K.Tween(dec, 0.5, { Transparency = 1 })
		K.Tween(luz, 0.5, { Brightness = 0 })
		for _, o in orbitas do
			K.Tween(o, 0.5, { Transparency = 1 })
		end
		local lista: { Instance } = { base, alto, disco }
		for _, o in orbitas do
			table.insert(lista, o)
		end
		task.delay(3, function()
			for _, o in lista do
				o:Destroy()
			end
		end)
	end)
end

------------------------------------------------------------------------
-- Piezas del servidor: rayos (cadena, línea, dash), meteorito, ola, sombras,
-- muro y reacción
------------------------------------------------------------------------

local function extremos(p: BasePart): (Vector3, Vector3)
	local mitad = p.CFrame.LookVector * p.Size.Z / 2
	return p.Position - mitad, p.Position + mitad
end

local function vestirRayo(p: BasePart, id: string, estilo: string)
	local e, pal = elementoDe(id), paletaDe(id)
	local desde, hasta = extremos(p)
	ocultar(p)
	if K.Cercania(p.Position) <= 0 then
		return
	end
	if estilo == "Arco" or estilo == "Trifurcado" or estilo == "Red" or estilo == "Voltaje" then
		local grueso = if estilo == "Voltaje" then 0.45 elseif estilo == "Trifurcado" then 0.32 else 0.22
		K.Rayo(
			desde,
			hasta,
			pal.Principal,
			pal.Nucleo,
			{ Grosor = grueso, Vida = 0.3, Parpadeos = 4, Ramas = if estilo == "Red" then 3 else 1 }
		)
		if estilo == "Red" then
			task.delay(0.08, function()
				K.Rayo(desde, hasta, pal.Acento, pal.Nucleo, { Grosor = 0.12, Vida = 0.2, Parpadeos = 2, Ramas = 2 })
			end)
		end
		estallido(e, pal, hasta, if estilo == "Voltaje" then 1.2 else 0.8)
		if estilo == "Voltaje" then
			estallido(e, pal, desde, 1)
			K.Pulso(pal.Nucleo, 0.4, 0.25, 0.15)
		end
		sonido("Rayo", hasta, 0.5)
	elseif estilo == "Magma" or estilo == "Basalto" then
		local largo = (hasta - desde).Magnitude
		local dir = (hasta - desde).Unit
		local n = math.clamp(math.floor(largo / 3), 3, 14)
		for i = 1, n do
			task.delay(i * 0.04, function()
				local pos = suelo(desde + dir * (largo * i / n))
				if estilo == "Magma" then
					K.Rafaga(pos, principal("FIRE", pal, 1), 10)
					K.Rafaga(pos, secundaria("FIRE", pal, 0.8), 8)
					local grieta = K.Parte(Vector3.new(1.4, 0.1, largo / n + 0.6), pal.Acento, Enum.Material.Neon)
					grieta.CFrame = CFrame.lookAt(pos + Vector3.new(0, 0.06, 0), pos + dir + Vector3.new(0, 0.06, 0))
					grieta.Parent = K.Carpeta()
					K.Vida(grieta, 2.5)
					task.delay(0.6, function()
						K.Tween(grieta, 1.6, { Transparency = 1, Color = pal.Oscuro })
					end)
				else
					local alto = 3 + math.random() * 2.5
					local pua = K.Parte(Vector3.new(1.6, alto, 1.6), pal.Oscuro, Enum.Material.Basalt)
					pua.CFrame = CFrame.lookAt(pos, pos + dir)
						* CFrame.new(0, -alto / 2, 0)
						* CFrame.Angles(math.rad(-25), 0, math.rad(math.random() * 30 - 15))
					pua.Parent = K.Carpeta()
					K.Vida(pua, 2.5)
					K.Tween(pua, 0.1, { CFrame = pua.CFrame * CFrame.new(0, alto * 0.85, 0) }, Enum.EasingStyle.Back)
					K.Rafaga(pos, principal("EARTH", pal, 0.7), 6)
					task.delay(1.4, function()
						K.Tween(pua, 0.8, { CFrame = pua.CFrame * CFrame.new(0, -alto, 0), Transparency = 1 })
					end)
				end
			end)
		end
		K.Sacudir(desde, 0.6, 0.3, 50)
		sonido(SONIDO_ELEMENTO[e], desde, 0.5)
	elseif estilo == "Epidemia" then
		local a = K.Ancla(CFrame.new(desde), 1)
		local b = K.Ancla(CFrame.new(hasta), 1)
		local hz = K.Haz(
			K.Adjunto(a),
			K.Adjunto(b),
			seq(pal.Nucleo, pal.Principal),
			{ Ancho = 0.6, Textura = T("Humo"), Velocidad = 4, Curva = 3 }
		)
		task.delay(0.35, function()
			K.Tween(hz, 0.3, { Width0 = 0, Width1 = 0 })
		end)
		K.Rafaga(hasta, principal("POISON", pal, 0.8), 14)
		K.Rafaga(hasta, secundaria("POISON", pal, 0.6), 4)
	elseif estilo == "Cefiro" or estilo == "Ascenso" then
		-- Estela de viento a lo largo del desplazamiento.
		local largo = (hasta - desde).Magnitude
		local hoja = K.Parte(Vector3.new(2.2, 0.08, largo), pal.Nucleo, Enum.Material.Neon)
		hoja.Transparency = 0.55
		hoja.CFrame = p.CFrame
		hoja.Parent = K.Carpeta()
		K.Vida(hoja, 0.7)
		K.Tween(hoja, 0.6, { Transparency = 1, Size = Vector3.new(0.2, 0.08, largo) })
		local a = K.Ancla(p.CFrame, 1.5)
		a.Size = Vector3.new(1, 1, largo)
		K.Rafaga(a, principal("AIR", pal, 0.8), 30)
		K.Rafaga(desde, secundaria("AIR", pal, 1), 16)
		K.Onda(suelo(desde), pal.Principal, 4, 0.4, T("Viento"))
		if estilo == "Ascenso" then
			for i = 1, 4 do
				K.Disco(
					desde + Vector3.new(0, i * 2.5, 0),
					T("Viento"),
					pal.Principal,
					3,
					6,
					0.5,
					{ Giro = 8, Alfa = 0.3, Altura = 0 }
				)
			end
		end
		sonido("Viento", desde, 0.5)
	end
end

local function vestirMeteorito(p: BasePart, id: string)
	local pal = paletaDe(id)
	ocultar(p)
	local ficha = MagoElementalConfig.Fichas[id]
	local aviso = if ficha and ficha.Meteoro then ficha.Meteoro.Aviso else 2
	local inicio = p.Position
	local destino = suelo(inicio - Vector3.new(0, 60, 0))
	local roca = K.Parte(Vector3.one * 7, Color3.fromRGB(40, 28, 24), Enum.Material.Basalt, Enum.PartType.Ball)
	roca.CFrame = CFrame.new(inicio)
	roca.Parent = K.Carpeta()
	K.Vida(roca, aviso + 1)
	local nucleo = K.Parte(Vector3.one * 6.4, pal.Acento, Enum.Material.Neon, Enum.PartType.Ball)
	nucleo.Transparency = 0.35
	nucleo.Parent = roca
	local w = Instance.new("WeldConstraint")
	w.Part0 = roca
	w.Part1 = nucleo
	w.Parent = roca
	roca.Anchored = true
	local fuego = principal("FIRE", pal, 2.4)
	fuego.Ritmo = 120
	fuego.Velocidad = NumberRange.new(2, 6)
	fuego.Aceleracion = Vector3.new(0, 30, 0)
	K.Emisor(roca, fuego)
	local cola = humo("FIRE", pal, 2)
	cola.Ritmo = 40
	K.Emisor(roca, cola)
	K.Estela(roca, seq(pal.Nucleo, pal.Principal, pal.Oscuro), 6, 0.6)
	K.Luz(roca, pal.Principal, 6, 40, 0, true)
	local t0 = os.clock()
	K.Cada(function(): boolean
		if not roca.Parent then
			return false
		end
		local t = math.clamp((os.clock() - t0) / aviso, 0, 1)
		local pos = inicio:Lerp(destino, t * t) -- acelera al caer
		roca.CFrame = CFrame.new(pos + Vector3.new((1 - t) * 18, 0, (1 - t) * 8)) * CFrame.Angles(t * 6, t * 4, 0)
		return t < 1
	end)
end

local function vestirAvisoMeteorito(p: BasePart)
	local pal = Cfg.Paletas.FIRE
	ocultar(p)
	local radio = radioPieza(p)
	local piso = suelo(p.Position)
	local d = K.Disco(
		piso,
		T("Runa"),
		Color3.fromRGB(255, 50, 30),
		radio * 2,
		radio * 2,
		2.5,
		{ Giro = -2, Alfa = 0.1, Entrada = 0.2 }
	)
	local l = K.Luz(d, Color3.fromRGB(255, 60, 30), 1, radio * 2, 0)
	mientras(p, function(_dt: number, _c: Vector3, t: number)
		l.Brightness = 1 + t * 3 + math.sin(t * 20) * 0.8
		if math.floor(t * 4) ~= math.floor((t - 0.016) * 4) then
			K.Onda(piso, pal.Acento, radio, 0.35, T("Anillo"))
		end
	end, function()
		if d.Parent then
			d:Destroy()
		end
	end)
end

local function vestirImpactoMeteorito(p: BasePart, id: string)
	local pal = paletaDe(id)
	ocultar(p)
	local radio = radioPieza(p)
	local c = p.Position
	explosion("FIRE", pal, c, radio, 2.4)
	for i = 1, 3 do
		task.delay(i * 0.1, function()
			K.Onda(suelo(c), pal.Nucleo, radio * (1.2 + i * 0.4), 0.8, T("Anillo"))
		end)
	end
	-- Hongo de humo y pilares de fuego.
	local a = K.Ancla(CFrame.new(suelo(c) + Vector3.new(0, 6, 0)), 5)
	a.Size = Vector3.new(radio, 8, radio)
	local hongo = humo("FIRE", pal, 3.5)
	hongo.Velocidad = NumberRange.new(10, 18)
	hongo.Aceleracion = Vector3.new(0, 8, 0)
	K.Rafaga(a, hongo, 30)
	K.Escombros(suelo(c), 22, Color3.fromRGB(45, 32, 26), Enum.Material.Basalt, 55, NumberRange.new(0.6, 2.2))
	K.Sacudir(c, 3.2, 0.9, 120)
	K.Pulso(pal.Principal, 2, 1.3, 0.3)
	sonido("Explosion", c, 1, 0.7)
end

local function vestirOla(p: BasePart, id: string)
	local pal = paletaDe(id)
	ocultar(p)
	local ancho = p.Size.X
	local alto = 9
	local ola = Instance.new("Model")
	ola.Name = "Tsunami"
	ola.Parent = K.Carpeta()
	local cuerpo = K.Parte(Vector3.new(ancho, alto, 3.5), pal.Principal, Enum.Material.Glass)
	cuerpo.Transparency = 0.35
	cuerpo.Reflectance = 0.25
	cuerpo.Parent = ola
	local cresta = K.Parte(Vector3.new(ancho, 2.2, 2.2), pal.Nucleo, Enum.Material.Neon, Enum.PartType.Cylinder)
	cresta.Transparency = 0.4
	cresta.Parent = ola
	local frente = K.Parte(Vector3.new(ancho, alto * 0.7, 0.6), pal.Acento, Enum.Material.Neon)
	frente.Transparency = 0.6
	frente.Parent = ola
	local espuma = principal("WATER", pal, 1.6)
	espuma.Ritmo = 140
	espuma.Aceleracion = Vector3.new(0, -30, 0)
	K.Emisor(cresta, espuma)
	local bruma = humo("WATER", pal, 1.8)
	bruma.Ritmo = 30
	K.Emisor(cuerpo, bruma)
	K.Luz(cresta, pal.Acento, 2, 30, 0)
	local actual = p.CFrame
	mientras(p, function(dt: number, _c: Vector3, t: number)
		actual = actual:Lerp(p.CFrame, math.clamp(dt * 9, 0, 1))
		local base = CFrame.new(suelo(actual.Position)) * actual.Rotation
		local crece = math.clamp(t * 3, 0.2, 1)
		cuerpo.CFrame = base * CFrame.new(0, alto * crece / 2, 0)
		cuerpo.Size = Vector3.new(ancho, alto * crece, 3.5)
		cresta.CFrame = base * CFrame.new(0, alto * crece, -1.2) * CFrame.Angles(0, math.pi / 2, 0)
		frente.CFrame = base * CFrame.new(0, alto * crece * 0.35, -2)
		if math.random() < 0.08 then
			K.Sacudir(base.Position, 0.6, 0.2, 70)
		end
	end, function()
		K.Rafaga(cresta.Position, principal("WATER", pal, 2), 60)
		sonido("Agua", cresta.Position, 0.9, 0.8)
		for _, parte in ola:GetChildren() do
			if parte:IsA("BasePart") then
				K.Tween(parte, 0.5, { Transparency = 1 })
			end
		end
		task.delay(2, function()
			ola:Destroy()
		end)
	end)
	sonido("Agua", p.Position, 1, 0.6)
end

local function vestirSombra(p: BasePart, id: string)
	local pal = paletaDe(id)
	ocultar(p)
	local cuerpo = K.Parte(Vector3.new(2, 5, 1), pal.Oscuro)
	cuerpo.Transparency = 1
	cuerpo.Parent = K.Carpeta()
	local niebla = humo("DEATH", pal, 0.9)
	niebla.Color = seq(Color3.fromRGB(10, 4, 18), pal.Oscuro)
	niebla.Luz = 0
	niebla.Sombra = 1
	niebla.Transparencia = num(1, 0.15, 1)
	niebla.Mundo = true
	niebla.Ritmo = 30
	niebla.Velocidad = NumberRange.new(0.5, 1.5)
	niebla.Aceleracion = Vector3.new(0, 2, 0)
	local em = K.Emisor(cuerpo, niebla)
	local ojos: { BasePart } = {}
	for lado = -1, 1, 2 do
		local ojo = K.Parte(Vector3.new(0.25, 0.12, 0.1), pal.Acento, Enum.Material.Neon)
		ojo.Parent = K.Carpeta()
		K.Luz(ojo, pal.Acento, 0.6, 4, 0)
		ojo:SetAttribute("Lado", lado)
		table.insert(ojos, ojo)
	end
	local anterior = p.Position
	mientras(p, function(_dt: number, c: Vector3, t: number)
		local cf = p.CFrame
		cuerpo.CFrame = cf * CFrame.new(0, math.sin(t * 2) * 0.3, 0)
		for _, ojo in ojos do
			local lado = ojo:GetAttribute("Lado") :: number
			ojo.CFrame = cuerpo.CFrame * CFrame.new(lado * 0.3, 1.7, -0.5)
		end
		-- Cuando la sombra se lanza a atacar, deja un rastro.
		if (c - anterior).Magnitude > 2 then
			K.Rafaga(anterior, secundaria("DEATH", pal, 0.8), 6)
		end
		anterior = c
	end, function()
		em.Enabled = false
		for _, ojo in ojos do
			ojo:Destroy()
		end
		task.delay(2, function()
			cuerpo:Destroy()
		end)
	end)
end

local function vestirMuro(m: BasePart, id: string)
	local pal = paletaDe(id)
	if K.Cercania(m.Position) <= 0 then
		return
	end
	-- Sube desde el suelo: el muro de verdad se ve recién arriba.
	m.LocalTransparencyModifier = 1
	local copia = K.Parte(m.Size, pal.Principal, Enum.Material.Slate)
	copia.CFrame = m.CFrame - Vector3.new(0, m.Size.Y, 0)
	copia.Parent = K.Carpeta()
	K.Vida(copia, 0.6)
	K.Tween(copia, 0.3, { CFrame = m.CFrame }, Enum.EasingStyle.Back)
	task.delay(0.3, function()
		if m.Parent then
			m.LocalTransparencyModifier = 0
			m.Material = Enum.Material.Slate
		end
		copia:Destroy()
	end)
	local base = suelo(m.Position)
	local a = K.Ancla(CFrame.new(base + Vector3.new(0, 0.5, 0)) * m.CFrame.Rotation, 3)
	a.Size = Vector3.new(m.Size.X, 1, m.Size.Z + 2)
	K.Rafaga(a, principal("EARTH", pal, 1.3), 40)
	K.Escombros(base, 10, pal.Oscuro, Enum.Material.Slate, 25)
	K.Sacudir(base, 0.8, 0.3, 50)
	sonido("Roca", base, 0.7)
end

local function vestirReaccion(p: BasePart, id: string)
	local pal = paletaDe(id)
	ocultar(p)
	local c = p.Position
	K.Esfera(c, pal.Nucleo, 1, 7, 0.25)
	K.Esfera(c, pal.Acento, 2, 9, 0.45, Enum.Material.ForceField, 0.2)
	K.Rafaga(c, principal("POISON", pal, 1.6), 40)
	K.Rafaga(c, secundaria("POISON", pal, 1.4), 12)
	K.Onda(suelo(c), pal.Principal, 6, 0.5, T("Anillo"))
	K.Destello(c, pal.Principal, 6, 20, 0.4)
	K.Sacudir(c, 0.7, 0.25, 50)
	sonido("Explosion", c, 0.45, 1.3)
end

------------------------------------------------------------------------
-- Entradas
------------------------------------------------------------------------

local function alPiezaElemental(p: Instance)
	if not p:IsA("BasePart") then
		return
	end
	local id = p:GetAttribute("Habilidad")
	if typeof(id) ~= "string" then
		return
	end
	local r = Cfg.Recetas[id]
	local ok, err = pcall(function()
		if p.Name == "Rayo" and r and r.Pieza then
			vestirRayo(p, id, r.Pieza)
		elseif p.Name == "Meteorito" then
			vestirMeteorito(p, id)
		elseif p.Name == "Impacto" then
			vestirImpactoMeteorito(p, id)
		elseif p.Name == "Ola" then
			vestirOla(p, id)
		elseif p.Name == "Sombra" then
			vestirSombra(p, id)
		elseif p.Name == "MurallaTectonica" then
			vestirMuro(p, id)
		elseif p.Name == "Reaccion" then
			vestirReaccion(p, id)
		elseif p.Name == "ArbolTronco" or p.Name == "ArbolCopa" then
			ocultar(p) -- el árbol lo dibuja la zona
		end
	end)
	if not ok then
		warn(`[VfxMagoElemental] {p.Name} de {id}: {err}`)
	end
end

local function alPiezaZona(p: Instance)
	if not p:IsA("BasePart") then
		return
	end
	local ok, err = pcall(function()
		local r = Cfg.Recetas[p.Name]
		if p.Name == "AvisoMeteorito" then
			vestirAvisoMeteorito(p)
		elseif r and r.Zona then
			vestirZona(p, p.Name, r.Zona)
		end
	end)
	if not ok then
		warn(`[VfxMagoElemental] zona {p.Name}: {err}`)
	end
end

local function vigilar(nombre: string, fn: (Instance) -> ())
	local function conectar(carpeta: Instance)
		for _, hijo in carpeta:GetDescendants() do
			task.spawn(fn, hijo)
		end
		carpeta.DescendantAdded:Connect(function(hijo: Instance)
			-- Un cuadro de margen: los atributos y el tamaño llegan juntos.
			task.defer(fn, hijo)
		end)
	end
	local existente = Workspace:FindFirstChild(nombre)
	if existente then
		conectar(existente)
	end
	Workspace.ChildAdded:Connect(function(hijo: Instance)
		if hijo.Name == nombre and hijo:IsA("Folder") then
			conectar(hijo)
		end
	end)
end

vigilar("EfectosElementales", alPiezaElemental)
vigilar("ZonasCombate", alPiezaZona)

------------------------------------------------------------------------
-- Archimago: oveja (Polimorfia), bloque de hielo (Prisión) y el elemental
------------------------------------------------------------------------
-- Siguen a atributos que pone el servidor (`Polimorfia`, `PrisionHielo`:
-- vencimiento) y a la invocación de su carpeta. Solo dibujan.

local function mostrar(modelo: Model, visible: boolean)
	for _, d in modelo:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = if visible then 0 else 1
		end
	end
end

local function nubeTransformacion(pos: Vector3, pal: Paleta)
	K.Rafaga(pos, humo("AIR", pal, 0.7), 14)
	K.Rafaga(pos, secundaria("LIFE", pal, 0.6), 18)
	K.Destello(pos, pal.Principal, 3, 12, 0.25)
end

local ovejas: { [Model]: boolean } = {}
local function oveja(modelo: Model)
	if ovejas[modelo] then
		return
	end
	local hasta = modelo:GetAttribute("Polimorfia")
	local raiz = K.Raiz(modelo)
	if typeof(hasta) ~= "number" or not raiz then
		return
	end
	ovejas[modelo] = true
	local pal = Cfg.Paletas.ARCANE
	nubeTransformacion(raiz.Position, pal)
	mostrar(modelo, false)
	local partes: { BasePart } = {}
	local blanco = Color3.fromRGB(245, 245, 240)
	local function lana(tam: Vector3, off: CFrame)
		local p = K.Parte(tam, blanco, Enum.Material.Sand, Enum.PartType.Ball)
		p.Parent = K.Carpeta()
		K.Seguir(p, modelo, off, 30)
		table.insert(partes, p)
		return p
	end
	lana(Vector3.new(3, 2.4, 2.4), CFrame.new(0, -0.6, 0))
	lana(Vector3.new(1.6, 1.6, 1.6), CFrame.new(1.1, 0.2, 0))
	lana(Vector3.new(1.4, 1.4, 1.4), CFrame.new(-1.1, 0, 0.3))
	local cabeza =
		K.Parte(Vector3.new(0.9, 1, 0.8), Color3.fromRGB(60, 55, 55), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
	cabeza.Parent = K.Carpeta()
	K.Seguir(cabeza, modelo, CFrame.new(0, 0.1, -1.6), 30)
	table.insert(partes, cabeza)
	for _, xz in { { 0.8, 0.6 }, { -0.8, 0.6 }, { 0.8, -0.6 }, { -0.8, -0.6 } } do
		local pata = K.Parte(Vector3.new(0.3, 1.1, 0.3), Color3.fromRGB(60, 55, 55), Enum.Material.SmoothPlastic)
		pata.Parent = K.Carpeta()
		K.Seguir(pata, modelo, CFrame.new(xz[1], -2.2, xz[2]), 30)
		table.insert(partes, pata)
	end
	local brillo = K.Ancla(raiz.CFrame, 30)
	K.Seguir(brillo, modelo, CFrame.new(0, 1.6, 0), 30)
	table.insert(partes, brillo)
	local chispas = secundaria("LIFE", pal, 0.4)
	chispas.Ritmo = 6
	table.insert(partes, K.Chorro(brillo, chispas, 30) :: any)
	local function terminar()
		if not ovejas[modelo] then
			return
		end
		ovejas[modelo] = nil
		for _, p in partes do
			if p.Parent then
				p:Destroy()
			end
		end
		if modelo.Parent then
			mostrar(modelo, true)
			local r = K.Raiz(modelo)
			if r then
				nubeTransformacion(r.Position, pal)
			end
		end
	end
	local con: RBXScriptConnection? = nil
	con = modelo:GetAttributeChangedSignal("Polimorfia"):Connect(function()
		if modelo:GetAttribute("Polimorfia") == nil then
			terminar()
			if con then
				con:Disconnect()
			end
		end
	end)
	task.delay(math.clamp(hasta - Workspace:GetServerTimeNow(), 0, 30) + 0.3, function()
		terminar()
		if con then
			con:Disconnect()
		end
	end)
end

local prisiones: { [Model]: boolean } = {}
local function bloqueHielo(modelo: Model)
	if prisiones[modelo] then
		return
	end
	local hasta = modelo:GetAttribute("PrisionHielo")
	local raiz = K.Raiz(modelo)
	if typeof(hasta) ~= "number" or not raiz then
		return
	end
	prisiones[modelo] = true
	local pal = Cfg.Paletas.ICE
	local dura = math.clamp(hasta - Workspace:GetServerTimeNow(), 0.2, 10)
	local tam = modelo:GetExtentsSize() + Vector3.new(1.4, 1, 1.4)
	local bloque = K.Parte(tam * 0.4, pal.Principal, Enum.Material.Glass)
	bloque.Transparency = 0.35
	bloque.Reflectance = 0.25
	bloque.Parent = K.Carpeta()
	K.Vida(bloque, dura + 0.5)
	K.Seguir(bloque, modelo, CFrame.new(0, 0, 0), dura + 0.5)
	K.Tween(bloque, 0.18, { Size = tam }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local nucleo = K.Parte(tam * 0.85, pal.Acento, Enum.Material.Ice)
	nucleo.Transparency = 0.6
	nucleo.Parent = K.Carpeta()
	K.Vida(nucleo, dura + 0.5)
	K.Seguir(nucleo, modelo, CFrame.new(0, 0, 0), dura + 0.5)
	local escarcha = secundaria("WATER", pal, 0.6)
	escarcha.Ritmo = 10
	K.Chorro(bloque, escarcha, dura)
	K.Luz(bloque, pal.Principal, 1.5, 10, dura)
	K.Rafaga(raiz.Position, humo("WATER", pal, 0.8), 10)
	task.delay(dura, function()
		prisiones[modelo] = nil
		local r = K.Raiz(modelo)
		local pos = if r then r.Position else bloque.Position
		K.Escombros(pos, 14, pal.Principal, Enum.Material.Glass, 26, NumberRange.new(0.3, 0.9))
		K.Rafaga(pos, humo("WATER", pal, 0.9), 12)
		sonido("Agua", pos, 0.6, 1.4)
	end)
end

local function vigilarArchimago(modelo: Model)
	if modelo:GetAttribute("Polimorfia") then
		oveja(modelo)
	end
	if modelo:GetAttribute("PrisionHielo") then
		bloqueHielo(modelo)
	end
	modelo:GetAttributeChangedSignal("Polimorfia"):Once(function()
		if modelo:GetAttribute("Polimorfia") then
			oveja(modelo)
		end
	end)
	modelo:GetAttributeChangedSignal("PrisionHielo"):Once(function()
		if modelo:GetAttribute("PrisionHielo") then
			bloqueHielo(modelo)
		end
	end)
end

-- El elemental de fuego: un cuerpo de llamas que sigue a sus piezas.
local function vestirElemental(m: Instance)
	if not m:IsA("Model") or not m:GetAttribute("ElementalArchimago") then
		return
	end
	local torso = m:WaitForChild("Torso", 3)
	if not torso or not torso:IsA("BasePart") then
		return
	end
	mostrar(m, false)
	local pal = Cfg.Paletas.FIRE
	local cuerpo = principal("FIRE", pal, 0.55)
	cuerpo.Mundo = true
	cuerpo.Velocidad = NumberRange.new(2, 5)
	cuerpo.Ritmo = 55
	cuerpo.Forma = Enum.ParticleEmitterShape.Sphere
	K.Chorro(torso, cuerpo, 60)
	local brasas = secundaria("FIRE", pal, 0.5)
	brasas.Ritmo = 18
	K.Chorro(torso, brasas, 60)
	local nucleo = K.Emisor(torso, {
		Textura = T("Brillo"),
		Color = seq(pal.Nucleo, pal.Principal),
		Tamano = num(3, 4, 3),
		Transparencia = num(0.3, 0.1, 1),
		Vida = NumberRange.new(0.25, 0.35),
		Luz = 1,
		Brillo = 3,
		Mundo = false,
		Ritmo = 20,
	})
	nucleo.Enabled = true
	K.Luz(torso, pal.Principal, 2.5, 14, 60)
	K.Rafaga(torso.Position, principal("FIRE", pal, 1.2), 24)
	sonido("Explosion", torso.Position, 0.4, 1.2)
end

do
	local function conectarInv(carpeta: Instance)
		for _, h in carpeta:GetChildren() do
			task.spawn(vestirElemental, h)
		end
		carpeta.ChildAdded:Connect(function(h: Instance)
			task.defer(vestirElemental, h)
		end)
	end
	local existente = Workspace:FindFirstChild("InvocacionesArchimago")
	if existente then
		conectarInv(existente)
	end
	Workspace.ChildAdded:Connect(function(h: Instance)
		if h.Name == "InvocacionesArchimago" and h:IsA("Folder") then
			conectarInv(h)
		end
	end)
end

local function alAccion(lanzador: Model, id: string, extra: any)
	local r = Cfg.Recetas[id]
	if not r then
		return
	end
	terminarCarga(lanzador)
	soltarManos(lanzador, id)
	local objetivo: Model? = if typeof(extra) == "table"
			and typeof(extra.Objetivo) == "Instance"
			and extra.Objetivo:IsA("Model")
		then extra.Objetivo
		else nil
	local raiz = K.Raiz(lanzador)
	local h = habilidades[id]
	local centro: Vector3? = if typeof(extra) == "table" and typeof(extra.Centro) == "Vector3"
		then extra.Centro
		else nil
	if not centro then
		if h and h.Centro == "Objetivo" and objetivo then
			local ro = K.Raiz(objetivo)
			centro = if ro then ro.Position else nil
		end
		centro = centro or (raiz and raiz.Position)
	end
	local radio: number = if typeof(extra) == "table" and typeof(extra.Radio) == "number"
		then extra.Radio
		elseif h and typeof(h.Radio) == "number" then h.Radio
		else 10
	if r.Forma == "Proyectil" then
		if objetivo and objetivo ~= lanzador then
			proyectil(lanzador, objetivo, id, r)
		end
	elseif r.Forma == "Haz" then
		if objetivo then
			haz(lanzador, objetivo, id, r)
		end
	elseif r.Forma == "Impacto" then
		if objetivo then
			enObjetivo(objetivo, id, r)
		end
	elseif r.Forma == "Aura" then
		aura(lanzador, id, r)
	elseif r.Forma == "Party" then
		party(lanzador, id, r)
	elseif r.Forma == "Area" then
		if centro then
			area(lanzador, id, r, centro, radio)
		end
	elseif r.Forma == "Pieza" and raiz then
		-- El efecto grande lo viste la pieza del servidor; acá, el gesto.
		local pal, e = paletaDe(id), elementoDe(id)
		local mano = K.Mano(lanzador)
		if r.Estilo == "Pisoton" then
			K.Onda(suelo(raiz.Position), pal.Principal, 5, 0.4, T("Anillo"))
		elseif r.Estilo == "Invocacion" then
			runa(pal, raiz.Position, 5, 1.2, 3)
			K.Pulso(pal.Principal, 1, 0.8)
		end
		if mano then
			K.Esfera(mano.Position, pal.Nucleo, 0.4, 2.5, 0.18)
			K.Rafaga(mano.Position, secundaria(e, pal, 0.7), 10)
		end
	end
end

NetworkBridge.Client.OnEvent("CombateEvento", function(tipo: any, modelo: any, valor: any, extra: any)
	if typeof(modelo) ~= "Instance" or not modelo:IsA("Model") then
		return
	end
	if typeof(valor) == "string" and Cfg.Recetas[valor] then
		local ok, err = pcall(function()
			if tipo == "Accion" then
				alAccion(modelo, valor, extra)
				if (valor == "ARCHIMAGO_013" or valor == "ARCHIMAGO_018") and typeof(extra) == "table" then
					local obj = extra.Objetivo
					if typeof(obj) == "Instance" and obj:IsA("Model") then
						vigilarArchimago(obj)
					end
				end
			elseif tipo == "Casteo" then
				local d = if typeof(extra) == "table" and typeof(extra.Duracion) == "number"
					then extra.Duracion
					else 1.5
				carga(modelo, valor, math.clamp(d, 0.2, 6))
			end
		end)
		if not ok then
			warn(`[VfxMagoElemental] {tipo} {valor}: {err}`)
		end
	elseif tipo == "CasteoFin" or (tipo == "Estado" and valor == "Aturdido") then
		terminarCarga(modelo)
	end
end)

-- Si se va un personaje, se suelta su carga.
Players.PlayerRemoving:Connect(function(p: Player)
	local m = p.Character
	if m then
		terminarCarga(m)
	end
end)
