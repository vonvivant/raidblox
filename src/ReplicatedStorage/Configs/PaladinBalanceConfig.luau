--!strict
-- PaladinBalanceConfig: todos los números del Paladín en un solo lugar
-- (docs/paladin.md). Los handlers no tienen constantes propias.
--
-- Contrato fijo del diseño: 30 habilidades, categorías 8/8/8/6, recargas
-- I 2–3 s, II 120 s, III 600 s, IV 1200 s (exactas), Fe entera 0..5, y las
-- resurrecciones en PALADIN_013 (120 s) y PALADIN_026 (1200 s). TODO lo demás
-- (maná, Fe por habilidad, capacidades, porcentajes, radios, duraciones,
-- topes, 40 %/75 % de las resurrecciones) es PROPUESTA DE BALANCE
-- provisional, no una decisión definitiva del diseño.

export type Escudo = {
	Base: number,
	Factor: number, -- × Poder del Paladín
	Max: number,
	Duracion: number,
	Escuela: ("Fisico" | "Magico")?, -- nil = universal
	Prioridad: number, -- mayor = absorbe primero
}

export type Redireccion = {
	Porcentaje: number, -- del golpe, antes de las mitigaciones de cada uno
	Alcance: number, -- distancia máxima Paladín–protegido para que funcione
	Duracion: number,
	-- Tope de lo que puede llevarse en total (fracción de la vida máxima del Paladín).
	Presupuesto: number,
	-- Tope por golpe (fracción de la vida máxima del Paladín). nil = sin tope.
	MaxPorEvento: number?,
	-- Juramento de Guardia: un solo golpe, y solo si es «peligroso» (≥ Umbral
	-- de la vida máxima del protegido).
	Unica: boolean?,
	Umbral: number?,
	Grupal: boolean?,
}

export type Ficha = {
	Cooldown: number,
	Mana: number,
	Fe: number, -- costo fijo de Fe (0..5); > 0 = obligatoria
	FeAmp: number, -- cargas EXTRA opcionales que puede consumir (0..5)
	FeAmpPor: number, -- bonus por carga extra (fracción de la magnitud o segundos, según la habilidad)
	Rango: number,
	Radio: number?,
	Casteo: number,
	Duracion: number?,
	MaxObjetivos: number?,
	RequiereEscudo: boolean?,
	Escudo: Escudo?,
	Reduccion: number?, -- fracción de daño recibido menos
	Redireccion: Redireccion?,
	Cura: { Base: number, Factor: number }?,
	CuraTiempo: { Base: number, Factor: number, Duracion: number, Intervalo: number }?,
	Limpiar: number?, -- 1 = un debuff; 2 = todos los elegibles
	VidaMax: number?, -- fracción extra de vida máxima
	Bloqueo: { Probabilidad: number, Eficiencia: number }?,
	Prevencion: { VidaPost: number }?,
	Revive: { Hp: number, Mp: number, HpPorFe: number, MaxHp: number, Max: number }?,
	Zona: { Intervalo: number }?,
	Empuje: boolean?,
	InmuneControl: boolean?,
	AmpEscudos: number?,
	Guardia: { Umbral: number, Reduccion: number, VentanaExtra: number }?,
	Alas: { Distancia: number }?,
	Provocar: number?,
}

local B = {}

B.MaxFe = 5

-- Ganancia de Fe: solo golpes HOSTILES reales que sacan vida, se bloquean o se
-- paran (parry). Nunca por apretar una habilidad.
B.Fe = {
	IntervaloMinimo = 0.75, -- s entre ganancias (propuesta, no dato histórico)
	Ventana = 6, -- s
	MaxPorVentana = 4,
	-- ¿El daño que absorbe un escudo da Fe? No (política elegida): así un
	-- escudo propio no se convierte en una fábrica de Fe.
	PorAbsorcion = false,
}

-- Topes globales.
B.MaxReduccion = 0.6 -- suma de reducciones del Paladín sobre una persona
B.Escudos = {
	MaxPorPersonaje = 4, -- instancias de escudos del Paladín vivas por persona
	TopeVidaMax = 1.0, -- capacidad restante total ≤ esta fracción de su vida máxima
}
B.Bloqueo = {
	MaxProbabilidad = 0.6,
	MaxEficiencia = 0.8,
}
B.AlturaParty = 12
-- Atributo de un modelo atacante cuyo daño no se puede prevenir (reglas de
-- jefe: «daño inevitable»). Contrato para los encuentros.
B.AtributoInevitable = "DanioInevitable"
B.Revive = {
	Ventana = 120, -- s desde la caída (y hasta que el caído reaparezca solo)
	Reserva = 8, -- s que dura la reserva de una caída mientras se castea
}
-- Arma que cuenta como escudo físico (ItemCatalog.TipoArma, mano secundaria).
B.TipoEscudo = "Escudo"
-- Escudo que el servidor le da al Paladín que no tiene ninguno.
B.EscudoInicial = "EscudoRoble"

local function f(t: { [string]: any }): Ficha
	return (t :: any) :: Ficha
end

