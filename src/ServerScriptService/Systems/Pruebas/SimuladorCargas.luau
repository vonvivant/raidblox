--!strict
-- SimuladorCargas: herramienta de pruebas SOLO de Roblox Studio para simular
-- cargas de personaje lentas, colgadas o fallidas (docs/combate.md,
-- «Simulador de cargas lentas»). Lógica pura: Studio, reloj, espera y
-- conexión llegan inyectados (tests/simulador-cargas.spec.luau).
--
-- Qué hace: envuelve la función que llama a LoadCharacterAsync. Con un
-- escenario programado para un jugador, ANTES de la llamada real espera
-- (Retraso), no vuelve hasta que se lo libera (Colgada), lanza un error
-- (Excepcion) o devuelve una carga fallida sin llamar a Roblox (Falla).
-- Para el coordinador es exactamente una invocación física lenta: su marca
-- cubre toda la llamada envuelta.
--
-- Qué NO hace: no reproduce un bloqueo interno de Roblox. La latencia
-- simulada está alrededor de la llamada, no adentro: sirve para probar el
-- coordinador (single-flight, timeout lógico, reconciliación, incidentes),
-- no el servicio de avatares.
--
-- Aislamiento de producción:
--   * Vive en ServerScriptService (nunca se replica al cliente).
--   * Sin remotes: se arma solo desde la barra de comandos de Studio, por el
--     BindableFunction de DebugStudio, que en un servidor publicado no existe.
--   * `EsStudio()` (RunService:IsStudio()) se mira al programar, al envolver
--     cada llamada y al anotar: fuera de Studio la envoltura llama a la
--     función real directamente, sin esperar, sin fallar y sin anotar nada.

local SimuladorCargas = {}
SimuladorCargas.__index = SimuladorCargas

export type Modo = "Retraso" | "Colgada" | "Excepcion" | "Falla"

local MODOS: { [string]: boolean } = { Retraso = true, Colgada = true, Excepcion = true, Falla = true }
SimuladorCargas.Modos = MODOS

-- Escenarios listos (docs/combate.md, guion de Studio).
SimuladorCargas.Preajustes = {
	["10"] = { Modo = "Retraso", Segundos = 10 },
	["26"] = { Modo = "Retraso", Segundos = 26 },
	["49"] = { Modo = "Retraso", Segundos = 49 },
	["51"] = { Modo = "Retraso", Segundos = 51 },
	["80"] = { Modo = "Retraso", Segundos = 80 },
	["95"] = { Modo = "Retraso", Segundos = 95 }, -- supera CargaIrrecuperable (90)
	Tardia = { Modo = "Retraso", Segundos = 30 }, -- vuelve después del timeout lógico (25)
	Colgada = { Modo = "Colgada", Segundos = 0 },
	Excepcion = { Modo = "Excepcion", Segundos = 0 },
	Falla = { Modo = "Falla", Segundos = 0 },
}

local SEGUNDOS_MAX = 600
local VECES_MAX = 20
local REGISTRO_MAX = 200
local MUESTRA_BLOQUEO = 5

export type Escenario = { Modo: Modo, Segundos: number, Veces: number }

export type Contexto = {
	EsStudio: () -> boolean,
	Ahora: () -> number,
	Esperar: (segundos: number) -> (),
	Conectado: (jugador: any) -> boolean,
	-- Opcionales: el coordinador real, para el informe.
	FisicaPendiente: ((jugador: any) -> boolean)?,
	EstadoDe: ((jugador: any) -> string)?,
}

export type Entrada = { T: number, Evento: string, Datos: { [string]: any } }

export type Simulador = typeof(setmetatable(
	{} :: {
		Ctx: Contexto,
		Programados: { [any]: Escenario },
		Liberados: { [any]: boolean },
		Observados: { [any]: boolean },
		EnVuelo: { [any]: number },
		MaxPorJugador: { [any]: number },
		MaxSimultaneas: number,
		Registro: { [any]: { Entrada } },
		Inicio: { [any]: number },
	},
	SimuladorCargas
))

function SimuladorCargas.Nuevo(ctx: Contexto): Simulador
	return setmetatable({
		Ctx = ctx,
		Programados = {},
		Liberados = {},
		Observados = {},
		EnVuelo = {},
		MaxPorJugador = {},
		MaxSimultaneas = 0,
		Registro = {},
		Inicio = {},
	}, SimuladorCargas)
