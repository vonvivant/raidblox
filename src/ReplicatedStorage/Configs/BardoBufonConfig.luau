--!strict
-- BardoBufonConfig: la clase Bardo y Bufón (Juglar del Caos / Maestro de
-- las Artes Escénicas). docs/bardo-bufon.md.
--
-- 30 habilidades en un orden FIJO: `Numero` = el número del SkillId del
-- documento maestro (BARDO_001 … BARDO_030), y es el índice que viaja en
-- `UsarHabilidad`. Nunca cambia de significado.
--
-- Cuatro pilares (7–7–8–8) y cuatro categorías (8–8–8–6):
--   Cantos (7)  DEFENSIVOS, postura SONG: 001 002 009 010 017 023 025
--   Bailes (7)  OFENSIVOS,  postura DANCE: 003 004 011 012 018 024 026
--   Bufón (8)   debuffs: 005 006 013 014 019 020 027 028 (028 es AoE)
--   Daño (8)    adaptativo al arma: 007 008 015 016 021 022 029 030
--
-- Rediseño vigente (I.3A del maestro V2, pedido del dueño): los nombres y
-- efectos de los 14 Cantos/Bailes son los de la tabla I.3A; los del
-- catálogo original de esos 14 ya no valen. Las otras 16 conservan los del
-- original. Cantos: 4 mágicos + 3 físicos; Bailes: 3 mágicos + 4 físicos.
--
-- Los 14 buffs de Party duran EXACTAMENTE `DuracionBuff` = 120 s. Eso es
-- regla definitiva, no balance. La duración NO es la recarga: Cat I 2–3 s,
-- Cat II 120 s, Cat III 600 s, Cat IV 1200 s exactos (`RecargaExacta`).
--
-- Números: los del maestro (120 s, recargas, 25 % MaxHP, radios 12/25,
-- canal 6 s, duraciones de debuffs) son fijos. Porcentajes de la I.3A que
-- el dueño no fijó, costos de maná, daños, topes anti-exploit, el radio de
-- Party (35) y el resto de `Balance` son PROVISIONALES (docs/bardo-bufon.md §5).
--
-- Estado: las 30 se habilitan por hitos; las que siguen en PENDIENTES las
-- rechaza el servidor antes de cobrar.

local HabilidadTipos = require(script.Parent.HabilidadTipos)

type Habilidad = HabilidadTipos.Habilidad

export type Pilar = "Canto" | "Baile" | "Bufon" | "Danio"
-- Afinidad del receptor de un buff (no el nombre de su clase).
export type Afinidad = "MAGICAL" | "PHYSICAL"
export type AfinidadClase = "MAGICAL" | "PHYSICAL" | "HYBRID"
export type Postura = "SONG" | "DANCE"
export type Escuela = "Fisico" | "Magico"

-- Ejes que mueve un buff. Unidades:
--   %  : DefensaMagica, DefensaFisica, AtaqueFisico (→ Ataque),
--        AtaqueMagico (→ Poder), DanioFisico, VelocidadAtaque,
--        VelocidadCasteo, RegenMana, MitigacionMagica, CostoMagico,
--        RecargaMagica, VidaMaxima, ResistenciaEmpuje
--   pp : CriticoFisico, CriticoMagico (puntos porcentuales)
--   %MaxHP : EscudoFisico, EscudoMagico (reserva al aplicar), RegenVida (por tick)
export type Eje =
	"DefensaMagica"
	| "DefensaFisica"
	| "AtaqueFisico"
	| "AtaqueMagico"
	| "DanioFisico"
	| "VelocidadAtaque"
	| "VelocidadCasteo"
	| "RegenMana"
	| "MitigacionMagica"
	| "CostoMagico"
	| "RecargaMagica"
	| "VidaMaxima"
	| "ResistenciaEmpuje"
	| "CriticoFisico"
	| "CriticoMagico"
	| "EscudoFisico"
	| "EscudoMagico"
	| "RegenVida"

-- Ficha de una habilidad del Bardo (lo que el motor genérico no sabe).
export type Ficha = {
	Pilar: Pilar,
	Afinidad: Afinidad?, -- solo Cantos/Bailes
	Ejes: { [string]: number }?, -- solo Cantos/Bailes (valores de la I.3A)
	-- Daño adaptativo: base y factor por golpe; la escala sale del arma.
	Danio: { Base: number, Factor: number, Golpes: number?, Intervalo: number? }?,
	-- Debuffs: duración (s) y magnitud.
	Debuff: { Duracion: number, Magnitud: number? }?,
	Verbal: boolean?, -- la bloquea el silencio selectivo (Imitación Burlesca)
}

