--!strict
-- TalentosConfig: el árbol de talentos y las reglas puras para gastarlos.
--
-- Un talento no da estadísticas: **modifica una habilidad concreta** (menos
-- recarga, menos costo, más potencia —daño o cura—, más alcance, más radio). Se eligió así a
-- propósito: las pasivas de porcentaje hacen que un personaje con el árbol
-- lleno le pegue mucho más fuerte a uno nuevo, y esto se siente al jugar sin
-- inflar los números.
--
-- Puntos: 1 por nivel **desde el nivel 10** (a esa altura ya conocés tu clase).
-- Al nivel máximo son 51, y el árbol tiene capacidad para más, así que no se
-- puede tener todo: hay que elegir. El Borrador de Recuerdos (NPC-004) resetea:
-- gratis la primera vez y después cada uno cuesta el doble, como el deshacer
-- del NPC de Cosméticos.
--
-- Los talentos están en tres niveles de profundidad. Los más profundos cuestan
-- más puntos por rango y piden puntos ya gastados en el árbol, que es lo que
-- hace que una decisión temprana valga algo.
--
-- El servidor usa este módulo para validar y para calcular los modificadores
-- que aplica CombatManager; la ventana lo usa para dibujar el árbol y mostrar
-- lo mismo que el servidor va a aplicar.

local GameConfig = require(script.Parent.GameConfig)

export type Modificador = "Recarga" | "Costo" | "Danio" | "Rango" | "Radio"

export type Talento = {
	Id: string,
	Nombre: string,
	-- Id de la habilidad que modifica, o "*" para todas las de la clase.
	Habilidad: string,
	Nivel: number, -- profundidad en el árbol: 1, 2 o 3
	Por: { [string]: number }, -- lo que suma cada punto gastado
}

-- Lo que devuelve el cálculo: multiplicadores que CombatManager aplica tal cual.
export type Modificadores = {
	Recarga: number,
	Costo: number,
	Danio: number,
	Rango: number,
	Radio: number,
}

local Config = {}

Config.NivelInicial = 10 -- antes de este nivel no hay puntos
Config.MaximoPorTalento = 4 -- rangos de cada talento
-- Cuánto cuesta cada rango según la profundidad, y cuántos puntos hay que tener
-- gastados en el árbol para abrir esa profundidad.
Config.CostoPorNivel = { 1, 2, 3 }
Config.RequisitoPorNivel = { 0, 10, 25 }

-- Reset (NPC-004 Borrador de Recuerdos): el primero gratis, después el doble
-- del anterior. Mismo criterio que deshacer en Cosméticos: poder arrepentirse
-- una vez es parte del juego; hacerlo todo el tiempo, no.
Config.ResetGratis = 1
Config.ResetBase = 3000
Config.ResetFactor = 2
Config.ResetTope = 192000

