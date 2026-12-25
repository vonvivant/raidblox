--!strict
-- ArchimagoConfig: la profesión Archimago (orden del 25/12, docs/archimago.md),
-- la evolución del Mago (NO una clase más). Conjurador Elemental / Maestro
-- Arcano: daño mágico a distancia y control, con fuego, hielo, electricidad y
-- magia arcana en UN catálogo de 30 hechizos. No se consagra ni visita
-- templos (eso es el Mago Elemental), no da maná a nadie (eso es el
-- Arcanista), no cura ni revive.
--
-- 30 hechizos ARCHIMAGO_001–030, 8/8/8/6. Los números están en
-- ArchimagoBalanceConfig. Todos los resuelve ArchimagoManager
-- (ResuelveEspecial): el motor valida antes clase, objetivo, alcance, línea de
-- visión, PvP, instancia, costo, recarga, casteo y estado.

local Tipos = require(script.Parent.HabilidadTipos)
local B = require(script.Parent.ArchimagoBalanceConfig)

local CLASE = "Archimago"
-- La profesión base de antes. Solo se usa para traducir perfiles y pedidos
-- viejos (ClassConfig.Canonica): no es una clase elegible.
local CLASE_LEGADO = "Mago"

-- Elemento del hechizo, informativo (HUD, efectos, Avatar). "Arcano" no es
-- elemental: el Avatar no lo potencia.
export type ElementoArchimago = "Fuego" | "Hielo" | "Electrico" | "Arcano"

type Forma = "Enemigo" | "Suelo" | "Propio"

type Entrada = {
	Id: string,
	Nombre: string,
	Descripcion: string,
	Calidad: Tipos.Calidad,
	Forma: Forma,
	Elemento: ElementoArchimago,
	Especial: string,
	Rango: number?,
}

