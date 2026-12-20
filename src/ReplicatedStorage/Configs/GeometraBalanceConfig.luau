--!strict
-- GeometraBalanceConfig: TODOS los números del Geómetra (docs/geometra.md).
-- Provisionales: ninguno fue aprobado como balance definitivo. Cambiarlos no
-- toca código; las pruebas leen de acá (nunca se ajustan para pasar).
--
-- Cada habilidad tiene una ficha con lo común (maná, recarga, casteo, rango,
-- radio) y, si cambia con la runa, una variante Fisico (runa PHYSICAL, escala
-- con Ataque) y otra Magico (runa MAGICAL, escala con Poder). El daño pasa
-- SIEMPRE por la fórmula del motor (Base + Factor × estadística, defensa,
-- crítico, escudos): acá solo están sus parámetros.

export type Danio = { Base: number, Factor: number }
export type Sangrado = { Base: number, Factor: number, Duracion: number, Intervalo: number }
export type Reduccion = { Porcentaje: number, Duracion: number }
export type Escudo = { Base: number, Factor: number, Duracion: number }

export type Variante = {
	Danio: Danio?,
	Sangrado: Sangrado?,
	Ralentizar: { Porcentaje: number, Duracion: number }?,
	Inmovilizar: number?,
	Aturdir: number?,
	Silenciar: number?,
	Interrumpir: boolean?,
	-- Reducción del daño recibido de la escuela de la runa.
	Reduccion: Reduccion?,
	Escudo: Escudo?,
	-- Debilitar la defensa del objetivo contra la escuela de la runa (%).
	Debilitar: Reduccion?,
	Distancia: number?,
	Desvios: number?,
	Reserva: { Base: number, Factor: number, Ambas: boolean }?,
	AtaquesFactor: number?, -- < 1: los ataques recargan más rápido
	Casteo: number?, -- % de velocidad de casteo
	Potencia: number?, -- +% de daño de la escuela (transformaciones)
	Atraccion: number?, -- studs por pulso hacia el centro (no jefes)
	RangoExtra: number?,
}

export type Figura = {
	-- Forma exigida; nil = cualquiera de las tres.
	Forma: string?,
	Convexa: boolean,
	-- Consume (la figura desaparece) o la ocupa mientras dura el efecto.
	Consume: boolean,
}

export type Campo = {
	Duracion: number,
	Intervalo: number,
	MaxObjetivos: number,
	MaxPulsosPorObjetivo: number,
}

export type Ficha = {
	Mana: number,
	Cooldown: number,
	Casteo: number,
	Rango: number,
	Radio: number?,
	Duracion: number?,
	MaxObjetivos: number?,
	Fisico: Variante?,
	Magico: Variante?,
	Figura: Figura?,
	Campo: Campo?,
	-- Habilidad que exige una figura cuyo modo fija la runa del efecto.
	ModoDeFigura: boolean?,
	Extra: { [string]: any }?,
}

local B = {}

-- Límites del plano por personaje. Las transformaciones (025, 030) los
-- multiplican por `FactorLimites` sin pasar jamás de `Tope`.
B.Limites = {
	Nodos = 12,
	Figuras = 2,
	Aristas = 18,
	Tope = { Nodos = 18, Figuras = 3, Aristas = 27 },
	Estructuras = 3, -- muros vivos por Geómetra
	Campos = 2, -- campos (zonas poligonales) vivos por Geómetra
}

B.Colocacion = {
	Rango = 35, -- studs del Geómetra al punto
	LargoArista = 40, -- arista más larga
	DuracionNodo = 45, -- s
	SueloMax = 6, -- studs de búsqueda del suelo bajo el punto
	LimiteMapa = 20000, -- |coordenada| máxima aceptada
	Puerta = 6, -- studs mínimos a una puerta
	AlturaContencion = 8, -- banda de altura para estar «dentro» de una figura
	NodoSobreSuelo = 1.5, -- altura del nodo sobre la superficie
}

-- Tolerancias de ReglasGeometria.ValidarPoligono.
B.Geometria = {
	Epsilon = 0.05,
	LadoMin = 3,
	LadoMax = 40,
	AreaMin = 12,
	AreaMax = 1400,
	DesnivelMax = 6,
	SenoMin = 0.12,
}

-- Construcción rápida: polígonos regulares alrededor del punto elegido.
-- Cuesta EXACTAMENTE lo mismo que la manual equivalente: N Puntos de Anclaje
-- (001) y N Conexiones de Vértices (004), con sus recargas.
B.Rapida = {
	Radio = { Triangulo = 7, Cuadrilatero = 7, Hexagono = 8 },
	RadioMin = 5,
	RadioMax = 12,
	VentanaSolicitud = 30, -- s que se recuerda un id de solicitud (no se repite)
}