Config.Arbol = {
	Tanque = {
		{
			Id = "EscudoPesado",
			Nombre = "Escudo pesado",
			Habilidad = "GolpeDefensivo",
			Nivel = 1,
			Por = { Danio = 0.03 },
		},
		{ Id = "GritoRonco", Nombre = "Grito ronco", Habilidad = "Provocacion", Nivel = 1, Por = { Recarga = -0.04 } },
		{ Id = "PisadaAmplia", Nombre = "Pisada amplia", Habilidad = "Terremoto", Nivel = 1, Por = { Radio = 0.05 } },
		{ Id = "MurallaFirme", Nombre = "Muralla firme", Habilidad = "Muralla", Nivel = 1, Por = { Recarga = -0.04 } },
		{
			Id = "BrazoDeHierro",
			Nombre = "Brazo de hierro",
			Habilidad = "GolpeDefensivo",
			Nivel = 2,
			Por = { Danio = 0.04, Costo = -0.05 },
		},
		{ Id = "VozDeMando", Nombre = "Voz de mando", Habilidad = "Provocacion", Nivel = 2, Por = { Rango = 0.06 } },
		{ Id = "FallaProfunda", Nombre = "Falla profunda", Habilidad = "Terremoto", Nivel = 2, Por = { Danio = 0.04 } },
		{
			Id = "ParedInquebrantable",
			Nombre = "Pared inquebrantable",
			Habilidad = "Muralla",
			Nivel = 3,
			Por = { Recarga = -0.05, Costo = -0.05 },
		},
		{
			Id = "TerrenoPropio",
			Nombre = "Terreno propio",
			Habilidad = "Terremoto",
			Nivel = 3,
			Por = { Radio = 0.06, Danio = 0.03 },
		},
	} :: { Talento },
	-- Guerrero (25/12): mismos ids de talento, apuntando a GUERRERO_001–004.
	Guerrero = {
		{ Id = "FiloVivo", Nombre = "Filo vivo", Habilidad = "GUERRERO_001", Nivel = 1, Por = { Danio = 0.03 } },
		{
			Id = "BrutalidadSeca",
			Nombre = "Brutalidad seca",
			Habilidad = "GUERRERO_002",
			Nivel = 1,
			Por = { Recarga = -0.04 },
		},
		{ Id = "GiroAmplio", Nombre = "Giro amplio", Habilidad = "GUERRERO_003", Nivel = 1, Por = { Radio = 0.05 } },
		{
			Id = "GargantaAbierta",
			Nombre = "Garganta abierta",
			Habilidad = "GUERRERO_004",
			Nivel = 1,
			Por = { Recarga = -0.04 },
		},
		{
			Id = "DobleFilo",
			Nombre = "Doble filo",
			Habilidad = "GUERRERO_001",
			Nivel = 2,
			Por = { Danio = 0.04, Costo = -0.05 },
		},
		{
			Id = "ImpactoSordo",
			Nombre = "Impacto sordo",
			Habilidad = "GUERRERO_002",
			Nivel = 2,
			Por = { Danio = 0.04 },
		},
		{
			Id = "TorbellinoLargo",
			Nombre = "Torbellino largo",
			Habilidad = "GUERRERO_003",
			Nivel = 2,
			Por = { Radio = 0.06 },
		},
		{
			Id = "SedDeBatalla",
			Nombre = "Sed de batalla",
			Habilidad = "GUERRERO_004",
			Nivel = 3,
			Por = { Recarga = -0.05, Costo = -0.05 },
		},
		{
			Id = "CarniceriaControlada",
			Nombre = "Carnicería controlada",
			Habilidad = "GUERRERO_003",
			Nivel = 3,
			Por = { Danio = 0.04, Recarga = -0.03 },
		},
	} :: { Talento },
	-- El árbol del Mago, ahora del Archimago (25/12): mismos ids de talento
	-- (los rangos guardados siguen valiendo), apuntando a los hechizos que
	-- reemplazan a los viejos (ArchimagoConfig.Legado).
	Archimago = {
		{
			Id = "ManoRapida",
			Nombre = "Mano rápida",
			Habilidad = "ARCHIMAGO_007",
			Nivel = 1,
			Por = { Recarga = -0.04 },
		},
		{ Id = "LlamaViva", Nombre = "Llama viva", Habilidad = "ARCHIMAGO_001", Nivel = 1, Por = { Danio = 0.03 } },
		{
			Id = "EscarchaExtendida",
			Nombre = "Escarcha extendida",
			Habilidad = "ARCHIMAGO_006",
			Nivel = 1,
			Por = { Radio = 0.05 },
		},
		{
			Id = "CaidaPrecisa",
			Nombre = "Caída precisa",
			Habilidad = "ARCHIMAGO_009",
			Nivel = 1,
			Por = { Rango = 0.05 },
		},
		{
			Id = "ArcanoAfinado",
			Nombre = "Arcano afinado",
			Habilidad = "ARCHIMAGO_007",
			Nivel = 2,
			Por = { Danio = 0.04, Costo = -0.05 },
		},
		{
			Id = "CombustionLenta",
			Nombre = "Combustión lenta",
			Habilidad = "ARCHIMAGO_001",
			Nivel = 2,
			Por = { Danio = 0.04 },
		},
		{
			Id = "InviernoCercano",
			Nombre = "Invierno cercano",
			Habilidad = "ARCHIMAGO_006",
			Nivel = 2,
			Por = { Recarga = -0.05 },
		},
		{
			Id = "LluviaDeFuego",
			Nombre = "Lluvia de fuego",
			Habilidad = "ARCHIMAGO_009",
			Nivel = 3,
			Por = { Radio = 0.06, Danio = 0.03 },
		},
		{ Id = "MenteAhorrativa", Nombre = "Mente ahorrativa", Habilidad = "*", Nivel = 3, Por = { Costo = -0.06 } },
	} :: { Talento },
	-- Summoner (12/12, hito B): talentos sobre sus habilidades personales y
	-- los básicos de las entidades. Ninguno de recarga toca Cat II–IV (recarga
	-- exacta) ni las invocaciones (su recarga de reemplazo la fija la clase).
	-- Mejoran a la entidad, nunca dan un ataque personal.
	Summoner = {
		{
			Id = "VinculoFirme",
			Nombre = "Vínculo firme",
			Habilidad = "ZarpazoBrutal",
			Nivel = 1,
			Por = { Danio = 0.03 },
		},
		{ Id = "FocoArcano", Nombre = "Foco arcano", Habilidad = "DescargaEterea", Nivel = 1, Por = { Danio = 0.03 } },
		{
			Id = "AlcanceDelNexo",
			Nombre = "Alcance del Nexo",
			Habilidad = "DescargaEterea",
			Nivel = 1,
			Por = { Rango = 0.05 },
		},
		{
			Id = "CorrientePura",
			Nombre = "Corriente pura",
			Habilidad = "InvocarFisica",
			Nivel = 1,
			Por = { Costo = -0.05 },
		},
		{
			Id = "SangreEspesa",
			Nombre = "Sangre espesa",
			Habilidad = "DesgarroProfundo",
			Nivel = 2,
			Por = { Danio = 0.04 },
		},
		{ Id = "CadenaLarga", Nombre = "Cadena larga", Habilidad = "ChispaCadena", Nivel = 2, Por = { Danio = 0.04 } },
		{ Id = "VigorAmplio", Nombre = "Vigor amplio", Habilidad = "PulsoVigor", Nivel = 2, Por = { Radio = 0.05 } },
		{
			Id = "MaldicionHonda",
			Nombre = "Maldición honda",
			Habilidad = "ToqueFragilidad",
			Nivel = 3,
			Por = { Rango = 0.06 },
		},
		{ Id = "NexoEconomico", Nombre = "Nexo económico", Habilidad = "*", Nivel = 3, Por = { Costo = -0.06 } },
	} :: { Talento },
	-- Bardo y Bufón (12/12, hito A): solo Categoría I y potencia/alcance/costo.
	-- Ninguno de recarga toca Cat II–IV (recarga exacta) ni la duración de
	-- los buffs (120 s, regla fija). Ninguno sube los porcentajes de los
	-- Cantos/Bailes: los topes del agregado no dependen de talentos.
	BardoBufon = {
		{
			Id = "AfinacionFina",
			Nombre = "Afinación fina",
			Habilidad = "AcordeAsalto",
			Nivel = 1,
			Por = { Danio = 0.03 },
		},
		{
			Id = "ManosAgiles",
			Nombre = "Manos ágiles",
			Habilidad = "MalabarismoOfensivo",
			Nivel = 1,
			Por = { Danio = 0.03 },
		},
		{
			Id = "VozQueLlega",
			Nombre = "Voz que llega",
			Habilidad = "BurlaDesconcertante",
			Nivel = 1,
			Por = { Rango = 0.05 },
		},
		{
			Id = "PieLigero",
			Nombre = "Pie ligero",
			Habilidad = "ZancadillaGrotesca",
			Nivel = 1,
			Por = { Rango = 0.05 },
		},
		{
			Id = "EstrofaBarata",
			Nombre = "Estrofa barata",
			Habilidad = "BaladaBastionArcano",
			Nivel = 2,
			Por = { Costo = -0.05 },
		},
		{ Id = "PasoBarato", Nombre = "Paso barato", Habilidad = "DanzaFilo", Nivel = 2, Por = { Costo = -0.05 } },
		{
			Id = "OndaAmplia",
			Nombre = "Onda amplia",
			Habilidad = "OndasChoqueSonicas",
			Nivel = 2,
			Por = { Danio = 0.04 },
		},
		{
			Id = "EstocadaFina",
			Nombre = "Estocada fina",
			Habilidad = "CorteArmonico",
			Nivel = 3,
			Por = { Danio = 0.04 },
		},
		{ Id = "RepertorioAmplio", Nombre = "Repertorio amplio", Habilidad = "*", Nivel = 3, Por = { Costo = -0.06 } },
	} :: { Talento },
	-- Paladín (13/12): solo costo y alcance (los modificadores que el motor
	-- aplica a toda habilidad). Ninguno toca recargas ni potencia escudos,
	-- redirecciones o Fe.
	Paladin = {
		{
			Id = "GuardiaFirme",
			Nombre = "Guardia firme",
			Habilidad = "PALADIN_001",
			Nivel = 1,
			Por = { Costo = -0.05 },
		},
		{ Id = "FeSencilla", Nombre = "Fe sencilla", Habilidad = "PALADIN_002", Nivel = 1, Por = { Costo = -0.05 } },
		{ Id = "PasoLargo", Nombre = "Paso largo", Habilidad = "PALADIN_003", Nivel = 1, Por = { Rango = 0.05 } },
		{ Id = "ManoAbierta", Nombre = "Mano abierta", Habilidad = "PALADIN_005", Nivel = 1, Por = { Rango = 0.05 } },
		{ Id = "VozFirme", Nombre = "Voz firme", Habilidad = "PALADIN_008", Nivel = 2, Por = { Rango = 0.05 } },
		{ Id = "LuzLimpia", Nombre = "Luz limpia", Habilidad = "PALADIN_007", Nivel = 2, Por = { Costo = -0.05 } },
		{
			Id = "VinculoLargo",
			Nombre = "Vínculo largo",
			Habilidad = "PALADIN_011",
			Nivel = 2,
			Por = { Rango = 0.05 },
		},
		{ Id = "DevocionHumilde", Nombre = "Devoción humilde", Habilidad = "*", Nivel = 3, Por = { Costo = -0.06 } },
	} :: { Talento },
	-- Geómetra (20/12): solo costo y alcance. Ninguno toca recargas, límites de
	-- nodos o figuras, ni la potencia de las técnicas geométricas.
	Geometra = {
		{ Id = "AnclaLigera", Nombre = "Ancla ligera", Habilidad = "GEOMETER_001", Nivel = 1, Por = { Costo = -0.05 } },
		{ Id = "VectorLargo", Nombre = "Vector largo", Habilidad = "GEOMETER_002", Nivel = 1, Por = { Rango = 0.05 } },
		{ Id = "PasoExacto", Nombre = "Paso exacto", Habilidad = "GEOMETER_003", Nivel = 1, Por = { Costo = -0.05 } },
		{ Id = "UnionFina", Nombre = "Unión fina", Habilidad = "GEOMETER_004", Nivel = 1, Por = { Costo = -0.05 } },
		{ Id = "FiloCurvo", Nombre = "Filo curvo", Habilidad = "GEOMETER_005", Nivel = 2, Por = { Costo = -0.05 } },
		{
			Id = "EmpujeMedido",
			Nombre = "Empuje medido",
			Habilidad = "GEOMETER_007",
			Nivel = 2,
			Por = { Rango = 0.05 },
		},
		{
			Id = "LecturaRapida",
			Nombre = "Lectura rápida",
			Habilidad = "GEOMETER_008",
			Nivel = 2,
			Por = { Costo = -0.05 },
		},
		{ Id = "AxiomaSobrio", Nombre = "Axioma sobrio", Habilidad = "*", Nivel = 3, Por = { Costo = -0.06 } },
	} :: { Talento },
	-- Arcanista (22/12): solo costo y alcance de habilidades concretas. Ningún
	-- talento toca la Transferencia de Maná (ARC_001): su costo lo fija la
	-- regla firme del 120 % / 80 % y no pasa por CostoMana.
	Arcanista = {
		{ Id = "ChispaAfin", Nombre = "Chispa afín", Habilidad = "ARC_002", Nivel = 1, Por = { Costo = -0.05 } },
		{ Id = "ManoSerena", Nombre = "Mano serena", Habilidad = "ARC_003", Nivel = 1, Por = { Costo = -0.05 } },
		{ Id = "PulsoLargo", Nombre = "Pulso largo", Habilidad = "ARC_004", Nivel = 1, Por = { Rango = 0.05 } },
		{ Id = "BrumaLejana", Nombre = "Bruma lejana", Habilidad = "ARC_005", Nivel = 1, Por = { Rango = 0.05 } },
		{ Id = "GrilleteFino", Nombre = "Grillete fino", Habilidad = "ARC_006", Nivel = 2, Por = { Costo = -0.05 } },
		{ Id = "CorteLimpio", Nombre = "Corte limpio", Habilidad = "ARC_007", Nivel = 2, Por = { Costo = -0.05 } },
		{ Id = "LanzaSobria", Nombre = "Lanza sobria", Habilidad = "ARC_009", Nivel = 2, Por = { Costo = -0.05 } },
		{ Id = "VeloSereno", Nombre = "Velo sereno", Habilidad = "ARC_012", Nivel = 3, Por = { Costo = -0.06 } },
	} :: { Talento },
	-- Chamán (22/12): costo y alcance de maldiciones de Cat I. Ningún talento
	-- toca recargas (las de Cat II–IV son exactas), tótems ni el Legado.
	Chaman = {
		{
			Id = "SusurroFragil",
			Nombre = "Susurro frágil",
			Habilidad = "CHAMAN_002",
			Nivel = 1,
			Por = { Costo = -0.05 },
		},
		{ Id = "PulsoTorpe", Nombre = "Pulso torpe", Habilidad = "CHAMAN_003", Nivel = 1, Por = { Costo = -0.05 } },
		{ Id = "HexLejano", Nombre = "Hex lejano", Habilidad = "CHAMAN_005", Nivel = 1, Por = { Rango = 0.05 } },
		{ Id = "MalaSombra", Nombre = "Mala sombra", Habilidad = "CHAMAN_006", Nivel = 1, Por = { Rango = 0.05 } },
		{ Id = "OndaSobria", Nombre = "Onda sobria", Habilidad = "CHAMAN_007", Nivel = 2, Por = { Costo = -0.05 } },
		{
			Id = "OjoEspiritu",
			Nombre = "Ojo del espíritu",
			Habilidad = "CHAMAN_008",
			Nivel = 2,
			Por = { Rango = 0.05 },
		},
		{ Id = "EslabonFino", Nombre = "Eslabón fino", Habilidad = "CHAMAN_010", Nivel = 2, Por = { Costo = -0.05 } },
		{
			Id = "RaizProfunda",
			Nombre = "Raíz profunda",
			Habilidad = "CHAMAN_011",
			Nivel = 3,
			Por = { Costo = -0.06 },
		},
	} :: { Talento },
	-- Mago Elemental (13/12): talentos sobre las básicas (Cat I) de cada
	-- elemento; ninguno toca recargas (las de Cat II–IV son exactas). Solo
	-- valen para el elemento que se use: un talento de Fuego no autoriza nada.
	MagoElemental = {
		{ Id = "BrasaViva", Nombre = "Brasa viva", Habilidad = "FIRE_001", Nivel = 1, Por = { Danio = 0.03 } },
		{ Id = "FiloDelViento", Nombre = "Filo del viento", Habilidad = "AIR_001", Nivel = 1, Por = { Rango = 0.05 } },
		{ Id = "PiedraPesada", Nombre = "Piedra pesada", Habilidad = "EARTH_001", Nivel = 1, Por = { Danio = 0.03 } },
		{ Id = "ChorroFino", Nombre = "Chorro fino", Habilidad = "WATER_001", Nivel = 1, Por = { Rango = 0.05 } },
		{
			Id = "ChispaCargada",
			Nombre = "Chispa cargada",
			Habilidad = "LIGHTNING_001",
			Nivel = 2,
			Por = { Danio = 0.04 },
		},
		{ Id = "BroteGeneroso", Nombre = "Brote generoso", Habilidad = "LIFE_001", Nivel = 2, Por = { Danio = 0.04 } },
		{ Id = "AgujaFria", Nombre = "Aguja fría", Habilidad = "DEATH_003", Nivel = 2, Por = { Danio = 0.04 } },
		{ Id = "DardoLigero", Nombre = "Dardo ligero", Habilidad = "POISON_001", Nivel = 3, Por = { Costo = -0.05 } },
		{ Id = "PeregrinoSabio", Nombre = "Peregrino sabio", Habilidad = "*", Nivel = 3, Por = { Costo = -0.06 } },
	} :: { Talento },
	-- Reapuntados el 08/12 (Arquero, hito B): las 30 del documento maestro
	-- reemplazaron a las cuatro de antes (docs/arquero.md, sección 4). Mismos
	-- ids, así nadie pierde puntos. Ningún talento de recarga toca Cat II–IV
	-- (y su recarga es exacta de todos modos); Cuerda tensa pasó de Disparo
	-- a Disparo Preciso porque Disparo Rápido ya está en el piso de 2 s.
	Arquero = {
		{
			Id = "CuerdaTensa",
			Nombre = "Cuerda tensa",
			Habilidad = "DisparoPreciso",
			Nivel = 1,
			Por = { Recarga = -0.04 },
		},
		{ Id = "OjoFirme", Nombre = "Ojo firme", Habilidad = "DisparoPreciso", Nivel = 1, Por = { Danio = 0.03 } },
		{
			Id = "PonzonaEspesa",
			Nombre = "Ponzoña espesa",
			Habilidad = "FlechaVenenoPersistente",
			Nivel = 1,
			Por = { Danio = 0.03 },
		},
		{ Id = "ArcoAlto", Nombre = "Arco alto", Habilidad = "LluviaFlechas", Nivel = 1, Por = { Rango = 0.05 } },
		{ Id = "TiroLargo", Nombre = "Tiro largo", Habilidad = "DisparoRapido", Nivel = 2, Por = { Rango = 0.06 } },
		{
			Id = "PunteriaFria",
			Nombre = "Puntería fría",
			Habilidad = "DisparoPreciso",
			Nivel = 2,
			Por = { Danio = 0.04, Recarga = -0.03 },
		},
		{
			Id = "VenenoPersistente",
			Nombre = "Veneno persistente",
			Habilidad = "FlechaVenenoPersistente",
			Nivel = 2,
			Por = { Danio = 0.04 },
		},
		{
			Id = "LluviaCerrada",
			Nombre = "Lluvia cerrada",
			Habilidad = "LluviaFlechas",
			Nivel = 3,
			Por = { Radio = 0.06, Danio = 0.03 },
		},
		{ Id = "AljabaLigera", Nombre = "Aljaba ligera", Habilidad = "*", Nivel = 3, Por = { Costo = -0.06 } },
	} :: { Talento },
	-- Reapuntados el 07/12, cuando las 30 habilidades del documento maestro
	-- reemplazaron a las cuatro de antes (ver docs/asesino.md, sección 4). El
	-- progreso se guarda por id de talento, así que ningún jugador pierde
	-- puntos. Reglas: ningún talento de recarga apunta a Cat II–IV (cooldown
	-- exacto del documento) y los de Cat I quedan en 2 s o más con el árbol
	-- lleno; una prueba lo verifica. Sombra larga es el único que cambia de
	-- efecto: su sucesora, Vanish, tiene recarga exacta, así que pasó de
	-- recarga a costo.
	Asesino = {
		{ Id = "HojaFina", Nombre = "Hoja fina", Habilidad = "EstocadaRapida", Nivel = 1, Por = { Danio = 0.03 } },
		{ Id = "DosisJusta", Nombre = "Dosis justa", Habilidad = "CorteVenenoso", Nivel = 1, Por = { Costo = -0.05 } },
		{
			Id = "PasoSilencioso",
			Nombre = "Paso silencioso",
			Habilidad = "PasoSombra",
			Nivel = 1,
			Por = { Recarga = -0.04 },
		},
		{
			Id = "GolpeDeGracia",
			Nombre = "Golpe de gracia",
			Habilidad = "GolpePuntosVitales",
			Nivel = 1,
			Por = { Danio = 0.03 },
		},
		{
			Id = "EntreCostillas",
			Nombre = "Entre costillas",
			Habilidad = "EstocadaRapida",
			Nivel = 2,
			Por = { Danio = 0.04, Recarga = -0.03 },
		},
		{ Id = "VenenoLento", Nombre = "Veneno lento", Habilidad = "CorteVenenoso", Nivel = 2, Por = { Danio = 0.04 } },
		{ Id = "SombraLarga", Nombre = "Sombra larga", Habilidad = "Vanish", Nivel = 2, Por = { Costo = -0.05 } },
		{
			Id = "SentenciaFirme",
			Nombre = "Sentencia firme",
			Habilidad = "EjecucionSombria",
			Nivel = 3,
			Por = { Danio = 0.05 },
		},
		{ Id = "ManosLimpias", Nombre = "Manos limpias", Habilidad = "*", Nivel = 3, Por = { Costo = -0.06 } },
	} :: { Talento },
	Healer = {
		{
			Id = "CastigoRapido",
			Nombre = "Castigo rápido",
			Habilidad = "Castigo",
			Nivel = 1,
			Por = { Recarga = -0.04 },
		},
		{ Id = "ManosCalidas", Nombre = "Manos cálidas", Habilidad = "Sanar", Nivel = 1, Por = { Danio = 0.03 } },
		{
			Id = "RenovacionLarga",
			Nombre = "Renovación larga",
			Habilidad = "Renovar",
			Nivel = 1,
			Por = { Costo = -0.05 },
		},
		{
			Id = "PlegariaAmplia",
			Nombre = "Plegaria amplia",
			Habilidad = "Plegaria",
			Nivel = 1,
			Por = { Radio = 0.05 },
		},
		{ Id = "FeFirme", Nombre = "Fe firme", Habilidad = "Castigo", Nivel = 2, Por = { Danio = 0.04 } },
		{
			Id = "CuidadoAtento",
			Nombre = "Cuidado atento",
			Habilidad = "Sanar",
			Nivel = 2,
			Por = { Danio = 0.04, Costo = -0.05 },
		},
		{ Id = "AlientoLargo", Nombre = "Aliento largo", Habilidad = "Renovar", Nivel = 2, Por = { Recarga = -0.05 } },
		{
			Id = "CoroDeVoces",
			Nombre = "Coro de voces",
			Habilidad = "Plegaria",
			Nivel = 3,
			Por = { Radio = 0.06, Danio = 0.03 },
		},
		{ Id = "VotoDeAhorro", Nombre = "Voto de ahorro", Habilidad = "*", Nivel = 3, Por = { Costo = -0.06 } },
	} :: { Talento },
	Druida = {
		{ Id = "EspinasDuras", Nombre = "Espinas duras", Habilidad = "Espinas", Nivel = 1, Por = { Danio = 0.03 } },
		{ Id = "SaviaLenta", Nombre = "Savia lenta", Habilidad = "Rejuvenecer", Nivel = 1, Por = { Costo = -0.05 } },
		{
			Id = "RaicesProfundas",
			Nombre = "Raíces profundas",
			Habilidad = "Raices",
			Nivel = 1,
			Por = { Recarga = -0.04 },
		},
		{ Id = "FlorTemprana", Nombre = "Flor temprana", Habilidad = "Florecer", Nivel = 1, Por = { Radio = 0.05 } },
		{
			Id = "ZarzaCerrada",
			Nombre = "Zarza cerrada",
			Habilidad = "Espinas",
			Nivel = 2,
			Por = { Danio = 0.04, Radio = 0.04 },
		},
		{
			Id = "SaviaAbundante",
			Nombre = "Savia abundante",
			Habilidad = "Rejuvenecer",
			Nivel = 2,
			Por = { Danio = 0.04 },
		},
		{ Id = "CepoDeRaices", Nombre = "Cepo de raíces", Habilidad = "Raices", Nivel = 2, Por = { Rango = 0.06 } },
		{
			Id = "ClaroEnFlor",
			Nombre = "Claro en flor",
			Habilidad = "Florecer",
			Nivel = 3,
			Por = { Radio = 0.06, Danio = 0.03 },
		},
		{ Id = "CicloNatural", Nombre = "Ciclo natural", Habilidad = "*", Nivel = 3, Por = { Costo = -0.06 } },
	} :: { Talento },
	-- Profeta (25/12, antes Buffer): mismos ids de talento, apuntando a
	-- PROFETA_001/009/010/011.
	Profeta = {
		{ Id = "RunaAfilada", Nombre = "Runa afilada", Habilidad = "PROFETA_001", Nivel = 1, Por = { Danio = 0.03 } },
		{ Id = "AuraAmplia", Nombre = "Aura amplia", Habilidad = "PROFETA_009", Nivel = 1, Por = { Radio = 0.05 } },
		{
			Id = "EscudoRunico",
			Nombre = "Escudo rúnico",
			Habilidad = "PROFETA_010",
			Nivel = 1,
			Por = { Radio = 0.05 },
		},
		{
			Id = "PalabrasJustas",
			Nombre = "Palabras justas",
			Habilidad = "PROFETA_011",
			Nivel = 1,
			Por = { Recarga = -0.04 },
		},
		{
			Id = "GrabadoProfundo",
			Nombre = "Grabado profundo",
			Habilidad = "PROFETA_001",
			Nivel = 2,
			Por = { Danio = 0.04, Recarga = -0.03 },
		},
		{
			Id = "FuerzaSostenida",
			Nombre = "Fuerza sostenida",
			Habilidad = "PROFETA_009",
			Nivel = 2,
			Por = { Costo = -0.06 },
		},
		{
			Id = "ProteccionSostenida",
			Nombre = "Protección sostenida",
			Habilidad = "PROFETA_010",
			Nivel = 2,
			Por = { Costo = -0.06 },
		},
		{
			Id = "ArengaLarga",
			Nombre = "Arenga larga",
			Habilidad = "PROFETA_011",
			Nivel = 3,
			Por = { Radio = 0.06, Recarga = -0.04 },
		},
		{ Id = "TintaDuradera", Nombre = "Tinta duradera", Habilidad = "*", Nivel = 3, Por = { Costo = -0.06 } },
	} :: { Talento },
	Chatarrero = {
		{ Id = "ChatarraAfilada", Nombre = "Chatarra afilada", Habilidad = "*", Nivel = 1, Por = { Danio = 0.02 } },
		{
			Id = "ResortesEngrasados",
			Nombre = "Resortes engrasados",
			Habilidad = "*",
			Nivel = 1,
			Por = { Recarga = -0.03 },
		},
		{ Id = "TuercasDeSobra", Nombre = "Tuercas de sobra", Habilidad = "*", Nivel = 1, Por = { Costo = -0.04 } },
		{ Id = "BrazoExtensible", Nombre = "Brazo extensible", Habilidad = "*", Nivel = 1, Por = { Rango = 0.04 } },
		{ Id = "CargaDoble", Nombre = "Carga doble", Habilidad = "*", Nivel = 2, Por = { Danio = 0.03 } },
		{ Id = "MecanismoLimpio", Nombre = "Mecanismo limpio", Habilidad = "*", Nivel = 2, Por = { Recarga = -0.04 } },
		{ Id = "PolvoraMedida", Nombre = "Pólvora medida", Habilidad = "*", Nivel = 2, Por = { Radio = 0.05 } },
		{
			Id = "TallerPortatil",
			Nombre = "Taller portátil",
			Habilidad = "*",
			Nivel = 3,
			Por = { Costo = -0.05, Recarga = -0.03 },
		},
		{
			Id = "IngenioFinal",
			Nombre = "Ingenio final",
			Habilidad = "*",
			Nivel = 3,
			Por = { Danio = 0.04, Radio = 0.04 },
		},
	} :: { Talento },
} :: { [string]: { Talento } }

