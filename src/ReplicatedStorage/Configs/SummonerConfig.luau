--!strict
-- SummonerConfig: la clase Summoner (Invocador / Nexo de Entidades).
--
-- 30 habilidades en un orden FIJO (el índice viaja en `UsarHabilidad`, así
-- que nunca cambia de significado):
--    1–6   personales del jugador: 4 invocaciones (Cat I), Transferencia
--          Vital (Cat II) y Sobrecarga del Nexo (Cat IV). Ninguna hace daño:
--          el Summoner no ataca en persona.
--    7–12  Summon Físico      (PHYSICAL)
--   13–18  Summon Mágico      (MAGICAL)
--   19–24  Summon Buffer      (BUFFER)
--   25–30  Summon Debuffer    (DEBUFFER)
-- Cada arquetipo: dos Cat I, dos Cat II, una Cat III y una Cat IV.
--
-- `Ref` lleva el SkillId del documento maestro (SUMMONER_001…,
-- SUMMON_PHYSICAL_001…); `Id` es el id interno, como en las demás clases.
-- Las de una invocación las lanza la entidad activa (`Dueno = "Invocacion"`),
-- pero la recarga es del jugador y del SkillId (docs/summoner.md H2).
--
-- Números: los del maestro (duraciones, porcentajes, radios, recargas)
-- son fijos; costos de maná, daños base, perfiles de las entidades y topes
-- son PROVISIONALES, a ajustar con pruebas de balance. Ver docs/summoner.md §5.
--
-- Estado: ninguna mecánica está escrita todavía. Las 30 llevan
-- `Deshabilitada` (PENDIENTES): el servidor las rechaza con el motivo antes
-- de cobrar nada. Cada hito saca de PENDIENTES las que cablea.

local HabilidadTipos = require(script.Parent.HabilidadTipos)

type Habilidad = HabilidadTipos.Habilidad

export type Arquetipo = "PHYSICAL" | "MAGICAL" | "BUFFER" | "DEBUFFER"

-- Perfil autoritativo de una entidad (docs/summoner.md H7: P.Atk → Ataque,
-- M.Atk → Poder, P.Def y M.Def → Defensa). Escala con el nivel del dueño.
export type Perfil = {
	Vida: number,
	VidaPorNivel: number,
	Mana: number,
	ManaPorNivel: number,
	RegenMana: number, -- por segundo
	Ataque: number,
	AtaquePorNivel: number,
	Poder: number,
	PoderPorNivel: number,
	Defensa: number,
	DefensaPorNivel: number,
	Critico: number,
	VelocidadMovimiento: number, -- studs por segundo (Humanoid.WalkSpeed)
	MultiplicadorAmenaza: number,
}

export type PerfilIA = {
	-- Distancia a la que se queda del objetivo cuando pelea.
	DistanciaCombate: number,
	-- Ataque automático (sin habilidades): nil si el arquetipo no ataca solo.
	Autoataque: {
		Escuela: "Fisico" | "Magico",
		Base: number,
		Escala: "Ataque" | "Poder",
		Factor: number,
		Rango: number,
		Cadencia: number,
	}?,
	-- A quién sirve: enemigos (Físico, Mágico, Debuffer) o aliados (Buffer).
	Atiende: "Enemigos" | "Aliados",
}

export type DefinicionArquetipo = {
	Id: Arquetipo,
	Nombre: string,
	Descripcion: string,
	Rol: string,
	Perfil: Perfil,
	IA: PerfilIA,
	SkinPorDefecto: string,
	Habilidades: { string }, -- ids, en el orden del catálogo
}

-- Una apariencia. Solo estética: no tiene ningún campo de combate, a
-- propósito (una prueba lo exige). `Plantilla` es el nombre del modelo en
-- ServerStorage; nil = apariencia procedural de prueba.
export type Skin = {
	Id: string,
	Arquetipo: Arquetipo,
	Nombre: string,
	Descripcion: string,
	Plantilla: string?,
	PorDefecto: boolean,
	Habilitada: boolean,
	-- Arte que falta: la skin existe como registro pero no hay modelo.
	ArtePendiente: boolean,
	Desbloqueo: string?, -- texto del requisito (nil = libre)
}

local INVOCACION: "Invocacion" = "Invocacion"

