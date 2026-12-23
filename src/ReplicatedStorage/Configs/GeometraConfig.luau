--!strict
-- GeometraConfig: la clase Geómetra («Arquitecto Arcano / Maestro de
-- Vectores», docs/geometra.md).
--
-- 30 habilidades en orden FIJO: el índice en `Habilidades` es el de
-- `UsarHabilidad` y nunca cambia (GEOMETER_001 = 1 … GEOMETER_030 = 30).
-- Categorías 8/8/8/6: I = 001–008 (2–3 s), II = 009–016 (120 s exactos),
-- III = 017–024 (600 s exactos), IV = 025–030 (1200 s exactos).
--
-- No había un catálogo anterior del Geómetra en el repo ni en los documentos
-- del proyecto: nombres, ids y fichas son los del prompt maestro del 20/12.
-- Los números viven en GeometraBalanceConfig. Todas están disponibles sin
-- equipar (como en las demás clases de 30); el servidor decide si se pueden
-- usar: runa (arma del perfil), maná, recarga, objetivo, figura, límites.
--
-- Runas duales: el modo (PHYSICAL / MAGICAL) lo decide el servidor con el
-- arma del perfil (ReglasGeometria.ModoDeArma). Una habilidad tiene UNA
-- recarga, sea cual sea la runa.

local HabilidadTipos = require(script.Parent.HabilidadTipos)
local Balance = require(script.Parent.GeometraBalanceConfig)

type Habilidad = HabilidadTipos.Habilidad

export type Entrada = {
	Id: string,
	Nombre: string,
	Calidad: HabilidadTipos.Calidad,
	Tipo: string,
	Descripcion: string,
	Objetivo: HabilidadTipos.TipoObjetivo,
	Handler: string,
	-- Necesita un aliado de la Party distinto del Geómetra.
	SoloAliado: boolean?,
	-- Ofensiva: rompe el sigilo propio y necesita una runa válida.
	Ofensiva: boolean?,
	-- Objetivo opcional (Vector Cortante: un enemigo o un nodo propio).
	Opcional: boolean?,
}

local GeometraConfig = {}

GeometraConfig.ClaseId = "Geometra"

GeometraConfig.Categorias = {
	{ Nombre = "I · Vectores y anclajes", Recarga = "2-3 s" },
	{ Nombre = "II · Figuras", Recarga = "2 min" },
	{ Nombre = "III · Dominios", Recarga = "10 min" },
	{ Nombre = "IV · Legendarias", Recarga = "20 min" },
}

GeometraConfig.RecargaCategoria = { [2] = 120, [3] = 600, [4] = 1200 } :: { [number]: number }
GeometraConfig.PorCategoria = { 8, 8, 8, 6 }
GeometraConfig.Resurreccion = "GEOMETER_027"
GeometraConfig.Anclaje = "GEOMETER_001"
GeometraConfig.Conexion = "GEOMETER_004"

