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

-- Desplazamientos del Arquero (Voltereta y Retroceso). Devuelven candidatos
-- de destino; el servidor valida cada uno contra el mundo (pared, suelo,
-- espacio para el cuerpo) y usa el primero que sirve.

-- Voltereta Evasiva: exactamente `distancia` studs hacia atrás de donde mira
-- (en el plano). Un solo candidato: si no es seguro, no se salta (no hay
-- «saltito más corto»).
function Geometria.DestinoVoltereta(pos: Vector3, frente: Vector3, distancia: number): Vector3?
	local f = plano(frente)
	if not f or distancia ~= distancia or distancia <= 0 then
		return nil
	end
	return pos - f * distancia
end

-- Retroceso: `distancia` studs en la dirección horizontal del empuje. Si el
-- destino completo no es seguro, se prueban distancias menores de a `paso`
-- hasta `minimo` (la posición final tiene que ser segura; la pretendida es
-- la completa). Lista de candidatos de mayor a menor.
function Geometria.DestinosRetroceso(
	pos: Vector3,
	direccion: Vector3,
	distancia: number,
	paso: number,
	minimo: number
): { Vector3 }
	local lista: { Vector3 } = {}
	local d = plano(direccion)
	if not d or distancia ~= distancia or distancia <= 0 or paso <= 0 then
		return lista
	end
	local x = distancia
	while x >= minimo - 1e-9 do
		table.insert(lista, pos + d * x)
		x -= paso
	end
	return lista
end

-- Legado del Bosque Eterno: candidatos de destino en anillos alrededor de
-- `pos` (de `radios[1]` hacia adentro), `n` direcciones por anillo,
-- empezando por `frente`. El servidor se queda con el primero seguro.
function Geometria.Anillos(pos: Vector3, frente: Vector3, radios: { number }, n: number): { Vector3 }
	local lista: { Vector3 } = {}
	local f = plano(frente) or Vector3.new(0, 0, -1)
	if n < 1 then
		return lista
	end
	for _, r in radios do
		for i = 0, n - 1 do
			local a = (i / n) * math.pi * 2
			local c, s = math.cos(a), math.sin(a)
			local d = Vector3.new(f.X * c - f.Z * s, 0, f.X * s + f.Z * c)
			table.insert(lista, pos + d * r)
		end
	end
	return lista
end

-- ¿`pos` está en el cono frontal de `origen`? `medioAngulo` en grados a cada
-- lado del frente (convención del motor: `Habilidad.Cono`). Muy cerca
-- (menos de `cerca` studs en el plano) siempre cuenta, como en el motor.
function Geometria.EnCono(origen: Vector3, frente: Vector3, pos: Vector3, medioAngulo: number, cerca: number): boolean
	local f = plano(frente)
	local v = Vector3.new(pos.X - origen.X, 0, pos.Z - origen.Z)
	if v.Magnitude < cerca then
		return true
	end
	if not f then
		return false
	end
	return v.Unit:Dot(f) >= math.cos(math.rad(medioAngulo))
end

-- Muro de Estacas: centro y orientación de una barricada de `tamano` (X
-- ancho, Y alto, Z grosor) apoyada en `suelo`, de frente a donde se mira
-- (atraviesa el camino de quien viene de frente). (centro, frente plano) o
-- nil si no hay frente.
function Geometria.CajaMuro(suelo: Vector3, frente: Vector3, tamano: Vector3): (Vector3?, Vector3?)
	local f = plano(frente)
	if not f then
		return nil, nil
	end
	return suelo + Vector3.new(0, tamano.Y / 2, 0), f
end

-- Salto de Péndulo: dónde aterriza un gancho que tocó una superficie en
-- `golpe` con normal `normal`. Techo (la normal mira hacia abajo): no. Suelo
-- o rampa (mira hacia arriba): ahí mismo. Pared: un poco afuera de la pared
-- (`separacion`), y el servidor busca el suelo debajo. Devuelve el punto o
-- nil y el motivo.
function Geometria.DestinoGancho(golpe: Vector3, normal: Vector3, separacion: number): (Vector3?, string?)
	if normal ~= normal or normal.Magnitude < 1e-3 then
		return nil, "Superficie inválida."
	end
	local n = normal.Unit
	if n.Y < -0.3 then
		return nil, "No te podés enganchar al techo."
	end
	if n.Y > 0.6 then
		return golpe, nil
	end
	local h = plano(n)
	if not h then
		return nil, "Superficie inválida."
	end
	return golpe + h * separacion, nil
end

return Geometria