local PROPIO: "Propio" = "Propio"
local ENEMIGO: "Enemigo" = "Enemigo"
local AREA: "AreaEnemigos" = "AreaEnemigos"

-- Recargas por categoría (los 120/600/1200 del maestro; exactas).
local RECARGA = { 3, 120, 600, 1200 }

-- Atajos para armar el catálogo sin repetir lo mismo 30 veces.
local function buff(
	numero: number,
	id: string,
	nombre: string,
	cat: number,
	calidad: HabilidadTipos.Calidad,
	descripcion: string,
	costo: number
): Habilidad
	return {
		Numero = numero,
		Ref = string.format("BARDO_%03d", numero),
		Id = id,
		Nombre = nombre,
		Categoria = cat,
		Calidad = calidad,
		Descripcion = descripcion,
		CostoMana = costo,
		Cooldown = RECARGA[cat],
		RecargaExacta = if cat >= 2 then true else nil,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = PROPIO,
		RompeSigilo = false,
		ResuelveEspecial = true,
		Especial = "BardoBuff",
		Efectos = {},
	}
end

local function debuff(
	numero: number,
	id: string,
	nombre: string,
	cat: number,
	calidad: HabilidadTipos.Calidad,
	descripcion: string,
	costo: number,
	rango: number
): Habilidad
	return {
		Numero = numero,
		Ref = string.format("BARDO_%03d", numero),
		Id = id,
		Nombre = nombre,
		Categoria = cat,
		Calidad = calidad,
		Descripcion = descripcion,
		CostoMana = costo,
		Cooldown = RECARGA[cat],
		RecargaExacta = if cat >= 2 then true else nil,
		Rango = rango,
		TiempoCasteo = 0,
		Objetivo = ENEMIGO,
		ResuelveEspecial = true,
		Especial = "BardoDebuff",
		Efectos = {},
	}
end

local function danio(
	numero: number,
	id: string,
	nombre: string,
	cat: number,
	calidad: HabilidadTipos.Calidad,
	descripcion: string,
	costo: number,
	rango: number,
	recarga: number?
): Habilidad
	return {
		Numero = numero,
		Ref = string.format("BARDO_%03d", numero),
		Id = id,
		Nombre = nombre,
		Categoria = cat,
		Calidad = calidad,
		Descripcion = descripcion,
		CostoMana = costo,
		Cooldown = recarga or RECARGA[cat],
		RecargaExacta = if cat >= 2 then true else nil,
		Rango = rango,
		TiempoCasteo = 0,
		Objetivo = ENEMIGO,
		ResuelveEspecial = true,
		Especial = "BardoDanio",
		Efectos = {},
	}
end

