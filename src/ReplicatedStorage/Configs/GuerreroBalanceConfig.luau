--!strict
-- GuerreroBalanceConfig: TODOS los números del Guerrero (orden del 22/12,
-- docs/guerrero.md). Unidades: segundos, studs, % como porcentaje donde dice
-- «Porcentaje» y como factor donde dice «Factor» (1,2 = +20 %).
--
-- «histórico»: lo que ya tenía el Guerrero en ClassConfig (Tajo, Golpe
-- Brutal, Torbellino, Grito de Guerra) y se conserva tal cual, recargas
-- incluidas (1,5 / 6 / 10 / 25 s: excepciones explícitas de la Cat I).
-- «catálogo»: categorías y recargas 2,5 / 120 / 600 / 1200 s.
-- «propuesta»: todo lo demás (Furia, combos, hemorragia, daño, costos,
-- radios, duraciones, topes). PROVISIONAL, a medir en Studio.

local B = {}

B.Rango = 8 -- propuesta: cuerpo a cuerpo individual
B.RangoCarga = 20 -- propuesta: Paso Ofensivo y Embestida

-- Recargas de la Categoría I, por habilidad. 001–004 históricas.
B.RecargaCatI = {
	GUERRERO_001 = 1.5,
	GUERRERO_002 = 6,
	GUERRERO_003 = 10,
	GUERRERO_004 = 25,
	GUERRERO_005 = 2.5,
	GUERRERO_006 = 2.5,
	GUERRERO_007 = 2.5,
	GUERRERO_008 = 2.5,
} :: { [string]: number }

-- Maná (001–004 históricos; el resto propuesta, chico: el Guerrero pelea con Furia).
B.Costo = {
	GUERRERO_001 = 0,
	GUERRERO_002 = 15,
	GUERRERO_003 = 20,
	GUERRERO_004 = 20,
	GUERRERO_005 = 0,
	GUERRERO_006 = 3,
	GUERRERO_007 = 3,
	GUERRERO_008 = 3,
	GUERRERO_009 = 8,
	GUERRERO_010 = 8,
	GUERRERO_011 = 8,
	GUERRERO_012 = 8,
	GUERRERO_013 = 8,
	GUERRERO_014 = 5,
	GUERRERO_015 = 8,
	GUERRERO_016 = 8,
	GUERRERO_017 = 12,
	GUERRERO_018 = 12,
	GUERRERO_019 = 12,
	GUERRERO_020 = 12,
	GUERRERO_021 = 12,
	GUERRERO_022 = 12,
	GUERRERO_023 = 12,
	GUERRERO_024 = 15,
	GUERRERO_025 = 20,
	GUERRERO_026 = 15,
	GUERRERO_027 = 20,
	GUERRERO_028 = 15,
	GUERRERO_029 = 20,
	GUERRERO_030 = 25,
} :: { [string]: number }

-- Furia que cuesta cada una (además del maná). Sin entrada = 0.
B.CostoFuria = {
	GUERRERO_009 = 20,
	GUERRERO_013 = 10,
	GUERRERO_017 = 40,
	GUERRERO_019 = 30,
	GUERRERO_020 = 35,
	GUERRERO_022 = 30,
	GUERRERO_023 = 20,
	GUERRERO_027 = 60,
	GUERRERO_029 = 40,
} :: { [string]: number }

-- Furia: solo con golpes directos que sacan vida (no ticks, no bloqueados).
B.Furia = {
	Maximo = 100,
	PorGolpe = 6,
	ExtraCritico = 4,
	TopePorSegundo = 24, -- un área con muchos enemigos no la llena de golpe
	DecaeTras = 8, -- s sin pelear
	DecaePorSegundo = 5,
}

-- Combos del Guerrero (estado propio, aparte de los del Asesino).
B.Combo = {
	Maximo = 5,
	Vence = 10, -- s sin sumar
	Ganan = { GUERRERO_005 = 1, GUERRERO_008 = 1, GUERRERO_015 = 1 } :: { [string]: number },
}

