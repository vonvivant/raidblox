--!strict
-- ClassConfig: las clases jugables, sus estadísticas por nivel y sus habilidades
-- Las clases con catálogos ampliados los declaran en sus módulos de config.
-- El Mago Elemental solo usa habilidades del elemento consagrado.
-- El servidor calcula todo a partir de esta tabla; el cliente la lee solo para
-- mostrar nombres, costos y tiempos de recarga.
--
-- Fórmulas (ver Estadisticas y CombatManager):
--   stat(nivel)     = Base + PorNivel * (nivel - 1)
--   daño            = (Base + Escala * Factor) * multiplicadores
--   mitigación      = Defensa / (Defensa + 100)
--   crítico         = x1.5 (el Asesino por la espalda: crítico seguro x2.25,
--                     salvo las habilidades con MultiplicadorEspalda propio)

local HabilidadTipos = require(script.Parent.HabilidadTipos)
local ChatarreroConfig = require(script.Parent.ChatarreroConfig)
local AsesinoConfig = require(script.Parent.AsesinoConfig)
local ArqueroConfig = require(script.Parent.ArqueroConfig)
local SummonerConfig = require(script.Parent.SummonerConfig)
local BardoBufonConfig = require(script.Parent.BardoBufonConfig)
local MagoElementalConfig = require(script.Parent.MagoElementalConfig)
local PaladinConfig = require(script.Parent.PaladinConfig)
local GeometraConfig = require(script.Parent.GeometraConfig)
local HealerConfig = require(script.Parent.HealerConfig)
local ArcanistaConfig = require(script.Parent.ArcanistaConfig)
local ChamanConfig = require(script.Parent.ChamanConfig)

export type Stat = HabilidadTipos.Stat
export type Efecto = HabilidadTipos.Efecto
export type TipoObjetivo = HabilidadTipos.TipoObjetivo
export type Habilidad = HabilidadTipos.Habilidad

export type EstadisticasBase = {
	Vida: number,
	Mana: number,
	RegenMana: number, -- por segundo
	Ataque: number,
	Poder: number,
	Defensa: number, -- física
	-- Mágica (25/12). Si la clase no la define, vale lo mismo que la física.
	DefensaMagica: number?,
	Critico: number, -- probabilidad 0..1
}

export type DefinicionClase = {
	Nombre: string,
	Rol: string,
	Descripcion: string,
	Base: EstadisticasBase,
	PorNivel: EstadisticasBase,
	MultiplicadorAmenaza: number, -- el Tanque genera 3x
	MultiplicadorEspalda: number?, -- el Asesino: crítico seguro y extra por la espalda
	UmbralEspalda: number?, -- qué tan detrás hay que estar (ver Geometria.EsEspalda)
	Recurso: string?, -- nombre del recurso que gastan las habilidades (por defecto "Maná")
	ColorRecurso: Color3?,
	-- Clases con más de 4 habilidades: cuatro posiciones visuales por
	-- categoría. No existe límite de habilidades disponibles/equipadas.
	Barras: number?,
	-- Nombre y recarga típica de cada barra, para la interfaz. Una clase con
	-- `Barras` las define; sin esto la interfaz numera las barras y nada más.
	Categorias: { { Nombre: string, Recarga: string } }?,
	-- Barras derivadas en sesión (Summoner): lo que hay en cada barra lo
	-- decide la invocación activa, no una lista guardada. No tiene barras por
	-- defecto ni se pueden editar (docs/summoner.md H10).
	BarrasDerivadas: boolean?,
	-- El jugador no tiene ataques personales: el clic con mira es una orden.
	SinAtaquePersonal: boolean?,
	-- Mago Elemental: cada habilidad tiene `ElementId` y solo se usan las del
	-- elemento consagrado. Las barras y la lista de disponibles se piden con
	-- la clave de vista "Clase/ELEMENTO" (ClassConfig.ClaveVista); la clase
	-- sola no muestra ni habilita ninguna habilidad.
	Elemental: boolean?,
	Habilidades: { Habilidad },
}

local function stats(
	vida: number,
	mana: number,
	regen: number,
	ataque: number,
	poder: number,
	defensa: number,
	critico: number
): EstadisticasBase
	return {
		Vida = vida,
		Mana = mana,
		RegenMana = regen,
		Ataque = ataque,
		Poder = poder,
		Defensa = defensa,
		Critico = critico,
	}
end