local Habilidades: { Habilidad } = {
	--------------------------------------------------------------------
	-- PERSONALES (el jugador). Ninguna hace daño.
	--------------------------------------------------------------------
	{
		Numero = 1,
		Ref = "SUMMONER_001",
		Id = "InvocarFisica",
		Nombre = "Invocar: Entidad Física",
		Categoria = 1,
		Descripcion = "Invoca la entidad física (cuerpo a cuerpo, protege). Si ya hay una, la reemplaza.",
		CostoMana = 20,
		Cooldown = 3,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Invoca = "PHYSICAL",
		Selector = true,
		Especial = "Invocar",
		Efectos = {},
	},
	{
		Numero = 2,
		Ref = "SUMMONER_002",
		Id = "InvocarMagica",
		Nombre = "Invocar: Entidad Mágica",
		Categoria = 1,
		Descripcion = "Invoca la entidad mágica (daño a distancia). Si ya hay una, la reemplaza.",
		CostoMana = 20,
		Cooldown = 3,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Invoca = "MAGICAL",
		Selector = true,
		Especial = "Invocar",
		Efectos = {},
	},
	{
		Numero = 3,
		Ref = "SUMMONER_003",
		Id = "InvocarBuffer",
		Nombre = "Invocar: Entidad Buffer",
		Categoria = 1,
		Descripcion = "Invoca la entidad de apoyo (auras, escudos, curas). Si ya hay una, la reemplaza.",
		CostoMana = 20,
		Cooldown = 3,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Invoca = "BUFFER",
		Selector = true,
		Especial = "Invocar",
		Efectos = {},
	},
	{
		Numero = 4,
		Ref = "SUMMONER_004",
		Id = "InvocarDebuffer",
		Nombre = "Invocar: Entidad Debuffer",
		Categoria = 1,
		Descripcion = "Invoca la entidad de maldiciones y control. Si ya hay una, la reemplaza.",
		CostoMana = 20,
		Cooldown = 3,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Invoca = "DEBUFFER",
		Selector = true,
		Especial = "Invocar",
		Efectos = {},
	},
	{
		Numero = 5,
		Ref = "SUMMONER_005",
		Id = "TransferenciaVital",
		Nombre = "Transferencia Vital",
		Categoria = 2,
		Descripcion = "Dos modos por activación: entregá el 25 % de tu vida actual para curar a tu entidad, o absorbela para recuperar maná.",
		CostoMana = 0,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Especial = "TransferenciaVital",
		Efectos = {},
	},
	{
		Numero = 6,
		Ref = "SUMMONER_006",
		Id = "SobrecargaNexo",
		Nombre = "Sobrecarga del Nexo",
		Categoria = 4,
		Descripcion = "20 s: tu entidad crece al doble (solo a la vista), es inmune al control y sus habilidades nuevas recargan a la mitad.",
		CostoMana = 50,
		Cooldown = 1200,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Especial = "SobrecargaNexo",
		Efectos = {},
	},

	--------------------------------------------------------------------
	-- SUMMON FÍSICO (PHYSICAL): cuerpo a cuerpo, tanque secundario.
	--------------------------------------------------------------------
	{
		Numero = 7,
		Ref = "SUMMON_PHYSICAL_001",
		Id = "ZarpazoBrutal",
		Nombre = "Zarpazo Brutal",
		Dueno = INVOCACION,
		Arquetipo = "PHYSICAL",
		Categoria = 1,
		Descripcion = "Golpe físico en arco frontal.",
		CostoMana = 0,
		Cooldown = 2.5,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "AreaEnemigos",
		Centro = "Propio",
		Radio = 8,
		Cono = 60,
		Efectos = { { Tipo = "Danio", Escuela = "Fisico", Base = 10, Escala = "Ataque", Factor = 1 } },
	},
	{
		Numero = 8,
		Ref = "SUMMON_PHYSICAL_002",
		Id = "DesgarroProfundo",
		Nombre = "Desgarro Profundo",
		Dueno = INVOCACION,
		Arquetipo = "PHYSICAL",
		Categoria = 1,
		Descripcion = "Aplica un sangrado acumulativo (hasta 5 dosis por entidad).",
		CostoMana = 5,
		Cooldown = 3,
		Rango = 8,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		Efectos = {
			{ Tipo = "Danio", Escuela = "Fisico", Base = 6, Escala = "Ataque", Factor = 0.6 },
			{
				Tipo = "DanioTiempo",
				Escuela = "Fisico",
				Base = 3,
				Escala = "Ataque",
				Factor = 0.25,
				Duracion = 6,
				Intervalo = 1,
				Veneno = "Sangrado",
				Disipacion = { Nivel = 2, Disipable = true },
				MaxStacks = 5,
			},
		},
	},
	{
		Numero = 9,
		Ref = "SUMMON_PHYSICAL_003",
		Id = "EmbestidaSismica",
		Nombre = "Embestida Sísmica",
		Dueno = INVOCACION,
		Arquetipo = "PHYSICAL",
		Categoria = 2,
		Descripcion = "Carga contra el objetivo (sin atravesar paredes) y lo derriba 1,5 s.",
		CostoMana = 15,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 20,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		ResuelveEspecial = true,
		Especial = "EmbestidaSismica",
		Efectos = {
			{ Tipo = "Danio", Escuela = "Fisico", Base = 15, Escala = "Ataque", Factor = 1.2 },
			{ Tipo = "Aturdir", Duracion = 1.5 },
		},
	},
	{
		Numero = 10,
		Ref = "SUMMON_PHYSICAL_004",
		Id = "RugidoIntimidante",
		Nombre = "Rugido Intimidante",
		Dueno = INVOCACION,
		Arquetipo = "PHYSICAL",
		Categoria = 2,
		Descripcion = "Atrae la amenaza de los enemigos cercanos para proteger al Summoner.",
		CostoMana = 15,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "AreaEnemigos",
		Centro = "Propio",
		Radio = 15,
		Efectos = { { Tipo = "Provocar", Duracion = 4 } },
	},
	{
		Numero = 11,
		Ref = "SUMMON_PHYSICAL_005",
		Id = "FrenesiBestia",
		Nombre = "Frenesí de la Bestia",
		Dueno = INVOCACION,
		Arquetipo = "PHYSICAL",
		Categoria = 3,
		Descripcion = "Duplica la velocidad de ataque físico de la entidad durante 10 s.",
		CostoMana = 20,
		Cooldown = 600,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		Especial = "FrenesiBestia",
		Efectos = {},
	},
	{
		Numero = 12,
		Ref = "SUMMON_PHYSICAL_006",
		Id = "CataclismoTelurico",
		Nombre = "Cataclismo Telúrico",
		Dueno = INVOCACION,
		Arquetipo = "PHYSICAL",
		Categoria = 4,
		Descripcion = "Golpea el suelo: una onda expansiva de daño físico masivo, sin empuje.",
		CostoMana = 30,
		Cooldown = 1200,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "AreaEnemigos",
		Centro = "Propio",
		Radio = 20,
		MismaInstancia = true,
		Efectos = { { Tipo = "Danio", Escuela = "Fisico", Base = 60, Escala = "Ataque", Factor = 3 } },
	},

	--------------------------------------------------------------------
	-- SUMMON MÁGICO (MAGICAL): daño mágico a distancia.
	--------------------------------------------------------------------
	{
		Numero = 13,
		Ref = "SUMMON_MAGICAL_001",
		Id = "DescargaEterea",
		Nombre = "Descarga Etérea",
		Dueno = INVOCACION,
		Arquetipo = "MAGICAL",
		Categoria = 1,
		Descripcion = "Proyectil mágico rápido de largo alcance.",
		CostoMana = 0,
		Cooldown = 2.5,
		Rango = 40,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		-- Golpe directo a distancia por la tubería normal (con línea de visión).
		Efectos = { { Tipo = "Danio", Escuela = "Magico", Base = 10, Escala = "Poder", Factor = 1 } },
	},
	{
		Numero = 14,
		Ref = "SUMMON_MAGICAL_002",
		Id = "ChispaCadena",
		Nombre = "Chispa en Cadena",
		Dueno = INVOCACION,
		Arquetipo = "MAGICAL",
		Categoria = 1,
		Descripcion = "Un rayo que rebota entre hasta tres enemigos cercanos, sin repetir.",
		CostoMana = 6,
		Cooldown = 3,
		Rango = 35,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		ResuelveEspecial = true,
		Especial = "ChispaCadena",
		Efectos = { { Tipo = "Danio", Escuela = "Magico", Base = 7, Escala = "Poder", Factor = 0.7 } },
	},
	{
		Numero = 15,
		Ref = "SUMMON_MAGICAL_003",
		Id = "NovaElemental",
		Nombre = "Nova Elemental",
		Dueno = INVOCACION,
		Arquetipo = "MAGICAL",
		Categoria = 2,
		Descripcion = "Explosión mágica alrededor de la entidad que repele a los enemigos cercanos.",
		CostoMana = 15,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "AreaEnemigos",
		Centro = "Propio",
		Radio = 10,
		MismaInstancia = true,
		Efectos = {
			{ Tipo = "Danio", Escuela = "Magico", Base = 18, Escala = "Poder", Factor = 1.2 },
			{ Tipo = "Empujar", Fuerza = 12 },
		},
	},
	{
		Numero = 16,
		Ref = "SUMMON_MAGICAL_004",
		Id = "LluviaArcana",
		Nombre = "Lluvia Arcana",
		Dueno = INVOCACION,
		Arquetipo = "MAGICAL",
		Categoria = 2,
		Descripcion = "Bombardea un área durante 5 s.",
		CostoMana = 20,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 40,
		TiempoCasteo = 0,
		Objetivo = "AreaEnemigos",
		Centro = "Objetivo",
		Radio = 10,
		MismaInstancia = true,
		UsaApunte = true,
		Zona = { Duracion = 5, Intervalo = 1, MaxImpactos = 5, MaxObjetivos = 15 },
		Especial = "LluviaArcana",
		Efectos = { { Tipo = "Danio", Escuela = "Magico", Base = 6, Escala = "Poder", Factor = 0.5 } },
	},
	{
		Numero = 17,
		Ref = "SUMMON_MAGICAL_005",
		Id = "SobrecargaMana",
		Nombre = "Sobrecarga de Maná",
		Dueno = INVOCACION,
		Arquetipo = "MAGICAL",
		Categoria = 3,
		Descripcion = "10 s: los ataques básicos de la entidad estallan en área (sin encadenarse).",
		CostoMana = 20,
		Cooldown = 600,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		Especial = "SobrecargaMana",
		Efectos = {},
	},
	{
		Numero = 18,
		Ref = "SUMMON_MAGICAL_006",
		Id = "SingularidadAstral",
		Nombre = "Singularidad Astral",
		Dueno = INVOCACION,
		Arquetipo = "MAGICAL",
		Categoria = 4,
		Descripcion = "Un agujero negro que atrae a los enemigos (no a los jefes) y causa daño mágico masivo.",
		CostoMana = 35,
		Cooldown = 1200,
		RecargaExacta = true,
		Rango = 40,
		TiempoCasteo = 0,
		Objetivo = "AreaEnemigos",
		Centro = "Objetivo",
		Radio = 14,
		MismaInstancia = true,
		UsaApunte = true,
		ResuelveEspecial = true,
		Especial = "SingularidadAstral",
		Efectos = { { Tipo = "Danio", Escuela = "Magico", Base = 50, Escala = "Poder", Factor = 2.5 } },
	},

	--------------------------------------------------------------------
	-- SUMMON BUFFER (BUFFER): apoyo del grupo. Sus auras DEPENDEN de la
	-- entidad: si se retira o muere, se van (docs/summoner.md §4.4).
	--------------------------------------------------------------------
	{
		Numero = 19,
		Ref = "SUMMON_BUFFER_001",
		Id = "PulsoVigor",
		Nombre = "Pulso de Vigor",
		Dueno = INVOCACION,
		Arquetipo = "BUFFER",
		Categoria = 1,
		Descripcion = "+15 % de ataque físico y mágico al grupo cercano, hasta 2 minutos (mientras la entidad siga).",
		CostoMana = 8,
		Cooldown = 2.5,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "AreaAliados",
		Centro = "Propio",
		Radio = 25,
		Especial = "AuraBuffer",
		ResuelveEspecial = true,
		Efectos = {
			{ Tipo = "Aura", Stat = "Ataque", Porcentaje = 15, Duracion = 120 },
			{ Tipo = "Aura", Stat = "Poder", Porcentaje = 15, Duracion = 120 },
		},
	},
	{
		Numero = 20,
		Ref = "SUMMON_BUFFER_002",
		Id = "AuraEgida",
		Nombre = "Aura de Égida",
		Dueno = INVOCACION,
		Arquetipo = "BUFFER",
		Categoria = 1,
		Descripcion = "+20 % de defensa física y mágica al grupo cercano, hasta 2 minutos (mientras la entidad siga).",
		CostoMana = 8,
		Cooldown = 3,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "AreaAliados",
		Centro = "Propio",
		Radio = 25,
		Especial = "AuraBuffer",
		ResuelveEspecial = true,
		Efectos = { { Tipo = "Aura", Stat = "Defensa", Porcentaje = 20, Duracion = 120 } },
	},
	{
		Numero = 21,
		Ref = "SUMMON_BUFFER_003",
		Id = "OndaRevitalizante",
		Nombre = "Onda Revitalizante",
		Dueno = INVOCACION,
		Arquetipo = "BUFFER",
		Categoria = 2,
		Descripcion = "Cura el 20 % de la vida máxima y devuelve maná a los aliados del grupo a 25 studs.",
		CostoMana = 20,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "AreaAliados",
		Centro = "Propio",
		Radio = 25,
		ResuelveEspecial = true,
		Especial = "OndaRevitalizante",
		Efectos = {},
	},
	{
		Numero = 22,
		Ref = "SUMMON_BUFFER_004",
		Id = "VeloProtector",
		Nombre = "Velo Protector",
		Dueno = INVOCACION,
		Arquetipo = "BUFFER",
		Categoria = 2,
		Descripcion = "Escudo de absorción al Summoner y al aliado del grupo con menos vida (sin duplicar).",
		CostoMana = 15,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		ResuelveEspecial = true,
		Especial = "VeloProtector",
		Efectos = {},
	},
	{
		Numero = 23,
		Ref = "SUMMON_BUFFER_005",
		Id = "CanticoCeleridad",
		Nombre = "Cántico de Celeridad",
		Dueno = INVOCACION,
		Arquetipo = "BUFFER",
		Categoria = 3,
		Descripcion = "12 s: +35 % de velocidad de movimiento y de casteo al grupo cercano.",
		CostoMana = 20,
		Cooldown = 600,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "AreaAliados",
		Centro = "Propio",
		Radio = 25,
		ResuelveEspecial = true,
		Especial = "CanticoCeleridad",
		Efectos = {},
	},
	{
		Numero = 24,
		Ref = "SUMMON_BUFFER_006",
		Id = "BendicionNexo",
		Nombre = "Bendición del Nexo Eterno",
		Dueno = INVOCACION,
		Arquetipo = "BUFFER",
		Categoria = 4,
		Descripcion = "15 s: el grupo cercano es inmune a estados alterados y regenera vida. No es invulnerabilidad al daño.",
		CostoMana = 30,
		Cooldown = 1200,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "AreaAliados",
		Centro = "Propio",
		Radio = 25,
		ResuelveEspecial = true,
		Especial = "BendicionNexo",
		Efectos = {},
	},

	--------------------------------------------------------------------
	-- SUMMON DEBUFFER (DEBUFFER): control y maldiciones.
	--------------------------------------------------------------------
	{
		Numero = 25,
		Ref = "SUMMON_DEBUFFER_001",
		Id = "ToqueFragilidad",
		Nombre = "Toque de Fragilidad",
		Dueno = INVOCACION,
		Arquetipo = "DEBUFFER",
		Categoria = 1,
		Descripcion = "−20 % de defensa física y mágica al objetivo durante 8 s.",
		CostoMana = 5,
		Cooldown = 2.5,
		Rango = 30,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		Efectos = { { Tipo = "Aura", Stat = "Defensa", Porcentaje = -20, Duracion = 8 } },
	},
	{
		Numero = 26,
		Ref = "SUMMON_DEBUFFER_002",
		Id = "MiasmaRalentizador",
		Nombre = "Miasma Ralentizador",
		Dueno = INVOCACION,
		Arquetipo = "DEBUFFER",
		Categoria = 1,
		Descripcion = "−30 % de velocidad de movimiento y de ataque al objetivo durante 5 s.",
		CostoMana = 6,
		Cooldown = 3,
		Rango = 30,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		Especial = "MiasmaRalentizador",
		Efectos = { { Tipo = "Ralentizar", Porcentaje = 30, Duracion = 5 } },
	},
	{
		Numero = 27,
		Ref = "SUMMON_DEBUFFER_003",
		Id = "GritoSilenciador",
		Nombre = "Grito Silenciador",
		Dueno = INVOCACION,
		Arquetipo = "DEBUFFER",
		Categoria = 2,
		Descripcion = "Silencia 4 s a los enemigos a 15 studs de la entidad (jefes a la mitad, rendimientos en PvP).",
		CostoMana = 15,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "AreaEnemigos",
		Centro = "Propio",
		Radio = 15,
		MismaInstancia = true,
		Efectos = { { Tipo = "Silenciar", Duracion = 4, ReduccionJefes = true, Rendimientos = true } },
	},
	{
		Numero = 28,
		Ref = "SUMMON_DEBUFFER_004",
		Id = "VinculoTorpeza",
		Nombre = "Vínculo de Torpeza",
		Dueno = INVOCACION,
		Arquetipo = "DEBUFFER",
		Categoria = 2,
		Descripcion = "Inmoviliza al objetivo 3,5 s.",
		CostoMana = 15,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 30,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		Efectos = { { Tipo = "Inmovilizar", Duracion = 3.5 } },
	},
	{
		Numero = 29,
		Ref = "SUMMON_DEBUFFER_005",
		Id = "PlagaCorrupcion",
		Nombre = "Plaga de Corrupción",
		Dueno = INVOCACION,
		Arquetipo = "DEBUFFER",
		Categoria = 3,
		Descripcion = "Copia a los enemigos cercanos los debuffs transferibles del objetivo, una sola vez (sin cadena).",
		CostoMana = 20,
		Cooldown = 600,
		RecargaExacta = true,
		Rango = 30,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		ResuelveEspecial = true,
		Especial = "PlagaCorrupcion",
		Efectos = {},
	},
	{
		Numero = 30,
		Ref = "SUMMON_DEBUFFER_006",
		Id = "DominioAbismo",
		Nombre = "Dominio del Abismo",
		Dueno = INVOCACION,
		Arquetipo = "DEBUFFER",
		Categoria = 4,
		Descripcion = "Una zona de 30 studs durante 10 s: dentro, las defensas enemigas bajan un 70 % (con tope y regla de jefes).",
		CostoMana = 30,
		Cooldown = 1200,
		RecargaExacta = true,
		Rango = 40,
		TiempoCasteo = 0,
		Objetivo = "AreaEnemigos",
		Centro = "Objetivo",
		Radio = 30,
		MismaInstancia = true,
		UsaApunte = true,
		ResuelveEspecial = true,
		Especial = "DominioAbismo",
		Efectos = {},
	},
}