end

local function anotar(self: Simulador, jugador: any, evento: string, datos: { [string]: any })
	local r = self.Registro[jugador]
	if not r then
		r = {}
		self.Registro[jugador] = r
	end
	table.insert(r, { T = self.Ctx.Ahora(), Evento = evento, Datos = datos })
	if #r > REGISTRO_MAX then
		table.remove(r, 1)
	end
end

-- Programa las próximas `veces` cargas del jugador. Solo en Studio.
function SimuladorCargas.Programar(
	self: Simulador,
	jugador: any,
	modo: unknown,
	segundos: unknown,
	veces: unknown
): (boolean, string?)
	if not self.Ctx.EsStudio() then
		return false, "SoloStudio"
	end
	if typeof(modo) ~= "string" or not MODOS[modo] then
		return false, "Modo"
	end
	local s = if typeof(segundos) == "number" then segundos else 0
	if s ~= s or s < 0 or s > SEGUNDOS_MAX then
		return false, "Segundos"
	end
	local n = if typeof(veces) == "number" then math.floor(veces) else 1
	if n ~= n or n < 1 or n > VECES_MAX then
		return false, "Veces"
	end
	self.Programados[jugador] = { Modo = modo :: Modo, Segundos = s, Veces = n }
	self.Liberados[jugador] = nil
	self.Observados[jugador] = true
	if not self.Inicio[jugador] then
		self.Inicio[jugador] = self.Ctx.Ahora()
	end
	anotar(self, jugador, "EscenarioProgramado", { Modo = modo, Segundos = s, Veces = n })
	return true, nil
end

-- Una carga Colgada vuelve (y hace la llamada real: resultado tardío).
function SimuladorCargas.Liberar(self: Simulador, jugador: any): boolean
	if not self.Ctx.EsStudio() then
		return false
	end
	self.Liberados[jugador] = true
	anotar(self, jugador, "LiberacionPedida", {})
	return true
end

-- Deja de simular y de observar (nil = todos). Una Colgada en curso se libera.
function SimuladorCargas.Apagar(self: Simulador, jugador: any?)
	local lista: { any } = {}
	if jugador ~= nil then
		table.insert(lista, jugador)
	else
		for j in self.Observados do
			table.insert(lista, j)
		end
		for j in self.Programados do
			table.insert(lista, j)
		end
	end
	for _, j in lista do
		self.Programados[j] = nil
		self.Observados[j] = nil
		if (self.EnVuelo[j] or 0) > 0 then
			self.Liberados[j] = true
		end
	end
end

-- El jugador salió: no se retiene nada suyo (salvo la llamada en curso, que
-- termina sola al ver que se desconectó).
function SimuladorCargas.Olvidar(self: Simulador, jugador: any)
	self.Programados[jugador] = nil
	self.Observados[jugador] = nil
	self.Registro[jugador] = nil
	self.Inicio[jugador] = nil
	self.MaxPorJugador[jugador] = nil
	if (self.EnVuelo[jugador] or 0) == 0 then
		self.EnVuelo[jugador] = nil
		self.Liberados[jugador] = nil
	end
end

-- Eventos del coordinador para el informe (solo de jugadores observados).
function SimuladorCargas.Observar(self: Simulador, evento: string, datos: { [string]: any }, jugador: any)
	if jugador == nil or not self.Observados[jugador] or not self.Ctx.EsStudio() then
		return
	end
	anotar(self, jugador, evento, table.clone(datos))
end

local function tomar(self: Simulador, jugador: any): Escenario?
	local esc = self.Programados[jugador]
	if not esc then
		return nil
	end
	esc.Veces -= 1
	if esc.Veces <= 0 then
		self.Programados[jugador] = nil
	end
	return esc
end

local function muestra(self: Simulador, jugador: any, proxima: number): number
	local t = self.Ctx.Ahora()
	if t < proxima then
		return proxima
	end
	local fp = self.Ctx.FisicaPendiente
	anotar(self, jugador, "BloqueoFisicoVigente", { Pendiente = if fp then fp(jugador) else nil })
	return t + MUESTRA_BLOQUEO
end

