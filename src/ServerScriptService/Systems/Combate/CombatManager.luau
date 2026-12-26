--!strict
-- CombatManager: motor de combate tab-targeting, 100% en el servidor.
--
-- * Combatientes: personajes de jugadores y NPCs (enemigos y RaidBlox).
-- * Máquina de estados por combatiente:
--     Idle -> Casting -> Attacking -> Idle
--     cualquier estado -> Stunned -> Idle, cualquier estado -> Dead
--   Solo se puede lanzar una habilidad en Idle. Stunned y Dead no pueden actuar.
-- * Cooldowns y tiempos con workspace:GetServerTimeNow(), nunca con task.wait.
-- * Distancia al objetivo validada en el servidor con margen por latencia.
-- * Parry: ventana de 0.5 s que anula el golpe cuerpo a cuerpo, devuelve el daño
--   y aturde al agresor.
-- * Efectos: daño, cura, daño/cura en el tiempo, aturdir, provocar, auras e invisibilidad.
-- * Amenaza: cada daño suma amenaza (x3 para el Tanque); lo usa EnemyManager.
--
-- El cliente solo manda "usar habilidad N sobre este modelo" y "parry".
-- Todo lo demás (costos, daño, rango, cooldown, estado) lo decide el servidor.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Pruebas = require(game:GetService("ReplicatedStorage").Modules.Pruebas)
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local AcumulacionAuras = require(ReplicatedStorage.Modules.AcumulacionAuras)
local SummonerConfig = require(ReplicatedStorage.Configs.SummonerConfig)
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local Signal = require(ReplicatedStorage.Modules.Signal)
local Geometria = require(ReplicatedStorage.Modules.Geometria)
local EfectosCombate = require(ReplicatedStorage.Modules.EfectosCombate)
local ReglasElementales = require(ReplicatedStorage.Modules.ReglasElementales)
local ElementalTempleConfig = require(ReplicatedStorage.Configs.ElementalTempleConfig)
local LibroCobros = require(ReplicatedStorage.Modules.LibroCobros)
local ItemCatalog = require(ReplicatedStorage.Configs.ItemCatalog)
local ForjaConfig = require(ReplicatedStorage.Configs.ForjaConfig)
local DataManager = require(script.Parent.Parent.DataManager)
local BandoManager = require(script.Parent.Parent.BandoManager)
local Estadisticas = require(script.Parent.Estadisticas)
local NpcsPrueba = require(script.Parent.Parent.Pruebas.NpcsPrueba)

type Habilidad = ClassConfig.Habilidad
type Efecto = ClassConfig.Efecto
type Stat = ClassConfig.Stat
type Stats = Estadisticas.Stats

export type Bando = "Jugadores" | "Enemigos"
export type Estado = "Idle" | "Casting" | "Attacking" | "Stunned" | "Dead"
type Escuela = "Fisico" | "Magico"

type Disipacion = AcumulacionAuras.Disipacion
type Buff = AcumulacionAuras.AuraDe<Stat>
type Periodico = {
	-- Copia de otro (Plaga de Corrupción): no se vuelve a copiar (sin cadena).
	Copia: boolean?,
	Disipacion: Disipacion?,
	Tipo: "Cura" | "Danio",
	Cantidad: number,
	Escuela: Escuela,
	Fuente: Combatiente?,
	Siguiente: number,
	Hasta: number,
	Intervalo: number,
	-- Venenos con nombre: se acumulan en dosis por fuente y nombre (Corte
	-- Venenoso, hasta 3). Sin nombre, cada aplicación es un periódico aparte.
	Veneno: string?,
	Dosis: number,
	PorDosis: number,
}
type Casteo = {
	Id: number,
	Habilidad: Habilidad,
	Indice: number,
	Objetivo: Combatiente?,
	Punto: Vector3?, -- modo apuntado: hacia dónde apuntaba la mira
	Apunte: Vector3?,
	JugadorObjetivo: Player?,
	PosInicio: Vector3,
	Fin: number,
	-- Mago Elemental: generación de la consagración al empezar. Si cambió al
	-- terminar el casteo (se consagró a otro elemento), no sale.
	GenElemental: number?,
}

export type Combatiente = {
	Modelo: Model,
	Humanoid: Humanoid,
	Raiz: BasePart,
	Player: Player?,
	Bando: Bando,
	Nombre: string,
	Nivel: number,
	Stats: Stats,
	Mana: number,
	-- Opcional: quién puede atacarlo. Lo usa el núcleo de un castillo, que solo
	-- recibe golpes de la hermandad atacante mientras dura el asedio. Si no
	-- está, valen las reglas normales de bando.
	SoloLoAtaca: ((Combatiente) -> boolean)?,
	Estado: Estado,
	BloqueoHasta: number,
	AturdidoHasta: number,
	-- Profeta (25/12): dormido (se corta al recibir daño) o con miedo. Usan el
	-- mismo estado que el aturdimiento.
	DormidoHasta: number?,
	MiedoHasta: number?,
	ParryHasta: number,
	ParryListo: number,
	InvisibleHasta: number,
	InmuneAturdirHasta: number, -- rendimientos decrecientes: tras un aturdimiento, unos segundos de inmunidad
	-- Resistencia numérica al aturdimiento (1 normal; Raid Bosses 0.5). NO dice
	-- quién es jefe: eso es el atributo `Rango` (CombatManager.EsJefe).
	ReduccionAturdir: number,
	-- Factor de maná máximo aplicado en el último recálculo (Avatar).
	FactorManaAplicado: number?,
	FactorVidaAbsolutaAplicado: number?,
	TransparenciasOriginales: { [Instance]: number }?,
	Casteo: Casteo?,
	-- Hasta cuándo no puede EMPEZAR un hechizo con tiempo de lanzamiento (la
	-- interrupción del Arcanista: 1 s). Los instantáneos no se frenan.
	BloqueoCasteoHasta: number?,
	Cooldowns: { [string]: number },
	Buffs: { Buff },
	-- Bonos en puntos porcentuales a probabilidades (crítico, esquiva): +30 es
	-- +0.30, con el tope de la estadística.
	Bonos: { EfectosCombate.Bono },
	Periodicos: { Periodico },
	-- Ceguera: sus golpes físicos directos fallan con ClassConfig.FalloCeguera.
	CegadoHasta: number,
	-- Estados del hito 5, todos por tiempo (vencen solos; nada se "restaura"):
	--   crítico garantizado y inmunidad a control (Danza de Sombras),
	--   aceleración de los ataques: recargas de ataque y bloqueo global por un
	--   factor, con piso (Danza), y la ventana de rendimientos del silencio.
	CriticoGarantizadoHasta: number,
	InmuneControlHasta: number,
	AceleracionAtaque: { Factor: number, Hasta: number }?,
	SilenciadoInmuneHasta: number,
	-- Señuelo (Sombra Persistente): un combatiente del bando de su dueño que
	-- atrae a los monstruos. No da recompensas ni ataca.
	EsSenuelo: boolean,
	Duenio: Combatiente?,
	-- Invocación de un Summoner (RegistrarInvocacion): lanza las habilidades
	-- de su arquetipo con la recarga del dueño, da sus recompensas y su PvP al
	-- dueño (jugadorDe) y es la que recibe la amenaza. docs/summoner.md H2–H5.
	EsInvocacion: boolean,
	UltimoCombate: number,
	MultiplicadorDanio: number, -- Furia de los RaidBlox
	ProvocadoPor: Combatiente?,
	ProvocadoHasta: number,
	Escudo: number, -- daño que todavía absorbe
	EscudoHasta: number,
	SilenciadoHasta: number,
	IgnoraArmaduraHasta: number,
	ReduccionDanio: number, -- 0..1
	ReduccionHasta: number,
	-- Sigilo: qué clase de ocultamiento (`"Basico"` del Asesino, `"Vanish"`, o
	-- nil para la invisibilidad genérica de un efecto) y si recibir daño lo rompe.
	SigiloModo: string?,
	SigiloRompeConDanio: boolean,
	-- Qué hace este ocultamiento con la amenaza de los jefes: nil no la toca;
	-- 0.5 la deja en la mitad (Vanish). Los monstruos comunes siempre lo pierden.
	SigiloAmenazaJefe: number?,
	SigiloIndetectable: boolean,
	-- Mientras se ejecuta una habilidad lanzada estando oculto: lo leen los
	-- modificadores de golpe (el multiplicador de apertura del Asesino). Se
	-- prende y se apaga dentro de la misma ejecución, sin ceder el hilo.
	AtaqueDesdeSigilo: boolean,
	Conexiones: { RBXScriptConnection },
}

-- Lo que pasó con un golpe directo de una habilidad. `Principal` dice si era
-- el objetivo elegido (en un área o un cono hay varios alcanzados y uno solo
-- principal: los combos se ganan sobre ese, no una vez por cada alcanzado).
export type ResultadoGolpe = {
	Impacto: boolean,
	Danio: number,
	Critico: boolean,
	Espalda: boolean,
	Principal: boolean,
}

-- Modificador de golpe: lo registra una clase para cambiar un golpe antes de
-- calcularlo (multiplicador, crítico forzado). Ej.: el finalizador de combos.
type ModificadorGolpe = (fuente: Combatiente, objetivo: Combatiente, hab: Habilidad?) -> (number, boolean)

-- Mecánica propia de una habilidad (Habilidad.Especial). `Puede` devuelve el
-- motivo por el que no se puede usar (o nil); `Hacer` corre al ejecutarla,
-- después de cobrar el recurso y aplicar los efectos normales. `apunte`: el
-- punto del mundo hacia donde se apuntó (solo habilidades con `Balistica`;
-- es la intención del cliente, ya con números finitos, no un impacto).
type ValidarEspecial = (
	c: Combatiente,
	hab: Habilidad,
	objetivo: Combatiente?,
	apunte: Vector3?,
	jugadorObjetivo: Player?
) -> string?
export type Especial = {
	Puede: ValidarEspecial?,
	Hacer: (c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?, jugadorObjetivo: Player?) -> (),
}

-- Modificadores de clase por escuela y por recurso (Bardo y Bufón, hito B).
-- Genéricos: el motor no sabe de qué clase vienen. Cada campo es opcional y
-- el motor acota lo que devuelven (un modificador roto o que devuelve NaN no
-- cambia nada). Sin modificadores registrados, todo es igual que antes.
--   Stat         % extra de Ataque/Poder/Defensa (se suma a las auras, dentro
--                del tope de reducción de Defensa)
--   Defensa      % extra de defensa contra una escuela (después del tope)
--   Critico      probabilidad extra de crítico (0..1) por escuela, antes del tope
--   AnularCriticoForzado  ¿se anula este crítico FORZADO de `fuente`? (lo consume)
--   Fallo        probabilidad extra de fallar un golpe directo de `fuente`
--   Infligido    × al daño que `fuente` inflige con esa escuela
--   Recibido     × al daño que recibe `objetivo` de esa escuela
--   Absorber     escudos por escuela: cuánto absorbe de `cantidad`
--   Cadencia     ≥ 1: cuántas veces más rápido recarga ese ataque (Cat I)
--   Casteo       ≥ 1: velocidad de casteo
--   Costo        ≤ 1: factor del costo de esa habilidad
--   Recarga      ≤ 1: factor de la recarga (nunca en `RecargaExacta`)
--   RegenMana    0,5..3: factor de la regeneración de maná (< 1: Supresión
--                Mágica del Chamán)
--   VidaMaxima   ≥ 1: factor de la vida máxima (RecalcularJugador)
--   CuraRecibida 0..1.35: factor de las curas que recibe
--   Empuje       0..1: factor del empuje que recibe
--   Restriccion  motivo por el que no puede lanzar esa habilidad (antes de cobrar)
--   Efectos      estados extra para el marco de objetivo
--   Purificar    quita sus debilitamientos (CombatManager.Purificar); cuántos
-- Del Chamán (22/12), genéricos como todos:
--   DefensaFactor  0..1: factor de la defensa EFECTIVA contra esa escuela,
--                después de todo (topes incluidos). Vale el menor. 0 = sin
--                defensa (Juicio de los Espíritus). La base no se toca.
--   NeutralizarDefensa  ¿se ignoran sus mejoras POSITIVAS de defensa (auras y
--                defensa por escuela)? Las negativas siguen.
--   CriticoRecibido ≥ 1: × al daño de un golpe CRÍTICO de `fuente` a `objetivo`
--   BloqueaCura  ¿se bloquea esta cura de `fuente` a `objetivo`? (externa)
--   CasteoLento  0,25..1: factor de velocidad de casteo (< 1 = más lento);
--                vale el menor y multiplica al de las aceleraciones
--   SinRecarga   ¿esta habilidad no pone recarga ni la espera ahora? (Avatar)
--   IgnorarResistenciaElemental  ¿se ignora la resistencia elemental?
--   BloqueaSigilo motivo por el que no puede entrar en sigilo (o nil)
--   Fallo también lo usa la Confusión del Chamán en PvP.
-- Del Archimago (25/12), genéricos como todos (sin registrarlos, nada cambia):
--   Instantaneo  ¿este casteo ordinario sale instantáneo? (Claridad, Legado).
--                Nunca en una habilidad con `CasteoFijo` (Meditación).
--   CostoCero    ¿el costo de lanzar esta habilidad es cero? (Legado). No es
--                crédito: un costo cero no devuelve nada.
--   ManaMaxima   1..2: factor del maná máximo (Avatar). Al cambiar el factor
--                se conserva el maná ABSOLUTO (no rellena ni vacía), con tope.
--   Invulnerable ¿el objetivo es inmune a daño y a efectos hostiles ahora?
--                Igual que la fase protegida `Invulnerable` de un encuentro.
export type Modificadores = {
	Stat: ((c: Combatiente, stat: Stat) -> number)?,
	Defensa: ((objetivo: Combatiente, escuela: Escuela) -> number)?,
	Critico: ((fuente: Combatiente, escuela: Escuela) -> number)?,
	AnularCriticoForzado: ((fuente: Combatiente, objetivo: Combatiente) -> boolean)?,
	Fallo: ((fuente: Combatiente) -> number)?,
	Infligido: ((fuente: Combatiente, objetivo: Combatiente, escuela: Escuela) -> number)?,
	Recibido: ((objetivo: Combatiente, escuela: Escuela) -> number)?,
	Absorber: ((objetivo: Combatiente, escuela: Escuela, cantidad: number) -> number)?,
	Cadencia: ((c: Combatiente, hab: Habilidad) -> number)?,
	Casteo: ((c: Combatiente) -> number)?,
	Costo: ((c: Combatiente, hab: Habilidad) -> number)?,
	Recarga: ((c: Combatiente, hab: Habilidad) -> number)?,
	RegenMana: ((c: Combatiente) -> number)?,
	VidaMaxima: ((c: Combatiente) -> number)?,
	CuraRecibida: ((c: Combatiente) -> number)?,
	DuracionDebuff: ((c: Combatiente, nivel: number) -> number)?,
	ResisteInterrupcion: ((c: Combatiente) -> number)?,
	Empuje: ((c: Combatiente) -> number)?,
	Restriccion: ((c: Combatiente, hab: Habilidad) -> string?)?,
	-- Bloqueo (Paladín): cuánto del golpe para un bloqueo legítimo (escudo
	-- físico equipado, leído en el servidor). Va después de los modificadores
	-- de daño recibido y antes de las absorciones. Solo golpes con fuente.
	Bloqueo: ((objetivo: Combatiente, fuente: Combatiente, escuela: Escuela, cantidad: number) -> number)?,
	Efectos: ((c: Combatiente) -> { { Nombre: string, Hasta: number, Bueno: boolean } })?,
	Purificar: ((c: Combatiente) -> number)?,
	DefensaFactor: ((objetivo: Combatiente, escuela: Escuela) -> number)?,
	NeutralizarDefensa: ((objetivo: Combatiente) -> boolean)?,
	CriticoRecibido: ((fuente: Combatiente, objetivo: Combatiente) -> number)?,
	BloqueaCura: ((fuente: Combatiente, objetivo: Combatiente) -> boolean)?,
	CasteoLento: ((c: Combatiente) -> number)?,
	SinRecarga: ((c: Combatiente, hab: Habilidad) -> boolean)?,
	IgnorarResistenciaElemental: ((objetivo: Combatiente) -> boolean)?,
	BloqueaSigilo: ((c: Combatiente) -> string?)?,
	Instantaneo: ((c: Combatiente, hab: Habilidad) -> boolean)?,
	CostoCero: ((c: Combatiente, hab: Habilidad) -> boolean)?,
	ManaMaxima: ((c: Combatiente) -> number)?,
	Invulnerable: ((objetivo: Combatiente) -> boolean)?,
	-- Profeta (25/12), genéricos y apagados para las demás clases:
	--   Precision           puntos de impacto (0..0,5) que restan a la falla
	--                       por nivel y a la esquiva del objetivo (nunca más
	--                       de la mitad de cada una).
	--   Esquiva             puntos de esquiva extra (0..0,5); el tope del motor
	--                       sigue valiendo.
	--   RegenVida           factor de la regeneración natural de vida (1..2).
	--   ResistenciaElemental  resistencia extra (0..0,5) a un elemento; nunca
	--                       llega a la inmunidad (tope 0,9 si no la tenía).
	--   DuracionControl     factor de duración de aturdir, inmovilizar y
	--                       silenciar (0,5..1); vale el menor.
	--   CuraHecha           factor de las curas que hace la fuente (1..1,5).
	--   VidaMaximaAbsoluta  factor de vida máxima (1..1,5) que conserva la
	--                       vida ABSOLUTA al cambiar (no cura al subir).
	--   DanioCritico        factor extra del daño crítico de la fuente (1..3).
	--   DefensaCritico      factor del daño crítico que recibe (0,5..1).
	--   ElementoAtaque      elemento de los golpes físicos sin elemento (arma
	--                       sagrada).
	--   ResistenciaMental   probabilidad (0..0,9) de resistir Dormir, Miedo e
	--                       Inmovilizar.
	--   DuracionControl recibe además el tipo ("Aturdir", "Inmovilizar",
	--   "Silenciar", "Dormir", "Miedo").
	DanioCritico: ((fuente: Combatiente) -> number)?,
	DefensaCritico: ((objetivo: Combatiente) -> number)?,
	ElementoAtaque: ((fuente: Combatiente, hab: Habilidad?) -> string?)?,
	ResistenciaMental: ((c: Combatiente) -> number)?,
	Precision: ((fuente: Combatiente) -> number)?,
	Esquiva: ((c: Combatiente) -> number)?,
	RegenVida: ((c: Combatiente) -> number)?,
	ResistenciaElemental: ((objetivo: Combatiente, elemento: string) -> number)?,
	DuracionControl: ((c: Combatiente, tipo: string?) -> number)?,
	CuraHecha: ((fuente: Combatiente) -> number)?,
	VidaMaximaAbsoluta: ((c: Combatiente) -> number)?,
}

local CombatManager = {}

-- Resultado de UN golpe que entró a la tubería de daño (aplicarDanio), con un
-- identificador único: lo paró un parry, lo anuló una invulnerabilidad, se
-- bloqueó, se absorbió, se redirigió, se previno la muerte o sacó vida. Sale
-- una sola vez por golpe, en el mismo paso (sin ceder el hilo). Lo usa el
-- Paladín para ganar Fe solo con golpes hostiles reales (DanioAplicado no
-- cubre el parry ni el bloqueo). `Original` = el golpe del que salió una
-- porción redirigida (esa porción no se vuelve a redirigir).
export type Impacto = {
	Id: number,
	Original: number?,
	Fuente: Combatiente?,
	Objetivo: Combatiente,
	Escuela: Escuela,
	Entrante: number,
	-- Lo que quedó después de los modificadores de daño infligido y recibido
	-- (antes de bloqueos y absorciones). Lo usa el Legado del Chamán para
	-- medir el daño que evitó una maldición (contrafáctico, sin re-aplicar).
	Modificado: number?,
	Bloqueado: number,
	Absorbido: number,
	Redirigido: number,
	AHp: number,
	Parry: boolean,
	Prevenido: boolean,
	Inmune: boolean,
	-- Archimago (25/12): un tick de daño en el tiempo, y un daño que es el
	-- reflejo de otro (no se vuelve a reflejar ni dispara reacciones).
	Periodico: boolean?,
	Reflejo: boolean?,
}

-- Redirección (Paladín): quién se lleva qué parte de un golpe. Devuelve el
-- guardián y la porción (antes de las mitigaciones de cada destinatario).
export type Redireccion = (
	fuente: Combatiente,
	objetivo: Combatiente,
	cantidad: number,
	escuela: Escuela
) -> (Combatiente?, number)

-- Señales para otros sistemas (amenaza, aportes a jefes, recompensas).
CombatManager.DanioAplicado = Signal.new() :: Signal.Signal<Combatiente?, Combatiente, number, number>
CombatManager.ImpactoResuelto = Signal.new() :: Signal.Signal<Impacto>
CombatManager.CuraAplicada = Signal.new() :: Signal.Signal<Combatiente, Combatiente, number>
CombatManager.Murio = Signal.new() :: Signal.Signal<Combatiente, Combatiente?>
CombatManager.Provocado = Signal.new() :: Signal.Signal<Combatiente, Combatiente, number>
CombatManager.InvisibilidadIniciada = Signal.new() :: Signal.Signal<Combatiente>
-- (npc, quien lo confundió, segundos): el NPC deja de perseguirlo.
-- El combatiente de un jugador quedó creado (al entrar y en cada reaparición).
CombatManager.JugadorListo = Signal.new() :: Signal.Signal<Player, Combatiente>
CombatManager.AgroPerdido = Signal.new() :: Signal.Signal<Combatiente, Combatiente, number>
-- Un golpe directo de una habilidad terminó de resolverse (pegó o no). Lo
-- escuchan las clases que ganan algo al pegar: los combos del Asesino.
CombatManager.GolpeResuelto = Signal.new() :: Signal.Signal<Combatiente, Combatiente, Habilidad?, ResultadoGolpe>
-- Alguien salió del sigilo (motivo: "Ataque", "Danio", "Detectado", "Tiempo",
-- "Voluntad", "Muerte"). Para la interfaz y la clase.
CombatManager.SigiloTerminado = Signal.new() :: Signal.Signal<Combatiente, string>

local especiales: { [string]: Especial } = {}
local revalidacionesEspeciales: { [string]: ValidarEspecial } = {}
-- Prevención de muerte: (objetivo, fuente, daño letal) -> vida nueva o nil.
type PrevencionMuerte = (Combatiente, Combatiente?, number) -> number?
local prevencionesMuerte: { PrevencionMuerte } = {}
local ordenDisipacion = 0
local ultimaPrevencion: { [Combatiente]: number } = {}
local pausaPrevencion: { [Combatiente]: number } = {}
local modificadoresGolpe: { ModificadorGolpe } = {}
local modificadores: { Modificadores } = {}

-- Llama a un modificador numérico; lo que no es un número finito, o falla,
-- vale `neutro`. Acota a [minimo, maximo].
local function numeroMod(fn: any, neutro: number, minimo: number, maximo: number, ...: any): number
	local ok, v = pcall(fn, ...)
	if ok and typeof(v) == "number" and v == v and v > -math.huge and v < math.huge then
		return math.clamp(v, minimo, maximo)
	end
	return neutro
end
-- Multiplicador del impacto balístico en curso (caída por distancia). Solo
-- vale distinto de 1 dentro de CombatManager.ImpactoBalistico, que es
-- sincrónico: lo pone, aplica los efectos y lo vuelve a 1.
local multiplicadorImpacto = 1
-- Potencia del impacto balístico en curso (Ojo del Caza-Dioses): crítico
-- forzado y defensa ignorada para ESE golpe. Igual que el multiplicador: solo
-- vale dentro de ImpactoBalistico, que es sincrónico.
local potenciaImpacto: { Critico: boolean, IgnorarArmadura: boolean }? = nil
-- Desarmados (Disparo de Desarme): hasta cuándo. Inmunes al empuje
-- (Concentración Zen): hasta cuándo. Barreras temporales que frenan el
-- ataque cuerpo a cuerpo de los NPC (Muro de Estacas).
-- Velocidad de casteo y lentitud de ataque, por fuente (Summoner, hito F).
type Factor = { Factor: number, Hasta: number }
local velocidadesCasteo: { [Combatiente]: { [string]: Factor } } = setmetatable({}, { __mode = "k" }) :: any
local lentitudesAtaque: { [Combatiente]: { [string]: Factor } } = setmetatable({}, { __mode = "k" }) :: any

-- Cuánto más rápido castea `c` ahora (≥ 1): la mayor de sus fuentes vigentes.
local function factorCasteo(c: Combatiente): number
	local mejor = 1
	-- Modificadores (Ballet del Conjuro Acelerado): vale el mayor, como las
	-- fuentes de abajo; nunca se multiplican entre sí.
	for _, m in modificadores do
		local fn = m.Casteo
		if fn then
			mejor = math.max(mejor, numeroMod(fn, 1, 1, 2, c))
		end
	end
	-- Lentitud de casteo (Fatiga Extrema del Chamán): vale la peor y
	-- multiplica a la mejor aceleración.
	local lento = 1
	for _, m in modificadores do
		local fn = m.CasteoLento
		if fn then
			lento = math.min(lento, numeroMod(fn, 1, 0.25, 1, c))
		end
	end
	local lista = velocidadesCasteo[c]
	if not lista then
		return mejor * lento
	end
	local t = Workspace:GetServerTimeNow()
	for fuente, v in lista do
		if v.Hasta <= t then
			lista[fuente] = nil
		elseif v.Factor > mejor then
			mejor = v.Factor
		end
	end
	return mejor * lento
end
local desarmados: { [Combatiente]: number } = {}
local inmunesEmpuje: { [Combatiente]: number } = {}
local empujeJugador: ((Combatiente, Combatiente, number) -> ())? = nil
local barreras: { Instance } = {}
-- Campos que rechazan golpes cuerpo a cuerpo (Dominio de la Distancia):
-- dicen si el ataque de `atacante` contra `objetivo` se rechaza.
type RechazoCuerpoACuerpo = (atacante: Combatiente, objetivo: Combatiente) -> boolean
local rechazosCuerpoACuerpo: { RechazoCuerpoACuerpo } = {}

local function rechazaCuerpoACuerpo(atacante: Combatiente, objetivo: Combatiente): boolean
	for _, fn in rechazosCuerpoACuerpo do
		local ok, si = pcall(fn, atacante, objetivo)
		if ok and si == true then
			return true
		end
	end
	return false
end
-- Modificadores de alcance de las clases (Instinto de Cazador: ×1,2 solo al
-- ataque básico). Devuelven un factor; 1 = sin cambio.
type ModificadorAlcance = (c: Combatiente, hab: Habilidad) -> number
local modificadoresAlcance: { ModificadorAlcance } = {}
-- Factores de velocidad por combatiente: la velocidad real es la base por el
-- producto de los factores vigentes. Inmovilizar es un factor 0, ralentizar es
-- 0.65, el sigilo del Asesino es 0.7. Antes cada efecto guardaba y devolvía
-- la velocidad por su cuenta, y dos a la vez se pisaban.
type Velocidad = {
	Base: number,
	Aplicada: number, -- lo último que escribimos, para notar si otro sistema la cambió
	Producto: number, -- el producto de factores con el que se escribió `Aplicada`
	Factores: { [string]: { Factor: number, Hasta: number, Disipacion: Disipacion? } },
}
local velocidades: { [Combatiente]: Velocidad } = {}
local silenciosDisipables: { [Combatiente]: Disipacion } = {}
-- Recargas largas (ClassConfig.CooldownLargo o más): sobreviven a morir.
local cooldownsLargos: { [Player]: { [string]: number } } = {}
-- Paredes que cortan las habilidades a distancia.
local obstaculos: { Instance } = {}
-- Inmovilizados y hasta cuándo (para mostrarlo). La velocidad la maneja el
-- sistema de factores de abajo, con un factor 0.
local inmoviles: { [Combatiente]: { Hasta: number } } = {}
-- Confundidos (Hex de Desorientación del Chamán) y hasta cuándo.
local confundidos: { [Combatiente]: number } = setmetatable({}, { __mode = "k" }) :: any

local combatientes: { [Model]: Combatiente } = {}
local porJugador: { [Player]: Combatiente } = {}
local contadorCasteos = 0
local iniciado = false

local DISTANCIA_EVENTOS = 150 -- studs: quién recibe los números flotantes

local function ahora(): number
	return Workspace:GetServerTimeNow()