local Habilidades: { Habilidad } = {
	-- CATEGORÍA I — 2–3 s
	buff(
		1,
		"BaladaBastionArcano",
		"Balada del Bastión Arcano",
		1,
		"Comun",
		"Canto mágico: +20 % de defensa mágica 120 s a la Party de afinidad mágica.",
		10
	),
	buff(
		2,
		"HimnoMuroBronce",
		"Himno del Muro de Bronce",
		1,
		"Inusual",
		"Canto físico: +20 % de defensa física 120 s a la Party de afinidad física.",
		10
	),
	buff(
		3,
		"DanzaFilo",
		"Danza del Filo",
		1,
		"Comun",
		"Baile físico: +15 % de ataque físico 120 s a la Party de afinidad física.",
		10
	),
	buff(
		4,
		"ZapateoChispas",
		"Zapateo de Chispas",
		1,
		"Inusual",
		"Baile mágico: +15 % de ataque mágico 120 s a la Party de afinidad mágica.",
		10
	),
	debuff(
		5,
		"BurlaDesconcertante",
		"Burla Desconcertante",
		1,
		"Comun",
		"−15 % de precisión a un enemigo durante 6 s: sus golpes fallan más.",
		8,
		30
	),
	debuff(
		6,
		"ZancadillaGrotesca",
		"Zancadilla Grotesca",
		1,
		"Inusual",
		"−30 % de velocidad de movimiento a un enemigo durante 4 s.",
		8,
		30
	),
	danio(
		7,
		"AcordeAsalto",
		"Nota Armónica / Acorde de Asalto",
		1,
		"Comun",
		"Ataque directo físico o mágico según el arma.",
		6,
		25,
		2
	),
	danio(
		8,
		"MalabarismoOfensivo",
		"Malabarismo Ofensivo",
		1,
		"Inusual",
		"Tres objetos rápidos al objetivo, físicos o mágicos según el arma.",
		8,
		20,
		2.5
	),

	-- CATEGORÍA II — 120 s
	buff(
		9,
		"AriaRefugioAstral",
		"Aria del Refugio Astral",
		2,
		"Rara",
		"Canto mágico: +30 % de defensa mágica 120 s (se suma a la Balada, dentro del tope).",
		25
	),
	buff(
		10,
		"SinfoniaGuardianHierro",
		"Sinfonía del Guardián de Hierro",
		2,
		"Rara",
		"Canto físico: +35 % de defensa física y +20 % de resistencia al empuje 120 s.",
		25
	),
	buff(
		11,
		"DanzaBerserker",
		"Danza del Berserker",
		2,
		"Rara",
		"Baile físico: +30 % de ataque físico y +20 % de velocidad de ataque 120 s.",
		25
	),
	buff(
		12,
		"BalletConjuroAcelerado",
		"Ballet del Conjuro Acelerado",
		2,
		"Rara",
		"Baile mágico: +30 % de ataque mágico y +20 % de velocidad de casteo 120 s.",
		25
	),
	debuff(
		13,
		"RisaSardonica",
		"Risa Sardónica",
		2,
		"Rara",
		"Un enemigo élite, jefe o jugador recibe +20 % de daño durante 8 s.",
		25,
		30
	),
	debuff(
		14,
		"ImitacionBurlesca",
		"Imitación Burlesca",
		2,
		"Rara",
		"Silencia las habilidades mágicas y verbales de un enemigo durante 4 s.",
		25,
		30
	),
	(function(): Habilidad
		local h = danio(
			15,
			"OndasChoqueSonicas",
			"Ondas de Choque Sónicas",
			2,
			"Rara",
			"Cono de daño adaptativo al arma hacia adelante.",
			25,
			20
		)
		h.Objetivo = AREA
		h.Centro = PROPIO
		h.Radio = 20
		h.Cono = 30
		return h
	end)(),
	danio(
		16,
		"CorteArmonico",
		"Corte Armónico / Estocada Rítmica",
		2,
		"Rara",
		"Golpe adaptativo: crítico seguro si el objetivo tiene un debuff del Bufón.",
		25,
		8
	),

	-- CATEGORÍA III — 600 s
	buff(
		17,
		"CantoArchimagoProtector",
		"Canto del Archimago Protector",
		3,
		"Epica",
		"Canto mágico: ×2 regeneración de maná y −15 % de daño mágico recibido 120 s.",
		40
	),
	buff(
		18,
		"DanzaDiosGuerra",
		"Danza del Dios de la Guerra",
		3,
		"Epica",
		"Baile físico: ×2 cadencia de ataques físicos y +15 pp de crítico físico 120 s.",
		40
	),
	debuff(
		19,
		"BromaMacabra",
		"Broma Macabra",
		3,
		"Epica",
		"Las defensas del objetivo bajan a la mitad durante 10 s (tope global −80 %).",
		40,
		30
	),
	debuff(
		20,
		"FintaHumillante",
		"Finta Humillante",
		3,
		"Epica",
		"El próximo crítico garantizado del objetivo no es crítico (se consume una vez).",
		40,
		30
	),
	(function(): Habilidad
		local h = danio(
			21,
			"ConciertoRuina",
			"Concierto de Ruina",
			3,
			"Epica",
			"Daño fuerte adaptativo en 12 studs alrededor del Bardo.",
			40,
			0
		)
		h.Objetivo = AREA
		h.Centro = PROPIO
		h.Radio = 12
		return h
	end)(),
	danio(
		22,
		"DanzaCuchillosAcordes",
		"Danza de Cuchillos y Acordes",
		3,
		"Epica",
		"Cinco golpes rápidos adaptativos contra un enemigo.",
		40,
		8
	),
	buff(
		23,
		"OdaCorazonMontana",
		"Oda al Corazón de la Montaña",
		3,
		"Epica",
		"Canto físico: escudo solo contra daño físico (25 % de vida máx.) y 1 % de vida cada 5 s, 120 s.",
		40
	),
	buff(
		24,
		"ZapateoArcanista",
		"Zapateo del Arcanista",
		3,
		"Epica",
		"Baile mágico: +15 pp de crítico mágico, −20 % de maná y −10 % de recarga de hechizos no exactos, 120 s.",
		40
	),

	-- CATEGORÍA IV — 1200 s
	buff(
		25,
		"SinfoniaCelestialGranJuglar",
		"Sinfonía Celestial del Gran Juglar",
		4,
		"Legendaria",
		"Canto mágico: +20 % de vida máxima y escudo solo contra daño mágico (25 % de vida máx.), 120 s.",
		60
	),
	buff(
		26,
		"BalletEpicoHorda",
		"Ballet Épico de la Horda Indetenible",
		4,
		"Legendaria",
		"Baile físico: +50 % de daño físico infligido durante 120 s.",
		60
	),
	debuff(
		27,
		"BanqueteBufon",
		"El Banquete del Bufón",
		4,
		"Legendaria",
		"Bloquea acciones, defensas y curaciones de un enemigo 6 s (los jefes, menos; respeta fases).",
		60,
		30
	),
	(function(): Habilidad
		local h = debuff(
			28,
			"CaosAbsolutoJuglar",
			"Caos Absoluto del Juglar",
			4,
			"Legendaria",
			"Zona ilusoria de 25 studs 8 s: daño, defensas al suelo y lentitud; en PvP, controles alterados.",
			60,
			0
		)
		h.Objetivo = AREA
		h.Centro = PROPIO
		h.Radio = 25
		h.MismaInstancia = true
		return h
	end)(),
	(function(): Habilidad
		local h = danio(
			29,
			"GranFinale",
			"El Gran Finale",
			4,
			"Legendaria",
			"Descarga lineal x4 adaptativa al arma, sin atravesar paredes.",
			60,
			0
		)
		h.Objetivo = AREA
		h.Centro = PROPIO
		h.Radio = 30
		return h
	end)(),
	(function(): Habilidad
		local h = danio(
			30,
			"DanzaMuerteAcordes",
			"La Danza de la Muerte y los Acordes",
			4,
			"Legendaria",
			"Canalización de 6 s: daño adaptativo en área por pulsos y, al terminar, vulnerabilidad.",
			60,
			0
		)
		h.Objetivo = AREA
		h.Centro = PROPIO
		h.Radio = 10
		h.MismaInstancia = true
		return h
	end)(),
}