local function perfil(
	vida: number,
	vidaN: number,
	mana: number,
	manaN: number,
	regen: number,
	ataque: number,
	ataqueN: number,
	poder: number,
	poderN: number,
	defensa: number,
	defensaN: number,
	critico: number,
	velocidad: number,
	amenaza: number
): Perfil
	return {
		Vida = vida,
		VidaPorNivel = vidaN,
		Mana = mana,
		ManaPorNivel = manaN,
		RegenMana = regen,
		Ataque = ataque,
		AtaquePorNivel = ataqueN,
		Poder = poder,
		PoderPorNivel = poderN,
		Defensa = defensa,
		DefensaPorNivel = defensaN,
		Critico = critico,
		VelocidadMovimiento = velocidad,
		MultiplicadorAmenaza = amenaza,
	}
end

-- Los cuatro arquetipos. Perfiles PROVISIONALES (docs/summoner.md §5).
local Arquetipos: { [Arquetipo]: DefinicionArquetipo } = {
	PHYSICAL = {
		Id = "PHYSICAL",
		Nombre = "Entidad Física",
		Descripcion = "Bestia de cuerpo a cuerpo: golpea, sangra y atrae la amenaza para proteger al Summoner.",
		Rol = "Cuerpo a cuerpo / tanque secundario",
		Perfil = perfil(160, 16, 40, 2, 2, 14, 2.2, 2, 0.2, 14, 1.6, 0.05, 16, 2),
		IA = {
			DistanciaCombate = 5,
			Autoataque = { Escuela = "Fisico", Base = 6, Escala = "Ataque", Factor = 0.7, Rango = 7, Cadencia = 1.5 },
			Atiende = "Enemigos",
		},
		SkinPorDefecto = "FisicaBase",
		Habilidades = {
			"ZarpazoBrutal",
			"DesgarroProfundo",
			"EmbestidaSismica",
			"RugidoIntimidante",
			"FrenesiBestia",
			"CataclismoTelurico",
		},
	},
	MAGICAL = {
		Id = "MAGICAL",
		Nombre = "Entidad Mágica",
		Descripcion = "Elemental a distancia: proyectiles, cadenas y áreas.",
		Rol = "Daño mágico a distancia",
		Perfil = perfil(100, 9, 120, 8, 5, 3, 0.3, 15, 2.4, 7, 0.8, 0.05, 15, 1),
		IA = {
			DistanciaCombate = 22,
			Autoataque = { Escuela = "Magico", Base = 5, Escala = "Poder", Factor = 0.6, Rango = 30, Cadencia = 2 },
			Atiende = "Enemigos",
		},
		SkinPorDefecto = "MagicaBase",
		Habilidades = {
			"DescargaEterea",
			"ChispaCadena",
			"NovaElemental",
			"LluviaArcana",
			"SobrecargaMana",
			"SingularidadAstral",
		},
	},
	BUFFER = {
		Id = "BUFFER",
		Nombre = "Entidad Buffer",
		Descripcion = "Guardián de apoyo: auras, escudos y curas para el grupo.",
		Rol = "Apoyo / auras / escudos",
		Perfil = perfil(120, 11, 140, 9, 6, 2, 0.2, 12, 2, 9, 1, 0.02, 15, 1),
		IA = { DistanciaCombate = 10, Autoataque = nil, Atiende = "Aliados" },
		SkinPorDefecto = "BufferBase",
		Habilidades = {
			"PulsoVigor",
			"AuraEgida",
			"OndaRevitalizante",
			"VeloProtector",
			"CanticoCeleridad",
			"BendicionNexo",
		},
	},
	DEBUFFER = {
		Id = "DEBUFFER",
		Nombre = "Entidad Debuffer",
		Descripcion = "Espectro de maldiciones: debilita, ralentiza, silencia e inmoviliza.",
		Rol = "Control / maldiciones",
		Perfil = perfil(110, 10, 130, 8, 5, 2, 0.2, 12, 2, 8, 0.9, 0.03, 15, 1),
		IA = { DistanciaCombate = 18, Autoataque = nil, Atiende = "Enemigos" },
		SkinPorDefecto = "DebufferBase",
		Habilidades = {
			"ToqueFragilidad",
			"MiasmaRalentizador",
			"GritoSilenciador",
			"VinculoTorpeza",
			"PlagaCorrupcion",
			"DominioAbismo",
		},
	},
}

