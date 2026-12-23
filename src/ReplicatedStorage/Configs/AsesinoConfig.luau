--!strict
-- AsesinoConfig: las 30 habilidades del Asesino y su balance.
--
-- Fuente: RAIDBLOX_PROMPT_MAESTRO_ASESINO.md. Se conservan el orden, los
-- nombres completos, las calidades, las categorías, las recargas y las
-- duraciones del documento. Los costos de maná no estaban fijados: los de acá
-- son **iniciales** y se ajustan en `Balance` sin tocar código.
--
-- Mismo formato que ChatarreroConfig, la otra clase de 30: cuatro barras de
-- cuatro botones, y el jugador equipa cuatro habilidades de cada categoría.
--
-- Qué hace cada una, con qué pieza del motor y en qué estado está:
-- docs/asesino.md. Las que todavía no tienen su mecánica escrita llevan
-- `Deshabilitada`: el servidor las rechaza con ese motivo antes de cobrar,
-- en vez de dejarlas lanzar sin hacer nada.

local HabilidadTipos = require(script.Parent.HabilidadTipos)

type Habilidad = HabilidadTipos.Habilidad

-- Los únicos tipos de arma con los que el Asesino pelea. Ver ItemCatalog.TipoArma.
local DAGAS = { "Daga", "DagaDoble" }

------------------------------------------------------------------------
-- Balance: todo número que no fija el documento vive acá
------------------------------------------------------------------------

local Balance = {
	-- Sigilo básico (acción de clase, no habilidad del catálogo). Ver
	-- docs/asesino.md, sección 5.
	Sigilo = {
		DuracionMaxima = 60, -- s: nada de sigilo permanente por descuido
		FactorVelocidad = 0.7, -- camina al 70 %
		EsperaReentrada = 8, -- s después de salir antes de poder volver a entrar
		RompeAlRecibirDanio = true,
		MultiplicadorApertura = 1.5, -- el primer golpe desde el sigilo
	},
	-- La percepción de la IA frente a un oculto no está acá: vale para la
	-- invisibilidad de cualquier clase, así que vive en ClassConfig.DeteccionSigilo.
	-- Backstab: producto punto en el plano horizontal entre el frente del
	-- objetivo y la dirección hacia el atacante. Menor que esto = detrás.
	UmbralEspalda = -0.5,
	Combos = {
		Maximo = 5,
		Expiracion = 10, -- s sin generar
	},
	-- Vanish frente a jefes: no les borra la amenaza, se la baja a esta fracción.
	VanishAmenazaJefe = 0.5,
	PosturaEvasiva = {
		Agotamiento = 6, -- s tras terminar sin poder volver a ganarla (ver docs/asesino.md §6)
	},
	PasoSombra = {
		Distancia = 6, -- studs detrás del objetivo, como dice el documento
	},
	Cadena = {
		Objetivos = 3,
		Alcance = 20, -- studs entre un salto y el siguiente
		-- Cada golpe de la cadena.
		Danio = { Base = 18, Factor = 1.1 },
		-- Pausa entre saltos (s): se ve el recorrido, y en cada salto se vuelve
		-- a validar todo (vivo, al alcance, sin paredes ni puertas cerradas).
		Pausa = 0.15,
	},
	Sifon = {
		Duracion = 6,
		-- Del daño REAL de los ataques básicos (habilidades con `AtaqueBasico`:
		-- la Estocada Rápida). No cuentan golpes fallados, absorbidos, venenos
		-- periódicos ni daño devuelto por un parry.
		Fraccion = 0.5,
	},
	Danza = {
		Duracion = 25,
		-- «Velocidad de ataque x2»: los ATAQUES (Cat I con daño) recargan y
		-- bloquean la mitad, con el piso ClassConfig.GCDMinimo. El daño de cada
		-- golpe no se duplica y el resto de las recargas no cambia.
		FactorAtaque = 0.5,
	},
	Eclipse = {
		-- Fracción de la vida MÁXIMA del objetivo, por categoría (PvE, PvP,
		-- jefe, Raid Boss). Respeta escudos, reducciones, invulnerabilidad de
		-- encuentros y prevención de muerte: no es una ejecución.
		Fracciones = {
			Comun = 0.25,
			Elite = 0.1,
			Jefe = 0.04,
			RaidBoss = 0.02,
			Jugador = 0.2,
		},
	},
	Festin = {
		Factor = 1.5, -- del daño que le faltaba hacer a cada veneno
		RadioSinMazmorra = 40, -- "la sala" fuera de una mazmorra
		-- De quién son los venenos que detona: "Propios" (solo los de quien la
		-- lanza) o "Grupo" (también los de su grupo, GrupoManager).
		Politica = "Propios",
	},
	Silencio = {
		Radio = 30, -- «área enorme», configurable
		Duracion = 12,
	},
	Legado = {
		Proteccion = 30, -- s que dura la protección después de lanzarla
		VidaRecuperada = 0.5,
		Invisibilidad = 4,
	},
	Desbloqueo = {
		Radio = 10, -- studs hasta la cerradura
	},
	Desarme = {
		Radio = 15, -- el documento propone 15
		VentanaDesarme = 30, -- s para desarmar lo que se detectó
		DistanciaDesarme = 8,
	},
	SombraPersistente = {
		Duracion = 5,
		Radio = 25, -- studs en los que atrae a los monstruos
		Vida = 0.3, -- fracción de la vida máxima del Asesino
		Maximo = 1, -- señuelos vivos por Asesino
		-- Los Raid Bosses con TrueSight no se dejan engañar por la ilusión.
		IgnoranTrueSight = true,
	},
	Zonas = {
		PozoRadio = 8,
		PozoDuracion = 8,
		PozoDefensa = -30, -- %
		-- Cada cuánto se renueva el debilitamiento de los que están adentro. Al
		-- salir, lo pierden a lo sumo este tiempo (más un margen) después.
		PozoIntervalo = 0.5,
		CampoRadio = 14,
		CampoDuracion = 10,
		CampoIntervalo = 1,
		-- Cortes de cada pulso, y la ceguera que se renueva mientras siga adentro.
		CampoDanio = { Base = 10, Factor = 0.45 },
		CampoCeguera = 1.25,
	},
}

