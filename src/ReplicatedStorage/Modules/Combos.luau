--!strict
-- Combos: las reglas de los puntos de combo, puras y sin red.
--
-- El servidor guarda un `Estado` por jugador y lo cambia solo con estas
-- funciones. El cliente nunca manda puntos ni los pide: los ve en un atributo
-- que el servidor escribe.
--
-- Reglas del documento maestro, todas acá:
--   * nunca negativos, nunca más que el máximo;
--   * atados a un objetivo: cambiar de objetivo los descarta (no se usa el
--     combo de un enemigo sobre otro);
--   * vencen si pasan `expiracion` segundos sin generar;
--   * consumir los deja en cero en el mismo paso, así un mismo punto no se usa
--     dos veces.

export type Estado = {
	Objetivo: any?, -- el combatiente al que están atados (identidad, no se mira adentro)
	Puntos: number,
	Ultimo: number, -- cuándo se generó el último
}

local Combos = {}

function Combos.Nuevo(): Estado
	return { Objetivo = nil, Puntos = 0, Ultimo = 0 }
end

-- Los puntos que valen sobre este objetivo ahora: cero si son de otro o
-- vencieron.
function Combos.Vigentes(e: Estado, objetivo: any, ahora: number, expiracion: number): number
	if e.Puntos <= 0 or e.Objetivo ~= objetivo or ahora - e.Ultimo > expiracion then
		return 0
	end
	return e.Puntos
end

-- Suma puntos sobre un objetivo. Si eran de otro o vencieron, arranca de cero.
-- Devuelve cuántos quedaron.
function Combos.Sumar(
	e: Estado,
	objetivo: any,
	puntos: number,
	ahora: number,
	maximo: number,
	expiracion: number
): number
	local base = Combos.Vigentes(e, objetivo, ahora, expiracion)
	local n = math.floor(puntos)
	if n < 0 then
		n = 0
	end
	e.Objetivo = objetivo
	e.Puntos = math.clamp(base + n, 0, maximo)
	e.Ultimo = ahora
	return e.Puntos
end

-- Consume los puntos vigentes sobre el objetivo. Devuelve cuántos había y deja
-- el estado en cero en el mismo paso.
function Combos.Consumir(e: Estado, objetivo: any, ahora: number, expiracion: number): number
	local n = Combos.Vigentes(e, objetivo, ahora, expiracion)
	e.Objetivo = nil
	e.Puntos = 0
	return n
end

-- Descarta todo (murió el objetivo, cambió de clase, murió el jugador).
function Combos.Descartar(e: Estado)
	e.Objetivo = nil
	e.Puntos = 0
end

-- El multiplicador de un golpe del Asesino, sin efectos: la apertura desde el
-- sigilo y el finalizador (que además fuerza el crítico, pero solo si hay
-- puntos: sin puntos el finalizador es un golpe común).
function Combos.Multiplicador(
	desdeSigilo: boolean,
	apertura: number,
	puntos: number,
	porPunto: number?
): (number, boolean)
	local mult = if desdeSigilo then apertura else 1
	if porPunto and puntos > 0 then
		return mult * (1 + porPunto * puntos), true
	end
	return mult, false
end

return Combos
