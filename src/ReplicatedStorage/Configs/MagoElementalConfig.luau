--!strict
-- MagoElementalConfig: la clase Mago Elemental (Maestro de los Ocho Elementos /
-- Peregrino de los Templos). docs/mago-elemental.md.
--
-- Ocho elementos × diez habilidades = 80, en un orden FIJO: el índice en
-- `Habilidades` es el que viaja en `UsarHabilidad` y nunca cambia de
-- significado. FIRE_001 = 1 … FIRE_010 = 10, AIR_001 = 11 … POISON_010 = 80
-- (ver `IndiceDe`). Los SkillIds, nombres, categorías (4/3/2/1 por elemento),
-- recargas (2–3 / 120 / 600 / 1200 s) y las ocho legendarias son el contrato
-- del catálogo del diseñador. Costos de maná: las propuestas del catálogo.
-- Daños, radios, duraciones, topes y demás números que el catálogo no fija
-- son PROVISIONALES y viven acá (una sola fuente de verdad).
--
-- Un personaje solo puede lanzar las diez de su elemento consagrado
-- (ReglasElementales.Autoriza, en el servidor, antes de cobrar). Sin
-- consagración, ninguna. No hay equipamiento: las diez se usan siempre,
-- tengan o no tarjeta en una barra.
--
-- Cada habilidad tiene una `Ficha` con su mecánica: `Handler = "Motor"` son
-- las que resuelve el motor común con sus efectos (daño, venenos, control,
-- curas, auras); el resto nombra un manejador de MagoElementalManager, que
-- también pasa por el motor (nunca toca la vida a mano).

local HabilidadTipos = require(script.Parent.HabilidadTipos)

type Habilidad = HabilidadTipos.Habilidad
type Efecto = HabilidadTipos.Efecto

export type ElementId = "FIRE" | "AIR" | "EARTH" | "WATER" | "LIGHTNING" | "LIFE" | "DEATH" | "POISON"

export type InfoElemento = {
	Id: ElementId,
	Nombre: string,
	Rol: string,
	-- Elemento de daño del motor (HabilidadTipos.Elemento): resistencias.
	ElementoDanio: string,
	Color: Color3,
}

-- Parámetros de una zona (ME_Zona): un área que actúa cada `Intervalo` s.
export type ParamZona = {
	Duracion: number,
	Intervalo: number,
	Radio: number,
	-- Cuántas veces como mucho afecta a un mismo enemigo / por pulso.
	MaxImpactos: number,
	MaxObjetivos: number?,
	EfectosEnemigos: { Efecto }?,
	-- Aliados: el Mago y su Party dentro de la zona (sin afinidades).
	EfectosAliados: { Efecto }?,
	EscudoAliados: { Base: number, Factor: number, Max: number, Duracion: number }?,
	-- "Propio": centrada en el Mago y lo sigue. "Punto": donde se apuntó.
	Centro: "Propio" | "Punto",
	-- Arrastre hacia el centro (studs por pulso): solo NPC desplazables.
	Arrastre: number?,
	-- Aturde cada N pulsos (control limitado; el motor aplica inmunidades).
	AturdirCada: number?,
	DuracionAturdir: number?,
	-- Interrumpe cada N pulsos.
	InterrumpirCada: number?,
	-- Pieza de aviso: "Disco" o "Cupula".
	Forma: string?,
	-- Estructura visual (el árbol de Vida): solo apariencia, sin colisión.
	Estructura: string?,
}

export type Ficha = {
	Tipo: string, -- tipo táctico del catálogo
	Mecanica: string, -- mecánica del catálogo (texto)
	Handler: string, -- "Motor" o el Especial (ME_*)
	Vfx: "Proyectil" | "Area" | "Impacto" | "Propio" | "Haz" | "Zona" | "Linea" | "Cadena",
	-- Parámetros de los manejadores (cada uno lee el suyo).
	Zona: ParamZona?,
	Party: {
		Radio: number,
		Efectos: { Efecto },
		Escudo: { Base: number, Factor: number, Max: number, Duracion: number }?,
		Purificar: boolean?,
	}?,
	Escudo: { Base: number, Factor: number, Max: number, Duracion: number }?,
	Cadena: { Total: number, Radio: number, Caida: number, Efectos: { Efecto } }?,
	Linea: { Largo: number, Ancho: number, Max: number, Efectos: { Efecto } }?,
	Dash: { Distancia: number, Subida: number?, Caida: number?, Atras: boolean? }?,
	Muro: { Tam: Vector3, Distancia: number, Duracion: number, Paso: number, Libre: number }?,
	Marca: { Duracion: number, Probabilidad: number }?,
	Drenaje: { Robo: number, MaxCuraFraccion: number, Efecto: Efecto, Radio: number?, MaxObjetivos: number? }?,
	Limpiar: { Cantidad: number }?,
	Pacto: { Costo: number, VidaMinima: number, Bono: number, Duracion: number }?,
	Sombras: {
		Cantidad: number,
		Duracion: number,
		Intervalo: number,
		Radio: number,
		Efecto: Efecto,
	}?,
	Meteoro: { Aviso: number, Radio: number, Efectos: { Efecto }, Residuo: ParamZona }?,
	Ola: { Largo: number, Ancho: number, Pasos: number, Duracion: number, Efectos: { Efecto } }?,
	Detonar: { PorDosis: number, FactorRestante: number, Maximo: number }?,
	Epidemia: { Saltos: number, Radio: number, DosisMax: number }?,
	Debilitar: { Cadencia: number, Defensa: number, Duracion: number }?,
	Lazo: { Duracion: number, Factor: number }?,
	Conductividad: { Duracion: number, Bono: number, Radio: number }?,
	-- Probabilidad extra de crítico SOLO para el golpe de esta habilidad
	-- (Supernova). Acotada por ClassConfig.CriticoMaximo en el motor.
	CriticoExtra: number?,
}

local MagoElementalConfig = {}

MagoElementalConfig.ClaseId = "MagoElemental"
-- Alias de diseño (documento anterior). NO es una clase jugable: solo se
-- reconoce al importar datos de diseño. Nunca se guarda en un perfil.
MagoElementalConfig.AliasDiseno = "ELEMENTAL_MAGE"

MagoElementalConfig.Orden = {
	"FIRE",
	"AIR",
	"EARTH",
	"WATER",
	"LIGHTNING",
	"LIFE",
	"DEATH",
	"POISON",
} :: { ElementId }

MagoElementalConfig.Elementos = {
	FIRE = {
		Id = "FIRE",
		Nombre = "Fuego",
		Rol = "DPS mágico AoE / Burn / Burst",
		ElementoDanio = "Fuego",
		Color = Color3.fromRGB(255, 120, 30),
	},
	AIR = {
		Id = "AIR",
		Nombre = "Aire",
		Rol = "Movilidad / Knockback / Silence",
		ElementoDanio = "Aire",
		Color = Color3.fromRGB(190, 235, 255),
	},
	EARTH = {
		Id = "EARTH",
		Nombre = "Tierra",
		Rol = "Defensa / Escudos / Root / Stun",
		ElementoDanio = "Tierra",
		Color = Color3.fromRGB(150, 110, 70),
	},
	WATER = {
		Id = "WATER",
		Nombre = "Agua",
		Rol = "Slow / Control / Curación menor",
		ElementoDanio = "Agua",
		Color = Color3.fromRGB(60, 140, 255),
	},
	LIGHTNING = {
		Id = "LIGHTNING",
		Nombre = "Electricidad",
		Rol = "Chain Damage / Stun / Burst rápido",
		ElementoDanio = "Electrico",
		Color = Color3.fromRGB(255, 240, 90),
	},
	LIFE = {
		Id = "LIFE",
		Nombre = "Vida",
		Rol = "Regeneración / Escudos / Purificación",
		ElementoDanio = "Vida",
		Color = Color3.fromRGB(90, 230, 110),
	},
	DEATH = {
		Id = "DEATH",
		Nombre = "Muerte",
		Rol = "Maldiciones / Lifesteal / Daño necrótico",
		ElementoDanio = "Muerte",
		Color = Color3.fromRGB(130, 70, 170),
	},
	POISON = {
		Id = "POISON",
		Nombre = "Veneno",
		Rol = "DoT / Stacks / Armor Reduction",
		ElementoDanio = "Veneno",
		Color = Color3.fromRGB(120, 220, 60),
	},
} :: { [string]: InfoElemento }

MagoElementalConfig.Categorias = {
	{ Nombre = "I · Básicas", Recarga = "2-3 s" },
	{ Nombre = "II · Mayores", Recarga = "2 min" },
	{ Nombre = "III · Épicas", Recarga = "10 min" },
	{ Nombre = "IV · Legendaria", Recarga = "20 min" },
}

-- Recargas fijas por categoría (contrato del catálogo; Cat I: 2,5 o 3 s).
MagoElementalConfig.RecargaCategoria = { [2] = 120, [3] = 600, [4] = 1200 } :: { [number]: number }
-- Reparto por categoría y elemento (contrato).
MagoElementalConfig.PorCategoria = { 4, 3, 2, 1 }