------------------------------------------------------------------------
-- Reglas puras
------------------------------------------------------------------------

-- Puntos que tiene en total un personaje de ese nivel.
function Config.PuntosTotales(nivel: number): number
	if typeof(nivel) ~= "number" or nivel < Config.NivelInicial then
		return 0
	end
	local tope = math.min(math.floor(nivel), GameConfig.Progresion.NivelMaximo)
	return tope - Config.NivelInicial + 1
end

-- El talento, si existe en el árbol de esa clase.
function Config.Buscar(clase: string, id: unknown): Talento?
	local arbol = Config.Arbol[clase]
	if not arbol or typeof(id) ~= "string" then
		return nil
	end
	for _, talento in arbol do
		if talento.Id == id then
			return talento
		end
	end
	return nil
end

-- Cuánto cuesta el próximo rango de ese talento.
function Config.CostoRango(talento: Talento): number
	return Config.CostoPorNivel[talento.Nivel] or 1
end

-- Puntos ya gastados, según lo que tenga puesto.
function Config.Gastados(clase: string, puestos: { [string]: number }): number
	local total = 0
	for id, rangos in puestos do
		local talento = Config.Buscar(clase, id)
		if talento and typeof(rangos) == "number" then
			local tope = math.clamp(math.floor(rangos), 0, Config.MaximoPorTalento)
			total += tope * Config.CostoRango(talento)
		end
	end
	return total