------------------------------------------------------------------------
-- El catálogo
------------------------------------------------------------------------

local Habilidades: { Habilidad } = {
	--------------------------------------------------------------------
	-- Categoría I — Golpes rápidos y movilidad (2–3 s)
	--------------------------------------------------------------------
	{
		Numero = 1,
		Id = "EstocadaRapida",
		Nombre = "Estocada Rápida",
		Calidad = "Comun",
		Categoria = 1,
		Descripcion = "Ataque veloz con daga que genera un punto de combo (dos si es por la espalda).",
		CostoMana = 0,
		Cooldown = 2.5,
		Rango = 6,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		RequiereArma = DAGAS,
		GeneraCombo = 1,
		ComboEspalda = 1,
		Efectos = { { Tipo = "Danio", Escuela = "Fisico", Base = 12, Escala = "Ataque", Factor = 1.0 } },
		AtaqueBasico = true, -- sucesora del ataque básico (Puñalada): alimenta el Sifón
	},
	{
		Numero = 2,
		Id = "GolpeBajo",
		Nombre = "Golpe Bajo (Slow)",
		Calidad = "Comun",
		Categoria = 1,
		Descripcion = "Golpea las piernas: el enemigo camina un 35 % más lento durante 3 s.",
		CostoMana = 8,
		Cooldown = 3,
		Rango = 6,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		RequiereArma = DAGAS,
		Efectos = {
			{ Tipo = "Danio", Escuela = "Fisico", Base = 8, Escala = "Ataque", Factor = 0.6 },
			{ Tipo = "Ralentizar", Porcentaje = 35, Duracion = 3 },
		},
	},
	{
		Numero = 3,
		Id = "PasoSombra",
		Nombre = "Paso Sombra (Micro-Teleport)",
		Calidad = "Inusual",
		Categoria = 1,
		Descripcion = "Aparecés 6 studs detrás del objetivo. No rompe el sigilo.",
		CostoMana = 12,
		Cooldown = 3,
		Rango = 25,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		RompeSigilo = false,
		Efectos = {},
		Especial = "PasoSombra",
	},
	{
		Numero = 4,
		Id = "CorteVenenoso",
		Nombre = "Corte Venenoso (DoT)",
		Calidad = "Inusual",
		Categoria = 1,
		Descripcion = "Corte que envenena durante 6 s. Se acumula hasta 3 dosis.",
		CostoMana = 10,
		Cooldown = 3,
		Rango = 6,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		RequiereArma = DAGAS,
		Efectos = {
			{ Tipo = "Danio", Escuela = "Fisico", Base = 8, Escala = "Ataque", Factor = 0.5 },
			{
				Tipo = "DanioTiempo",
				Escuela = "Fisico",
				Base = 5,
				Escala = "Ataque",
				Factor = 0.3,
				Duracion = 6,
				Intervalo = 1,
				Veneno = "Toxina",
				Disipacion = { Nivel = 1, Disipable = true },
				MaxStacks = 3,
			},
		},
	},
	{
		Numero = 5,
		Id = "PosturaEvasiva",
		Nombre = "Postura Evasiva",
		Calidad = "Comun",
		Categoria = 1,
		Descripcion = "+20 puntos de esquiva física durante 4 s. Después, 6 s sin poder volver a usarla.",
		CostoMana = 10,
		Cooldown = 3,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		Efectos = { { Tipo = "Bono", Stat = "Esquiva", Puntos = 20, Duracion = 4 } },
		Especial = "PosturaEvasiva",
	},
	{
		Numero = 6,
		Id = "ArrojadizaDaga",
		Nombre = "Arrojadiza de Daga",
		Calidad = "Comun",
		Categoria = 1,
		Descripcion = "Daga lanzada: poco daño, pero interrumpe un casteo.",
		CostoMana = 8,
		Cooldown = 3,
		Rango = 25,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		RequiereArma = DAGAS,
		Efectos = {
			{ Tipo = "Danio", Escuela = "Fisico", Base = 6, Escala = "Ataque", Factor = 0.4 },
			{ Tipo = "Interrumpir" },
		},
	},
	{
		Numero = 7,
		Id = "GolpePuntosVitales",
		Nombre = "Golpe en los Puntos Vitales",
		Calidad = "Inusual",
		Categoria = 1,
		Descripcion = "Finalizador: consume los puntos de combo. Crítico seguro, +40 % de daño por punto.",
		CostoMana = 15,
		Cooldown = 3,
		Rango = 6,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		RequiereArma = DAGAS,
		ConsumeCombo = { PorPunto = 0.4 },
		Efectos = { { Tipo = "Danio", Escuela = "Fisico", Base = 20, Escala = "Ataque", Factor = 1.2 } },
		Especial = "PuntosVitales",
	},
	{
		Numero = 8,
		Id = "ReflejoVeloz",
		Nombre = "Reflejo Veloz",
		Calidad = "Comun",
		Categoria = 1,
		Descripcion = "Te sacás de encima las ralentizaciones. No quita aturdimientos ni inmovilizaciones.",
		CostoMana = 6,
		Cooldown = 3,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Efectos = { { Tipo = "LimpiarRalentizaciones" } },
	},

	--------------------------------------------------------------------
	-- Categoría II — Venenos mayores, UNLOCK y UNTRAP (120 s)
	--------------------------------------------------------------------
	{
		Numero = 9,
		Id = "DesbloqueoMaestro",
		Nombre = "UNLOCK (Desbloqueo Maestro de Mazmorra)",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "Forzás una puerta o un cofre bloqueado con una ganzúa. Cobra al abrir, no al intentar.",
		CostoMana = 20,
		Cooldown = 120,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		CobroDiferido = true,
		Efectos = {},
		Especial = "Desbloqueo",
	},
	{
		Numero = 10,
		Id = "DesarmeTactico",
		Nombre = "UNTRAP (Desarme Táctico de Trampas)",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "Revelás las trampas a 15 studs y podés desarmarlas durante 30 s.",
		CostoMana = 20,
		Cooldown = 120,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Efectos = {},
		Especial = "Desarme",
	},
	{
		Numero = 11,
		Id = "ToxinaParalizante",
		Nombre = "Inyección de Toxina Paralizante",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "Paraliza 3 s a un enemigo menor. No funciona con jefes ni élites.",
		CostoMana = 20,
		Cooldown = 120,
		Rango = 6,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		RequiereArma = DAGAS,
		Efectos = {
			{ Tipo = "Danio", Escuela = "Fisico", Base = 5, Escala = "Ataque", Factor = 0.3 },
			{ Tipo = "Aturdir", Duracion = 3 },
		},
		Especial = "ToxinaParalizante",
	},
	{
		Numero = 12,
		Id = "CorteTendon",
		Nombre = "Corte de Tendón (Inmovilización)",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "Inmoviliza al objetivo durante 4 s. Los jefes son inmunes.",
		CostoMana = 18,
		Cooldown = 120,
		Rango = 6,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		RequiereArma = DAGAS,
		Efectos = {
			{ Tipo = "Danio", Escuela = "Fisico", Base = 8, Escala = "Ataque", Factor = 0.5 },
			{ Tipo = "Inmovilizar", Duracion = 4 },
		},
	},
	{
		Numero = 13,
		Id = "BombaHumoTactica",
		Nombre = "Bomba de Humo Táctica (Ceguera AoE)",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "Nube de 8 studs: los enemigos adentro quedan ciegos 4 s y sus golpes fallan.",
		CostoMana = 25,
		Cooldown = 120,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "AreaEnemigos",
		Centro = "Propio",
		Radio = 8,
		Efectos = { { Tipo = "Cegar", Duracion = 4 } },
	},
	{
		Numero = 14,
		Id = "DobleDagaGiratoria",
		Nombre = "Doble Daga Giratoria (AoE Menor)",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "Giro con las dos dagas contra todos los enemigos a 8 studs.",
		CostoMana = 20,
		Cooldown = 120,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "AreaEnemigos",
		Centro = "Propio",
		Radio = 8,
		RequiereArma = DAGAS,
		Efectos = { { Tipo = "Danio", Escuela = "Fisico", Base = 14, Escala = "Ataque", Factor = 0.8 } },
	},
	{
		Numero = 15,
		Id = "PozoAcidoCorrosivo",
		Nombre = "Pozo de Ácido Corrosivo",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "Zona tóxica de 8 studs durante 8 s: los enemigos adentro pierden 30 % de defensa.",
		CostoMana = 25,
		Cooldown = 120,
		Rango = 20,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		ObjetivoOpcional = true,
		Efectos = {},
		Especial = "PozoAcido",
	},
	{
		Numero = 16,
		Id = "InstintoAsesino",
		Nombre = "Instinto Asesino",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "+30 puntos de probabilidad de crítico durante 8 s.",
		CostoMana = 20,
		Cooldown = 120,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Efectos = { { Tipo = "Bono", Stat = "Critico", Puntos = 30, Duracion = 8 } },
	},

	--------------------------------------------------------------------
	-- Categoría III — Vanish y asesinatos pesados (600 s)
	--------------------------------------------------------------------
	{
		Numero = 17,
		Id = "Vanish",
		Nombre = "VANISH (Invisibilidad de Combate)",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "Te desvanecés 6 s en plena pelea: los monstruos comunes te pierden; los jefes, solo la mitad de su enojo.",
		CostoMana = 30,
		Cooldown = 600,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		-- En plena pelea: los comunes lo pierden, los jefes se quedan con la
		-- mitad de su amenaza, y nadie lo detecta durante los 6 s. Lo rompe
		-- atacar, no recibir daño (un veneno lo sacaría al primer tick).
		Efectos = {
			{
				Tipo = "Invisible",
				Duracion = 6,
				Modo = "Vanish",
				AmenazaJefe = Balance.VanishAmenazaJefe,
				Indetectable = true,
			},
		},
	},
	{
		Numero = 18,
		Id = "EjecucionSombria",
		Nombre = "Ejecución Sombría (Daño Crítico Masivo)",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "Golpe devastador. Por la espalda, el daño se triplica.",
		CostoMana = 35,
		Cooldown = 600,
		Rango = 6,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		RequiereArma = DAGAS,
		MultiplicadorEspalda = 3,
		Efectos = { { Tipo = "Danio", Escuela = "Fisico", Base = 40, Escala = "Ataque", Factor = 2.2 } },
	},
	{
		Numero = 19,
		Id = "TormentaCuchillasVenenosas",
		Nombre = "Tormenta de Cuchillas Venenosas",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "Ráfaga de dagas en un cono de 15 studs: daño y veneno a todos los alcanzados.",
		CostoMana = 35,
		Cooldown = 600,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "AreaEnemigos",
		Centro = "Propio",
		Radio = 15,
		Cono = 45,
		RequiereArma = DAGAS,
		Efectos = {
			{ Tipo = "Danio", Escuela = "Fisico", Base = 15, Escala = "Ataque", Factor = 0.9 },
			{
				Tipo = "DanioTiempo",
				Escuela = "Fisico",
				Base = 5,
				Escala = "Ataque",
				Factor = 0.3,
				Duracion = 6,
				Intervalo = 1,
				Veneno = "Cuchillas",
				MaxStacks = 1,
			},
		},
	},
	{
		Numero = 20,
		Id = "MantoSombras",
		Nombre = "Manto de Sombras (Inmunidad Parcial)",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "Recibís la mitad del daño físico y mágico durante 8 s.",
		CostoMana = 30,
		Cooldown = 600,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Efectos = { { Tipo = "Reduccion", Porcentaje = 50, Duracion = 8 } },
	},
	{
		Numero = 21,
		Id = "AsesinatoCadena",
		Nombre = "Asesinato en Cadena (Dash Letal)",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "Saltás entre hasta tres enemigos distintos y los golpeás a todos.",
		CostoMana = 40,
		Cooldown = 600,
		Rango = 20,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		RequiereArma = DAGAS,
		Efectos = {},
		Especial = "Cadena",
	},
	{
		Numero = 22,
		Id = "SifonVidaOscuro",
		Nombre = "Sifón de Vida Oscuro (Robo de Vida)",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "6 s: la mitad del daño que hacés con habilidades de Categoría I vuelve como vida.",
		CostoMana = 30,
		Cooldown = 600,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Efectos = {},
		Especial = "Sifon",
	},
	{
		Numero = 23,
		Id = "CriptoAnalisis",
		Nombre = "Cripto-Análisis (Desarme de Élite)",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "Abrís al instante un cofre o mecanismo complejo (épico o legendario).",
		CostoMana = 30,
		Cooldown = 600,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Efectos = {},
		Especial = "Cripto",
	},
	{
		Numero = 24,
		Id = "SombraPersistente",
		Nombre = "Sombra Persistente (Clon Distractor)",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "Un señuelo de 5 s atrae los ataques de los monstruos cercanos.",
		CostoMana = 30,
		Cooldown = 600,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Efectos = {},
		Especial = "SombraPersistente",
	},

	--------------------------------------------------------------------
	-- Categoría IV — Dominio supremo de las sombras (1200 s)
	--------------------------------------------------------------------
	{
		Numero = 25,
		Id = "DanzaSombrasSuprema",
		Nombre = "DANZA DE SOMBRAS SUPREMA (Transformación Letal)",
		Calidad = "Legendaria",
		Categoria = 4,
		Descripcion = "25 s: Categoría I al doble de velocidad, críticos garantizados e inmunidad al control.",
		CostoMana = 50,
		Cooldown = 1200,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Efectos = {},
		Especial = "Danza",
	},
	{
		Numero = 26,
		Id = "AsesinatoEclipse",
		Nombre = "ASESINATO ECLIPSE (El Fin del Objetivo)",
		Calidad = "Legendaria",
		Categoria = 4,
		Descripcion = "Golpe de sombras por una cuarta parte de la vida máxima del objetivo. Con tope en jefes y jugadores.",
		CostoMana = 50,
		Cooldown = 1200,
		Rango = 6,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		RequiereArma = DAGAS,
		Efectos = {},
		Especial = "Eclipse",
	},
	{
		Numero = 27,
		Id = "CampoEjecucionOculto",
		Nombre = "CAMPO DE EJECUCIÓN OCULTO",
		Calidad = "Legendaria",
		Categoria = 4,
		Descripcion = "Cúpula de oscuridad de 10 s: los enemigos adentro quedan ciegos y reciben cortes invisibles.",
		CostoMana = 50,
		Cooldown = 1200,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		Efectos = {},
		Especial = "Campo",
	},
	{
		Numero = 28,
		Id = "FestinMilVenenos",
		Nombre = "El Festín de los Mil Venenos",
		Calidad = "Legendaria",
		Categoria = 4,
		Descripcion = "Detona tus venenos activos en los enemigos de la sala: hacen de golpe lo que les faltaba, y más.",
		CostoMana = 45,
		Cooldown = 1200,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		Efectos = {},
		Especial = "Festin",
	},
	{
		Numero = 29,
		Id = "DominioSilencioAbsoluto",
		Nombre = "Dominio del Silencio Absoluto",
		Calidad = "Legendaria",
		Categoria = 4,
		Descripcion = "Silencia e interrumpe a todos los enemigos a 30 studs durante 12 s (la mitad en jefes).",
		CostoMana = 50,
		Cooldown = 1200,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "AreaEnemigos",
		Centro = "Propio",
		Radio = Balance.Silencio.Radio,
		MismaInstancia = true, -- no cruza de una mazmorra a otra
		Efectos = {
			{ Tipo = "Interrumpir" },
			{ Tipo = "Silenciar", Duracion = Balance.Silencio.Duracion, ReduccionJefes = true, Rendimientos = true },
		},
	},
	{
		Numero = 30,
		Id = "LegadoAsesino",
		Nombre = "El Legado del Asesino (Resurgimiento Umbrío)",
		Calidad = "Legendaria",
		Categoria = 4,
		Descripcion = "30 s de protección: un golpe letal no te mata, recuperás la mitad de la vida y desaparecés.",
		CostoMana = 40,
		Cooldown = 1200,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Efectos = {},
		Especial = "Legado",
	},
}

------------------------------------------------------------------------
-- Las que todavía no tienen su mecánica escrita
------------------------------------------------------------------------

-- Cada hito saca de acá las que implementa. Cuando esta tabla esté vacía, las
-- treinta tienen lógica real. Una prueba compara esta lista con el estado de
-- docs/asesino.md, para que el documento no pueda decir "implementada" de una
-- que el servidor todavía rechaza.
local PENDIENTES: { [string]: string } = {}

for _, h in Habilidades do
	local hito = PENDIENTES[h.Id]
	if hito then
		h.Deshabilitada = `Todavía no está implementada (llega en el {hito}).`
	end
end

return {
	Habilidades = Habilidades,
	Pendientes = PENDIENTES,
	Balance = Balance,
	Dagas = DAGAS,
	Categorias = {
		{ Nombre = "I · Golpes rápidos y movilidad", Recarga = "2-3 s" },
		{ Nombre = "II · Venenos, UNLOCK y UNTRAP", Recarga = "2 min" },
		{ Nombre = "III · Vanish y asesinatos", Recarga = "10 min" },
		{ Nombre = "IV · Dominio de las sombras", Recarga = "20 min" },
	},
}