local entradas: { Entrada } = {
	-- I · Básicas (2–3 s)
	{
		Id = "ARCHIMAGO_001",
		Nombre = "Descarga de Fuego",
		Descripcion = "Una descarga de fuego al enemigo: daño mágico de fuego y una quemadura leve de 4 s.",
		Calidad = "Comun",
		Forma = "Enemigo",
		Elemento = "Fuego",
		Especial = "AR_Proyectil",
	},
	{
		Id = "ARCHIMAGO_002",
		Nombre = "Flecha de Hielo",
		Descripcion = "Daño mágico de hielo y −20 % de velocidad de movimiento durante 4 s.",
		Calidad = "Comun",
		Forma = "Enemigo",
		Elemento = "Hielo",
		Especial = "AR_Proyectil",
	},
	{
		Id = "ARCHIMAGO_003",
		Nombre = "Orbe de Chispa",
		Descripcion = "Rayo instantáneo que rebota a un segundo enemigo distinto (2 en total).",
		Calidad = "Comun",
		Forma = "Enemigo",
		Elemento = "Electrico",
		Especial = "AR_Cadena",
	},
	{
		Id = "ARCHIMAGO_004",
		Nombre = "Barrera Arcana",
		Descripcion = "8 s: absorbe parte de cada golpe físico o mágico pagándolo con tu maná. Si no te alcanza el maná, entra el resto.",
		Calidad = "Inusual",
		Forma = "Propio",
		Elemento = "Arcano",
		Especial = "AR_Barrera",
	},
	{
		Id = "ARCHIMAGO_005",
		Nombre = "Teletransporte Corto",
		Descripcion = "Aparecés hasta 8 studs hacia donde mirás, sin atravesar paredes.",
		Calidad = "Inusual",
		Forma = "Propio",
		Elemento = "Arcano",
		Especial = "AR_Blink",
	},
	{
		Id = "ARCHIMAGO_006",
		Nombre = "Nova de Escarcha Menor",
		Descripcion = "Congela 1,5 s a los enemigos a 5 studs.",
		Calidad = "Comun",
		Forma = "Propio",
		Elemento = "Hielo",
		Especial = "AR_Nova",
	},
	{
		Id = "ARCHIMAGO_007",
		Nombre = "Misil Arcano Rápido",
		Descripcion = "Tres misiles arcanos guiados al enemigo.",
		Calidad = "Comun",
		Forma = "Enemigo",
		Elemento = "Arcano",
		Especial = "AR_Misiles",
	},
	{
		Id = "ARCHIMAGO_008",
		Nombre = "Meditación de Maná",
		Descripcion = "Canal de 3 s sin moverte: al completarlo recuperás el 30 % de tu maná máximo. Nada se acelera.",
		Calidad = "Inusual",
		Forma = "Propio",
		Elemento = "Arcano",
		Especial = "AR_Meditacion",
	},
	-- II · Avanzadas (120 s)
	{
		Id = "ARCHIMAGO_009",
		Nombre = "Meteorito",
		Descripcion = "Un meteorito cae en el punto: gran daño mágico de fuego en el área.",
		Calidad = "Rara",
		Forma = "Suelo",
		Elemento = "Fuego",
		Especial = "AR_Meteorito",
	},
	{
		Id = "ARCHIMAGO_010",
		Nombre = "Ventisca",
		Descripcion = "6 s de tormenta helada: daño, lentitud y frío que congela a quien se queda adentro.",
		Calidad = "Rara",
		Forma = "Suelo",
		Elemento = "Hielo",
		Especial = "AR_Ventisca",
	},
	{
		Id = "ARCHIMAGO_011",
		Nombre = "Cadena de Relámpagos",
		Descripcion = "El rayo salta entre hasta 5 enemigos distintos, con menos daño en cada salto.",
		Calidad = "Rara",
		Forma = "Enemigo",
		Elemento = "Electrico",
		Especial = "AR_Cadena",
	},
	{
		Id = "ARCHIMAGO_012",
		Nombre = "Escudo de Llamas",
		Descripcion = "6 s: −20 % de daño mágico recibido y quemás a quien te pegue cuerpo a cuerpo.",
		Calidad = "Rara",
		Forma = "Propio",
		Elemento = "Fuego",
		Especial = "AR_EscudoLlamas",
	},
	{
		Id = "ARCHIMAGO_013",
		Nombre = "Polimorfia",
		Descripcion = "Convierte al enemigo en oveja 6 s: no actúa. Se rompe si recibe daño. Los jefes son inmunes.",
		Calidad = "Rara",
		Forma = "Enemigo",
		Elemento = "Arcano",
		Especial = "AR_Polimorfia",
	},
	{
		Id = "ARCHIMAGO_014",
		Nombre = "Invisibilidad Arcana",
		Descripcion = "5 s invisible. Los monstruos te pierden; atacar te revela.",
		Calidad = "Rara",
		Forma = "Propio",
		Elemento = "Arcano",
		Especial = "AR_Invisibilidad",
	},
	{
		Id = "ARCHIMAGO_015",
		Nombre = "Pozo de Maná",
		Descripcion = "Runa de 15 s: dentro recuperás tu maná más rápido, y tu Party recarga un 10 % más rápido sus hechizos básicos.",
		Calidad = "Rara",
		Forma = "Suelo",
		Elemento = "Arcano",
		Especial = "AR_Pozo",
	},
	{
		Id = "ARCHIMAGO_016",
		Nombre = "Onda de Choque Mágica",
		Descripcion = "Empuja a los enemigos a 10 studs. Los jefes no se mueven.",
		Calidad = "Rara",
		Forma = "Propio",
		Elemento = "Arcano",
		Especial = "AR_Onda",
	},
	-- III · Épicas (600 s)
	{
		Id = "ARCHIMAGO_017",
		Nombre = "Tormenta de Fuego Cataclísmica",
		Descripcion = "8 s de lluvia de fuego en el área: daño y quemaduras.",
		Calidad = "Epica",
		Forma = "Suelo",
		Elemento = "Fuego",
		Especial = "AR_Tormenta",
	},
	{
		Id = "ARCHIMAGO_018",
		Nombre = "Prisión de Hielo Absoluto",
		Descripcion = "Encierra al enemigo en hielo 5 s: no se mueve ni actúa.",
		Calidad = "Epica",
		Forma = "Enemigo",
		Elemento = "Hielo",
		Especial = "AR_Prision",
	},
	{
		Id = "ARCHIMAGO_019",
		Nombre = "Sobrecarga de Rayo",
		Descripcion = "10 s: tus golpes eléctricos lanzan un rayo extra a otro enemigo cercano.",
		Calidad = "Epica",
		Forma = "Propio",
		Elemento = "Electrico",
		Especial = "AR_Sobrecarga",
	},
	{
		Id = "ARCHIMAGO_020",
		Nombre = "Cono de Frío Extremo",
		Descripcion = "Frío en un cono al frente: daño de hielo y congela 2 s.",
		Calidad = "Epica",
		Forma = "Propio",
		Elemento = "Hielo",
		Especial = "AR_Cono",
	},
	{
		Id = "ARCHIMAGO_021",
		Nombre = "Invocación de Elemental de Fuego",
		Descripcion = "Un elemental de fuego pelea a tu lado 25 s. Uno a la vez.",
		Calidad = "Epica",
		Forma = "Propio",
		Elemento = "Fuego",
		Especial = "AR_Elemental",
	},
	{
		Id = "ARCHIMAGO_022",
		Nombre = "Singularidad Arcana",
		Descripcion = "Un agujero negro de 3 s atrae a los enemigos hacia el punto.",
		Calidad = "Epica",
		Forma = "Suelo",
		Elemento = "Arcano",
		Especial = "AR_Singularidad",
	},
	{
		Id = "ARCHIMAGO_023",
		Nombre = "Claridad Mental Suprema",
		Descripcion = "10 s: tus hechizos con casteo salen instantáneos. Se pagan igual; la meditación no se acelera.",
		Calidad = "Epica",
		Forma = "Propio",
		Elemento = "Arcano",
		Especial = "AR_Claridad",
	},
	{
		Id = "ARCHIMAGO_024",
		Nombre = "Aura de Escudo Espejo",
		Descripcion = "8 s: devolvés al atacante el 40 % del daño directo que recibís.",
		Calidad = "Epica",
		Forma = "Propio",
		Elemento = "Arcano",
		Especial = "AR_Espejo",
	},
	-- IV · Legendarias (1200 s)
	{
		Id = "ARCHIMAGO_025",
		Nombre = "Avatar del Archimago",
		Descripcion = "20 s: maná máximo ×2 (sin rellenar), hechizos a mitad de costo y +75 % de daño de fuego, hielo y electricidad.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Elemento = "Arcano",
		Especial = "AR_Avatar",
	},
	{
		Id = "ARCHIMAGO_026",
		Nombre = "Apocalipsis Elemental",
		Descripcion = "Explosión de fuego, hielo y electricidad a tu alrededor (18 studs).",
		Calidad = "Legendaria",
		Forma = "Propio",
		Elemento = "Fuego",
		Especial = "AR_Apocalipsis",
	},
	{
		Id = "ARCHIMAGO_027",
		Nombre = "Dominio Temporal",
		Descripcion = "12 s para vos y tu Party a 35 studs: +50 % velocidad de ataque y de casteo, +30 % de movimiento.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Elemento = "Arcano",
		Especial = "AR_Dominio",
	},
	{
		Id = "ARCHIMAGO_028",
		Nombre = "Cataclismo de Meteoros Múltiples",
		Descripcion = "Cinco meteoritos seguidos sobre el área elegida.",
		Calidad = "Legendaria",
		Forma = "Suelo",
		Elemento = "Fuego",
		Especial = "AR_Cataclismo",
	},
	{
		Id = "ARCHIMAGO_029",
		Nombre = "Barrera de Invulnerabilidad Arcana",
		Descripcion = "6 s inmune a daño y a control. Solo vos.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Elemento = "Arcano",
		Especial = "AR_Invulnerabilidad",
	},
	{
		Id = "ARCHIMAGO_030",
		Nombre = "El Legado del Primer Hechicero",
		Descripcion = "15 s para vos y los Archimagos de tu Party cerca: hechizos sin costo de maná y casteos instantáneos.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Elemento = "Arcano",
		Especial = "AR_Legado",
	},
}

