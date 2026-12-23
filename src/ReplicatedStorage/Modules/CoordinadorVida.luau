--!strict
-- CoordinadorVida: el único camino para cargar el personaje de un jugador
-- (primera aparición, resurrección, reaparición voluntaria, por vencimiento y
-- forzada). Lógica pura: los efectos de Roblox (LoadCharacterAsync, esperar
-- al combatiente, task.spawn, publicar el estado) llegan inyectados, así se
-- prueba la concurrencia sin Studio (tests/coordinador-vida.spec.luau). Lo
-- usa Systems/Combate/Resurrecciones.
--
-- Dos cosas distintas (docs/combate.md, «Modelo de concurrencia»):
--
--   * La OPERACIÓN LÓGICA (`Vida.Carga`, ReglasVida): qué se pidió (primera,
--     revivir, voluntaria, vencimiento, forzada), con su generación, plazo y
--     resultado. Puede vencer, fallar o quedar obsoleta.
--   * La INVOCACIÓN FÍSICA (`Fisicas[jugador]`): la llamada real a
--     LoadCharacterAsync. Queda pendiente hasta que Roblox devuelve, aunque su
--     operación ya haya vencido: invalidar un callback de Luau no cancela la
--     llamada ni impide que Roblox cree el personaje.
--
-- Garantía: nunca hay más de una invocación física pendiente por jugador
-- (single-flight). Solo la invocación dueña suelta su marca, y solo cuando
-- vuelve; el tiempo NO la libera. Si una llamada no vuelve nunca, el jugador
-- no queda con dos cargas: se avisa el fallo, y pasado `CargaIrrecuperable`
-- se recupera la sesión por la vía oficial (Deps.SesionIrrecuperable: en
-- Roblox, expulsar con aviso para que vuelva a entrar en una sesión nueva).
--
-- Cada carga sigue la misma secuencia:
--   1. TomarCarga (permiso lógico + generación) con la física libre.
--   2. Invocación física (puede ceder el hilo).
--   3. Al volver: la invocación suelta su marca (solo si es suya).
--   4. ¿Sigue vigente la operación? Si no: resultado obsoleto y
--      reconciliación del personaje que Roblox haya creado.
--   5. Esperar al combatiente del personaje nuevo.
--   6. Validación final (conectado, ese personaje, su combatiente, Humanoid
--      vivo, instancia, misma operación, misma muerte, sin otra física).
--   7. Restaurar (vida, recurso, lugar), sin ceder el hilo.
--   8. Confirmar. Cualquier fallo: Fallar (suelta el permiso, recuperación).
-- `AlTerminar(ok)` se llama exactamente una vez por operación iniciada.

local ReglasVida = require(script.Parent.ReglasVida)
local ReglasResurreccion = require(script.Parent.ReglasResurreccion)

type Vida = ReglasVida.Vida
type Operacion = ReglasVida.Operacion
type Caida = ReglasResurreccion.Caida

export type Deps = {
	Ahora: () -> number,
	-- task.spawn: la operación corre aparte; quien la pide no espera.
	Lanzar: (fn: () -> ()) -> (),
	-- LoadCharacterAsync protegido: (ok, personaje cargado).
	CargarPersonaje: (jugador: any) -> (boolean, any),
	-- Espera (hasta `limite` s) al combatiente del personaje y devuelve lo
	-- comprobado en ese momento. `op` = la operación (nil en una
	-- reconciliación), para comprobar la instancia de una resurrección.
	Comprobar: (jugador: any, personaje: any, limite: number, op: Operacion?) -> ReglasVida.Chequeo,
	-- Publica el estado al dueño.
	Publicar: (jugador: any, v: Vida) -> (),
	-- Política de muerte del lugar (Arena, Guerra): nil = la normal.
	Politica: (jugador: any) -> ReglasVida.Politica?,
	-- Diagnóstico estructurado (opcional).
	Registrar: ((evento: string, datos: { [string]: any }) -> ())?,
	-- La invocación física no vuelve pasado `CargaIrrecuperable`: recuperar
	-- la sesión sin otra carga superpuesta (opcional).
	SesionIrrecuperable: ((jugador: any, datos: { [string]: any }) -> ())?,
}

export type Opciones = {
	-- Sin ceder el hilo, después de validar y antes de confirmar.
	Restaurar: ((personaje: any) -> ())?,
	AlTerminar: ((ok: boolean, motivo: string?) -> ())?,
}

