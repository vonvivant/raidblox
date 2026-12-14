--!strict
-- CoordinadorVida: el único camino para cargar el personaje de un jugador
-- (primera aparición, resurrección, reaparición voluntaria, por vencimiento y
-- forzada). Lógica pura: los efectos de Roblox (LoadCharacterAsync, esperar
-- al combatiente, task.spawn, atributos) llegan inyectados, así se prueba la
-- concurrencia sin Studio (tests/coordinador-vida.spec.luau). Lo usa
-- Systems/Combate/Resurrecciones.
--
-- Cada carga sigue la misma secuencia:
--   1. TomarCarga (exclusión mutua por jugador + generación).
--   2. Cargar el personaje (puede ceder el hilo).
--   3. ¿Sigue vigente? Si no, el resultado se descarta (otra operación tomó
--      el turno, el jugador salió).
--   4. Esperar al combatiente del personaje nuevo.
--   5. Validación final (conectado, ese personaje, combatiente de ese
--      personaje, Humanoid vivo, misma operación, misma muerte).
--   6. Restaurar (vida, recurso, lugar), sin ceder el hilo.
--   7. Confirmar. Cualquier fallo: Fallar (suelta el permiso, recuperación).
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
	-- comprobado en ese momento.
	Comprobar: (jugador: any, personaje: any, limite: number) -> ReglasVida.Chequeo,
	-- Publica el estado al cliente (atributos).
	Publicar: (jugador: any, v: Vida) -> (),
	-- Política de muerte del lugar (Arena, Guerra): nil = la normal.
	Politica: (jugador: any) -> ReglasVida.Politica?,
}

export type Opciones = {
	-- Sin ceder el hilo, después de validar y antes de confirmar.
	Restaurar: ((personaje: any) -> ())?,
	AlTerminar: ((ok: boolean, motivo: string?) -> ())?,
}

export type Config = ReglasVida.Config & { TimeoutRegistro: number }

local CoordinadorVida = {}
CoordinadorVida.__index = CoordinadorVida

export type Coordinador = typeof(setmetatable(
	{} :: {
		Deps: Deps,
		Cfg: Config,
		Vidas: { [any]: Vida },
		Listos: { [any]: boolean },
		-- Hora en que empezó la LoadCharacterAsync que todavía no volvió.
		EnVuelo: { [any]: number },
		-- El cierre de cada operación (para cerrarla si se cuelga).
		Fines: { [Operacion]: (boolean, string?) -> () },
		Cargas: number, -- cargas confirmadas (para pruebas y diagnóstico)
	},
	CoordinadorVida
))

function CoordinadorVida.Nuevo(deps: Deps, cfg: Config): Coordinador
	return setmetatable({
		Deps = deps,
		Cfg = cfg,
		Vidas = {},
		Listos = {},
		EnVuelo = {},
		Fines = setmetatable({}, { __mode = "k" }) :: any,
		Cargas = 0,
	}, CoordinadorVida)
end

function CoordinadorVida.De(self: Coordinador, jugador: any): Vida?
	return self.Vidas[jugador]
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
-- toda operación pendiente queda obsoleta.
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
	self.EnVuelo[jugador] = nil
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

-- Corre una carga ya autorizada (`op`).
local function correr(self: Coordinador, jugador: any, v: Vida, op: Operacion, op2: Opciones?)
	local opciones: Opciones = op2 or {}
	local terminado = false
	local function fin(ok: boolean, motivo: string?)
		if terminado then
			return
		end
		terminado = true
		self.Fines[op] = nil
		publicar(self, jugador, v)
		local cb = opciones.AlTerminar
		if cb then
			cb(ok, motivo)
		end
	end
	local function fallar(motivo: string)
		ReglasVida.Fallar(v, op, self.Deps.Ahora(), self.Cfg)
		fin(false, motivo)
	end
	self.Fines[op] = fin
	self.Deps.Lanzar(function()
		local inicio = self.Deps.Ahora()
		self.EnVuelo[jugador] = inicio
		local ok, personaje = self.Deps.CargarPersonaje(jugador)
		if self.EnVuelo[jugador] == inicio then
			self.EnVuelo[jugador] = nil
		end
		if not ReglasVida.Vigente(v, op) then
			fin(false, "Obsoleta")
			return
		end
		if not ok or personaje == nil then
			fallar("Carga")
			return
		end
		local ch = self.Deps.Comprobar(jugador, personaje, self.Cfg.TimeoutRegistro)
		local motivo = ReglasVida.Validar(v, op, ch)
		if motivo then
			if motivo == "Obsoleta" then
				fin(false, motivo)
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
	end)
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
	-- Nunca dos LoadCharacterAsync a la vez para el mismo jugador, aunque la
	-- anterior haya perdido el turno: se espera a que vuelva (con un techo,
	-- para que una llamada que no vuelve nunca no lo deje atrapado).
	local enVuelo = self.EnVuelo[jugador]
	if enVuelo and self.Deps.Ahora() - enVuelo < self.Cfg.TimeoutCarga * 2 then
		return false, "Ocupado"
	end
	local op, motivo = ReglasVida.TomarCarga(v, tipo, self.Deps.Ahora(), self.Cfg, token)
	if not op then
		return false, motivo
	end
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
	if not ReglasVida.Morir(v, caida, self.Deps.Ahora(), pol, self.Cfg) then
		return false
	end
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
	return self:Cargar(jugador, "Voluntaria")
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

function CoordinadorVida.Acortar(self: Coordinador, jugador: any, segundos: number)
	local v = self.Vidas[jugador]
	if v then
		ReglasVida.Acortar(v, self.Deps.Ahora(), segundos)
		publicar(self, jugador, v)
	end
end

-- Apareció un personaje sin pasar por acá: solo cuenta si no hay carga.
function CoordinadorVida.AparicionExterna(self: Coordinador, jugador: any, vivo: boolean): boolean
	local v = self.Vidas[jugador]
	if not v then
		return false
	end
	local ok = ReglasVida.AparicionExterna(v, vivo, self.Deps.Ahora(), self.Cfg)
	if ok then
		publicar(self, jugador, v)
	end
	return ok
end

-- Pulso del servidor: vencimientos y reintentos de la primera aparición.
function CoordinadorVida.Pulso(self: Coordinador)
	local t = self.Deps.Ahora()
	for jugador, v in self.Vidas do
		local carga = v.Carga
		if carga and carga.Hasta <= t then
			-- Una carga colgada (LoadCharacterAsync que no vuelve) pierde el
			-- turno: su resultado tardío se descarta, quien la pidió recibe el
			-- fallo ahora (reembolsos) y el jugador se recupera.
			ReglasVida.Fallar(v, carga, t, self.Cfg)
			local fin = self.Fines[carga]
			if fin then
				fin(false, "Tiempo")
			else
				publicar(self, jugador, v)
			end
		end
		if v.Estado == "Caido" and ReglasVida.Motivo(v, "Vencimiento", t, self.Cfg) == nil then
			self:Cargar(jugador, "Vencimiento")
		elseif v.Estado == "SinPersonaje" and self.Listos[jugador] and t >= v.Reintento then
			self:Cargar(jugador, "Primera")
		end
	end
end

return CoordinadorVida