-- Aplica el escenario antes de la llamada real. Devuelve false si la carga
-- no tiene que llamar a Roblox (falla simulada o el jugador ya se fue).
local function aplicar(self: Simulador, jugador: any, esc: Escenario): boolean
	local ctx = self.Ctx
	if esc.Modo == "Excepcion" then
		error("SimuladorCargas: excepción controlada", 0)
	elseif esc.Modo == "Falla" then
		return false
	end
	local proxima = ctx.Ahora() + MUESTRA_BLOQUEO
	if esc.Modo == "Retraso" then
		local fin = ctx.Ahora() + esc.Segundos
		while ctx.Ahora() < fin and ctx.Conectado(jugador) do
			ctx.Esperar(math.min(0.5, fin - ctx.Ahora()))
			proxima = muestra(self, jugador, proxima)
		end
	else -- Colgada: hasta que se la libere o el jugador se vaya
		while not self.Liberados[jugador] and ctx.Conectado(jugador) do
			ctx.Esperar(0.5)
			proxima = muestra(self, jugador, proxima)
		end
		self.Liberados[jugador] = nil
	end
	return ctx.Conectado(jugador)
end

-- La función que el coordinador usa como Deps.CargarPersonaje. Fuera de
-- Studio es la función real, sin nada en el medio.
function SimuladorCargas.Envolver(
	self: Simulador,
	real: (jugador: any) -> (boolean, any)
): (jugador: any) -> (boolean, any)
	return function(jugador: any): (boolean, any)
		if not self.Ctx.EsStudio() then
			return real(jugador)
		end
		local esc = tomar(self, jugador)
		local observado = self.Observados[jugador] == true
		local enVuelo = (self.EnVuelo[jugador] or 0) + 1
		self.EnVuelo[jugador] = enVuelo
		self.MaxPorJugador[jugador] = math.max(self.MaxPorJugador[jugador] or 0, enVuelo)
		self.MaxSimultaneas = math.max(self.MaxSimultaneas, enVuelo)
		if observado then
			anotar(self, jugador, "InvocacionFisicaInicio", {
				Modo = if esc then esc.Modo else "Real",
				Segundos = if esc then esc.Segundos else 0,
				Simultaneas = enVuelo,
			})
		end
		local ok, personaje = false, nil
		local err: any = nil
		local sano = xpcall(function()
			if esc and not aplicar(self, jugador, esc) then
				ok, personaje = false, nil
				return
			end
			ok, personaje = real(jugador)
		end, function(e: any)
			err = e
		end)
		local resto = math.max(0, (self.EnVuelo[jugador] or 1) - 1)
		if resto == 0 and not self.Observados[jugador] and not self.Programados[jugador] then
			-- Nadie lo mira ya (salió o se apagó): no queda nada suyo.
			self.EnVuelo[jugador] = nil
			self.Liberados[jugador] = nil
		else
			self.EnVuelo[jugador] = resto
		end
		if observado and self.Observados[jugador] then
			anotar(self, jugador, "InvocacionFisicaFin", {
				Ok = sano and ok,
				Error = if sano then nil else tostring(err),
			})
		end
		if not sano then
			error(err, 0)
		end
		return ok, personaje
	end
end

-- Registro legible de un jugador: tiempos relativos al primer escenario,
-- cuántas cargas físicas hubo a la vez como máximo y el estado final.
function SimuladorCargas.Informe(self: Simulador, jugador: any): { Lineas: { string }, MaxSimultaneas: number }
	local lineas: { string } = {}
	local t0 = self.Inicio[jugador] or 0
	local registro: { Entrada } = self.Registro[jugador] or {}
	for _, e in registro do
		local partes: { string } = {}
		for k, v in e.Datos do
			table.insert(partes, `{k}={tostring(v)}`)
		end
		table.sort(partes)
		table.insert(lineas, string.format("%8.2f  %s  %s", e.T - t0, e.Evento, table.concat(partes, " ")))
	end
	local maximo = self.MaxPorJugador[jugador] or 0
	local fp = self.Ctx.FisicaPendiente
	local estado = self.Ctx.EstadoDe
	table.insert(lineas, `Máximo de cargas físicas simultáneas: {maximo} (invariante: 1)`)
	table.insert(lineas, `Física pendiente ahora: {if fp then tostring(fp(jugador)) else "?"}`)
	table.insert(lineas, `Estado final: {if estado then estado(jugador) else "?"}`)
	return { Lineas = lineas, MaxSimultaneas = maximo }
end

return SimuladorCargas
