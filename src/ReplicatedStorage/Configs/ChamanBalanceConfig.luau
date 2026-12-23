--!strict
-- ChamanBalanceConfig: TODOS los números del Chamán (orden del 22/12,
-- docs/chaman.md). Unidades: % como fracción donde dice «Factor» (0,8 = −20 %)
-- o como porcentaje donde dice «Porcentaje»; studs; segundos.
--
-- Lo que la orden fija (no se cambia para pasar una prueba): categorías,
-- calidades, recargas de Cat I por habilidad y 120/600/1200 s, y cada
-- porcentaje, duración y radio que el catálogo nombra (marcado «catálogo»).
-- Lo demás (costos de maná, vida y duración de tótems, radios que el
-- catálogo no da, magnitudes del daño leve, topes del Legado) es una
-- PROPUESTA técnica conservadora, marcada «propuesta», a medir en Studio.

local B = {}

B.Rango = 35 -- propuesta: alcance de objetivo individual
B.Colocacion = 30 -- propuesta: alcance para plantar tótems y campos
B.Pulso = 1 -- catálogo: los tótems pulsan cada segundo
-- Duración del efecto que deja cada pulso: un poco más que el intervalo, así
-- no parpadea mientras dura; al salir del área o caer el tótem vence solo.
B.Persistencia = 1.5

B.Totems = {
	Cupo = 2, -- catálogo
	CupoAvatar = 4, -- catálogo
	-- Vida: fracción de la vida máxima del Chamán (propuesta).
	VidaMenor = 0.25,
	VidaMayor = 0.4,
	-- Ritmo mínimo entre invocaciones de tótem (anti-ráfaga, también en Avatar).
	IntervaloMinimo = 0.75,
	Separacion = 4, -- gemelos: distancia de cada uno al punto pedido
}

-- Costos de maná (propuesta: escalan con la categoría).
B.Costo = {
	CHAMAN_001 = 8,
	CHAMAN_002 = 6,
	CHAMAN_003 = 7,
	CHAMAN_004 = 9,
	CHAMAN_005 = 8,
	CHAMAN_006 = 6,
	CHAMAN_007 = 7,
	CHAMAN_008 = 6,
	CHAMAN_009 = 28,
	CHAMAN_010 = 26,
	CHAMAN_011 = 30,
	CHAMAN_012 = 32,
	CHAMAN_013 = 28,
	CHAMAN_014 = 34,
	CHAMAN_015 = 30,
	CHAMAN_016 = 32,
	CHAMAN_017 = 55,
	CHAMAN_018 = 58,
	CHAMAN_019 = 52,
	CHAMAN_020 = 55,
	CHAMAN_021 = 60,
	CHAMAN_022 = 50,
	CHAMAN_023 = 56,
	CHAMAN_024 = 54,
	CHAMAN_025 = 80,
	CHAMAN_026 = 95,
	CHAMAN_027 = 90,
	CHAMAN_028 = 85,
	CHAMAN_029 = 90,
	CHAMAN_030 = 80,
}

-- Recargas de Cat I (catálogo, por habilidad). II/III/IV: 120/600/1200.
B.RecargaCatI = {
	CHAMAN_001 = 2.5,
	CHAMAN_002 = 2.5,
	CHAMAN_003 = 2.5,
	CHAMAN_004 = 3,
	CHAMAN_005 = 3,
	CHAMAN_006 = 2.5,
	CHAMAN_007 = 3,
	CHAMAN_008 = 3,
}