-- Orden de presentación en el selector y en el Grand Master.
local ORDEN_ARQUETIPOS: { Arquetipo } = { "PHYSICAL", "MAGICAL", "BUFFER", "DEBUFFER" }

-- Apariencias. Las cuatro por defecto son procedurales (no hay arte en el
-- repo): distinguibles por color y forma, sin modelo de ServerStorage. Las
-- doce del documento maestro son EJEMPLOS sin arte: quedan registradas,
-- deshabilitadas y marcadas «arte pendiente». No hay AssetIds inventados.
local function skin(id: string, arquetipo: Arquetipo, nombre: string, descripcion: string, porDefecto: boolean): Skin
	return {
		Id = id,
		Arquetipo = arquetipo,
		Nombre = nombre,
		Descripcion = descripcion,
		Plantilla = nil,
		PorDefecto = porDefecto,
		Habilitada = porDefecto,
		ArtePendiente = not porDefecto,
		Desbloqueo = if porDefecto then nil else "Arte pendiente: todavía no hay modelo.",
	}
end

local Skins: { Skin } = {
	skin("FisicaBase", "PHYSICAL", "Bestia del Nexo", "Apariencia de prueba (procedural).", true),
	skin("StoneGolem", "PHYSICAL", "Gólem de Piedra", "Ejemplo del documento maestro.", false),
	skin("GiantWolf", "PHYSICAL", "Lobo Gigante", "Ejemplo del documento maestro.", false),
	skin("SpectralKnight", "PHYSICAL", "Caballero Espectral", "Ejemplo del documento maestro.", false),
	skin("MagicaBase", "MAGICAL", "Chispa del Nexo", "Apariencia de prueba (procedural).", true),
	skin("ArcaneElemental", "MAGICAL", "Elemental Arcano", "Ejemplo del documento maestro.", false),
	skin("CrystalSpirit", "MAGICAL", "Espíritu de Cristal", "Ejemplo del documento maestro.", false),
	skin("AstralWisp", "MAGICAL", "Fuego Fatuo Astral", "Ejemplo del documento maestro.", false),
	skin("BufferBase", "BUFFER", "Guardián del Nexo", "Apariencia de prueba (procedural).", true),
	skin("CelestialSeraph", "BUFFER", "Serafín Celestial", "Ejemplo del documento maestro.", false),
	skin("LivingTotem", "BUFFER", "Tótem Viviente", "Ejemplo del documento maestro.", false),
	skin("SacredGuardian", "BUFFER", "Guardián Sagrado", "Ejemplo del documento maestro.", false),
	skin("DebufferBase", "DEBUFFER", "Sombra del Nexo", "Apariencia de prueba (procedural).", true),
	skin("CursedSpecter", "DEBUFFER", "Espectro Maldito", "Ejemplo del documento maestro.", false),
	skin("ShadowWraith", "DEBUFFER", "Espectro de Sombra", "Ejemplo del documento maestro.", false),
	skin("AbyssalSpirit", "DEBUFFER", "Espíritu Abisal", "Ejemplo del documento maestro.", false),
}