-- Topes globales y números provisionales comunes (balance central).
MagoElementalConfig.Balance = {
	-- Tierra: el catálogo deja la escuela «según la configuración del motor».
	EscuelaTierra = "Magico",
	-- Zonas, sombras y estructuras vivas a la vez por Mago (presupuesto).
	MaxZonasPorMago = 3,
	MaxSombrasPorMago = 5,
	MaxMurosPorMago = 1,
	-- Zonas: pulsos como mucho por segundo en todo el servidor sí los acota
	-- ZonasCombate; acá, objetivos por pulso por defecto.
	ObjetivosPorPulso = 8,
	-- Cadenas: tope absoluto de saltos.
	MaxCadena = 5,
	-- Venenos: nombre del veneno elemental y dosis máximas por fuente.
	Toxina = "ToxinaElemental",
	DosisToxina = 6,
	Quemadura = "Quemadura",
	DosisQuemadura = 3,
	-- Tolerancia (studs) del punto apuntado respecto del alcance.
	ToleranciaPunto = 4,
	-- Radio de Party de los soportes (curas/escudos de grupo), igual que el
	-- del Bardo para no sorprender: 35 studs y 12 de altura.
	RadioParty = 35,
	AlturaParty = 12,
}

------------------------------------------------------------------------
-- Ayudas para escribir el catálogo
------------------------------------------------------------------------

local B = MagoElementalConfig.Balance

local function D(base: number, factor: number, elemento: string): Efecto
	return {
		Tipo = "Danio",
		Escuela = "Magico",
		Base = base,
		Escala = "Poder",
		Factor = factor,
		Elemento = elemento :: any,
	}
end

local function DT(base: number, factor: number, elemento: string): Efecto
	return {
		Tipo = "Danio",
		Escuela = B.EscuelaTierra :: any,
		Base = base,
		Escala = "Poder",
		Factor = factor,
		Elemento = elemento :: any,
	}
end

local function QUEMA(base: number, factor: number): Efecto
	return {
		Tipo = "DanioTiempo",
		Escuela = "Magico",
		Base = base,
		Escala = "Poder",
		Factor = factor,
		Duracion = 6,
		Intervalo = 1,
		Veneno = B.Quemadura,
		MaxStacks = B.DosisQuemadura,
		Disipacion = { Nivel = 2, Disipable = true },
		Elemento = "Fuego",
	}
end

local function TOX(base: number, factor: number, duracion: number?): Efecto
	return {
		Tipo = "DanioTiempo",
		Escuela = "Magico",
		Base = base,
		Escala = "Poder",
		Factor = factor,
		Duracion = duracion or 8,
		Intervalo = 1,
		Veneno = B.Toxina,
		MaxStacks = B.DosisToxina,
		Disipacion = { Nivel = 2, Disipable = true },
		Elemento = "Veneno",
	}
end

local function NECRO(base: number, factor: number, duracion: number): Efecto
	return {
		Tipo = "DanioTiempo",
		Escuela = "Magico",
		Base = base,
		Escala = "Poder",
		Factor = factor,
		Duracion = duracion,
		Intervalo = 1,
		Disipacion = { Nivel = 3, Disipable = true },
		Elemento = "Muerte",
	}
end

local Habilidades: { Habilidad } = {}
local Fichas: { [string]: Ficha } = {}

type Entrada = {
	Id: string,
	Nombre: string,
	Calidad: HabilidadTipos.Calidad,
	Cooldown: number,
	Mana: number,
	Descripcion: string,
	Objetivo: HabilidadTipos.TipoObjetivo,
	Rango: number,
	Casteo: number?,
	Centro: ("Objetivo" | "Propio")?,
	Radio: number?,
	Cono: number?,
	Efectos: { Efecto }?,
	EfectosPropios: { Efecto }?,
	Opcional: boolean?,
	Apunte: boolean?,
	Ficha: Ficha,
}

local function categoriaDe(numero: number): number
	if numero <= 4 then
		return 1
	elseif numero <= 7 then
		return 2
	elseif numero <= 9 then
		return 3
	end
	return 4
end

-- Recibe la entrada como tabla abierta: el inferidor no une listas de
-- efectos mixtas (literales y de las ayudas) con la unión `Efecto`. La forma
-- la comprueban las pruebas del catálogo (tests/mago-elemental-catalogo).
local function agregar(entrada: { [string]: any })
	local e = entrada :: Entrada
	local elemento, numero = string.match(e.Id, "^(%u+)_(%d%d%d)$")
	assert(elemento and numero, `SkillId inválido: {e.Id}`)
	local n = tonumber(numero) :: number
	local cat = categoriaDe(n)
	local ficha = e.Ficha
	local resuelve = ficha.Handler ~= "Motor"
		and ficha.Handler ~= "ME_Marca"
		and ficha.Handler ~= "ME_Pacto"
		and ficha.Handler ~= "ME_Lazo"
		and ficha.Handler ~= "ME_Conductividad"
	local h: Habilidad = {
		Id = e.Id,
		Ref = e.Id,
		ElementId = elemento,
		Numero = #Habilidades + 1,
		Nombre = e.Nombre,
		Descripcion = e.Descripcion,
		Calidad = e.Calidad,
		Categoria = cat,
		CostoMana = e.Mana,
		Cooldown = e.Cooldown,
		Rango = e.Rango,
		TiempoCasteo = e.Casteo or 0,
		Objetivo = e.Objetivo,
		Centro = e.Centro,
		Radio = e.Radio,
		Cono = e.Cono,
		Efectos = e.Efectos or {},
		EfectosPropios = e.EfectosPropios,
		ObjetivoOpcional = e.Opcional,
		UsaApunte = e.Apunte,
		Especial = if ficha.Handler ~= "Motor" then ficha.Handler else nil,
		ResuelveEspecial = if resuelve then true else nil,
		RecargaExacta = if cat >= 2 then true else nil,
		-- Las áreas nunca cruzan de una mazmorra a otra.
		MismaInstancia = true,
	}
	table.insert(Habilidades, h)
	Fichas[e.Id] = ficha
end

------------------------------------------------------------------------
-- ELEMENTO 1 — FUEGO (FIRE)
------------------------------------------------------------------------

agregar({
	Id = "FIRE_001",
	Nombre = "Chispa Ígnea",
	Calidad = "Comun",
	Cooldown = 2.5,
	Mana = 12,
	Descripcion = "Dispara una chispa veloz contra un enemigo seleccionado.",
	Objetivo = "Enemigo",
	Rango = 35,
	Efectos = { D(10, 0.8, "Fuego") },
	Ficha = {
		Tipo = "Daño mágico",
		Mecanica = "Proyectil mágico de bajo costo, impacto directo y escalado con M.Atk.",
		Handler = "Motor",
		Vfx = "Proyectil",
	},
})
agregar({
	Id = "FIRE_002",
	Nombre = "Ascua Persistente",
	Calidad = "Comun",
	Cooldown = 3,
	Mana = 20,
	Descripcion = "Enciende al objetivo, provocando daño de fuego periódico durante 6 s.",
	Objetivo = "Enemigo",
	Rango = 35,
	Efectos = { QUEMA(3, 0.18) },
	Ficha = {
		Tipo = "Burn",
		Mecanica = "Aplica Quemadura 6 s con ticks del motor (hasta 3 dosis por Mago).",
		Handler = "Motor",
		Vfx = "Proyectil",
	},
})
agregar({
	Id = "FIRE_003",
	Nombre = "Abanico de Chispas",
	Calidad = "Inusual",
	Cooldown = 2.5,
	Mana = 25,
	Descripcion = "Libera una pequeña ráfaga de llamas en cono.",
	Objetivo = "AreaEnemigos",
	Centro = "Propio",
	Rango = 0,
	Radio = 12,
	Cono = 45,
	Efectos = { D(8, 0.6, "Fuego") },
	Ficha = {
		Tipo = "AoE frontal",
		Mecanica = "Daña enemigos válidos dentro del cono frontal (90°, 12 studs).",
		Handler = "Motor",
		Vfx = "Area",
	},
})
agregar({
	Id = "FIRE_004",
	Nombre = "Marca Incandescente",
	Calidad = "Inusual",
	Cooldown = 3,
	Mana = 30,
	Descripcion = "Marca a un enemigo 6 s: tus impactos de fuego contra él tienen más probabilidad de ser críticos.",
	Objetivo = "Enemigo",
	Rango = 35,
	Efectos = { D(4, 0.3, "Fuego") },
	Ficha = {
		Tipo = "Debuff ofensivo",
		Mecanica = "Modificador temporal: +20 % de probabilidad de crítico para TUS golpes de fuego contra el marcado, con el tope de crítico del motor (sin críticos infinitos).",
		Handler = "ME_Marca",
		Vfx = "Haz",
		Marca = { Duracion = 6, Probabilidad = 0.2 },
	},
})
agregar({
	Id = "FIRE_005",
	Nombre = "Explosión Escarlata",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 80,
	Descripcion = "Crea una explosión de fuego en una zona designada y quema a los alcanzados.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 35,
	Radio = 10,
	Casteo = 0.8,
	Efectos = { D(30, 1.6, "Fuego"), QUEMA(4, 0.2) },
	Ficha = {
		Tipo = "AoE explosivo",
		Mecanica = "Daño mágico instantáneo y Quemadura a los enemigos del área (con mira: en el punto).",
		Handler = "Motor",
		Vfx = "Area",
	},
})
agregar({
	Id = "FIRE_006",
	Nombre = "Lanza de Magma",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 95,
	Descripcion = "Dispara una lanza de magma que atraviesa hasta 4 enemigos alineados.",
	Objetivo = "Enemigo",
	Rango = 40,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "Proyectil perforante",
		Mecanica = "Línea de 40 studs y 3 de ancho; penetración limitada a 4 enemigos, frena en paredes.",
		Handler = "ME_Linea",
		Vfx = "Linea",
		Linea = { Largo = 40, Ancho = 3, Max = 4, Efectos = { D(34, 1.7, "Fuego") } },
	},
})
agregar({
	Id = "FIRE_007",
	Nombre = "Corona de Cenizas",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 110,
	Descripcion = "Rodea al Mago con un círculo de cenizas ardientes durante 8 s que daña y quema a quien entra.",
	-- Ofensiva centrada en el Mago (rompe sigilo y marca combate como cualquier ataque).
	Objetivo = "AreaEnemigos",
	Centro = "Propio",
	Rango = 0,
	Ficha = {
		Tipo = "Área persistente",
		Mecanica = "Zona que sigue al Mago: cada 1 s daña y quema a los enemigos dentro (8 impactos por enemigo).",
		Handler = "ME_Zona",
		Vfx = "Zona",
		Zona = {
			Duracion = 8,
			Intervalo = 1,
			Radio = 9,
			MaxImpactos = 8,
			Centro = "Propio",
			EfectosEnemigos = { D(6, 0.35, "Fuego"), QUEMA(2, 0.1) },
		},
	},
})
agregar({
	Id = "FIRE_008",
	Nombre = "Tormenta de Fuego",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 190,
	Descripcion = "Genera una tormenta incendiaria de 10 s en una zona.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 35,
	Radio = 14,
	Casteo = 1.5,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "AoE sostenido",
		Mecanica = "Pulsos de daño y Quemadura cada 1 s; la Quemadura no pasa de 3 dosis por Mago.",
		Handler = "ME_Zona",
		Vfx = "Zona",
		Zona = {
			Duracion = 10,
			Intervalo = 1,
			Radio = 14,
			MaxImpactos = 10,
			Centro = "Punto",
			EfectosEnemigos = { D(12, 0.6, "Fuego"), QUEMA(3, 0.12) },
		},
	},
})
agregar({
	Id = "FIRE_009",
	Nombre = "Corazón de la Supernova",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 230,
	Descripcion = "Concentra energía ígnea 2,5 s y la libera en una explosión de daño crítico elevado.",
	Objetivo = "AreaEnemigos",
	Centro = "Propio",
	Rango = 0,
	Radio = 14,
	Casteo = 2.5,
	Efectos = { D(70, 2.6, "Fuego") },
	Ficha = {
		Tipo = "Burst mágico",
		Mecanica = "Canalización de 2,5 s; daño en área con +35 puntos de crítico solo para este golpe (tope de crítico del motor).",
		Handler = "Motor",
		Vfx = "Area",
		CriticoExtra = 0.35,
	},
})
agregar({
	Id = "FIRE_010",
	Nombre = "Meteorito Cataclísmico",
	Calidad = "Legendaria",
	Cooldown = 1200,
	Mana = 400,
	Descripcion = "Invoca un meteorito gigantesco: daño de fuego catastrófico y un campo de llamas residual.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 45,
	Radio = 16,
	Casteo = 2,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "Ultimate AoE",
		Mecanica = "Aviso visible de 1,5 s; el impacto lo valida el servidor (dueño vivo, mismo elemento, misma instancia); daño masivo, Quemadura y campo residual de 6 s. Respeta las fases protegidas de los jefes.",
		Handler = "ME_Meteoro",
		Vfx = "Zona",
		Meteoro = {
			Aviso = 1.5,
			Radio = 16,
			Efectos = { D(120, 3.5, "Fuego"), QUEMA(5, 0.25) },
			Residuo = {
				Duracion = 6,
				Intervalo = 1,
				Radio = 12,
				MaxImpactos = 6,
				Centro = "Punto",
				EfectosEnemigos = { D(8, 0.4, "Fuego") },
			},
		},
	},
})