B.Habilidad = {
	-- I
	CHAMAN_001 = { Radio = 12, Porcentaje = 30, Duracion = 15, Vida = "Menor" }, -- catálogo: 12, 30 %
	CHAMAN_002 = { Factor = 0.8, Duracion = 8 }, -- catálogo: −20 % P.Def 8 s
	CHAMAN_003 = { Radio = 12, Factor = 1.3, Duracion = 10 }, -- catálogo (prototipo): +30 %, 12, 10 s
	CHAMAN_004 = { Radio = 12, Factor = 0.85, Regen = 0.85, Duracion = 15, Vida = "Menor" }, -- catálogo: −15 %, 12
	CHAMAN_005 = { Duracion = 2.5 }, -- catálogo
	CHAMAN_006 = { Factor = 0.85, Duracion = 6 }, -- catálogo: −15 % daño físico 6 s
	-- catálogo: radio 11. Fuerza (NPC, studs/s) y distancia (jugadores) propuesta.
	CHAMAN_007 = { Radio = 11, Fuerza = 55, Distancia = 7 },
	CHAMAN_008 = { Radio = 10, Duracion = 10 }, -- catálogo: 10 s; radio de búsqueda propuesta
	-- II
	CHAMAN_009 = { Radio = 15, Silencio = 1.5, Duracion = 12, Vida = "Menor" }, -- catálogo: 15
	CHAMAN_010 = { Porcentaje = 30, Duracion = 8, Maximo = 4, Salto = 12 }, -- catálogo: 30 %, 8 s, 4
	CHAMAN_011 = { Radio = 10, Duracion = 4 }, -- catálogo
	CHAMAN_012 = { Radio = 14, Factor = 0.65, Duracion = 8 }, -- catálogo: −35 % ambas, 14, 8 s
	CHAMAN_013 = { Radio = 12, Desarme = 4, Duracion = 12, Vida = "Menor" }, -- catálogo: 4 s por aplicación
	CHAMAN_014 = { Radio = 12, Movimiento = 0.5, Casteo = 0.5, Duracion = 6 }, -- catálogo: −50 % 6 s
	CHAMAN_015 = { Duracion = 5 }, -- catálogo
	CHAMAN_016 = { Rango = 25, MedioAngulo = 35, Duracion = 2 }, -- catálogo: cono 70°, 25, 2 s
	-- III
	-- catálogo: 10 s, radio 25, −25 % P.Def. Lentitud y daño leve: propuesta.
	CHAMAN_017 = {
		Radio = 25,
		Porcentaje = 30,
		Factor = 0.75,
		Duracion = 10,
		Vida = "Mayor",
		DanioBase = 3,
		DanioFactor = 0.12,
	},
	CHAMAN_018 = { Radio = 16, Factor = 0.5, Duracion = 12 }, -- catálogo: −50 %, 12 s; radio propuesta
	CHAMAN_019 = { Radio = 20, Duracion = 5 }, -- catálogo: 5 s; radio propuesta
	CHAMAN_020 = { Radio = 12, Raiz = 1.2, Duracion = 5 }, -- catálogo: canal 5 s; radio y raíz propuesta
	CHAMAN_021 = { Radio = 30, Porcentaje = 60, Duracion = 10, Vida = "Mayor" }, -- catálogo
	CHAMAN_022 = { Radio = 30 }, -- catálogo
	-- catálogo: 6 s, radio 17. Castigo y recarga interna: propuesta.
	CHAMAN_023 = { Radio = 17, Duracion = 6, Castigo = 1, RecargaInterna = 2.5, Umbral = 1.5, Muestra = 0.5 },
	CHAMAN_024 = { Radio = 20, Factor = 1.4, Duracion = 10 }, -- catálogo: +40 % 10 s; radio propuesta
	-- IV
	CHAMAN_025 = { Duracion = 20 }, -- catálogo
	CHAMAN_026 = { Duracion = 15, Factor = 0.2, Encuentro = 120 }, -- catálogo: 15 s, −80 %; radio de encuentro propuesta
	CHAMAN_027 = { Radio = 40, Duracion = 8 }, -- catálogo
	CHAMAN_028 = { Casteo = 6, Duracion = 12, Rango = 40 }, -- catálogo: 6 s, 12 s
	CHAMAN_029 = { Radio = 35, Duracion = 12, Movimiento = 0.1 }, -- catálogo
	-- catálogo: 15 s. Conversión y topes: propuesta.
	CHAMAN_030 = { Duracion = 15, Conversion = 0.5, TopeTotal = 2000, TopeAliado = 600, EscudoDuracion = 10 },
}

return B