end

------------------------------------------------------------------------
-- Utilidades
------------------------------------------------------------------------

local function vivo(c: Combatiente): boolean
	return c.Estado ~= "Dead" and c.Humanoid.Health > 0 and c.Modelo.Parent ~= nil
end

-- Inmune al control de masas elegible (Danza de Sombras): aturdir,
-- inmovilizar, silenciar, interrumpir, ralentizar y cegar. Avisa en pantalla.
-- Rango por metadatos explícitos (atributo `Rango`; EfectosCombate.RangoDe).
local function jerarquiaDe(c: Combatiente): EfectosCombate.Rango
	if c.Player then
		return "Comun"
	end
	local m = c.Modelo
	return EfectosCombate.RangoDe(
		m:GetAttribute("Rango"),
		m:GetAttribute("RaidBlox"),
		m:GetAttribute("JefeMazmorra"),
		m:GetAttribute("Elite")
	)
end

local function esJefe(c: Combatiente): boolean
	return EfectosCombate.EsJefe(jerarquiaDe(c))
end

local function inmuneControl(c: Combatiente): boolean
	return c.InmuneControlHasta > ahora()
end

local function statEfectivo(c: Combatiente, stat: Stat, escuela: Escuela?): number
	-- Contra un golpe mágico cuenta la defensa mágica (joyería, 25/12); quien no
	-- la tiene usa la física, como cuando había una sola.
	local valor = if stat == "Defensa" and escuela == "Magico"
		then (c.Stats.DefensaMagica or c.Stats.Defensa)
		else c.Stats[stat]
	local t = ahora()
	local extra = 0
	for _, m in modificadores do
		local fn = m.Stat
		if fn then
			extra += numeroMod(fn, 0, -100, 200, c, stat)
		end
	end
	-- La suma de auras la decide AcumulacionAuras: entre auras idénticas del
	-- Buffer de varios Summoners cuenta solo la mayor (política aprobada el
	-- 12/12); todo lo demás se suma como siempre.
	-- Inversión de Estadísticas (Chamán): sus mejoras POSITIVAS de defensa no
	-- cuentan mientras dure; los buffs siguen ahí y vuelven a valer solos.
	local neutralizar = false
	if stat == "Defensa" then
		for _, m in modificadores do
			local fn = m.NeutralizarDefensa
			if fn then
				local ok, si = pcall(fn, c)
				if ok and si == true then
					neutralizar = true
					break
				end
			end
		end
	end
	local buffs = c.Buffs
	if neutralizar then
		local negativos = {}
		for _, b in buffs do
			if b.Stat ~= "Defensa" or b.Porcentaje < 0 then
				table.insert(negativos, b)
			end
		end
		buffs = negativos
		extra = math.min(extra, 0)
	end
	extra += AcumulacionAuras.Total(
		buffs,
		stat,
		t,
		ClassConfig.PoliticaAurasRepetidas,
		SummonerConfig.AurasNoAcumulables
	)
	if stat == "Defensa" then
		extra = math.max(extra, -ClassConfig.ReduccionDefensaMaxima)
		-- Defensa contra una escuela (Cantos del Bardo): se suma después del
		-- tope de reducción, así no compensa a medias un debuff ajeno.
		if escuela and not neutralizar then
			for _, m in modificadores do
				local fn = m.Defensa
				if fn then
					extra += numeroMod(fn, 0, 0, 200, c, escuela)
				end
			end
		end
		-- Maldiciones del Chamán sobre la defensa EFECTIVA contra esa escuela:
		-- vale el menor factor (no se multiplican entre sí) y va al final.
		if escuela then
			local factor = 1
			for _, m in modificadores do
				local fn = m.DefensaFactor
				if fn then
					factor = math.min(factor, numeroMod(fn, 1, 0, 1, c, escuela))
				end
			end
			return valor * (1 + extra / 100) * factor
		end
	end
	return valor * (1 + extra / 100)
end

-- Probabilidad extra de crítico de los modificadores para esa escuela.
local function criticoExtra(c: Combatiente, escuela: Escuela): number
	local extra = 0
	for _, m in modificadores do
		local fn = m.Critico
		if fn then
			extra += numeroMod(fn, 0, 0, 1, c, escuela)
		end
	end
	return extra
end

-- Probabilidad efectiva de crítico o esquiva, con bonos y tope.
local function probabilidad(c: Combatiente, stat: "Critico" | "Esquiva", extra: number?): number
	local tope = if stat == "Critico" then ClassConfig.CriticoMaximo else ClassConfig.EsquivaMaximaTemporal
	if stat == "Esquiva" then
		for _, m in modificadores do
			local fn = m.Esquiva
			if fn then
				extra = (extra or 0) + numeroMod(fn, 0, -0.5, 0.5, c)
			end
		end
	end
	return EfectosCombate.Probabilidad(c.Stats[stat] + (extra or 0), c.Bonos, stat, ahora(), tope)
end

local function distancia(a: Combatiente, b: Combatiente): number
	return (a.Raiz.Position - b.Raiz.Position).Magnitude
end

-- Buffer reusado por `emitir`. Se puede compartir porque `emitir` no cede el
-- hilo: llena, manda y vuelve.
local destinatarios: { Player } = {}

-- Envía un evento visual a los jugadores cercanos a una posición.
--
-- Recorre `porJugador` y no `Players:GetPlayers()`: ahí está la raíz ya resuelta,
-- sin un `FindFirstChild` por jugador. Esto corre en cada golpe, cada cura, cada
-- tick de daño en el tiempo y cada estado anunciado, así que un AoE de 5
-- objetivos con 3 efectos son 15 pasadas en un frame; antes cada una alocaba una
-- tabla nueva y hacía una búsqueda por nombre por jugador conectado.
local function emitir(posicion: Vector3, tipo: string, modelo: Model, valor: any, extra: any?)
	table.clear(destinatarios)
	for player, c in porJugador do
		if (c.Raiz.Position - posicion).Magnitude <= DISTANCIA_EVENTOS then
			table.insert(destinatarios, player)
		end
	end
	NetworkBridge.Server.FireList("CombateEvento", destinatarios, tipo, modelo, valor, extra)
end

local function avisar(player: Player?, texto: string)
	if player then
		NetworkBridge.Server.FireClient("Notificacion", player, texto, "Error")
	end
end

-- Lazy: resuelve transiciones por tiempo (fin de aturdimiento y de GCD).
local function actualizarEstado(c: Combatiente)
	if not vivo(c) then
		c.Estado = "Dead"
		return
	end
	local t = ahora()
	if c.Estado == "Stunned" and t >= c.AturdidoHasta then
		c.Estado = "Idle"
	end
	if c.Estado == "Attacking" and t >= c.BloqueoHasta then
		c.Estado = "Idle"
	end
	-- Red de seguridad: un casteo nunca puede quedar colgado.
	local casteo = c.Casteo
	if c.Estado == "Casting" and (not casteo or t > casteo.Fin + 1) then
		c.Estado = "Idle"
		c.Casteo = nil
	end
end

local function sincronizarMana(c: Combatiente)
	local player = c.Player
	if player then
		player:SetAttribute("Mana", math.floor(c.Mana))
		player:SetAttribute("ManaMax", c.Stats.ManaMax)
	end
end

-- Nombre del recurso de la clase del jugador ("maná" o "stamina").
local function nombreRecurso(c: Combatiente): string
	local player = c.Player
	local datos = player and DataManager.GetData(player)
	local def = datos and ClassConfig.Clases[datos.Clase]
	return string.lower((def and def.Recurso) or "Maná")
end

local function marcarCombate(c: Combatiente)
	local t = ahora()
	c.UltimoCombate = t
	-- Una invocación que pelea (o a la que le pegan) pone en combate a su
	-- dueño: sin esto, el Summoner regeneraba, viajaba o cambiaba de bando
	-- mientras su entidad peleaba (revisión independiente, hallazgo 2).
	local duenio = c.Duenio
	if c.EsInvocacion and duenio then
		duenio.UltimoCombate = t
	end
end

------------------------------------------------------------------------
-- Invisibilidad
------------------------------------------------------------------------

local function aplicarTransparencia(c: Combatiente, invisible: boolean)
	if invisible then
		-- Guarda la transparencia original de cada parte para restaurarla igual.
		local originales: { [Instance]: number } = c.TransparenciasOriginales or {}
		for _, objeto in c.Modelo:GetDescendants() do
			local visible = (objeto:IsA("BasePart") and objeto.Name ~= "HumanoidRootPart") or objeto:IsA("Decal")
			if visible then
				local parte = objeto :: any -- BasePart o Decal: ambos tienen Transparency
				if originales[objeto] == nil then
					originales[objeto] = parte.Transparency
				end
				parte.Transparency = math.max(parte.Transparency, 0.75)
			end
		end
		c.TransparenciasOriginales = originales
	else
		local originales = c.TransparenciasOriginales
		if originales then
			for objeto, valor in originales do
				if objeto.Parent and (objeto:IsA("BasePart") or objeto:IsA("Decal")) then
					(objeto :: any).Transparency = valor
				end
			end
		end
		c.TransparenciasOriginales = nil
	end
end

------------------------------------------------------------------------
-- Velocidad: una base y factores con vencimiento
------------------------------------------------------------------------

local function recalcularVelocidad(c: Combatiente)
	local v = velocidades[c]
	if not v then
		return
	end
	local h = c.Humanoid
	-- Otro sistema la cambió mientras había factores (una montura, la
	-- Adrenalina del Chatarrero): esa pasa a ser la base, para no pisarlo.
	if math.abs(h.WalkSpeed - v.Aplicada) > 0.01 then
		v.Base = if v.Producto > 0 then h.WalkSpeed / v.Producto else h.WalkSpeed
	end
	local t = ahora()
	local producto = 1
	local alguno = false
	for nombre, f in v.Factores do
		if f.Hasta > t then
			producto *= f.Factor
			alguno = true
		else
			v.Factores[nombre] = nil
		end
	end
	if not alguno then
		h.WalkSpeed = v.Base
		velocidades[c] = nil
		return
	end
	v.Producto = producto
	v.Aplicada = v.Base * producto
	h.WalkSpeed = v.Aplicada
end

-- Multiplica la velocidad de un combatiente por `factor` durante `duracion`.
-- El mismo `nombre` reemplaza al anterior (no se acumula consigo mismo).
-- Bajar la velocidad de un jugador no necesita al anti-cheat: solo lo
-- necesita subirla. Contra un cliente modificado que ignore la velocidad del
-- servidor, esto no protege: el movimiento del personaje es del cliente.
function CombatManager.AplicarFactorVelocidad(
	c: Combatiente,
	nombre: string,
	factor: number,
	duracion: number,
	disipacion: Disipacion?
)
	if not vivo(c) then
		return
	end
	local v = velocidades[c]
	if not v then
		local actual = c.Humanoid.WalkSpeed
		v = { Base = actual, Aplicada = actual, Producto = 1, Factores = {} }
		velocidades[c] = v
	end
	v.Factores[nombre] = { Factor = math.max(0, factor), Hasta = ahora() + duracion, Disipacion = disipacion }
	recalcularVelocidad(c)
end

function CombatManager.QuitarFactorVelocidad(c: Combatiente, nombre: string)
	local v = velocidades[c]
	if v and v.Factores[nombre] then
		v.Factores[nombre] = nil
		recalcularVelocidad(c)
	end
end

-- Quita las ralentizaciones (y nada más: ni la inmovilización ni el sigilo).
-- Devuelve cuántas quitó.
function CombatManager.LimpiarRalentizaciones(c: Combatiente): number
	local v = velocidades[c]
	if not v then
		return 0
	end
	local quitadas = 0
	for nombre in table.clone(v.Factores) do
		if EfectosCombate.EsRalentizacion(nombre) then
			v.Factores[nombre] = nil
			quitadas += 1
		end
	end
	if quitadas > 0 then
		recalcularVelocidad(c)
	end
	return quitadas
end

------------------------------------------------------------------------
-- Sigilo
------------------------------------------------------------------------

local function terminarInvisibilidad(c: Combatiente, motivo: string?)
	if c.InvisibleHasta > 0 then
		c.InvisibleHasta = 0
		aplicarTransparencia(c, false)
		c.SigiloModo = nil
		c.SigiloRompeConDanio = false
		c.SigiloAmenazaJefe = nil
		c.SigiloIndetectable = false
		CombatManager.QuitarFactorVelocidad(c, "Sigilo")
		local player = c.Player
		if player then
			player:SetAttribute("Sigilo", nil)
			player:SetAttribute("SigiloHasta", nil)
		end
		CombatManager.SigiloTerminado:Fire(c, motivo or "Tiempo")
	end
end

-- Cómo se oculta alguien. Todo es opcional: sin opciones es la invisibilidad
-- genérica de un efecto (no la rompe el daño, no cambia la velocidad, los jefes
-- conservan su amenaza, se puede detectar).
export type OpcionesSigilo = {
	Modo: string?, -- "Basico" (el sigilo del Asesino), "Vanish"...
	RompeConDanio: boolean?,
	FactorVelocidad: number?,
	-- Multiplica la amenaza de los jefes al ocultarse (Vanish, 0.5). Los
	-- monstruos comunes lo pierden siempre.
	AmenazaJefe: number?,
	-- Nadie lo detecta mientras dure (Vanish: dura poco y es en plena pelea).
	Indetectable: boolean?,
}

-- Oculta a un combatiente. El servidor es el que sabe quién está oculto: los
-- atributos del jugador son solo para que la interfaz lo muestre.
function CombatManager.EntrarSigilo(c: Combatiente, duracion: number, opciones: OpcionesSigilo?)
	if not vivo(c) then
		return
	end
	-- Marcado (Marca del Cazador de Espíritus): no puede volver al sigilo.
	for _, m in modificadores do
		local fn = m.BloqueaSigilo
		if fn then
			local ok, motivo = pcall(fn, c)
			if ok and typeof(motivo) == "string" then
				avisar(c.Player, motivo)
				emitir(c.Raiz.Position, "Estado", c.Modelo, "Marcado")
				return
			end
		end
	end
	local o: OpcionesSigilo = opciones or {}
	local t = ahora()
	c.InvisibleHasta = math.max(c.InvisibleHasta, t + duracion)
	c.SigiloModo = o.Modo
	c.SigiloRompeConDanio = o.RompeConDanio == true
	c.SigiloAmenazaJefe = o.AmenazaJefe
	c.SigiloIndetectable = o.Indetectable == true
	aplicarTransparencia(c, true)
	if o.FactorVelocidad then
		CombatManager.AplicarFactorVelocidad(c, "Sigilo", o.FactorVelocidad, c.InvisibleHasta - t)
	end
	local player = c.Player
	if player then
		player:SetAttribute("Sigilo", o.Modo or "Efecto")
		player:SetAttribute("SigiloHasta", c.InvisibleHasta)
	end
	CombatManager.InvisibilidadIniciada:Fire(c)
end

-- Lo saca del sigilo por un motivo ("Detectado", "Voluntad", ...).
function CombatManager.Revelar(c: Combatiente, motivo: string)
	if c.InvisibleHasta <= 0 then
		return
	end
	terminarInvisibilidad(c, motivo)
	if motivo == "Detectado" then
		emitir(c.Raiz.Position, "Estado", c.Modelo, "¡Detectado!")
	end
end

-- Evento visual para los clientes cercanos (proyectiles del servidor). Usa el
-- mismo remote que el resto del combate (`CombateEvento`): no hay otro canal.
function CombatManager.EmitirVisual(posicion: Vector3, tipo: string, modelo: Model, valor: any, extra: any?)
	emitir(posicion, tipo, modelo, valor, extra)
end

-- Texto flotante sobre un combatiente (ej. el aviso antes de un golpe).
function CombatManager.Anunciar(c: Combatiente, texto: string)
	emitir(c.Raiz.Position, "Estado", c.Modelo, texto)
end

function CombatManager.EsInvisible(c: Combatiente): boolean
	return c.InvisibleHasta > ahora()
end

------------------------------------------------------------------------
-- Daño y cura
------------------------------------------------------------------------

-- Devuelve la vida que realmente le sacó (0 si lo paró, lo absorbió un escudo
-- o ya estaba muerto). El robo de vida y el Sifón curan sobre esto: nunca
-- sobre daño bloqueado o inexistente.
local aplicarDanio: (
	fuente: Combatiente?,
	objetivo: Combatiente,
	cantidad: number,
	escuela: Escuela,
	critico: boolean,
	parryable: boolean,
	bruto: number?,
	origen: number?
) -> number

local contadorImpactos = 0
-- Etiqueta del próximo golpe que entra a aplicarDanio (se pone y se saca en el
-- mismo paso, sin ceder el hilo): tick periódico o reflejo.
local etiquetaImpacto: { Periodico: boolean?, Reflejo: boolean? }? = nil
-- La etiqueta del golpe que está resolviendo aplicarDanio ahora (la leen los
-- modificadores de daño: un reflejo no se amplifica). Ver ImpactoEnCurso.
local etiquetaEnCurso: { Periodico: boolean?, Reflejo: boolean? }? = nil

-- ¿Algún modificador lo hace inmune ahora? (Barrera de Invulnerabilidad).
local function invulnerablePorModificador(objetivo: Combatiente): boolean
	for _, m in modificadores do
		local fn = m.Invulnerable
		if fn then
			local ok, si = pcall(fn, objetivo)
			if ok and si == true then
				return true
			end
		end
	end
	return false
end
local redireccion: Redireccion? = nil

local function morir(c: Combatiente, asesino: Combatiente?)
	if c.Estado == "Dead" then
		return
	end
	c.Estado = "Dead"
	c.Casteo = nil
	table.clear(c.Periodicos)
	table.clear(c.Buffs)
	table.clear(c.Bonos)
	c.CegadoHasta = 0
	-- Los estados de una transformación (Danza) no sobreviven a la muerte.
	c.CriticoGarantizadoHasta = 0
	c.InmuneControlHasta = 0
	c.AceleracionAtaque = nil
	terminarInvisibilidad(c, "Muerte") -- nada de sigilo después de morir
	CombatManager.Murio:Fire(c, asesino)
end

local function curar(fuente: Combatiente, objetivo: Combatiente, cantidad: number, critico: boolean, tope: number?)
	if not vivo(objetivo) or not (cantidad >= 1 and cantidad < math.huge) then
		return
	end
	-- Cura externa bloqueada (Dominio del Vacío del Chamán): la propia sí.
	if fuente ~= objetivo then
		for _, m in modificadores do
			local fn = m.BloqueaCura
			if fn then
				local ok, si = pcall(fn, fuente, objetivo)
				if ok and si == true then
					emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Cura bloqueada")
					return
				end
			end
		end
	end
	-- Curas bloqueadas o recortadas (Banquete del Bufón).
	local factor = 1
	for _, m in modificadores do
		local fn = m.CuraRecibida
		if fn then
			factor *= numeroMod(fn, 1, 0, 1.35, objetivo)
		end
	end
	cantidad *= math.min(factor, 1.35)
	-- Curas más fuertes de quien cura (Legado del Profeta): vale la mayor.
	local hecha = 1
	for _, m in modificadores do
		local fn = m.CuraHecha
		if fn then
			hecha = math.max(hecha, numeroMod(fn, 1, 1, 1.5, fuente))
		end
	end
	cantidad *= hecha
	local h = objetivo.Humanoid
	local real = math.min(math.floor(cantidad), math.floor(h.MaxHealth - h.Health), math.floor(tope or math.huge))
	if real <= 0 then
		return
	end
	h.Health += real
	emitir(objetivo.Raiz.Position, "Cura", objetivo.Modelo, real, critico)
	CombatManager.CuraAplicada:Fire(fuente, objetivo, real)
end

aplicarDanio = function(
	fuente: Combatiente?,
	objetivo: Combatiente,
	cantidad: number,
	escuela: Escuela,
	critico: boolean,
	parryable: boolean,
	bruto: number?,
	origen: number?
)
	-- La etiqueta es de ESTE golpe, aunque salga antes de tiempo.
	local etiqueta = etiquetaImpacto
	etiquetaImpacto = nil
	etiquetaEnCurso = etiqueta
	if not vivo(objetivo) then
		return 0
	end
	local t = ahora()
	contadorImpactos += 1
	local imp: Impacto = {
		Id = contadorImpactos,
		Original = origen,
		Fuente = fuente,
		Objetivo = objetivo,
		Escuela = escuela,
		Entrante = cantidad,
		Bloqueado = 0,
		Absorbido = 0,
		Redirigido = 0,
		AHp = 0,
		Parry = false,
		Prevenido = false,
		Inmune = false,
	}
	if etiqueta then
		imp.Periodico = etiqueta.Periodico
		imp.Reflejo = etiqueta.Reflejo
	end
	-- Protección de un encuentro (fases de jefe): el atributo `Invulnerable`
	-- del modelo anula todo daño, de cualquier clase. Una inmunidad de clase
	-- (modificador `Invulnerable`) también.
	if objetivo.Modelo:GetAttribute("Invulnerable") == true or invulnerablePorModificador(objetivo) then
		emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Inmune")
		imp.Inmune = true
		CombatManager.ImpactoResuelto:Fire(imp)
		return 0
	end

	-- Parry: anula el golpe, devuelve el daño y aturde al agresor.
	if parryable and fuente and objetivo.ParryHasta > t and vivo(fuente) then
		objetivo.ParryHasta = 0
		emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "¡PARRY!")
		imp.Parry = true
		CombatManager.ImpactoResuelto:Fire(imp)
		-- El golpe devuelto se mitiga con la defensa del agresor, no con la del que paró.
		local defensaFuente = statEfectivo(fuente, "Defensa", escuela)
		local devuelto = (bruto or cantidad) * (1 - defensaFuente / (defensaFuente + 100))
		aplicarDanio(objetivo, fuente, devuelto, escuela, false, false)
		CombatManager.Aturdir(fuente, ClassConfig.AturdimientoParry)
		return 0
	end

	-- Redirección (Paladín): una parte del golpe va al guardián ANTES de las
	-- mitigaciones de cada destinatario (las suyas se aplican a su parte). La
	-- porción redirigida lleva `origen`: no se vuelve a redirigir (sin
	-- recursión ni rebotes) y es un golpe aparte con su propio resultado.
	local redirigir = redireccion
	if redirigir and origen == nil and fuente and fuente ~= objetivo and cantidad > 0 then
		local okR, guardian, porcion = pcall(redirigir, fuente, objetivo, cantidad, escuela)
		if
			okR
			and guardian
			and guardian ~= objetivo
			and typeof(porcion) == "number"
			and porcion == porcion
			and porcion > 0
			and vivo(guardian)
		then
			local parte = math.min(porcion, cantidad)
			cantidad -= parte
			imp.Redirigido = parte
			aplicarDanio(fuente, guardian, parte, escuela, false, false, nil, imp.Id)
			if cantidad < 1 then
				marcarCombate(objetivo)
				marcarCombate(fuente)
				CombatManager.ImpactoResuelto:Fire(imp)
				return 0
			end
		end
	end

	-- Modificadores por escuela (Bardo): daño infligido por la fuente, daño
	-- recibido por el objetivo y escudos que solo absorben esa escuela. Los
	-- escudos por escuela van antes que el escudo común: no se gasta el de
	-- otra clase (Velo Protector, DarEscudo) mientras quede uno específico.
	if #modificadores > 0 then
		for _, m in modificadores do
			local inf = m.Infligido
			if inf and fuente then
				cantidad *= numeroMod(inf, 1, 0, 3, fuente, objetivo, escuela)
			end
			local rec = m.Recibido
			if rec then
				cantidad *= numeroMod(rec, 1, 0, 3, objetivo, escuela)
			end
		end
		imp.Modificado = cantidad
		-- Bloqueo legítimo (Paladín con escudo físico): después de las
		-- reducciones y antes de las absorciones.
		if fuente then
			for _, m in modificadores do
				local bl = m.Bloqueo
				if bl and cantidad > 0 then
					local b = numeroMod(bl, 0, 0, cantidad, objetivo, fuente, escuela, cantidad)
					cantidad -= b
					imp.Bloqueado += b
				end
			end
		end
		local absorbidoEscuela = 0
		for _, m in modificadores do
			local abs = m.Absorber
			if abs and cantidad > 0 then
				local a = numeroMod(abs, 0, 0, cantidad, objetivo, escuela, cantidad)
				cantidad -= a
				absorbidoEscuela += a
			end
		end
		imp.Absorbido += absorbidoEscuela
		if (absorbidoEscuela > 0 or imp.Bloqueado > 0) and cantidad < 1 then
			marcarCombate(objetivo)
			if fuente then
				marcarCombate(fuente)
			end
			emitir(
				objetivo.Raiz.Position,
				"Estado",
				objetivo.Modelo,
				if imp.Bloqueado > 0 then "Bloqueado" else "Absorbido"
			)
			CombatManager.DanioAplicado:Fire(fuente, objetivo, 0, absorbidoEscuela + imp.Bloqueado)
			CombatManager.ImpactoResuelto:Fire(imp)
			return 0
		end
	end
	if objetivo.ReduccionHasta > t then
		cantidad *= 1 - objetivo.ReduccionDanio
	end
	if objetivo.Escudo > 0 then
		if objetivo.EscudoHasta <= t then
			objetivo.Escudo = 0
		else
			local absorbido = math.min(objetivo.Escudo, cantidad)
			objetivo.Escudo -= absorbido
			cantidad -= absorbido
			imp.Absorbido += absorbido
			if cantidad < 1 then
				marcarCombate(objetivo)
				if fuente then
					marcarCombate(fuente)
				end
				emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Absorbido")
				-- El golpe cuenta para la amenaza aunque no haya sacado vida.
				CombatManager.DanioAplicado:Fire(fuente, objetivo, 0, absorbido)
				CombatManager.ImpactoResuelto:Fire(imp)
				return 0
			end
		end
	end

	local final = math.max(1, math.floor(cantidad))
	local h = objetivo.Humanoid
	final = math.min(final, math.ceil(h.Health)) -- lo que realmente le saca
	-- Golpe letal: antes de tocar la vida, los que previenen la muerte (el
	-- Legado del Asesino, el del Arquero). Corren en el mismo paso, sin ceder el hilo: el
	-- Humanoid nunca llega a 0 y no hay nada que revivir. Uno solo actúa.
	local intentos: { () -> number? } = {}
	if (pausaPrevencion[objetivo] or 0) <= t then
		for i, prevenir in prevencionesMuerte do
			intentos[i] = function(): number?
				return prevenir(objetivo, fuente, final)
			end
		end
	end
	local vidaNueva, prevenido = EfectosCombate.ResolverGolpe(h.Health, h.MaxHealth, final, intentos)
	h.Health = vidaNueva
	if prevenido then
		ultimaPrevencion[objetivo] = t
		marcarCombate(objetivo)
		if fuente then
			marcarCombate(fuente)
		end
		CombatManager.DanioAplicado:Fire(fuente, objetivo, 0, final)
		imp.Prevenido = true
		CombatManager.ImpactoResuelto:Fire(imp)
		return 0
	end
	marcarCombate(objetivo)
	-- El sigilo básico del Asesino se rompe al recibir daño (Vanish no: si no,
	-- cualquier área lo revelaría en el acto).
	if objetivo.SigiloRompeConDanio and objetivo.InvisibleHasta > t then
		terminarInvisibilidad(objetivo, "Danio")
	end
	emitir(objetivo.Raiz.Position, "Danio", objetivo.Modelo, final, { Escuela = escuela, Critico = critico })

	local amenaza = final
	if fuente then
		marcarCombate(fuente)
		amenaza = final * fuente.Stats.MultiplicadorAmenaza
		if fuente.Stats.RoboVida > 0 then
			curar(fuente, fuente, final * fuente.Stats.RoboVida, false)
		end
	end
	CombatManager.DanioAplicado:Fire(fuente, objetivo, final, amenaza)
	imp.AHp = final
	-- Dormido: el primer daño que saca vida lo despierta.
	if final > 0 and (objetivo.DormidoHasta or 0) > t then
		(CombatManager :: any).Despertar(objetivo)
	end
	CombatManager.ImpactoResuelto:Fire(imp)

	if h.Health <= 0 then
		morir(objetivo, fuente)
	end
	return final
end

