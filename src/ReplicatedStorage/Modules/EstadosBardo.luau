--!strict
-- EstadosBardo: el estado PURO de los buffs y debuffs del Bardo y Bufón en
-- un receptor. Sin Roblox: el reloj entra por parámetro (el servidor pasa
-- Workspace:GetServerTimeNow(); las pruebas, un reloj simulado). Lo usa
-- BardoBufonManager; lo prueban tests/bardo-estados.spec.luau.
--
-- Reglas (docs/bardo-bufon.md §3):
--   * Un buff es una entrada por (SkillId, fuente). La misma habilidad de la
--     misma fuente REFRESCA (vence a t + duración del nuevo lanzamiento), no
--     agrega una copia.
--   * Vigente mientras `Hasta > t`: a los 120,00 s exactos ya venció.
--   * Agregado de un eje: por SkillId cuenta SOLO la entrada más potente
--     (varios Bardos con la misma habilidad no se suman); habilidades
--     distintas se SUMAN; el total se corta en el tope del eje. Sin tope
--     declarado, el eje vale 0 (falla cerrado). Determinista: no depende del
--     orden de aplicación ni de vencimiento.
--   * Escudos: uno por SkillId (otro Bardo lo renueva al mayor de los dos),
--     con su escuela; absorbe solo daño de esa escuela.
--   * Regeneración: un calendario por SkillId; refrescar extiende el final y
--     conserva el próximo tick (no regala ticks ni los adelanta).
--   * Debuffs: uno por SkillId (anti-stack); reaplicar renueva, no suma.

local EstadosBardo = {}

export type Entrada = {
	SkillId: string,
	Fuente: string,
	Desde: number,
	Hasta: number,
	Potencia: number, -- multiplica los valores de la ficha (1 = los de la I.3A)
}

export type Escudo = {
	SkillId: string,
	Fuente: string,
	Escuela: string,
	Restante: number,
	Hasta: number,
}

export type Regen = {
	SkillId: string,
	Fuente: string,
	Siguiente: number,
	Hasta: number,
	Intervalo: number,
}

export type Debuff = {
	SkillId: string,
	Fuente: string,
	Hasta: number,
	Magnitud: number,
	-- Un segundo número propio de la habilidad (el factor de curas del
	-- Banquete del Bufón). 1 por defecto.
	Extra: number,
}

export type Estado = {
	Buffs: { [string]: Entrada }, -- clave SkillId#Fuente
	Escudos: { [string]: Escudo }, -- clave SkillId
	Regens: { [string]: Regen }, -- clave SkillId
	Debuffs: { [string]: Debuff }, -- clave SkillId
}

-- Tabla de valores por habilidad: ejes[SkillId][Eje] = valor.
export type Ejes = { [string]: { [string]: number }? }

-- Reusada por las funciones de agregado: no ceden el hilo.
local mejores: { [string]: number } = {}
local ordenEscudos: { Escudo } = {}

function EstadosBardo.Nuevo(): Estado
	return { Buffs = {}, Escudos = {}, Regens = {}, Debuffs = {} }
end

function EstadosBardo.Clave(skillId: string, fuente: string): string
	return `{skillId}#{fuente}`
end

local function finito(x: number): boolean
	return x == x and x > -math.huge and x < math.huge
end

-- Aplica (o refresca) un buff. Devuelve la entrada y si era nueva.
function EstadosBardo.AplicarBuff(
	e: Estado,
	skillId: string,
	fuente: string,
	t: number,
	duracion: number,
	potencia: number?
): (Entrada, boolean)
	assert(finito(t) and finito(duracion) and duracion > 0, "tiempo o duración inválidos")
	local p = potencia or 1
	assert(finito(p) and p > 0, "potencia inválida")
	local clave = EstadosBardo.Clave(skillId, fuente)
	local existente = e.Buffs[clave]
	if existente and existente.Hasta > t then
		existente.Desde = t
		existente.Hasta = t + duracion
		existente.Potencia = p
		return existente, false
	end
	local nueva: Entrada = { SkillId = skillId, Fuente = fuente, Desde = t, Hasta = t + duracion, Potencia = p }
	e.Buffs[clave] = nueva
	return nueva, true
end

function EstadosBardo.Vigente(entrada: { Hasta: number }, t: number): boolean
	return entrada.Hasta > t