end

function Config.Disponibles(clase: string, nivel: number, puestos: { [string]: number }): number
	return math.max(0, Config.PuntosTotales(nivel) - Config.Gastados(clase, puestos))
end

-- Motivo por el que no puede subir ese talento (nil = puede). Devolver el
-- motivo, y no un booleano, es lo que permite decirle al jugador qué le falta.
function Config.MotivoNoSubir(clase: string, nivel: number, puestos: { [string]: number }, id: unknown): string?
	local talento = Config.Buscar(clase, id)
	if not talento then
		return "Ese talento no es de tu clase."
	end
	local rangos = puestos[talento.Id]
	local actual = if typeof(rangos) == "number" then math.floor(rangos) else 0
	if actual >= Config.MaximoPorTalento then
		return "Ese talento ya está al máximo."
	end
	local gastados = Config.Gastados(clase, puestos)
	local requisito = Config.RequisitoPorNivel[talento.Nivel] or 0
	if gastados < requisito then
		return `Hace falta gastar {requisito} puntos en el árbol para abrir esa parte.`
	end
	local costo = Config.CostoRango(talento)
	if Config.PuntosTotales(nivel) - gastados < costo then
		if Config.PuntosTotales(nivel) == 0 then
			return `Los talentos se abren en el nivel {Config.NivelInicial}.`
		end
		return `Te faltan puntos: ese rango cuesta {costo}.`
	end
	return nil