local CATALOGO: { Entrada } = {
	-- I
	{
		Id = "GEOMETER_001",
		Nombre = "Punto de Anclaje",
		Calidad = "Comun",
		Tipo = "Nodo",
		Descripcion = "Fija un nodo en el punto apuntado (metálico con runa física, etéreo con runa mágica). Queda seleccionado para conectarlo.",
		Objetivo = "Propio",
		Handler = "GE_Anclaje",
	},
	{
		Id = "GEOMETER_002",
		Nombre = "Vector Cortante",
		Calidad = "Comun",
		Tipo = "Ataque lineal",
		Descripcion = "Un corte en línea recta hasta el enemigo o hasta un nodo propio: daña a todos los de la línea. Pega más fuerte si termina en un nodo.",
		Objetivo = "Enemigo",
		Handler = "GE_Vector",
		Ofensiva = true,
		Opcional = true,
	},
	{
		Id = "GEOMETER_003",
		Nombre = "Desplazamiento Vectorial",
		Calidad = "Comun",
		Tipo = "Movilidad",
		Descripcion = "Un desplazamiento corto hacia donde apuntás, sin atravesar paredes ni límites. La runa física además amortigua golpes físicos un momento.",
		Objetivo = "Propio",
		Handler = "GE_Desplazar",
	},
	{
		Id = "GEOMETER_004",
		Nombre = "Conexión de Vértices",
		Calidad = "Comun",
		Tipo = "Arista",
		Descripcion = "Une el nodo seleccionado con el nodo propio apuntado. Si cierra un triángulo, un cuadrilátero o un hexágono válido, la figura queda lista.",
		Objetivo = "Propio",
		Handler = "GE_Conectar",
	},
	{
		Id = "GEOMETER_005",
		Nombre = "Corte Tangencial",
		Calidad = "Comun",
		Tipo = "Cuerpo a cuerpo",
		Descripcion = "Golpe cercano: sangrado con runa física, ralentización con runa mágica.",
		Objetivo = "Enemigo",
		Handler = "GE_Golpe",
		Ofensiva = true,
	},
	{
		Id = "GEOMETER_006",
		Nombre = "Runa de Estabilidad",
		Calidad = "Inusual",
		Tipo = "Protección personal",
		Descripcion = "Menos daño físico (runa física) o menos daño mágico y un escudo breve (runa mágica).",
		Objetivo = "Propio",
		Handler = "GE_Estabilidad",
	},
	{
		Id = "GEOMETER_007",
		Nombre = "Impulso de Coordenadas",
		Calidad = "Inusual",
		Tipo = "Desplazamiento de objetivo",
		Descripcion = "Empuja al enemigo (runa física) o lo atrae hacia tu nodo más cercano (runa mágica). Los jefes no se mueven.",
		Objetivo = "Enemigo",
		Handler = "GE_Impulso",
		Ofensiva = true,
	},
	{
		Id = "GEOMETER_008",
		Nombre = "Lectura del Plano",
		Calidad = "Inusual",
		Tipo = "Análisis",
		Descripcion = "Muestra tus nodos, aristas y figuras (válidas, incompletas y los cierres posibles) y, por unos segundos, tus próximos anclajes y conexiones llegan más lejos.",
		Objetivo = "Propio",
		Handler = "GE_Lectura",
	},
	-- II
	{
		Id = "GEOMETER_009",
		Nombre = "Triángulo de Convergencia",
		Calidad = "Rara",
		Tipo = "Figura · ataque",
		Descripcion = "Consume un triángulo propio: hojas (física) o energía (mágica) golpean a los enemigos que estén dentro.",
		Objetivo = "Propio",
		Handler = "GE_Convergencia",
		Ofensiva = true,
	},
	{
		Id = "GEOMETER_010",
		Nombre = "Muralla de Vectores",
		Calidad = "Rara",
		Tipo = "Estructura",
		Descripcion = "Levanta una barrera temporal sobre una arista propia: muro metálico que frena el paso (física) o barrera de energía que frena ataques (mágica).",
		Objetivo = "Propio",
		Handler = "GE_Muralla",
	},
	{
		Id = "GEOMETER_011",
		Nombre = "Cuadrilátero de Protección",
		Calidad = "Rara",
		Tipo = "Figura · protección",
		Descripcion = "Un cuadrilátero propio protege a la Party que esté DENTRO: menos daño físico, o menos daño mágico y un escudo.",
		Objetivo = "Propio",
		Handler = "GE_Proteccion",
	},
	{
		Id = "GEOMETER_012",
		Nombre = "Prisma de Contención",
		Calidad = "Rara",
		Tipo = "Control",
		Descripcion = "Encierra a un enemigo: no se puede mover (física) o queda en estasis (mágica). Los jefes resisten.",
		Objetivo = "Enemigo",
		Handler = "GE_Prisma",
		Ofensiva = true,
	},
	{
		Id = "GEOMETER_013",
		Nombre = "Intersección de Filos",
		Calidad = "Rara",
		Tipo = "Ataque de intersección",
		Descripcion = "Donde se cruzan dos aristas propias estalla un ataque: cortes y sangrado o descargas que silencian.",
		Objetivo = "Propio",
		Handler = "GE_Interseccion",
		Ofensiva = true,
	},
	{
		Id = "GEOMETER_014",
		Nombre = "Runa de Descomposición",
		Calidad = "Rara",
		Tipo = "Debilitamiento",
		Descripcion = "Baja la defensa física (runa física) o mágica (runa mágica) del enemigo. No se acumula consigo misma.",
		Objetivo = "Enemigo",
		Handler = "GE_Descomposicion",
		Ofensiva = true,
	},
	{
		Id = "GEOMETER_015",
		Nombre = "Nodo de Traslación",
		Calidad = "Rara",
		Tipo = "Movilidad · nodo móvil",
		Descripcion = "Apuntando a un nodo propio, te traslada a él. Si no, crea un nodo MÓVIL que te sigue: las figuras que lo usan se deforman con vos.",
		Objetivo = "Propio",
		Handler = "GE_Traslacion",
	},
	{
		Id = "GEOMETER_016",
		Nombre = "Campo de Paralelismo",
		Calidad = "Rara",
		Tipo = "Campo",
		Descripcion = "Entre dos aristas propias paralelas se forma un campo que protege a la Party de adentro (y frena a los enemigos con runa mágica).",
		Objetivo = "Propio",
		Handler = "GE_Paralelismo",
	},
	-- III
	{
		Id = "GEOMETER_017",
		Nombre = "Hexágono de Dominio",
		Calidad = "Epica",
		Tipo = "Figura · campo ofensivo",
		Descripcion = "Un hexágono propio se vuelve un dominio: hojas que dañan (física) o distorsión que daña, frena y debilita (mágica) a los de adentro.",
		Objetivo = "Propio",
		Handler = "GE_Dominio",
		Ofensiva = true,
	},
	{
		Id = "GEOMETER_018",
		Nombre = "Ruptura del Plano",
		Calidad = "Epica",
		Tipo = "Área",
		Descripcion = "Fractura un área: fragmentos metálicos con sangrado o distorsión que frena. No modifica el terreno.",
		Objetivo = "Propio",
		Handler = "GE_Ruptura",
		Ofensiva = true,
	},
	{
		Id = "GEOMETER_019",
		Nombre = "Estasis Poligonal",
		Calidad = "Epica",
		Tipo = "Figura · control",
		Descripcion = "Una figura propia retiene a los enemigos de adentro: inmovilizados (física) o muy lentos e interrumpidos (mágica). Con tope por objetivo.",
		Objetivo = "Propio",
		Handler = "GE_Estasis",
		Ofensiva = true,
	},
	{
		Id = "GEOMETER_020",
		Nombre = "Fortaleza Euclidiana",
		Calidad = "Epica",
		Tipo = "Defensa de Party",
		Descripcion = "Una fortaleza alrededor tuyo (o de tu figura): menos daño físico (física) o escudos (mágica) para la Party cercana.",
		Objetivo = "Propio",
		Handler = "GE_Fortaleza",
	},
	{
		Id = "GEOMETER_021",
		Nombre = "Refracción de Trayectorias",
		Calidad = "Epica",
		Tipo = "Defensa contra proyectiles",
		Descripcion = "Intercepta (física) o desvía (mágica) los proyectiles reales que vayan hacia tu Party cercana, hasta un máximo.",
		Objetivo = "Propio",
		Handler = "GE_Refraccion",
	},
	{
		Id = "GEOMETER_022",
		Nombre = "Gravedad de los Seis Vértices",
		Calidad = "Epica",
		Tipo = "Figura · gravedad",
		Descripcion = "Un hexágono convexo propio atrae (mágica) o retiene (física) a los enemigos de adentro. Nunca saca a un jefe de su arena.",
		Objetivo = "Propio",
		Handler = "GE_Gravedad",
		Ofensiva = true,
	},
	{
		Id = "GEOMETER_023",
		Nombre = "Simetría de Protección",
		Calidad = "Epica",
		Tipo = "Escudo compartido",
		Descripcion = "Une a un aliado con vos: una reserva común absorbe el daño de cualquiera de los dos (solo físico con runa física).",
		Objetivo = "Aliado",
		Handler = "GE_Simetria",
		SoloAliado = true,
	},
	{
		Id = "GEOMETER_024",
		Nombre = "Aceleración del Continuo",
		Calidad = "Epica",
		Tipo = "Tiempo",
		Descripcion = "Ataques físicos más rápidos (física) o casteo más rápido (mágica). No toca las recargas de 2, 10 ni 20 minutos.",
		Objetivo = "Propio",
		Handler = "GE_Aceleracion",
	},
	-- IV
	{
		Id = "GEOMETER_025",
		Nombre = "Arquitecto del Infinito",
		Calidad = "Legendaria",
		Tipo = "Transformación",
		Descripcion = "Por un rato: más nodos, aristas y figuras (con tope), más alcance y técnicas más potentes.",
		Objetivo = "Propio",
		Handler = "GE_Transformar",
	},
	{
		Id = "GEOMETER_026",
		Nombre = "Colapso de las Dimensiones",
		Calidad = "Legendaria",
		Tipo = "Figura · colapso",
		Descripcion = "Consume tu figura más grande: el área real de la figura colapsa sobre los enemigos de adentro. Más fuerte cuantos más vértices.",
		Objetivo = "Propio",
		Handler = "GE_Colapso",
		Ofensiva = true,
	},
	{
		Id = "GEOMETER_027",
		Nombre = "Círculo de Ascensión Geométrica",
		Calidad = "Legendaria",
		Tipo = "Resurrección",
		Descripcion = "Con un hexágono convexo propio, resucita a los aliados de tu Party caídos DENTRO de él. Consume la figura.",
		Objetivo = "Propio",
		Handler = "GE_Ascension",
	},
	{
		Id = "GEOMETER_028",
		Nombre = "Dominio Absoluto de las Coordenadas",
		Calidad = "Legendaria",
		Tipo = "Campo de control",
		Descripcion = "Un campo alrededor tuyo: daño e inmovilización (física) o lentitud, estasis breve y daño (mágica).",
		Objetivo = "Propio",
		Handler = "GE_DominioAbsoluto",
		Ofensiva = true,
	},
	{
		Id = "GEOMETER_029",
		Nombre = "Teorema de la Realidad Fracturada",
		Calidad = "Legendaria",
		Tipo = "Ataque definitivo",
		Descripcion = "Cada figura y cada arista propias descargan sobre los enemigos que tocan, con tope de golpes por enemigo. Sin figuras, estalla alrededor tuyo.",
		Objetivo = "Propio",
		Handler = "GE_Teorema",
		Ofensiva = true,
	},
	{
		Id = "GEOMETER_030",
		Nombre = "El Legado del Primer Geómetra",
		Calidad = "Legendaria",
		Tipo = "Transformación suprema",
		Descripcion = "Más nodos, aristas y figuras (con tope), nodos más duraderos, técnicas más potentes y protección para tu Party cercana. No revive ni reinicia recargas.",
		Objetivo = "Propio",
		Handler = "GE_Legado",
	},
}