local Clases: { [string]: DefinicionClase } = {
	Tanque = {
		Nombre = "Tanque",
		Rol = "Defensor",
		Descripcion = "Aguanta golpes y obliga a los enemigos a atacarlo.",
		Base = stats(160, 60, 2, 10, 4, 20, 0.05),
		PorNivel = stats(18, 4, 0.1, 1.5, 0.5, 2.5, 0),
		MultiplicadorAmenaza = 3,
		Habilidades = {
			{
				Id = "GolpeDefensivo",
				Nombre = "Golpe Defensivo",
				Descripcion = "Golpe básico con el arma, sin bajar el escudo de la otra mano.",
				CostoMana = 0,
				Cooldown = 1.5,
				Rango = 8,
				TiempoCasteo = 0,
				Objetivo = "Enemigo",
				Efectos = { { Tipo = "Danio", Escuela = "Fisico", Base = 8, Escala = "Ataque", Factor = 0.8 } },
			},
			{
				Id = "Provocacion",
				Nombre = "Provocación",
				Descripcion = "Obliga al enemigo a atacarte durante 4 s.",
				CostoMana = 10,
				Cooldown = 10,
				Rango = 25,
				TiempoCasteo = 0,
				Objetivo = "Enemigo",
				Efectos = {
					{ Tipo = "Provocar", Duracion = 4 },
					{ Tipo = "Danio", Escuela = "Fisico", Base = 4, Escala = "Ataque", Factor = 0.3 },
				},
			},
			{
				Id = "Terremoto",
				Nombre = "Terremoto",
				Descripcion = "Golpea el suelo: daña y aturde a los enemigos cercanos.",
				CostoMana = 20,
				Cooldown = 12,
				Rango = 0,
				TiempoCasteo = 0,
				Objetivo = "AreaEnemigos",
				Centro = "Propio",
				Radio = 12,
				Efectos = {
					{ Tipo = "Danio", Escuela = "Fisico", Base = 10, Escala = "Ataque", Factor = 0.6 },
					{ Tipo = "Aturdir", Duracion = 1.5 },
				},
			},
			{
				Id = "Muralla",
				Nombre = "Muralla",
				Descripcion = "+40% de defensa durante 6 s.",
				CostoMana = 15,
				Cooldown = 20,
				Rango = 0,
				TiempoCasteo = 0,
				Objetivo = "Propio",
				Efectos = { { Tipo = "Aura", Stat = "Defensa", Porcentaje = 40, Duracion = 6 } },
			},
		},
	},

	Guerrero = {
		Nombre = "Guerrero",
		Rol = "Daño cuerpo a cuerpo",
		Descripcion = "Golpes poderosos de cerca y gritos que animan al grupo.",
		Base = stats(130, 50, 2, 16, 3, 12, 0.1),
		PorNivel = stats(14, 3, 0.1, 2.5, 0.3, 1.5, 0),
		MultiplicadorAmenaza = 1,
		Habilidades = {
			{
				Id = "Tajo",
				Nombre = "Tajo",
				Descripcion = "Ataque básico con el arma.",
				CostoMana = 0,
				Cooldown = 1.5,
				Rango = 8,
				TiempoCasteo = 0,
				Objetivo = "Enemigo",
				Efectos = { { Tipo = "Danio", Escuela = "Fisico", Base = 12, Escala = "Ataque", Factor = 1.0 } },
			},
			{
				Id = "GolpeBrutal",
				Nombre = "Golpe Brutal",
				Descripcion = "Un golpe que hace mucho daño.",
				CostoMana = 15,
				Cooldown = 6,
				Rango = 8,
				TiempoCasteo = 0,
				Objetivo = "Enemigo",
				Efectos = { { Tipo = "Danio", Escuela = "Fisico", Base = 25, Escala = "Ataque", Factor = 1.6 } },
			},
			{
				Id = "Torbellino",
				Nombre = "Torbellino",
				Descripcion = "Gira y golpea a todos los enemigos cercanos.",
				CostoMana = 20,
				Cooldown = 10,
				Rango = 0,
				TiempoCasteo = 0,
				Objetivo = "AreaEnemigos",
				Centro = "Propio",
				Radio = 10,
				Efectos = { { Tipo = "Danio", Escuela = "Fisico", Base = 15, Escala = "Ataque", Factor = 0.9 } },
			},
			{
				Id = "GritoGuerra",
				Nombre = "Grito de Guerra",
				Descripcion = "+25% de ataque para vos y tus aliados cercanos durante 8 s.",
				CostoMana = 20,
				Cooldown = 25,
				Rango = 0,
				TiempoCasteo = 0,
				Objetivo = "AreaAliados",
				Centro = "Propio",
				Radio = 20,
				Efectos = { { Tipo = "Aura", Stat = "Ataque", Porcentaje = 25, Duracion = 8 } },
			},
		},
	},

	Mago = {
		Nombre = "Mago",
		Rol = "Daño mágico a distancia",
		Descripcion = "Hechizos devastadores desde lejos, pero frágil.",
		Base = stats(80, 150, 5, 4, 18, 4, 0.08),
		PorNivel = stats(8, 12, 0.3, 0.3, 3, 0.6, 0),
		MultiplicadorAmenaza = 1,
		Habilidades = {
			{
				Id = "ProyectilArcano",
				Nombre = "Proyectil Arcano",
				Descripcion = "Hechizo básico rápido.",
				CostoMana = 3,
				Cooldown = 1.5,
				Rango = 40,
				TiempoCasteo = 0,
				Objetivo = "Enemigo",
				Efectos = { { Tipo = "Danio", Escuela = "Magico", Base = 10, Escala = "Poder", Factor = 0.9 } },
			},
			{
				Id = "BolaFuego",
				Nombre = "Bola de Fuego",
				Descripcion = "Gran daño mágico. Se cancela si te movés al lanzarla.",
				CostoMana = 20,
				Cooldown = 5,
				Rango = 40,
				TiempoCasteo = 1.5,
				Objetivo = "Enemigo",
				Efectos = { { Tipo = "Danio", Escuela = "Magico", Base = 30, Escala = "Poder", Factor = 1.8 } },
			},
			{
				Id = "NovaEscarcha",
				Nombre = "Nova de Escarcha",
				Descripcion = "Congela a los enemigos cercanos.",
				CostoMana = 25,
				Cooldown = 14,
				Rango = 0,
				TiempoCasteo = 0,
				Objetivo = "AreaEnemigos",
				Centro = "Propio",
				Radio = 12,
				Efectos = {
					{ Tipo = "Danio", Escuela = "Magico", Base = 12, Escala = "Poder", Factor = 0.8 },
					{ Tipo = "Aturdir", Duracion = 1 },
				},
			},
			{
				Id = "Meteoro",
				Nombre = "Meteoro",
				Descripcion = "Un meteoro cae sobre el objetivo y los que lo rodean.",
				CostoMana = 45,
				Cooldown = 20,
				Rango = 45,
				TiempoCasteo = 2,
				Objetivo = "AreaEnemigos",
				Centro = "Objetivo",
				Radio = 10,
				Efectos = { { Tipo = "Danio", Escuela = "Magico", Base = 40, Escala = "Poder", Factor = 2.2 } },
			},
		},
	},

	Arquero = {
		Nombre = "Arquero",
		Rol = "Daño físico a distancia",
		Descripcion = "Flechas reales que vuelan con gravedad: tensá el arco, cuidá la munición y mantené la distancia. 30 habilidades en 4 barras.",
		Base = stats(95, 80, 3, 15, 4, 6, 0.15),
		PorNivel = stats(10, 6, 0.2, 2.3, 0.4, 0.9, 0),
		MultiplicadorAmenaza = 1,
		Barras = 4,
		-- Sus 30 habilidades viven en ArqueroConfig. Las cuatro de antes
		-- (Disparo, DisparoCertero, FlechaVenenosa y la vieja LluviaFlechas)
		-- salieron o cambiaron: ver docs/arquero.md, sección 4.
		Categorias = ArqueroConfig.Categorias,
		Habilidades = ArqueroConfig.Habilidades,
	},

	Summoner = {
		Nombre = "Summoner",
		Rol = "Invocador / Nexo de Entidades",
		Descripcion = "No ataca en persona: invoca una entidad (Física, Mágica, Buffer o Debuffer), le da órdenes y la potencia. Una sola a la vez. 30 habilidades.",
		Base = stats(95, 120, 5, 4, 10, 7, 0.05),
		PorNivel = stats(10, 10, 0.3, 0.4, 1.6, 0.9, 0),
		MultiplicadorAmenaza = 0.8,
		Barras = 4,
		BarrasDerivadas = true,
		SinAtaquePersonal = true,
		-- Sus 30 habilidades viven en SummonerConfig (docs/summoner.md).
		Categorias = SummonerConfig.Categorias,
		Habilidades = SummonerConfig.Habilidades,
	},

	BardoBufon = {
		Nombre = "Bardo y Bufón",
		Rol = "Juglar del Caos / Apoyo de Party",
		Descripcion = "Canta para proteger y baila para potenciar a su Party (buffs de 2 min), debilita al enemigo como Bufón y pega con daño físico o mágico según el arma. 30 habilidades.",
		-- (P) Estadísticas provisionales de un híbrido de apoyo (docs/bardo-bufon.md §5).
		Base = stats(105, 120, 5, 9, 9, 8, 0.06),
		PorNivel = stats(11, 9, 0.3, 1.3, 1.3, 1.0, 0),
		MultiplicadorAmenaza = 0.9,
		Barras = 4,
		-- Sus 30 habilidades viven en BardoBufonConfig (docs/bardo-bufon.md).
		Categorias = BardoBufonConfig.Categorias,
		Habilidades = BardoBufonConfig.Habilidades,
	},

	Asesino = {
		Nombre = "Asesino",
		Rol = "Daño de sigilo y utilidad de mazmorra",
		Descripcion = "Letal en ventanas cortas: sigilo, golpes por la espalda, combos y venenos. Abre cerraduras y desarma trampas. 30 habilidades en 4 barras.",
		Base = stats(90, 70, 3, 17, 3, 6, 0.2),
		PorNivel = stats(9, 5, 0.2, 2.6, 0.3, 0.8, 0),
		MultiplicadorAmenaza = 1,
		MultiplicadorEspalda = 1.5,
		UmbralEspalda = AsesinoConfig.Balance.UmbralEspalda,
		Barras = 4,
		-- Sus 30 habilidades viven en AsesinoConfig, como las del Chatarrero.
		-- Las cuatro de antes (Punalada, Veneno, Sombras, Ejecucion) salieron:
		-- ver docs/asesino.md, sección 3.3.
		Categorias = AsesinoConfig.Categorias,
		Habilidades = AsesinoConfig.Habilidades,
	},

	Healer = {
		Nombre = "Sanador",
		Rol = "Sanador",
		Descripcion = "Restaura vida, purifica, protege y resucita a su Party. No restaura maná: lo gasta como cualquier clase mágica.",
		Base = stats(85, 160, 6, 4, 16, 6, 0.05),
		PorNivel = stats(9, 12, 0.35, 0.3, 2.8, 0.8, 0),
		MultiplicadorAmenaza = 1,
		Barras = 4,
		Categorias = HealerConfig.Categorias,
		Habilidades = HealerConfig.Habilidades,
	},

	Druida = {
		Nombre = "Druida",
		Rol = "Sanador de la naturaleza",
		Descripcion = "Curaciones sostenidas y raíces que inmovilizan.",
		Base = stats(100, 130, 5, 8, 14, 8, 0.07),
		PorNivel = stats(11, 10, 0.3, 1, 2.4, 1, 0),
		MultiplicadorAmenaza = 1,
		Habilidades = {
			{
				Id = "Espinas",
				Nombre = "Espinas",
				Descripcion = "Lanza espinas al enemigo.",
				CostoMana = 3,
				Cooldown = 1.5,
				Rango = 35,
				TiempoCasteo = 0,
				Objetivo = "Enemigo",
				Efectos = { { Tipo = "Danio", Escuela = "Magico", Base = 9, Escala = "Poder", Factor = 0.7 } },
			},
			{
				Id = "Rejuvenecer",
				Nombre = "Rejuvenecer",
				Descripcion = "Curación cada 2 s durante 12 s.",
				CostoMana = 15,
				Cooldown = 5,
				Rango = 40,
				TiempoCasteo = 0,
				Objetivo = "Aliado",
				Efectos = { { Tipo = "CuraTiempo", Base = 7, Factor = 0.45, Duracion = 12, Intervalo = 2 } },
			},
			{
				Id = "Raices",
				Nombre = "Raíces",
				Descripcion = "Atrapa al enemigo 2.5 s.",
				CostoMana = 20,
				Cooldown = 12,
				Rango = 35,
				TiempoCasteo = 0,
				Objetivo = "Enemigo",
				Efectos = {
					{ Tipo = "Aturdir", Duracion = 2.5 },
					{ Tipo = "Danio", Escuela = "Magico", Base = 6, Escala = "Poder", Factor = 0.4 },
				},
			},
			{
				Id = "Florecer",
				Nombre = "Florecer",
				Descripcion = "Cura directa más curación sostenida.",
				CostoMana = 30,
				Cooldown = 10,
				Rango = 40,
				TiempoCasteo = 0,
				Objetivo = "Aliado",
				Efectos = {
					{ Tipo = "Cura", Base = 30, Factor = 1.5 },
					{ Tipo = "CuraTiempo", Base = 4, Factor = 0.2, Duracion = 8, Intervalo = 2 },
				},
			},
		},
	},

	Buffer = {
		Nombre = "Buffer",
		Rol = "Apoyo",
		Descripcion = "Auras que potencian a todo el grupo.",
		Base = stats(105, 120, 5, 8, 12, 9, 0.06),
		PorNivel = stats(11, 9, 0.3, 1, 2, 1.1, 0),
		MultiplicadorAmenaza = 1,
		Habilidades = {
			{
				Id = "GolpeRunico",
				Nombre = "Golpe Rúnico",
				Descripcion = "Ataque mágico básico.",
				CostoMana = 3,
				Cooldown = 1.5,
				Rango = 30,
				TiempoCasteo = 0,
				Objetivo = "Enemigo",
				Efectos = { { Tipo = "Danio", Escuela = "Magico", Base = 9, Escala = "Poder", Factor = 0.7 } },
			},
			{
				Id = "AuraFuerza",
				Nombre = "Aura de Fuerza",
				Descripcion = "+20% de ataque al grupo cercano durante 12 s.",
				CostoMana = 25,
				Cooldown = 20,
				Rango = 0,
				TiempoCasteo = 0,
				Objetivo = "AreaAliados",
				Centro = "Propio",
				Radio = 25,
				Efectos = { { Tipo = "Aura", Stat = "Ataque", Porcentaje = 20, Duracion = 12 } },
			},
			{
				Id = "AuraProteccion",
				Nombre = "Aura de Protección",
				Descripcion = "+25% de defensa al grupo cercano durante 12 s.",
				CostoMana = 25,
				Cooldown = 20,
				Rango = 0,
				TiempoCasteo = 0,
				Objetivo = "AreaAliados",
				Centro = "Propio",
				Radio = 25,
				Efectos = { { Tipo = "Aura", Stat = "Defensa", Porcentaje = 25, Duracion = 12 } },
			},
			{
				Id = "Inspiracion",
				Nombre = "Inspiración",
				Descripcion = "+30% de poder y una pequeña cura al grupo cercano.",
				CostoMana = 40,
				Cooldown = 30,
				Rango = 0,
				TiempoCasteo = 0,
				Objetivo = "AreaAliados",
				Centro = "Propio",
				Radio = 25,
				Efectos = {
					{ Tipo = "Aura", Stat = "Poder", Porcentaje = 30, Duracion = 10 },
					{ Tipo = "Cura", Base = 10, Factor = 0.5 },
				},
			},
		},
	},
}

