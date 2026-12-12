--!strict
-- AcumulacionAuras: cómo se suman las auras de porcentaje de un combatiente
-- (Summoner, hito K.6). Puro: lo usa CombatManager.statEfectivo y lo prueba
-- tests/summoner-auras.spec.luau.
--
-- «Efectos idénticos»: auras de la misma habilidad puestas por fuentes
-- distintas. Las del Summoner llevan la fuente `Habilidad#UserId` (para que
-- dos Summoners no se borren las auras al irse una entidad), así que el
-- efecto es lo que está antes de `#`. Las demás clases usan el id de la
-- habilidad sin sufijo: para ellas no cambia nada.
--
-- Políticas:
--   "Sumar"           (VIGENTE) se suman todas. Dos Summoners con Pulso de
--                     Vigor dan +30 %; cinco, +75 % de Ataque y de Poder, y
--                     cinco Auras de Égida, +100 % de Defensa. Las auras
--                     positivas no tienen tope.
--   "MayorPorEfecto"  (PREPARADA, NO ACTIVA) entre efectos idénticos del
--                     mismo stat cuenta solo el mayor; cada fuente conserva su
--                     propia expiración (si vence la mayor, cuenta la que
--                     sigue). Efectos distintos se siguen sumando.
-- Cambiar de política es una decisión de balance: necesita la aprobación
-- del dueño (ClassConfig.PoliticaAurasRepetidas).

export type Aura = { Fuente: string, Stat: string, Porcentaje: number, Hasta: number }
export type Politica = "Sumar" | "MayorPorEfecto"

local AcumulacionAuras = {}

-- El efecto de una fuente: lo que está antes de `#` (o la fuente entera).
function AcumulacionAuras.Efecto(fuente: string): string
	return string.match(fuente, "^([^#]+)#") or fuente
end

-- La suma de porcentajes de `stat` vigentes en `t`, según la política.
-- Las auras negativas se suman siempre (el tope de debilitamiento lo aplica
-- el motor aparte); la política solo toca las positivas idénticas.
function AcumulacionAuras.Total(auras: { Aura }, stat: string, t: number, politica: string): number
	local total = 0
	if politica ~= "MayorPorEfecto" then
		for _, a in auras do
			if a.Stat == stat and a.Hasta > t then
				total += a.Porcentaje
			end
		end
		return total
	end
	local mayores: { [string]: number } = {}
	for _, a in auras do
		if a.Stat == stat and a.Hasta > t then
			if a.Porcentaje <= 0 then
				total += a.Porcentaje
			else
				local efecto = AcumulacionAuras.Efecto(a.Fuente)
				if a.Porcentaje > (mayores[efecto] or 0) then
					mayores[efecto] = a.Porcentaje
				end
			end
		end
	end
	for _, p in mayores do
		total += p
	end
	return total
end

return AcumulacionAuras
