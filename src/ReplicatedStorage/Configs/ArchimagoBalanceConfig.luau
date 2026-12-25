--!strict
-- ArchimagoBalanceConfig: TODOS los números del Archimago (orden del 25/12,
-- docs/archimago.md). Unidades: segundos, studs, % como porcentaje donde dice
-- «Porcentaje» y como factor donde dice «Factor» (1,75 = +75 %).
--
-- «catálogo»: lo fija la orden y no se cambia para pasar una prueba
-- (categorías, recargas 2–3/120/600/1200, casteos, duraciones, radios,
-- porcentajes y cantidades que el catálogo nombra).
-- «propuesta»: lo que la orden deja abierto (daño, costo, coeficientes,
-- radios y duraciones que no da). Es PROVISIONAL, a medir en Studio. El daño
-- parte de los hechizos del Mago (Proyectil Arcano 10 + 0,9·Poder, Bola de
-- Fuego 30 + 1,8·Poder, Meteoro 40 + 2,2·Poder) para no salirse de su escala.

local B = {}

B.Rango = 40 -- propuesta: alcance de los hechizos a un objetivo
B.Colocacion = 40 -- propuesta: alcance para poner algo en el suelo

-- Recargas de la Categoría I (catálogo: 2–3 s), por hechizo.
B.RecargaCatI = {
	ARCHIMAGO_001 = 2.5,
	ARCHIMAGO_002 = 2.5,
	ARCHIMAGO_003 = 2,
	ARCHIMAGO_004 = 3,
	ARCHIMAGO_005 = 3,
	ARCHIMAGO_006 = 3,
	ARCHIMAGO_007 = 2,
	ARCHIMAGO_008 = 3, -- catálogo: 3 s contados después de completar la meditación
} :: { [string]: number }

-- Casteos (catálogo donde lo nombra; el resto, propuesta).
B.Casteo = {
	ARCHIMAGO_001 = 1, -- catálogo
	ARCHIMAGO_008 = 3, -- catálogo: canal fijo
	ARCHIMAGO_009 = 2.5, -- catálogo
	ARCHIMAGO_010 = 1,
	ARCHIMAGO_011 = 1,
	ARCHIMAGO_013 = 1,
	ARCHIMAGO_017 = 1.5,
	ARCHIMAGO_018 = 1,
	ARCHIMAGO_021 = 1.5,
	ARCHIMAGO_026 = 3,
	ARCHIMAGO_028 = 2,
} :: { [string]: number }

-- Costos de maná (propuesta: crecen con la categoría).
B.Costo = {
	ARCHIMAGO_001 = 12,
	ARCHIMAGO_002 = 10,
	ARCHIMAGO_003 = 8,
	ARCHIMAGO_004 = 5,
	ARCHIMAGO_005 = 8,
	ARCHIMAGO_006 = 10,
	ARCHIMAGO_007 = 9,
	ARCHIMAGO_008 = 0, -- la contrapartida de la meditación es el tiempo
	ARCHIMAGO_009 = 35,
	ARCHIMAGO_010 = 32,
	ARCHIMAGO_011 = 30,
	ARCHIMAGO_012 = 25,
	ARCHIMAGO_013 = 25,
	ARCHIMAGO_014 = 25,
	ARCHIMAGO_015 = 20,
	ARCHIMAGO_016 = 25,
	ARCHIMAGO_017 = 55,
	ARCHIMAGO_018 = 45,
	ARCHIMAGO_019 = 40,
	ARCHIMAGO_020 = 45,
	ARCHIMAGO_021 = 50,
	ARCHIMAGO_022 = 45,
	ARCHIMAGO_023 = 40,
	ARCHIMAGO_024 = 45,
	ARCHIMAGO_025 = 60,
	ARCHIMAGO_026 = 90,
	ARCHIMAGO_027 = 70,
	ARCHIMAGO_028 = 90,
	ARCHIMAGO_029 = 60,
	ARCHIMAGO_030 = 80,
} :: { [string]: number }

-- Proyectiles simulados en el servidor: vuelan a esta velocidad (studs/s) y
-- viven como mucho `VidaMaxima` s. Al llegar se revalida todo.
B.Proyectil = {
	VidaMaxima = 1.5,
	Velocidad = { ARCHIMAGO_001 = 70, ARCHIMAGO_002 = 85, ARCHIMAGO_007 = 60 } :: { [string]: number },
}

-- 001 Descarga de Fuego (propuesta salvo el casteo).
B.Descarga = { Base = 22, Factor = 1.4, Quemadura = { Base = 3, Factor = 0.2, Duracion = 4, Intervalo = 1 } }
-- 002 Flecha de Hielo (catálogo: 20 % de lentitud).
B.Flecha = { Base = 16, Factor = 1.0, Lentitud = 20, DuracionLentitud = 4 }
-- 003 Orbe de Chispa (catálogo: 2 objetivos en total).
B.Orbe = { Base = 14, Factor = 0.8, Total = 2, Radio = 12, Caida = 0.7 }
-- 004 Barrera Arcana: absorbe `Porcentaje` % de cada golpe hasta `Capacidad`,
-- pagando `ManaPorPunto` de maná por punto absorbido (propuesta).
B.Barrera = { Duracion = 8, CapacidadBase = 30, CapacidadFactor = 2, Porcentaje = 60, ManaPorPunto = 0.5 }
-- 005 Teletransporte Corto (catálogo: 8 studs).
B.Blink = { Distancia = 8, Subida = 3, Caida = 6 }
-- 006 Nova de Escarcha Menor (catálogo: 5 studs, congela 1,5 s; sin daño).
B.Nova = { Radio = 5, Congelar = 1.5 }
-- 007 Misil Arcano Rápido (catálogo: exactamente 3).
B.Misil = { Cantidad = 3, Separacion = 0.15, Base = 6, Factor = 0.35 }
-- 008 Meditación (catálogo: 30 % del maná máximo al completar 3 s).
B.Meditacion = { Porcentaje = 30 }

