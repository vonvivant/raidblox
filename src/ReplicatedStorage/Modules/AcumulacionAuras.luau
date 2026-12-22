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
--   "Sumar"           se suman todas. Dos Summoners con Pulso de Vigor daban
--                     +30 %; cinco, +75 % de Ataque y de Poder, y cinco Auras
--                     de Égida, +100 % de Defensa (sin tope positivo).
--   "MayorPorEfecto"  (VIGENTE desde el 12/12, aprobada por el dueño) entre
--                     auras positivas idénticas del mismo stat cuenta solo la
--                     mayor; cada fuente conserva su propia expiración (si
--                     vence o se quita la mayor, cuenta la que sigue). Efectos
--                     distintos y debilitamientos se siguen sumando.
--
-- Delimitación explícita: la regla del mayor solo alcanza a los efectos de
-- `limitados` (las auras del Buffer del Summoner, SummonerConfig
-- .AurasNoAcumulables) y solo a fuentes con la marca `#` de un Summoner.
-- Cualquier otra aura positiva (de otra clase, de un consumible, o una
-- habilidad nueva que nadie agregó a la lista) se suma como siempre.

-- Genérico en el tipo del stat: el motor usa una unión de literales
-- (CombatManager.Buff) y las pruebas, texto; así no hace falta ningún cast.
export type Disipacion = { Nivel: number, Disipable: boolean, Orden: number }
export type AuraDe<S> = { Fuente: string, Stat: S, Porcentaje: number, Hasta: number, Disipacion: Disipacion? }
export type Aura = AuraDe<string>
export type Politica = "Sumar" | "MayorPorEfecto"

local AcumulacionAuras = {}

-- Tabla de trabajo reutilizada (Total no cede el hilo): statEfectivo se
-- llama en cada golpe, cura y tick, y no conviene crear una tabla por
-- llamada.
local mayores: { [string]: number } = {}

-- El efecto de una fuente: lo que está antes de `#` (o la fuente entera).
function AcumulacionAuras.Efecto(fuente: string): string
	return string.match(fuente, "^([^#]+)#") or fuente
end

-- ¿Esta aura entra en la regla del mayor? Positiva, con marca de Summoner
-- (`Efecto#Id`) y de un efecto de la lista.
function AcumulacionAuras.Limitada<S>(a: AuraDe<S>, limitados: { [string]: boolean }?): boolean
	return AcumulacionAuras.EfectoLimitado(a, limitados) ~= nil
end

-- El efecto si el aura entra en la regla del mayor; nil si no. Lo barato
-- primero: sin lista o negativa, ni se mira el texto.
function AcumulacionAuras.EfectoLimitado<S>(a: AuraDe<S>, limitados: { [string]: boolean }?): string?
	if limitados == nil or a.Porcentaje <= 0 then
		return nil
	end
	local efecto = string.match(a.Fuente, "^([^#]+)#")
	if efecto and limitados[efecto] then
		return efecto
	end
	return nil
end

-- La suma de porcentajes de `stat` vigentes en `t`, según la política.
-- Las auras negativas se suman siempre (el tope de debilitamiento lo aplica
-- el motor aparte); la política solo toca las positivas idénticas de los
-- efectos `limitados`.
function AcumulacionAuras.Total<S>(
	auras: { AuraDe<S> },
	stat: S,
	t: number,
	politica: string,
	limitados: { [string]: boolean }?
): number
	local total = 0
	if #auras == 0 then
		return 0
	end
	if politica ~= "MayorPorEfecto" then
		for _, a in auras do
			if a.Stat == stat and a.Hasta > t then
				total += a.Porcentaje
			end
		end
		return total
	end
	table.clear(mayores)
	for _, a in auras do
		if a.Stat == stat and a.Hasta > t then
			local efecto = AcumulacionAuras.EfectoLimitado(a, limitados)
			if efecto then
				if a.Porcentaje > (mayores[efecto] or 0) then
					mayores[efecto] = a.Porcentaje
				end
			else
				total += a.Porcentaje
			end
		end
	end
	for _, p in mayores do
		total += p
	end
	table.clear(mayores)
	return total
end

return AcumulacionAuras
