--!strict
-- ProfetaBalanceConfig: todos los números del Profeta (orden del 25/12,
-- docs/profeta.md). Los del catálogo se copian tal cual; los marcados
-- «provisional» son defaults de esta implementación, no decisiones aprobadas.
--
-- Unidades:
--   * Porcentajes de estadística: +15 = factor 1,15 de la estadística efectiva.
--   * Probabilidades (crítico, precisión, evasión): puntos porcentuales en
--     escala 0..1 (+5 pp = 0,05).
--   * Reducciones (costo, daño recibido, duración): porcentaje que se quita.
--   * Distancias en studs; tiempos en segundos.

local B = {}

-- Recargas de la Cat I (2–3 s); las demás son 120 / 600 / 1200 exactas.
B.RecargaCatI = {
	PROFETA_001 = 2,
	PROFETA_002 = 3,
	PROFETA_003 = 3,
	PROFETA_004 = 3,
	PROFETA_005 = 3,
	PROFETA_006 = 3,
	PROFETA_007 = 3,
	PROFETA_008 = 3,
}

B.Costo = {
	PROFETA_001 = 3,
	PROFETA_002 = 12,
	PROFETA_003 = 12,
	PROFETA_004 = 15,
	PROFETA_005 = 15,
	PROFETA_006 = 10,
	PROFETA_007 = 10,
	PROFETA_008 = 15,
	PROFETA_009 = 25,
	PROFETA_010 = 25,
	PROFETA_011 = 40,
	PROFETA_012 = 30,
	PROFETA_013 = 30,
	PROFETA_014 = 35,
	PROFETA_015 = 35,
	PROFETA_016 = 35,
	PROFETA_017 = 45,
	PROFETA_018 = 45,
	PROFETA_019 = 50,
	PROFETA_020 = 45,
	PROFETA_021 = 40,
	PROFETA_022 = 50,
	PROFETA_023 = 50,
	PROFETA_024 = 45,
	PROFETA_025 = 60,
	PROFETA_026 = 70,
	PROFETA_027 = 70,
	PROFETA_028 = 65,
	PROFETA_029 = 70,
	PROFETA_030 = 80,
}

-- Golpe Rúnico (histórico): daño mágico 9 + 0,7 × Poder, 30 studs.
B.GolpeRunico = { Base = 9, Factor = 0.7, Rango = 30 }

-- Alcance de las bendiciones individuales (002–008).
B.AlcanceBendicion = 40

-- Componentes de cada habilidad: familia -> magnitud (en su unidad).
-- Familias: Ataque, Poder, DefensaFisica, ResMagica (%), ResElemental (0..1),
-- VelAtaque, VelCasteo, VelMovimiento (%), CritFisico, CritMagico, CritTodo,
-- Precision, Evasion (pp 0..1), VidaMax, RegenVida, RegenMana (%),
-- Eficiencia, Mitigacion, ReduccionControl, ReduccionDebuff (% que se quita),
-- DanioFinal, CuraHecha (%).
export type Componentes = { [string]: number }

type Ficha = { Duracion: number, Radio: number?, Componentes: Componentes }

B.Fichas = {
	PROFETA_002 = { Duracion = 30, Componentes = { Ataque = 15 } },
	PROFETA_003 = { Duracion = 30, Componentes = { Poder = 15 } },
	PROFETA_004 = { Duracion = 45, Componentes = { DefensaFisica = 15 } },
	PROFETA_005 = { Duracion = 45, Componentes = { ResMagica = 15 } },
	PROFETA_006 = { Duracion = 30, Componentes = { VelMovimiento = 10, Evasion = 0.05 } },
	PROFETA_007 = { Duracion = 30, Componentes = { Precision = 0.10 } },
	PROFETA_008 = { Duracion = 45, Componentes = { VidaMax = 10, RegenVida = 15 } },
	PROFETA_009 = { Duracion = 600, Radio = 25, Componentes = { Ataque = 20 } },
	PROFETA_010 = { Duracion = 600, Radio = 25, Componentes = { DefensaFisica = 25 } },
	PROFETA_011 = { Duracion = 45, Radio = 25, Componentes = { Poder = 30 } },
	PROFETA_012 = { Duracion = 600, Radio = 30, Componentes = { VelAtaque = 15, VelCasteo = 15 } },
	PROFETA_013 = { Duracion = 600, Radio = 30, Componentes = { RegenMana = 20, Eficiencia = 10 } },
	PROFETA_014 = { Duracion = 600, Radio = 30, Componentes = { ResElemental = 0.20 } },
	PROFETA_015 = { Duracion = 45, Radio = 35, Componentes = { Ataque = 20, VelAtaque = 15, CritFisico = 0.05 } },
	PROFETA_016 = { Duracion = 45, Radio = 35, Componentes = { Poder = 20, VelCasteo = 15, CritMagico = 0.05 } },
	PROFETA_017 = { Duracion = 900, Radio = 40, Componentes = { Ataque = 30, VelAtaque = 20, CritFisico = 0.10 } },
	PROFETA_018 = { Duracion = 900, Radio = 40, Componentes = { Poder = 30, VelCasteo = 20, CritMagico = 0.10 } },
	PROFETA_019 = { Duracion = 900, Radio = 40, Componentes = { DefensaFisica = 30, ResMagica = 30, VidaMax = 15 } },
	PROFETA_020 = { Duracion = 900, Radio = 40, Componentes = { RegenVida = 25, RegenMana = 30 } },
	PROFETA_021 = { Duracion = 30, Radio = 35, Componentes = { ReduccionDebuff = 25 } },
	PROFETA_022 = { Duracion = 45, Radio = 40, Componentes = { DanioFinal = 15, Precision = 0.10 } },
	PROFETA_023 = {
		Duracion = 45,
		Radio = 40,
		Componentes = { Mitigacion = 15, ReduccionControl = 15, RegenVida = 20 },
	},
	PROFETA_024 = { Duracion = 30, Radio = 40, Componentes = { Precision = 0.15, Evasion = 0.10, CritTodo = 0.10 } },
	PROFETA_026 = {
		Duracion = 45,
		Radio = 50,
		Componentes = { Ataque = 35, Poder = 35, VelAtaque = 20, VelCasteo = 20, CritTodo = 0.10 },
	},
	PROFETA_027 = {
		Duracion = 45,
		Radio = 50,
		Componentes = { VidaMax = 25, DefensaFisica = 35, ResMagica = 35, Mitigacion = 15 },
	},
	PROFETA_028 = {
		Duracion = 45,
		Radio = 50,
		Componentes = { Eficiencia = 30, RegenMana = 50, RegenVida = 30, VelCasteo = 20 },
	},
} :: { [string]: Ficha }