-- Números de la clase que no son de una habilidad. PROVISIONALES salvo los
-- que fija el maestro (marcados).
local Balance = {
	-- Ciclo de vida.
	Invocacion = {
		-- Invocar cualquiera bloquea las otras tres estos segundos (además de
		-- la recarga propia de 3 s): alternar arquetipos no burla la recarga.
		RecargaReemplazo = 3,
		-- Dónde aparece: a esta distancia del Summoner, en un lugar seguro.
		DistanciaAparicion = 4,
	},
	-- IA (propuesta del maestro, configurable).
	IA = {
		DistanciaSeguir = 8,
		DistanciaEnganche = 60,
		DistanciaCorrea = 90,
		Tick = 0.25,
		RecalculoRuta = 1,
	},
	-- Navegación (hito K.1). Presupuesto GLOBAL de pedidos a
	-- PathfindingService (todas las entidades del servidor); lo demás está en
	-- NavegacionInvocacion.Defecto. Provisional.
	Navegacion = {
		PedidosPorSegundo = 6,
		Rafaga = 4,
		-- Tamaño del agente: el de los rigs procedurales (sin saltar ni trepar:
		-- nunca sube a lo que el jugador no podría).
		RadioAgente = 2,
		AltoAgente = 5,
	},
	-- Transferencia Vital (interpretación documentada, §5).
	Transferencia = {
		FraccionVidaActual = 0.25, -- maestro
		VidaMinima = 2,
		FraccionManaSacrificio = 0.3, -- provisional
	},
	-- Sobrecarga del Nexo (maestro: 20 s, ×2 visual, ×0,5 recarga).
	SobrecargaNexo = { Duracion = 20, EscalaVisual = 2, FactorRecarga = 0.5 },
	-- Habilidades de las entidades (hito E). Duraciones y factores del
	-- maestro (×2, 10 s, tres enemigos); el resto, provisional.
	Frenesi = { Factor = 2, Duracion = 10 },
	Sobrecarga = { Duracion = 10, Radio = 6, Fraccion = 0.5, MaxObjetivos = 6 },
	Cadena = { Saltos = 2, Radio = 12, FactorSalto = 0.8 },
	Singularidad = { Atraccion = 0.7 },
	-- PvP (21/12, provisional): Nova corre a un jugador 6 studs con la fuerza
	-- de la ficha (12); a un NPC le da velocidad, que la física no deja leer
	-- como distancia fija.
	Nova = { EmpujeJugador = 6, FuerzaReferencia = 12 },
	-- Hito F. Del maestro: +35 % y 12 s (Cántico), 15 s (Bendición), 20 % de
	-- la vida máxima (Onda), −30 % y 5 s (Miasma), −70 % y 10 s (Dominio).
	-- Provisionales: maná de la Onda, escudo del Velo, regeneración de la
	-- Bendición y la mitad a jefes del Dominio.
	Onda = { FraccionVida = 0.2, FraccionMana = 0.15 },
	Velo = { FraccionVida = 0.15, Duracion = 10, Radio = 25 },
	Cantico = { Porcentaje = 35, Duracion = 12 },
	Bendicion = { Duracion = 15, CuraBase = 4, CuraFactor = 0.25 },
	Miasma = { Porcentaje = 30, Duracion = 5 },
	Dominio = { Porcentaje = 70, Duracion = 10, FactorJefes = 0.5 },
	-- Topes (provisionales).
	Topes = {
		ReduccionDefensa = 80, -- % sumando todas las fuentes
		DosisSangrado = 5,
		ObjetivosPlaga = 4,
		RadioPlaga = 12,
	},
}