end

-- Multiplicadores de una habilidad, con lo que el jugador tiene puesto. Son los
-- que CombatManager aplica tal cual, así que la ventana puede mostrar
-- exactamente lo mismo.
function Config.Modificadores(clase: string, puestos: { [string]: number }, habilidadId: string): Modificadores
	local m: Modificadores = { Recarga = 1, Costo = 1, Danio = 1, Rango = 1, Radio = 1 }
	local arbol = Config.Arbol[clase]
	if not arbol then
		return m
	end
	for _, talento in arbol do
		if talento.Habilidad ~= "*" and talento.Habilidad ~= habilidadId then
			continue
		end
		local rangos = puestos[talento.Id]
		if typeof(rangos) ~= "number" then
			continue
		end
		local puntos = math.clamp(math.floor(rangos), 0, Config.MaximoPorTalento)
		if puntos <= 0 then
			continue
		end
		local libre: { [string]: number } = m :: any
		for clave, porPunto in talento.Por do
			libre[clave] = (libre[clave] or 1) + porPunto * puntos
		end
	end
	-- Nada puede quedar en cero o negativo: una recarga de 0 sería una
	-- habilidad sin límite, y un alcance de 0 la volvería inusable.
	m.Recarga = math.max(0.25, m.Recarga)
	m.Costo = math.max(0.25, m.Costo)
	m.Danio = math.max(0.25, m.Danio)
	m.Rango = math.max(0.25, m.Rango)
	m.Radio = math.max(0.25, m.Radio)
	return m
