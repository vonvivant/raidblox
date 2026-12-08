--!strict
-- Geometria: cuentas de posición del combate, puras y sin instancias.
--
-- Viven acá, separadas de CombatManager, para poder probarlas a fondo: el
-- Backstab, la percepción de los NPC y el Paso Sombra dependen de estas
-- cuentas, y un signo al revés convierte "detrás" en "delante" sin que nada
-- falle hasta que alguien lo note jugando.
--
-- Todo se mide en el **plano horizontal**: saltar encima de alguien no es
-- estar detrás de él, y un NPC no deja de verte porque estés en un escalón.

local Geometria = {}

-- Proyección horizontal de un vector, o nil si es casi vertical.
local function plano(v: Vector3): Vector3?
	local h = Vector3.new(v.X, 0, v.Z)
	if h.Magnitude < 1e-4 then
		return nil
	end
	return h.Unit
end

-- ¿El atacante está detrás del objetivo? `umbral` es el producto punto entre
-- el frente del objetivo y la dirección hacia el atacante: con -0.5, detrás
-- es un sector de 120° a la espalda.
--
-- La orientación sale siempre del objetivo (su CFrame en el servidor), nunca
-- de lo que diga el cliente: girar la cámara no cambia nada.
function Geometria.EsEspalda(
	posObjetivo: Vector3,
	frenteObjetivo: Vector3,
	posAtacante: Vector3,
	umbral: number
): boolean
	local frente = plano(frenteObjetivo)
	local hacia = plano(posAtacante - posObjetivo)
	if not frente or not hacia then
		-- Encima o debajo, o el objetivo mira al cielo: no hay espalda.
		return false
	end
	return frente:Dot(hacia) < umbral
end

-- ¿El punto está dentro del campo de visión? `medioAngulo` en grados a cada
-- lado del frente. Un punto pegado (menos de 0,5 studs) se ve siempre.
function Geometria.EnVision(posOjo: Vector3, frente: Vector3, punto: Vector3, medioAngulo: number): boolean
	local hacia = punto - posOjo
	if Vector3.new(hacia.X, 0, hacia.Z).Magnitude < 0.5 then
		return true
	end
	local f = plano(frente)
	local h = plano(hacia)
	if not f or not h then
		return true
	end
	-- El borde es inclusivo, con un margen: cos(90°) en coma flotante da
	-- 6e-17 y no 0, así que sin el margen un NPC con 180° de visión no veía
	-- al que tenía exactamente al costado. Lo encontró la prueba.
	return f:Dot(h) >= math.cos(math.rad(medioAngulo)) - 1e-9
end

-- El punto a `distancia` studs detrás del objetivo, a su misma altura, y los
-- de reserva si ese no sirve: a los costados y más cerca. En ese orden se
-- prueban en el servidor (Paso Sombra).
function Geometria.PuntosDetras(posObjetivo: Vector3, frenteObjetivo: Vector3, distancia: number): { Vector3 }
	local frente = plano(frenteObjetivo) or Vector3.new(0, 0, -1)
	local derecha = Vector3.new(-frente.Z, 0, frente.X)
	return {
		posObjetivo - frente * distancia,
		posObjetivo - frente * distancia * 0.7 + derecha * distancia * 0.7,
		posObjetivo - frente * distancia * 0.7 - derecha * distancia * 0.7,
		posObjetivo - frente * (distancia * 0.6),
	}
end

return Geometria