-- Las que todavía no tienen su mecánica: el servidor las rechaza con el
-- motivo antes de cobrar. Cada hito saca las suyas. Una prueba compara esta
-- lista con la tabla de estado de docs/summoner.md.
local PENDIENTES: { [string]: string } = {}

for _, h in Habilidades do
	local hito = PENDIENTES[h.Id]
	if hito then
		h.Deshabilitada = `Todavía no está implementada (llega en el {hito}).`
	end
end

-- Estadísticas de combate de una entidad al nivel de su dueño. Puro: lo
-- usa SummonerManager y lo prueban los specs. Tiene la forma de
-- Estadisticas.Stats; nada de esto viene del cliente.
local function statsDe(arquetipo: Arquetipo, nivel: number)
	local p = Arquetipos[arquetipo].Perfil
	local n = math.clamp(math.floor(nivel), 1, 1000) - 1
	return {
		VidaMax = math.floor(p.Vida + p.VidaPorNivel * n),
		ManaMax = math.floor(p.Mana + p.ManaPorNivel * n),
		RegenMana = p.RegenMana,
		Ataque = p.Ataque + p.AtaquePorNivel * n,
		Poder = p.Poder + p.PoderPorNivel * n,
		Defensa = p.Defensa + p.DefensaPorNivel * n,
		Critico = p.Critico,
		RoboVida = 0,
		Pasivas = {} :: { [string]: boolean },
		MultiplicadorAmenaza = p.MultiplicadorAmenaza,
		MultiplicadorEspalda = nil :: number?,
		UmbralEspalda = nil :: number?,
		Esquiva = 0,
	}