export type Config = ReglasVida.Config & {
	TimeoutRegistro: number,
	CargaIrrecuperable: number,
	-- Con más cargas colgadas a la vez que esto (en todo el servidor), es la
	-- plataforma la que está caída: no se expulsa a nadie, solo se registra.
	MaxColgadasParaExpulsar: number,
	-- Cada cuánto se registra que un incidente de plataforma sigue abierto.
	DiagnosticoIncidente: number,
	-- Segundos seguidos con pocas colgadas que hacen falta para cerrarlo.
	EstabilidadIncidente: number,
}

-- Un episodio de plataforma caída (docs/combate.md, «Incidentes de
-- plataforma»): empieza cuando hay más de `MaxColgadasParaExpulsar` cargas
-- colgadas a la vez. Cuando vuelven a ser esas o menos empieza la
-- observación (`CalmaDesde`); si se mantienen así `EstabilidadIncidente` s
-- seguidos, termina; si vuelven a ser más, sigue el MISMO episodio. Guarda
-- los Id de las invocaciones afectadas (números: ninguna referencia a
-- jugadores).
export type Incidente = {
	Id: number,
	Inicio: number,
	UltimoDiagnostico: number,
	Afectadas: { [number]: boolean },
	Afectados: number,
	MaxColgadas: number,
	CalmaDesde: number?, -- en observación desde (nil = activo)
	Reactivaciones: number, -- veces que volvió a pasar el umbral en observación
}

export type ResumenIncidente = {
	Id: number,
	Inicio: number,
	Fin: number,
	Afectados: number,
	MaxColgadas: number,
}

-- Una llamada real a LoadCharacterAsync.
export type Invocacion = {
	Id: number,
	Operacion: number, -- generación de la operación que la lanzó
	Tipo: ReglasVida.TipoCarga,
	Inicio: number,
	Pendiente: boolean,
	Cancelada: boolean, -- su operación venció o quedó obsoleta
	Personaje: any,
	Avisada: boolean, -- ya se pidió recuperar la sesión
	-- Pedidos rechazados mientras estaba pendiente (el evento se registra
	-- solo con el primero: un cliente insistente no llena el registro).
	Rechazos: number,
}

-- Definiciones exactas en docs/combate.md, «Métricas del coordinador».
export type Metricas = {
	CargasIniciadas: number, -- invocaciones físicas lanzadas
	CargasTerminadas: number, -- invocaciones físicas que volvieron (bien o mal)
	CargasFallidas: number, -- de las que volvieron, las que fallaron o lanzaron error
	Pendientes: number, -- invocaciones físicas pendientes ahora (todos los jugadores)
	MaxSimultaneasPorJugador: number, -- debe ser 1
	ViolacionesInvariante: number, -- debe ser 0
	Vencidas: number, -- operaciones lógicas vencidas por TimeoutCarga
	Obsoletas: number, -- operaciones cerradas como obsoletas
	DuracionTotal: number, -- suma de duraciones de las invocaciones que volvieron
	DuracionMax: number, -- la invocación más larga que volvió
	DuracionMaxColgada: number, -- la mayor antigüedad vista de una invocación todavía pendiente
	Reintentos: number,
	ResurreccionesOk: number,
	ResurreccionesFallidas: number,
	AparicionesExternas: number,
	Reconciliadas: number,
	RecuperacionesFallidas: number,
	ExpulsionesSolicitadas: number, -- llamadas efectivas a SesionIrrecuperable (una por invocación)
	ExpulsionesEvitadas: number, -- invocaciones no expulsadas por un incidente: una por (episodio, invocación)
	IncidentesIniciados: number, -- episodios de plataforma abiertos
	IncidentesResueltos: number, -- episodios cerrados (volvió a haber pocas colgadas)
	JugadoresAfectados: number, -- invocaciones colgadas dentro de un episodio: una por (episodio, invocación)
	CargasRechazadas: number, -- pedidos rechazados por Ocupado (física pendiente o reconciliando)
	ErroresPulso: number,
	ErroresCarga: number,
}

local CoordinadorVida = {}
CoordinadorVida.__index = CoordinadorVida

export type Coordinador = typeof(setmetatable(
	{} :: {
		Deps: Deps,
		Cfg: Config,
		Vidas: { [any]: Vida },
		Listos: { [any]: boolean },
		-- La invocación física pendiente de cada jugador (a lo sumo una).
		Fisicas: { [any]: Invocacion },
		-- Reconciliando un personaje tardío: nada nuevo arranca mientras tanto.
		Reconciliando: { [any]: boolean },
		-- El cierre de cada operación (para cerrarla si se cuelga).
		Fines: { [Operacion]: (boolean, string?) -> () },
		SiguienteInvocacion: number,
		Metricas: Metricas,
		Cargas: number, -- cargas confirmadas
		-- El incidente de plataforma abierto (o nil) y el último cerrado.
		Incidente: Incidente?,
		UltimoIncidente: ResumenIncidente?,
		SiguienteIncidente: number,
	},
	CoordinadorVida
))