-- Novena clase: sus 30 habilidades viven en ChatarreroConfig.
Clases.Chatarrero = {
	Nombre = "Chatarrero",
	Rol = "Saqueador y artesano",
	Descripcion = "Marca monstruos para sacarles materiales, despliega yunques, trampas y torretas. 30 habilidades en 4 barras.",
	Base = stats(130, 100, 4, 11, 4, 14, 0.06),
	PorNivel = stats(15, 2, 0.05, 1.6, 0.4, 1.8, 0),
	MultiplicadorAmenaza = 0.7, -- baja amenaza
	Recurso = "Stamina",
	ColorRecurso = Color3.fromRGB(230, 190, 50),
	Barras = 4,
	Categorias = ChatarreroConfig.Categorias,
	Habilidades = ChatarreroConfig.Habilidades,
}

-- Duodécima clase: el Mago Elemental (MagoElementalConfig). Independiente del
-- Mago tradicional, que no cambia.
Clases.MagoElemental = {
	Nombre = "Mago Elemental",
	Rol = "Maestro de los Ocho Elementos",
	Descripcion = "Peregrino de los Templos: se consagra a uno de ocho elementos en su templo y usa sus diez habilidades sin equiparlas.",
	Base = stats(95, 160, 6, 5, 16, 6, 0.07),
	PorNivel = stats(10, 12, 0.35, 0.4, 2.6, 0.8, 0),
	MultiplicadorAmenaza = 1,
	Recurso = "Maná",
	Barras = 4,
	Categorias = MagoElementalConfig.Categorias,
	Elemental = true,
	Habilidades = MagoElementalConfig.Habilidades,
}