B.Fichas = {
	-- I — Defensas básicas (2–3 s)
	PALADIN_001 = f({
		Cooldown = 2.5,
		Mana = 10,
		Fe = 0,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 0,
		Casteo = 0,
		Duracion = 6,
		RequiereEscudo = true,
		Bloqueo = { Probabilidad = 0.35, Eficiencia = 0.5 },
	}),
	PALADIN_002 = f({
		Cooldown = 3,
		Mana = 15,
		Fe = 0,
		FeAmp = 2,
		FeAmpPor = 0.25,
		Rango = 35,
		Casteo = 0,
		Escudo = { Base = 40, Factor = 1.2, Max = 300, Duracion = 8, Prioridad = 1 },
	}),
	PALADIN_003 = f({
		Cooldown = 3,
		Mana = 15,
		Fe = 0,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 25,
		Casteo = 0,
		Redireccion = { Porcentaje = 0.4, Alcance = 30, Duracion = 4, Presupuesto = 0.5 },
	}),
	PALADIN_004 = f({
		Cooldown = 3,
		Mana = 20,
		Fe = 0,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 35,
		Casteo = 0,
		Duracion = 10,
		VidaMax = 0.15,
	}),
	PALADIN_005 = f({
		Cooldown = 2.5,
		Mana = 20,
		Fe = 0,
		FeAmp = 2,
		FeAmpPor = 0.2,
		Rango = 35,
		Casteo = 0,
		Cura = { Base = 30, Factor = 1.2 },
	}),
	PALADIN_006 = f({
		Cooldown = 3,
		Mana = 12,
		Fe = 0,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 0,
		Casteo = 0,
		Duracion = 5,
		Reduccion = 0.2,
	}),
	PALADIN_007 = f({
		Cooldown = 3,
		Mana = 15,
		Fe = 0,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 35,
		Casteo = 0,
		Limpiar = 1,
	}),
	PALADIN_008 = f({
		Cooldown = 2.5,
		Mana = 10,
		Fe = 0,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 25,
		Casteo = 0,
		Provocar = 4,
	}),
	-- II — Protección avanzada y resurrección individual (120 s exactos)
	PALADIN_009 = f({
		Cooldown = 120,
		Mana = 60,
		Fe = 1,
		FeAmp = 2,
		FeAmpPor = 0.2,
		Rango = 0,
		Radio = 30,
		Casteo = 0,
		MaxObjetivos = 5,
		Escudo = { Base = 60, Factor = 1.5, Max = 400, Duracion = 10, Prioridad = 1 },
	}),
	PALADIN_010 = f({
		Cooldown = 120,
		Mana = 55,
		Fe = 0,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 0,
		Radio = 30,
		Casteo = 0,
		Duracion = 10,
		MaxObjetivos = 5,
		Reduccion = 0.15,
	}),
	PALADIN_011 = f({
		Cooldown = 120,
		Mana = 50,
		Fe = 1,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 30,
		Casteo = 0,
		Redireccion = { Porcentaje = 0.3, Alcance = 35, Duracion = 15, Presupuesto = 0.8 },
	}),
	PALADIN_012 = f({
		Cooldown = 120,
		Mana = 70,
		Fe = 0,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 30,
		Radio = 12,
		Casteo = 0.8,
		Duracion = 10,
		MaxObjetivos = 5,
		Zona = { Intervalo = 2 },
		Cura = { Base = 10, Factor = 0.4 },
		Reduccion = 0.1,
	}),
	PALADIN_013 = f({
		Cooldown = 120,
		Mana = 80,
		Fe = 1,
		FeAmp = 2,
		FeAmpPor = 0.1,
		Rango = 30,
		Radio = 30,
		Casteo = 2,
		Revive = { Hp = 0.4, Mp = 0.4, HpPorFe = 0.1, MaxHp = 0.6, Max = 1 },
	}),
	PALADIN_014 = f({
		Cooldown = 120,
		Mana = 45,
		Fe = 1,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 30,
		Casteo = 0,
		Redireccion = {
			Porcentaje = 0.7,
			Alcance = 35,
			Duracion = 12,
			Presupuesto = 0.6,
			Unica = true,
			Umbral = 0.12,
		},
	}),
	PALADIN_015 = f({
		Cooldown = 120,
		Mana = 55,
		Fe = 0,
		FeAmp = 2,
		FeAmpPor = 0.2,
		Rango = 35,
		Casteo = 0,
		Escudo = { Base = 80, Factor = 2, Max = 500, Duracion = 12, Escuela = "Magico", Prioridad = 2 },
	}),
	PALADIN_016 = f({
		Cooldown = 120,
		Mana = 50,
		Fe = 0,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 0,
		Radio = 30,
		Casteo = 0,
		MaxObjetivos = 5,
		Limpiar = 2,
	}),
	-- III — Defensas épicas y salvación (600 s exactos)
	PALADIN_017 = f({
		Cooldown = 600,
		Mana = 90,
		Fe = 1,
		FeAmp = 2,
		FeAmpPor = 2, -- segundos extra por carga
		Rango = 0,
		Casteo = 0,
		Duracion = 8,
		Reduccion = 0.4,
		Empuje = true,
	}),
	PALADIN_018 = f({
		Cooldown = 600,
		Mana = 80,
		Fe = 1,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 40,
		Casteo = 0,
		Alas = { Distancia = 40 },
		Escudo = { Base = 80, Factor = 1.5, Max = 400, Duracion = 8, Prioridad = 1 },
	}),
	PALADIN_019 = f({
		Cooldown = 600,
		Mana = 100,
		Fe = 2,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 0,
		Radio = 25,
		Casteo = 0,
		MaxObjetivos = 5,
		Redireccion = {
			Porcentaje = 0.5,
			Alcance = 30,
			Duracion = 8,
			Presupuesto = 1.5,
			MaxPorEvento = 0.25,
			Grupal = true,
		},
	}),
	PALADIN_020 = f({
		Cooldown = 600,
		Mana = 110,
		Fe = 1,
		FeAmp = 2,
		FeAmpPor = 0.2,
		Rango = 0,
		Radio = 30,
		Casteo = 1,
		MaxObjetivos = 5,
		Cura = { Base = 60, Factor = 1.8 },
		Limpiar = 2,
	}),
	PALADIN_021 = f({
		Cooldown = 600,
		Mana = 120,
		Fe = 1,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 30,
		Radio = 14,
		Casteo = 1,
		Duracion = 12,
		MaxObjetivos = 8,
		Zona = { Intervalo = 2 },
		Escudo = { Base = 20, Factor = 0.5, Max = 150, Duracion = 3, Prioridad = 0 },
		Reduccion = 0.15,
	}),
	PALADIN_022 = f({
		Cooldown = 600,
		Mana = 90,
		Fe = 2,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 35,
		Casteo = 0,
		Duracion = 15,
		Prevencion = { VidaPost = 0.15 },
	}),
	PALADIN_023 = f({
		Cooldown = 600,
		Mana = 80,
		Fe = 1,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 35,
		Casteo = 0,
		Duracion = 12,
		Guardia = { Umbral = 0.35, Reduccion = 0.3, VentanaExtra = 30 },
	}),
	PALADIN_024 = f({
		Cooldown = 600,
		Mana = 100,
		Fe = 2,
		FeAmp = 3,
		FeAmpPor = 0.2,
		Rango = 35,
		Casteo = 1,
		Escudo = { Base = 150, Factor = 3, Max = 900, Duracion = 12, Prioridad = 3 },
	}),
	-- IV — Ultis legendarias (1200 s exactos)
	PALADIN_025 = f({
		Cooldown = 1200,
		Mana = 150,
		Fe = 2,
		FeAmp = 3,
		FeAmpPor = 2, -- segundos extra por carga
		Rango = 0,
		Casteo = 0,
		Duracion = 15,
		Reduccion = 0.3,
		Bloqueo = { Probabilidad = 0.25, Eficiencia = 0.7 },
		AmpEscudos = 0.3,
		InmuneControl = true,
		Empuje = true,
	}),
	PALADIN_026 = f({
		Cooldown = 1200,
		Mana = 200,
		Fe = 2,
		FeAmp = 3,
		FeAmpPor = 0.05,
		Rango = 0,
		Radio = 40,
		Casteo = 3,
		Revive = { Hp = 0.75, Mp = 0.75, HpPorFe = 0.05, MaxHp = 0.9, Max = 4 },
	}),
	PALADIN_027 = f({
		Cooldown = 1200,
		Mana = 180,
		Fe = 3,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 30,
		Radio = 15,
		Casteo = 1,
		Duracion = 8,
		MaxObjetivos = 8,
		Prevencion = { VidaPost = 0.2 },
	}),
	PALADIN_028 = f({
		Cooldown = 1200,
		Mana = 160,
		Fe = 3,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 0,
		Radio = 35,
		Casteo = 0,
		MaxObjetivos = 5,
		Redireccion = {
			Porcentaje = 0.25,
			Alcance = 40,
			Duracion = 12,
			Presupuesto = 2,
			MaxPorEvento = 0.2,
			Grupal = true,
		},
	}),
	PALADIN_029 = f({
		Cooldown = 1200,
		Mana = 200,
		Fe = 2,
		FeAmp = 3,
		FeAmpPor = 0.15,
		Rango = 0,
		Radio = 40,
		Casteo = 1.5,
		MaxObjetivos = 8,
		Cura = { Base = 120, Factor = 3 },
		Limpiar = 2,
		Escudo = { Base = 50, Factor = 1, Max = 300, Duracion = 6, Prioridad = 1 },
	}),
	PALADIN_030 = f({
		Cooldown = 1200,
		Mana = 180,
		Fe = 3,
		FeAmp = 0,
		FeAmpPor = 0,
		Rango = 0,
		Radio = 40,
		Casteo = 0,
		Duracion = 15,
		MaxObjetivos = 8,
		VidaMax = 0.2,
		Reduccion = 0.15,
		AmpEscudos = 0.25,
	}),
} :: { [string]: Ficha }

return B