local function metricasNuevas(): Metricas
	return {
		CargasIniciadas = 0,
		CargasTerminadas = 0,
		CargasFallidas = 0,
		Pendientes = 0,
		MaxSimultaneasPorJugador = 0,
		ViolacionesInvariante = 0,
		Vencidas = 0,
		Obsoletas = 0,
		DuracionTotal = 0,
		DuracionMax = 0,
		DuracionMaxColgada = 0,
		Reintentos = 0,
		ResurreccionesOk = 0,
		ResurreccionesFallidas = 0,
		AparicionesExternas = 0,
		Reconciliadas = 0,
		RecuperacionesFallidas = 0,
		ExpulsionesSolicitadas = 0,
		ExpulsionesEvitadas = 0,
		IncidentesIniciados = 0,
		IncidentesResueltos = 0,
		JugadoresAfectados = 0,
		CargasRechazadas = 0,
		ErroresPulso = 0,
		ErroresCarga = 0,
	}
end

function CoordinadorVida.Nuevo(deps: Deps, cfg: Config): Coordinador
	return setmetatable({
		Deps = deps,
		Cfg = cfg,
		Vidas = {},
		Listos = {},
		Fisicas = {},
		Reconciliando = {},
		Fines = setmetatable({}, { __mode = "k" }) :: any,
		SiguienteInvocacion = 0,
		Metricas = metricasNuevas(),
		Cargas = 0,
		Incidente = nil,
		UltimoIncidente = nil,
		SiguienteIncidente = 0,
	}, CoordinadorVida)
end

local function registrar(self: Coordinador, evento: string, datos: { [string]: any }, jugador: any?)
	local fn = self.Deps.Registrar
	if fn then
		datos.Jugador = jugador
		pcall(fn, evento, datos)
	end
end

function CoordinadorVida.De(self: Coordinador, jugador: any): Vida?
	return self.Vidas[jugador]
end

-- ¿Hay una LoadCharacterAsync de este jugador todavía sin volver?
function CoordinadorVida.FisicaPendiente(self: Coordinador, jugador: any): boolean
	local f = self.Fisicas[jugador]
	return f ~= nil and f.Pendiente
end

-- Ocupado para cargas nuevas: física pendiente o reconciliando su resultado.
function CoordinadorVida.Ocupado(self: Coordinador, jugador: any): boolean
	return self:FisicaPendiente(jugador) or self.Reconciliando[jugador] == true
end

function CoordinadorVida.Registrar(self: Coordinador, jugador: any): Vida
	local v = self.Vidas[jugador]
	if not v then
		v = ReglasVida.Nueva(jugador)
		self.Vidas[jugador] = v
	end
	return v
end

-- Salió del servidor (o se fue por teleport): la caída deja de servir y
-- toda operación pendiente queda obsoleta. La invocación física, si sigue en
-- curso, se descarta al volver (el jugador ya no está: no se reconcilia).
function CoordinadorVida.Olvidar(self: Coordinador, jugador: any)
	local v = self.Vidas[jugador]
	local pendiente: Operacion? = nil
	if v then
		local c = v.Caida
		if c and c.Estado ~= "Consumida" then
			ReglasResurreccion.Invalidar(c)
		end
		pendiente = v.Carga
		v.Carga = nil
		v.Generacion += 1
	end
	self.Vidas[jugador] = nil
	self.Listos[jugador] = nil
	self.Reconciliando[jugador] = nil
	-- El jugador se fue: su invocación pendiente ya no puede superponerse con
	-- nada suyo (una sesión nueva es otro Player). Se da por cerrada acá para
	-- no retener al Player; si vuelve después, se descarta.
	local f = self.Fisicas[jugador]
	if f then
		f.Cancelada = true
		if f.Pendiente then
			f.Pendiente = false
			self.Metricas.Pendientes = math.max(0, self.Metricas.Pendientes - 1)
		end
		self.Fisicas[jugador] = nil
	end
	registrar(self, "Desconexion", { Generacion = if v then v.Generacion else nil }, jugador)
	-- Quien pidió esa carga se entera ya (reembolso); si la carga vuelve
	-- después, su resultado ya está cerrado.
	local fin = if pendiente then self.Fines[pendiente] else nil
	if fin then
		fin(false, "Obsoleta")
	end
end

local function publicar(self: Coordinador, jugador: any, v: Vida)
	self.Deps.Publicar(jugador, v)