-- Decimotercera clase: el Paladín (PaladinConfig). 30 habilidades de
-- protección, sin daño ofensivo; recurso común (maná) más Cargas de Fe 0..5
-- que administra PaladinManager.
Clases.Paladin = {
	Nombre = "Paladín",
	Rol = "El Protector Absoluto",
	Descripcion = "Protege a su Party con escudos, mitigación, redirección, curas, purificación y resurrecciones. No hace daño.",
	Base = stats(150, 120, 4, 9, 10, 18, 0.05),
	PorNivel = stats(17, 8, 0.25, 1.2, 1.4, 2.3, 0),
	MultiplicadorAmenaza = 1.5,
	Recurso = "Maná",
	Barras = 4,
	Categorias = PaladinConfig.Categorias,
	Habilidades = PaladinConfig.Habilidades,
}

-- Decimocuarta clase: el Geómetra (GeometraConfig, docs/geometra.md). 30
-- habilidades sobre nodos, aristas y figuras reales que administra
-- GeometraManager. Híbrido: la runa (arma del perfil) decide si escala con
-- Ataque (física) o con Poder (mágica); por eso los dos van parejos y por
-- debajo de las clases puras de cada escuela.
Clases.Geometra = {
	Nombre = "Geómetra",
	Rol = "Arquitecto Arcano / Maestro de Vectores",
	Descripcion = "Construye nodos, aristas y figuras que cambian el combate: dañan, protegen, retienen, desplazan y hasta resucitan.",
	Base = stats(105, 130, 5, 11, 11, 8, 0.08),
	PorNivel = stats(11, 9, 0.3, 1.8, 1.8, 1.0, 0),
	MultiplicadorAmenaza = 1,
	Recurso = "Maná",
	Barras = 4,
	Categorias = GeometraConfig.Categorias,
	Habilidades = GeometraConfig.Habilidades,
}

