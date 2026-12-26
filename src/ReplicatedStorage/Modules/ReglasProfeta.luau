--!strict
-- ReglasProfeta: las cuentas puras del Profeta (docs/profeta.md). Sin
-- servicios de Roblox: las prueba tests/profeta-reglas.spec.luau.

local ReglasProfeta = {}

local function finito(x: any): boolean
	return typeof(x) == "number" and x == x and x > -math.huge and x < math.huge
end

-- Una aplicación de bendición sobre un receptor (lo que ve la regla).
export type Aplicacion = {
	Hasta: number,
	Componentes: { [string]: number },
	-- Overlay del Avatar: multiplica la magnitud hasta `OverlayHasta`.
	Overlay: number?,
	OverlayHasta: number?,
}

-- Magnitud efectiva de una aplicación para una familia en `t` (0 si venció).
function ReglasProfeta.Magnitud(a: Aplicacion, familia: string, t: number): number
	if not finito(a.Hasta) or a.Hasta <= t then
		return 0
	end
	local m = a.Componentes[familia]
	if not finito(m) or m <= 0 then
		return 0
	end
	local o = a.Overlay
	local oh = a.OverlayHasta
	if o and oh and finito(o) and finito(oh) and oh > t then
		m *= math.clamp(o, 1, 2)
	end
	return m
end

-- La más fuerte por familia (StrongestWins): nunca se suman dos fuentes de
-- la misma familia del Profeta. Con tope opcional.
function ReglasProfeta.Familia(lista: { Aplicacion }, familia: string, t: number, tope: number?): number
	local mejor = 0
	for _, a in lista do
		local m = ReglasProfeta.Magnitud(a, familia, t)
		if m > mejor then
			mejor = m
		end
	end
	if tope and finito(tope) then
		mejor = math.min(mejor, tope)
	end
	return mejor
end

-- Pacto de la Eternidad: el vencimiento nuevo (+ `extension` de lo que le
-- queda, con tope en `tope` × la duración base desde que se aplicó). nil si ya
-- venció, si no es finito o si no cambia nada.
function ReglasProfeta.ExtenderPacto(
	hasta: number,
	t: number,
	aplicadoEn: number,
	duracionBase: number,
	extension: number,
	tope: number
): number?
	if not (finito(hasta) and finito(t) and finito(aplicadoEn) and finito(duracionBase)) then
		return nil
	end
	if hasta <= t or duracionBase <= 0 then
		return nil
	end
	local restante = hasta - t
	local nuevo =
		math.min(hasta + math.clamp(extension, 0, 1) * restante, aplicadoEn + math.max(1, tope) * duracionBase)
	if nuevo <= hasta then
		return nil
	end
	return nuevo
end

-- Factor de costo de una reducción en % (con tope; nunca gratis ni negativo).
function ReglasProfeta.FactorCosto(reduccion: number, tope: number): number
	if not finito(reduccion) or reduccion <= 0 then
		return 1
	end
	local r = math.min(reduccion, math.clamp(tope, 0, 90))
	return 1 - r / 100
end

-- Perfil del Legado: pesos de los cuatro paquetes (suman 1). Datos SIN buffs
-- temporales: ataque y poder de equipo/nivel, el rol de la clase y la amenaza.
export type DatosPerfil = {
	Ataque: number,
	Poder: number,
	Rol: string?,
	Amenaza: number?,
}

local ROLES_DEFENSIVOS = { Defensor = true, Tanque = true }

function ReglasProfeta.PerfilLegado(d: DatosPerfil, umbral: number, minimo: number): { [string]: number }
	local rol = string.lower(d.Rol or "")
	local amenaza = if finito(d.Amenaza) then d.Amenaza :: number else 1
	if ROLES_DEFENSIVOS[d.Rol or ""] or string.find(rol, "protector", 1, true) or amenaza > 1 then
		return { Defensivo = 1 }
	end
	if string.find(rol, "sanador", 1, true) or string.find(rol, "soporte", 1, true) or rol == "apoyo" then
		return { Soporte = 1 }
	end
	local a = if finito(d.Ataque) then math.max(0, d.Ataque) else 0
	local p = if finito(d.Poder) then math.max(0, d.Poder) else 0
	local total = a + p
	if total <= 0 then
		-- Sin datos: un paquete equilibrado y seguro, nunca los cuatro.
		return { Defensivo = 1 }
	end
	local f, m = a / total, p / total
	if math.abs(f - m) <= umbral and f >= minimo and m >= minimo then
		return { Fisico = 0.5, Magico = 0.5 }
	end
	if f >= m then
		return { Fisico = 1 }
	end
	return { Magico = 1 }
end

-- Mezcla los paquetes por peso: un componente compartido toma el mayor
-- ponderado (nunca dos paquetes completos).
function ReglasProfeta.Mezclar(
	pesos: { [string]: number },
	paquetes: { [string]: { [string]: number } }
): { [string]: number }
	local salida: { [string]: number } = {}
	for nombre, peso in pesos do
		local p = paquetes[nombre]
		if p and finito(peso) and peso > 0 then
			for familia, valor in p do
				local v = valor * math.clamp(peso, 0, 1)
				if v > (salida[familia] or 0) then
					salida[familia] = v
				end
			end
		end
	end
	return salida
end

-- Targeting inteligente: candidatos ya filtrados por elegibilidad.
export type Candidato = {
	Clave: any,
	Id: number, -- identificador estable (UserId)
	Falta: boolean, -- no tiene el efecto o lo tiene más débil
	Puntaje: number, -- necesidad de la ficha (0..1)
	Restante: number, -- lo que le queda al efecto (0 si no lo tiene)
	Distancia: number,
}

-- Orden reproducible: le falta > necesidad > menos restante > más cerca > Id.
function ReglasProfeta.Ordenar(lista: { Candidato }): { Candidato }
	local copia = table.clone(lista)
	table.sort(copia, function(x, y)
		if x.Falta ~= y.Falta then
			return x.Falta
		end
		if x.Puntaje ~= y.Puntaje then
			return x.Puntaje > y.Puntaje
		end
		if x.Restante ~= y.Restante then
			return x.Restante < y.Restante
		end
		if x.Distancia ~= y.Distancia then
			return x.Distancia < y.Distancia
		end
		return x.Id < y.Id
	end)
	return copia
end

-- Necesidad de cada bendición individual según el receptor.
export type DatosNecesidad = {
	Ataque: number,
	Poder: number,
	FraccionVida: number,
	Defensor: boolean,
}

function ReglasProfeta.Necesidad(id: string, d: DatosNecesidad): number
	local a = if finito(d.Ataque) then math.max(0, d.Ataque) else 0
	local p = if finito(d.Poder) then math.max(0, d.Poder) else 0
	local total = a + p
	local fisico = if total > 0 then a / total else 0.5
	local herido = 1 - math.clamp(if finito(d.FraccionVida) then d.FraccionVida else 1, 0, 1)
	local riesgo = math.clamp(herido + (if d.Defensor then 0.5 else 0), 0, 1)
	if id == "PROFETA_002" or id == "PROFETA_006" or id == "PROFETA_007" then
		return fisico
	elseif id == "PROFETA_003" then
		return 1 - fisico
	end
	return riesgo
end

return ReglasProfeta