-- ¿La fuente está detrás del objetivo? Se mide en el plano horizontal con la
-- orientación del objetivo en el servidor: girar la cámara, saltar encima o
-- mandar una dirección falsa no cambia nada. Ver Geometria.EsEspalda.
local function porLaEspalda(fuente: Combatiente, objetivo: Combatiente): boolean
	return Geometria.EsEspalda(
		objetivo.Raiz.Position,
		objetivo.Raiz.CFrame.LookVector,
		fuente.Raiz.Position,
		fuente.Stats.UmbralEspalda or ClassConfig.UmbralEspalda
	)
end

-- Daño de una habilidad con todos los modificadores.
-- Antes de un golpe directo: ¿falla por diferencia de nivel o lo esquivan?
-- Devuelve el estado a mostrar ("Fallo" / "Esquivado") o nil si pega.
local function evitado(fuente: Combatiente, objetivo: Combatiente, escuela: Escuela): string?
	-- Ciego: sus golpes físicos directos fallan casi siempre. Los mágicos no
	-- dependen de ver el filo (decisión documentada en docs/asesino.md, 3.9).
	if escuela == "Fisico" and fuente.CegadoHasta > ahora() and math.random() < ClassConfig.FalloCeguera then
		return "Fallo"
	end
	-- Precisión reducida (Burla Desconcertante): fallo extra de golpes directos.
	for _, m in modificadores do
		local fn = m.Fallo
		if fn and math.random() < numeroMod(fn, 0, 0, 0.9, fuente) then
			return "Fallo"
		end
	end
	-- Precisión (Profeta): resta a la falla por nivel y a la esquiva, nunca
	-- más de la mitad de cada una (no garantiza el golpe).
	local precision = 0
	for _, m in modificadores do
		local fn = m.Precision
		if fn then
			precision += numeroMod(fn, 0, 0, 0.5, fuente)
		end
	end
	local function conPrecision(p: number): number
		if precision <= 0 then
			return p
		end
		return math.max(p * 0.5, p - precision)
	end
	local diferencia = objetivo.Nivel - fuente.Nivel
	if diferencia > 0 then
		local p = conPrecision(math.min(ClassConfig.FalloMaximo, diferencia * ClassConfig.FalloPorNivel))
		if math.random() < p then
			return "Fallo"
		end
	end
	if escuela == "Fisico" and math.random() < conPrecision(probabilidad(objetivo, "Esquiva")) then
		return "Esquivado"
	end
	return nil
end

local function golpeEvitado(fuente: Combatiente, objetivo: Combatiente, escuela: Escuela): boolean
	local estado = evitado(fuente, objetivo, escuela)
	if not estado then
		return false
	end
	marcarCombate(fuente)
	marcarCombate(objetivo)
	emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, estado)
	return true
end

local function calcularDanio(
	fuente: Combatiente,
	objetivo: Combatiente,
	base: number,
	escala: Stat,
	factor: number,
	hab: Habilidad?,
	escuela: Escuela
): (number, boolean, boolean)
	local bruto = base + statEfectivo(fuente, escala) * factor
	local critico = math.random() < probabilidad(fuente, "Critico", criticoExtra(fuente, escuela))
	-- ¿El crítico lo forzó una regla (no la tirada)? Solo esos los anula la
	-- Finta Humillante.
	local forzado = false
	local mult = fuente.MultiplicadorDanio * multiplicadorImpacto

	-- Por la espalda: una habilidad con multiplicador propio (Ejecución
	-- Sombría, x3) multiplica exactamente eso y el crítico se tira normal; si
	-- no, vale la regla de la clase (crítico seguro y su multiplicador).
	local espalda = false
	local multHabilidad = if hab then hab.MultiplicadorEspalda else nil
	local multClase = fuente.Stats.MultiplicadorEspalda
	if (multHabilidad or multClase) and porLaEspalda(fuente, objetivo) then
		espalda = true
		if multHabilidad then
			mult *= multHabilidad
		elseif multClase then
			critico = true
			forzado = true
			mult *= multClase
		end
	end
	-- Modificadores de las clases (combos, apertura de sigilo). Un modificador
	-- roto no puede tumbar el combate de todos.
	for _, modificar in modificadoresGolpe do
		local ok, m, forzar = pcall(modificar, fuente, objetivo, hab)
		if ok then
			if typeof(m) == "number" then
				mult *= m
			end
			if forzar == true then
				critico = true
				forzado = true
			end
		end
	end
	-- Danza de Sombras: todos los golpes son críticos mientras dure.
	if fuente.CriticoGarantizadoHasta > ahora() then
		critico = true
		forzado = true
	end
	-- Flecha potenciada (Ojo del Caza-Dioses): crítico forzado para este
	-- golpe; no toca la probabilidad ni su tope.
	local potencia = potenciaImpacto
	if potencia and potencia.Critico then
		critico = true
		forzado = true
	end
	-- Finta Humillante: el próximo crítico garantizado no es crítico. Se
	-- consume acá, al resolver el golpe (una sola vez), no al castear.
	if forzado then
		for _, m in modificadores do
			local fn = m.AnularCriticoForzado
			if fn then
				local ok, si = pcall(fn, fuente, objetivo)
				if ok and si == true then
					critico = false
					break
				end
			end
		end
	end
	if critico then
		mult *= ClassConfig.MultiplicadorCritico
		-- Daño crítico de la fuente y defensa contra críticos del objetivo
		-- (Profeta): vale el mayor de cada uno.
		local masCritico, menosCritico = 1, 1
		for _, m in modificadores do
			local fd = m.DanioCritico
			if fd then
				masCritico = math.max(masCritico, numeroMod(fd, 1, 1, 3, fuente))
			end
			local fdef = m.DefensaCritico
			if fdef then
				menosCritico = math.min(menosCritico, numeroMod(fdef, 1, 0.5, 1, objetivo))
			end
		end
		mult *= masCritico * menosCritico
		-- Vulnerabilidad crítica (Chamán): solo críticos de quien el
		-- modificador autoriza (su Party). Vale el mayor.
		local extraCritico = 1
		for _, m in modificadores do
			local fn = m.CriticoRecibido
			if fn then
				extraCritico = math.max(extraCritico, numeroMod(fn, 1, 1, 2, fuente, objetivo))
			end
		end
		mult *= extraCritico
	end
	local pasivas = fuente.Stats.Pasivas
	if pasivas.Ejecutor and objetivo.Humanoid.Health < objetivo.Humanoid.MaxHealth * 0.3 then
		mult *= 1.25
	end
	if pasivas.Furia and fuente.Humanoid.Health < fuente.Humanoid.MaxHealth * 0.5 then
		mult *= 1.15
	end

	local defensa = statEfectivo(objetivo, "Defensa", escuela)
	-- Ignorar armadura solo quita la mitigación por defensa: escudos,
	-- reducciones, inmunidades e invulnerabilidad se aplican después igual.
	local ignora = fuente.IgnoraArmaduraHasta > ahora() or (potencia ~= nil and potencia.IgnorarArmadura)
	local mitigacion = if ignora then 0 else defensa / (defensa + 100)
	return bruto * mult * (1 - mitigacion), critico, espalda
end

------------------------------------------------------------------------
-- Control
------------------------------------------------------------------------

-- `ignorarResistencia` (Dominio del Tiempo del Chamán): ni la reducción de
-- los jefes ni la ventana de rendimientos. La protección de fase
-- (`Invulnerable`) y la inmunidad a control otorgada siguen valiendo.
-- Factor de duración de controles (Profecía de Supervivencia, Resist Shock): el menor.
local function factorControl(c: Combatiente, tipo: string?): number
	local f = 1
	for _, m in modificadores do
		local fn = m.DuracionControl
		if fn then
			f = math.min(f, numeroMod(fn, 1, 0.5, 1, c, tipo))
		end
	end
	return f
end

-- ¿Resiste un control mental (Dormir, Miedo, Inmovilizar)? Tira una vez.
local function resisteMental(c: Combatiente): boolean
	local p = 0
	for _, m in modificadores do
		local fn = m.ResistenciaMental
		if fn then
			p = math.max(p, numeroMod(fn, 0, 0, 0.9, c))
		end
	end
	if p > 0 and math.random() < p then
		emitir(c.Raiz.Position, "Estado", c.Modelo, "Resistido")
		return true
	end
	return false
end

function CombatManager.Aturdir(c: Combatiente, duracion: number, ignorarResistencia: boolean?)
	if not vivo(c) then
		return
	end
	if inmuneControl(c) then
		emitir(c.Raiz.Position, "Estado", c.Modelo, "Inmune")
		return
	end
	local t = ahora()
	-- Rendimientos decrecientes: tras un aturdimiento hay una ventana de inmunidad,
	-- así nadie (ni un jefe) puede quedar aturdido para siempre.
	if not ignorarResistencia and t < c.InmuneAturdirHasta and t >= c.AturdidoHasta then
		emitir(c.Raiz.Position, "Estado", c.Modelo, "Inmune")
		return
	end
	local factor = if ignorarResistencia then 1 else c.ReduccionAturdir * factorControl(c, "Aturdir")
	c.AturdidoHasta = math.max(c.AturdidoHasta, t + duracion * factor)
	c.InmuneAturdirHasta = c.AturdidoHasta + ClassConfig.InmunidadAturdir
	c.Estado = "Stunned"
	c.Casteo = nil -- el aturdimiento interrumpe el casteo
	emitir(c.Raiz.Position, "Estado", c.Modelo, "Aturdido")
	local player = c.Player
	if player then
		NetworkBridge.Server.FireClient("HabilidadEstado", player, { Cancelado = true })
	end
end

-- Controles mentales (Profeta, 25/12). Usan el estado del aturdimiento (no
-- actúa, se corta el casteo) con su propia duración; los resiste la
-- resistencia mental. Dormir se corta con el primer daño.
local function controlMental(c: Combatiente, duracion: number, campo: "DormidoHasta" | "MiedoHasta", texto: string)
	if not vivo(c) or not (duracion > 0 and duracion < math.huge) then
		return
	end
	if inmuneControl(c) then
		emitir(c.Raiz.Position, "Estado", c.Modelo, "Inmune")
		return
	end
	if resisteMental(c) then
		return
	end
	local t = ahora()
	local tipo = if campo == "DormidoHasta" then "Dormir" else "Miedo"
	local hasta = t + duracion * c.ReduccionAturdir * factorControl(c, tipo)
	if campo == "DormidoHasta" then
		c.DormidoHasta = math.max(c.DormidoHasta or 0, hasta)
	else
		c.MiedoHasta = math.max(c.MiedoHasta or 0, hasta)
	end
	c.AturdidoHasta = math.max(c.AturdidoHasta, hasta)
	c.Estado = "Stunned"
	c.Casteo = nil
	emitir(c.Raiz.Position, "Estado", c.Modelo, texto)
	local player = c.Player
	if player then
		NetworkBridge.Server.FireClient("HabilidadEstado", player, { Cancelado = true })
	end
	CombatManager.PublicarEfectos(c)
end

function CombatManager.Dormir(c: Combatiente, duracion: number)
	controlMental(c, duracion, "DormidoHasta", "Dormido")
end

function CombatManager.Asustar(c: Combatiente, duracion: number)
	controlMental(c, duracion, "MiedoHasta", "Miedo")
end

-- Despierta a un dormido (primer daño). Solo corta lo que puso el sueño.
function CombatManager.Despertar(c: Combatiente)
	local d = c.DormidoHasta
	local t = ahora()
	if d and d > t then
		c.DormidoHasta = 0
		if c.AturdidoHasta <= d + 1e-6 and (c.MiedoHasta or 0) <= t then
			c.AturdidoHasta = t
			if c.Estado == "Stunned" then
				c.Estado = "Idle"
			end
		end
		emitir(c.Raiz.Position, "Estado", c.Modelo, "Despierto")
		CombatManager.PublicarEfectos(c)
	end
end

-- Quita daños en el tiempo que cumplan `filtro` (Vitalize: veneno y
-- sangrado). Devuelve cuántos quitó.
function CombatManager.QuitarDanioTiempo(c: Combatiente, filtro: (escuela: Escuela, veneno: string?) -> boolean): number
	local n = 0
	for i = #c.Periodicos, 1, -1 do
		local p = c.Periodicos[i]
		if p.Tipo == "Danio" and filtro(p.Escuela, p.Veneno) then
			table.remove(c.Periodicos, i)
			n += 1
		end
	end
	if n > 0 then
		CombatManager.PublicarEfectos(c)
	end
	return n
end

------------------------------------------------------------------------
-- Efectos visibles (Fase 7): el marco de objetivo muestra buffs y debuffs con
-- su cuenta regresiva. Se publican en el atributo "Efectos" del modelo como
-- "Nombre|Hasta|B" (o D) separados por ";"; solo se reescribe si cambió.
------------------------------------------------------------------------

local NOMBRES_STAT: { [string]: string } = {
	Ataque = "Ataque",
	Poder = "Poder",
	Defensa = "Defensa",
	Critico = "Crítico",
	Esquiva = "Esquiva",
}

-- Ganchos de BuffManager (consumibles): CombatManager no lo requiere para no
-- crear una dependencia circular.
local prisaDe: (Player) -> number = function(_player: Player): number
	return 0
end
local efectosExtra: (Player) -> { { Nombre: string, Hasta: number } } = function(_player: Player)
	return {}
end
-- Gancho de TalentoManager: multiplicadores de una habilidad según el árbol de
-- talentos del jugador. Sin talentos, todo en 1.
local SIN_TALENTOS = { Recarga = 1, Costo = 1, Danio = 1, Rango = 1, Radio = 1 }
local talentosDe: (Player, string) -> { [string]: number } = function(_player: Player, _habilidad: string)
	return SIN_TALENTOS
end

-- El jugador que responde por un combatiente: él mismo o, para una
-- invocación, su dueño. Lo usan el PvP, los talentos, las recompensas y las
-- recargas. Un señuelo NO: no ataca ni da nada (sigue con Player nil).
local function jugadorDe(c: Combatiente): Player?
	if c.Player then
		return c.Player
	end
	local duenio = c.Duenio
	if c.EsInvocacion and duenio then
		return duenio.Player
	end
	return nil
end

-- Quién guarda la recarga de lo que lanza `c`: el dueño, si `c` es una
-- invocación (la recarga es del jugador y del SkillId: sobrevive a
-- reemplazos, muertes y skins). docs/summoner.md H2.
local function titularRecarga(c: Combatiente): Combatiente
	local duenio = c.Duenio
	if c.EsInvocacion and duenio then
		return duenio
	end
	return c
end

-- Gancho del Summoner (SummonerManager): qué hay en las barras de un jugador.
-- Por defecto, la lista guardada; el Summoner la deriva de su invocación.
local barrasDe: (Player, Types.DatosJugador) -> { string } = function(_player: Player, datos: Types.DatosJugador)
	return DataManager.Barras(datos)
end

-- Gancho del Summoner: factor de recarga de lo que lanza una invocación
-- (Sobrecarga del Nexo: ×0,5 a lo que empieza durante ella). 1 = sin cambio.
local factorRecargaInvocacion: (Combatiente, Habilidad) -> number = function(_c: Combatiente, _hab: Habilidad)
	return 1
end

-- Gancho del Summoner: la invocación activa que puede lanzar `hab` (de su
-- arquetipo, viva y vigente). Sin Summoner, nunca hay.
local lanzadorInvocacion: (Player, Habilidad) -> Combatiente? = function(_player: Player, _hab: Habilidad)
	return nil
end

-- Multiplicadores de esa habilidad para ese combatiente (los NPC no tienen;
-- una invocación usa los talentos de su dueño).
local function mods(c: Combatiente, idHabilidad: string): { [string]: number }
	local player = jugadorDe(c)
	return if player then talentosDe(player, idHabilidad) else SIN_TALENTOS
end

local function publicarEfectos(c: Combatiente)
	local t = ahora()
	local partes: { string } = {}
	local function agregar(nombre: string, hasta: number, bueno: boolean, meta: Disipacion?)
		if hasta > t then
			if meta and meta.Disipable then
				nombre ..= " · Disipable " .. tostring(meta.Nivel)
			end
			table.insert(partes, `{nombre}|{math.floor(hasta * 10 + 0.5) / 10}|{if bueno then "B" else "D"}`)
		end
	end
	local dormido = c.DormidoHasta or 0
	local miedo = c.MiedoHasta or 0
	if dormido > t then
		agregar("Dormido", dormido, false)
	elseif miedo > t then
		agregar("Miedo", miedo, false)
	else
		agregar("Aturdido", c.AturdidoHasta, false)
	end
	agregar("Provocado", if c.ProvocadoPor then c.ProvocadoHasta else 0, false)
	agregar("Invisible", c.InvisibleHasta, true)
	agregar("Silenciado", c.SilenciadoHasta, false, silenciosDisipables[c])
	agregar("Cegado", c.CegadoHasta, false)
	agregar("Confundido", confundidos[c] or 0, false)
	agregar("Escudo", if c.Escudo > 0 then c.EscudoHasta else 0, true)
	agregar("Perforante", c.IgnoraArmaduraHasta, true)
	agregar("Blindado", c.ReduccionHasta, true)
	local inmovil = inmoviles[c]
	agregar("Inmóvil", if inmovil then inmovil.Hasta else 0, false)
	for _, b in c.Buffs do
		local signo = if b.Porcentaje >= 0 then "+" else ""
		agregar(`{signo}{b.Porcentaje}% {NOMBRES_STAT[b.Stat] or b.Stat}`, b.Hasta, b.Porcentaje >= 0, b.Disipacion)
	end
	for _, b in c.Bonos do
		agregar(`+{b.Puntos} {NOMBRES_STAT[b.Stat] or b.Stat}`, b.Hasta, true)
	end
	for _, p in c.Periodicos do
		if p.Tipo == "Cura" then
			agregar("Regeneración", p.Hasta, true)
		elseif p.Veneno and string.sub(p.Veneno, 1, 8) == "Sangrado" then
			-- Sangrados con nombre (para tope de acumulación: el del Geómetra,
			-- el del Summoner): se ven como Sangrado, no como Veneno.
			agregar("Sangrado", p.Hasta, false, p.Disipacion)
		elseif p.Veneno then
			agregar(if p.Dosis > 1 then `Veneno x{p.Dosis}` else "Veneno", p.Hasta, false, p.Disipacion)
		else
			agregar(if p.Escuela == "Magico" then "Quemadura" else "Sangrado", p.Hasta, false, p.Disipacion)
		end
	end
	local v = velocidades[c]
	if v then
		for nombre, x in v.Factores do
			if EfectosCombate.EsRalentizacion(nombre) and x.Disipacion then
				agregar("Ralentizado", x.Hasta, false, x.Disipacion)
			end
		end
	end
	local duenio = c.Player
	if duenio then
		for _, extra in efectosExtra(duenio) do
			agregar(extra.Nombre, extra.Hasta, true)
		end
	end
	for _, m in modificadores do
		local fn = m.Efectos
		if fn then
			local ok, lista = pcall(fn, c)
			if ok and typeof(lista) == "table" then
				for _, x in lista do
					agregar(x.Nombre, x.Hasta, x.Bueno)
				end
			end
		end
	end
	local texto = table.concat(partes, ";")
	if c.Modelo:GetAttribute("Efectos") ~= texto then
		c.Modelo:SetAttribute("Efectos", texto)
	end
end

------------------------------------------------------------------------
-- Efectos de habilidades
------------------------------------------------------------------------

-- El rango se fija al crear el debilitamiento, aunque su fuente desaparezca.
local function marcarDisipacion(fuente: Combatiente, ficha: { Nivel: number, Disipable: boolean }?): Disipacion?
	if not ficha then
		return nil
	end
	ordenDisipacion += 1
	return {
		Nivel = ficha.Nivel,
		Disipable = ficha.Disipable and jerarquiaDe(fuente) ~= "RaidBoss",
		Orden = ordenDisipacion,
	}
end

local function duracionDebuff(c: Combatiente, meta: Disipacion?, segundos: number): number
	if not meta or not meta.Disipable then
		return segundos
	end
	local factor = 1
	for _, m in modificadores do
		if m.DuracionDebuff then
			factor = math.min(factor, numeroMod(m.DuracionDebuff, 1, 0.5, 1, c, meta.Nivel))
		end
	end
	return segundos * factor
end

local function aplicarEfecto(
	fuente: Combatiente,
	objetivo: Combatiente,
	efecto: Efecto,
	idHabilidad: string,
	hab: Habilidad?,
	principal: boolean?
)
	local t = ahora()
	-- Un golpe cuerpo a cuerpo (a un enemigo al alcance corto o un giro
	-- alrededor del atacante, sin proyectil ni daño mágico) contra alguien con
	-- un campo que lo rechaza (Dominio de la Distancia): no pega. Los hechizos,
	-- las flechas y el daño ambiental no pasan por acá.
	if
		hab
		and EfectosCombate.EsHostil(efecto.Tipo)
		and EfectosCombate.EsCuerpoACuerpo(hab, ClassConfig.RangoCuerpoACuerpo)
		and rechazaCuerpoACuerpo(fuente, objetivo)
	then
		emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Repelido")
		return
	end
	-- Fase protegida de un encuentro: rechaza todo lo que daña o controla
	-- (aplicarDanio ya anulaba el daño; esto cubre también los controles).
	if
		(objetivo.Modelo:GetAttribute("Invulnerable") == true or invulnerablePorModificador(objetivo))
		and EfectosCombate.EsHostil(efecto.Tipo)
	then
		emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Inmune")
		return
	end
	-- Talentos: lo que hace más fuerte a una habilidad vale igual para el daño
	-- y para la cura (una rama del Healer sube "potencia", no "daño").
	local potencia = mods(fuente, idHabilidad).Danio
	-- Daño elemental: la resistencia del objetivo (atributo del modelo) lo
	-- reduce; con resistencia total es inmune y no recibe nada (ni el tick).
	-- Los controles con elemento (congelar, electrocutar) solo los frena la
	-- inmunidad a su elemento; una resistencia parcial no acorta el control.
	local elemento = if EfectosCombate.AdmiteElemento(efecto.Tipo) then (efecto :: any).Elemento else nil
	-- Arma encantada (Holy Weapon del Profeta): los golpes físicos sin
	-- elemento llevan el del arma.
	if elemento == nil and efecto.Tipo == "Danio" and efecto.Escuela == "Fisico" then
		for _, m in modificadores do
			local fn = m.ElementoAtaque
			if fn then
				local ok, e = pcall(fn, fuente, hab)
				if ok and typeof(e) == "string" then
					elemento = e
					break
				end
			end
		end
	end
	if elemento then
		local resistencia = objetivo.Modelo:GetAttribute(`Resistencia{elemento}`)
		-- Juicio de los Espíritus (Chamán): resistencia elemental efectiva en
		-- cero mientras dure. El atributo del modelo no se toca.
		for _, m in modificadores do
			local fn = m.IgnorarResistenciaElemental
			if fn then
				local ok, si = pcall(fn, objetivo)
				if ok and si == true then
					resistencia = nil
					break
				end
			end
		end
		-- Resistencia extra (Profeta): suma sin llegar a la inmunidad. La vida
		-- (curación) no se mitiga.
		if elemento ~= "Vida" then
			local extraRes = 0
			for _, m in modificadores do
				local fn = m.ResistenciaElemental
				if fn then
					extraRes += numeroMod(fn, 0, 0, 0.5, objetivo, elemento)
				end
			end
			if extraRes > 0 then
				local base = if typeof(resistencia) == "number" and resistencia == resistencia then resistencia else 0
				if base < 1 then
					resistencia = math.min(base + extraRes, math.max(base, 0.9))
				end
			end
		end
		local factor = EfectosCombate.FactorElemental(resistencia)
		if factor <= 0 then
			emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Inmune")
			return
		end
		potencia *= factor
	end
	if efecto.Tipo == "Danio" then
		if golpeEvitado(fuente, objetivo, efecto.Escuela) then
			CombatManager.GolpeResuelto:Fire(fuente, objetivo, hab, {
				Impacto = false,
				Danio = 0,
				Critico = false,
				Espalda = false,
				Principal = principal == true,
			})
			return
		end
		local cantidad, critico, espalda =
			calcularDanio(fuente, objetivo, efecto.Base, efecto.Escala, efecto.Factor, hab, efecto.Escuela)
		local real = aplicarDanio(fuente, objetivo, cantidad * potencia, efecto.Escuela, critico, false)
		CombatManager.GolpeResuelto:Fire(fuente, objetivo, hab, {
			Impacto = true,
			Danio = real,
			Critico = critico,
			Espalda = espalda,
			Principal = principal == true,
		})
	elseif efecto.Tipo == "Cura" then
		local critico = math.random() < probabilidad(fuente, "Critico")
		local cantidad = (efecto.Base + statEfectivo(fuente, "Poder") * efecto.Factor)
			* (if critico then ClassConfig.MultiplicadorCritico else 1)
		curar(fuente, objetivo, cantidad * potencia, critico)
	elseif efecto.Tipo == "CuraTiempo" then
		-- El piso del intervalo no es cosmético: el `while` que los ejecuta avanza
		-- `Siguiente += Intervalo`, así que un 0 en la config (un dedo en
		-- ClassConfig o en ConsumiblesConfig) es un bucle infinito dentro del
		-- Heartbeat, o sea el servidor congelado. Se corta acá, donde entra.
		local intervalo = math.max(0.05, efecto.Intervalo)
		table.insert(objetivo.Periodicos, {
			Tipo = "Cura",
			Cantidad = (efecto.Base + statEfectivo(fuente, "Poder") * efecto.Factor) * potencia,
			Escuela = "Magico",
			Fuente = fuente,
			Siguiente = t + intervalo,
			Hasta = t + efecto.Duracion + 0.05,
			Intervalo = intervalo,
			Dosis = 1,
			PorDosis = 0,
		})
	elseif efecto.Tipo == "DanioTiempo" then
		local defensa = statEfectivo(objetivo, "Defensa", efecto.Escuela)
		local porTick = (efecto.Base + statEfectivo(fuente, efecto.Escala) * efecto.Factor)
			* fuente.MultiplicadorDanio
			* potencia
			* (1 - defensa / (defensa + 100))
		local intervalo = math.max(0.05, efecto.Intervalo) -- ver CuraTiempo, arriba
		local veneno = efecto.Veneno
		local disipacion = marcarDisipacion(fuente, efecto.Disipacion)
		local duracion = duracionDebuff(objetivo, disipacion, efecto.Duracion)
		-- Un veneno con nombre de la misma fuente suma una dosis: más daño por
		-- tick, la duración se renueva y no pasa del máximo. Sigue con su
		-- calendario de ticks: renovar no regala un tick inmediato.
		local existente: Periodico? = nil
		if veneno then
			for _, p in objetivo.Periodicos do
				if p.Tipo == "Danio" and p.Veneno == veneno and p.Fuente == fuente then
					existente = p
					break
				end
			end
		end
		if existente then
			existente.Dosis = EfectosCombate.SumarDosis(existente.Dosis, efecto.MaxStacks or 1)
			existente.PorDosis = porTick
			existente.Cantidad = porTick * existente.Dosis
			existente.Disipacion = disipacion
			existente.Hasta = t + duracion + 0.05
		else
			table.insert(objetivo.Periodicos, {
				Tipo = "Danio",
				Cantidad = porTick,
				Escuela = efecto.Escuela,
				Fuente = fuente,
				Siguiente = t + intervalo,
				Hasta = t + duracion + 0.05,
				Intervalo = intervalo,
				Veneno = veneno,
				Disipacion = disipacion,
				Dosis = 1,
				PorDosis = porTick,
			})
		end
	elseif efecto.Tipo == "Aturdir" then
		CombatManager.Aturdir(objetivo, efecto.Duracion)
	elseif efecto.Tipo == "Dormir" then
		CombatManager.Dormir(objetivo, efecto.Duracion)
	elseif efecto.Tipo == "Miedo" then
		CombatManager.Asustar(objetivo, efecto.Duracion)
	elseif efecto.Tipo == "Provocar" then
		if objetivo.Player == nil then
			objetivo.ProvocadoPor = fuente
			objetivo.ProvocadoHasta = t + efecto.Duracion
			CombatManager.Provocado:Fire(objetivo, fuente, efecto.Duracion)
			emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Provocado")
		elseif fuente.EsInvocacion then
			-- PvP del Summoner (21/12): todo lo que la invocación le hace a un
			-- NPC vale contra un jugador. Un jugador provocado dirige sus
			-- habilidades a un enemigo hacia la invocación mientras dure
			-- (`provocadorPvP`). Las demás clases no provocan jugadores.
			if inmuneControl(objetivo) then
				emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Inmune")
			else
				objetivo.ProvocadoPor = fuente
				objetivo.ProvocadoHasta = t + efecto.Duracion
				emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Provocado")
				publicarEfectos(objetivo)
			end
		end
	elseif efecto.Tipo == "Aura" then
		-- La misma habilidad no se acumula: renueva su propio buff.
		for i = #objetivo.Buffs, 1, -1 do
			if objetivo.Buffs[i].Fuente == idHabilidad and objetivo.Buffs[i].Stat == efecto.Stat then
				table.remove(objetivo.Buffs, i)
			end
		end
		local disipacion = if efecto.Porcentaje < 0 then marcarDisipacion(fuente, efecto.Disipacion) else nil
		table.insert(objetivo.Buffs, {
			Fuente = idHabilidad,
			Stat = efecto.Stat,
			Porcentaje = efecto.Porcentaje,
			Hasta = t + duracionDebuff(objetivo, disipacion, efecto.Duracion),
			Disipacion = disipacion,
		})
		emitir(
			objetivo.Raiz.Position,
			"Estado",
			objetivo.Modelo,
			`{if efecto.Porcentaje >= 0 then "+" else ""}{efecto.Porcentaje}% {efecto.Stat}`
		)
	elseif efecto.Tipo == "Invisible" then
		CombatManager.EntrarSigilo(objetivo, efecto.Duracion, {
			Modo = efecto.Modo,
			AmenazaJefe = efecto.AmenazaJefe,
			Indetectable = efecto.Indetectable,
		})
	elseif efecto.Tipo == "Empujar" then
		-- Solo monstruos comunes: la física de los jugadores es de su cliente y
		-- los jefes no se dejan mover.
		if
			objetivo.Player == nil
			and not EfectosCombate.InmunePorRango(jerarquiaDe(objetivo), "Empujar")
			and not objetivo.Raiz.Anchored
		then
			local d = objetivo.Raiz.Position - fuente.Raiz.Position
			local plano = Vector3.new(d.X, 0, d.Z)
			local fuerza = efecto.Fuerza * CombatManager.FactorEmpuje(objetivo)
			if plano.Magnitude > 0.1 and fuerza > 0 then
				objetivo.Raiz.AssemblyLinearVelocity = plano.Unit * fuerza + Vector3.new(0, fuerza * 0.35, 0)
			end
		elseif objetivo.Player ~= nil and fuente.EsInvocacion and empujeJugador then
			-- PvP del Summoner (21/12): a un jugador no se le puede poner
			-- velocidad (su física es del cliente); se lo desplaza por el
			-- camino validado de `Desplazamiento` (SummonerHabilidades).
			local fuerza = efecto.Fuerza * CombatManager.FactorEmpuje(objetivo)
			if fuerza > 0 and CombatManager.Desplazable(objetivo) then
				empujeJugador(fuente, objetivo, fuerza)
			end
		end
	elseif efecto.Tipo == "Interrumpir" then
		if inmuneControl(objetivo) then
			emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Inmune")
		elseif objetivo.Estado == "Casting" then
			local resistencia = 0
			for _, m in modificadores do
				if m.ResisteInterrupcion then
					resistencia = math.max(resistencia, numeroMod(m.ResisteInterrupcion, 0, 0, 0.35, objetivo))
				end
			end
			if resistencia > 0 and math.random() < resistencia then
				emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Resistido")
				return
			end
			objetivo.Casteo = nil
			objetivo.Estado = "Idle"
			emitir(objetivo.Raiz.Position, "CasteoFin", objetivo.Modelo, nil)
			emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Interrumpido")
			local po = objetivo.Player
			if po then
				NetworkBridge.Server.FireClient("HabilidadEstado", po, { Cancelado = true })
			end
		end
	elseif efecto.Tipo == "Recurso" then
		objetivo.Mana = math.min(objetivo.Stats.ManaMax, objetivo.Mana + efecto.Cantidad)
		sincronizarMana(objetivo)
	elseif efecto.Tipo == "Escudo" then
		CombatManager.DarEscudo(objetivo, efecto.Base, efecto.Duracion)
	elseif efecto.Tipo == "IgnorarArmadura" then
		objetivo.IgnoraArmaduraHasta = t + efecto.Duracion
	elseif efecto.Tipo == "Reduccion" then
		objetivo.ReduccionDanio = math.clamp(efecto.Porcentaje / 100, 0, 0.9)
		objetivo.ReduccionHasta = t + efecto.Duracion
	elseif efecto.Tipo == "Silenciar" then
		-- Sin opciones, la regla de siempre (la usa el Chatarrero). Dominio del
		-- Silencio pide jefes a la mitad y rendimientos decrecientes en PvP.
		local disipacion = marcarDisipacion(fuente, efecto.Disipacion)
		CombatManager.Silenciar(objetivo, duracionDebuff(objetivo, disipacion, efecto.Duracion), {
			ReduccionJefes = efecto.ReduccionJefes,
			Rendimientos = efecto.Rendimientos,
		}, disipacion)
	elseif efecto.Tipo == "PerderAgro" then
		if objetivo.Player == nil then
			CombatManager.AgroPerdido:Fire(objetivo, fuente, efecto.Duracion)
		end
	elseif efecto.Tipo == "Inmovilizar" then
		CombatManager.Inmovilizar(objetivo, efecto.Duracion)
	elseif efecto.Tipo == "Desarmar" then
		CombatManager.Desarmar(objetivo, efecto.Duracion)
	elseif (efecto.Tipo == "Ralentizar" or efecto.Tipo == "Cegar") and inmuneControl(objetivo) then
		emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Inmune")
	elseif efecto.Tipo == "Ralentizar" then
		local disipacion = marcarDisipacion(fuente, efecto.Disipacion)
		-- Cada habilidad renueva su propia ralentización; dos distintas se
		-- multiplican, como cualquier factor de velocidad.
		CombatManager.AplicarFactorVelocidad(
			objetivo,
			EfectosCombate.PrefijoRalentizar .. idHabilidad,
			EfectosCombate.FactorRalentizar(efecto.Porcentaje),
			duracionDebuff(objetivo, disipacion, efecto.Duracion),
			disipacion
		)
		emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Ralentizado")
	elseif efecto.Tipo == "Cegar" then
		-- Los jefes, la mitad: la misma regla que el aturdimiento.
		local duracion = EfectosCombate.DuracionControl(
			efecto.Duracion,
			EfectosCombate.FactorControlPorRango(jerarquiaDe(objetivo), ClassConfig.ReduccionControlJefe)
		)
		objetivo.CegadoHasta = math.max(objetivo.CegadoHasta, t + duracion)
		emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Cegado")
	elseif efecto.Tipo == "Bono" then
		for i = #objetivo.Bonos, 1, -1 do
			local b = objetivo.Bonos[i]
			if b.Fuente == idHabilidad and b.Stat == efecto.Stat then
				table.remove(objetivo.Bonos, i)
			end
		end
		local bono: EfectosCombate.Bono = {
			Fuente = idHabilidad,
			Stat = efecto.Stat :: string,
			Puntos = efecto.Puntos,
			Hasta = t + efecto.Duracion,
		}
		table.insert(objetivo.Bonos, bono)
		emitir(
			objetivo.Raiz.Position,
			"Estado",
			objetivo.Modelo,
			`+{efecto.Puntos} {NOMBRES_STAT[efecto.Stat] or efecto.Stat}`
		)
	elseif efecto.Tipo == "LimpiarRalentizaciones" then
		if CombatManager.LimpiarRalentizaciones(objetivo) > 0 then
			emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Liberado")
		end
	end
	publicarEfectos(objetivo)