------------------------------------------------------------------------
-- ELEMENTO 2 — AIRE (AIR)
------------------------------------------------------------------------

agregar({
	Id = "AIR_001",
	Nombre = "Ráfaga Cortante",
	Calidad = "Comun",
	Cooldown = 2.5,
	Mana = 12,
	Descripcion = "Dispara una cuchilla de viento rápida.",
	Objetivo = "Enemigo",
	Rango = 40,
	Efectos = { D(9, 0.75, "Aire") },
	Ficha = {
		Tipo = "Proyectil mágico",
		Mecanica = "Velocidad elevada y daño mágico ligero.",
		Handler = "Motor",
		Vfx = "Proyectil",
	},
})
agregar({
	Id = "AIR_002",
	Nombre = "Paso del Céfiro",
	Calidad = "Comun",
	Cooldown = 3,
	Mana = 20,
	Descripcion = "Desplazamiento corto y veloz para escapar de los enemigos.",
	Objetivo = "Propio",
	Rango = 0,
	Apunte = true,
	Ficha = {
		Tipo = "Movilidad",
		Mecanica = "Desplazamiento de hasta 12 studs validado por el servidor (Desplazamiento.LugarSeguro): no atraviesa paredes ni cae del mapa.",
		Handler = "ME_Dash",
		Vfx = "Propio",
		Dash = { Distancia = 12 },
	},
})
agregar({
	Id = "AIR_003",
	Nombre = "Empuje de Viento",
	Calidad = "Inusual",
	Cooldown = 2.5,
	Mana = 25,
	Descripcion = "Empuja a un enemigo mediante una corriente de aire.",
	Objetivo = "Enemigo",
	Rango = 25,
	Efectos = { D(5, 0.4, "Aire"), { Tipo = "Empujar", Fuerza = 14 } :: Efecto },
	Ficha = {
		Tipo = "Knockback",
		Mecanica = "Retroceso del motor: respeta colisiones, jefes e inmunidades.",
		Handler = "Motor",
		Vfx = "Proyectil",
	},
})
agregar({
	Id = "AIR_004",
	Nombre = "Silbido Mudo",
	Calidad = "Inusual",
	Cooldown = 3,
	Mana = 30,
	Descripcion = "Una onda cortante que interrumpe el casteo de un enemigo.",
	Objetivo = "Enemigo",
	Rango = 30,
	Efectos = { { Tipo = "Interrumpir" } :: Efecto, D(4, 0.3, "Aire") },
	Ficha = {
		Tipo = "Interrupción",
		Mecanica = "Interrupción del sistema compartido de casteo (respeta inmunidad a control).",
		Handler = "Motor",
		Vfx = "Proyectil",
	},
})
agregar({
	Id = "AIR_005",
	Nombre = "Vendaval de Repulsión",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 80,
	Descripcion = "Expulsa a los enemigos cercanos con una ráfaga masiva.",
	Objetivo = "AreaEnemigos",
	Centro = "Propio",
	Rango = 0,
	Radio = 12,
	Efectos = { D(14, 0.8, "Aire"), { Tipo = "Empujar", Fuerza = 20 } :: Efecto },
	Ficha = {
		Tipo = "Knockback AoE",
		Mecanica = "Control posicional radial del motor (sin jefes ni inmunes).",
		Handler = "Motor",
		Vfx = "Area",
	},
})
agregar({
	Id = "AIR_006",
	Nombre = "Corriente Ascendente",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 90,
	Descripcion = "Eleva y desplaza brevemente al Mago para reposicionarlo.",
	Objetivo = "Propio",
	Rango = 0,
	Apunte = true,
	Ficha = {
		Tipo = "Movilidad avanzada",
		Mecanica = "Hasta 20 studs con 8 de subida permitida; destino seguro elegido por el servidor y movimiento anclado del AntiCheat.",
		Handler = "ME_Dash",
		Vfx = "Propio",
		Dash = { Distancia = 20, Subida = 8, Caida = 12 },
	},
})
agregar({
	Id = "AIR_007",
	Nombre = "Cárcel de Vacío",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 105,
	Descripcion = "Una burbuja de vacío impide lanzar hechizos a los enemigos cercanos durante 3 s.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 30,
	Radio = 9,
	Efectos = { { Tipo = "Silenciar", Duracion = 3, ReduccionJefes = true, Rendimientos = true } :: Efecto },
	Ficha = {
		Tipo = "Silence / Control",
		Mecanica = "Silencio en área: jefes a la mitad y rendimientos decrecientes en PvP (CombatManager.Silenciar).",
		Handler = "Motor",
		Vfx = "Area",
	},
})
agregar({
	Id = "AIR_008",
	Nombre = "Cuchillas del Huracán",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 185,
	Descripcion = "Múltiples cuchillas de viento recorren una zona durante 8 s.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 35,
	Radio = 13,
	Casteo = 1.2,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "AoE mágico",
		Mecanica = "Daño periódico cada 1 s; como mucho 6 cuchillas por pulso y 6 impactos por enemigo.",
		Handler = "ME_Zona",
		Vfx = "Zona",
		Zona = {
			Duracion = 8,
			Intervalo = 1,
			Radio = 13,
			MaxImpactos = 6,
			MaxObjetivos = 6,
			Centro = "Punto",
			EfectosEnemigos = { D(14, 0.7, "Aire") },
		},
	},
})
agregar({
	Id = "AIR_009",
	Nombre = "Ojo del Ciclón",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 220,
	Descripcion = "Un ciclón que ralentiza y desplaza a los enemigos durante 12 s.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 35,
	Radio = 14,
	Casteo = 1.2,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "Zona de control",
		Mecanica = "Campo de influencia: ralentiza 40 % y arrastra 3 studs por pulso hacia el centro (solo NPC desplazables, destino seguro).",
		Handler = "ME_Zona",
		Vfx = "Zona",
		Zona = {
			Duracion = 12,
			Intervalo = 1,
			Radio = 14,
			MaxImpactos = 12,
			Centro = "Punto",
			Arrastre = 3,
			EfectosEnemigos = { { Tipo = "Ralentizar", Porcentaje = 40, Duracion = 1.5 } :: Efecto },
			Forma = "Cupula",
		},
	},
})
agregar({
	Id = "AIR_010",
	Nombre = "Tornado Incontrolable",
	Calidad = "Legendaria",
	Cooldown = 1200,
	Mana = 400,
	Descripcion = "Un tornado colosal que arrastra, eleva y daña a numerosos enemigos de la zona de combate.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 40,
	Radio = 16,
	Casteo = 2,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "Ultimate de control masivo",
		Mecanica = "Zona fija de 10 s: daño cada 0,75 s, arrastre al centro (nunca fuera del área ni de la arena: destino seguro, sin jefes) y un aturdimiento corto cada 4 pulsos con las inmunidades del motor.",
		Handler = "ME_Zona",
		Vfx = "Zona",
		Zona = {
			Duracion = 10,
			Intervalo = 0.75,
			Radio = 16,
			MaxImpactos = 14,
			MaxObjetivos = 10,
			Centro = "Punto",
			Arrastre = 4,
			AturdirCada = 4,
			DuracionAturdir = 0.6,
			EfectosEnemigos = { D(18, 0.8, "Aire") },
			Forma = "Cupula",
		},
	},
})

