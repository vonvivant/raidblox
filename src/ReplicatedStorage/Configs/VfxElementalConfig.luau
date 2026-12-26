--!strict
-- VfxElementalConfig: cómo se ve cada una de las 80 habilidades del Mago
-- Elemental (docs/vfx.md). Solo visual: el daño, el alcance y los tiempos los
-- decide el servidor (MagoElementalConfig).
--
-- * Paletas: cuatro colores por elemento (núcleo, principal, oscuro y acento).
-- * Texturas: Roblox trae algunas (rbxasset://). El paquete propio
--   (assets/vfx/*.png) se sube desde Studio y su Id se pega acá; mientras esté
--   vacío se usa la de Roblox que más se le parece.
-- * Recetas: la forma del efecto (proyectil, área, haz, zona…), su estilo y su
--   escala. La categoría de la habilidad agranda el efecto, suma sacudida de
--   cámara (Cat III y IV) y un pulso de luz en pantalla (las legendarias).

local VfxElementalConfig = {}

export type Paleta = {
	Nucleo: Color3, -- lo más brillante (centro del fuego, chispa del rayo)
	Principal: Color3,
	Oscuro: Color3, -- humo, sombra, borde
	Acento: Color3,
}

VfxElementalConfig.Paletas = {
	FIRE = {
		Nucleo = Color3.fromRGB(255, 244, 190),
		Principal = Color3.fromRGB(255, 120, 30),
		Oscuro = Color3.fromRGB(70, 28, 18),
		Acento = Color3.fromRGB(255, 60, 20),
	},
	AIR = {
		Nucleo = Color3.fromRGB(245, 255, 255),
		Principal = Color3.fromRGB(175, 235, 250),
		Oscuro = Color3.fromRGB(120, 150, 165),
		Acento = Color3.fromRGB(120, 215, 235),
	},
	EARTH = {
		Nucleo = Color3.fromRGB(255, 205, 130),
		Principal = Color3.fromRGB(165, 118, 72),
		Oscuro = Color3.fromRGB(70, 52, 38),
		Acento = Color3.fromRGB(230, 160, 70),
	},
	WATER = {
		Nucleo = Color3.fromRGB(215, 245, 255),
		Principal = Color3.fromRGB(55, 150, 255),
		Oscuro = Color3.fromRGB(18, 55, 110),
		Acento = Color3.fromRGB(110, 230, 255),
	},
	LIGHTNING = {
		Nucleo = Color3.fromRGB(240, 245, 255),
		Principal = Color3.fromRGB(140, 125, 255),
		Oscuro = Color3.fromRGB(40, 30, 80),
		Acento = Color3.fromRGB(90, 205, 255),
	},
	LIFE = {
		Nucleo = Color3.fromRGB(240, 255, 210),
		Principal = Color3.fromRGB(105, 225, 115),
		Oscuro = Color3.fromRGB(35, 85, 40),
		Acento = Color3.fromRGB(255, 220, 120),
	},
	DEATH = {
		Nucleo = Color3.fromRGB(225, 185, 255),
		Principal = Color3.fromRGB(135, 55, 200),
		Oscuro = Color3.fromRGB(20, 8, 32),
		Acento = Color3.fromRGB(80, 255, 190),
	},
	POISON = {
		Nucleo = Color3.fromRGB(225, 255, 150),
		Principal = Color3.fromRGB(125, 225, 55),
		Oscuro = Color3.fromRGB(45, 70, 20),
		Acento = Color3.fromRGB(190, 90, 220),
	},
	-- Archimago (25/12): hielo cristalino y magia arcana.
	ICE = {
		Nucleo = Color3.fromRGB(240, 252, 255),
		Principal = Color3.fromRGB(150, 215, 255),
		Oscuro = Color3.fromRGB(40, 80, 130),
		Acento = Color3.fromRGB(200, 240, 255),
	},
	ARCANE = {
		Nucleo = Color3.fromRGB(245, 225, 255),
		Principal = Color3.fromRGB(185, 95, 255),
		Oscuro = Color3.fromRGB(45, 15, 80),
		Acento = Color3.fromRGB(110, 190, 255),
	},
} :: { [string]: Paleta }

-- Archimago: qué partículas (elemento del Mago Elemental) y qué paleta usa
-- cada elemento de sus hechizos. El arcano usa las chispas del rayo.
VfxElementalConfig.ArchimagoParticulas =
	{ Fuego = "FIRE", Hielo = "WATER", Electrico = "LIGHTNING", Arcano = "LIGHTNING" }
VfxElementalConfig.ArchimagoPaleta = { Fuego = "FIRE", Hielo = "ICE", Electrico = "LIGHTNING", Arcano = "ARCANE" }

-- Texturas del paquete propio (assets/vfx). Pegá el "rbxassetid://..." de cada
-- una después de subirla; vacío = se usa la de Roblox indicada en Respaldo.
VfxElementalConfig.Texturas = {
	Brillo = "", -- glow.png: brillo suave redondo
	Anillo = "", -- anillo.png: onda expansiva fina
	Runa = "", -- runa.png: círculo mágico para el suelo
	Grieta = "", -- grieta.png: suelo partido
	Chispa = "", -- chispa.png: chispa alargada
	Gota = "", -- gota.png
	Hoja = "", -- hoja.png
	Burbuja = "", -- burbuja.png
	Viento = "", -- viento.png: trazo de viento
	Llama = "", -- llama-4x4.png: flipbook de llama
	Humo = "", -- humo-4x4.png: flipbook de humo
	Rayo = "", -- rayo-4x4.png: flipbook de rayo
	Calavera = "", -- espiritu.png: alma / espectro
} :: { [string]: string }

VfxElementalConfig.Respaldo = {
	Brillo = "rbxasset://textures/particles/forcefield_glow_main.dds",
	Anillo = "rbxasset://textures/particles/explosion01_shockwave_main.dds",
	Runa = "rbxasset://textures/particles/forcefield_vortex_main.dds",
	Grieta = "rbxasset://textures/particles/explosion01_shockwave_main.dds",
	Chispa = "rbxasset://textures/particles/fire_sparks_main.dds",
	Gota = "rbxasset://textures/particles/sparkles_main.dds",
	Hoja = "rbxasset://textures/particles/SquareParticle.png",
	Burbuja = "rbxasset://textures/particles/forcefield_glow_main.dds",
	Viento = "rbxasset://textures/particles/forcefield_vortex_main.dds",
	Llama = "rbxasset://textures/particles/fire_main.dds",
	Humo = "rbxasset://textures/particles/smoke_main.dds",
	Rayo = "rbxasset://textures/particles/sparkles_main.dds",
	Calavera = "rbxasset://textures/particles/smoke_main.dds",
} :: { [string]: string }

-- Las texturas del paquete que son flipbooks de 4×4.
VfxElementalConfig.Flipbooks = { Llama = true, Humo = true, Rayo = true } :: { [string]: boolean }

function VfxElementalConfig.Textura(nombre: string): string
	local id = VfxElementalConfig.Texturas[nombre]
	if id and id ~= "" then
		return id
	end
	return VfxElementalConfig.Respaldo[nombre] or "rbxasset://textures/particles/sparkles_main.dds"
end

function VfxElementalConfig.EsFlipbook(nombre: string): boolean
	local id = VfxElementalConfig.Texturas[nombre]
	return id ~= nil and id ~= "" and VfxElementalConfig.Flipbooks[nombre] == true
end

-- Sonidos: los que trae Roblox, y espacio para los propios.
VfxElementalConfig.Sonidos = {
	Explosion = "rbxasset://sounds/impact_explosion_03.mp3",
	Agua = "rbxasset://sounds/impact_water.mp3",
	Chapoteo = "rbxasset://sounds/action_swim.mp3",
	Rayo = "", -- trueno / chasquido eléctrico
	Viento = "",
	Roca = "",
	Magia = "", -- lanzamiento genérico
	Curacion = "",
	Sombra = "",
	Veneno = "",
} :: { [string]: string }

-- Escala por categoría (I a IV), sacudida y pulso de pantalla.
VfxElementalConfig.PorCategoria = {
	{ Escala = 1, Sacudida = 0, Pulso = 0 },
	{ Escala = 1.3, Sacudida = 0.4, Pulso = 0 },
	{ Escala = 1.7, Sacudida = 1.2, Pulso = 0.6 },
	{ Escala = 2.4, Sacudida = 2.6, Pulso = 1.6 },
}

export type Receta = {
	-- Qué dibuja el cliente al recibir la acción.
	Forma: "Proyectil" | "Area" | "Haz" | "Impacto" | "Aura" | "Party" | "Pieza",
	Estilo: string,
	-- Proyectiles
	Vel: number?,
	Tam: number?,
	Curva: number?,
	-- Lo que queda sobre el objetivo (segundos)
	Persiste: number?,
	-- Pieza del servidor que se viste (rayo, zona, muro…): su estilo.
	Pieza: string?,
	Zona: string?,
	Radio: number?,
}

-- Las 80. Forma = lo que se dibuja con la acción. Pieza / Zona = cómo se viste
-- lo que pone el servidor (rayos de cadena y línea, zonas, meteorito, ola…).
VfxElementalConfig.Recetas = {
	-- Fuego: llamas, brasas, humo y calor.
	FIRE_001 = { Forma = "Proyectil", Estilo = "Bola", Vel = 120, Tam = 0.9 },
	FIRE_002 = { Forma = "Proyectil", Estilo = "Ascua", Vel = 95, Tam = 0.8, Persiste = 4 },
	FIRE_003 = { Forma = "Area", Estilo = "Abanico" },
	FIRE_004 = { Forma = "Haz", Estilo = "Marca", Persiste = 6 },
	FIRE_005 = { Forma = "Area", Estilo = "Explosion" },
	FIRE_006 = { Forma = "Pieza", Estilo = "Lanzamiento", Pieza = "Magma" },
	FIRE_007 = { Forma = "Area", Estilo = "Encendido", Zona = "Corona" },
	FIRE_008 = { Forma = "Area", Estilo = "Encendido", Zona = "TormentaFuego" },
	FIRE_009 = { Forma = "Area", Estilo = "Supernova" },
	FIRE_010 = { Forma = "Area", Estilo = "Invocacion", Zona = "Brasero" },

	-- Aire: trazos de viento, remolinos y polvo.
	AIR_001 = { Forma = "Proyectil", Estilo = "Cuchilla", Vel = 150, Tam = 1 },
	AIR_002 = { Forma = "Pieza", Estilo = "Impulso", Pieza = "Cefiro" },
	AIR_003 = { Forma = "Proyectil", Estilo = "Rafaga", Vel = 130, Tam = 1.2 },
	AIR_004 = { Forma = "Proyectil", Estilo = "Silencio", Vel = 140, Tam = 0.7, Persiste = 3 },
	AIR_005 = { Forma = "Area", Estilo = "Vendaval" },
	AIR_006 = { Forma = "Pieza", Estilo = "Impulso", Pieza = "Ascenso" },
	AIR_007 = { Forma = "Area", Estilo = "Vacio" },
	AIR_008 = { Forma = "Area", Estilo = "Encendido", Zona = "Cuchillas" },
	AIR_009 = { Forma = "Area", Estilo = "Encendido", Zona = "Ciclon" },
	AIR_010 = { Forma = "Area", Estilo = "Encendido", Zona = "Tornado" },

	-- Tierra: roca, polvo, grietas y peso.
	EARTH_001 = { Forma = "Proyectil", Estilo = "Roca", Vel = 105, Tam = 1.1 },
	EARTH_002 = { Forma = "Aura", Estilo = "Granito", Persiste = 6 },
	EARTH_003 = { Forma = "Impacto", Estilo = "Grilletes", Persiste = 3 },
	EARTH_004 = { Forma = "Pieza", Estilo = "Lanzamiento", Pieza = "Basalto" },
	EARTH_005 = { Forma = "Pieza", Estilo = "Pisoton", Pieza = "Muro" },
	EARTH_006 = { Forma = "Aura", Estilo = "Obsidiana", Persiste = 6 },
	EARTH_007 = { Forma = "Area", Estilo = "Prisma" },
	EARTH_008 = { Forma = "Party", Estilo = "Bastion", Radio = 18 },
	EARTH_009 = { Forma = "Area", Estilo = "Sepultura" },
	EARTH_010 = { Forma = "Area", Estilo = "Pisoton", Zona = "Terremoto" },

	-- Agua: chorros, gotas, espuma y bruma.
	WATER_001 = { Forma = "Proyectil", Estilo = "Chorro", Vel = 140, Tam = 0.8 },
	WATER_002 = { Forma = "Haz", Estilo = "Bruma" },
	WATER_003 = { Forma = "Proyectil", Estilo = "Remolino", Vel = 100, Tam = 1.1 },
	WATER_004 = { Forma = "Impacto", Estilo = "Escarcha", Persiste = 4 },
	WATER_005 = { Forma = "Party", Estilo = "Marea", Radio = 18 },
	WATER_006 = { Forma = "Area", Estilo = "Oleada" },
	WATER_007 = { Forma = "Impacto", Estilo = "Prision", Persiste = 3 },
	WATER_008 = { Forma = "Area", Estilo = "Encendido", Zona = "Lluvia" },
	WATER_009 = { Forma = "Area", Estilo = "Encendido", Zona = "Abismo" },
	WATER_010 = { Forma = "Pieza", Estilo = "Invocacion", Pieza = "Tsunami" },

	-- Electricidad: rayos quebrados, chispas y destellos.
	LIGHTNING_001 = { Forma = "Haz", Estilo = "Chispazo" },
	LIGHTNING_002 = { Forma = "Pieza", Estilo = "Lanzamiento", Pieza = "Arco" },
	LIGHTNING_003 = { Forma = "Haz", Estilo = "Descarga", Persiste = 2 },
	LIGHTNING_004 = { Forma = "Pieza", Estilo = "Impulso", Pieza = "Voltaje" },
	LIGHTNING_005 = { Forma = "Pieza", Estilo = "Lanzamiento", Pieza = "Trifurcado" },
	LIGHTNING_006 = { Forma = "Impacto", Estilo = "Jaula", Persiste = 3 },
	LIGHTNING_007 = { Forma = "Area", Estilo = "Conductividad" },
	LIGHTNING_008 = { Forma = "Pieza", Estilo = "Lanzamiento", Pieza = "Red" },
	LIGHTNING_009 = { Forma = "Area", Estilo = "Encendido", Zona = "Tempestad" },
	LIGHTNING_010 = { Forma = "Area", Estilo = "Encendido", Zona = "Orbital" },

	-- Vida: hojas, motas doradas, savia y luz.
	LIFE_001 = { Forma = "Haz", Estilo = "Brote" },
	LIFE_002 = { Forma = "Haz", Estilo = "Savia", Persiste = 6 },
	LIFE_003 = { Forma = "Haz", Estilo = "Semilla", Persiste = 6 },
	LIFE_004 = { Forma = "Haz", Estilo = "Depuracion" },
	LIFE_005 = { Forma = "Area", Estilo = "Encendido", Zona = "Jardin" },
	LIFE_006 = { Forma = "Party", Estilo = "Raices", Radio = 18 },
	LIFE_007 = { Forma = "Party", Estilo = "Esporas", Radio = 18 },
	LIFE_008 = { Forma = "Area", Estilo = "Encendido", Zona = "Arbol" },
	LIFE_009 = { Forma = "Party", Estilo = "Latido", Radio = 20 },
	LIFE_010 = { Forma = "Party", Estilo = "Resurgimiento", Radio = 26 },

	-- Muerte: almas, humo negro, sellos y vacío.
	DEATH_001 = { Forma = "Haz", Estilo = "Drenaje" },
	DEATH_002 = { Forma = "Haz", Estilo = "Sello", Persiste = 6 },
	DEATH_003 = { Forma = "Proyectil", Estilo = "Aguja", Vel = 160, Tam = 0.6 },
	DEATH_004 = { Forma = "Haz", Estilo = "Susurro", Persiste = 4 },
	DEATH_005 = { Forma = "Area", Estilo = "Cosecha" },
	DEATH_006 = { Forma = "Haz", Estilo = "Lazo", Persiste = 4 },
	DEATH_007 = { Forma = "Area", Estilo = "Sudario" },
	DEATH_008 = { Forma = "Area", Estilo = "Encendido", Zona = "Noche" },
	DEATH_009 = { Forma = "Aura", Estilo = "Pacto", Persiste = 8 },
	DEATH_010 = { Forma = "Area", Estilo = "Invocacion", Zona = "Ejercito" },

	-- Veneno: burbujas, nubes ácidas y goteo.
	POISON_001 = { Forma = "Proyectil", Estilo = "Dardo", Vel = 150, Tam = 0.6, Persiste = 4 },
	POISON_002 = { Forma = "Area", Estilo = "Esporas" },
	POISON_003 = { Forma = "Proyectil", Estilo = "Acido", Vel = 110, Tam = 0.9, Persiste = 4 },
	POISON_004 = { Forma = "Proyectil", Estilo = "Aguja", Vel = 160, Tam = 0.6, Persiste = 4 },
	POISON_005 = { Forma = "Area", Estilo = "Encendido", Zona = "Charco" },
	POISON_006 = { Forma = "Proyectil", Estilo = "Paralisis", Vel = 130, Tam = 0.8, Persiste = 2 },
	POISON_007 = { Forma = "Proyectil", Estilo = "Debilidad", Vel = 110, Tam = 0.9, Persiste = 6 },
	POISON_008 = { Forma = "Pieza", Estilo = "Lanzamiento", Pieza = "Reaccion" },
	POISON_009 = { Forma = "Pieza", Estilo = "Lanzamiento", Pieza = "Epidemia" },
	POISON_010 = { Forma = "Area", Estilo = "Encendido", Zona = "Plaga" },

	-- Archimago (25/12): reusa el mismo lenguaje con sus paletas.
	ARCHIMAGO_001 = { Forma = "Proyectil", Estilo = "Ascua", Vel = 70, Tam = 0.95, Persiste = 4 },
	ARCHIMAGO_002 = { Forma = "Proyectil", Estilo = "Aguja", Vel = 85, Tam = 0.8 },
	ARCHIMAGO_003 = { Forma = "Pieza", Estilo = "Lanzamiento", Pieza = "Arco" },
	ARCHIMAGO_004 = { Forma = "Aura", Estilo = "Obsidiana", Persiste = 8 },
	ARCHIMAGO_005 = { Forma = "Pieza", Estilo = "Impulso", Pieza = "Voltaje" },
	ARCHIMAGO_006 = { Forma = "Area", Estilo = "Oleada" },
	ARCHIMAGO_007 = { Forma = "Proyectil", Estilo = "Dardo", Vel = 60, Tam = 0.65 },
	ARCHIMAGO_008 = { Forma = "Aura", Estilo = "Pacto", Persiste = 2 },
	ARCHIMAGO_009 = { Forma = "Pieza", Estilo = "Invocacion" },
	ARCHIMAGO_010 = { Forma = "Area", Estilo = "Encendido", Zona = "Lluvia" },
	ARCHIMAGO_011 = { Forma = "Pieza", Estilo = "Lanzamiento", Pieza = "Red" },
	ARCHIMAGO_012 = { Forma = "Aura", Estilo = "Granito", Persiste = 6 },
	ARCHIMAGO_013 = { Forma = "Impacto", Estilo = "Grilletes", Persiste = 1 },
	ARCHIMAGO_014 = { Forma = "Pieza", Estilo = "Impulso" },
	ARCHIMAGO_015 = { Forma = "Area", Estilo = "Encendido", Zona = "Charco" },
	ARCHIMAGO_016 = { Forma = "Area", Estilo = "Vendaval" },
	ARCHIMAGO_017 = { Forma = "Area", Estilo = "Encendido", Zona = "TormentaFuego" },
	ARCHIMAGO_018 = { Forma = "Impacto", Estilo = "Prision", Persiste = 5 },
	ARCHIMAGO_019 = { Forma = "Aura", Estilo = "Pacto", Persiste = 10 },
	ARCHIMAGO_020 = { Forma = "Area", Estilo = "Abanico" },
	ARCHIMAGO_021 = { Forma = "Area", Estilo = "Invocacion" },
	ARCHIMAGO_021_Ataque = { Forma = "Proyectil", Estilo = "Bola", Vel = 60, Tam = 0.7 },
	ARCHIMAGO_022 = { Forma = "Area", Estilo = "Encendido", Zona = "Abismo" },
	ARCHIMAGO_023 = { Forma = "Aura", Estilo = "Pacto", Persiste = 10 },
	ARCHIMAGO_024 = { Forma = "Aura", Estilo = "Obsidiana", Persiste = 8 },
	ARCHIMAGO_025 = { Forma = "Aura", Estilo = "Pacto", Persiste = 20 },
	ARCHIMAGO_026 = { Forma = "Area", Estilo = "Supernova" },
	ARCHIMAGO_027 = { Forma = "Party", Estilo = "Bastion", Radio = 35 },
	ARCHIMAGO_028 = { Forma = "Pieza", Estilo = "Invocacion" },
	ARCHIMAGO_029 = { Forma = "Aura", Estilo = "Granito", Persiste = 6 },
	ARCHIMAGO_030 = { Forma = "Party", Estilo = "Resurgimiento", Radio = 30 },
} :: { [string]: Receta }

return VfxElementalConfig