-- Decimoquinta clase: el Arcanista (ArcanistaConfig, docs/arcanista.md).
-- Soporte arcano de maná: transferencia individual, curación secundaria,
-- tres ataques individuales y control de un objetivo. Regeneración de maná
-- estándar, sin bonus de clase (decisión firme del 22/12): la misma base y
-- crecimiento de maná que las demás clases mágicas.
Clases.Arcanista = {
	Nombre = "Arcanista",
	Rol = "Soporte Arcano de Maná",
	Descripcion = "Transfiere maná a cualquier jugador, cura en segundo plano, controla a un enemigo y ataca con proyectiles de su afinidad.",
	Base = stats(95, 150, 5, 4, 14, 6, 0.05),
	PorNivel = stats(10, 12, 0.3, 0.3, 2.4, 0.8, 0),
	MultiplicadorAmenaza = 1,
	Recurso = "Maná",
	Barras = 4,
	Categorias = ArcanistaConfig.Categorias,
	Habilidades = ArcanistaConfig.Habilidades,
}

-- Decimosexta clase: el Chamán (ChamanConfig, docs/chaman.md). Control,
-- maldiciones y tótems destructibles; no es DPS, no cura ni da maná. Maná
-- y regeneración estándar de las clases mágicas, sin bonus de clase.
Clases.Chaman = {
	Nombre = "Chamán",
	Rol = "Maestro de Maldiciones",
	Descripcion = "Maldice, controla y debilita con tótems destructibles. Protege a su Party sin curar: el daño que sus maldiciones evitan se vuelve escudo.",
	Base = stats(100, 150, 5, 5, 12, 6, 0.05),
	PorNivel = stats(10, 12, 0.3, 0.35, 2.2, 0.8, 0),
	MultiplicadorAmenaza = 1,
	Recurso = "Maná",
	Barras = 4,
	Categorias = ChamanConfig.Categorias,
	Habilidades = ChamanConfig.Habilidades,
}