end

-- La invocación física vuelve: solo la dueña suelta la marca.
local function soltarFisica(self: Coordinador, jugador: any, inv: Invocacion, ok: boolean, personaje: any)
	if not inv.Pendiente then
		return
	end
	inv.Pendiente = false
	inv.Personaje = personaje
	local m = self.Metricas
	m.Pendientes = math.max(0, m.Pendientes - 1)
	m.CargasTerminadas += 1
	if not ok then
		m.CargasFallidas += 1
	end
	local dur = math.max(0, self.Deps.Ahora() - inv.Inicio)
	m.DuracionTotal += dur
	m.DuracionMax = math.max(m.DuracionMax, dur)
	if self.Fisicas[jugador] == inv then
		self.Fisicas[jugador] = nil
	end
	registrar(self, "CargaFisicaFinalizada", {
		Invocacion = inv.Id,
		Operacion = inv.Operacion,
		Ok = ok,
		Duracion = dur,
		Cancelada = inv.Cancelada,
		Rechazos = inv.Rechazos,
	}, jugador)
end

-- Una invocación volvió después de que su operación quedó obsoleta (venció,
-- otra la reemplazó). Roblox pudo haber creado un personaje igual: se lo
-- incorpora explícitamente si sigue siendo el personaje del jugador, es
-- válido y está vivo; si llegó muerto, el jugador sigue caído y se recupera.
-- Nunca confirma la operación vieja, nunca consume una muerte ni restaura
-- vida o recurso. Mientras reconcilia, el jugador está «ocupado»: ninguna
-- carga nueva arranca encima, y si el estado cambió en el medio (otra carga,
-- una muerte nueva) el resultado se descarta.
local function reconciliar(self: Coordinador, jugador: any, v: Vida, inv: Invocacion, ok: boolean, personaje: any)
	if self.Vidas[jugador] ~= v or not ok or personaje == nil or v.Carga ~= nil then
		return
	end
	self.Reconciliando[jugador] = true
	local version = v.Version
	local err: any = nil
	local bien = xpcall(function()
		local ch = self.Deps.Comprobar(jugador, personaje, self.Cfg.TimeoutRegistro, nil)
		if self.Vidas[jugador] ~= v or v.Carga ~= nil or v.Version ~= version then
			return -- el estado cambió mientras se esperaba: no informa nada
		end
		if not ch.Conectado or not ch.PersonajeEsperado then
			return -- ya no es su personaje: no dice nada sobre el estado actual
		end
		local valido = ch.Combatiente and ch.Humanoid and ch.HumanoidVivo and ch.DelPersonaje
		if ReglasVida.AparicionExterna(v, valido, self.Deps.Ahora(), self.Cfg) then
			self.Metricas.Reconciliadas += 1
			registrar(self, "Reconciliada", { Invocacion = inv.Id, Valido = valido }, jugador)
			publicar(self, jugador, v)
		end
	end, function(e: any)
		err = e
	end)
	if self.Vidas[jugador] == v then
		self.Reconciliando[jugador] = nil
	end
	if not bien then
		self.Metricas.RecuperacionesFallidas += 1
		registrar(self, "ReconciliacionFallida", { Invocacion = inv.Id, Error = tostring(err) }, jugador)
		-- Recuperación: si nada cambió, queda caído y reaparece en
		-- `Recuperacion` (sin otra física: esta ya volvió).
		if self.Vidas[jugador] == v and v.Carga == nil and v.Version == version and v.Estado ~= "Vivo" then
			ReglasVida.AparicionExterna(v, false, self.Deps.Ahora(), self.Cfg)
			publicar(self, jugador, v)
		end
	end
end