------------------------------------------------------------------------
-- ELEMENTO 3 — TIERRA (EARTH)
------------------------------------------------------------------------

agregar({
	Id = "EARTH_001",
	Nombre = "Guijarro Teledirigido",
	Calidad = "Comun",
	Cooldown = 2.5,
	Mana = 12,
	Descripcion = "Lanza una piedra mágica hacia el objetivo.",
	Objetivo = "Enemigo",
	Rango = 35,
	Efectos = { DT(10, 0.8, "Tierra") },
	Ficha = {
		Tipo = "Proyectil",
		Mecanica = "Daño terrestre (escuela según Balance.EscuelaTierra).",
		Handler = "Motor",
		Vfx = "Proyectil",
	},
})
agregar({
	Id = "EARTH_002",
	Nombre = "Piel de Granito",
	Calidad = "Comun",
	Cooldown = 3,
	Mana = 20,
	Descripcion = "Endurece la piel del Mago: +30 % de defensa durante 5 s.",
	Objetivo = "Propio",
	Rango = 0,
	Efectos = { { Tipo = "Aura", Stat = "Defensa", Porcentaje = 30, Duracion = 5 } :: Efecto },
	Ficha = {
		Tipo = "Buff defensivo",
		Mecanica = "Aura de defensa del motor sobre el propio Mago (5 s).",
		Handler = "Motor",
		Vfx = "Propio",
	},
})
agregar({
	Id = "EARTH_003",
	Nombre = "Grilletes de Roca",
	Calidad = "Inusual",
	Cooldown = 3,
	Mana = 25,
	Descripcion = "Aprisiona los pies de un enemigo con rocas durante 2,5 s.",
	Objetivo = "Enemigo",
	Rango = 30,
	Efectos = { { Tipo = "Inmovilizar", Duracion = 2.5, Elemento = "Tierra" } :: Efecto, DT(4, 0.3, "Tierra") },
	Ficha = {
		Tipo = "Root",
		Mecanica = "Inmovilización breve del motor (jefes inmunes, resistencia elemental).",
		Handler = "Motor",
		Vfx = "Impacto",
	},
})
agregar({
	Id = "EARTH_004",
	Nombre = "Espina de Basalto",
	Calidad = "Inusual",
	Cooldown = 2.5,
	Mana = 30,
	Descripcion = "Proyecta una espina de piedra que atraviesa hasta 2 enemigos.",
	Objetivo = "Enemigo",
	Rango = 25,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "Daño lineal",
		Mecanica = "Ataque perforante de alcance medio: línea de 25 studs, hasta 2 enemigos, frena en paredes.",
		Handler = "ME_Linea",
		Vfx = "Linea",
		Linea = { Largo = 25, Ancho = 2.5, Max = 2, Efectos = { DT(14, 0.9, "Tierra") } },
	},
})
agregar({
	Id = "EARTH_005",
	Nombre = "Muralla Tectónica",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 80,
	Descripcion = "Levanta una pared de roca de 10 s que bloquea el paso y los proyectiles enemigos.",
	Objetivo = "Propio",
	Rango = 0,
	Ficha = {
		Tipo = "Estructura temporal",
		Mecanica = "Pieza del servidor con colisión registrada como barrera del motor; no sella pasillos ni puertas, no entra sobre nadie; desaparece a los 10 s o al morir / cambiar de elemento o de clase.",
		Handler = "ME_Muro",
		Vfx = "Propio",
		Muro = { Tam = Vector3.new(12, 6, 2), Distancia = 6, Duracion = 10, Paso = 3, Libre = 6 },
	},
})
agregar({
	Id = "EARTH_006",
	Nombre = "Caparazón de Obsidiana",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 95,
	Descripcion = "Crea una protección de absorción elevada sobre el Mago durante 10 s.",
	Objetivo = "Propio",
	Rango = 0,
	Ficha = {
		Tipo = "Escudo",
		Mecanica = "Escudo de absorción del motor: 60 + 2,5 × Poder, con tope de 600.",
		Handler = "ME_Escudo",
		Vfx = "Propio",
		Escudo = { Base = 60, Factor = 2.5, Max = 600, Duracion = 10 },
	},
})
agregar({
	Id = "EARTH_007",
	Nombre = "Prisma Sísmico",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 110,
	Descripcion = "Una onda sísmica frontal que aturde brevemente y daña.",
	Objetivo = "AreaEnemigos",
	Centro = "Propio",
	Rango = 0,
	Radio = 14,
	Cono = 50,
	Efectos = { DT(20, 1.1, "Tierra"), { Tipo = "Aturdir", Duracion = 1.2, Elemento = "Tierra" } :: Efecto },
	Ficha = {
		Tipo = "Stun frontal",
		Mecanica = "Aturdimiento en cono del motor (inmunidades y reducción de jefes).",
		Handler = "Motor",
		Vfx = "Area",
	},
})
agregar({
	Id = "EARTH_008",
	Nombre = "Bastión Continental",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 190,
	Descripcion = "Otorga grandes escudos de tierra al Mago y a su Party cercana.",
	Objetivo = "Propio",
	Rango = 0,
	Casteo = 1,
	Ficha = {
		Tipo = "Protección grupal",
		Mecanica = "Escudo individual (80 + 2 × Poder, tope 500, 12 s) al Mago y a cada integrante elegible de su Party: vivo, aliado, misma instancia, radio y línea de visión; sin filtros de clase, raza, arma ni afinidad.",
		Handler = "ME_Party",
		Vfx = "Area",
		Party = { Radio = 35, Efectos = {}, Escudo = { Base = 80, Factor = 2, Max = 500, Duracion = 12 } },
	},
})
agregar({
	Id = "EARTH_009",
	Nombre = "Sepultura de Piedra",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 230,
	Descripcion = "Encierra a varios enemigos entre columnas de roca durante 3 s.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 35,
	Radio = 10,
	Casteo = 1.2,
	Efectos = { { Tipo = "Inmovilizar", Duracion = 3, Elemento = "Tierra" } :: Efecto, DT(26, 1.2, "Tierra") },
	Ficha = {
		Tipo = "Control AoE",
		Mecanica = "Root masivo del motor, daño moderado e inmunidades.",
		Handler = "Motor",
		Vfx = "Area",
	},
})
agregar({
	Id = "EARTH_010",
	Nombre = "Terremoto Tectónico",
	Calidad = "Legendaria",
	Cooldown = 1200,
	Mana = 400,
	Descripcion = "Un terremoto devastador dentro de la arena: derriba enemigos y fractura el suelo.",
	-- Ofensiva centrada en el Mago (rompe sigilo y marca combate como cualquier ataque).
	Objetivo = "AreaEnemigos",
	Centro = "Propio",
	Rango = 0,
	Casteo = 2,
	Ficha = {
		Tipo = "Ultimate de control y daño",
		Mecanica = "Cinco pulsos sísmicos (cada 1,5 s) alrededor del Mago: daño y derribo (aturdimiento corto) con las reglas de jefes; las fracturas son piezas visuales temporales. No toca Terrain ni estructuras.",
		Handler = "ME_Zona",
		Vfx = "Zona",
		Zona = {
			Duracion = 7.5,
			Intervalo = 1.5,
			Radio = 20,
			MaxImpactos = 5,
			MaxObjetivos = 12,
			Centro = "Propio",
			AturdirCada = 1,
			DuracionAturdir = 0.8,
			EfectosEnemigos = { DT(30, 1.1, "Tierra") },
		},
	},
})

------------------------------------------------------------------------
-- ELEMENTO 4 — AGUA (WATER)
------------------------------------------------------------------------