end

-- Lo que cuesta el próximo reseteo, en oro (0 = gratis).
function Config.CostoReset(resetsPrevios: number): number
	local previos = math.max(0, math.floor(resetsPrevios))
	if previos < Config.ResetGratis then
		return 0
	end
	local pagados = previos - Config.ResetGratis
	local costo = Config.ResetBase * Config.ResetFactor ^ pagados
	return math.min(math.floor(costo), Config.ResetTope)
end

function Config.TextoReset(resetsPrevios: number): string
	local costo = Config.CostoReset(resetsPrevios)
	return if costo <= 0 then "gratis" else `{costo} de oro`
end

-- Texto de un talento, armado del mismo lugar del que sale el efecto: así no
-- puede decir una cosa y hacer otra.
local NOMBRES: { [string]: string } = {
	Recarga = "de recarga",
	Costo = "de costo",
	Danio = "de potencia", -- vale igual para el daño y para la cura
	Rango = "de alcance",
	Radio = "de radio",
}

function Config.TextoTalento(talento: Talento, puntos: number?): string
	local rangos = math.clamp(math.floor(puntos or 1), 1, Config.MaximoPorTalento)
	local partes: { string } = {}
	local claves: { string } = {}
	for clave in talento.Por do
		table.insert(claves, clave)
	end
	table.sort(claves)
	for _, clave in claves do
		local total = talento.Por[clave] * rangos
		local signo = if total >= 0 then "+" else "−"
		table.insert(partes, `{signo}{math.floor(math.abs(total) * 100 + 0.5)}% {NOMBRES[clave] or clave}`)
	end
	return table.concat(partes, ", ")
end

return Config