-- Corre una carga ya autorizada (`op`), con la física libre.
local function correr(self: Coordinador, jugador: any, v: Vida, op: Operacion, op2: Opciones?)
	local opciones: Opciones = op2 or {}
	local terminado = false
	local function fin(ok: boolean, motivo: string?)
		if terminado then
			return
		end
		terminado = true
		self.Fines[op] = nil
		if op.Tipo == "Revivir" then
			if ok then
				self.Metricas.ResurreccionesOk += 1
			else
				self.Metricas.ResurreccionesFallidas += 1
			end
		end
		if motivo == "Obsoleta" then
			self.Metricas.Obsoletas += 1
		end
		registrar(self, if ok then "CargaConfirmada" else "CargaFallida", {
			Operacion = op.Id,
			Tipo = op.Tipo,
			DeathId = op.DeathId,
			Motivo = motivo,
		}, jugador)
		publicar(self, jugador, v)
		local cb = opciones.AlTerminar
		if cb then
			pcall(cb, ok, motivo)
		end
	end
	local function fallar(motivo: string)
		ReglasVida.Fallar(v, op, self.Deps.Ahora(), self.Cfg)
		fin(false, motivo)
	end
	self.Fines[op] = fin
	-- La invocación física: única por jugador (el que llamó ya comprobó que
	-- no había otra). Se anota antes de ceder el hilo.
	self.SiguienteInvocacion += 1
	local inv: Invocacion = {
		Id = self.SiguienteInvocacion,
		Operacion = op.Id,
		Tipo = op.Tipo,
		Inicio = self.Deps.Ahora(),
		Pendiente = true,
		Cancelada = false,
		Personaje = nil,
		Avisada = false,
		Rechazos = 0,
	}
	local m = self.Metricas
	if self:FisicaPendiente(jugador) then
		-- No puede pasar (Cargar lo impide); si pasara, queda registrado.
		m.ViolacionesInvariante += 1
		registrar(self, "InvarianteRota", { Invocacion = inv.Id }, jugador)
	end
	self.Fisicas[jugador] = inv
	m.CargasIniciadas += 1
	m.Pendientes += 1
	m.MaxSimultaneasPorJugador = math.max(m.MaxSimultaneasPorJugador, if m.ViolacionesInvariante > 0 then 2 else 1)
	registrar(self, "CargaFisicaIniciada", { Invocacion = inv.Id, Operacion = op.Id, Tipo = op.Tipo }, jugador)
	self.Deps.Lanzar(function()
		-- Una excepción de la llamada cuenta como carga fallida (y la física
		-- vuelve: se suelta igual).
		local ok: boolean, personaje: any = false, nil
		local okLlamada = pcall(function()
			ok, personaje = self.Deps.CargarPersonaje(jugador)
		end)
		if not okLlamada then
			ok, personaje = false, nil
		end
		soltarFisica(self, jugador, inv, ok, personaje)
		-- Todo lo que sigue, protegido: un error nunca deja la operación
		-- colgada ni sin resultado.
		local errorTardio: any = nil
		local sano = xpcall(function()
			if not ReglasVida.Vigente(v, op) then
				fin(false, "Obsoleta")
				reconciliar(self, jugador, v, inv, ok, personaje)
				return
			end
			if not ok or personaje == nil then
				fallar("Carga")
				return
			end
			local ch = self.Deps.Comprobar(jugador, personaje, self.Cfg.TimeoutRegistro, op)
			-- Ninguna otra física desde que esta volvió (no debería haber: el
			-- permiso lógico sigue tomado).
			local otra = self.Fisicas[jugador]
			ch.SinCompetidora = otra == nil or not otra.Pendiente
			local motivo = ReglasVida.Validar(v, op, ch)
			if motivo then
				if motivo == "Obsoleta" then
					fin(false, motivo)
					reconciliar(self, jugador, v, inv, ok, personaje)
				else
					fallar(motivo)
				end
				return
			end
			local restaurar = opciones.Restaurar
			if restaurar then
				restaurar(personaje)
			end
			if not ReglasVida.Confirmar(v, op) then
				fallar("OtraMuerte")
				return
			end
			self.Cargas += 1
			fin(true, nil)
		end, function(e: any)
			errorTardio = e
		end)
		if not sano then
			m.ErroresCarga += 1
			registrar(self, "ErrorEnCarga", { Operacion = op.Id, Error = tostring(errorTardio) }, jugador)
			if ReglasVida.Vigente(v, op) then
				fallar("Error")
			else
				fin(false, "Error")
			end
		end
	end)
end

-- La operación lógica `carga` venció: falla una sola vez, avisa a quien la
-- pidió (reembolsos) y deja al jugador caído con recuperación. Su
-- invocación física, si sigue pendiente, NO se suelta.
local function vencer(self: Coordinador, jugador: any, v: Vida, carga: Operacion, t: number)
	self.Metricas.Vencidas += 1
	ReglasVida.Fallar(v, carga, t, self.Cfg)
	local f = self.Fisicas[jugador]
	if f and f.Operacion == carga.Id then
		f.Cancelada = true
	end
	registrar(self, "TimeoutLogico", {
		Operacion = carga.Id,
		Tipo = carga.Tipo,
		FisicaPendiente = f ~= nil and f.Pendiente,
	}, jugador)
	local fin = self.Fines[carga]
	if fin then
		fin(false, "Tiempo")
	else
		publicar(self, jugador, v)
	end
end

