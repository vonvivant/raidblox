--!strict
-- ReglasGuerrero: las cuentas puras del Guerrero (docs/guerrero.md). Sin
-- servicios de Roblox: las usa GuerreroManager y las prueban
-- tests/guerrero-reglas.spec.luau fuera de Roblox.

local ReglasGuerrero = {}

local function finito(x: number): boolean
	return x == x and x > -math.huge and x < math.huge
end

-- Furia que da un golpe: base (+ extra si fue crítico) × factor, sin pasar
-- el tope por segundo (`usado` = lo ganado en el último segundo) ni el máximo.
-- Devuelve (furia nueva, lo ganado).
function ReglasGuerrero.GanarFuria(
	actual: number,
	base: number,
	extraCritico: number,
	critico: boolean,
	factor: number,
	usado: number,
	topePorSegundo: number,
	maximo: number
): (number, number)
	if not (finito(actual) and finito(factor) and finito(usado)) then
		return math.clamp(if finito(actual) then actual else 0, 0, maximo), 0
	end
	local bruto = (base + (if critico then extraCritico else 0)) * math.clamp(factor, 0, 3)
	local margen = math.max(0, topePorSegundo - usado)
	local gana = math.min(math.max(0, bruto), margen, math.max(0, maximo - actual))
	return math.clamp(actual + gana, 0, maximo), gana
end

-- Furia que se pierde fuera de combate en `dt` segundos.
function ReglasGuerrero.Decaer(actual: number, porSegundo: number, dt: number): number
	if not finito(actual) then
		return 0
	end
	if not (finito(dt) and finito(porSegundo)) then
		return math.max(0, actual)
	end
	return math.max(0, actual - porSegundo * math.max(0, dt))
end

-- ¿Alcanza la Furia? y lo que queda después de pagar (nunca negativo).
function ReglasGuerrero.PagarFuria(actual: number, costo: number): (boolean, number)
	if not finito(actual) or not finito(costo) or costo < 0 then
		return false, math.max(0, if finito(actual) then actual else 0)
	end
	if actual + 1e-9 < costo then
		return false, actual
	end
	return true, math.max(0, actual - costo)
end

-- Combos: suman `n` sin pasar el máximo.
function ReglasGuerrero.SumarCombo(actual: number, n: number, maximo: number): number
	return math.clamp(math.floor(actual) + math.max(0, math.floor(n)), 0, maximo)
end

-- Multiplicador de un finalizador: 1 + porPunto × combos consumidos.
function ReglasGuerrero.MultiplicadorRemate(puntos: number, porPunto: number): number
	return 1 + math.max(0, math.floor(puntos)) * math.max(0, porPunto)
end

-- Penetración parcial: el golpe se calcula como si la defensa fuera
-- defensa × (1 − p). Devuelve el multiplicador del daño ya mitigado con la
-- defensa entera (mitigación = def / (def + 100)). Nunca baja de 1.
function ReglasGuerrero.MultiplicadorPenetracion(defensa: number, porcentaje: number): number
	if not finito(defensa) or defensa <= 0 then
		return 1
	end
	local p = math.clamp(porcentaje, 0, 90) / 100
	return (defensa + 100) / (defensa * (1 - p) + 100)
end

-- Tope de daño contra jefes: como mucho `tope` de su vida máxima.
function ReglasGuerrero.TopeJefe(danio: number, vidaMaxima: number, tope: number, esJefe: boolean): number
	if not finito(danio) or danio <= 0 then
		return 0
	end
	if not esJefe then
		return danio
	end
	return math.min(danio, math.max(0, vidaMaxima) * math.clamp(tope, 0, 1))
end

-- Daño de la detonación: lo que les quedaba a las hemorragias extraídas.
function ReglasGuerrero.DanioDetonacion(restantes: { number }): number
	local total = 0
	for _, r in restantes do
		if finito(r) and r > 0 then
			total += r
		end
	end
	return total
end

return ReglasGuerrero