-- Lo que el motor genérico no sabe de cada una.
local Fichas: { [string]: Ficha } = {
	-- Cantos (DEFENSIVOS)
	BaladaBastionArcano = { Pilar = "Canto", Afinidad = "MAGICAL", Ejes = { DefensaMagica = 20 }, Verbal = true },
	HimnoMuroBronce = { Pilar = "Canto", Afinidad = "PHYSICAL", Ejes = { DefensaFisica = 20 }, Verbal = true },
	AriaRefugioAstral = { Pilar = "Canto", Afinidad = "MAGICAL", Ejes = { DefensaMagica = 30 }, Verbal = true },
	SinfoniaGuardianHierro = {
		Pilar = "Canto",
		Afinidad = "PHYSICAL",
		Ejes = { DefensaFisica = 35, ResistenciaEmpuje = 20 },
		Verbal = true,
	},
	CantoArchimagoProtector = {
		Pilar = "Canto",
		Afinidad = "MAGICAL",
		Ejes = { RegenMana = 100, MitigacionMagica = 15 },
		Verbal = true,
	},
	OdaCorazonMontana = {
		Pilar = "Canto",
		Afinidad = "PHYSICAL",
		Ejes = { EscudoFisico = 25, RegenVida = 1 },
		Verbal = true,
	},
	SinfoniaCelestialGranJuglar = {
		Pilar = "Canto",
		Afinidad = "MAGICAL",
		Ejes = { VidaMaxima = 20, EscudoMagico = 25 },
		Verbal = true,
	},
	-- Bailes (OFENSIVOS)
	DanzaFilo = { Pilar = "Baile", Afinidad = "PHYSICAL", Ejes = { AtaqueFisico = 15 } },
	ZapateoChispas = { Pilar = "Baile", Afinidad = "MAGICAL", Ejes = { AtaqueMagico = 15 } },
	DanzaBerserker = { Pilar = "Baile", Afinidad = "PHYSICAL", Ejes = { AtaqueFisico = 30, VelocidadAtaque = 20 } },
	BalletConjuroAcelerado = {
		Pilar = "Baile",
		Afinidad = "MAGICAL",
		Ejes = { AtaqueMagico = 30, VelocidadCasteo = 20 },
	},
	DanzaDiosGuerra = { Pilar = "Baile", Afinidad = "PHYSICAL", Ejes = { VelocidadAtaque = 100, CriticoFisico = 15 } },
	ZapateoArcanista = {
		Pilar = "Baile",
		Afinidad = "MAGICAL",
		Ejes = { CriticoMagico = 15, CostoMagico = 20, RecargaMagica = 10 },
	},
	BalletEpicoHorda = { Pilar = "Baile", Afinidad = "PHYSICAL", Ejes = { DanioFisico = 50 } },
	-- Bufón (debuffs). Magnitud: % o lo que diga docs/bardo-bufon.md §3.
	BurlaDesconcertante = { Pilar = "Bufon", Debuff = { Duracion = 6, Magnitud = 15 }, Verbal = true },
	ZancadillaGrotesca = { Pilar = "Bufon", Debuff = { Duracion = 4, Magnitud = 30 } },
	RisaSardonica = { Pilar = "Bufon", Debuff = { Duracion = 8, Magnitud = 20 }, Verbal = true },
	ImitacionBurlesca = { Pilar = "Bufon", Debuff = { Duracion = 4 }, Verbal = true },
	BromaMacabra = { Pilar = "Bufon", Debuff = { Duracion = 10, Magnitud = 50 }, Verbal = true },
	FintaHumillante = { Pilar = "Bufon", Debuff = { Duracion = 10 } },
	BanqueteBufon = { Pilar = "Bufon", Debuff = { Duracion = 6 }, Verbal = true },
	CaosAbsolutoJuglar = { Pilar = "Bufon", Debuff = { Duracion = 8 }, Verbal = true },
	-- Daño adaptativo (por golpe)
	AcordeAsalto = { Pilar = "Danio", Danio = { Base = 8, Factor = 0.9 } },
	MalabarismoOfensivo = { Pilar = "Danio", Danio = { Base = 3, Factor = 0.4, Golpes = 3 } },
	OndasChoqueSonicas = { Pilar = "Danio", Danio = { Base = 10, Factor = 1.0 } },
	CorteArmonico = { Pilar = "Danio", Danio = { Base = 12, Factor = 1.3 } },
	ConciertoRuina = { Pilar = "Danio", Danio = { Base = 20, Factor = 1.6 } },
	DanzaCuchillosAcordes = { Pilar = "Danio", Danio = { Base = 4, Factor = 0.45, Golpes = 5, Intervalo = 0.15 } },
	GranFinale = { Pilar = "Danio", Danio = { Base = 12, Factor = 1.1, Golpes = 4, Intervalo = 0.25 } },
	DanzaMuerteAcordes = { Pilar = "Danio", Danio = { Base = 8, Factor = 0.7, Golpes = 6, Intervalo = 1 } },
}