end

-- Saca lo vencido. Devuelve los buffs que vencieron (para recalcular lo que
-- dependía de ellos, como la vida máxima).
function EstadosBardo.Purgar(e: Estado, t: number): { Entrada }
	local vencidos: { Entrada } = {}
	for clave, b in e.Buffs do
		if b.Hasta <= t then
			e.Buffs[clave] = nil
			table.insert(vencidos, b)
		end
	end
	for clave, s in e.Escudos do
		if s.Hasta <= t or s.Restante <= 0 then
			e.Escudos[clave] = nil
		end
	end
	for clave, r in e.Regens do
		if r.Siguiente > r.Hasta then
			e.Regens[clave] = nil
		end
	end
	for clave, d in e.Debuffs do
		if d.Hasta <= t then
			e.Debuffs[clave] = nil
		end
	end
	return vencidos
end

-- Valor agregado de un eje: máximo por SkillId, suma entre SkillIds, tope.
function EstadosBardo.Eje(e: Estado, t: number, eje: string, ejes: Ejes, topes: { [string]: number }): number
	local tope = topes[eje]
	if tope == nil then
		return 0
	end
	table.clear(mejores)
	local alguno = false
	for _, b in e.Buffs do
		if b.Hasta > t then
			local tabla = ejes[b.SkillId]
			local valor = if tabla then tabla[eje] else nil
			if valor then
				local v = valor * b.Potencia
				local previo = mejores[b.SkillId]
				if previo == nil or v > previo then
					mejores[b.SkillId] = v
					alguno = true
				end
			end
		end
	end
	if not alguno then
		return 0
	end
	local total = 0
	for _, v in mejores do
		total += v
	end
	return math.clamp(total, -tope, tope)
end

-- ¿Qué habilidades están activas y hasta cuándo? (la mayor de sus fuentes)
function EstadosBardo.Activos(e: Estado, t: number): { [string]: number }
	local salida: { [string]: number } = {}
	for _, b in e.Buffs do
		if b.Hasta > t and b.Hasta > (salida[b.SkillId] or 0) then
			salida[b.SkillId] = b.Hasta
		end
	end
	return salida
end

function EstadosBardo.CantidadBuffs(e: Estado): number
	local n = 0
	for _ in e.Buffs do
		n += 1
	end
	return n
end

------------------------------------------------------------------------
-- Escudos por escuela
------------------------------------------------------------------------

function EstadosBardo.DarEscudo(
	e: Estado,
	skillId: string,
	fuente: string,
	escuela: string,
	cantidad: number,
	t: number,
	duracion: number
): Escudo
	assert(finito(cantidad) and cantidad >= 0, "cantidad inválida")
	local previo = e.Escudos[skillId]
	local restante = math.floor(cantidad)
	if previo and previo.Hasta > t and previo.Restante > restante then
		restante = previo.Restante
	end
	local s: Escudo =
		{ SkillId = skillId, Fuente = fuente, Escuela = escuela, Restante = restante, Hasta = t + duracion }
	e.Escudos[skillId] = s
	return s
end

-- Absorbe de `cantidad` con los escudos vigentes de esa escuela (primero el
-- que vence antes). Devuelve lo absorbido. Nunca toca la otra escuela.
function EstadosBardo.Absorber(e: Estado, escuela: string, cantidad: number, t: number): number
	if cantidad <= 0 then
		return 0
	end
	table.clear(ordenEscudos)
	for _, s in e.Escudos do
		if s.Escuela == escuela and s.Hasta > t and s.Restante > 0 then
			table.insert(ordenEscudos, s)
		end
	end
	if #ordenEscudos == 0 then
		return 0
	end
	table.sort(ordenEscudos, function(a: Escudo, b: Escudo): boolean
		if a.Hasta ~= b.Hasta then
			return a.Hasta < b.Hasta
		end
		return a.SkillId < b.SkillId
	end)
	local absorbido = 0
	local queda = cantidad
	for _, s in ordenEscudos do
		local toma = math.min(s.Restante, queda)
		s.Restante -= toma
		queda -= toma
		absorbido += toma
		if queda <= 0 then
			break
		end
	end
	table.clear(ordenEscudos)
	return absorbido
end