local categorias = {
	{ Nombre = "I · Básicos", Recarga = "2-3 s" },
	{ Nombre = "II · Avanzados", Recarga = "2 min" },
	{ Nombre = "III · Épicos", Recarga = "10 min" },
	{ Nombre = "IV · Legendarios", Recarga = "20 min" },
}

local RECARGAS = { 0, 120, 600, 1200 }

-- Radio de las áreas (lo leen los talentos de radio con CombatManager.RadioDe).
local RADIOS: { [string]: number } = {
	ARCHIMAGO_006 = B.Nova.Radio,
	ARCHIMAGO_009 = B.Meteorito.Radio,
	ARCHIMAGO_010 = B.Ventisca.Radio,
	ARCHIMAGO_015 = B.Pozo.Radio,
	ARCHIMAGO_016 = B.Onda.Radio,
	ARCHIMAGO_017 = B.Tormenta.Radio,
	ARCHIMAGO_022 = B.Singularidad.Radio,
	ARCHIMAGO_026 = B.Apocalipsis.Radio,
	ARCHIMAGO_027 = B.Dominio.Radio,
	ARCHIMAGO_028 = B.Cataclismo.Area,
	ARCHIMAGO_030 = B.Legado.Radio,
}

-- Ofensivas que no apuntan a un enemigo (las de objetivo «Enemigo» ya lo son).
local OFENSIVAS: { [string]: boolean } = {
	ARCHIMAGO_006 = true,
	ARCHIMAGO_009 = true,
	ARCHIMAGO_010 = true,
	ARCHIMAGO_016 = true,
	ARCHIMAGO_017 = true,
	ARCHIMAGO_020 = true,
	ARCHIMAGO_022 = true,
	ARCHIMAGO_026 = true,
	ARCHIMAGO_028 = true,
}