B.Movil = {
	Velocidad = 16, -- studs/s como mucho
	Frecuencia = 5, -- actualizaciones por segundo (solo nodos móviles)
	Separacion = 6, -- studs detrás del Geómetra
	Duracion = 20,
}

-- Lectura del Plano (008): utilidad concreta y acotada a la construcción.
B.Lectura = { Duracion = 8, Usos = 3, RangoExtra = 10, LargoExtra = 8 }

B.Topes = {
	Reduccion = 40, -- % de reducción de daño del Geómetra sobre un objetivo, por escuela
	Debilitar = 30, -- % de defensa quitada por escuela
	Potencia = 0.3, -- +% de daño de transformaciones
	FactorLimites = 1.5,
}

B.Fichas = {
	-- I · 2–3 s
	GEOMETER_001 = { Mana = 8, Cooldown = 2, Casteo = 0, Rango = 35 },
	GEOMETER_002 = {
		Mana = 12,
		Cooldown = 2,
		Casteo = 0,
		Rango = 30,
		MaxObjetivos = 3,
		Fisico = { Danio = { Base = 14, Factor = 1.0 } },
		Magico = { Danio = { Base = 14, Factor = 1.0 } },
		Extra = { AnchoLinea = 2.5, BonoNodo = 0.2 },
	},
	GEOMETER_003 = {
		Mana = 10,
		Cooldown = 3,
		Casteo = 0,
		Rango = 18,
		Fisico = { Distancia = 14, Reduccion = { Porcentaje = 15, Duracion = 2 } },
		Magico = { Distancia = 18 },
	},
	GEOMETER_004 = { Mana = 6, Cooldown = 2, Casteo = 0, Rango = 40 },
	GEOMETER_005 = {
		Mana = 10,
		Cooldown = 2,
		Casteo = 0,
		Rango = 8,
		Fisico = {
			Danio = { Base = 10, Factor = 1.1 },
			Sangrado = { Base = 3, Factor = 0.15, Duracion = 6, Intervalo = 1.5 },
		},
		Magico = { Danio = { Base = 10, Factor = 1.1 }, Ralentizar = { Porcentaje = 30, Duracion = 2 } },
	},
	GEOMETER_006 = {
		Mana = 14,
		Cooldown = 3,
		Casteo = 0,
		Rango = 0,
		Fisico = { Reduccion = { Porcentaje = 20, Duracion = 6 } },
		Magico = { Reduccion = { Porcentaje = 15, Duracion = 6 }, Escudo = { Base = 15, Factor = 0.5, Duracion = 6 } },
	},
	GEOMETER_007 = {
		Mana = 12,
		Cooldown = 3,
		Casteo = 0,
		Rango = 20,
		Fisico = { Distancia = 8 },
		Magico = { Distancia = 8 },
	},
	GEOMETER_008 = { Mana = 10, Cooldown = 3, Casteo = 0, Rango = 0 },

	-- II · 120 s exactos
	GEOMETER_009 = {
		Mana = 35,
		Cooldown = 120,
		Casteo = 0,
		Rango = 45,
		MaxObjetivos = 8,
		Figura = { Forma = "Triangulo", Convexa = false, Consume = true },
		ModoDeFigura = true,
		Fisico = {
			Danio = { Base = 40, Factor = 1.8 },
			Sangrado = { Base = 5, Factor = 0.25, Duracion = 6, Intervalo = 1.5 },
		},
		Magico = { Danio = { Base = 40, Factor = 1.8 }, Inmovilizar = 1.5 },
	},
	GEOMETER_010 = {
		Mana = 30,
		Cooldown = 120,
		Casteo = 0,
		Rango = 40,
		Fisico = {},
		Magico = {},
		Extra = { Alto = 7, Grosor = 1.5, LargoMax = 24, DuracionFisico = 12, DuracionMagico = 10 },
	},
	GEOMETER_011 = {
		Mana = 40,
		Cooldown = 120,
		Casteo = 0,
		Rango = 45,
		Figura = { Forma = "Cuadrilatero", Convexa = false, Consume = false },
		ModoDeFigura = true,
		Campo = { Duracion = 10, Intervalo = 1, MaxObjetivos = 5, MaxPulsosPorObjetivo = 10 },
		Fisico = { Reduccion = { Porcentaje = 25, Duracion = 1.5 } },
		Magico = {
			Reduccion = { Porcentaje = 20, Duracion = 1.5 },
			Escudo = { Base = 30, Factor = 0.8, Duracion = 10 },
		},
	},
	GEOMETER_012 = {
		Mana = 30,
		Cooldown = 120,
		Casteo = 0,
		Rango = 25,
		Fisico = { Inmovilizar = 3 },
		Magico = { Aturdir = 1.5 },
	},
	GEOMETER_013 = {
		Mana = 35,
		Cooldown = 120,
		Casteo = 0,
		Rango = 40,
		Radio = 6,
		MaxObjetivos = 5,
		Fisico = {
			Danio = { Base = 30, Factor = 1.4 },
			Sangrado = { Base = 4, Factor = 0.2, Duracion = 6, Intervalo = 1.5 },
		},
		Magico = { Danio = { Base = 30, Factor = 1.4 }, Silenciar = 1 },
		Extra = { MaxIntersecciones = 2 },
	},
	GEOMETER_014 = {
		Mana = 30,
		Cooldown = 120,
		Casteo = 0,
		Rango = 30,
		Fisico = { Debilitar = { Porcentaje = 20, Duracion = 10 } },
		Magico = { Debilitar = { Porcentaje = 20, Duracion = 10 } },
	},
	GEOMETER_015 = {
		Mana = 30,
		Cooldown = 120,
		Casteo = 0,
		Rango = 45,
		Fisico = { Reduccion = { Porcentaje = 20, Duracion = 3 } },
		Magico = { RangoExtra = 10 },
		Extra = { Acercamiento = 4 },
	},
	GEOMETER_016 = {
		Mana = 40,
		Cooldown = 120,
		Casteo = 0,
		Rango = 45,
		Campo = { Duracion = 10, Intervalo = 1, MaxObjetivos = 6, MaxPulsosPorObjetivo = 10 },
		Fisico = { Reduccion = { Porcentaje = 20, Duracion = 1.5 } },
		Magico = { Reduccion = { Porcentaje = 20, Duracion = 1.5 }, Ralentizar = { Porcentaje = 25, Duracion = 1.5 } },
		Extra = { Angulo = 8, SepMin = 4, SepMax = 20, SolapeMin = 4 },
	},

	-- III · 600 s exactos
	GEOMETER_017 = {
		Mana = 70,
		Cooldown = 600,
		Casteo = 0,
		Rango = 45,
		Figura = { Forma = "Hexagono", Convexa = false, Consume = false },
		ModoDeFigura = true,
		Campo = { Duracion = 12, Intervalo = 1, MaxObjetivos = 8, MaxPulsosPorObjetivo = 12 },
		Fisico = { Danio = { Base = 12, Factor = 0.5 } },
		Magico = {
			Danio = { Base = 8, Factor = 0.35 },
			Ralentizar = { Porcentaje = 35, Duracion = 1.5 },
			Debilitar = { Porcentaje = 10, Duracion = 2 },
		},
	},
	GEOMETER_018 = {
		Mana = 60,
		Cooldown = 600,
		Casteo = 0,
		Rango = 35,
		Radio = 10,
		MaxObjetivos = 10,
		Fisico = {
			Danio = { Base = 50, Factor = 2.0 },
			Sangrado = { Base = 6, Factor = 0.3, Duracion = 6, Intervalo = 1.5 },
		},
		Magico = { Danio = { Base = 50, Factor = 2.0 }, Ralentizar = { Porcentaje = 40, Duracion = 4 } },
	},
	GEOMETER_019 = {
		Mana = 65,
		Cooldown = 600,
		Casteo = 0,
		Rango = 45,
		Figura = { Convexa = false, Consume = false },
		ModoDeFigura = true,
		Campo = { Duracion = 6, Intervalo = 1, MaxObjetivos = 8, MaxPulsosPorObjetivo = 6 },
		Fisico = { Inmovilizar = 1.2 },
		Magico = { Ralentizar = { Porcentaje = 60, Duracion = 1.5 }, Interrumpir = true },
		Extra = { TopeControl = 4 }, -- s de control total por objetivo y activación
	},
	GEOMETER_020 = {
		Mana = 70,
		Cooldown = 600,
		Casteo = 0,
		Rango = 0,
		Radio = 14,
		Duracion = 12,
		MaxObjetivos = 5,
		Fisico = { Reduccion = { Porcentaje = 20, Duracion = 12 } },
		Magico = { Escudo = { Base = 60, Factor = 1.2, Duracion = 12 } },
	},
	GEOMETER_021 = {
		Mana = 60,
		Cooldown = 600,
		Casteo = 0,
		Rango = 0,
		Radio = 16,
		Duracion = 12,
		Fisico = { Desvios = 6 },
		Magico = { Desvios = 8 },
	},
	GEOMETER_022 = {
		Mana = 75,
		Cooldown = 600,
		Casteo = 0,
		Rango = 45,
		Figura = { Forma = "Hexagono", Convexa = true, Consume = false },
		ModoDeFigura = true,
		Campo = { Duracion = 8, Intervalo = 1, MaxObjetivos = 8, MaxPulsosPorObjetivo = 8 },
		Fisico = { Inmovilizar = 2, Ralentizar = { Porcentaje = 30, Duracion = 1.5 } },
		Magico = { Atraccion = 3, Ralentizar = { Porcentaje = 40, Duracion = 1.5 } },
		Extra = { AtraccionTotal = 12 },
	},
	GEOMETER_023 = {
		Mana = 60,
		Cooldown = 600,
		Casteo = 0,
		Rango = 30,
		Duracion = 15,
		Fisico = { Reserva = { Base = 80, Factor = 1.2, Ambas = false } },
		Magico = { Reserva = { Base = 60, Factor = 1.0, Ambas = true } },
		Extra = { DistanciaMax = 40 },
	},
	GEOMETER_024 = {
		Mana = 55,
		Cooldown = 600,
		Casteo = 0,
		Rango = 0,
		Duracion = 10,
		Fisico = { AtaquesFactor = 0.75 },
		Magico = { Casteo = 30 },
	},

	-- IV · 1200 s exactos
	GEOMETER_025 = {
		Mana = 100,
		Cooldown = 1200,
		Casteo = 0,
		Rango = 0,
		Duracion = 20,
		Fisico = { Potencia = 0.2 },
		Magico = { Potencia = 0.1, Reduccion = { Porcentaje = 15, Duracion = 20 } },
		Extra = { FactorLimites = 1.5, RangoExtra = 8 },
	},
	GEOMETER_026 = {
		Mana = 110,
		Cooldown = 1200,
		Casteo = 0,
		Rango = 45,
		MaxObjetivos = 12,
		Figura = { Convexa = false, Consume = true },
		ModoDeFigura = true,
		Fisico = {
			Danio = { Base = 60, Factor = 2.2 },
			Sangrado = { Base = 8, Factor = 0.35, Duracion = 8, Intervalo = 2 },
		},
		Magico = { Danio = { Base = 60, Factor = 2.2 }, Ralentizar = { Porcentaje = 50, Duracion = 4 } },
		Extra = { Multiplicador = { Triangulo = 1.5, Cuadrilatero = 2, Hexagono = 2.8 } },
	},
	GEOMETER_027 = {
		Mana = 120,
		Cooldown = 1200,
		Casteo = 3,
		Rango = 45,
		Figura = { Forma = "Hexagono", Convexa = true, Consume = true },
		Extra = { Max = 3, Vida = 0.4, Recurso = 0.3, Margen = 4, Reserva = 4, Ventana = 120 },
	},
	GEOMETER_028 = {
		Mana = 120,
		Cooldown = 1200,
		Casteo = 0,
		Rango = 0,
		Radio = 18,
		Campo = { Duracion = 15, Intervalo = 1, MaxObjetivos = 10, MaxPulsosPorObjetivo = 15 },
		Fisico = { Danio = { Base = 15, Factor = 0.6 }, Inmovilizar = 2 },
		Magico = { Danio = { Base = 8, Factor = 0.3 }, Ralentizar = { Porcentaje = 50, Duracion = 1.5 }, Aturdir = 1 },
	},
	GEOMETER_029 = {
		Mana = 130,
		Cooldown = 1200,
		Casteo = 0,
		Rango = 45,
		Radio = 10,
		MaxObjetivos = 12,
		Fisico = {
			Danio = { Base = 35, Factor = 1.4 },
			Sangrado = { Base = 5, Factor = 0.25, Duracion = 6, Intervalo = 1.5 },
		},
		Magico = { Danio = { Base = 35, Factor = 1.4 }, Ralentizar = { Porcentaje = 30, Duracion = 3 } },
		Extra = { MaxFiguras = 3, MaxAristas = 8, MaxGolpesPorObjetivo = 3, AnchoLinea = 2.5 },
	},
	GEOMETER_030 = {
		Mana = 140,
		Cooldown = 1200,
		Casteo = 0,
		Rango = 0,
		Radio = 20,
		Duracion = 25,
		Fisico = { Potencia = 0.15, Reduccion = { Porcentaje = 15, Duracion = 25 } },
		Magico = { Potencia = 0.15, Reduccion = { Porcentaje = 15, Duracion = 25 } },
		Extra = { FactorLimites = 1.5, DuracionNodos = 1.5, MaxAliados = 5 },
	},
} :: { [string]: Ficha }

return B