local ClassConfig = {
	Clases = Clases,
	-- Orden de presentación en el selector.
	Orden = {
		"Tanque",
		"Guerrero",
		"Mago",
		"Arquero",
		"Asesino",
		"Healer",
		"Druida",
		"Buffer",
		"Chatarrero",
		"Summoner",
		"BardoBufon",
		"MagoElemental",
		"Paladin",
		"Geometra",
		"Arcanista",
		"Chaman",
	},
	-- Cooldowns desde este valor (segundos) sobreviven a morir y a desconectarse.
	CooldownLargo = 60,
	-- Stats de quien todavía no eligió clase.
	SinClase = {
		Base = stats(100, 50, 2, 8, 6, 6, 0.05),
		PorNivel = stats(10, 5, 0.1, 1, 1, 1, 0),
	},
	GCD = 0.8, -- bloqueo global tras cada habilidad (estado Attacking)
	-- Piso del bloqueo global y de las recargas de ataque aceleradas (Danza de
	-- Sombras): el límite de ataques por segundo. Nada baja de acá.
	GCDMinimo = 0.4,
	-- Tope de la suma de reducciones de defensa (auras negativas), en %:
	-- ninguna combinación de debuffs deja una defensa por debajo del 20 %.
	-- Lo pidió el Dominio del Abismo del Summoner (−70 %); vale para todos.
	ReduccionDefensaMaxima = 80,
	-- Auras de porcentaje idénticas de fuentes distintas (el Pulso de Vigor o el
	-- Aura de Égida de varios Summoners): cuenta solo la mayor. Aprobado por el
	-- dueño el 12/12. Delimitado a SummonerConfig.AurasNoAcumulables: las
	-- auras de las demás clases se suman como siempre (AcumulacionAuras).
	PoliticaAurasRepetidas = "MayorPorEfecto",
	ToleranciaRango = 4, -- studs extra por latencia
	-- Modo apuntado (mira): habilidades "Enemigo" con este rango o menos son
	-- cuerpo a cuerpo y pegan a todo lo que haya en un cono hacia adelante.
	RangoCuerpoACuerpo = 10,
	MedioAnguloCono = 60, -- grados a cada lado de la mira
	ToleranciaMira = 4, -- studs de distancia a la línea de la mira (ayuda a apuntar)
	MovimientoMaxCasteo = 2.5, -- studs: moverse más cancela el casteo
	VentanaParry = 0.5,
	CooldownParry = 3,
	AturdimientoParry = 1.5,
	InmunidadAturdir = 3, -- segundos de inmunidad tras terminar un aturdimiento
	MultiplicadorCritico = 1.5,
	RegenVidaFueraCombate = 0.02, -- fracción de vida máxima por segundo
	SegundosParaFueraDeCombate = 6,
	-- Esquiva (solo golpes físicos directos): base por clase + Agilidad del
	-- equipo (0,3% por punto). Tope 30%. Muestra "¡ESQUIVADO!".
	EsquivaBase = 0.03,
	EsquivaPorClase = { Asesino = 0.08, Arquero = 0.06, Druida = 0.04 } :: { [string]: number },
	EsquivaPorAgilidad = 0.003,
	EsquivaMaxima = 0.3,
	EsquivaEnemigos = 0.02,
	-- Fallo: atacar a alguien de más nivel puede fallar (4% por nivel de
	-- diferencia, tope 25%). Muestra "¡FALLO!".
	FalloPorNivel = 0.04,
	FalloMaximo = 0.25,
	-- Backstab de las clases que no declaran el suyo.
	UmbralEspalda = -0.5,
	-- Percepción de la IA frente a cualquier oculto, de cualquier clase (el
	-- Vanish del Asesino, la Bomba de Humo del Chatarrero). Un NPC detecta a un
	-- invisible solo si lo tiene adelante, dentro del radio y con línea de
	-- visión: por la espalda no detecta nunca, que es lo que hace posible el
	-- Backstab. Antes un invisible era indetectable del todo.
	DeteccionSigilo = {
		Radio = 6, -- studs, NPC comunes
		RadioElite = 9,
		RadioJefe = 14,
		MedioAngulo = 60, -- grados a cada lado del frente: 120° de visión
		MedioAnguloJefe = 90, -- los jefes ven 180°
		FactorAlerta = 1.5, -- un NPC que ya está peleando ve más lejos
		-- TrueSight: la percepción especial de los Raid Bosses (atributo
		-- `TrueSight` del modelo; RaidBloxConfig puede apagarlo por jefe). Ve
		-- también lo indetectable (Vanish), con este radio y este ángulo.
		TrueSight = { Radio = 18, MedioAngulo = 120 },
	},
	-- Ceguera: probabilidad de que falle un golpe directo de alguien cegado.
	FalloCeguera = 0.75,
	-- Jefes y Raid Bosses (atributo `Rango`): duración de la ceguera y del
	-- silencio con regla de jefe. El aturdimiento usa ReduccionAturdir, aparte.
	ReduccionControlJefe = 0.5,
	-- Tope de la probabilidad de crítico: el de las estadísticas y el de los
	-- bonos temporales (Instinto Asesino no lo salta).
	CriticoMaximo = 0.75,
	-- Tope de la esquiva contando bonos temporales (Postura Evasiva, +20). La
	-- esquiva de las estadísticas sigue topada en EsquivaMaxima (0.3): sin este
	-- segundo tope, un personaje ágil no ganaría nada con la postura.
	EsquivaMaximaTemporal = 0.5,
}