-- Balance. Todo lo marcado (P) es PROVISIONAL (docs/bardo-bufon.md §5).
local Balance = {
	-- Regla definitiva del dueño: los 14 buffs duran exactamente 120 s.
	DuracionBuff = 120,
	-- (P) El maestro no da radio: distancia del Bardo a la que recibe la Party.
	RadioBuffParty = 35,
	-- (P) Diferencia de altura máxima: no pasa a otro piso.
	AlturaBuffParty = 20,
	-- (P) Topes del agregado de Bardos, por eje (anti-exploit). El de crítico
	-- es además el tope global del motor (ClassConfig.CriticoMaximo).
	Topes = {
		DefensaMagica = 60,
		DefensaFisica = 60,
		AtaqueFisico = 60,
		AtaqueMagico = 60,
		DanioFisico = 50,
		VelocidadAtaque = 100,
		VelocidadCasteo = 100,
		RegenMana = 100,
		MitigacionMagica = 30,
		CostoMagico = 20,
		RecargaMagica = 10,
		VidaMaxima = 25,
		ResistenciaEmpuje = 50,
		CriticoFisico = 30,
		CriticoMagico = 30,
		EscudoFisico = 25,
		EscudoMagico = 25,
		RegenVida = 2,
	} :: { [string]: number },
	-- Oda: un tick de vida cada tantos segundos.
	IntervaloRegenVida = 5,
	-- Espera entre cambios de postura (además del límite de AccionesClase).
	EsperaPostura = 0.5,
	-- (P) Risa Sardónica: rangos de NPC que la admiten (el maestro: élite/jugador).
	RangosVulnerables = { Elite = true, Jefe = true, RaidBoss = true } :: { [string]: boolean },
	-- (P) Tope de la suma de vulnerabilidades del Bardo (013 + 030), en %.
	TopeVulnerabilidad = 40,
	-- (P) Finta: si no se consume, vence a los `Duracion` s de la ficha.
	-- (P) Banquete del Bufón: matriz por rango (docs/bardo-bufon.md §3.7).
	Banquete = {
		Comun = { Silencio = 1, Desarme = true, CuraRecibida = 0, Defensa = -50 },
		Elite = { Silencio = 1, Desarme = true, CuraRecibida = 0, Defensa = -50 },
		Jugador = { Silencio = 1, Desarme = true, CuraRecibida = 0, Defensa = -40 },
		Jefe = { Silencio = 0.5, Desarme = false, CuraRecibida = 0.5, Defensa = -25 },
		RaidBoss = { Silencio = 0.5, Desarme = false, CuraRecibida = 0.5, Defensa = -20 },
	} :: { [string]: { Silencio: number, Desarme: boolean, CuraRecibida: number, Defensa: number } },
	-- (P) Caos Absoluto: pulsos de la zona de 25 studs durante 8 s.
	Caos = {
		Intervalo = 1,
		MaxObjetivos = 10,
		AlturaMaxima = 10,
		DanioBase = 4,
		DanioFactor = 0.25,
		Defensa = -80, -- «defensa a cero»: el tope global del motor lo deja en −80 %
		DefensaJefe = -30, -- los jefes conservan defensas mínimas
		Lentitud = 35, -- % (penalización autoritativa)
		Persistencia = 1.5, -- s que dura cada aplicación de pulso
	},
	-- (P) Ondas de Choque: cono (grados a cada lado) y alcance.
	Ondas = { MedioAngulo = 30, Alcance = 20, MaxObjetivos = 8 },
	-- (P) Concierto de Ruina.
	Concierto = { MaxObjetivos = 8, AlturaMaxima = 8 },
	-- (P) El Gran Finale: línea recta acotada por la primera pared.
	Finale = { Largo = 30, Ancho = 4, MaxObjetivos = 8 },
	-- (P) Danza de la Muerte: canal de 6 s (fijo) con pulsos de 1 s.
	Canal = { Duracion = 6, MovimientoMaximo = 3, MaxObjetivos = 8, AlturaMaxima = 8 },
	-- (P) Marca de vulnerabilidad al terminar el canal.
	VulnerabilidadFinal = { Porcentaje = 15, Duracion = 8 },
}