agregar({
	Id = "WATER_001",
	Nombre = "Chorro Presurizado",
	Calidad = "Comun",
	Cooldown = 2.5,
	Mana = 12,
	Descripcion = "Lanza agua a alta presión contra un enemigo y lo empuja un poco.",
	Objetivo = "Enemigo",
	Rango = 35,
	Efectos = { D(9, 0.75, "Agua"), { Tipo = "Empujar", Fuerza = 6 } :: Efecto },
	Ficha = {
		Tipo = "Proyectil",
		Mecanica = "Daño mágico y leve empuje del motor.",
		Handler = "Motor",
		Vfx = "Proyectil",
	},
})
agregar({
	Id = "WATER_002",
	Nombre = "Bruma Reparadora",
	Calidad = "Comun",
	Cooldown = 3,
	Mana = 20,
	Descripcion = "Una niebla que recupera gradualmente la salud de un aliado durante 6 s.",
	Objetivo = "Aliado",
	Rango = 35,
	Efectos = { { Tipo = "CuraTiempo", Base = 3, Factor = 0.15, Duracion = 6, Intervalo = 1 } :: Efecto },
	Ficha = {
		Tipo = "Heal over Time menor",
		Mecanica = "Curación periódica breve del motor (sin aliado válido, sobre el propio Mago).",
		Handler = "Motor",
		Vfx = "Haz",
	},
})
agregar({
	Id = "WATER_003",
	Nombre = "Corriente de Arrastre",
	Calidad = "Inusual",
	Cooldown = 2.5,
	Mana = 25,
	Descripcion = "Una corriente ralentiza 30 % al objetivo durante 4 s.",
	Objetivo = "Enemigo",
	Rango = 30,
	Efectos = { { Tipo = "Ralentizar", Porcentaje = 30, Duracion = 4 } :: Efecto, D(5, 0.35, "Agua") },
	Ficha = {
		Tipo = "Slow",
		Mecanica = "Ralentización temporal validada por el servidor.",
		Handler = "Motor",
		Vfx = "Proyectil",
	},
})
agregar({
	Id = "WATER_004",
	Nombre = "Escarcha Superficial",
	Calidad = "Inusual",
	Cooldown = 3,
	Mana = 30,
	Descripcion = "Una capa de hielo bajo los pies del enemigo: lo ralentiza 55 % durante 3 s.",
	Objetivo = "Enemigo",
	Rango = 30,
	Efectos = { { Tipo = "Ralentizar", Porcentaje = 55, Duracion = 3 } :: Efecto, D(6, 0.4, "Agua") },
	Ficha = {
		Tipo = "Control",
		Mecanica = "Slow fuerte del motor. El deslizamiento no se simula (pendiente de física de superficies).",
		Handler = "Motor",
		Vfx = "Impacto",
	},
})
agregar({
	Id = "WATER_005",
	Nombre = "Marea Curativa",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 80,
	Descripcion = "Una ola sanadora recupera parte de la vida del Mago y de su Party cercana.",
	Objetivo = "Propio",
	Rango = 0,
	Ficha = {
		Tipo = "Heal AoE",
		Mecanica = "Cura del motor (limitada por la vida máxima) al Mago y a la Party elegible a 35 studs.",
		Handler = "ME_Party",
		Vfx = "Area",
		Party = { Radio = 35, Efectos = { { Tipo = "Cura", Base = 25, Factor = 1.0 } :: Efecto } },
	},
})
agregar({
	Id = "WATER_006",
	Nombre = "Oleada Repulsora",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 95,
	Descripcion = "Una ola empuja a los enemigos de adelante para proteger al grupo.",
	Objetivo = "AreaEnemigos",
	Centro = "Propio",
	Rango = 0,
	Radio = 12,
	Cono = 70,
	Efectos = { D(10, 0.5, "Agua"), { Tipo = "Empujar", Fuerza = 18 } :: Efecto },
	Ficha = {
		Tipo = "Knockback AoE",
		Mecanica = "Daño leve y desplazamiento del motor en cono.",
		Handler = "Motor",
		Vfx = "Area",
	},
})
agregar({
	Id = "WATER_007",
	Nombre = "Prisión de Agua",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 110,
	Descripcion = "Encierra a un enemigo en una esfera de agua durante 4 s.",
	Objetivo = "Enemigo",
	Rango = 30,
	Casteo = 0.8,
	Efectos = { { Tipo = "Inmovilizar", Duracion = 4, Elemento = "Agua" } :: Efecto, D(10, 0.5, "Agua") },
	Ficha = {
		Tipo = "Root",
		Mecanica = "Inmovilización del motor con resistencias e inmunidades.",
		Handler = "Motor",
		Vfx = "Impacto",
	},
})
agregar({
	Id = "WATER_008",
	Nombre = "Lluvia Restauradora",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 190,
	Descripcion = "Lluvia sobre una zona durante 10 s: regenera a tu Party y ralentiza a los enemigos.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 35,
	Radio = 14,
	Casteo = 1.2,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "Campo de soporte",
		Mecanica = "Campo temporal: cada 2 s cura al Mago y a su Party dentro y ralentiza 30 % a los enemigos.",
		Handler = "ME_Zona",
		Vfx = "Zona",
		Zona = {
			Duracion = 10,
			Intervalo = 2,
			Radio = 14,
			MaxImpactos = 5,
			Centro = "Punto",
			EfectosEnemigos = { { Tipo = "Ralentizar", Porcentaje = 30, Duracion = 2.5 } :: Efecto },
			EfectosAliados = { { Tipo = "Cura", Base = 8, Factor = 0.35 } :: Efecto },
		},
	},
})
agregar({
	Id = "WATER_009",
	Nombre = "Abismo de Corrientes",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 230,
	Descripcion = "Un remolino de 8 s que arrastra lentamente a los enemigos cercanos.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 35,
	Radio = 13,
	Casteo = 1.2,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "Control AoE",
		Mecanica = "Pull limitado (2 studs por pulso, solo NPC desplazables), ralentización y daño periódico.",
		Handler = "ME_Zona",
		Vfx = "Zona",
		Zona = {
			Duracion = 8,
			Intervalo = 1,
			Radio = 13,
			MaxImpactos = 8,
			Centro = "Punto",
			Arrastre = 2,
			EfectosEnemigos = {
				D(10, 0.45, "Agua"),
				{ Tipo = "Ralentizar", Porcentaje = 35, Duracion = 1.5 } :: Efecto,
			},
		},
	},
})
agregar({
	Id = "WATER_010",
	Nombre = "Tsunami Abisal",
	Calidad = "Legendaria",
	Cooldown = 1200,
	Mana = 400,
	Descripcion = "Una ola gigantesca recorre la zona de combate golpeando y arrastrando a los enemigos.",
	-- Ofensiva centrada en el Mago (rompe sigilo y marca combate como cualquier ataque).
	Objetivo = "AreaEnemigos",
	Centro = "Propio",
	Rango = 0,
	Casteo = 2,
	Apunte = true,
	Ficha = {
		Tipo = "Ultimate AoE",
		Mecanica = "Ola que avanza 45 studs en 3 s (6 tramos): golpea una vez a cada enemigo con daño, ralentización y empuje del motor (sin jugadores fuera de límites, sin jefes).",
		Handler = "ME_Ola",
		Vfx = "Zona",
		Ola = {
			Largo = 45,
			Ancho = 16,
			Pasos = 6,
			Duracion = 3,
			Efectos = {
				D(90, 3.0, "Agua"),
				{ Tipo = "Ralentizar", Porcentaje = 45, Duracion = 4 } :: Efecto,
				{ Tipo = "Empujar", Fuerza = 22 } :: Efecto,
			},
		},
	},
})

------------------------------------------------------------------------
-- ELEMENTO 5 — ELECTRICIDAD (LIGHTNING)
------------------------------------------------------------------------