-- Pide una carga. Devuelve si arrancó y, si no, el motivo.
function CoordinadorVida.Cargar(
	self: Coordinador,
	jugador: any,
	tipo: ReglasVida.TipoCarga,
	opciones: Opciones?,
	token: string?
): (boolean, string?)
	local v = self.Vidas[jugador]
	if not v then
		return false, "Desconectado"
	end
	-- Single-flight físico: mientras una LoadCharacterAsync no vuelva (o se
	-- esté reconciliando lo que creó), no empieza otra. Sin techo de tiempo:
	-- que la operación haya vencido no significa que la llamada a Roblox haya
	-- terminado.
	if self:FisicaPendiente(jugador) or self.Reconciliando[jugador] then
		self.Metricas.CargasRechazadas += 1
		local f = self.Fisicas[jugador]
		if f then
			f.Rechazos += 1
			if f.Rechazos == 1 then
				registrar(self, "CargaRechazada", { Tipo = tipo, Motivo = "Ocupado", Invocacion = f.Id }, jugador)
			end
		end
		return false, "Ocupado"
	end
	-- Una operación lógica vencida que todavía no cerró el pulso se cierra
	-- acá, con su resultado (nunca queda sin avisar al reemplazarla).
	local t = self.Deps.Ahora()
	local vieja = v.Carga
	if vieja and vieja.Hasta <= t then
		vencer(self, jugador, v, vieja, t)
	end
	local op, motivo = ReglasVida.TomarCarga(v, tipo, t, self.Cfg, token)
	if not op then
		return false, motivo
	end
	registrar(self, "OperacionLogicaIniciada", { Operacion = op.Id, Tipo = tipo, Hasta = op.Hasta }, jugador)
	publicar(self, jugador, v)
	correr(self, jugador, v, op, opciones)
	return true, nil
end

-- El perfil cargó: primera aparición (los disparadores repetidos no hacen
-- dos, TomarCarga solo acepta SinPersonaje).
function CoordinadorVida.PerfilListo(self: Coordinador, jugador: any): boolean
	if not self.Vidas[jugador] then
		return false
	end
	self.Listos[jugador] = true
	registrar(self, "PrimeraAparicionSolicitada", {}, jugador)
	return (self:Cargar(jugador, "Primera"))
end

-- Murió el personaje `personaje`. `actual` = el personaje vigente del
-- jugador ahora: un evento de un personaje anterior se descarta.
function CoordinadorVida.Morir(self: Coordinador, jugador: any, personaje: any, actual: any, caida: Caida): boolean
	local v = self.Vidas[jugador]
	if not v or personaje == nil or personaje ~= actual then
		return false
	end
	local pol = self.Deps.Politica(jugador) or ReglasVida.PoliticaNormal(self.Cfg)
	caida.Personaje = personaje
	if not ReglasVida.Morir(v, caida, self.Deps.Ahora(), pol, self.Cfg) then
		return false
	end
	registrar(self, "MuerteRegistrada", { DeathId = caida.DeathId, Generacion = caida.Generacion }, jugador)
	publicar(self, jugador, v)
	return true
end

-- Resurrección con la reserva `token` de la caída vigente.
function CoordinadorVida.Revivir(
	self: Coordinador,
	jugador: any,
	caida: Caida,
	token: string,
	opciones: Opciones?
): (boolean, string?)
	local v = self.Vidas[jugador]
	if not v or v.Caida ~= caida then
		return false, "OtraMuerte"
	end
	return self:Cargar(jugador, "Revivir", opciones, token)
end

-- «Reaparecer ahora» (pedido del cliente, ya con frecuencia limitada).
function CoordinadorVida.Voluntaria(self: Coordinador, jugador: any): (boolean, string?)
	local ok, motivo = self:Cargar(jugador, "Voluntaria")
	if ok then
		-- Solo las aceptadas: un cliente que insiste no llena el registro.
		registrar(self, "ReaparicionSolicitada", {}, jugador)
	end
	return ok, motivo
end

-- Admin, anticheat, inicio de partida: reaparece aunque esté vivo. Sin el
-- perfil cargado no hay personaje (la primera aparición lo espera).
function CoordinadorVida.Forzar(self: Coordinador, jugador: any, opciones: Opciones?): (boolean, string?)
	local v = self.Vidas[jugador]
	if v and v.Estado == "SinPersonaje" and not self.Listos[jugador] then
		return false, "SinPerfil"
	end
	return self:Cargar(jugador, "Forzada", opciones)
end

