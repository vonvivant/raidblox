--!strict
-- Ancla: la regla pura de la gracia anclada del anti-cheat.
--
-- Cuando el servidor mueve a un jugador a propósito, el anti-cheat le da unos
-- segundos de gracia para que el salto no cuente como velocidad imposible.
-- La gracia común acepta CUALQUIER posición en esa ventana: un cliente
-- tramposo puede aprovecharla para aparecer en otro lado (detrás de una
-- pared, en una sala cerrada). La gracia anclada recuerda a dónde lo mandó el
-- servidor y solo acepta lo que se pueda caminar desde ahí.
--
-- Usada por AntiCheat.MoverAnclado (Voltereta y Retroceso del Arquero, Paso
-- Sombra y Asesinato en Cadena del Asesino). Los viajes largos (piedras,
-- portales, zonas, reaparición) siguen con la gracia común: necesitan otra
-- auditoría. Probada en tests/ancla.spec.luau.

local Ancla = {}

export type Ancla = { Pos: Vector3, Desde: number, Hasta: number }
export type Resultado = "Dentro" | "Fuera" | "Vencida"

function Ancla.Nueva(pos: Vector3, ahora: number, duracion: number): Ancla
	return { Pos = pos, Desde = ahora, Hasta = ahora + duracion }
end

-- Distancia que puede haberse alejado del destino a los `ahora - Desde` s.
function Ancla.Permitido(
	a: Ancla,
	ahora: number,
	velocidad: number,
	toleranciaFija: number,
	multiplicador: number
): number
	local t = math.max(0, ahora - a.Desde)
	return toleranciaFija + math.max(0, velocidad) * multiplicador * t
end

-- ¿Dónde está `pos` respecto del ancla? "Vencida" si ya terminó (la regla
-- deja de aplicar); "Fuera" si se alejó más de lo caminable (se lo devuelve);
-- "Dentro" si no. Una posición no finita cuenta como "Fuera".
function Ancla.Revisar(
	a: Ancla?,
	pos: Vector3,
	ahora: number,
	velocidad: number,
	toleranciaFija: number,
	multiplicador: number
): Resultado
	if not a or ahora >= a.Hasta then
		return "Vencida"
	end
	local d = (pos - a.Pos).Magnitude
	if d ~= d or d == math.huge then
		return "Fuera"
	end
	if d > Ancla.Permitido(a, ahora, velocidad, toleranciaFija, multiplicador) then
		return "Fuera"
	end
	return "Dentro"
end

return Ancla