end

-- Las barras del Summoner, derivadas de la entidad activa (docs/summoner.md
-- §4.6, H10). Lista de ids como la de DataManager.Barras: la barra de cada
-- una es su categoría.
--   Barra I:   2 Cat I de la entidad            + 2 vacías
--   Barra II:  2 Cat II de la entidad + Transferencia Vital + 1 vacía
--   Barra III: 1 Cat III de la entidad          + 3 vacías
--   Barra IV:  1 Cat IV de la entidad + Sobrecarga del Nexo + 2 vacías
-- Sin entidad (o con un arquetipo que no existe): solo las dos personales.
-- Las cuatro invocaciones NO están: van en el selector, fuera de las barras.
local function barrasDerivadas(arquetipo: string?): { string }
	local lista: { string } = {}
	local def = if arquetipo then Arquetipos[arquetipo :: any] else nil
	if def then
		for _, id in def.Habilidades do
			table.insert(lista, id)
		end
	end
	table.insert(lista, "TransferenciaVital")
	table.insert(lista, "SobrecargaNexo")
	return lista
end

-- Skins (política B: la elegida se aplica en la PRÓXIMA invocación).
-- Una skin es válida para un arquetipo si existe, es de ese arquetipo y está
-- habilitada (las de arte pendiente no lo están).
-- Una skin con requisito de desbloqueo (`Desbloqueo`) NO es elegible
-- hasta que exista una comprobación de propiedad contra el perfil: así,
-- habilitar una skin paga el día que llegue su arte no la regala
-- (revisión del hito K, hallazgo 6). Hoy solo las de por defecto, que no
-- piden nada, son elegibles.
local function skinValida(arquetipo: string, skinId: unknown): boolean
	if type(skinId) ~= "string" then
		return false
	end
	for _, s in Skins do
		if s.Id == skinId then
			return s.Arquetipo == arquetipo and s.Habilitada and s.Desbloqueo == nil
		end
	end
	return false