agregar({
	Id = "LIGHTNING_001",
	Nombre = "Chispa Estática",
	Calidad = "Comun",
	Cooldown = 2.5,
	Mana = 12,
	Descripcion = "Descarga eléctrica básica contra un enemigo.",
	Objetivo = "Enemigo",
	Rango = 35,
	Efectos = { D(10, 0.8, "Electrico") },
	Ficha = {
		Tipo = "Daño mágico",
		Mecanica = "Impacto rápido.",
		Handler = "Motor",
		Vfx = "Haz",
	},
})
agregar({
	Id = "LIGHTNING_002",
	Nombre = "Arco Bifásico",
	Calidad = "Comun",
	Cooldown = 3,
	Mana = 20,
	Descripcion = "Un rayo impacta al objetivo y salta a un segundo enemigo.",
	Objetivo = "Enemigo",
	Rango = 35,
	Ficha = {
		Tipo = "Chain Damage",
		Mecanica = "Máximo dos objetivos distintos; el salto a 12 studs con línea de visión y 70 % del daño.",
		Handler = "ME_Cadena",
		Vfx = "Cadena",
		Cadena = { Total = 2, Radio = 12, Caida = 0.7, Efectos = { D(10, 0.7, "Electrico") } },
	},
})
agregar({
	Id = "LIGHTNING_003",
	Nombre = "Descarga Paralizante",
	Calidad = "Inusual",
	Cooldown = 3,
	Mana = 25,
	Descripcion = "Descarga breve que interrumpe y aturde 1 s al enemigo.",
	Objetivo = "Enemigo",
	Rango = 30,
	Efectos = {
		{ Tipo = "Interrumpir" } :: Efecto,
		{ Tipo = "Aturdir", Duracion = 1, Elemento = "Electrico" } :: Efecto,
		D(5, 0.35, "Electrico"),
	},
	Ficha = {
		Tipo = "Stun",
		Mecanica = "Aturdimiento corto del motor con sus inmunidades.",
		Handler = "Motor",
		Vfx = "Haz",
	},
})
agregar({
	Id = "LIGHTNING_004",
	Nombre = "Salto de Voltaje",
	Calidad = "Inusual",
	Cooldown = 2.5,
	Mana = 30,
	Descripcion = "Usa energía eléctrica para un desplazamiento veloz de hasta 14 studs.",
	Objetivo = "Propio",
	Rango = 0,
	Apunte = true,
	Ficha = {
		Tipo = "Movilidad",
		Mecanica = "Dash seguro y limitado (mismo validador de destinos que el Aire).",
		Handler = "ME_Dash",
		Vfx = "Propio",
		Dash = { Distancia = 14 },
	},
})
agregar({
	Id = "LIGHTNING_005",
	Nombre = "Relámpago Trifurcado",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 80,
	Descripcion = "Una descarga se divide hasta alcanzar tres objetivos.",
	Objetivo = "Enemigo",
	Rango = 35,
	Ficha = {
		Tipo = "Chain Damage",
		Mecanica = "Tres enemigos distintos sin repetir; cada salto a 14 studs con visión y 80 % del anterior.",
		Handler = "ME_Cadena",
		Vfx = "Cadena",
		Cadena = { Total = 3, Radio = 14, Caida = 0.8, Efectos = { D(30, 1.5, "Electrico") } },
	},
})
agregar({
	Id = "LIGHTNING_006",
	Nombre = "Jaula de Iones",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 95,
	Descripcion = "Confina al enemigo en un campo eléctrico: lo interrumpe, lo aturde 1,5 s y lo inmoviliza 3 s.",
	Objetivo = "Enemigo",
	Rango = 30,
	Efectos = {
		{ Tipo = "Interrumpir" } :: Efecto,
		{ Tipo = "Aturdir", Duracion = 1.5, Elemento = "Electrico" } :: Efecto,
		{ Tipo = "Inmovilizar", Duracion = 3, Elemento = "Electrico" } :: Efecto,
		D(12, 0.6, "Electrico"),
	},
	Ficha = {
		Tipo = "Control",
		Mecanica = "Interrupción y aturdimiento temporal limitado (inmunidades del motor).",
		Handler = "Motor",
		Vfx = "Impacto",
	},
})
agregar({
	Id = "LIGHTNING_007",
	Nombre = "Campo de Conductividad",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 110,
	Descripcion = "Los enemigos de la zona reciben 20 % más de daño eléctrico durante 8 s.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 35,
	Radio = 10,
	Apunte = true,
	Efectos = { D(6, 0.3, "Electrico") },
	Ficha = {
		Tipo = "Debuff de zona",
		Mecanica = "Vulnerabilidad elemental temporal: +20 % a los golpes con elemento eléctrico contra los marcados (una marca por objetivo, no se apila).",
		Handler = "ME_Conductividad",
		Vfx = "Area",
		Conductividad = { Duracion = 8, Bono = 0.2, Radio = 10 },
	},
})
agregar({
	Id = "LIGHTNING_008",
	Nombre = "Red de Rayos",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 190,
	Descripcion = "Conecta hasta cinco enemigos con descargas consecutivas.",
	Objetivo = "Enemigo",
	Rango = 35,
	Casteo = 1,
	Ficha = {
		Tipo = "Chain Damage masivo",
		Mecanica = "Hasta 5 enemigos distintos; daño eléctrico y aturdimiento de 0,5 s a cada uno con las inmunidades del motor.",
		Handler = "ME_Cadena",
		Vfx = "Cadena",
		Cadena = {
			Total = 5,
			Radio = 15,
			Caida = 0.85,
			Efectos = {
				D(40, 1.8, "Electrico"),
				{ Tipo = "Aturdir", Duracion = 0.5, Elemento = "Electrico" } :: Efecto,
			},
		},
	},
})
agregar({
	Id = "LIGHTNING_009",
	Nombre = "Tempestad de Sobrecarga",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 230,
	Descripcion = "Una tormenta de 10 s que descarga electricidad periódicamente sobre los enemigos.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 35,
	Radio = 14,
	Casteo = 1.2,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "AoE sostenido",
		Mecanica = "Cada 1 s, rayos sobre hasta 3 enemigos elegidos por el servidor; interrumpe cada 3 pulsos.",
		Handler = "ME_Zona",
		Vfx = "Zona",
		Zona = {
			Duracion = 10,
			Intervalo = 1,
			Radio = 14,
			MaxImpactos = 10,
			MaxObjetivos = 3,
			Centro = "Punto",
			InterrumpirCada = 3,
			EfectosEnemigos = { D(22, 0.9, "Electrico") },
		},
	},
})
agregar({
	Id = "LIGHTNING_010",
	Nombre = "Tormenta de Rayos Orbital",
	Calidad = "Legendaria",
	Cooldown = 1200,
	Mana = 400,
	Descripcion = "Un campo de tormenta del que caen rayos devastadores sobre múltiples objetivos.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 45,
	Radio = 20,
	Casteo = 2,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "Ultimate de daño en área",
		Mecanica = "10 s: cada 1 s caen 4 rayos sobre enemigos elegidos por el servidor; 6 impactos como mucho por enemigo y aturdimiento corto cada 3 pulsos. Nunca descargas ilimitadas; jefes con sus inmunidades.",
		Handler = "ME_Zona",
		Vfx = "Zona",
		Zona = {
			Duracion = 10,
			Intervalo = 1,
			Radio = 20,
			MaxImpactos = 6,
			MaxObjetivos = 4,
			Centro = "Punto",
			AturdirCada = 3,
			DuracionAturdir = 0.4,
			EfectosEnemigos = { D(55, 2.0, "Electrico") },
		},
	},
})

------------------------------------------------------------------------
-- ELEMENTO 6 — VIDA (LIFE)
-- No revive, no transfiere maná ni reemplaza al Sanador.
------------------------------------------------------------------------

agregar({
	Id = "LIFE_001",
	Nombre = "Brote de Sanación",
	Calidad = "Comun",
	Cooldown = 2.5,
	Mana = 15,
	Descripcion = "Restaura una pequeña cantidad de vida a un aliado vivo.",
	Objetivo = "Aliado",
	Rango = 35,
	Efectos = { { Tipo = "Cura", Base = 18, Factor = 1.0 } :: Efecto },
	Ficha = { Tipo = "Heal individual", Mecanica = "Cura del motor.", Handler = "Motor", Vfx = "Haz" },
})
agregar({
	Id = "LIFE_002",
	Nombre = "Savia Regeneradora",
	Calidad = "Comun",
	Cooldown = 3,
	Mana = 20,
	Descripcion = "Aplica regeneración de vida durante 6 s.",
	Objetivo = "Aliado",
	Rango = 35,
	Efectos = { { Tipo = "CuraTiempo", Base = 4, Factor = 0.2, Duracion = 6, Intervalo = 1 } :: Efecto },
	Ficha = { Tipo = "Heal over Time", Mecanica = "Curación periódica del motor.", Handler = "Motor", Vfx = "Haz" },
})
agregar({
	Id = "LIFE_003",
	Nombre = "Escudo de Semilla",
	Calidad = "Inusual",
	Cooldown = 3,
	Mana = 25,
	Descripcion = "Crea un pequeño escudo de vitalidad sobre un aliado.",
	Objetivo = "Aliado",
	Rango = 35,
	Ficha = {
		Tipo = "Escudo",
		Mecanica = "Escudo del motor: 25 + 0,6 × Poder (tope 150), 6 s.",
		Handler = "ME_Escudo",
		Vfx = "Haz",
		Escudo = { Base = 25, Factor = 0.6, Max = 150, Duracion = 6 },
	},
})
agregar({
	Id = "LIFE_004",
	Nombre = "Luz Depuradora",
	Calidad = "Inusual",
	Cooldown = 2.5,
	Mana = 30,
	Descripcion = "Elimina un debuff menor elegible de un aliado.",
	Objetivo = "Aliado",
	Rango = 35,
	Ficha = {
		Tipo = "Cleanse menor",
		Mecanica = "Quita UN debilitamiento elegible (el más reciente: debuff de porcentaje, daño en el tiempo o ralentización). Nunca controles de jefe ni efectos de consumibles propios.",
		Handler = "ME_Limpiar",
		Vfx = "Haz",
		Limpiar = { Cantidad = 1 },
	},
})
agregar({
	Id = "LIFE_005",
	Nombre = "Jardín de Revitalización",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 90,
	Descripcion = "Un jardín mágico de 10 s que regenera la vida de tu Party dentro.",
	Objetivo = "AreaAliados",
	Centro = "Objetivo",
	Rango = 30,
	Radio = 12,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "Zona de regeneración",
		Mecanica = "Cada 2 s cura al Mago y a los integrantes elegibles de su Party dentro del jardín.",
		Handler = "ME_Zona",
		Vfx = "Zona",
		Zona = {
			Duracion = 10,
			Intervalo = 2,
			Radio = 12,
			MaxImpactos = 5,
			Centro = "Punto",
			EfectosAliados = { { Tipo = "Cura", Base = 10, Factor = 0.4 } :: Efecto },
		},
	},
})
agregar({
	Id = "LIFE_006",
	Nombre = "Raíz Protectora",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 100,
	Descripcion = "Raíces protectoras que absorben parte del daño que recibe tu Party.",
	Objetivo = "Propio",
	Rango = 0,
	Ficha = {
		Tipo = "Escudo grupal menor",
		Mecanica = "Escudo de absorción (40 + 1 × Poder, tope 250, 10 s) al Mago y a su Party elegible.",
		Handler = "ME_Party",
		Vfx = "Area",
		Party = { Radio = 35, Efectos = {}, Escudo = { Base = 40, Factor = 1, Max = 250, Duracion = 10 } },
	},
})
agregar({
	Id = "LIFE_007",
	Nombre = "Purga de Esporas",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 115,
	Descripcion = "Elimina venenos y otros debuffs elegibles del Mago y de su Party cercana.",
	Objetivo = "Propio",
	Rango = 0,
	Ficha = {
		Tipo = "Cleanse AoE",
		Mecanica = "Purificación del motor (venenos, debilitamientos, ralentizaciones y ceguera; conserva los efectos de consumibles) sobre el Mago y su Party elegible.",
		Handler = "ME_Party",
		Vfx = "Area",
		Party = { Radio = 35, Efectos = {}, Purificar = true },
	},
})
agregar({
	Id = "LIFE_008",
	Nombre = "Árbol de la Restauración",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 200,
	Descripcion = "Invoca un árbol temporal de 12 s que emite pulsos de curación y escudos.",
	Objetivo = "AreaAliados",
	Centro = "Objetivo",
	Rango = 25,
	Radio = 14,
	Casteo = 1.2,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "Estructura de soporte",
		Mecanica = "Árbol visual (sin colisión) y zona: cada 2 s cura y escuda (tope por persona) al Mago y a su Party dentro.",
		Handler = "ME_Zona",
		Vfx = "Zona",
		Zona = {
			Duracion = 12,
			Intervalo = 2,
			Radio = 14,
			MaxImpactos = 6,
			Centro = "Punto",
			EfectosAliados = { { Tipo = "Cura", Base = 14, Factor = 0.5 } :: Efecto },
			EscudoAliados = { Base = 15, Factor = 0.4, Max = 120, Duracion = 4 },
			Estructura = "Arbol",
		},
	},
})
agregar({
	Id = "LIFE_009",
	Nombre = "Latido Primordial",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 240,
	Descripcion = "Una onda vital que restaura vida y potencia la regeneración del grupo durante 8 s.",
	Objetivo = "Propio",
	Rango = 0,
	Casteo = 1,
	Ficha = {
		Tipo = "Heal masivo",
		Mecanica = "Cura del motor más regeneración de 8 s al Mago y a su Party elegible.",
		Handler = "ME_Party",
		Vfx = "Area",
		Party = {
			Radio = 35,
			Efectos = {
				{ Tipo = "Cura", Base = 45, Factor = 1.6 } :: Efecto,
				{ Tipo = "CuraTiempo", Base = 5, Factor = 0.2, Duracion = 8, Intervalo = 1 } :: Efecto,
			},
		},
	},
})
agregar({
	Id = "LIFE_010",
	Nombre = "Resurgimiento de la Naturaleza",
	Calidad = "Legendaria",
	Cooldown = 1200,
	Mana = 420,
	Descripcion = "La energía vital florece: gran curación, regeneración, purificación y escudos a tu Party viva.",
	Objetivo = "Propio",
	Rango = 0,
	Casteo = 2,
	Ficha = {
		Tipo = "Ultimate de soporte",
		Mecanica = "Cura, regeneración 10 s, purificación y escudo (tope 400) al Mago y a su Party VIVA a 40 studs. No revive a nadie.",
		Handler = "ME_Party",
		Vfx = "Area",
		Party = {
			Radio = 40,
			Efectos = {
				{ Tipo = "Cura", Base = 80, Factor = 2.4 } :: Efecto,
				{ Tipo = "CuraTiempo", Base = 8, Factor = 0.3, Duracion = 10, Intervalo = 1 } :: Efecto,
			},
			Escudo = { Base = 60, Factor = 1.5, Max = 400, Duracion = 10 },
			Purificar = true,
		},
	},
})