-- 009 Meteorito (catálogo: casteo 2,5 s).
B.Meteorito = { Radio = 9, Aviso = 1, Base = 60, Factor = 2.6 }
-- 010 Ventisca (catálogo: 6 s). Cada pulso suma frío; al llegar al umbral
-- congela UNA vez por objetivo y por ventisca.
B.Ventisca = {
	Duracion = 6,
	Radio = 10,
	Intervalo = 1,
	Base = 6,
	Factor = 0.3,
	Lentitud = 30,
	Umbral = 3,
	Congelar = 1.5,
	MaxObjetivos = 10,
}
-- 011 Cadena de Relámpagos (catálogo: 5 en total).
B.Cadena = { Base = 30, Factor = 1.5, Total = 5, Radio = 14, Caida = 0.8 }
-- 012 Escudo de Llamas (catálogo: 6 s). Menos daño mágico y quemadura a quien
-- te pega cuerpo a cuerpo, como mucho una vez por atacante cada `Intervalo` s.
B.EscudoLlamas = {
	Duracion = 6,
	ReduccionMagica = 20,
	AlcanceCuerpoACuerpo = 10,
	Intervalo = 1,
	Quemadura = { Base = 5, Factor = 0.3, Duracion = 3, Intervalo = 1 },
}
-- 013 Polimorfia (catálogo: 6 s).
B.Polimorfia = { Duracion = 6 }
-- 014 Invisibilidad Arcana (catálogo: 5 s). Los jefes conservan esta parte
-- de la amenaza.
B.Invisibilidad = { Duracion = 5, AmenazaJefe = 0.5 }
-- 015 Pozo de Maná (catálogo: 15 s). % del maná máximo propio por segundo
-- dentro (además de la regeneración normal) y −10 %
-- de recarga a hechizos básicos de la Party dentro, con piso de 2 s.
B.Pozo = { Duracion = 15, Radio = 8, PorcentajePorSegundo = 3, ReduccionRecarga = 10, PisoRecarga = 2 }
-- 016 Onda de Choque (catálogo: 10 studs; sin daño).
B.Onda = { Radio = 10, Distancia = 10 }

-- 017 Tormenta de Fuego (catálogo: 8 s).
B.Tormenta = {
	Duracion = 8,
	Radio = 12,
	Intervalo = 1,
	Base = 14,
	Factor = 0.7,
	MaxObjetivos = 8,
	Quemadura = { Base = 3, Factor = 0.2, Duracion = 3, Intervalo = 1 },
}
-- 018 Prisión de Hielo Absoluto (catálogo: 5 s).
B.Prision = { Duracion = 5 }
-- 019 Sobrecarga de Rayo (catálogo: 10 s). Topes de rayos secundarios.
B.Sobrecarga = { Duracion = 10, Base = 10, Factor = 0.5, Radio = 12, PorSegundo = 2, PorCast = 12 }
-- 020 Cono de Frío Extremo.
B.Cono = { Alcance = 16, MedioAngulo = 35, Base = 40, Factor = 2, Congelar = 2, MaxObjetivos = 8 }
-- 021 Elemental de Fuego (catálogo: 25 s, uno a la vez).
B.Elemental = {
	Duracion = 25,
	Vida = 0.5, -- fracción de la vida máxima del Archimago
	Intervalo = 1.5,
	Alcance = 25,
	Base = 12,
	Factor = 0.8,
	Distancia = 4, -- se queda a este costado del dueño
}
-- 022 Singularidad Arcana (catálogo: 3 s).
B.Singularidad = { Duracion = 3, Radio = 12, Intervalo = 0.5, Paso = 3 }
-- 023 Claridad Mental Suprema (catálogo: 10 s).
B.Claridad = { Duracion = 10 }
-- 024 Aura de Escudo Espejo (catálogo: 8 s, 40 %).
B.Espejo = { Duracion = 8, Porcentaje = 40 }

-- 025 Avatar (catálogo: 20 s, maná máximo ×2, costo ×0,5, daño elemental ×1,75).
B.Avatar = { Duracion = 20, FactorMana = 2, FactorCosto = 0.5, FactorDanio = 1.75 }
-- 026 Apocalipsis: UN presupuesto de daño repartido entre los tres elementos.
B.Apocalipsis = {
	Radio = 18,
	MaxObjetivos = 12,
	Base = 150,
	Factor = 5,
	Reparto = { Fuego = 0.4, Hielo = 0.3, Electrico = 0.3 },
}
-- 027 Dominio Temporal (catálogo: 35 studs, 12 s, +50/+50/+30 %).
B.Dominio = { Radio = 35, Duracion = 12, Ataque = 50, Casteo = 50, Movimiento = 30 }
-- 028 Cataclismo (catálogo: exactamente 5 meteoritos por activación).
B.Cataclismo = { Cantidad = 5, Area = 15, Intervalo = 0.6, Aviso = 0.9, Radio = 7, Base = 50, Factor = 2.2 }
-- 029 Barrera de Invulnerabilidad (catálogo: 6 s, solo el Archimago).
B.Invulnerabilidad = { Duracion = 6 }
-- 030 Legado (catálogo: 15 s, Archimagos de la Party).
B.Legado = { Duracion = 15, Radio = 30 }

return B
