--!strict
-- ArrastreTarjetas: el estado de un arrastre del editor de barras (✎), sin
-- Instances ni servicios, para poder probarlo (tests/barras-arrastre.spec.luau).
-- CombatClient le pasa las posiciones de la entrada y dibuja.
--
--   Libre ──Presionar──▶ Presionado ──Mover (≥ Umbral)──▶ Arrastrando
--     ▲                      │ Soltar (clic: lo maneja Activated)   │
--     └──────────────────────┴──────── Soltar / Cancelar ◀──────────┘
--
-- Un clic (sin pasar el umbral) no es un arrastre: así el clic de siempre
-- (elegir con A, tocar para elegir) sigue igual. Cancelar (cerrar el editor,
-- cambiar de clase, morir, perder el foco, toque interrumpido, rearmado de
-- las barras) vuelve a Libre sin pedir nada al servidor.

local ArrastreTarjetas = {}

ArrastreTarjetas.Umbral = 8 -- píxeles antes de que un toque sea arrastre
ArrastreTarjetas.Margen = 28 -- píxeles del borde del contenedor que desplazan solos
ArrastreTarjetas.Velocidad = 360 -- píxeles por segundo al borde mismo

export type Fase = "Libre" | "Presionado" | "Arrastrando"

export type Estado<O> = {
	Fase: Fase,
	Origen: O?,
	X0: number,
	Y0: number,
	X: number,
	Y: number,
	Entrada: any, -- el InputObject que empezó (para no mezclar dedos)
}

function ArrastreTarjetas.Nuevo<O>(): Estado<O>
	return { Fase = "Libre", Origen = nil, X0 = 0, Y0 = 0, X = 0, Y = 0, Entrada = nil }
end

-- Empieza a presionar algo. false si ya había otro arrastre en curso.
function ArrastreTarjetas.Presionar<O>(e: Estado<O>, origen: O, x: number, y: number, entrada: any): boolean
	if e.Fase ~= "Libre" then
		return false
	end
	e.Fase = "Presionado"
	e.Origen = origen
	e.X0, e.Y0, e.X, e.Y = x, y, x, y
	e.Entrada = entrada
	return true
end

-- La entrada se movió. "Empezo" la primera vez que pasa el umbral, "Sigue"
-- mientras se arrastra, nil si no hay nada que hacer.
function ArrastreTarjetas.Mover<O>(e: Estado<O>, x: number, y: number): ("Empezo" | "Sigue")?
	if e.Fase == "Libre" then
		return nil
	end
	e.X, e.Y = x, y
	if e.Fase == "Presionado" then
		local dx, dy = x - e.X0, y - e.Y0
		if dx * dx + dy * dy >= ArrastreTarjetas.Umbral * ArrastreTarjetas.Umbral then
			e.Fase = "Arrastrando"
			return "Empezo"
		end
		return nil
	end
	return "Sigue"
end

-- Se soltó. Devuelve si era un arrastre (y su origen). Siempre vuelve a Libre.
function ArrastreTarjetas.Soltar<O>(e: Estado<O>): (boolean, O?)
	local era = e.Fase == "Arrastrando"
	local origen = e.Origen
	e.Fase = "Libre"
	e.Origen = nil
	e.Entrada = nil
	return era, if era then origen else nil
end

-- Corta todo sin soltar. Devuelve si había algo en curso.
function ArrastreTarjetas.Cancelar<O>(e: Estado<O>): boolean
	local habia = e.Fase ~= "Libre"
	e.Fase = "Libre"
	e.Origen = nil
	e.Entrada = nil
	return habia
end

function ArrastreTarjetas.Activo<O>(e: Estado<O>): boolean
	return e.Fase == "Arrastrando"
end

-- ¿El punto cae dentro del rectángulo (pos, tam)?
function ArrastreTarjetas.Dentro(x: number, y: number, px: number, py: number, ancho: number, alto: number): boolean
	return x >= px and x <= px + ancho and y >= py and y <= py + alto
end

-- Cuánto desplazar un contenedor vertical en `dt` segundos: negativo cerca
-- del borde de arriba, positivo cerca del de abajo, 0 en el medio o afuera.
-- Más rápido cuanto más cerca del borde.
function ArrastreTarjetas.AutoDesplazar(y: number, arriba: number, abajo: number, dt: number): number
	local margen = ArrastreTarjetas.Margen
	if y < arriba or y > abajo or abajo - arriba <= 2 * margen then
		return 0
	end
	if y < arriba + margen then
		return -ArrastreTarjetas.Velocidad * dt * (1 - (y - arriba) / margen)
	elseif y > abajo - margen then
		return ArrastreTarjetas.Velocidad * dt * (1 - (abajo - y) / margen)
	end
	return 0
end

return ArrastreTarjetas