------------------------------------------------------------------------
-- ELEMENTO 7 — MUERTE (DEATH)
------------------------------------------------------------------------

agregar({
	Id = "DEATH_001",
	Nombre = "Drenaje Umbrío",
	Calidad = "Comun",
	Cooldown = 2.5,
	Mana = 15,
	Descripcion = "Inflige daño oscuro y devuelve el 35 % del daño efectivo como vida.",
	Objetivo = "Enemigo",
	Rango = 30,
	Ficha = {
		Tipo = "Daño necrótico / Lifesteal",
		Mecanica = "El robo se calcula sobre la vida que el objetivo perdió de verdad (escudos y mitigación ya descontados), nunca sobre el daño declarado.",
		Handler = "ME_Drenaje",
		Vfx = "Haz",
		Drenaje = { Robo = 0.35, MaxCuraFraccion = 0.1, Efecto = D(9, 0.7, "Muerte") },
	},
})
agregar({
	Id = "DEATH_002",
	Nombre = "Sello de Decadencia",
	Calidad = "Comun",
	Cooldown = 3,
	Mana = 20,
	Descripcion = "Debilita la defensa del objetivo un 20 % durante 8 s.",
	Objetivo = "Enemigo",
	Rango = 30,
	Efectos = { { Tipo = "Aura", Stat = "Defensa", Porcentaje = -20, Duracion = 8 } :: Efecto },
	Ficha = {
		Tipo = "Curse",
		Mecanica = "Debuff de defensa del motor (dentro del tope de reducción del 80 %).",
		Handler = "Motor",
		Vfx = "Haz",
	},
})
agregar({
	Id = "DEATH_003",
	Nombre = "Aguja Necrótica",
	Calidad = "Inusual",
	Cooldown = 2.5,
	Mana = 25,
	Descripcion = "Lanza una aguja de energía mortal con daño mágico necrótico.",
	Objetivo = "Enemigo",
	Rango = 35,
	Efectos = { D(13, 0.95, "Muerte") },
	Ficha = { Tipo = "Proyectil", Mecanica = "Daño necrótico directo.", Handler = "Motor", Vfx = "Proyectil" },
})
agregar({
	Id = "DEATH_004",
	Nombre = "Susurro de la Tumba",
	Calidad = "Inusual",
	Cooldown = 3,
	Mana = 30,
	Descripcion = "Reduce un 15 % el ataque y el poder de un enemigo durante 6 s.",
	Objetivo = "Enemigo",
	Rango = 30,
	Efectos = {
		{ Tipo = "Aura", Stat = "Ataque", Porcentaje = -15, Duracion = 6 } :: Efecto,
		{ Tipo = "Aura", Stat = "Poder", Porcentaje = -15, Duracion = 6 } :: Efecto,
	},
	Ficha = { Tipo = "Debuff", Mecanica = "Debuffs ofensivos del motor.", Handler = "Motor", Vfx = "Haz" },
})
agregar({
	Id = "DEATH_005",
	Nombre = "Cosecha de Esencias",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 85,
	Descripcion = "Drena vida de los enemigos cercanos y restaura una cantidad limitada al Mago.",
	-- Ofensiva centrada en el Mago (rompe sigilo y marca combate como cualquier ataque).
	Objetivo = "AreaEnemigos",
	Centro = "Propio",
	Rango = 0,
	Ficha = {
		Tipo = "AoE / Lifesteal",
		Mecanica = "Daño a hasta 6 enemigos en 12 studs; devuelve el 25 % del daño efectivo total, con tope del 15 % de la vida máxima.",
		Handler = "ME_Drenaje",
		Vfx = "Area",
		Drenaje = { Robo = 0.25, MaxCuraFraccion = 0.15, Efecto = D(20, 1.1, "Muerte"), Radio = 12, MaxObjetivos = 6 },
	},
})
agregar({
	Id = "DEATH_006",
	Nombre = "Lazo Mortuorio",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 100,
	Descripcion = "Una maldición que reduce un 40 % las curaciones que recibe el enemigo durante 8 s.",
	Objetivo = "Enemigo",
	Rango = 30,
	Efectos = { D(8, 0.4, "Muerte") },
	Ficha = {
		Tipo = "AntiHeal",
		Mecanica = "Modificador de cura recibida del motor (×0,6) mientras dura; no se apila consigo misma.",
		Handler = "ME_Lazo",
		Vfx = "Haz",
		Lazo = { Duracion = 8, Factor = 0.6 },
	},
})
agregar({
	Id = "DEATH_007",
	Nombre = "Sudario de Ruina",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 115,
	Descripcion = "Una zona oscura debilita un 25 % la defensa física y mágica de los enemigos durante 8 s.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 35,
	Radio = 10,
	Efectos = {
		{
			Tipo = "Aura",
			Stat = "Defensa",
			Porcentaje = -25,
			Duracion = 8,
			Disipacion = { Nivel = 3, Disipable = true },
		} :: Efecto,
		D(10, 0.5, "Muerte"),
	},
	Ficha = {
		Tipo = "AoE Debuff",
		Mecanica = "Debuff de defensa del motor en área (la defensa del motor cubre ambas escuelas).",
		Handler = "Motor",
		Vfx = "Area",
	},
})
agregar({
	Id = "DEATH_008",
	Nombre = "Noche Necrosante",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 200,
	Descripcion = "Envuelve una zona en oscuridad durante 10 s, causando daño necrótico periódico.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 35,
	Radio = 14,
	Casteo = 1.2,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "DoT masivo",
		Mecanica = "Cada 1,5 s daño necrótico y un daño en el tiempo corto a los enemigos dentro.",
		Handler = "ME_Zona",
		Vfx = "Zona",
		Zona = {
			Duracion = 10,
			Intervalo = 1.5,
			Radio = 14,
			MaxImpactos = 7,
			Centro = "Punto",
			EfectosEnemigos = { D(10, 0.5, "Muerte"), NECRO(2, 0.1, 3) },
			Forma = "Cupula",
		},
	},
})
agregar({
	Id = "DEATH_009",
	Nombre = "Pacto de la Guadaña",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 230,
	Descripcion = "Sacrifica el 15 % de tu vida actual: tu daño necrótico sube un 30 % durante 12 s.",
	Objetivo = "Propio",
	Rango = 0,
	Ficha = {
		Tipo = "Sacrificio / Burst",
		Mecanica = "Consumo seguro de vida: nunca mata ni baja del 10 % de la máxima (sin vida suficiente, no se lanza). Bono limitado a los golpes de Muerte de este Mago.",
		Handler = "ME_Pacto",
		Vfx = "Propio",
		Pacto = { Costo = 0.15, VidaMinima = 0.1, Bono = 0.3, Duracion = 12 },
	},
})
agregar({
	Id = "DEATH_010",
	Nombre = "Ejército de Sombras",
	Calidad = "Legendaria",
	Cooldown = 1200,
	Mana = 420,
	Descripcion = "Una oleada de guerreros espectrales asalta a los enemigos de una zona durante 15 s.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 35,
	Radio = 18,
	Casteo = 2,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "Ultimate de invocación temporal",
		Mecanica = "5 sombras temporales del servidor (no son invocaciones del Summoner ni se controlan): cada 1 s cada una ataca al enemigo más cercano dentro de 18 studs del punto. Se limpian a los 15 s, al morir, salir, cambiar de elemento o de clase.",
		Handler = "ME_Sombras",
		Vfx = "Zona",
		Sombras = { Cantidad = 5, Duracion = 15, Intervalo = 1, Radio = 18, Efecto = D(16, 0.55, "Muerte") },
	},
})