-- Hemorragia: daño físico en el tiempo con nombre, una dosis por golpe y
-- hasta `MaxDosis` de la MISMA fuente (otro Guerrero tiene su propia cuenta).
B.Hemorragia = { Nombre = "HemorragiaGuerrero", Base = 3, Factor = 0.15, Duracion = 6, Intervalo = 1, MaxDosis = 5 }

-- 001–004 (históricos).
B.Tajo = { Base = 12, Factor = 1.0 }
B.GolpeBrutal = { Base = 25, Factor = 1.6 }
B.Torbellino = { Radio = 10, Base = 15, Factor = 0.9 }
B.Grito = { Radio = 20, Porcentaje = 25, Duracion = 8 }

B.Estocada = { Base = 10, Factor = 0.8 } -- 005
B.Desgarro = { Base = 9, Factor = 0.7 } -- 006 (+1 dosis de hemorragia)
B.Paso = { Distancia = 12, Frente = 2.5 } -- 007 (sin daño)
B.Ascendente = { Base = 12, Factor = 0.9, Aturdir = 0.4 } -- 008 (no a jefes)
B.Herida = { Base = 30, Factor = 1.6, Dosis = 3 } -- 009
B.Frenesi = { Duracion = 10, FactorAtaque = 0.75, FactorFuria = 1.5 } -- 010
B.MediaLuna = { Alcance = 10, MedioAngulo = 60, MaxObjetivos = 6, Base = 22, Factor = 1.2 } -- 011
B.Rompearmaduras = { Base = 20, Factor = 1.1, Porcentaje = 20, Duracion = 10 } -- 012
B.Embestida = { Base = 28, Factor = 1.4 } -- 013 (usa B.Paso para el desplazamiento)
B.Remate = { Base = 20, Factor = 1.0, PorPunto = 0.4 } -- 014
B.Cruce = { Base = 16, Factor = 0.9, Golpes = 2 } -- 015 (Dagas Gemelas)
B.Interruptor = { Base = 18, Factor = 1.0 } -- 016
B.Danza = { Radio = 8, Golpes = 6, Intervalo = 0.3, Base = 10, Factor = 0.6, MaxObjetivos = 6 } -- 017
B.FuriaDesatada = { Duracion = 15, FactorDanio = 1.2, FactorAtaque = 0.8, FactorFuria = 1.5 } -- 018
B.TormentaSangre = { Radio = 10, Pulsos = 4, Intervalo = 0.5, Base = 12, Factor = 0.6, MaxDosis = 2, MaxObjetivos = 8 } -- 019
B.Perforante = { Base = 45, Factor = 2.2, Penetracion = 40, PenetracionJefe = 20 } -- 020
B.Duelista = { Duracion = 12, Critico = 0.15, ComboExtra = 1 } -- 021
B.Remolino = { Radio = 14, Base = 30, Factor = 1.5, MaxObjetivos = 10, Empuje = 6 } -- 022
B.Quebranta = { Base = 35, Factor = 1.8, Lentitud = 40, Duracion = 6 } -- 023
B.Juramento = { Radio = 25, Duracion = 12, FactorDanio = 1.15 } -- 024
B.Avatar = { Duracion = 20, FactorDanio = 1.35, FactorAtaque = 0.7, FactorFuria = 2, ResisteInterrupcion = 0.5 } -- 025
B.CorteFin = { FuriaMinima = 50, Base = 60, Factor = 3, PorPunto = 0.3, TopeJefe = 0.08 } -- 026
B.MilFilos = { Radio = 12, Pulsos = 10, Intervalo = 0.3, Base = 8, Factor = 0.5, MaxDosis = 3, MaxObjetivos = 8 } -- 027
B.DominioDuelo = { Duracion = 15, Critico = 0.2, Penetracion = 30, PenetracionJefe = 15, ComboExtra = 1 } -- 028
B.Apocalipsis = { Radio = 20, TopeJefe = 0.06 } -- 029
B.Legado =
	{ Duracion = 20, FactorDanio = 1.3, Critico = 0.15, ComboExtra = 1, DosisExtra = 1, ResisteInterrupcion = 0.5 } -- 030

-- Dagas Gemelas (dos armas): los ataques del Guerrero recargan más rápido.
B.DobleArma = { FactorAtaque = 0.9 }

return B