local function categoriaDe(n: number): number
	if n <= 8 then
		return 1
	elseif n <= 16 then
		return 2
	elseif n <= 24 then
		return 3
	end
	return 4
end

local Habilidades: { Habilidad } = {}
local Entradas: { [string]: Entrada } = {}

for i, e in CATALOGO do
	local ficha = Balance.Fichas[e.Id]
	assert(ficha, `falta el balance de {e.Id}`)
	local cat = categoriaDe(i)
	local h: Habilidad = {
		Id = e.Id,
		Ref = e.Id,
		Numero = i,
		Nombre = e.Nombre,
		Descripcion = e.Descripcion,
		Calidad = e.Calidad,
		Categoria = cat,
		CostoMana = ficha.Mana,
		Cooldown = ficha.Cooldown,
		Rango = ficha.Rango,
		TiempoCasteo = ficha.Casteo,
		Objetivo = e.Objetivo,
		Radio = ficha.Radio,
		-- Los efectos los aplica GeometraManager por la tubería común
		-- (CombatManager.AplicarEfecto): dependen de la runa del momento.
		Efectos = {},
		ObjetivoOpcional = if e.Opcional then true else nil,
		UsaApunte = true,
		Especial = e.Handler,
		ResuelveEspecial = true,
		RecargaExacta = if cat >= 2 then true else nil,
		MismaInstancia = true,
		RompeSigilo = if e.Ofensiva then nil else false,
	}
	table.insert(Habilidades, h)
	Entradas[e.Id] = e
end

GeometraConfig.Habilidades = Habilidades
GeometraConfig.Entradas = Entradas
GeometraConfig.Balance = Balance

function GeometraConfig.Indice(id: string): number?
	for i, h in Habilidades do
		if h.Id == id then
			return i
		end
	end
	return nil
end

return GeometraConfig