end

-- Lo que se guardó en el perfil, sea lo que sea (nil en perfiles viejos,
-- una tabla con basura, un tipo equivocado): solo las entradas válidas.
local function skinsGuardadas(valor: unknown): { [string]: string }
	local limpio: { [string]: string } = {}
	if type(valor) ~= "table" then
		return limpio
	end
	for arquetipo, guardada in valor :: { [any]: any } do
		if type(arquetipo) == "string" and skinValida(arquetipo, guardada) then
			limpio[arquetipo] = guardada
		end
	end
	return limpio
end

-- La skin a usar para un arquetipo según lo guardado: la elegida si sigue
-- siendo válida; si no (borrada, deshabilitada, de otro arquetipo, basura),
-- la de por defecto.
local function skinDe(guardadas: { [string]: string }?, arquetipo: string): string?
	local def = Arquetipos[arquetipo :: any]
	if not def then
		return nil
	end
	local elegida = if guardadas then guardadas[arquetipo] else nil
	if elegida and skinValida(arquetipo, elegida) then
		return elegida
	end
	return def.SkinPorDefecto
end

-- La skin efectiva de cada arquetipo (lo guardado y válido, o la de por
-- defecto). Es lo ÚNICO cosmético del Summoner que se le manda al cliente.
local function skinsEfectivas(valor: unknown): { [string]: string }
	local guardadas = skinsGuardadas(valor)
	local mapa: { [string]: string } = {}
	for _, arq in ORDEN_ARQUETIPOS do
		mapa[arq] = skinDe(guardadas, arq) :: string
	end
	return mapa
end

-- Pedido del cliente «quiero esta skin para este arquetipo». Devuelve la
-- tabla nueva a guardar, o nil y el motivo. Idempotente: pedir la misma dos
-- veces da lo mismo. No acepta nada que no sea un arquetipo y una skin
-- válidos y habilitados (las de arte pendiente no).
local function resolverEleccion(actual: unknown, arquetipo: unknown, skinId: unknown): ({ [string]: string }?, string?)
	if type(arquetipo) ~= "string" or not Arquetipos[arquetipo :: any] then
		return nil, "ARQUETIPO"
	end
	if not skinValida(arquetipo, skinId) then
		return nil, "SKIN"
	end
	local nueva = skinsGuardadas(actual)
	nueva[arquetipo] = skinId :: string
	return nueva, nil
end

-- La siguiente skin habilitada del arquetipo después de `actual` (en el
-- orden del catálogo, dando la vuelta). nil si no hay otra.
local function siguienteSkin(arquetipo: string, actual: string?): string?
	local habilitadas: { string } = {}
	for _, s in Skins do
		if s.Arquetipo == arquetipo and s.Habilitada then
			table.insert(habilitadas, s.Id)
		end
	end
	if #habilitadas <= 1 then
		return nil
	end
	local i = if actual then table.find(habilitadas, actual) else nil
	return habilitadas[if i then (i % #habilitadas) + 1 else 1]
end

-- Arquetipo que invoca una habilidad personal (nil si no invoca).
local function arquetipoDeInvocacion(id: string): Arquetipo?
	for _, h in Habilidades do
		if h.Id == id then
			return h.Invoca :: Arquetipo?
		end
	end
	return nil
end

-- Auras positivas del Summoner que NO se acumulan entre Summoners (política
-- "MayorPorEfecto", aprobada el 12/12): las del Buffer que usan la mecánica
-- de auras dependientes. Sale del catálogo, no de una lista a mano.
local AURAS_NO_ACUMULABLES: { [string]: boolean } = {}
for _, h in Habilidades do
	if h.Especial == "AuraBuffer" then
		AURAS_NO_ACUMULABLES[h.Id] = true
	end
end

return {
	Habilidades = Habilidades,
	AurasNoAcumulables = AURAS_NO_ACUMULABLES,
	StatsDe = statsDe,
	BarrasDerivadas = barrasDerivadas,
	SkinValida = skinValida,
	SkinsGuardadas = skinsGuardadas,
	SkinsEfectivas = skinsEfectivas,
	ResolverEleccion = resolverEleccion,
	SkinDe = skinDe,
	SiguienteSkin = siguienteSkin,
	ArquetipoDeInvocacion = arquetipoDeInvocacion,
	Arquetipos = Arquetipos,
	OrdenArquetipos = ORDEN_ARQUETIPOS,
	Skins = Skins,
	Balance = Balance,
	Pendientes = PENDIENTES,
	Categorias = {
		{ Nombre = "I · Invocaciones y básicos de la entidad", Recarga = "2-3 s" },
		{ Nombre = "II · Transferencia y técnicas de la entidad", Recarga = "2 min" },
		{ Nombre = "III · Potenciadores de la entidad", Recarga = "10 min" },
		{ Nombre = "IV · Sobrecarga y ultis de la entidad", Recarga = "20 min" },
	},
}