end

-- Para otros sistemas (trampas, torretas): aplica un efecto como si viniera de
-- una habilidad de `fuente`. No cobra recurso ni revisa rango.
-- `hab` (opcional): la habilidad, para los modificadores de golpe y el
-- rechazo cuerpo a cuerpo (el daño adaptativo del Bardo la pasa).
-- Termina un aturdimiento antes de tiempo (la Polimorfia se rompe con daño).
-- Deja la ventana de inmunidad de siempre, así no se encadena.
function CombatManager.QuitarAturdimiento(c: Combatiente)
	local t = ahora()
	if c.AturdidoHasta <= t then
		return
	end
	c.AturdidoHasta = t
	c.InmuneAturdirHasta = t + ClassConfig.InmunidadAturdir
	if c.Estado == "Stunned" then
		c.Estado = "Idle"
	end
	publicarEfectos(c)
end

function CombatManager.AplicarEfecto(
	fuente: Combatiente,
	objetivo: Combatiente,
	efecto: Efecto,
	id: string,
	hab: Habilidad?
)
	if vivo(objetivo) then
		aplicarEfecto(fuente, objetivo, efecto, id, hab, true)
	end
end

-- Registra modificadores de clase (ver el tipo `Modificadores`).
function CombatManager.RegistrarModificadores(m: Modificadores)
	table.insert(modificadores, m)
end

-- Una clase cambia un golpe antes de calcularlo: devuelve (multiplicador,
-- crítico forzado). Los combos del Asesino y su apertura de sigilo usan esto.
function CombatManager.RegistrarModificadorGolpe(fn: ModificadorGolpe)
	table.insert(modificadoresGolpe, fn)
end

-- Fracción (0..1) que se descuenta de las recargas del jugador.
-- De qué instancia (mazmorra) es un combatiente; nil = mundo abierto. Lo
-- inyecta MecanismosComun, que es quien sabe de instancias.
local instanciaDe: (Combatiente) -> string? = function(_c: Combatiente): string?
	return nil
end

function CombatManager.SetInstanciaDe(fn: (Combatiente) -> string?)
	instanciaDe = fn
end

-- Están en la misma instancia (o los dos en el mundo abierto). Un señuelo es
-- de la instancia de su dueño.
-- La instancia (mazmorra, arena…) en la que está `c`; una invocación, la de
-- su dueño. nil = el mundo abierto. Para detectar cambios (Summoner, K.1).
function CombatManager.InstanciaDe(c: Combatiente): string?
	return instanciaDe(c.Duenio or c)
end

function CombatManager.MismaInstancia(a: Combatiente, b: Combatiente): boolean
	local da = a.Duenio or a
	local db = b.Duenio or b
	return instanciaDe(da) == instanciaDe(db)
end

function CombatManager.SetPrisa(fn: (Player) -> number)
	prisaDe = fn
end

-- Multiplicadores por talentos (TalentosConfig.Modificadores).
function CombatManager.SetTalentos(fn: (Player, string) -> { [string]: number })
	talentosDe = fn
end

-- Efectos que no son del combate pero se muestran junto a los buffs
-- (`Hasta` en hora del servidor, como CombatManager.Ahora()).
function CombatManager.SetEfectosExtra(fn: (Player) -> { { Nombre: string, Hasta: number } })
	efectosExtra = fn
end

function CombatManager.PublicarEfectos(c: Combatiente)
	publicarEfectos(c)
end

-- Quita los buffs de porcentaje que puso `fuente` (id de habilidad o de consumible).
function CombatManager.QuitarAuras(c: Combatiente, fuente: string)
	for i = #c.Buffs, 1, -1 do
		if c.Buffs[i].Fuente == fuente then
			table.remove(c.Buffs, i)
		end
	end
	publicarEfectos(c)
end