------------------------------------------------------------------------
-- ELEMENTO 8 — VENENO (POISON)
------------------------------------------------------------------------

agregar({
	Id = "POISON_001",
	Nombre = "Dardo Tóxico",
	Calidad = "Comun",
	Cooldown = 2.5,
	Mana = 12,
	Descripcion = "Un dardo mágico que aplica una acumulación de veneno.",
	Objetivo = "Enemigo",
	Rango = 35,
	Efectos = { D(4, 0.3, "Veneno"), TOX(2, 0.12) },
	Ficha = {
		Tipo = "Poison",
		Mecanica = "Una dosis de Toxina (hasta 6 por Mago y objetivo).",
		Handler = "Motor",
		Vfx = "Proyectil",
	},
})
agregar({
	Id = "POISON_002",
	Nombre = "Nube de Esporas",
	Calidad = "Comun",
	Cooldown = 3,
	Mana = 20,
	Descripcion = "Una pequeña nube de toxinas envenena a los enemigos próximos.",
	Objetivo = "AreaEnemigos",
	Centro = "Propio",
	Rango = 0,
	Radio = 8,
	Efectos = { TOX(2, 0.1) },
	Ficha = { Tipo = "AoE menor", Mecanica = "Una dosis de Toxina en área.", Handler = "Motor", Vfx = "Area" },
})
agregar({
	Id = "POISON_003",
	Nombre = "Corrosión de Armadura",
	Calidad = "Inusual",
	Cooldown = 2.5,
	Mana = 25,
	Descripcion = "Reduce un 20 % la armadura del objetivo durante 6 s.",
	Objetivo = "Enemigo",
	Rango = 30,
	Efectos = { { Tipo = "Aura", Stat = "Defensa", Porcentaje = -20, Duracion = 6 } :: Efecto },
	Ficha = {
		Tipo = "Debuff",
		Mecanica = "Debuff de defensa del motor (tope de reducción del 80 %).",
		Handler = "Motor",
		Vfx = "Proyectil",
	},
})
agregar({
	Id = "POISON_004",
	Nombre = "Aguja Hemotóxica",
	Calidad = "Inusual",
	Cooldown = 3,
	Mana = 30,
	Descripcion = "Una toxina concentrada que añade dos acumulaciones, dentro del tope.",
	Objetivo = "Enemigo",
	Rango = 30,
	Efectos = { TOX(2, 0.12), TOX(2, 0.12) },
	Ficha = {
		Tipo = "Poison / Stacks",
		Mecanica = "Dos dosis de Toxina por aplicación; el tope de 6 por Mago lo aplica el motor.",
		Handler = "Motor",
		Vfx = "Proyectil",
	},
})
agregar({
	Id = "POISON_005",
	Nombre = "Charco Venenoso",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 85,
	Descripcion = "Deja una zona tóxica de 8 s que envenena periódicamente a los enemigos dentro.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 30,
	Radio = 10,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "Ground AoE",
		Mecanica = "Cada 1,5 s una dosis de Toxina a cada enemigo dentro.",
		Handler = "ME_Zona",
		Vfx = "Zona",
		Zona = {
			Duracion = 8,
			Intervalo = 1.5,
			Radio = 10,
			MaxImpactos = 6,
			Centro = "Punto",
			EfectosEnemigos = { TOX(2, 0.12) },
		},
	},
})
agregar({
	Id = "POISON_006",
	Nombre = "Toxina de Parálisis",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 100,
	Descripcion = "Una neurotoxina inmoviliza brevemente al enemigo (2,5 s).",
	Objetivo = "Enemigo",
	Rango = 30,
	Efectos = { { Tipo = "Inmovilizar", Duracion = 2.5, Elemento = "Veneno" } :: Efecto, TOX(2, 0.12) },
	Ficha = {
		Tipo = "Control",
		Mecanica = "Root del motor con resistencias, más una dosis de Toxina.",
		Handler = "Motor",
		Vfx = "Proyectil",
	},
})
agregar({
	Id = "POISON_007",
	Nombre = "Debilitamiento Sistémico",
	Calidad = "Rara",
	Cooldown = 120,
	Mana = 115,
	Descripcion = "Reduce la velocidad de ataque y la resistencia de un objetivo ENVENENADO durante 8 s.",
	Objetivo = "Enemigo",
	Rango = 30,
	Ficha = {
		Tipo = "Debuff",
		Mecanica = "Solo sobre un objetivo con Toxina de este Mago: −25 % de cadencia y −15 % de defensa 8 s (sin Toxina no se lanza ni se cobra).",
		Handler = "ME_Debilitar",
		Vfx = "Proyectil",
		Debilitar = { Cadencia = 25, Defensa = 15, Duracion = 8 },
	},
})
agregar({
	Id = "POISON_008",
	Nombre = "Reacción Química",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 200,
	Descripcion = "Consume las acumulaciones de veneno del objetivo para generar daño explosivo.",
	Objetivo = "Enemigo",
	Rango = 30,
	Ficha = {
		Tipo = "Detonación",
		Mecanica = "Consume (no copia) las dosis de Toxina de ESTE Mago: daño = 35 × dosis + 150 % del daño que les faltaba hacer, con tope de 900. Sin dosis, no se lanza ni se cobra.",
		Handler = "ME_Detonar",
		Vfx = "Impacto",
		Detonar = { PorDosis = 35, FactorRestante = 1.5, Maximo = 900 },
	},
})
agregar({
	Id = "POISON_009",
	Nombre = "Epidemia Encadenada",
	Calidad = "Epica",
	Cooldown = 600,
	Mana = 240,
	Descripcion = "Transmite las toxinas del objetivo a varios enemigos cercanos.",
	Objetivo = "Enemigo",
	Rango = 30,
	Ficha = {
		Tipo = "Propagación de debuffs",
		Mecanica = "Hasta 4 saltos de 10 studs con visión, sin repetir enemigos; cada contagiado recibe tantas dosis como tenía el origen (tope 3). Lo contagiado no vuelve a contagiar (sin recursión).",
		Handler = "ME_Epidemia",
		Vfx = "Cadena",
		Epidemia = { Saltos = 4, Radio = 10, DosisMax = 3 },
	},
})
agregar({
	Id = "POISON_010",
	Nombre = "Plaga Pestilente Global",
	Calidad = "Legendaria",
	Cooldown = 1200,
	Mana = 420,
	Descripcion = "Una plaga cubre una zona enorme del encuentro durante 15 s: acumula veneno, reduce armadura y daña progresivamente.",
	Objetivo = "AreaEnemigos",
	Centro = "Objetivo",
	Rango = 40,
	Radio = 24,
	Casteo = 2,
	Opcional = true,
	Apunte = true,
	Ficha = {
		Tipo = "Ultimate de infección masiva",
		Mecanica = "Zona de 24 studs (no todo el servidor ni otras instancias): cada 1,5 s una dosis de Toxina, −10 % de defensa renovado y daño a cada enemigo dentro; dosis con el tope del motor.",
		Handler = "ME_Zona",
		Vfx = "Zona",
		Zona = {
			Duracion = 15,
			Intervalo = 1.5,
			Radio = 24,
			MaxImpactos = 10,
			MaxObjetivos = 12,
			Centro = "Punto",
			EfectosEnemigos = {
				TOX(3, 0.15),
				{ Tipo = "Aura", Stat = "Defensa", Porcentaje = -10, Duracion = 2 } :: Efecto,
				D(10, 0.4, "Veneno"),
			},
			Forma = "Cupula",
		},
	},
})

------------------------------------------------------------------------
-- API pura
------------------------------------------------------------------------

MagoElementalConfig.Habilidades = Habilidades
MagoElementalConfig.Fichas = Fichas

local porId: { [string]: number } = {}
for i, h in Habilidades do
	porId[h.Id] = i
end

-- Índice global (el de UsarHabilidad) de un SkillId; nil si no existe.
function MagoElementalConfig.IndiceDe(id: string): number?
	return porId[id]
end

function MagoElementalConfig.EsElemento(id: unknown): boolean
	return typeof(id) == "string" and MagoElementalConfig.Elementos[id :: string] ~= nil
end

-- Los diez SkillIds de un elemento, en orden de catálogo.
function MagoElementalConfig.De(elemento: string?): { string }
	local salida: { string } = {}
	if not elemento or not MagoElementalConfig.Elementos[elemento] then
		return salida
	end
	for _, h in Habilidades do
		if h.ElementId == elemento then
			table.insert(salida, h.Id)
		end
	end
	return salida
end

-- La legendaria (Cat IV) de un elemento.
function MagoElementalConfig.Legendaria(elemento: string): string?
	for _, h in Habilidades do
		if h.ElementId == elemento and h.Categoria == 4 then
			return h.Id
		end
	end
	return nil
end

return MagoElementalConfig