function EstadosBardo.EscudoTotal(e: Estado, escuela: string, t: number): number
	local total = 0
	for _, s in e.Escudos do
		if s.Escuela == escuela and s.Hasta > t then
			total += s.Restante
		end
	end
	return total
end

------------------------------------------------------------------------
-- Regeneración por ticks
------------------------------------------------------------------------

function EstadosBardo.ProgramarRegen(
	e: Estado,
	skillId: string,
	fuente: string,
	t: number,
	duracion: number,
	intervalo: number
): Regen
	assert(finito(intervalo) and intervalo > 0, "intervalo inválido")
	local r = e.Regens[skillId]
	if r and r.Siguiente <= r.Hasta then
		r.Hasta = t + duracion
		r.Fuente = fuente
		return r
	end
	local nueva: Regen =
		{ SkillId = skillId, Fuente = fuente, Siguiente = t + intervalo, Hasta = t + duracion, Intervalo = intervalo }
	e.Regens[skillId] = nueva
	return nueva
end

-- Cuántos ticks tocan hasta `t` para cada regeneración (y avanza su
-- calendario). Un tick nunca sale antes de su hora; un servidor lento los
-- entrega tarde, no de más: el total por aplicación es duración/intervalo.
function EstadosBardo.TicksRegen(e: Estado, t: number): { [string]: number }
	local salida: { [string]: number } = {}
	for id, r in e.Regens do
		local n = 0
		while r.Siguiente <= t and r.Siguiente <= r.Hasta do
			n += 1
			r.Siguiente += r.Intervalo
		end
		if n > 0 then
			salida[id] = n
		end
		if r.Siguiente > r.Hasta then
			e.Regens[id] = nil
		end
	end
	return salida
end

------------------------------------------------------------------------
-- Debuffs del Bufón
------------------------------------------------------------------------

function EstadosBardo.AplicarDebuff(
	e: Estado,
	skillId: string,
	fuente: string,
	t: number,
	duracion: number,
	magnitud: number?
): (Debuff, boolean)
	assert(finito(t) and finito(duracion) and duracion > 0, "tiempo o duración inválidos")
	local previo = e.Debuffs[skillId]
	local refrescado = previo ~= nil and previo.Hasta > t
	local d: Debuff = { SkillId = skillId, Fuente = fuente, Hasta = t + duracion, Magnitud = magnitud or 0, Extra = 1 }
	e.Debuffs[skillId] = d
	-- Segundo valor: true si reemplazó a uno vigente (refresco), false si es nuevo.
	return d, refrescado
end

function EstadosBardo.Debuff(e: Estado, skillId: string, t: number): Debuff?
	local d = e.Debuffs[skillId]
	if d and d.Hasta > t then
		return d
	end
	return nil
end

-- Lo saca si está vigente y devuelve si estaba (una sola vez: Finta).
function EstadosBardo.ConsumirDebuff(e: Estado, skillId: string, t: number): boolean
	local d = e.Debuffs[skillId]
	e.Debuffs[skillId] = nil
	return d ~= nil and d.Hasta > t
end

-- ¿Tiene algún debuff vigente de esta lista? (Corte Armónico)
function EstadosBardo.TieneAlguno(e: Estado, t: number, ids: { [string]: boolean }): boolean
	for id, d in e.Debuffs do
		if ids[id] and d.Hasta > t then
			return true
		end
	end
	return false
end

-- Suma de magnitudes de los debuffs vigentes de esta lista, con tope.
function EstadosBardo.SumaDebuffs(e: Estado, t: number, ids: { [string]: boolean }, tope: number): number
	local total = 0
	for id, d in e.Debuffs do
		if ids[id] and d.Hasta > t then
			total += d.Magnitud
		end
	end
	return math.clamp(total, -tope, tope)
end

function EstadosBardo.QuitarDebuffs(e: Estado): number
	local n = 0
	for id in e.Debuffs do
		e.Debuffs[id] = nil
		n += 1
	end
	return n
end

function EstadosBardo.Vaciar(e: Estado)
	table.clear(e.Buffs)
	table.clear(e.Escudos)
	table.clear(e.Regens)
	table.clear(e.Debuffs)
end

function EstadosBardo.Vacio(e: Estado): boolean
	return next(e.Buffs) == nil and next(e.Escudos) == nil and next(e.Regens) == nil and next(e.Debuffs) == nil
end

return EstadosBardo