------------------------------------------------------------------------
-- Clave de vista (Mago Elemental)
------------------------------------------------------------------------
-- Las clases elementales no tienen UN catálogo usable, sino uno por elemento.
-- Lo que la interfaz y las barras necesitan saber se pide con una clave
-- "Clase/ELEMENTO" (p. ej. "MagoElemental/FIRE"). Para las demás clases la
-- clave es la clase misma: nada cambia para ellas.

local SEPARADOR_VISTA = "/"

-- Clave de vista de una clase con su elemento consagrado. Una clase
-- elemental sin elemento (o con uno inválido) devuelve la clase sola, que no
-- tiene ninguna habilidad disponible.
function ClassConfig.ClaveVista(claseId: string?, elemento: unknown): string?
	local def = if claseId then Clases[claseId] else nil
	if not def then
		return claseId
	end
	if def.Elemental and MagoElementalConfig.EsElemento(elemento) then
		return (claseId :: string) .. SEPARADOR_VISTA .. (elemento :: string)
	end
	return claseId
end

-- Separa una clave de vista: (clase, elemento?). Una clave mal formada o de
-- un elemento desconocido devuelve (nil, nil).
function ClassConfig.LeerVista(clave: string?): (string?, string?)
	if typeof(clave) ~= "string" then
		return nil, nil
	end
	local s = clave :: string
	local i = string.find(s, SEPARADOR_VISTA, 1, true)
	if not i then
		return s, nil
	end
	local clase = string.sub(s, 1, i - 1)
	local elemento = string.sub(s, i + 1)
	local def = Clases[clase]
	if not def or not def.Elemental or not MagoElementalConfig.EsElemento(elemento) then
		return nil, nil
	end
	return clase, elemento