-- Cancela la reserva de la caída vigente (su reanimador ya no puede
-- terminarla). No toca la invocación física ni la operación en curso.
function CoordinadorVida.CancelarReserva(self: Coordinador, jugador: any, motivo: string): ReglasVida.Anulacion?
	local v = self.Vidas[jugador]
	if not v then
		return nil
	end
	local a = ReglasVida.CancelarReserva(v)
	if a then
		registrar(self, "ReservaCancelada", { DeathId = a.DeathId, Motivo = motivo }, jugador)
		publicar(self, jugador, v)
	end
	return a
end

-- La instancia `instancia` quedó derrotada: su muerte deja de ser
-- resucitable y reaparece en `segundos`. Una resurrección que ya cargaba el
-- personaje no se cancela con otra carga: queda invalidada y su validación
-- final la rechaza (resultado una vez, reembolso de quien la pidió).
function CoordinadorVida.AnularResurreccion(
	self: Coordinador,
	jugador: any,
	instancia: string,
	segundos: number
): ReglasVida.Anulacion?
	local v = self.Vidas[jugador]
	if not v then
		return nil
	end
	local a = ReglasVida.AnularResurreccion(v, instancia, self.Deps.Ahora(), segundos)
	if a then
		registrar(self, "ResurreccionAnulada", {
			DeathId = a.DeathId,
			Instancia = instancia,
			Reserva = a.Token ~= nil,
			EnCurso = a.EnCurso,
			FisicaPendiente = self:FisicaPendiente(jugador),
		}, jugador)
		publicar(self, jugador, v)
	end
	return a
end

function CoordinadorVida.Acortar(self: Coordinador, jugador: any, segundos: number)
	local v = self.Vidas[jugador]
	if v then
		ReglasVida.Acortar(v, self.Deps.Ahora(), segundos)
		publicar(self, jugador, v)
	end
end

-- Apareció un personaje sin pasar por acá: solo cuenta si no hay carga
-- lógica ni física en curso (con una física pendiente, la reconciliación de
-- esa invocación decide cuando vuelva).
function CoordinadorVida.AparicionExterna(self: Coordinador, jugador: any, vivo: boolean): boolean
	local v = self.Vidas[jugador]
	if not v or self:Ocupado(jugador) then
		return false
	end
	local ok = ReglasVida.AparicionExterna(v, vivo, self.Deps.Ahora(), self.Cfg)
	if ok then
		self.Metricas.AparicionesExternas += 1
		registrar(self, "AparicionExterna", { Vivo = vivo }, jugador)
		publicar(self, jugador, v)
	end
	return ok
end

-- Estado del registro de incidentes: "Normal", "IncidenteActivo" o
-- "Estabilizando" (pocas colgadas, observando antes de cerrar).
function CoordinadorVida.EstadoIncidente(self: Coordinador): string
	local inc = self.Incidente
	if not inc then
		return "Normal"
	end
	return if inc.CalmaDesde ~= nil then "Estabilizando" else "IncidenteActivo"
end

-- Abre, sigue, observa o cierra el episodio de plataforma caída según
-- cuántas cargas hay colgadas ahora. El inicio y el fin se registran una sola
-- vez; mientras sigue (también en observación), un diagnóstico cada
-- `DiagnosticoIncidente` s. Devuelve el episodio abierto (o nil).
local function actualizarIncidente(self: Coordinador, colgadas: number, t: number): Incidente?
	local m = self.Metricas
	local inc = self.Incidente
	if colgadas > self.Cfg.MaxColgadasParaExpulsar then
		if not inc then
			self.SiguienteIncidente += 1
			local nuevo: Incidente = {
				Id = self.SiguienteIncidente,
				Inicio = t,
				UltimoDiagnostico = t,
				Afectadas = {},
				Afectados = 0,
				MaxColgadas = colgadas,
				CalmaDesde = nil,
				Reactivaciones = 0,
			}
			self.Incidente = nuevo
			m.IncidentesIniciados += 1
			registrar(self, "IncidentePlataformaIniciado", { Incidente = nuevo.Id, Colgadas = colgadas })
			return nuevo
		end
		inc.MaxColgadas = math.max(inc.MaxColgadas, colgadas)
		if inc.CalmaDesde ~= nil then
			-- Volvió a pasar el umbral durante la observación: el mismo episodio
			-- (sin otra apertura ni otro evento: solo se cuenta).
			inc.CalmaDesde = nil
			inc.Reactivaciones += 1
		end
	elseif inc then
		if inc.CalmaDesde == nil then
			inc.CalmaDesde = t
		end
	end
	if not inc then
		return nil
	end
	local calma = inc.CalmaDesde
	if calma == nil or t - calma < self.Cfg.EstabilidadIncidente then
		if t - inc.UltimoDiagnostico >= self.Cfg.DiagnosticoIncidente then
			inc.UltimoDiagnostico = t
			registrar(self, "IncidentePlataformaPersiste", {
				Incidente = inc.Id,
				Colgadas = colgadas,
				Duracion = t - inc.Inicio,
				Afectados = inc.Afectados,
				Estabilizando = calma ~= nil,
			})
		end
		return inc
	end
	do
		-- Pocas colgadas durante `EstabilidadIncidente` s seguidos: se cierra.
		self.Incidente = nil
		m.IncidentesResueltos += 1
		self.UltimoIncidente = {
			Id = inc.Id,
			Inicio = inc.Inicio,
			Fin = t,
			Afectados = inc.Afectados,
			MaxColgadas = inc.MaxColgadas,
		}
		registrar(self, "IncidentePlataformaResuelto", {
			Incidente = inc.Id,
			Colgadas = colgadas,
			Duracion = t - inc.Inicio,
			Afectados = inc.Afectados,
			MaxColgadas = inc.MaxColgadas,
			Reactivaciones = inc.Reactivaciones,
		})
	end
	return nil