local habilidades: { Tipos.Habilidad } = {}
local elementos: { [string]: ElementoArchimago } = {}
for i, e in entradas do
	local cat = if i <= 8 then 1 elseif i <= 16 then 2 elseif i <= 24 then 3 else 4
	local recarga = if cat == 1 then B.RecargaCatI[e.Id] else RECARGAS[cat]
	local forma = e.Forma
	elementos[e.Id] = e.Elemento
	habilidades[i] = {
		Id = e.Id,
		Ref = e.Id,
		Numero = i,
		Nombre = e.Nombre,
		Descripcion = e.Descripcion,
		Calidad = e.Calidad,
		Categoria = cat,
		CostoMana = B.Costo[e.Id],
		Cooldown = recarga,
		RecargaExacta = cat > 1,
		Rango = if forma == "Enemigo" then (e.Rango or B.Rango) elseif forma == "Suelo" then B.Colocacion else 0,
		Radio = RADIOS[e.Id],
		TiempoCasteo = B.Casteo[e.Id] or 0,
		CasteoFijo = if e.Id == "ARCHIMAGO_008" then true else nil,
		Objetivo = if forma == "Enemigo" then "Enemigo" else "Propio",
		Efectos = {},
		UsaApunte = if forma == "Suelo" or e.Id == "ARCHIMAGO_005" or e.Id == "ARCHIMAGO_020" then true else nil,
		Especial = e.Especial,
		ResuelveEspecial = true,
		MismaInstancia = true,
		-- Atacar revela (también lo que sale de uno mismo: la nova, la onda,
		-- el cono, el apocalipsis); el apoyo propio y el pozo, no.
		RompeSigilo = forma == "Enemigo" or OFENSIVAS[e.Id] == true,
	}
end

-- SkillIds del Mago -> destino en el catálogo nuevo. NINGUNO es una
-- equivalencia exacta: son reemplazos planificados por el catálogo ampliado
-- (mismo papel, otros números). Se usa para trasladar tarjetas de barras,
-- recargas largas y punteros de talentos; nunca habilita una habilidad
-- vieja ni la ejecuta.
local LEGADO: { [string]: string } = {
	ProyectilArcano = "ARCHIMAGO_007", -- hechizo básico rápido -> 3 misiles arcanos
	BolaFuego = "ARCHIMAGO_001", -- gran daño de fuego con casteo -> descarga de fuego (1 s)
	NovaEscarcha = "ARCHIMAGO_006", -- 12 studs, daño y 1 s -> 5 studs, congela 1,5 s, sin daño
	Meteoro = "ARCHIMAGO_009", -- 20 s de recarga -> 120 s exactos, casteo 2,5 s
}

return {
	ClaseId = CLASE,
	ClaseLegado = CLASE_LEGADO,
	Categorias = categorias,
	Habilidades = habilidades,
	Elementos = elementos,
	Legado = LEGADO,
	Balance = B,
}