-- Quita debilitamientos y daño en el tiempo. No toca los que vienen de un
-- consumible propio (fuentes que empiezan con `conservar`). Devuelve cuántos quitó.
function CombatManager.Purificar(c: Combatiente, conservar: string): number
	local quitados = 0
	for i = #c.Buffs, 1, -1 do
		local buff = c.Buffs[i]
		if buff.Porcentaje < 0 and string.sub(buff.Fuente, 1, #conservar) ~= conservar then
			table.remove(c.Buffs, i)
			quitados += 1
		end
	end
	for i = #c.Periodicos, 1, -1 do
		if c.Periodicos[i].Tipo == "Danio" then
			table.remove(c.Periodicos, i)
			quitados += 1
		end
	end
	-- Ralentizaciones y ceguera también son debilitamientos (hito 3).
	quitados += CombatManager.LimpiarRalentizaciones(c)
	for _, m in modificadores do
		local fn = m.Purificar
		if fn then
			quitados += numeroMod(fn, 0, 0, 1000, c)
		end
	end
	if c.CegadoHasta > ahora() then
		c.CegadoHasta = 0
		quitados += 1
	end
	if quitados > 0 then
		emitir(c.Raiz.Position, "Estado", c.Modelo, "Purificado")
		publicarEfectos(c)
	end
	return quitados
end

-- Quita UN debilitamiento elegible, el más reciente: un debuff de porcentaje
-- (no de consumibles propios: fuentes que empiezan con `conservar`), un daño
-- en el tiempo o, si no hay, las ralentizaciones. No toca aturdimientos,
-- inmovilizaciones ni silencios (Luz Depuradora del Mago Elemental).
-- Devuelve si quitó algo.
function CombatManager.PurificarUno(c: Combatiente, conservar: string): boolean
	for i = #c.Periodicos, 1, -1 do
		if c.Periodicos[i].Tipo == "Danio" then
			table.remove(c.Periodicos, i)
			emitir(c.Raiz.Position, "Estado", c.Modelo, "Purificado")
			publicarEfectos(c)
			return true
		end
	end
	for i = #c.Buffs, 1, -1 do
		local buff = c.Buffs[i]
		if buff.Porcentaje < 0 and string.sub(buff.Fuente, 1, #conservar) ~= conservar then
			table.remove(c.Buffs, i)
			emitir(c.Raiz.Position, "Estado", c.Modelo, "Purificado")
			publicarEfectos(c)
			return true
		end
	end
	if CombatManager.LimpiarRalentizaciones(c) > 0 then
		emitir(c.Raiz.Position, "Estado", c.Modelo, "Purificado")
		publicarEfectos(c)
		return true
	end
	return false
end

-- Quita solo estados etiquetados. Las protecciones y los estados sin metadata conservan su comportamiento.
-- Probabilidad de crítico actual de `c` (estadística, bonos y modificadores de
-- clase), ya con el tope. Solo lectura: la usa el Mago Elemental para que sus
-- críticos extra no pasen de ClassConfig.CriticoMaximo.
function CombatManager.DisiparSelectivo(c: Combatiente, nivel: number, limite: number, soloContar: boolean?): number
	local t = ahora()
	local candidatos: { { Orden: number, Quitar: () -> () } } = {}
	local function agregar(meta: Disipacion?, hasta: number, quitar: () -> ())
		if meta and meta.Disipable and meta.Nivel <= nivel and hasta > t then
			table.insert(candidatos, { Orden = meta.Orden, Quitar = quitar })
		end
	end
	for _, p in c.Periodicos do
		if p.Tipo == "Danio" then
			agregar(p.Disipacion, p.Hasta, function()
				local indice = table.find(c.Periodicos, p)
				if indice then
					table.remove(c.Periodicos, indice)
				end
			end)
		end
	end
	for _, b in c.Buffs do
		if b.Porcentaje < 0 then
			agregar(b.Disipacion, b.Hasta, function()
				local indice = table.find(c.Buffs, b)
				if indice then
					table.remove(c.Buffs, indice)
				end
			end)
		end
	end
	local v = velocidades[c]
	if v then
		for nombre, x in v.Factores do
			agregar(x.Disipacion, x.Hasta, function()
				CombatManager.QuitarFactorVelocidad(c, nombre)
			end)
		end
	end
	agregar(silenciosDisipables[c], c.SilenciadoHasta, function()
		c.SilenciadoHasta = 0
		silenciosDisipables[c] = nil
	end)
	table.sort(candidatos, function(a, b)
		return a.Orden < b.Orden
	end)
	local cantidad = math.min(#candidatos, limite)
	if not soloContar and cantidad > 0 then
		for i = 1, cantidad do
			candidatos[i].Quitar()
		end
		emitir(c.Raiz.Position, "Estado", c.Modelo, "Purificado")
		publicarEfectos(c)
	end
	return cantidad
end

function CombatManager.ProbabilidadCritico(c: Combatiente, escuela: Escuela): number
	return probabilidad(c, "Critico", criticoExtra(c, escuela))
end

-- Dosis de un veneno con nombre que `fuente` tiene puestas en `objetivo`
-- (vigentes). Solo lectura.
function CombatManager.DosisVeneno(objetivo: Combatiente, fuente: Combatiente, nombre: string): number
	local t = ahora()
	local total = 0
	for _, p in objetivo.Periodicos do
		if p.Tipo == "Danio" and p.Veneno == nombre and p.Fuente == fuente and p.Hasta > t then
			total += p.Dosis
		end
	end
	return total
end

-- Registra la redirección de daño (Paladín). Una sola: el Paladín la
-- administra para todos sus vínculos.
function CombatManager.RegistrarRedireccion(fn: Redireccion)
	redireccion = fn
end

-- Recurso de un combatiente a una fracción de su máximo (resurrección:
-- vuelve con un porcentaje). Acotado y sincronizado.
function CombatManager.FijarRecurso(c: Combatiente, fraccion: number)
	if fraccion ~= fraccion then
		return
	end
	-- Solo el maná: una clase con otro recurso (Stamina, …) vuelve con el
	-- suyo como en cualquier reaparición, sin regalo.
	local recurso = string.lower(nombreRecurso(c))
	if recurso ~= "maná" and recurso ~= "mana" then
		return
	end
	c.Mana = c.Stats.ManaMax * math.clamp(fraccion, 0, 1)
	sincronizarMana(c)
end

function CombatManager.DarEscudo(c: Combatiente, cantidad: number, duracion: number, conservarMayor: boolean?)
	local t = ahora()
	local actual = if c.EscudoHasta > t then c.Escudo else 0
	if conservarMayor and actual > 0 and actual >= cantidad then
		return
	end
	c.Escudo = math.max(actual, math.floor(cantidad))
	c.EscudoHasta = t + duracion
	emitir(c.Raiz.Position, "Estado", c.Modelo, `Escudo {c.Escudo}`)
	publicarEfectos(c)
end

-- Saca hasta `cantidad` del escudo vigente (el Velo Protector cuando su
-- entidad se va): lo que dio otro y sobra, queda.
function CombatManager.ReducirEscudo(c: Combatiente, cantidad: number)
	if c.EscudoHasta <= ahora() or cantidad <= 0 then
		return
	end
	c.Escudo = math.max(0, c.Escudo - math.floor(cantidad))
	if c.Escudo <= 0 then
		c.EscudoHasta = 0
	end
	publicarEfectos(c)
end

-- Deja al combatiente sin poder caminar (sí atacar). Los jefes son inmunes.
export type OpcionesControl = {
	-- Jefes y Raid Bosses (atributo `Rango`): la duración por
	-- ClassConfig.ReduccionControlJefe. Antes se decidía por ReduccionAturdir
	-- aturdimiento.
	ReduccionJefes: boolean?,
	-- Jugadores (PvP): ventana de inmunidad al terminar, como el aturdimiento.
	Rendimientos: boolean?,
}

-- Silencia (no puede lanzar habilidades) e interrumpe un casteo. Sin opciones
-- es la regla de siempre; Dominio del Silencio pide jefes a la mitad y
-- rendimientos decrecientes en PvP. Nunca es permanente: dura `duracion`.
-- Devuelve si el silencio entró (false: muerto, inmune o por rendimientos).
function CombatManager.Silenciar(
	c: Combatiente,
	duracion: number,
	opciones: OpcionesControl?,
	disipacion: Disipacion?
): boolean
	if not vivo(c) then
		return false
	end
	if inmuneControl(c) then
		emitir(c.Raiz.Position, "Estado", c.Modelo, "Inmune")
		return false
	end
	local o: OpcionesControl = opciones or {}
	local t = ahora()
	local d = duracion * factorControl(c, "Silenciar")
	if o.ReduccionJefes then
		d = EfectosCombate.DuracionControl(
			d,
			EfectosCombate.FactorControlPorRango(jerarquiaDe(c), ClassConfig.ReduccionControlJefe)
		)
	end
	if o.Rendimientos and c.Player then
		d = EfectosCombate.DuracionConRendimientos(d, t, c.SilenciadoHasta, c.SilenciadoInmuneHasta)
		if d <= 0 then
			emitir(c.Raiz.Position, "Estado", c.Modelo, "Inmune")
			return false
		end
	end
	-- Si dos silencios comparten el estado, una duración protegida conserva prioridad.
	local anterior = c.SilenciadoHasta
	if anterior <= t then
		if disipacion then
			silenciosDisipables[c] = disipacion
		else
			silenciosDisipables[c] = nil
		end
	elseif not disipacion or not disipacion.Disipable then
		silenciosDisipables[c] = nil
	elseif silenciosDisipables[c] and anterior <= t + d then
		silenciosDisipables[c] = disipacion
	end
	c.SilenciadoHasta = math.max(anterior, t + d)
	if o.Rendimientos and c.Player then
		c.SilenciadoInmuneHasta = c.SilenciadoHasta + ClassConfig.InmunidadAturdir
	end
	if c.Estado == "Casting" then
		c.Casteo = nil
		c.Estado = "Idle"
		emitir(c.Raiz.Position, "CasteoFin", c.Modelo, nil)
		local po = c.Player
		if po then
			NetworkBridge.Server.FireClient("HabilidadEstado", po, { Cancelado = true })
		end
	end
	emitir(c.Raiz.Position, "Estado", c.Modelo, "Silenciado")
	publicarEfectos(c)
	return true
end

function CombatManager.Inmovilizar(c: Combatiente, duracion: number)
	if not vivo(c) or EfectosCombate.InmunePorRango(jerarquiaDe(c), "Inmovilizar") then
		return
	end
	if inmuneControl(c) then
		emitir(c.Raiz.Position, "Estado", c.Modelo, "Inmune")
		return
	end
	if resisteMental(c) then
		return
	end
	local t = ahora()
	local previo = inmoviles[c]
	local hasta = math.max(if previo then previo.Hasta else 0, t + duracion * factorControl(c, "Inmovilizar"))
	inmoviles[c] = { Hasta = hasta }
	CombatManager.AplicarFactorVelocidad(c, "Inmovil", 0, hasta - t)
	emitir(c.Raiz.Position, "Estado", c.Modelo, "Inmóvil")
	publicarEfectos(c)
end

function CombatManager.Liberar(c: Combatiente)
	if inmoviles[c] then
		inmoviles[c] = nil
		CombatManager.QuitarFactorVelocidad(c, "Inmovil")
		publicarEfectos(c)
	end
end

-- ¿Está inmovilizado (raíces, hielo)? No puede desplazarse por sí mismo.
function CombatManager.Inmovil(c: Combatiente): boolean
	local i = inmoviles[c]
	return i ~= nil and i.Hasta > ahora()
end

function CombatManager.Silenciado(c: Combatiente): boolean
	return c.SilenciadoHasta > ahora()
end

-- Confusión (Hex de Desorientación del Chamán): un monstruo confundido elige
-- objetivos al azar y no sigue su tabla de amenaza (EnemyManager); un
-- jugador falla golpes directos (modificador `Fallo` del Chamán). No toca la
-- entrada de nadie. Vence sola; la inmunidad a control y la fase protegida
-- la rechazan. Devuelve si entró.
function CombatManager.Confundir(c: Combatiente, duracion: number): boolean
	if not vivo(c) or not (duracion > 0 and duracion < 60) then
		return false
	end
	if inmuneControl(c) or c.Modelo:GetAttribute("Invulnerable") == true then
		emitir(c.Raiz.Position, "Estado", c.Modelo, "Inmune")
		return false
	end
	local d = EfectosCombate.DuracionControl(
		duracion,
		EfectosCombate.FactorControlPorRango(jerarquiaDe(c), ClassConfig.ReduccionControlJefe)
	)
	confundidos[c] = math.max(confundidos[c] or 0, ahora() + d)
	emitir(c.Raiz.Position, "Estado", c.Modelo, "Confundido")
	publicarEfectos(c)
	return true
end

function CombatManager.Confundido(c: Combatiente): boolean
	return (confundidos[c] or 0) > ahora()
end

function CombatManager.RegistrarEspecial(nombre: string, especial: Especial, revalidar: ValidarEspecial?)
	especiales[nombre] = especial
	if revalidar then
		revalidacionesEspeciales[nombre] = revalidar
	else
		revalidacionesEspeciales[nombre] = nil
	end
end

-- Una pared: las habilidades a distancia no la atraviesan mientras exista.
function CombatManager.RegistrarObstaculo(parte: BasePart)
	table.insert(obstaculos, parte)
	parte.Destroying:Connect(function()
		local i = table.find(obstaculos, parte)
		if i then
			table.remove(obstaculos, i)
		end
	end)
end

local paramsObstaculo = RaycastParams.new()
paramsObstaculo.FilterType = Enum.RaycastFilterType.Include

local function hayObstaculo(desde: Vector3, hasta: Vector3): boolean
	if #obstaculos == 0 then
		return false
	end
	paramsObstaculo.FilterDescendantsInstances = obstaculos
	return Workspace:Raycast(desde, hasta - desde, paramsObstaculo) ~= nil
end

local function esOfensiva(hab: Habilidad): boolean
	return hab.Objetivo == "Enemigo" or hab.Objetivo == "AreaEnemigos"
end

-- Combatientes de un bando dentro de un radio.
-- Bandos de jugadores (Rojo/Azul/Neutral): un jugador puede ser enemigo de
-- otro jugador solo con las reglas de PvP de BandoManager.
local function puedeAtacar(c: Combatiente, o: Combatiente): boolean
	-- Un objetivo puede poner su propia condición (el núcleo de un castillo).
	local soloLoAtaca = o.SoloLoAtaca
	if soloLoAtaca and not soloLoAtaca(c) then
		return false
	end
	local pc, po = jugadorDe(c), jugadorDe(o)
	-- Nadie ataca a su propia invocación, ni ella a su dueño.
	if pc ~= nil and pc == po then
		return false
	end
	if c.Bando ~= o.Bando then
		return true -- jugador contra NPC
	end
	-- PvP: con invocaciones lo resuelve el dueño (docs/summoner.md H3).
	return pc ~= nil and po ~= nil and BandoManager.PuedeAtacar(pc, po)
end

-- ¿No puede ayudar (curar o potenciar) a ese jugador? Rivales, o un Neutral
-- intocable que ayuda a alguien que está peleando en PvP.
local function sonRivales(c: Combatiente, o: Combatiente): boolean
	local pc, po = jugadorDe(c), jugadorDe(o)
	if pc == nil or po == nil or pc == po then
		return false
	end
	if BandoManager.SonRivales(pc, po) then
		return true
	end
	return BandoManager.De(pc) == "Neutral" and BandoManager.De(po) ~= "Neutral" and BandoManager.EnZonaPvP(po)
end

local function enRadio(centro: Vector3, radio: number, bando: Bando): { Combatiente }
	local lista: { Combatiente } = {}
	for _, c in combatientes do
		if c.Bando == bando and vivo(c) and (c.Raiz.Position - centro).Magnitude <= radio then
			table.insert(lista, c)
		end
	end
	return lista
end

local function bandoOpuesto(b: Bando): Bando
	return if b == "Jugadores" then "Enemigos" else "Jugadores"
end

-- Enemigos de un combatiente en un radio: los del bando opuesto y, para
-- jugadores, los jugadores rivales con los que vale el PvP en ese momento.
local function enemigosEnRadio(c: Combatiente, centro: Vector3, radio: number): { Combatiente }
	local lista = enRadio(centro, radio, bandoOpuesto(c.Bando))
	local pc = jugadorDe(c)
	if pc then
		for _, o in enRadio(centro, radio, c.Bando) do
			local po = jugadorDe(o)
			if po and po ~= pc and BandoManager.SonHostiles(pc, po) then
				table.insert(lista, o)
			end
		end
	end
	return lista
end

-- Aliados en un radio: mismo bando, sin los jugadores rivales.
local function aliadosEnRadio(c: Combatiente, centro: Vector3, radio: number): { Combatiente }
	local lista: { Combatiente } = {}
	for _, o in enRadio(centro, radio, c.Bando) do
		if not sonRivales(c, o) then
			table.insert(lista, o)
		end
	end
	return lista
end

------------------------------------------------------------------------
-- Habilidades: validación, casteo y ejecución
------------------------------------------------------------------------

-- Alcance real de una habilidad: el de la ficha, estirado por los talentos.
local function rangoDe(c: Combatiente, hab: Habilidad): number
	local r = hab.Rango * mods(c, hab.Id).Rango
	for _, fn in modificadoresAlcance do
		local ok, f = pcall(fn, c, hab)
		if ok and typeof(f) == "number" and f == f and f > 0 and f < 10 then
			r *= f
		end
	end
	return r
end

-- Resuelve el objetivo según el tipo de habilidad. Devuelve (ok, objetivo, motivo).
local function resolverObjetivo(c: Combatiente, hab: Habilidad, pedido: Combatiente?): (boolean, Combatiente?, string?)
	local rango = rangoDe(c, hab)
	local alcance = rango + ClassConfig.ToleranciaRango
	local centro: string? = hab.Centro
	local tipo: string = hab.Objetivo
	if hab.ObjetivoLibre then
		-- La mecánica valida el objetivo (y pone la recarga aunque falle).
		return true, pedido, nil
	elseif hab.ObjetivoCualquiera then
		-- Cualquier combatiente vivo (aliado, Neutral, enemigo, invocación) o
		-- uno mismo sin selección. No es ofensiva: ninguna regla de bando.
		local o = pedido or c
		if not vivo(o) then
			return false, nil, "Ese objetivo no está disponible."
		end
		if o ~= c then
			if CombatManager.EsInvisible(o) and sonRivales(c, o) then
				return false, nil, "No podés ver a ese objetivo."
			end
			if not CombatManager.MismaInstancia(c, o) then
				return false, nil, "Ese objetivo no está disponible."
			end
			if distancia(c, o) > alcance then
				return false, nil, "Fuera de alcance."
			end
			if not CombatManager.LineaDeVision(c.Raiz.Position, o.Raiz.Position) then
				return false, nil, "Hay una pared en el medio."
			end
		end
		return true, o, nil
	elseif hab.ObjetivoAliadoEstricto then
		local aliado = pedido or c
		if not CombatManager.PuedeAsistir(c, aliado) or distancia(c, aliado) > rango then
			return false, nil, "Ese aliado no está disponible o está fuera de alcance."
		end
		if not CombatManager.LineaDeVision(c.Raiz.Position, aliado.Raiz.Position) then
			return false, nil, "Hay una pared en el medio."
		end
		return true, aliado, nil
	elseif tipo == "Propio" then
		return true, c, nil
	elseif tipo == "Aliado" or (tipo == "AreaAliados" and centro == "Objetivo") then
		if pedido == nil or pedido.Bando ~= c.Bando or sonRivales(c, pedido) or not vivo(pedido) then
			return true, c, nil -- sin aliado válido: se lanza sobre uno mismo
		end
		-- Mago Elemental: su soporte nunca cruza a otra instancia (las demás
		-- clases siguen con la regla de siempre).
		if hab.ElementId and not CombatManager.MismaInstancia(c, pedido) then
			return true, c, nil
		end
		if distancia(c, pedido) > alcance then
			return false, nil, "Tu aliado está demasiado lejos."
		end
		return true, pedido, nil
	elseif tipo == "Enemigo" or (tipo == "AreaEnemigos" and centro == "Objetivo") then
		if
			pedido == nil
			or not puedeAtacar(c, pedido)
			or not vivo(pedido)
			or (hab.MismaInstancia and not CombatManager.MismaInstancia(c, pedido))
		then
			if hab.ObjetivoOpcional then
				return true, nil, nil
			end
			if pedido and pedido.Player and c.Player and pedido ~= c then
				local bp = BandoManager.De(pedido.Player)
				return false,
					nil,
					if bp == "Neutral"
						then "Ese jugador es Neutral: no se lo puede atacar."
						elseif BandoManager.De(c.Player) == bp then "Es de tu mismo bando."
						else "Solo se puede pelear entre bandos en zonas PvP o en la Guerra."
			end
			return false, nil, "Necesitás un enemigo seleccionado."
		end
		if CombatManager.EsInvisible(pedido) then
			return false, nil, "No podés ver a ese objetivo."
		end
		if distancia(c, pedido) > alcance then
			return false, nil, "Fuera de alcance."
		end
		if rango > ClassConfig.RangoCuerpoACuerpo and hayObstaculo(c.Raiz.Position, pedido.Raiz.Position) then
			return false, nil, "Hay una pared en el medio."
		end
		return true, pedido, nil
	end
	return true, nil, nil -- área centrada en uno mismo
end

-- Modo apuntado: el jugador manda el punto del mundo bajo su mira y el servidor
-- decide a quién le pega. Devuelve (ok, objetivo, motivo, centro, lista):
--   * cuerpo a cuerpo ("Enemigo" con rango corto): todos los enemigos en un
--     cono hacia la mira (lista); el objetivo es el más cercano.
--   * a distancia: el primer enemigo (o aliado) cerca de la línea de la mira.
--   * área sobre un objetivo: centrada en el punto, acotado al rango.
-- `preferido`: el objetivo elegido al empezar un casteo (si sigue valiendo, se mantiene).
local paramsMira = RaycastParams.new()
paramsMira.FilterType = Enum.RaycastFilterType.Exclude
paramsMira.RespectCanCollide = true

local function resolverApuntado(
	c: Combatiente,
	hab: Habilidad,
	punto: Vector3,
	preferido: Combatiente?
): (boolean, Combatiente?, string?, Vector3?, { Combatiente }?)
	local tipo: string = hab.Objetivo
	local rango = rangoDe(c, hab)
	local alcance = rango + ClassConfig.ToleranciaRango
	local ojo = c.Raiz.Position + Vector3.new(0, 1.5, 0)
	local hacia = punto - ojo
	if hacia.Magnitude < 0.1 then
		hacia = c.Raiz.CFrame.LookVector
	end
	local dir = hacia.Unit

	if tipo == "Propio" or ((tipo == "AreaEnemigos" or tipo == "AreaAliados") and hab.Centro ~= "Objetivo") then
		local ok, o, motivo = resolverObjetivo(c, hab, nil)
		return ok, o, motivo, nil, nil
	end

	if (tipo == "AreaEnemigos" or tipo == "AreaAliados") and hab.Centro == "Objetivo" then
		-- Sin atravesar paredes: si hay algo entre el ojo y el punto, el área cae ahí.
		local ignorar: { Instance } = {}
		for _, otro in combatientes do
			table.insert(ignorar, otro.Modelo)
		end
		paramsMira.FilterDescendantsInstances = ignorar
		local choque = Workspace:Raycast(ojo, punto - ojo, paramsMira)
		if choque then
			punto = choque.Position
		end
		local desdeRaiz = punto - c.Raiz.Position
		local centro = if desdeRaiz.Magnitude > rango then c.Raiz.Position + desdeRaiz.Unit * rango else punto
		return true, nil, nil, centro, nil
	end

	if tipo == "Enemigo" and rango <= ClassConfig.RangoCuerpoACuerpo then
		local plano = Vector3.new(dir.X, 0, dir.Z)
		plano = if plano.Magnitude > 0.01 then plano.Unit else c.Raiz.CFrame.LookVector
		local coseno = math.cos(math.rad(ClassConfig.MedioAnguloCono))
		local lista: { Combatiente } = {}
		local masCerca: Combatiente? = nil
		local menor = math.huge
		for _, o in enemigosEnRadio(c, c.Raiz.Position, alcance) do
			if CombatManager.EsInvisible(o) or (hab.MismaInstancia and not CombatManager.MismaInstancia(c, o)) then
				continue
			end
			local v = o.Raiz.Position - c.Raiz.Position
			local vPlano = Vector3.new(v.X, 0, v.Z)
			local d = vPlano.Magnitude
			if d < 2.5 or vPlano.Unit:Dot(plano) >= coseno then
				table.insert(lista, o)
				if d < menor then
					masCerca, menor = o, d
				end
			end
		end
		if #lista == 0 then
			return false, nil, "No hay enemigos adelante.", nil, nil
		end
		-- Hasta 5, los más cercanos primero.
		table.sort(lista, function(a: Combatiente, b: Combatiente): boolean
			return (a.Raiz.Position - c.Raiz.Position).Magnitude < (b.Raiz.Position - c.Raiz.Position).Magnitude
		end)
		while #lista > 5 do
			table.remove(lista)
		end
		return true, masCerca, nil, nil, lista
	end

	-- A distancia: si el objetivo del casteo sigue valiendo, se mantiene.
	if preferido then
		local ok, o = resolverObjetivo(c, hab, preferido)
		if ok and o == preferido then
			return true, o, nil, nil, nil
		end
	end
	local candidatos: { Combatiente } = if tipo == "Enemigo"
		then enemigosEnRadio(c, c.Raiz.Position, alcance)
		else aliadosEnRadio(c, c.Raiz.Position, alcance)
	local elegido: Combatiente? = nil
	local menor = math.huge
	for _, o in candidatos do
		if
			o == c
			or (tipo == "Enemigo" and CombatManager.EsInvisible(o))
			or (hab.MismaInstancia and not CombatManager.MismaInstancia(c, o))
		then
			continue
		end
		local v = o.Raiz.Position - ojo
		local largo = v:Dot(dir)
		if largo > 0 and largo <= alcance + 2 and (v - dir * largo).Magnitude <= ClassConfig.ToleranciaMira then
			if largo < menor then
				elegido, menor = o, largo
			end
		end
	end
	if tipo == "Enemigo" then
		if not elegido then
			if hab.ObjetivoOpcional then
				return true, nil, nil, nil, nil
			end
			return false, nil, "No hay ningún enemigo en la mira (o está fuera de alcance).", nil, nil
		end
		if hayObstaculo(c.Raiz.Position, elegido.Raiz.Position) then
			return false, nil, "Hay una pared en el medio.", nil, nil
		end
		return true, elegido, nil, nil, nil
	end
	-- Aliado: sin nadie en la mira, sobre uno mismo.
	return true, elegido or c, nil, nil, nil
end

-- Un ataque, para la velocidad de ataque: habilidad de Categoría I que daña.
local function esAtaque(hab: Habilidad): boolean
	if hab.Categoria ~= 1 then
		return false
	end
	for _, e in hab.Efectos do
		if e.Tipo == "Danio" then
			return true
		end
	end
	return false
end

-- Costo real de una habilidad: los talentos pueden abaratarla, y los
-- modificadores (Zapateo del Arcanista) también, hasta la mitad como mucho.
local function costoDe(c: Combatiente, hab: Habilidad): number
	-- Costo cero de lanzamiento (Legado del Archimago): ni descuento ni
	-- crédito, solo no se cobra.
	for _, m in modificadores do
		local fn = m.CostoCero
		if fn then
			local ok, si = pcall(fn, c, hab)
			if ok and si == true then
				return 0
			end
		end
	end
	local factor = mods(c, hab.Id).Costo
	for _, m in modificadores do
		local fn = m.Costo
		if fn then
			factor *= numeroMod(fn, 1, 0.5, 1, c, hab)
		end
	end
	return EfectosCombate.CostoEfectivo(hab.CostoMana, factor)
end

-- Lo que se cobró de verdad en cada uso de cada habilidad (hito L.11): el
-- reembolso devuelve exactamente eso, una sola vez, y solo si el pagador
-- sigue en la misma clase, vivo y conectado (LibroCobros, puro y probado).
local cobrados: { [Combatiente]: LibroCobros.Libro } = setmetatable({}, { __mode = "k" }) :: any
-- Generación de clase de cada jugador: sube con cada cambio de clase. Un
-- cobro de una generación anterior no se devuelve, aunque el jugador haya
-- vuelto a la misma clase.
local generacionClase: { [Player]: number } = {}
-- Ganchos que corren ANTES de cambiar la clase, sin ceder el hilo (el Bardo
-- corta su Danza sin reembolso). Ver CombatManager.RegistrarCambioClase.
local antesDeCambiarClase: { (Player, Combatiente?) -> () } = {}

-- Factor de tiempo de un ataque (Cat I con daño): el menor entre la Danza
-- (AceleracionAtaque) y la cadencia de los modificadores. No se multiplican:
-- vale el más rápido, con el piso de siempre al aplicarlo.
local function factorTiempoAtaque(c: Combatiente, hab: Habilidad, t: number): number
	local f = 1
	local acel = c.AceleracionAtaque
	if acel and acel.Hasta > t then
		f = acel.Factor
	end
	for _, m in modificadores do
		local fn = m.Cadencia
		if fn then
			f = math.min(f, 1 / numeroMod(fn, 1, 1, 2, c, hab))
		end
	end
	return f
end

-- Cobra maná y recarga. Talentos y consumibles (prisa) acortan la recarga
-- (salvo `RecargaExacta`); las
-- largas sobreviven a morir y se guardan en el perfil.
-- ¿Esta habilidad no pone ni espera recarga ahora? (Avatar del Chamán: sus
-- tótems). Una excepción temporal: no escribe nada en las recargas guardadas.
local function sinRecarga(c: Combatiente, hab: Habilidad): boolean
	for _, m in modificadores do
		local fn = m.SinRecarga
		if fn then
			local ok, si = pcall(fn, c, hab)
			if ok and si == true then
				return true
			end
		end
	end
	return false
end

-- Torpeza (Chamán): la PRÓXIMA recarga que empiece mientras dure la marca se
-- alarga una vez. Se consume al cobrar (o en el próximo ataque de un NPC).
local penalizacionesRecarga: { [Combatiente]: { Factor: number, Hasta: number } } = setmetatable({}, { __mode = "k" }) :: any

local function cobrar(c: Combatiente, hab: Habilidad, t: number)
	local m = mods(c, hab.Id)
	local costo = costoDe(c, hab)
	c.Mana -= costo
	sincronizarMana(c)
	local duenio = jugadorDe(c)
	-- La recarga va al titular: el jugador, o el dueño de la invocación.
	local titular = titularRecarga(c)
	-- Recarga exacta (Arquero Cat II–IV): ni talentos ni prisa la acortan.
	local recarga =
		EfectosCombate.Recarga(hab.Cooldown, m.Recarga, if duenio then prisaDe(duenio) else 0, hab.RecargaExacta)
	-- Recarga reducida por un modificador (Zapateo del Arcanista: −10 %
	-- solo a hechizos): nunca a una recarga exacta. Se decide acá, al cobrar:
	-- no es retroactiva.
	if not hab.RecargaExacta then
		for _, mod in modificadores do
			local fn = mod.Recarga
			if fn then
				recarga *= numeroMod(fn, 1, 0.5, 1, c, hab)
			end
		end
	end
	-- Danza: «velocidad de ataque» acelera SOLO los ataques (Cat I con daño),
	-- con piso; el resto de las recargas no cambia. La cadencia del Bardo
	-- entra por el mismo lugar y no se multiplica con la Danza.
	if esAtaque(hab) then
		local f = factorTiempoAtaque(c, hab, t)
		if f < 1 then
			recarga = EfectosCombate.Acelerado(recarga, f, ClassConfig.GCDMinimo)
		end
	end
	-- Lentitud de ataque (Miasma Ralentizador): los ataques recargan más lento.
	if esAtaque(hab) then
		recarga *= CombatManager.FactorCadencia(c)
	end
	-- Sobrecarga del Nexo: lo que la invocación empieza durante ella recarga a
	-- la mitad (única excepción expresa a la recarga exacta), con piso. Nada
	-- retroactivo: se decide al cobrar.
	if c.EsInvocacion then
		local f = math.clamp(factorRecargaInvocacion(c, hab), 0.1, 1)
		if f < 1 then
			recarga = math.max(ClassConfig.GCDMinimo, recarga * f)
		end
	end
	-- Avatar del Chamán: sus tótems no ponen recarga (la que ya corría sigue
	-- corriendo, intacta). Se cobra todo lo demás.
	if sinRecarga(c, hab) then
		local libroS = cobrados[c]
		if not libroS then
			libroS = LibroCobros.Nuevo()
			cobrados[c] = libroS
		end
		local datosS = if duenio then DataManager.GetData(duenio) else nil
		LibroCobros.Anotar(
			libroS,
			hab.Id,
			costo,
			if datosS then datosS.Clase else nil,
			if duenio then generacionClase[duenio] or 0 else 0,
			titular.Cooldowns[hab.Id] or 0,
			t
		)
		return
	end
	-- Torpeza: solo recargas cortas (no las largas guardadas), una vez.
	if hab.Cooldown < ClassConfig.CooldownLargo then
		recarga *= CombatManager.ConsumirPenalizacionRecarga(titular)
	end
	titular.Cooldowns[hab.Id] = t + recarga
	if duenio and hab.Cooldown >= ClassConfig.CooldownLargo then
		local largos = cooldownsLargos[duenio] or {}
		cooldownsLargos[duenio] = largos
		largos[hab.Id] = t + recarga
		DataManager.SetCooldownLargo(duenio, hab.Id, t + recarga)
	end
	-- Se anota lo descontado de verdad, con la clase y la generación del
	-- pagador y la recarga que puso esta ejecución.
	local libro = cobrados[c]
	if not libro then
		libro = LibroCobros.Nuevo()
		cobrados[c] = libro
	end
	local datos = if duenio then DataManager.GetData(duenio) else nil
	LibroCobros.Anotar(
		libro,
		hab.Id,
		costo,
		if datos then datos.Clase else nil,
		if duenio then generacionClase[duenio] or 0 else 0,
		t + recarga,
		t
	)
end

local function ejecutar(
	c: Combatiente,
	hab: Habilidad,
	indice: number,
	objetivo: Combatiente?,
	centroForzado: Vector3?,
	listaForzada: { Combatiente }?,
	apunte: Vector3?,
	jugadorObjetivo: Player?
)
	local t = ahora()
	local m = mods(c, hab.Id)
	-- Se revalida al ejecutar (al final de un casteo los buffs pueden haber
	-- cambiado): el mismo costo que se cobra abajo.
	if not EfectosCombate.PuedePagar(c.Mana, costoDe(c, hab)) then
		avisar(c.Player, `No tenés {nombreRecurso(c)} suficiente.`)
		c.Estado = "Idle"
		-- Al final de un casteo: se cierra del todo (barra, animación de los
		-- demás y estado del cliente), como cualquier casteo cancelado
		-- (revisión del hito K: con un descuento que vence a mitad de casteo
		-- quedaba a medias).
		if c.Casteo then
			c.Casteo = nil
			emitir(c.Raiz.Position, "CasteoFin", c.Modelo, nil)
			local po = c.Player
			if po then
				NetworkBridge.Server.FireClient("HabilidadEstado", po, { Cancelado = true })
			end
		end
		return
	end
	-- Cobro diferido (UNLOCK): acá solo se valida el maná; maná y recarga se
	-- cobran cuando el servidor confirma la apertura (CobrarDiferido).
	if not hab.CobroDiferido then
		cobrar(c, hab, t)
	end
	c.Estado = "Attacking"
	local gcd = ClassConfig.GCD
	if esAtaque(hab) then
		local f = factorTiempoAtaque(c, hab, t)
		if f < 1 then
			gcd = EfectosCombate.Acelerado(gcd, f, ClassConfig.GCDMinimo)
		end
	end
	c.BloqueoHasta = t + gcd
	c.Casteo = nil
	-- Atacar revela. Por defecto rompen el sigilo las ofensivas; una habilidad
	-- puede declarar lo contrario (Paso Sombra, UNLOCK). Si la rompe estando
	-- oculto, esta ejecución es un ataque desde el sigilo: lo leen los
	-- modificadores de golpe y se apaga al terminar, sin ceder el hilo.
	local rompe = if hab.RompeSigilo ~= nil then hab.RompeSigilo else esOfensiva(hab)
	c.AtaqueDesdeSigilo = rompe and CombatManager.EsInvisible(c)
	if rompe then
		terminarInvisibilidad(c, "Ataque")
	end
	if esOfensiva(hab) then
		marcarCombate(c)
	end

	local objetivos: { Combatiente } = {}
	if listaForzada then
		objetivos = listaForzada
	elseif hab.Objetivo == "AreaEnemigos" or hab.Objetivo == "AreaAliados" then
		local centro = centroForzado
			or (if hab.Centro == "Objetivo" and objetivo then objetivo.Raiz.Position else c.Raiz.Position)
		local radio = (hab.Radio or 10) * m.Radio
		objetivos = if hab.Objetivo == "AreaEnemigos"
			then enemigosEnRadio(c, centro, radio)
			else aliadosEnRadio(c, centro, radio)
		-- Cono hacia adelante (áreas centradas en quien lanza).
		local cono = hab.Cono
		if cono then
			local frente = c.Raiz.CFrame.LookVector
			local plano = Vector3.new(frente.X, 0, frente.Z)
			local coseno = math.cos(math.rad(cono))
			local dentro: { Combatiente } = {}
			for _, o in objetivos do
				local v = o.Raiz.Position - c.Raiz.Position
				local vp = Vector3.new(v.X, 0, v.Z)
				if vp.Magnitude < 2.5 or (plano.Magnitude > 0.01 and vp.Unit:Dot(plano.Unit) >= coseno) then
					table.insert(dentro, o)
				end
			end
			objetivos = dentro
		end
		-- Áreas que no cruzan instancias (Dominio del Silencio): solo los que
		-- están en la misma mazmorra que quien lanza (o todos en el mundo abierto).
		if hab.MismaInstancia then
			local filtrados: { Combatiente } = {}
			for _, o in objetivos do
				if CombatManager.MismaInstancia(c, o) then
					table.insert(filtrados, o)
				end
			end
			objetivos = filtrados
		end
	elseif objetivo then
		objetivos = { objetivo }
	end

	-- Un Neutral que ataca a un jugador toma el bando contrario al de su víctima.
	-- Con invocaciones, de los dos lados responde el dueño (jugadorDe).
	local pc = jugadorDe(c)
	-- (Un disparo balístico cambia el bando recién al impactar: ImpactoBalistico.)
	if pc and esOfensiva(hab) and not hab.Balistica and not hab.Zona and not hab.ResuelveEspecial then
		for _, o in objetivos do
			local po = jugadorDe(o)
			if po and po ~= pc then
				BandoManager.AlAtacar(pc, po)
			end
		end
	end

	-- Un disparo balístico no aplica nada al lanzar: sus efectos los aplica
	-- el impacto real (ImpactoBalistico), aunque se haya elegido un objetivo.
	if hab.Balistica or hab.Zona or hab.ResuelveEspecial then
		table.clear(objetivos)
	end
	for _, o in objetivos do
		for _, efecto in hab.Efectos do
			-- Golpe en cono (modo apuntado): los demás del cono solo reciben el
			-- daño; aturdir, provocar y demás efectos van al objetivo principal.
			if listaForzada and o ~= objetivo and (efecto.Tipo :: string) ~= "Danio" then
				continue
			end
			if vivo(o) or efecto.Tipo == "Aura" then
				aplicarEfecto(c, o, efecto, hab.Id, hab, o == objetivo)
			end
		end
	end

	local propios = hab.EfectosPropios
	if propios then
		for _, efecto in propios do
			aplicarEfecto(c, c, efecto, hab.Id, hab, false)
		end
	end
	local especial = if hab.Especial then especiales[hab.Especial] else nil
	if especial then
		local hacer = especial.Hacer
		local okEspecial, err = pcall(function(): nil
			hacer(c, hab, objetivo, apunte, jugadorObjetivo)
			return nil
		end)
		if not okEspecial then
			warn(`[Combate] Error en la habilidad {hab.Id}: {err}`)
		end
	end
	c.AtaqueDesdeSigilo = false

	local player = jugadorDe(c)
	if player then
		NetworkBridge.Server.FireClient("HabilidadEstado", player, {
			Indice = indice,
			ListoEn = titularRecarga(c).Cooldowns[hab.Id],
			GcdHasta = c.BloqueoHasta,
		})
	end
	-- Visual para los clientes cercanos: animación, proyectil, impacto o área.
	local centroArea: Vector3? = nil
	if hab.Objetivo == "AreaEnemigos" or hab.Objetivo == "AreaAliados" then
		centroArea = centroForzado
			or (if hab.Centro == "Objetivo" and objetivo then objetivo.Raiz.Position else c.Raiz.Position)
	end
	local alcanzados: { Model } = {}
	for _, o in objetivos do
		table.insert(alcanzados, o.Modelo)
	end
	emitir(c.Raiz.Position, "Accion", c.Modelo, hab.Id, {
		Objetivo = if objetivo then objetivo.Modelo else nil,
		Centro = centroArea,
		Radio = if hab.Radio then hab.Radio * m.Radio else nil,
		Alcanzados = alcanzados,
	})
end

-- Cancela un casteo en curso y avisa al jugador.
local function cancelarCasteo(c: Combatiente, motivo: string)
	c.Casteo = nil
	c.Estado = "Idle"
	emitir(c.Raiz.Position, "CasteoFin", c.Modelo, nil)
	local player = c.Player
	avisar(player, motivo)
	if player then
		NetworkBridge.Server.FireClient("HabilidadEstado", player, { Cancelado = true })
	end
end

-- Corta el casteo en curso de `c` (si castea), con su aviso. Lo usa la
-- consagración del Mago Elemental: lo que se casteaba con el elemento
-- anterior no se completa. Devuelve si había casteo.
function CombatManager.CancelarCasteo(c: Combatiente, motivo: string): boolean
	if c.Estado ~= "Casting" or not c.Casteo then
		return false
	end
	cancelarCasteo(c, motivo)
	return true
end

-- Termina un casteo: valida que siga en pie y ejecuta la habilidad.
local function completarCasteo(c: Combatiente, id: number, hab: Habilidad, _player: Player?): nil
	local casteo = c.Casteo
	local estadoActual: Estado = c.Estado
	if not casteo or casteo.Id ~= id or estadoActual ~= "Casting" or not vivo(c) then
		return nil -- interrumpido (aturdido, muerto o reemplazado)
	end
	local cancelar: string? = nil
	local centro: Vector3? = nil
	local lista: { Combatiente }? = nil
	local genInicio = casteo.GenElemental
	local datosFinal = if genInicio and c.Player then DataManager.GetData(c.Player) else nil
	if
		genInicio
		and (
			not datosFinal
			or not ReglasElementales.Vigente(genInicio, DataManager.EstadoElemental(datosFinal))
			or ReglasElementales.Autoriza(true, DataManager.EstadoElemental(datosFinal), hab) ~= nil
		)
	then
		-- Mago Elemental: se consagró a otro elemento (o cambió de clase)
		-- mientras casteaba: el hechizo del elemento anterior no sale.
		cancelar = "Cambiaste de elemento: se canceló el hechizo."
	elseif CombatManager.Desarmado(c) and EfectosCombate.BloqueadaPorDesarme(hab) then
		-- Desarmado a mitad del casteo (el Railgun): no sale.
		cancelar = "Estás desarmado."
	elseif (c.Raiz.Position - casteo.PosInicio).Magnitude > ClassConfig.MovimientoMaxCasteo then
		cancelar = "Te moviste: se canceló el hechizo."
	elseif hab.Balistica then
		-- Un disparo balístico no resuelve objetivo al terminar el casteo: el
		-- impacto lo decide el vuelo (ProyectilesManager). Solo se re-chequea
		-- la mecánica (arma, munición, tensión).
		local especial = if hab.Especial then especiales[hab.Especial] else nil
		local puede = especial and especial.Puede
		local impedimento = if puede then puede(c, hab, nil, casteo.Punto) else nil
		if impedimento then
			cancelar = impedimento
		else
			casteo.Objetivo = nil
		end
	else
		local okFinal, objetivoFinal, motivoFinal
		local punto = casteo.Punto
		if punto then
			okFinal, objetivoFinal, motivoFinal, centro, lista = resolverApuntado(c, hab, punto, casteo.Objetivo)
		else
			okFinal, objetivoFinal, motivoFinal = resolverObjetivo(c, hab, casteo.Objetivo)
		end
		if not okFinal then
			cancelar = motivoFinal or "Objetivo inválido."
		else
			casteo.Objetivo = objetivoFinal
		end
	end
	if cancelar then
		cancelarCasteo(c, cancelar)
		return nil
	end
	if hab.RevalidarEspecial and hab.Especial then
		local especial = especiales[hab.Especial]
		local validar: ValidarEspecial? = revalidacionesEspeciales[hab.Especial]
		if not validar and especial then
			validar = especial.Puede
		end
		local motivo = if validar then validar(c, hab, casteo.Objetivo, casteo.Apunte, casteo.JugadorObjetivo) else nil
		if motivo then
			cancelarCasteo(c, motivo)
			return nil
		end
	end
	local apunteFinal = if hab.Balistica then casteo.Punto else casteo.Apunte
	ejecutar(c, hab, casteo.Indice, casteo.Objetivo, centro, lista, apunteFinal, casteo.JugadorObjetivo)
	return nil
end

local NOMBRES_ARMA: { [string]: string } = {
	Daga = "una daga",
	DagaDoble = "dagas dobles",
	Espada = "una espada",
	Baculo = "un báculo",
	Arco = "un arco",
	Ballesta = "una ballesta",
}

-- Motivo por el que el arma equipada no sirve para esta habilidad, o nil.
local function armaInvalida(arma: Types.ItemInstancia?, requiere: { string }): string?
	local def = if arma then ItemCatalog[arma.ItemId] else nil
	local tipo = if def then def.TipoArma else nil
	if not tipo or not table.find(requiere, tipo) then
		local nombres: { string } = {}
		for _, r in requiere do
			table.insert(nombres, NOMBRES_ARMA[r] or r)
		end
		return `Necesitás {table.concat(nombres, " o ")} en la mano principal.`
	end
	if arma and ForjaConfig.Roto(arma) then
		return "Tu arma está rota: repárala antes de usarla."
	end
	return nil
end

-- Hacia dónde apunta un disparo balístico. El punto del cliente ya llega
-- finito (lo filtra el remote); si falta, el objetivo seleccionado (si se le
-- puede pegar y se lo ve) y si no, el frente del personaje a su alcance.
local function apunteBalistico(c: Combatiente, hab: Habilidad, pedido: Combatiente?, punto: Vector3?): Vector3
	if punto then
		return punto
	end
	if pedido and vivo(pedido) and puedeAtacar(c, pedido) and not CombatManager.EsInvisible(pedido) then
		return pedido.Raiz.Position
	end
	return c.Raiz.Position + c.Raiz.CFrame.LookVector * math.max(rangoDe(c, hab), 10)
end

-- Rugido de una invocación sobre un jugador (PvP del Summoner): mientras
-- dure, sus habilidades a UN enemigo (o un área sobre un enemigo) van al
-- provocador. Vale solo si el provocador sigue vivo, atacable y al alcance.
local function provocadorPvP(c: Combatiente, hab: Habilidad): Combatiente?
	local prov = c.ProvocadoPor
	if not c.Player or not prov or c.ProvocadoHasta <= ahora() or not prov.EsInvocacion then
		return nil
	end
	local tipo: string = hab.Objetivo
	local centro: string? = hab.Centro
	if tipo ~= "Enemigo" and not (tipo == "AreaEnemigos" and centro == "Objetivo") then
		return nil
	end
	if not CombatManager.PuedeAtacarA(c, prov) then
		return nil
	end
	if distancia(c, prov) > rangoDe(c, hab) + ClassConfig.ToleranciaRango then
		return nil
	end
	return prov
end

local function intentarHabilidad(
	c: Combatiente,
	indice: number,
	pedido: Combatiente?,
	punto: Vector3?,
	pidio: boolean?,
	jugadorObjetivo: Player?
)
	local player = c.Player
	local datos = player and DataManager.GetData(player)
	local def = datos and ClassConfig.Clases[datos.Clase]
	if not def then
		avisar(player, "Primero elegí una clase.")
		return
	end
	local hab = def.Habilidades[indice]
	if not hab then
		return
	end
	-- Una habilidad del catálogo cuya mecánica todavía no está escrita: se
	-- rechaza con su motivo antes de cobrar nada.
	if hab.ObjetivoAliadoEstricto and pidio and not pedido then
		avisar(player, "Ese objetivo ya no está disponible.")
		return
	end
	local deshabilitada = hab.Deshabilitada
	if deshabilitada then
		avisar(player, deshabilitada)
		return
	end
	-- Interrumpido hace un instante: no empieza otro hechizo con tiempo de
	-- lanzamiento hasta que pase el bloqueo (los instantáneos sí).
	if hab.TiempoCasteo > 0 and (c.BloqueoCasteoHasta or 0) > ahora() then
		avisar(player, "Te cortaron el hechizo: esperá un instante.")
		return
	end
	-- Mago Elemental: solo las diez del elemento consagrado del PERFIL (nunca
	-- lo que diga el cliente, un atributo o una tarjeta de la barra). Falla
	-- cerrada y antes de cobrar nada: sin consagración, ninguna.
	local genElemental: number? = nil
	if def.Elemental and datos then
		local estado = DataManager.EstadoElemental(datos)
		local motivo = ReglasElementales.Autoriza(true, estado, hab)
		if motivo then
			avisar(player, motivo)
			return
		end
		genElemental = estado.Generacion
	end
	-- Restricciones de los modificadores (silencio selectivo, banquete,
	-- canal en curso): antes de cobrar nada.
	for _, m in modificadores do
		local fn = m.Restriccion
		if fn then
			local ok, motivo = pcall(fn, c, hab)
			if ok and typeof(motivo) == "string" then
				avisar(player, motivo)
				return
			end
		end
	end
	-- Desarmado (Disparo de Desarme): las acciones de arma o escudo se
	-- rechazan en el servidor, antes de cobrar. El equipo no se toca.
	if CombatManager.Desarmado(c) and EfectosCombate.BloqueadaPorDesarme(hab) then
		avisar(player, "Estás desarmado.")
		return
	end
	-- El arma la mira el servidor en el equipamiento guardado: nada de lo que
	-- diga el cliente ni de los atributos de una Tool.
	local requiere = hab.RequiereArma
	if requiere and datos then
		local motivo = armaInvalida(datos.Equipamiento.ArmaPrincipal, requiere)
		if motivo then
			avisar(player, motivo)
			return
		end
	end
	-- Todas las habilidades personales de la clase están disponibles sin
	-- equipamiento manual ni límite de cuatro por categoría. El Summoner
	-- mantiene su protección: solo las habilidades de la invocación activa
	-- pueden ejecutarse mediante los botones de la barra derivada.
	if
		def.BarrasDerivadas
		and player
		and datos
		and not hab.Selector
		and not table.find(barrasDe(player, datos), hab.Id)
	then
		avisar(player, "Esa habilidad no pertenece a tu invocación activa.")
		return
	end
	-- Habilidad de la entidad invocada: la lanza la invocación activa (fuente
	-- del daño, su maná, su estado), con la recarga del jugador.
	if hab.Dueno == "Invocacion" then
		-- El control sobre el DUEÑO también frena las órdenes de habilidad:
		-- aturdido, silenciado, casteando o caído no manda nada (hallazgo 3).
		actualizarEstado(c)
		if c.Estado == "Stunned" then
			avisar(player, "Estás aturdido.")
			return
		elseif c.Estado == "Casting" or c.Estado == "Dead" then
			return
		elseif ahora() < c.SilenciadoHasta then
			avisar(player, "Estás silenciado.")
			return
		end
		local inv = if player then lanzadorInvocacion(player, hab) else nil
		if not inv then
			avisar(player, "Necesitás una entidad de ese tipo invocada.")
			return
		end
		c = inv
	end

	actualizarEstado(c)
	if c.Estado == "Stunned" then
		avisar(player, "Estás aturdido.")
		return
	elseif c.Estado ~= "Idle" then
		return -- casteando o en GCD: se ignora en silencio
	end
	local t = ahora()
	if t < c.SilenciadoHasta then
		avisar(player, "Estás silenciado.")
		return
	end
	if t < (titularRecarga(c).Cooldowns[hab.Id] or 0) and not sinRecarga(c, hab) then
		return
	end
	-- Costo EFECTIVO (talentos y modificadores), el mismo que se cobra: con
	-- 90 de maná y un costo de 100 rebajado a 80, se puede (hito K del Bardo).
	if not EfectosCombate.PuedePagar(c.Mana, costoDe(c, hab)) then
		avisar(player, `No tenés {nombreRecurso(c)} suficiente.`)
		return
	end
	-- Provocado por una invocación en PvP: lo que va a un enemigo va al
	-- provocador, si sigue atacable y al alcance (si no, nada cambia).
	local provocador = provocadorPvP(c, hab)
	if provocador then
		pedido = provocador
		punto = nil
	end
	local ok, objetivo, motivo, centro, lista
	-- Disparo balístico: no se resuelve a quién le pega (eso lo decide el
	-- vuelo). Solo se fija hacia dónde apunta: el punto de la mira o, sin
	-- mira, el objetivo seleccionado o el frente del personaje.
	local apunte: Vector3? = nil
	if hab.Balistica then
		-- Las que necesitan un objetivo (la ráfaga, el guiado) lo validan como
		-- cualquier habilidad: vivo, atacable, visible, al alcance, sin pared.
		if not hab.ObjetivoOpcional and hab.Objetivo == "Enemigo" then
			if punto then
				ok, objetivo, motivo = resolverApuntado(c, hab, punto, pedido)
			else
				ok, objetivo, motivo = resolverObjetivo(c, hab, pedido)
			end
			if ok and not objetivo then
				ok, motivo = false, "Necesitás un enemigo seleccionado."
			end
			if objetivo then
				apunte = objetivo.Raiz.Position
			end
		else
			apunte = apunteBalistico(c, hab, pedido, punto)
			ok = true
		end
		punto = apunte
	elseif hab.ObjetivoLibre or hab.ObjetivoCualquiera then
		-- Van al objetivo SELECCIONADO aunque la mira esté prendida.
		punto = nil
		ok, objetivo, motivo = resolverObjetivo(c, hab, pedido)
	elseif hab.ObjetivoAliadoEstricto or hab.UsaApunte and hab.RevalidarEspecial then
		apunte = punto
		punto = nil
		ok, objetivo, motivo = resolverObjetivo(c, hab, pedido)
	elseif punto then
		ok, objetivo, motivo, centro, lista = resolverApuntado(c, hab, punto, nil)
	else
		ok, objetivo, motivo = resolverObjetivo(c, hab, pedido)
	end
	-- Mecánicas que necesitan la mira sin ser disparos (el gancho): el punto
	-- ya llega finito y acotado por el remote; sin mira, el frente a su alcance.
	if hab.UsaApunte and not hab.RevalidarEspecial and not apunte then
		apunte = punto or (c.Raiz.Position + c.Raiz.CFrame.LookVector * math.max(rangoDe(c, hab), 1))
	end
	if not ok then
		avisar(player, motivo or "No se puede usar ahora.")
		return
	end
	local especial = if hab.Especial then especiales[hab.Especial] else nil
	if especial and especial.Puede then
		local impedimento =
			especial.Puede(c, hab, objetivo, apunte, if hab.SeleccionCaido then jugadorObjetivo else nil)
		if impedimento then
			avisar(player, impedimento)
			return
		end
	end

	-- Casteo instantáneo por un modificador (Claridad, Legado del Archimago):
	-- solo casteos ordinarios; un tiempo fijo (Meditación) no se toca.
	local instantaneo = false
	if hab.TiempoCasteo > 0 and not hab.CasteoFijo then
		for _, m in modificadores do
			local fn = m.Instantaneo
			if fn then
				local okI, si = pcall(fn, c, hab)
				if okI and si == true then
					instantaneo = true
					break
				end
			end
		end
	end
	if hab.TiempoCasteo <= 0 or instantaneo then
		ejecutar(c, hab, indice, objetivo, centro, lista, apunte, if hab.SeleccionCaido then jugadorObjetivo else nil)
		return
	end
	-- Velocidad de casteo (Cántico de Celeridad): acorta el tiempo, con piso.
	-- Un tiempo fijo (canal de la Meditación) no se acelera.
	local tiempoCasteo = if hab.CasteoFijo then hab.TiempoCasteo else math.max(0.1, hab.TiempoCasteo / factorCasteo(c))

	contadorCasteos += 1
	local id = contadorCasteos
	c.Estado = "Casting"
	c.Casteo = {
		Id = id,
		Habilidad = hab,
		Indice = indice,
		Objetivo = objetivo,
		Punto = punto,
		Apunte = if hab.RevalidarEspecial then apunte else nil,
		JugadorObjetivo = if hab.SeleccionCaido then jugadorObjetivo else nil,
		PosInicio = c.Raiz.Position,
		Fin = t + tiempoCasteo,
		GenElemental = genElemental,
	}
	emitir(c.Raiz.Position, "Casteo", c.Modelo, hab.Id, { Duracion = tiempoCasteo, Nombre = hab.Nombre })
	if player then
		NetworkBridge.Server.FireClient("HabilidadEstado", player, {
			Indice = indice,
			CasteoHasta = t + tiempoCasteo,
			Nombre = hab.Nombre,
		})
	end

	task.delay(tiempoCasteo, function()
		local okCasteo, err = pcall(completarCasteo, c, id, hab, player)
		if not okCasteo then
			warn(`[Combate] Error completando casteo: {err}`)
			local casteo = c.Casteo
			if casteo and casteo.Id == id then
				c.Casteo = nil
				c.Estado = "Idle"
			end
		end
	end)
end

local function intentarParry(c: Combatiente)
	actualizarEstado(c)
	if c.Estado ~= "Idle" and c.Estado ~= "Attacking" then
		return
	end
	local t = ahora()
	if t < c.ParryListo then
		return
	end
	-- Sin arma ni escudo no hay parry (Disparo de Desarme).
	if CombatManager.Desarmado(c) then
		avisar(c.Player, "Estás desarmado.")
		return
	end
	c.ParryHasta = t + ClassConfig.VentanaParry
	c.ParryListo = t + ClassConfig.CooldownParry
	emitir(c.Raiz.Position, "Estado", c.Modelo, "Guardia")
	local player = c.Player
	if player then
		NetworkBridge.Server.FireClient("HabilidadEstado", player, { Indice = 0, ListoEn = c.ParryListo })
	end
end

------------------------------------------------------------------------
-- Registro de combatientes
------------------------------------------------------------------------

local function nuevoCombatiente(
	modelo: Model,
	humanoid: Humanoid,
	raiz: BasePart,
	bando: Bando,
	nombre: string,
	nivel: number,
	stats: Stats,
	player: Player?
): Combatiente
	local c: Combatiente = {
		Modelo = modelo,
		Humanoid = humanoid,
		Raiz = raiz,
		Player = player,
		Bando = bando,
		Nombre = nombre,
		Nivel = nivel,
		Stats = stats,
		Mana = stats.ManaMax,
		SoloLoAtaca = nil,
		Estado = "Idle",
		BloqueoHasta = 0,
		AturdidoHasta = 0,
		ParryHasta = 0,
		ParryListo = 0,
		InvisibleHasta = 0,
		InmuneAturdirHasta = 0,
		ReduccionAturdir = 1,
		TransparenciasOriginales = nil,
		Casteo = nil,
		Cooldowns = {},
		Buffs = {},
		Bonos = {},
		Periodicos = {},
		CegadoHasta = 0,
		CriticoGarantizadoHasta = 0,
		InmuneControlHasta = 0,
		AceleracionAtaque = nil,
		SilenciadoInmuneHasta = 0,
		EsSenuelo = false,
		Duenio = nil,
		EsInvocacion = false,
		UltimoCombate = 0,
		MultiplicadorDanio = 1,
		ProvocadoPor = nil,
		ProvocadoHasta = 0,
		Escudo = 0,
		EscudoHasta = 0,
		SilenciadoHasta = 0,
		IgnoraArmaduraHasta = 0,
		ReduccionDanio = 0,
		ReduccionHasta = 0,
		SigiloModo = nil,
		SigiloRompeConDanio = false,
		SigiloAmenazaJefe = nil,
		SigiloIndetectable = false,
		AtaqueDesdeSigilo = false,
		Conexiones = {},
	}
	humanoid.MaxHealth = stats.VidaMax
	humanoid.Health = stats.VidaMax
	modelo:SetAttribute("NombreCombate", nombre)
	modelo:SetAttribute("Nivel", nivel)
	modelo:SetAttribute("Bando", bando)
	combatientes[modelo] = c
	table.insert(
		c.Conexiones,
		humanoid.Died:Connect(function()
			morir(c, nil)
		end)
	)
	table.insert(
		c.Conexiones,
		modelo.Destroying:Connect(function()
			CombatManager.Quitar(modelo)
		end)
	)
	return c
end

function CombatManager.Quitar(modelo: Model)
	local c = combatientes[modelo]
	if not c then
		return
	end
	for _, conexion in c.Conexiones do
		conexion:Disconnect()
	end
	combatientes[modelo] = nil
	ultimaPrevencion[c] = nil
	pausaPrevencion[c] = nil
	silenciosDisipables[c] = nil
	inmoviles[c] = nil
	velocidades[c] = nil
	desarmados[c] = nil
	inmunesEmpuje[c] = nil
	local player = c.Player
	if player and porJugador[player] == c then
		porJugador[player] = nil
	end
end

-- Registra un NPC (enemigo o RaidBlox).
function CombatManager.RegistrarNpc(modelo: Model, nombre: string, nivel: number, stats: Stats): Combatiente?
	local humanoid = modelo:FindFirstChildOfClass("Humanoid")
	local raiz = modelo:FindFirstChild("HumanoidRootPart")
	if not humanoid or not raiz or not raiz:IsA("BasePart") then
		warn(`[Combate] {modelo:GetFullName()} no tiene Humanoid/HumanoidRootPart`)
		return nil
	end
	return nuevoCombatiente(modelo, humanoid, raiz, "Enemigos", nombre, nivel, stats, nil)
end

-- Recalcula las estadísticas de un jugador manteniendo el porcentaje de vida y maná.
function CombatManager.RecalcularJugador(player: Player)
	local c = porJugador[player]
	local datos = DataManager.GetData(player)
	if not c or not datos then
		return
	end
	local fraccionVida = if c.Humanoid.MaxHealth > 0 then c.Humanoid.Health / c.Humanoid.MaxHealth else 1
	local fraccionMana = if c.Stats.ManaMax > 0 then c.Mana / c.Stats.ManaMax else 1
	c.Stats = Estadisticas.DeJugador(datos)
	c.Nivel = datos.Nivel
	-- Vida máxima temporal (Sinfonía Celestial): se conserva el PORCENTAJE de
	-- vida al sumarla o quitarla; nunca mata (piso 1) ni cura de más.
	local factorVida = 1
	for _, m in modificadores do
		local fn = m.VidaMaxima
		if fn then
			factorVida *= numeroMod(fn, 1, 1, 1.5, c)
		end
	end
	-- Vida máxima temporal que conserva la vida ABSOLUTA (Profeta): al subir
	-- no cura, al bajar solo recorta. Sin cambio de ese factor, la regla de
	-- siempre (el porcentaje).
	local factorAbs = 1
	for _, m in modificadores do
		local fn = m.VidaMaximaAbsoluta
		if fn then
			factorAbs = math.max(factorAbs, numeroMod(fn, 1, 1, 1.5, c))
		end
	end
	local vidaAntes = c.Humanoid.Health
	local vidaMax = c.Stats.VidaMax * math.min(factorVida, 1.5) * factorAbs
	c.Humanoid.MaxHealth = vidaMax
	if c.Estado ~= "Dead" then
		if factorAbs ~= (c.FactorVidaAbsolutaAplicado or 1) then
			c.Humanoid.Health = math.clamp(vidaAntes, 1, vidaMax)
		else
			c.Humanoid.Health = math.max(1, vidaMax * fraccionVida)
		end
	end
	c.FactorVidaAbsolutaAplicado = factorAbs
	-- Maná máximo temporal (Avatar del Archimago): si cambió el factor, se
	-- conserva el maná absoluto (no se rellena al subir ni se recupera una
	-- foto al bajar); solo se recorta lo que sobra. Sin cambio de factor,
	-- la regla de siempre (la fracción).
	local factorMana = 1
	for _, m in modificadores do
		local fn = m.ManaMaxima
		if fn then
			factorMana = math.max(factorMana, numeroMod(fn, 1, 1, 2, c))
		end
	end
	local manaAntes = c.Mana
	c.Stats.ManaMax *= factorMana
	if factorMana ~= (c.FactorManaAplicado or 1) then
		c.Mana = math.clamp(manaAntes, 0, c.Stats.ManaMax)
	else
		c.Mana = c.Stats.ManaMax * fraccionMana
	end
	c.FactorManaAplicado = factorMana
	c.Modelo:SetAttribute("Nivel", datos.Nivel)
	player:SetAttribute("Clase", datos.Clase)
	sincronizarMana(c)
end

-- Copia al combatiente las recargas largas que siguen corriendo y se las
-- manda al cliente (después de morir, de entrar o de cambiar de clase).
local function restaurarCooldowns(player: Player, c: Combatiente, conDemora: boolean)
	local datos = DataManager.GetData(player)
	if not datos then
		return
	end
	local largos = cooldownsLargos[player]
	if not largos then
		local guardados: { [string]: number } = datos.CooldownsLargos or {}
		local nuevos: { [string]: number } = table.clone(guardados)
		largos = nuevos
		cooldownsLargos[player] = nuevos
	end
	local t = ahora()
	local def = ClassConfig.Clases[datos.Clase]
	local pendientes: { { Indice: number, ListoEn: number } } = {}
	for id, hasta in largos do
		if hasta <= t then
			largos[id] = nil
			continue
		end
		c.Cooldowns[id] = hasta
		if def then
			for indice, hab in def.Habilidades do
				if hab.Id == id then
					table.insert(pendientes, { Indice = indice, ListoEn = hasta })
				end
			end
		end
	end
	if #pendientes > 0 then
		task.delay(if conDemora then 1 else 0.3, function()
			if player.Parent == Players then
				for _, p in pendientes do
					NetworkBridge.Server.FireClient("HabilidadEstado", player, p)
				end
			end
		end)
	end
end

local function alAparecer(player: Player, personaje: Model)
	local datos = DataManager.WaitForData(player, 70)
	if not datos or player.Character ~= personaje then
		return
	end
	local humanoid = personaje:WaitForChild("Humanoid", 10)
	local raiz = personaje:WaitForChild("HumanoidRootPart", 10)
	if not humanoid or not humanoid:IsA("Humanoid") or not raiz or not raiz:IsA("BasePart") then
		return
	end
	-- La regeneración la maneja el combate (se quita el script "Health" por defecto).
	if player.Character ~= personaje then
		return -- reapareció mientras esperábamos: lo registra el hilo del personaje nuevo
	end
	local salud = personaje:FindFirstChild("Health")
	if salud and salud:IsA("Script") then
		salud:Destroy()
	end
	local anterior = porJugador[player]
	if anterior and anterior.Modelo == personaje then
		-- El otro disparador ya lo registró. Hay dos (`CharacterAdded` y
		-- `PerfilCargado`) y los dos esperan hasta 70 s en `WaitForData`: si el
		-- perfil cargaba durante esa espera, los dos seguían. El segundo hacía
		-- `Quitar` del combatiente recién hecho — desconectando su `Died` y su
		-- `Destroying` — y volvía a crear todo, curando al jugador a tope y
		-- disparando `JugadorListo` dos veces por una sola aparición.
		return
	end
	if anterior then
		CombatManager.Quitar(anterior.Modelo)
	end
	local c = nuevoCombatiente(
		personaje,
		humanoid,
		raiz,
		"Jugadores",
		player.DisplayName,
		datos.Nivel,
		Estadisticas.DeJugador(datos),
		player
	)
	porJugador[player] = c
	player:SetAttribute("Clase", datos.Clase)
	sincronizarMana(c)
	restaurarCooldowns(player, c, true)
	CombatManager.JugadorListo:Fire(player, c)
end

-- API para otros sistemas.
function CombatManager.Ahora(): number
	return ahora()
end

-- Rango del combatiente para las reglas de jefes ("Comun", "Elite", "Jefe",
-- "RaidBoss"; un jugador es siempre "Comun").
function CombatManager.Jerarquia(c: Combatiente): string
	return jerarquiaDe(c)
end

-- Radio real de una habilidad de área para `c` (con talentos).
function CombatManager.RadioDe(c: Combatiente, hab: Habilidad): number
	return (hab.Radio or 0) * mods(c, hab.Id).Radio
end

-- Alcance real de una habilidad para `c` (con talentos y bonos de clase).
function CombatManager.AlcanceDe(c: Combatiente, hab: Habilidad): number
	return rangoDe(c, hab)
end

-- Una clase estira el alcance de ciertas habilidades (y solo esas): el
-- modificador recibe la habilidad y decide. Lo usan la validación de
-- objetivo, el modo apuntado y el alcance de los proyectiles.
function CombatManager.RegistrarModificadorAlcance(fn: ModificadorAlcance)
	table.insert(modificadoresAlcance, fn)
end

-- Qué pasaría si se le aplica un control de tipo `tipo` ("Ralentizar",
-- "Silenciar", "Desarmar"…) ahora, sin aplicarlo: "Invalido" (muerto o sin
-- modelo), "Fase" (protección `Invulnerable` del encuentro), "Inmune"
-- (inmunidad a control o del rango, como un jefe al desarme) o "Aplicable".
-- Las mismas condiciones que usan aplicarEfecto, Silenciar y Desarmar. Lo usa
-- el Bardo para no anotar un debuff que no entró (hito K.2).
function CombatManager.ResultadoControl(c: Combatiente, tipo: string): string
	if not vivo(c) or not c.Modelo.Parent then
		return "Invalido"
	end
	if c.Modelo:GetAttribute("Invulnerable") == true then
		return "Fase"
	end
	if inmuneControl(c) or EfectosCombate.InmunePorRango(jerarquiaDe(c), tipo) then
		return "Inmune"
	end
	return "Aplicable"
end

-- Factor del empuje que recibe (0..1): la resistencia al empuje de los
-- modificadores (Sinfonía del Guardián de Hierro, −20 %). Lo consulta el único
-- empuje del motor (`Empujar`, hoy solo a NPC). Los desplazamientos forzados
-- del Arquero y del Summoner (retroceso, Dominio, Singularidad) NO lo usan:
-- son de clases congeladas (docs/bardo-bufon.md §7). Nunca para teletransportes,
-- monturas, portales, desplazamientos propios ni movimientos administrativos.
function CombatManager.FactorEmpuje(c: Combatiente): number
	local f = 1
	for _, m in modificadores do
		local fn = m.Empuje
		if fn then
			f *= numeroMod(fn, 1, 0, 1, c)
		end
	end
	return f
end

-- ¿Se puede mover a este combatiente con un desplazamiento forzado
-- (retroceso)? No a los jefes (misma regla que Empujar), ni a los anclados,
-- invulnerables o inmunes a control.
function CombatManager.Desplazable(c: Combatiente): boolean
	return vivo(c)
		and not EfectosCombate.InmunePorRango(jerarquiaDe(c), "Empujar")
		and not c.Raiz.Anchored
		and not inmuneControl(c)
		and c.Modelo:GetAttribute("Invulnerable") ~= true
		and (inmunesEmpuje[c] or 0) <= ahora()
end

-- Desarme: por `duracion` s no usa acciones de arma o escudo. Los jefes no
-- se desarman; los inmunes a control tampoco. No toca el equipo: es un
-- estado que vence solo.
function CombatManager.Desarmar(c: Combatiente, duracion: number)
	if not vivo(c) or EfectosCombate.InmunePorRango(jerarquiaDe(c), "Desarmar") then
		emitir(c.Raiz.Position, "Estado", c.Modelo, "Inmune")
		return
	end
	if inmuneControl(c) then
		emitir(c.Raiz.Position, "Estado", c.Modelo, "Inmune")
		return
	end
	desarmados[c] = math.max(desarmados[c] or 0, ahora() + math.max(0, duracion))
	emitir(c.Raiz.Position, "Estado", c.Modelo, "Desarmado")
	publicarEfectos(c)
end

function CombatManager.Desarmado(c: Combatiente): boolean
	local hasta = desarmados[c]
	if hasta and hasta <= ahora() then
		desarmados[c] = nil
		return false
	end
	return hasta ~= nil
end

-- Inmunidad al empuje (Concentración Zen): ni el retroceso validado ni el
-- `Empujar` físico lo mueven. Duración 0 la termina.
function CombatManager.InmuneEmpuje(c: Combatiente, duracion: number)
	if duracion <= 0 then
		inmunesEmpuje[c] = nil
	else
		inmunesEmpuje[c] = ahora() + duracion
	end
end

-- Registra un campo que rechaza golpes cuerpo a cuerpo (Dominio).
function CombatManager.RegistrarRechazoCuerpoACuerpo(fn: RechazoCuerpoACuerpo)
	table.insert(rechazosCuerpoACuerpo, fn)
end

-- Barrera temporal (Muro de Estacas): frena la línea de visión de las
-- habilidades a distancia (como cualquier obstáculo) y el golpe cuerpo a
-- cuerpo de los NPC a través de ella. Sale sola al destruirse la pieza.
function CombatManager.RegistrarBarrera(parte: BasePart)
	CombatManager.RegistrarObstaculo(parte)
	table.insert(barreras, parte)
	parte.Destroying:Connect(function()
		local i = table.find(barreras, parte)
		if i then
			table.remove(barreras, i)
		end
	end)
end

local paramsBarrera = RaycastParams.new()
paramsBarrera.FilterType = Enum.RaycastFilterType.Include

local function hayBarrera(desde: Vector3, hasta: Vector3): boolean
	if #barreras == 0 then
		return false
	end
	paramsBarrera.FilterDescendantsInstances = barreras
	return Workspace:Raycast(desde, hasta - desde, paramsBarrera) ~= nil
end

function CombatManager.EnemigosEnRadio(c: Combatiente, centro: Vector3, radio: number): { Combatiente }
	return enemigosEnRadio(c, centro, radio)
end

function CombatManager.AliadosEnRadio(c: Combatiente, centro: Vector3, radio: number): { Combatiente }
	return aliadosEnRadio(c, centro, radio)
end

-- Pone en cero las recargas de las habilidades que cumplan `filtro`.
-- Índice y definición de una habilidad de la clase del jugador, por id.
local function habilidadPorId(player: Player, id: string): (number?, Habilidad?)
	local datos = DataManager.GetData(player)
	local def = datos and ClassConfig.Clases[datos.Clase]
	if not def then
		return nil, nil
	end
	for i, h in def.Habilidades do
		if h.Id == id then
			return i, h
		end
	end
	return nil, nil
end

-- Lanza una habilidad por su id, por el MISMO camino que la barra: clase,
-- arma, recarga, maná, silencio, aturdimiento y su `Puede`.
-- La usan las interacciones contextuales (forzar una cerradura desde su
-- prompt): no hay una ruta paralela que se saltee nada.
function CombatManager.IntentarPorId(player: Player, id: string)
	local c = porJugador[player]
	local indice = habilidadPorId(player, id)
	if not c or not indice then
		avisar(player, "Tu clase no tiene esa habilidad.")
		return
	end
	intentarHabilidad(c, indice, nil, nil)
end

-- Cobra una habilidad de cobro diferido (UNLOCK) cuando su efecto se confirma:
-- maná y recarga, con los mismos talentos y consumibles que el cobro normal.
-- Devuelve false si ya no alcanza el maná o la habilidad sigue en recarga (y
-- entonces no se debe confirmar nada).
function CombatManager.UsaMana(c: Combatiente): boolean
	local recurso = nombreRecurso(c)
	return c.Player ~= nil and (recurso == "maná" or recurso == "mana")
end

function CombatManager.RestaurarMana(c: Combatiente, cantidad: number): number
	if not vivo(c) or not CombatManager.UsaMana(c) or not (cantidad > 0 and cantidad < math.huge) then
		return 0
	end
	local real = math.min(cantidad, math.max(0, c.Stats.ManaMax - c.Mana))
	c.Mana += real
	sincronizarMana(c)
	return real
end

-- Devuelve lo que realmente cabe y se puede ceder después de prever el costo de activación.
function CombatManager.ManaTransferible(c: Combatiente, o: Combatiente, limite: number, antesDe: Habilidad?): number
	if
		c == o
		or not CombatManager.PuedeAsistir(c, o)
		or not CombatManager.UsaMana(c)
		or not CombatManager.UsaMana(o)
	then
		return 0
	end
	local costo = if antesDe then costoDe(c, antesDe) else 0
	return math.max(0, math.min(limite, c.Mana - costo, o.Stats.ManaMax - o.Mana))
end

-- Escrituras de ambos saldos antes de publicar. Esta sección no cede el hilo.
function CombatManager.TransferirMana(c: Combatiente, o: Combatiente, limite: number): number
	local real = CombatManager.ManaTransferible(c, o, limite)
	if real > 0 then
		c.Mana -= real
		o.Mana += real
		sincronizarMana(c)
		sincronizarMana(o)
	end
	return real
end

-- ¿Es inmune a los controles ahora (Bendición del Nexo, inmunidad tras un
-- aturdimiento)? Para quien necesita saber si un control entró.
function CombatManager.InmuneAControl(c: Combatiente): boolean
	return inmuneControl(c)
end

-- ¿Tiene maná de verdad? Un jugador cuya clase gasta maná, o una
-- invocación de un jugador con maná máximo (las del Summoner). Nunca un NPC
-- salvaje, un comerciante ni un jefe sin invocador.
function CombatManager.TieneMana(c: Combatiente): boolean
	if not vivo(c) or not (c.Stats.ManaMax > 0) then
		return false
	end
	if c.EsInvocacion then
		return jugadorDe(c) ~= nil
	end
	return CombatManager.UsaMana(c)
end

-- Fija el maná exacto (el Arcanista lo calcula en centésimas). Acota a
-- [0, ManaMax], rechaza lo no finito y publica. No cede el hilo: dos
-- escrituras seguidas (emisor y receptor) son atómicas para el servidor.
function CombatManager.FijarManaExacto(c: Combatiente, valor: number): boolean
	if not (valor == valor and valor > -math.huge and valor < math.huge) then
		return false
	end
	c.Mana = math.clamp(valor, 0, c.Stats.ManaMax)
	sincronizarMana(c)
	return true
end

-- Destruye maná de `c` (Drenaje de Reserva): no va a ningún lado. Devuelve
-- lo quitado de verdad.
function CombatManager.DestruirMana(c: Combatiente, cantidad: number): number
	if not CombatManager.TieneMana(c) or not (cantidad > 0 and cantidad < math.huge) then
		return 0
	end
	local real = math.min(cantidad, math.max(0, c.Mana))
	c.Mana -= real
	sincronizarMana(c)
	return real
end

-- Interrumpe un HECHIZO con tiempo de lanzamiento en curso (Arcanista).
-- Solo casteos: un canal, un instantáneo o un ataque básico no están en
-- «Casting». Si corta: el hechizo cortado queda en su recarga COMPLETA
-- normal (como si hubiera salido; sin costo) y el objetivo no puede empezar
-- otro hechizo con casteo por `bloqueo` s. Devuelve "Interrumpido",
-- "NoCasteaba", "Resistido" o "Inmune".
function CombatManager.InterrumpirHechizo(
	objetivo: Combatiente,
	fuente: Combatiente,
	bloqueo: number,
	ignorarResistencia: boolean?
): string
	local casteo = objetivo.Casteo
	if objetivo.Estado ~= "Casting" or not casteo then
		return "NoCasteaba"
	end
	if inmuneControl(objetivo) then
		emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Inmune")
		return "Inmune"
	end
	if not ignorarResistencia then
		local resistencia = 0
		for _, m in modificadores do
			if m.ResisteInterrupcion then
				resistencia = math.max(resistencia, numeroMod(m.ResisteInterrupcion, 0, 0, 0.35, objetivo))
			end
		end
		if resistencia > 0 and math.random() < resistencia then
			emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Resistido")
			return "Resistido"
		end
	end
	local hab = casteo.Habilidad
	local t = ahora()
	objetivo.Casteo = nil
	objetivo.Estado = "Idle"
	objetivo.BloqueoCasteoHasta = t + math.max(0, bloqueo)
	marcarCombate(objetivo)
	marcarCombate(fuente)
	-- Recarga completa normal del hechizo cortado (sin cobrar maná).
	local titular = titularRecarga(objetivo)
	local duenio = jugadorDe(objetivo)
	local m = mods(objetivo, hab.Id)
	local recarga =
		EfectosCombate.Recarga(hab.Cooldown, m.Recarga, if duenio then prisaDe(duenio) else 0, hab.RecargaExacta)
	titular.Cooldowns[hab.Id] = math.max(titular.Cooldowns[hab.Id] or 0, t + recarga)
	if duenio and hab.Cooldown >= ClassConfig.CooldownLargo then
		local largos = cooldownsLargos[duenio] or {}
		cooldownsLargos[duenio] = largos
		largos[hab.Id] = titular.Cooldowns[hab.Id]
		DataManager.SetCooldownLargo(duenio, hab.Id, titular.Cooldowns[hab.Id])
	end
	emitir(objetivo.Raiz.Position, "CasteoFin", objetivo.Modelo, nil)
	emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Interrumpido")
	if duenio then
		NetworkBridge.Server.FireClient("HabilidadEstado", duenio, { Cancelado = true })
		local indice = casteo.Indice
		NetworkBridge.Server.FireClient("HabilidadEstado", duenio, {
			Indice = indice,
			ListoEn = titular.Cooldowns[hab.Id],
		})
		avisar(duenio, "Te cortaron el hechizo.")
	end
	return "Interrumpido"
end

function CombatManager.PoderEfectivo(c: Combatiente): number
	return statEfectivo(c, "Poder")
end

function CombatManager.PrevencionReciente(c: Combatiente, ventana: number): boolean
	return (ultimaPrevencion[c] or -math.huge) + ventana > ahora()
end

function CombatManager.PausarPrevencion(c: Combatiente, segundos: number)
	pausaPrevencion[c] = math.max(pausaPrevencion[c] or 0, ahora() + segundos)
end

function CombatManager.CobrarDiferido(c: Combatiente, id: string): boolean
	local player = c.Player
	if not player or not vivo(c) then
		return false
	end
	local indice, hab = habilidadPorId(player, id)
	if not indice or not hab or not hab.CobroDiferido then
		return false
	end
	local t = ahora()
	if t < (c.Cooldowns[hab.Id] or 0) or not EfectosCombate.PuedePagar(c.Mana, costoDe(c, hab)) then
		return false
	end
	cobrar(c, hab, t)
	NetworkBridge.Server.FireClient("HabilidadEstado", player, {
		Indice = indice,
		ListoEn = c.Cooldowns[hab.Id],
		GcdHasta = c.BloqueoHasta,
	})
	return true
end

-- Cobro de una operación compuesta de habilidades del PROPIO catálogo (la
-- construcción rápida del Geómetra: N Puntos de Anclaje y N Conexiones de
-- Vértices de una vez). Todo o nada, sin ceder el hilo: el jugador tiene que
-- poder actuar (vivo, en reposo, sin GCD, sin silencio ni control), ninguna
-- de las habilidades puede estar en recarga y el maná tiene que alcanzar para
-- la SUMA de los costos efectivos (los mismos talentos y modificadores que un
-- uso suelto). Recién entonces cobra cada uso como si se hubiera lanzado
-- (maná, recarga, libro de cobros) y pone el bloqueo global. Nunca cobra
-- menos que la suma: no hay descuento por ir junto. Devuelve si cobró y,
-- si no, el motivo para el jugador.
function CombatManager.CobrarCompuesto(c: Combatiente, partes: { { Id: string, Veces: number } }): (boolean, string?)
	local player = c.Player
	if not player or not vivo(c) then
		return false, "No podés ahora."
	end
	actualizarEstado(c)
	if c.Estado == "Stunned" then
		return false, "Estás aturdido."
	elseif c.Estado ~= "Idle" then
		return false, "Esperá a terminar lo que estás haciendo."
	end
	local t = ahora()
	if t < c.SilenciadoHasta then
		return false, "Estás silenciado."
	end
	local total = 0
	local habs: { { Hab: Habilidad, Indice: number, Veces: number } } = {}
	for _, parte in partes do
		local veces = math.floor(parte.Veces)
		if veces < 1 or veces > 12 then
			return false, "Operación inválida."
		end
		local indice, hab = habilidadPorId(player, parte.Id)
		if not indice or not hab then
			return false, "Tu clase no tiene esa habilidad."
		end
		if t < (c.Cooldowns[hab.Id] or 0) then
			return false, `{hab.Nombre} está en recarga.`
		end
		total += costoDe(c, hab) * veces
		table.insert(habs, { Hab = hab, Indice = indice, Veces = veces })
	end
	if not EfectosCombate.PuedePagar(c.Mana, total) then
		return false, `No tenés {nombreRecurso(c)} suficiente ({math.ceil(total)}).`
	end
	for _, x in habs do
		for _ = 1, x.Veces do
			cobrar(c, x.Hab, t)
		end
	end
	c.BloqueoHasta = t + ClassConfig.GCD
	for _, x in habs do
		NetworkBridge.Server.FireClient("HabilidadEstado", player, {
			Indice = x.Indice,
			ListoEn = c.Cooldowns[x.Hab.Id],
			GcdHasta = c.BloqueoHasta,
		})
	end
	return true, nil
end

-- Daño del entorno (una trampa de mazmorra): sin atacante, no se puede hacer
-- parry, cuenta la defensa como cualquier golpe.
function CombatManager.DanioEntorno(objetivo: Combatiente, cantidad: number, escuela: "Fisico" | "Magico"): number
	if not vivo(objetivo) then
		return 0
	end
	marcarCombate(objetivo)
	return aplicarDanio(nil, objetivo, cantidad, escuela, false, false)
end

------------------------------------------------------------------------
-- Hito 5: extensiones del motor para el Asesino (sirven a cualquier clase)
------------------------------------------------------------------------

-- Rango por metadatos (atributo `Rango` del modelo; ver EfectosCombate.RangoDe).
function CombatManager.Rango(c: Combatiente): EfectosCombate.Rango
	return jerarquiaDe(c)
end

-- Jefe de mazmorra o Raid Boss. Es la única fuente de verdad de «es jefe»
-- para inmunidades, resistencias, amenaza y detección.
-- ¿El golpe que se está resolviendo es un reflejo o un tick? Solo tiene
-- sentido dentro de un modificador de daño (Infligido / Recibido).
function CombatManager.ImpactoEnCurso(): { Periodico: boolean?, Reflejo: boolean? }?
	return etiquetaEnCurso
end

function CombatManager.EsJefe(c: Combatiente): boolean
	return esJefe(c)
end

-- Registra quien previene una muerte. Ver aplicarDanio: corre ANTES de que
-- la vida llegue a 0, en el mismo paso; la función no debe ceder el hilo.
function CombatManager.RegistrarPrevencionMuerte(fn: PrevencionMuerte)
	table.insert(prevencionesMuerte, fn)
end

-- Estados por tiempo. Duración 0 los termina en el acto (cambio de clase).
function CombatManager.OtorgarEstado(c: Combatiente, estado: "CriticoGarantizado" | "InmuneControl", duracion: number)
	local hasta = ahora() + math.max(0, duracion)
	if estado == "CriticoGarantizado" then
		c.CriticoGarantizadoHasta = hasta
	else
		c.InmuneControlHasta = hasta
	end
	publicarEfectos(c)
end

-- Velocidad de casteo: +`porcentaje` % por `duracion` s (Cántico de
-- Celeridad). La misma fuente renueva; fuentes distintas: vale la mayor.
function CombatManager.AcelerarCasteo(c: Combatiente, fuente: string, porcentaje: number, duracion: number)
	local lista = velocidadesCasteo[c] or {}
	velocidadesCasteo[c] = lista
	lista[fuente] = { Factor = 1 + math.clamp(porcentaje, 0, 100) / 100, Hasta = ahora() + math.max(0, duracion) }
end

-- Lentitud de ataque: −`porcentaje` % de velocidad por `duracion` s
-- (Miasma Ralentizador). Alarga la cadencia de los NPC y la recarga de los
-- ataques de los jugadores. La misma fuente renueva; vale la peor.
-- Torpeza (Chamán): la próxima recarga corta de `c` que empiece antes de
-- `duracion` se multiplica por `factor` (1..2), una sola vez. Se renueva, no
-- se acumula: vale el mayor factor vigente.
function CombatManager.PenalizarProximaRecarga(c: Combatiente, factor: number, duracion: number)
	if not vivo(c) or not (factor == factor and duracion == duracion) then
		return
	end
	local t = ahora()
	local previa = penalizacionesRecarga[c]
	local f = math.clamp(factor, 1, 2)
	if previa and previa.Hasta > t then
		f = math.max(f, previa.Factor)
	end
	penalizacionesRecarga[c] = { Factor = f, Hasta = t + math.clamp(duracion, 0, 60) }
end

-- La consume (devuelve 1 si no hay ninguna vigente).
function CombatManager.ConsumirPenalizacionRecarga(c: Combatiente): number
	local p = penalizacionesRecarga[c]
	if not p then
		return 1
	end
	penalizacionesRecarga[c] = nil
	return if p.Hasta > ahora() then p.Factor else 1
end

-- ¿Tiene una penalización de recarga pendiente? (para mostrarla)
function CombatManager.PenalizacionRecargaHasta(c: Combatiente): number
	local p = penalizacionesRecarga[c]
	return if p then p.Hasta else 0
end

function CombatManager.RalentizarAtaques(c: Combatiente, fuente: string, porcentaje: number, duracion: number)
	if not vivo(c) or inmuneControl(c) then
		return
	end
	local lista = lentitudesAtaque[c] or {}
	lentitudesAtaque[c] = lista
	local p = math.clamp(porcentaje, 0, 90)
	lista[fuente] = { Factor = 1 / (1 - p / 100), Hasta = ahora() + math.max(0, duracion) }
	publicarEfectos(c)
end

-- Por cuánto se multiplica el tiempo entre ataques de `c` ahora (≥ 1).
function CombatManager.FactorCadencia(c: Combatiente): number
	local lista = lentitudesAtaque[c]
	if not lista then
		return 1
	end
	local t = ahora()
	local peor = 1
	for fuente, l in lista do
		if l.Hasta <= t then
			lista[fuente] = nil
		elseif l.Factor > peor then
			peor = l.Factor
		end
	end
	return peor
end

-- Copia a `hacia` los debilitamientos transferibles de `desde` (auras
-- negativas y daños en el tiempo vigentes), con lo que les queda de
-- duración (las auras, con la fuente marcada por `prefijo`). Lo que ya es una copia no se copia: sin
-- cadena (Plaga de Corrupción). Devuelve cuántos copió.
--
-- `factorJefes`: a un jefe le llega esa fracción de cada aura (el Dominio
-- copiado de un común a un jefe no esquiva su regla). Un daño en el tiempo
-- copiado sigue siendo de quien lo puso (no se roban aportes) y no se
-- duplica: si `hacia` ya tiene una copia de ese mismo periódico, no se
-- agrega otra.
function CombatManager.CopiarDebuffs(
	desde: Combatiente,
	hacia: Combatiente,
	prefijo: string,
	factorJefes: number
): number
	if not vivo(hacia) or desde == hacia then
		return 0
	end
	local t = ahora()
	local n = 0
	local escala = if esJefe(hacia) then math.clamp(factorJefes, 0, 1) else 1
	for _, b in desde.Buffs do
		if b.Porcentaje < 0 and b.Hasta > t and string.sub(b.Fuente, 1, #prefijo) ~= prefijo then
			local id = `{prefijo}{b.Fuente}`
			for i = #hacia.Buffs, 1, -1 do
				if hacia.Buffs[i].Fuente == id and hacia.Buffs[i].Stat == b.Stat then
					table.remove(hacia.Buffs, i)
				end
			end
			table.insert(
				hacia.Buffs,
				{ Fuente = id, Stat = b.Stat, Porcentaje = b.Porcentaje * escala, Hasta = b.Hasta }
			)
			n += 1
		end
	end
	for _, p in desde.Periodicos do
		if p.Tipo == "Danio" and p.Hasta > t and not p.Copia then
			local repetida = false
			for _, q in hacia.Periodicos do
				if q.Copia and q.Fuente == p.Fuente and q.Veneno == p.Veneno and q.Hasta > t then
					repetida = true
					break
				end
			end
			if not repetida then
				local copia = table.clone(p)
				copia.Copia = true
				copia.Siguiente = t + p.Intervalo
				table.insert(hacia.Periodicos, copia)
				n += 1
			end
		end
	end
	if n > 0 then
		marcarCombate(hacia)
		publicarEfectos(hacia)
	end
	return n
end

-- Acelera los ataques (Cat I con daño): recarga y bloqueo global por
-- `factor`, con el piso ClassConfig.GCDMinimo. Duración 0 lo termina.
function CombatManager.AcelerarAtaques(c: Combatiente, factor: number, duracion: number)
	if duracion <= 0 then
		c.AceleracionAtaque = nil
	else
		c.AceleracionAtaque = { Factor = math.clamp(factor, 0.1, 1), Hasta = ahora() + duracion }
	end
	publicarEfectos(c)
end

-- Cura sin pasar la vida máxima. Devuelve cuánto curó de verdad.
function CombatManager.Curar(
	fuente: Combatiente,
	objetivo: Combatiente,
	cantidad: number,
	critico: boolean?,
	tope: number?
): number
	if not vivo(objetivo) or cantidad < 1 then
		return 0
	end
	local antes = objetivo.Humanoid.Health
	curar(fuente, objetivo, cantidad, critico == true, tope)
	return objetivo.Humanoid.Health - antes
end

-- Daño ya calculado (Eclipse, Festín): pasa por escudos, reducciones,
-- invulnerabilidad de encuentros y prevención de muerte, pero no por la
-- fórmula de ataque y defensa ni por el parry. Devuelve el daño real.
function CombatManager.DanioDirecto(
	fuente: Combatiente,
	objetivo: Combatiente,
	cantidad: number,
	escuela: Escuela,
	critico: boolean,
	opciones: { Reflejo: boolean? }?
): number
	if not vivo(objetivo) or not vivo(fuente) or cantidad <= 0 then
		return 0
	end
	-- Un reflejo queda marcado en su impacto: nadie lo vuelve a reflejar.
	if opciones and opciones.Reflejo then
		etiquetaImpacto = { Reflejo = true }
	end
	return aplicarDanio(fuente, objetivo, cantidad, escuela, critico, false)
end

-- Un proyectil de `c` tocó a `objetivo` (ProyectilesManager): aplica los
-- efectos de la habilidad como un golpe directo, por la misma tubería que
-- cualquier habilidad (fórmula, crítico, esquiva, escudos, invulnerabilidad,
-- prevención de muerte, modificadores de clase). Revalida en el momento del
-- impacto, no del disparo: que siga vivo, que se le pueda pegar, que se lo
-- vea y que esté en la misma instancia. `multiplicador` es la caída por
-- distancia (estado del módulo, por eso esto no cede el hilo: aplicarEfecto
-- no espera y las señales del motor corren sus manejadores en task.spawn).
-- Devuelve si aplicó algo.
function CombatManager.ImpactoBalistico(
	c: Combatiente,
	hab: Habilidad,
	objetivo: Combatiente,
	multiplicador: number,
	potencia: { Critico: boolean, IgnorarArmadura: boolean }?
): boolean
	if not CombatManager.PuedeImpactar(c, objetivo) then
		return false
	end
	local pc, po = jugadorDe(c), jugadorDe(objetivo)
	if pc and po and pc ~= po then
		BandoManager.AlAtacar(pc, po)
	end
	marcarCombate(c)
	local m = if multiplicador == multiplicador then math.clamp(multiplicador, 0, 1) else 0
	multiplicadorImpacto = m
	potenciaImpacto = potencia
	local ok, err = pcall(function(): nil
		for _, efecto in hab.Efectos do
			if vivo(objetivo) then
				aplicarEfecto(c, objetivo, efecto, hab.Id, hab, true)
			end
		end
		return nil
	end)
	multiplicadorImpacto = 1
	potenciaImpacto = nil
	if not ok then
		warn(`[Combate] Error en el impacto de {hab.Id}: {err}`)
	end
	return ok
end

-- ¿Un proyectil o una explosión de `c` le puede pegar a `objetivo` ahora?
-- Vivo, atacable por las reglas de bando/PvP, visible y en la misma instancia.
function CombatManager.PuedeImpactar(c: Combatiente, objetivo: Combatiente): boolean
	return vivo(c)
		and vivo(objetivo)
		and objetivo ~= c
		and puedeAtacar(c, objetivo)
		and not CombatManager.EsInvisible(objetivo)
		and CombatManager.MismaInstancia(c, objetivo)
end

-- Saca los bonos (crítico, esquiva) que puso una fuente (Ojo de Halcón al
-- cambiar de clase). Devuelve cuántos sacó.
function CombatManager.QuitarBonos(c: Combatiente, fuente: string): number
	local n = 0
	for i = #c.Bonos, 1, -1 do
		if c.Bonos[i].Fuente == fuente then
			table.remove(c.Bonos, i)
			n += 1
		end
	end
	if n > 0 then
		publicarEfectos(c)
	end
	return n
end

-- Número del último cobro de `id` hecho por `c` (para atar un reembolso
-- posterior a esa ejecución concreta; la Danza de la Muerte lo guarda).
function CombatManager.UltimoCobro(c: Combatiente, id: string): number?
	local libro = cobrados[c]
	return if libro then LibroCobros.Ultimo(libro, id) else nil
end

-- Devuelve el maná y la recarga cobrados por `hab` cuando la mecánica no
-- llegó a ocurrir después de cobrar (p. ej. el proyectil no se pudo crear).
-- Hito L.11 (contrato): se devuelve EXACTAMENTE lo cobrado en una ejecución
-- (la pedida por `seq` o la más vieja vigente), una sola vez, y solo si el
-- pagador sigue en la misma clase y generación, vivo y conectado. Sin cobro
-- anotado no se devuelve nada (antes se recalculaba un costo hipotético).
-- Nunca se acredita en el recurso de otra clase. La recarga (y la larga
-- persistida) solo se borra si sigue siendo la que puso esa ejecución.
-- Devuelve si devolvió algo.
-- Generación de clase de un jugador (sube con cada cambio de clase): un
-- efecto en vuelo la guarda y se corta si cambió.
function CombatManager.GeneracionClase(player: Player): number
	return generacionClase[player] or 0
end

function CombatManager.Reembolsar(c: Combatiente, hab: Habilidad, seq: number?): boolean
	local libro = cobrados[c]
	local cobro = if libro then LibroCobros.Tomar(libro, hab.Id, seq, ahora()) else nil
	local player = jugadorDe(c)
	local datos = if player then DataManager.GetData(player) else nil
	local decision = LibroCobros.Decidir(
		cobro,
		if datos then datos.Clase else nil,
		if player then generacionClase[player] or 0 else 0,
		vivo(c),
		player == nil or player.Parent ~= nil
	)
	if decision ~= "Reembolsar" or not cobro then
		return false
	end
	c.Mana = math.min(c.Stats.ManaMax, c.Mana + cobro.Costo)
	sincronizarMana(c)
	local titular = titularRecarga(c)
	if LibroCobros.EsSuRecarga(cobro, titular.Cooldowns[hab.Id]) then
		titular.Cooldowns[hab.Id] = nil
	end
	if player then
		local largos = cooldownsLargos[player]
		if largos and LibroCobros.EsSuRecarga(cobro, largos[hab.Id]) then
			largos[hab.Id] = nil
			DataManager.SetCooldownLargo(player, hab.Id, nil)
		end
	end
	return true
end

-- Registra un gancho que corre ANTES de que cambie la clase de un jugador,
-- en el mismo hilo y sin pausas (cortar canales sin reembolso, etc.). Lo
-- usan los managers de clase; CombatManager no depende de ellos.
function CombatManager.RegistrarCambioClase(fn: (Player, Combatiente?) -> ())
	table.insert(antesDeCambiarClase, fn)
end

-- Cierra todo lo de la clase anterior antes de cambiarla: sube la
-- generación (ningún cobro de antes se devuelve), olvida los cobros
-- pendientes, corta el casteo en curso y corre los ganchos de las clases.
-- No cede el hilo: quien llama cambia la clase enseguida.
local function cerrarClaseAnterior(player: Player)
	generacionClase[player] = (generacionClase[player] or 0) + 1
	local c = porJugador[player]
	if c then
		local libro = cobrados[c]
		if libro then
			LibroCobros.Vaciar(libro)
		end
		if c.Casteo then
			cancelarCasteo(c, "Cambiaste de clase: se cortó el casteo.")
		end
	end
	for _, fn in antesDeCambiarClase do
		local ok, err = pcall(function()
			fn(player, c)
		end)
		if not ok then
			warn(`[Combate] Gancho de cambio de clase: {err}`)
		end
	end
end

-- Saca los venenos con nombre de un objetivo que cumplan `filtro(fuente)` y
-- devuelve lo que les faltaba hacer. Se sacan y se cuentan en el mismo paso:
-- quien detone después no encuentra nada (sin detonaciones dobles).
function CombatManager.ConsumirVenenos(
	objetivo: Combatiente,
	filtro: (Combatiente) -> boolean,
	nombre: string?
): { { Restante: number, Escuela: Escuela, Veneno: string, Dosis: number } }
	local salida = EfectosCombate.ExtraerVenenos(objetivo.Periodicos, filtro, ahora(), nombre) :: any
	if #salida > 0 then
		publicarEfectos(objetivo)
	end
	return salida
end

-- Una invocación de Summoner (docs/summoner.md §4). API propia, distinta
-- de RegistrarNpc (no es un monstruo: no da botín ni entra en EnemyManager
-- como enemigo) y de RegistrarSenuelo (sí ataca y lanza habilidades).
--   · bando del dueño; `Duenio` = el combatiente del jugador;
--   · `EsInvocacion`: su PvP, sus talentos, sus recompensas y su recarga son
--     del dueño (jugadorDe, titularRecarga);
--   · la amenaza de los monstruos queda sobre ELLA (protege al Summoner).
-- `stats` las calcula quien llama a partir del perfil del arquetipo; acá no
-- se lee nada del cliente.
function CombatManager.RegistrarInvocacion(
	duenio: Combatiente,
	modelo: Model,
	nombre: string,
	stats: Stats
): Combatiente?
	if not duenio.Player or duenio.EsInvocacion or duenio.EsSenuelo then
		return nil -- solo un jugador invoca; una invocación no invoca
	end
	local humanoid = modelo:FindFirstChildOfClass("Humanoid")
	local raiz = modelo:FindFirstChild("HumanoidRootPart")
	if not humanoid or not raiz or not raiz:IsA("BasePart") then
		return nil
	end
	local c = nuevoCombatiente(modelo, humanoid, raiz, duenio.Bando, nombre, duenio.Nivel, stats, nil)
	c.EsInvocacion = true
	c.Duenio = duenio
	modelo:SetAttribute("EsInvocacion", true)
	modelo:SetAttribute("DuenioId", (duenio.Player :: Player).UserId)
	return c
end

-- Saca una invocación sin que nadie cobre nada por ella: los monstruos la
-- olvidan (Murio sin asesino) y dejan de estar provocados por ella; el
-- modelo se destruye. Idempotente.
function CombatManager.QuitarInvocacion(c: Combatiente)
	if not c.EsInvocacion then
		return
	end
	for _, o in combatientes do
		if o.ProvocadoPor == c then
			o.ProvocadoPor = nil
			o.ProvocadoHasta = 0
		end
	end
	if c.Estado ~= "Dead" then
		c.Estado = "Dead"
		CombatManager.Murio:Fire(c, nil)
	end
	CombatManager.Quitar(c.Modelo)
	if c.Modelo.Parent then
		c.Modelo:Destroy()
	end
end

-- Un golpe de `c` sobre `o` que resuelve una mecánica propia (sin pasar por
-- `ejecutar`): si los dos responden a jugadores distintos, aplica la regla
-- del Neutral (toma el bando contrario al de su víctima). La usan el ataque
-- básico y las mecánicas de las invocaciones.
function CombatManager.AgresionPvP(c: Combatiente, o: Combatiente)
	local pc, po = jugadorDe(c), jugadorDe(o)
	if pc and po and pc ~= po then
		BandoManager.AlAtacar(pc, po)
	end
end

-- ¿Puede `c` pegarle a `o` ahora? Vivo, atacable (bando, PvP por el dueño,
-- condición propia del objetivo), visible y en la misma instancia. Lo usa la
-- IA de las invocaciones para elegir y revalidar objetivos.
function CombatManager.PuedeAsistir(c: Combatiente, o: Combatiente): boolean
	return vivo(c) and vivo(o) and c.Bando == o.Bando and not sonRivales(c, o) and CombatManager.MismaInstancia(c, o)
end

function CombatManager.LineaDeVision(desde: Vector3, hasta: Vector3): boolean
	return not hayObstaculo(desde, hasta)
end

function CombatManager.PuedeAtacarA(c: Combatiente, o: Combatiente): boolean
	return c ~= o
		and vivo(c)
		and vivo(o)
		and puedeAtacar(c, o)
		and not CombatManager.EsInvisible(o)
		and CombatManager.MismaInstancia(c, o)
end

-- ¿`c` está controlado (aturdido, inmovilizado, muerto)? Para la IA.
function CombatManager.Controlado(c: Combatiente): boolean
	actualizarEstado(c)
	return c.Estado == "Stunned" or c.Estado == "Dead" or CombatManager.Inmovil(c)
end

-- El ataque básico de una invocación (no es una habilidad del catálogo: no
-- cobra, no tiene recarga de jugador). Revalida todo acá, por la tubería
-- normal de daño (fórmula, crítico, esquiva, escudos, amenaza). La cadencia
-- la lleva quien llama. Devuelve si pegó.
function CombatManager.AutoataqueInvocacion(
	c: Combatiente,
	objetivo: Combatiente,
	escuela: Escuela,
	base: number,
	escala: Stat,
	factor: number,
	rango: number
): boolean
	if not c.EsInvocacion or not CombatManager.PuedeAtacarA(c, objetivo) then
		return false
	end
	if CombatManager.Controlado(c) or ahora() < c.SilenciadoHasta and escuela == "Magico" then
		return false
	end
	if distancia(c, objetivo) > rango + 1 then
		return false
	end
	if hayObstaculo(c.Raiz.Position, objetivo.Raiz.Position) then
		return false
	end
	marcarCombate(c)
	CombatManager.AgresionPvP(c, objetivo)
	aplicarEfecto(
		c,
		objetivo,
		{ Tipo = "Danio", Escuela = escuela, Base = base, Escala = escala, Factor = factor } :: any,
		"AutoataqueInvocacion",
		nil,
		true
	)
	return true
end

-- El jugador que responde por un combatiente (él o el dueño de la
-- invocación). Para recompensas, PvP y estadísticas fuera de este módulo.
function CombatManager.JugadorDe(c: Combatiente): Player?
	return jugadorDe(c)
end

-- Ganchos del Summoner. Una sola vez, desde SummonerManager.Init.
function CombatManager.SetBarrasDe(fn: (Player, Types.DatosJugador) -> { string })
	barrasDe = fn
end

-- Empuje de una invocación a un jugador (PvP del Summoner): lo resuelve
-- SummonerHabilidades con un desplazamiento validado.
function CombatManager.SetEmpujeJugador(fn: (Combatiente, Combatiente, number) -> ())
	empujeJugador = fn
end

function CombatManager.SetLanzadorInvocacion(fn: (Player, Habilidad) -> Combatiente?)
	lanzadorInvocacion = fn
end

function CombatManager.SetFactorRecargaInvocacion(fn: (Combatiente, Habilidad) -> number)
	factorRecargaInvocacion = fn
end

-- Un señuelo: un combatiente temporal del bando de su dueño. Los monstruos
-- lo pueden atacar y provocar; los jugadores del mismo bando no lo dañan. No
-- da recompensas (no es un NPC de EnemyManager) ni lanza habilidades.
function CombatManager.RegistrarSenuelo(duenio: Combatiente, modelo: Model, vidaMax: number): Combatiente?
	local humanoid = modelo:FindFirstChildOfClass("Humanoid")
	local raiz = modelo:FindFirstChild("HumanoidRootPart")
	if not humanoid or not raiz or not raiz:IsA("BasePart") then
		return nil
	end
	local stats = table.clone(duenio.Stats)
	stats.VidaMax = math.max(1, math.floor(vidaMax))
	stats.ManaMax = 0
	stats.RoboVida = 0
	local c =
		nuevoCombatiente(modelo, humanoid, raiz, duenio.Bando, `Sombra de {duenio.Nombre}`, duenio.Nivel, stats, nil)
	c.EsSenuelo = true
	c.Duenio = duenio
	return c
end

-- Saca un señuelo: los monstruos dejan de estar provocados por él y olvidan su
-- amenaza (Murio, sin asesino: nadie cobra nada), y su modelo se destruye.
function CombatManager.QuitarSenuelo(c: Combatiente)
	if not c.EsSenuelo then
		return
	end
	for _, o in combatientes do
		if o.ProvocadoPor == c then
			o.ProvocadoPor = nil
			o.ProvocadoHasta = 0
		end
	end
	if c.Estado ~= "Dead" then
		c.Estado = "Dead"
		CombatManager.Murio:Fire(c, nil)
	end
	CombatManager.Quitar(c.Modelo)
	c.Modelo:Destroy()
end

function CombatManager.ReiniciarCooldowns(c: Combatiente, filtro: (Habilidad) -> boolean)
	local player = c.Player
	local datos = player and DataManager.GetData(player)
	local def = datos and ClassConfig.Clases[datos.Clase]
	if not player or not def then
		return
	end
	local largos = cooldownsLargos[player]
	for indice, hab in def.Habilidades do
		if filtro(hab) and (c.Cooldowns[hab.Id] or 0) > ahora() then
			c.Cooldowns[hab.Id] = 0
			if largos then
				largos[hab.Id] = nil
			end
			DataManager.SetCooldownLargo(player, hab.Id, nil)
			NetworkBridge.Server.FireClient("HabilidadEstado", player, { Indice = indice, ListoEn = 0 })
		end
	end
end

-- ¿La habilidad está en recarga? La recarga pertenece al SkillId, no a una tarjeta.
function CombatManager.EnRecarga(player: Player, idHabilidad: string): boolean
	local c = porJugador[player]
	local largos = cooldownsLargos[player]
	local t = ahora()
	return (c ~= nil and (c.Cooldowns[idHabilidad] or 0) > t) or (largos ~= nil and (largos[idHabilidad] or 0) > t)
end

------------------------------------------------------------------------
-- API de consulta (para IA, jefes y UI)
------------------------------------------------------------------------

-- ¿El jugador peleó hace poco? (misma espera que para cambiar de bando)
function CombatManager.EnCombate(player: Player): boolean
	local c = porJugador[player]
	return c ~= nil and ahora() - c.UltimoCombate < GameConfig.Bandos.EsperaFueraDeCombate
end

function CombatManager.Obtener(modelo: Model): Combatiente?
	return combatientes[modelo]
end

function CombatManager.DeJugador(player: Player): Combatiente?
	return porJugador[player]
end

function CombatManager.EstaVivo(c: Combatiente): boolean
	return vivo(c)
end

function CombatManager.PuedeActuar(c: Combatiente): boolean
	actualizarEstado(c)
	return c.Estado == "Idle" or c.Estado == "Attacking"
end

function CombatManager.Jugadores(): { Combatiente }
	local lista: { Combatiente } = {}
	for _, c in porJugador do
		if vivo(c) then
			table.insert(lista, c)
		end
	end
	return lista
end

-- Recupera un porcentaje de vida o maná de un jugador (pociones).
-- Devuelve false si no hacía falta (ya estaba lleno) o está muerto.
function CombatManager.RecuperarJugador(player: Player, recurso: "Vida" | "Mana", porcentaje: number): boolean
	local c = porJugador[player]
	if not c or not vivo(c) then
		return false
	end
	if recurso == "Vida" then
		-- Cura directa: no dispara CuraAplicada (una poción no genera amenaza)
		-- y no se gasta si falta menos de 1 punto de vida.
		local h = c.Humanoid
		local real = math.min(math.floor(h.MaxHealth * porcentaje / 100), math.floor(h.MaxHealth - h.Health))
		if real < 1 then
			return false
		end
		h.Health += real
		emitir(c.Raiz.Position, "Cura", c.Modelo, real, false)
		return true
	end
	if c.Mana >= c.Stats.ManaMax then
		return false
	end
	c.Mana = math.min(c.Stats.ManaMax, c.Mana + c.Stats.ManaMax * porcentaje / 100)
	sincronizarMana(c)
	return true
end

-- Golpe cuerpo a cuerpo de un NPC (se puede hacer parry).
function CombatManager.AtaqueNpc(npc: Combatiente, objetivo: Combatiente, multiplicador: number)
	if not vivo(npc) or not vivo(objetivo) then
		return
	end
	-- Desarmado: no golpea con el arma. Una barricada en el medio frena la
	-- carga: el golpe pega en las estacas, no en el objetivo.
	if CombatManager.Desarmado(npc) then
		emitir(npc.Raiz.Position, "Estado", npc.Modelo, "Desarmado")
		return
	end
	-- Una barricada temporal (Muro de Estacas) frena el golpe de un NPC común
	-- o élite. Un jefe o un Raid Boss pega igual (aprobado por el dueño el
	-- 11/12, misma regla que el Dominio): sin pathfinding no la rodea, y
	-- varios Arqueros encadenarían muros. Solo el golpe: la pieza sigue
	-- sólida y no se atraviesa.
	if EfectosCombate.BarreraFrena(jerarquiaDe(npc)) and hayBarrera(npc.Raiz.Position, objetivo.Raiz.Position) then
		emitir(npc.Raiz.Position, "Estado", npc.Modelo, "Bloqueado")
		return
	end
	-- Un campo repelente (Dominio de la Distancia) rechaza el golpe.
	if rechazaCuerpoACuerpo(npc, objetivo) then
		emitir(objetivo.Raiz.Position, "Estado", objetivo.Modelo, "Repelido")
		return
	end
	if golpeEvitado(npc, objetivo, "Fisico") then
		emitir(npc.Raiz.Position, "Accion", npc.Modelo, "AtaqueNpc", { Objetivo = objetivo.Modelo })
		return
	end
	local defensa = statEfectivo(objetivo, "Defensa", "Fisico")
	local critico = math.random() < probabilidad(npc, "Critico")
	local bruto = npc.Stats.Ataque
		* multiplicador
		* npc.MultiplicadorDanio
		* (if critico then ClassConfig.MultiplicadorCritico else 1)
	marcarCombate(npc)
	emitir(npc.Raiz.Position, "Accion", npc.Modelo, "AtaqueNpc", { Objetivo = objetivo.Modelo })
	aplicarDanio(npc, objetivo, bruto * (1 - defensa / (defensa + 100)), "Fisico", critico, true, bruto)
end

-- Daño de área de un jefe (no se puede hacer parry).
function CombatManager.DanioArea(fuente: Combatiente, objetivo: Combatiente, multiplicador: number)
	if not vivo(objetivo) then
		return
	end
	local defensa = statEfectivo(objetivo, "Defensa", "Magico")
	local bruto = fuente.Stats.Ataque * multiplicador * fuente.MultiplicadorDanio
	aplicarDanio(fuente, objetivo, bruto * (1 - defensa / (defensa + 100)), "Magico", false, false)
end

-- Restaura vida, maná y estado (enemigos que vuelven a su spawn).
-- Vuelve a dejar a un combatiente como recién aparecido. La usa el jefe que
-- vuelve a su spawn cuando nadie lo sostuvo (`reiniciar`, en EnemyManager).
--
-- Tiene que borrar TODO el estado temporal, no solo lo visible: faltaban el
-- escudo, el silencio, el aturdimiento, la reducción de daño, la invisibilidad,
-- la furia y la inmovilización, con lo que un jefe reiniciado reaparecía con el
-- escudo del intento anterior todavía absorbiendo golpes y con la furia del
-- último porcentaje de vida.
function CombatManager.Restaurar(c: Combatiente)
	c.Humanoid.Health = c.Humanoid.MaxHealth
	c.Mana = c.Stats.ManaMax
	c.Estado = "Idle"
	c.Casteo = nil
	table.clear(c.Periodicos)
	table.clear(c.Buffs)
	table.clear(c.Bonos)
	c.CegadoHasta = 0
	c.CriticoGarantizadoHasta = 0
	c.InmuneControlHasta = 0
	c.AceleracionAtaque = nil
	c.SilenciadoInmuneHasta = 0
	c.ProvocadoPor = nil
	c.Escudo = 0
	c.EscudoHasta = 0
	c.SilenciadoHasta = 0
	c.AturdidoHasta = 0
	c.InmuneAturdirHasta = 0
	c.IgnoraArmaduraHasta = 0
	c.ReduccionDanio = 0
	c.ReduccionHasta = 0
	c.InvisibleHasta = 0
	c.SigiloModo = nil
	c.SigiloRompeConDanio = false
	c.SigiloAmenazaJefe = nil
	c.SigiloIndetectable = false
	c.MultiplicadorDanio = 1
	inmoviles[c] = nil
	desarmados[c] = nil
	inmunesEmpuje[c] = nil
	local v = velocidades[c]
	if v then
		c.Humanoid.WalkSpeed = v.Base
		velocidades[c] = nil
	end
	publicarEfectos(c)
end

------------------------------------------------------------------------
-- Ciclo periódico: efectos en el tiempo, regeneración y expiraciones
------------------------------------------------------------------------

local acumuladorSegundo = 0

local function tick(dt: number): nil
	local t = ahora()
	acumuladorSegundo += dt
	local cadaSegundo = acumuladorSegundo >= 1
	if cadaSegundo then
		acumuladorSegundo -= 1
	end

	for _, c in table.clone(combatientes) do
		if not vivo(c) then
			continue
		end
		actualizarEstado(c)

		-- Efectos periódicos.
		for i = #c.Periodicos, 1, -1 do
			local p = c.Periodicos[i]
			-- Daño en el tiempo entre jugadores: se corta si dejan de poder
			-- pelear (por ejemplo, la víctima salió de la zona PvP).
			local fp = p.Fuente and p.Fuente.Player
			local vp = c.Player
			if p.Tipo == "Danio" and fp and vp and not BandoManager.SonHostiles(fp, vp) then
				table.remove(c.Periodicos, i)
				continue
			end
			while p.Siguiente <= t and p.Siguiente <= p.Hasta and vivo(c) do
				p.Siguiente += p.Intervalo
				local fuente = p.Fuente
				if p.Tipo == "Cura" and fuente then
					curar(fuente, c, p.Cantidad, false)
				elseif p.Tipo == "Danio" then
					etiquetaImpacto = { Periodico = true }
					aplicarDanio(fuente, c, p.Cantidad, p.Escuela, false, false)
				end
			end
			if p.Siguiente > p.Hasta then
				table.remove(c.Periodicos, i)
			end
		end

		-- Moverse durante un casteo lo cancela en el momento (no solo al final).
		local casteo = c.Casteo
		if
			c.Estado == "Casting"
			and casteo
			and (c.Raiz.Position - casteo.PosInicio).Magnitude > ClassConfig.MovimientoMaxCasteo
		then
			cancelarCasteo(c, "Te moviste: se canceló el hechizo.")
		end

		if c.InvisibleHasta > 0 and c.InvisibleHasta <= t then
			terminarInvisibilidad(c, "Tiempo")
		end
		local vel = velocidades[c]
		if vel then
			for _, f in vel.Factores do
				if f.Hasta <= t then
					recalcularVelocidad(c)
					break
				end
			end
		end
		if c.ProvocadoPor and c.ProvocadoHasta <= t then
			c.ProvocadoPor = nil
		end
		local inmovil = inmoviles[c]
		if inmovil and inmovil.Hasta <= t then
			CombatManager.Liberar(c)
		end

		if cadaSegundo then
			publicarEfectos(c)
		end

		-- Las invocaciones también regeneran maná y limpian sus buffs vencidos
		-- (su pool es propio: docs/summoner.md §4.7; hallazgo 4).
		if cadaSegundo and (c.Player or c.EsInvocacion) and vivo(c) then
			for i = #c.Buffs, 1, -1 do
				if c.Buffs[i].Hasta <= t then
					table.remove(c.Buffs, i)
				end
			end
			if c.Mana < c.Stats.ManaMax then
				local regen = c.Stats.RegenMana
				for _, m in modificadores do
					local fn = m.RegenMana
					if fn then
						regen *= numeroMod(fn, 1, 0.5, 3, c)
					end
				end
				c.Mana = math.min(c.Stats.ManaMax, c.Mana + regen)
				sincronizarMana(c)
			end
			local h = c.Humanoid
			if t - c.UltimoCombate >= ClassConfig.SegundosParaFueraDeCombate and h.Health < h.MaxHealth then
				local regenVida = 1
				for _, m in modificadores do
					local fn = m.RegenVida
					if fn then
						regenVida = math.max(regenVida, numeroMod(fn, 1, 1, 2, c))
					end
				end
				h.Health = math.min(h.MaxHealth, h.Health + h.MaxHealth * ClassConfig.RegenVidaFueraCombate * regenVida)
			end
		end
	end
	return nil
end

------------------------------------------------------------------------
-- Inicio
------------------------------------------------------------------------

function CombatManager.Init()
	assert(not iniciado, "CombatManager.Init() se llamó dos veces")
	iniciado = true

	-- Para "volver a neutral": no se puede si peleó hace poco.
	BandoManager.SetEnCombate(function(player: Player): boolean
		local c = porJugador[player]
		return c ~= nil and ahora() - c.UltimoCombate < GameConfig.Bandos.EsperaFueraDeCombate
	end)

	local function alEntrar(player: Player)
		player.CharacterAdded:Connect(function(personaje: Model)
			alAparecer(player, personaje)
		end)
		if player.Character then
			task.spawn(alAparecer, player, player.Character)
		end
	end
	for _, player in Players:GetPlayers() do
		alEntrar(player)
	end
	Players.PlayerAdded:Connect(alEntrar)
	Players.PlayerRemoving:Connect(function(player: Player)
		local c = porJugador[player]
		if c then
			CombatManager.Quitar(c.Modelo)
		end
		cooldownsLargos[player] = nil
		generacionClase[player] = nil
	end)

	-- Si el perfil tardó más que la espera inicial, se registra al terminar de cargar.
	DataManager.PerfilCargado:Connect(function(player: Player)
		local personaje = player.Character
		if personaje and not porJugador[player] then
			task.spawn(alAparecer, player, personaje)
		end
	end)

	-- Cambios de nivel, clase o equipo recalculan las estadísticas.
	DataManager.DatosCambiados:Connect(function(player: Player, seccion: Types.SeccionDatos)
		if seccion == "Clase" then
			-- Red de seguridad por si la clase cambia por otra vía: ningún
			-- cobro anterior se devuelve en la clase nueva.
			generacionClase[player] = (generacionClase[player] or 0) + 1
			local c = porJugador[player]
			local libro = c and cobrados[c]
			if libro then
				LibroCobros.Vaciar(libro)
			end
		end
		if seccion == "Nivel" or seccion == "Equipamiento" or seccion == "Clase" then
			CombatManager.RecalcularJugador(player)
		end
	end)

	-- Remotes
	-- El índice es del catálogo de la clase: el tope es la clase con más
	-- habilidades. Era 40 fijo y el Mago Elemental tiene 80: las de
	-- Electricidad, Vida, Muerte y Veneno (41 a 80) se descartaban sin aviso
	-- (lo encontró la QA de VFX del 25/12).
	local maxIndice = 1
	for _, def in ClassConfig.Clases do
		maxIndice = math.max(maxIndice, #def.Habilidades)
	end
	NetworkBridge.Server.OnEvent(
		"UsarHabilidad",
		function(player: Player, indice: unknown, objetivo: unknown, punto: unknown, usuarioCaido: unknown)
			local n = NetworkBridge.Guard.Integer(indice, 1, maxIndice)
			local c = porJugador[player]
			if not n or not c or not vivo(c) then
				return
			end
			local pedido: Combatiente? = nil
			if objetivo ~= nil then
				local modelo = NetworkBridge.Guard.InstanceOf(objetivo, "Model")
				pedido = if modelo then combatientes[modelo :: Model] else nil
			end
			-- Modo apuntado: un punto del mundo (finito y a menos de 600 studs).
			local apuntado: Vector3? = nil
			if typeof(punto) == "Vector3" then
				local v = punto :: Vector3
				if v == v and (v - c.Raiz.Position).Magnitude <= 600 then
					apuntado = v
				end
			end
			local userId = NetworkBridge.Guard.Integer(usuarioCaido, -2147483648, 2 ^ 53 - 1)
			local caido = if userId then Players:GetPlayerByUserId(userId) else nil
			intentarHabilidad(c, n, pedido, apuntado, objetivo ~= nil or usuarioCaido ~= nil, caido)
		end
	)

	NetworkBridge.Server.OnEvent("Parry", function(player: Player)
		local c = porJugador[player]
		if c and vivo(c) then
			intentarParry(c)
		end
	end)

	NetworkBridge.Server.OnInvoke("ElegirClase", function(player: Player, clase: unknown): Types.Respuesta
		-- Un cliente viejo que pide "Mago" recibe el Archimago (la única
		-- profesión: no hay dos).
		local id = NetworkBridge.Guard.OneOf(ClassConfig.Canonica(clase), ClassConfig.Clases)
		local datos = DataManager.GetData(player)
		if not id or not datos then
			return NetworkBridge.Fail("INVALID_ARGS")
		end
		-- Elegir es gratis la primera vez. Cambiar después solo lo pueden los
		-- probadores anotados: `Pruebas.Activas()` es true para TODOS en el
		-- servidor publicado, así que con ese flag solo, cualquiera invocaba
		-- `ElegirClase` con su clase actual en medio de una pelea y se curaba a
		-- tope — y de paso se reseteaba los talentos esquivando al Borrador de
		-- Recuerdos. Es la misma trampa que ya nos comimos con el nivel de las
		-- hermandades y de las mazmorras.
		local primeraVez = datos.Clase == "SinClase"
		if not primeraVez and not (Pruebas.Activas() and NpcsPrueba.Permitido(player)) then
			return NetworkBridge.Fail("NOT_ALLOWED")
		end
		-- Mago Elemental: sin ningún templo habilitado no se podría consagrar
		-- (y sin consagración no lanza nada): no se deja elegir. Los
		-- probadores sí, para usar los altares de prueba.
		local defNueva = ClassConfig.Clases[id]
		if
			defNueva
			and defNueva.Elemental
			and not ElementalTempleConfig.AlgunoHabilitado()
			and not (Pruebas.Activas() and NpcsPrueba.Permitido(player))
		then
			avisar(player, "El Mago Elemental todavía no está disponible: sus templos no están abiertos.")
			return NetworkBridge.Fail("NOT_ALLOWED")
		end
		-- Elegir la misma clase no hace nada (revisión L.11: borraba las
		-- recargas cortas sin cerrar nada de la clase).
		if datos.Clase == id then
			return NetworkBridge.Ok(id)
		end
		-- Hito L.11: lo de la clase anterior se cierra antes de cambiarla, en
		-- el mismo hilo (canales, casteos y cobros pendientes: sin reembolsos
		-- hacia la clase nueva).
		cerrarClaseAnterior(player)
		DataManager.SetClase(player, id :: any)
		local c = porJugador[player]
		if c then
			table.clear(c.Cooldowns)
			if primeraVez then
				c.Humanoid.Health = c.Humanoid.MaxHealth
				c.Mana = c.Stats.ManaMax
			else
				-- La vida máxima cambia con la clase: ajustar sin regalar nada.
				c.Humanoid.Health = math.min(c.Humanoid.Health, c.Humanoid.MaxHealth)
				c.Mana = math.min(c.Mana, c.Stats.ManaMax)
			end
			sincronizarMana(c)
			restaurarCooldowns(player, c, false) -- las recargas largas no se saltean cambiando de clase
		end
		return NetworkBridge.Ok(id)
	end)

	NetworkBridge.Server.OnInvoke(
		"EquiparItem",
		function(player: Player, uid: unknown, ranura: unknown): Types.Respuesta
			local id = NetworkBridge.Guard.String(uid, 64)
			if not id then
				return NetworkBridge.Fail("INVALID_ARGS")
			end
			-- Ranura opcional: dónde lo soltó el jugador (anillos, aros, brazaletes).
			local elegida = if ranura == nil then nil else NetworkBridge.Guard.String(ranura, 20)
			if ranura ~= nil and not elegida then
				return NetworkBridge.Fail("INVALID_ARGS")
			end
			local ok, codigo = DataManager.EquiparItem(player, id, elegida)
			return if ok
				then NetworkBridge.Ok(nil)
				else NetworkBridge.Fail((codigo or "INTERNAL_ERROR") :: Types.CodigoError)
		end
	)

	NetworkBridge.Server.OnInvoke("DesequiparItem", function(player: Player, slot: unknown): Types.Respuesta
		local s = NetworkBridge.Guard.String(slot, 20)
		if not s then
			return NetworkBridge.Fail("INVALID_ARGS")
		end
		local ok, codigo = DataManager.DesequiparItem(player, s)
		return if ok
			then NetworkBridge.Ok(nil)
			else NetworkBridge.Fail((codigo or "INTERNAL_ERROR") :: Types.CodigoError)
	end)

	local acumulado = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acumulado += dt
		if acumulado < 0.25 then
			return
		end
		local paso = acumulado
		acumulado = 0
		local ok, err = pcall(tick, paso)
		if not ok then
			warn(`[Combate] Error en el ciclo: {err}`)
		end
	end)
end

return CombatManager