-- Inspiración (histórica): cura secundaria inicial 10 + 0,5 × Poder, una vez
-- por beneficiario y lanzamiento, antes de dar el buff.
B.Inspiracion = { CuraBase = 10, CuraFactor = 0.5 }

-- Purificación Colectiva: hasta 3 debuffs disipables por beneficiario, del
-- nivel de disipación que alcanza (provisional: 3, el más alto en uso).
B.Purificacion = { Maximo = 3, Nivel = 3 }

-- Avatar del Profeta (025): 30 s.
B.Avatar = {
	Duracion = 30,
	Magnitud = 1.25, -- ×1,25 relativo a la magnitud base de las bendiciones nuevas
	Alcance = 1.5, -- ×1,5 el alcance/radio de las bendiciones nuevas
	Descuento = 50, -- −50 % al costo de las habilidades de soporte propias
	-- Bendiciones que potencia (whitelist de la orden).
	Potencia = {
		PROFETA_002 = true,
		PROFETA_003 = true,
		PROFETA_004 = true,
		PROFETA_005 = true,
		PROFETA_006 = true,
		PROFETA_007 = true,
		PROFETA_008 = true,
		PROFETA_011 = true,
		PROFETA_015 = true,
		PROFETA_016 = true,
		PROFETA_022 = true,
		PROFETA_023 = true,
		PROFETA_024 = true,
	},
}

-- Pacto de la Eternidad (029): +50 % de lo que le queda, una vez por linaje,
-- con tope en 1,5 × la duración base; protección de 30 s ante disipación.
B.Pacto = {
	Radio = 50,
	Ventana = 30,
	Extension = 0.5,
	TopeDuracion = 1.5,
	-- Las mismas que potencia el Avatar: bendiciones ordinarias temporales.
	Elegibles = {
		PROFETA_002 = true,
		PROFETA_003 = true,
		PROFETA_004 = true,
		PROFETA_005 = true,
		PROFETA_006 = true,
		PROFETA_007 = true,
		PROFETA_008 = true,
		PROFETA_011 = true,
		PROFETA_015 = true,
		PROFETA_016 = true,
		PROFETA_022 = true,
		PROFETA_023 = true,
		PROFETA_024 = true,
	},
}

-- El Legado del Primer Profeta (030): 45 s, 60 studs, un perfil por receptor.
B.Legado = {
	Duracion = 45,
	Radio = 60,
	-- Diferencia máxima entre físico y mágico para mezclar 50/50 (provisional).
	UmbralHibrido = 0.10,
	-- Para mezclar, las dos puntuaciones tienen que ser reales (provisional).
	MinimoHibrido = 0.35,
	Paquetes = {
		Fisico = { Ataque = 30, VelAtaque = 20, CritFisico = 0.10 },
		Magico = { Poder = 30, VelCasteo = 20, CritMagico = 0.10 },
		Defensivo = { DefensaFisica = 25, ResMagica = 25, VidaMax = 15 },
		Soporte = { CuraHecha = 20, RegenMana = 30, Eficiencia = 15 },
	} :: { [string]: Componentes },
}

-- Topes propios del Profeta por familia (provisionales; el motor aplica
-- además los suyos: crítico, esquiva, velocidad, costo, vida máxima).
B.Topes = {
	Eficiencia = 50, -- nunca más de la mitad del costo
	Mitigacion = 30,
	ReduccionControl = 30,
	ReduccionDebuff = 50,
	Precision = 0.25,
	Evasion = 0.15,
	ResElemental = 0.5,
	VidaMax = 30,
}

-- Resistencia elemental: con el aura nunca se llega a la inmunidad.
B.ResistenciaElementalMaxima = 0.9

-- Targeting inteligente (002–008): pesos (provisionales).
B.Targeting = {
	-- El que no tiene el efecto (o lo tiene más débil) va primero.
	FaltaEfecto = 1,
}

return B