-- Afinidad de cada clase para recibir buffs. HYBRID: decide el arma
-- validada en el servidor (AfinidadArma). La fuente de verdad de qué clases
-- existen es ClassConfig.Clases: una prueba exige una entrada por clase.
local AfinidadClase: { [string]: AfinidadClase } = {
	Tanque = "PHYSICAL",
	Guerrero = "PHYSICAL",
	Mago = "MAGICAL",
	Arquero = "PHYSICAL",
	Asesino = "PHYSICAL",
	Healer = "MAGICAL",
	Druida = "HYBRID",
	Buffer = "MAGICAL",
	Chatarrero = "PHYSICAL",
	Summoner = "MAGICAL",
	BardoBufon = "HYBRID",
}

-- Híbridos: afinidad según el tipo de arma principal (ItemCatalog.TipoArma).
local AfinidadArma: { [string]: Afinidad } = {
	Espada = "PHYSICAL",
	Daga = "PHYSICAL",
	DagaDoble = "PHYSICAL",
	Arco = "PHYSICAL",
	Ballesta = "PHYSICAL",
	Baculo = "MAGICAL",
}

-- Escuela del daño adaptativo del Bardo según su arma. Arco y Ballesta no
-- son instrumentos: no sirven. Los instrumentos propios (laúd, tambor) no
-- existen todavía como ítems (sin arte ni precio): docs/bardo-bufon.md §7.
local EscuelaArma: { [string]: Escuela } = {
	Espada = "Fisico",
	Daga = "Fisico",
	DagaDoble = "Fisico",
	Baculo = "Magico",
}