end

-- Habilidades de la vista: el catálogo de la clase o, en una clase
-- elemental, solo las del elemento (ninguna sin elemento).
function ClassConfig.HabilidadesVista(clave: string?): { Habilidad }
	local clase, elemento = ClassConfig.LeerVista(clave)
	local def = if clase then Clases[clase] else nil
	if not def then
		return {}
	end
	if not def.Elemental then
		return def.Habilidades
	end
	local salida: { Habilidad } = {}
	if elemento then
		for _, h in def.Habilidades do
			if h.ElementId == elemento then
				table.insert(salida, h)
			end
		end
	end
	return salida
end

-- Distribución visual inicial (4 tarjetas por categoría), no lista de
-- habilidades equipadas. Las 30 habilidades de la clase siguen disponibles
-- aunque no tengan una tarjeta visible; este default solo llena el HUD.
-- Mago Elemental (clave "MagoElemental/FIRE"): 4/3/2/1 tarjetas de su
-- elemento y seis huecos libres en la barra principal.
function ClassConfig.BarrasPorDefecto(claseId: string?): { string }
	local clase = ClassConfig.LeerVista(claseId)
	local def = if clase then Clases[clase] else nil
	if not def or def.BarrasDerivadas then
		return {} -- barras derivadas en sesión: no hay lista por defecto
	end
	local lista: { string } = {}
	local cuenta: { [number]: number } = {}
	for _, h in ClassConfig.HabilidadesVista(claseId) do
		local cat = h.Categoria or 1
		if (cuenta[cat] or 0) < 4 then
			cuenta[cat] = (cuenta[cat] or 0) + 1
			table.insert(lista, h.Id)
		end
	end
	return lista
end

-- Cuántas casillas visuales iniciales se muestran por categoría.
-- No es límite de ejecución ni de disponibilidad del catálogo.
ClassConfig.RanurasPorBarra = 4

-- Todas las habilidades personales del catálogo válido de la clase están
-- disponibles sin equipamiento manual. El selector del Summoner y las
-- habilidades de su entidad invocada siguen autorizándose por el estado de
-- esa invocación, no por este catálogo personal. No se lee el loadout antiguo
-- (Barras/BarrasPorClase); permanece en el perfil solo por compatibilidad.
-- Mago Elemental: con la clave de vista "MagoElemental/ELEMENTO" devuelve las
-- diez de ese elemento; con la clase sola, ninguna. La autorización real la
-- vuelve a hacer el servidor con el elemento del perfil (ReglasElementales).
function ClassConfig.HabilidadesDisponibles(claseId: string?): { string }
	local clase = ClassConfig.LeerVista(claseId)
	local def = if clase then Clases[clase] else nil
	if not def or def.BarrasDerivadas then
		return {}
	end
	local salida: { string } = {}
	for _, h in ClassConfig.HabilidadesVista(claseId) do
		if not h.Selector then
			table.insert(salida, h.Id)
		end
	end
	return salida
end

-- API de compatibilidad: los llamadores históricos siguen usando BarrasDe,
-- pero ya no hay selección ni un máximo de cuatro habilidades por categoría.
-- Los argumentos antiguos se ignoran expresamente y no conceden habilidades
-- de otras clases ni restringen habilidades del catálogo actual.
function ClassConfig.BarrasDe(claseId: string?, _porClase: { [string]: { string } }?, _legado: { string }?): { string }
	return ClassConfig.HabilidadesDisponibles(claseId)
end

-- Las barras de la clase, o una lista vacía si no usa barras.
function ClassConfig.Categorias(claseId: string?): { { Nombre: string, Recarga: string } }
	local clase = ClassConfig.LeerVista(claseId)
	local def = if clase then Clases[clase] else nil
	return (if def then def.Categorias else nil) or {}
end

return ClassConfig