end

-- Pulso del servidor: vencimientos lógicos, cargas físicas colgadas,
-- vencimientos de la ventana y reintentos de la primera aparición. Cada
-- jugador por separado y protegido: un error con uno no deja a los demás sin
-- pulso.
function CoordinadorVida.Pulso(self: Coordinador)
	local t = self.Deps.Ahora()
	local m = self.Metricas
	-- Cargas colgadas en todo el servidor: si son muchas a la vez, la que
	-- falla es la plataforma y no se expulsa a nadie (un solo episodio).
	local colgadas, masVieja = 0, 0
	for _, f in self.Fisicas do
		if f.Pendiente then
			local edad = t - f.Inicio
			masVieja = math.max(masVieja, edad)
			if edad >= self.Cfg.CargaIrrecuperable then
				colgadas += 1
			end
		end
	end
	m.DuracionMaxColgada = math.max(m.DuracionMaxColgada, masVieja)
	local incidente = actualizarIncidente(self, colgadas, t)
	for jugador, v in self.Vidas do
		local err: any = nil
		local ok = xpcall(function()
			local carga = v.Carga
			if carga and carga.Hasta <= t then
				vencer(self, jugador, v, carga, t)
			end
			local f = self.Fisicas[jugador]
			if f and f.Pendiente then
				-- Una llamada que no vuelve: después de `CargaIrrecuperable` se
				-- pide recuperar la sesión, una sola vez. Mientras tanto, nada
				-- de cargas nuevas (eso es lo que no se negocia).
				local colgada = t - f.Inicio >= self.Cfg.CargaIrrecuperable
				-- Protegida: cualquier colgada con el episodio activo; en
				-- observación, solo las que ya eran del episodio.
				local protegida = incidente ~= nil
					and (incidente.CalmaDesde == nil or incidente.Afectadas[f.Id] == true)
				if colgada and incidente and protegida then
					-- Dentro de un episodio: se anota una sola vez por invocación
					-- y no se expulsa (el bloqueo físico sigue).
					if not incidente.Afectadas[f.Id] then
						incidente.Afectadas[f.Id] = true
						incidente.Afectados += 1
						m.JugadoresAfectados += 1
						if not f.Avisada then
							m.ExpulsionesEvitadas += 1
						end
						registrar(self, "IncidenteAfectado", {
							Incidente = incidente.Id,
							Invocacion = f.Id,
							Duracion = t - f.Inicio,
						}, jugador)
					end
				elseif colgada and not f.Avisada then
					f.Avisada = true
					m.ExpulsionesSolicitadas += 1
					registrar(self, "SesionIrrecuperable", { Invocacion = f.Id, Duracion = t - f.Inicio }, jugador)
					local fn = self.Deps.SesionIrrecuperable
					if fn then
						pcall(fn, jugador, { Invocacion = f.Id, Duracion = t - f.Inicio })
					end
				end
				return
			end
			if self.Reconciliando[jugador] then
				return
			end
			if v.Estado == "Caido" and ReglasVida.Motivo(v, "Vencimiento", t, self.Cfg) == nil then
				self:Cargar(jugador, "Vencimiento")
			elseif v.Estado == "SinPersonaje" and self.Listos[jugador] and t >= v.Reintento then
				self.Metricas.Reintentos += 1
				self:Cargar(jugador, "Primera")
			end
		end, function(e: any)
			err = e
		end)
		if not ok then
			self.Metricas.ErroresPulso += 1
			registrar(self, "ErrorEnPulso", { Error = tostring(err) }, jugador)
		end
	end
end

return CoordinadorVida