local PENDIENTES: { [string]: string } = {
	BaladaBastionArcano = "hito C",
	HimnoMuroBronce = "hito C",
	AriaRefugioAstral = "hito C",
	SinfoniaGuardianHierro = "hito C",
	CantoArchimagoProtector = "hito C",
	OdaCorazonMontana = "hito C",
	SinfoniaCelestialGranJuglar = "hito C",
	DanzaFilo = "hito D",
	ZapateoChispas = "hito D",
	DanzaBerserker = "hito D",
	BalletConjuroAcelerado = "hito D",
	DanzaDiosGuerra = "hito D",
	ZapateoArcanista = "hito D",
	BalletEpicoHorda = "hito D",
	BurlaDesconcertante = "hito E",
	ZancadillaGrotesca = "hito E",
	RisaSardonica = "hito E",
	ImitacionBurlesca = "hito E",
	BromaMacabra = "hito E",
	FintaHumillante = "hito E",
	BanqueteBufon = "hito F",
	CaosAbsolutoJuglar = "hito F",
	AcordeAsalto = "hito G",
	MalabarismoOfensivo = "hito G",
	OndasChoqueSonicas = "hito G",
	CorteArmonico = "hito G",
	ConciertoRuina = "hito G",
	DanzaCuchillosAcordes = "hito G",
	GranFinale = "hito G",
	DanzaMuerteAcordes = "hito G",
}

for _, h in Habilidades do
	local hito = PENDIENTES[h.Id]
	if hito then
		h.Deshabilitada = `Todavía no está implementada (llega en el {hito}).`
	end
end

-- Afinidad de un receptor: la de su clase o, si es híbrida, la de su arma
-- (un arma rota o sin tipo no da afinidad: regla conservadora). Puro.
local function afinidadDe(clase: string?, tipoArma: string?, armaRota: boolean?): Afinidad?
	local a = if clase then AfinidadClase[clase] else nil
	if a == "MAGICAL" or a == "PHYSICAL" then
		return a
	end
	if a == "HYBRID" and tipoArma and not armaRota then
		return AfinidadArma[tipoArma]
	end
	return nil
end

-- Escuela del daño adaptativo: la del arma; sin arma, puños (físico); un arma
-- que no es instrumento ni de filo (arco) o rota → nil (no se puede usar).
local function escuelaDe(tipoArma: string?, armaRota: boolean?): Escuela?
	if tipoArma == nil then
		return "Fisico"
	end
	if armaRota then
		return nil
	end
	return EscuelaArma[tipoArma]
end

-- ¿Qué postura exige? (Daño y Bufón: ninguna.)
local function posturaDe(id: string): Postura?
	local f = Fichas[id]
	if not f then
		return nil
	end
	if f.Pilar == "Canto" then
		return "SONG"
	elseif f.Pilar == "Baile" then
		return "DANCE"
	end
	return nil
end

return {
	Habilidades = Habilidades,
	Fichas = Fichas,
	Balance = Balance,
	AfinidadClase = AfinidadClase,
	AfinidadArma = AfinidadArma,
	EscuelaArma = EscuelaArma,
	Pendientes = PENDIENTES,
	AfinidadDe = afinidadDe,
	EscuelaDe = escuelaDe,
	PosturaDe = posturaDe,
	PosturaInicial = "SONG" :: Postura,
	Categorias = {
		{ Nombre = "I · Cantos, bailes, burlas y golpes", Recarga = "2-3 s" },
		{ Nombre = "II · Mayores", Recarga = "2 min" },
		{ Nombre = "III · Supremos", Recarga = "10 min" },
		{ Nombre = "IV · Legendarios", Recarga = "20 min" },
	},
}
