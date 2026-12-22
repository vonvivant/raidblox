--!strict
-- ReglasChaman: las reglas del Chamán que se pueden probar sin Roblox.
--
--   · Cupo de tótems (2 normal, 4 en Avatar): qué tótems viejos salen para que
--     entren los nuevos, en UNA decisión (nunca se pasa del cupo), y qué queda
--     al terminar el Avatar (los más nuevos).
--   · Maldiciones sobre un factor (defensa, daño infligido, regeneración…):
--     cada fuente renueva SU entrada sin acumular magnitud; entre fuentes
--     distintas vale la más fuerte, con desempate determinista.
--   · Cadena de Maldiciones: saltos al más cercano no visitado, sin repetir.
--   · Campo de Éxtasis: castigo por intento de movimiento con recarga
--     interna por objetivo (nunca un aturdimiento por cuadro).
--   · Legado del Primer Chamán: daño EVITADO medido como contrafáctico
--     (lo que habría sacado sin la maldición menos lo que sacó), el libro que
--     lo acredita una sola vez por golpe y con topes, y el escudo que da.

local Reglas = {}

local function finito(x: any): boolean
	return typeof(x) == "number" and x == x and x > -math.huge and x < math.huge
end
Reglas.Finito = finito

------------------------------------------------------------------------
-- Tótems
------------------------------------------------------------------------

export type Totem = { Id: number, Creado: number }

-- Cuáles retirar (los más viejos primero; a igual hora, el de Id menor) para
-- que, sumando `nuevos`, no se pase de `cupo`. nil si `nuevos` solo ya no
-- entra (la invocación se rechaza sin tocar nada).
function Reglas.Reemplazos(activos: { Totem }, cupo: number, nuevos: number): { number }?
	if nuevos > cupo or nuevos < 1 then
		return nil
	end
	local orden = table.clone(activos)
	table.sort(orden, function(a: Totem, b: Totem): boolean
		if a.Creado ~= b.Creado then
			return a.Creado < b.Creado
		end
		return a.Id < b.Id
	end)
	local sobran = #orden + nuevos - cupo
	local salen: { number } = {}
	for i = 1, math.max(0, sobran) do
		table.insert(salen, orden[i].Id)
	end
	return salen
end

-- Al bajar el cupo (fin del Avatar): se quedan los `cupo` más nuevos.
function Reglas.Recortar(activos: { Totem }, cupo: number): { number }
	return Reglas.Reemplazos(activos, cupo + 1, 1) or {}
end

------------------------------------------------------------------------
-- Maldiciones sobre un factor
------------------------------------------------------------------------

export type Entrada = { Fuente: string, Factor: number, Hasta: number, Orden: number }

-- Pone o renueva la entrada de `fuente`: misma fuente = misma entrada (no se
-- acumula); la renovación conserva la magnitud más fuerte vigente y el
-- vencimiento más lejano.
function Reglas.Poner(lista: { Entrada }, fuente: string, factor: number, hasta: number, t: number, orden: number)
	if not finito(factor) or not finito(hasta) then
		return
	end
	factor = math.clamp(factor, 0, 1)
	for _, e in lista do
		if e.Fuente == fuente then
			if e.Hasta > t then
				e.Factor = math.min(e.Factor, factor)
				e.Hasta = math.max(e.Hasta, hasta)
			else
				e.Factor, e.Hasta, e.Orden = factor, hasta, orden
			end
			return
		end
	end
	table.insert(lista, { Fuente = fuente, Factor = factor, Hasta = hasta, Orden = orden })
end

-- El factor vigente (el MENOR: la maldición más fuerte) y de qué fuente es.
-- Desempate: la aplicada antes. Limpia lo vencido. Sin nada: 1, nil.
function Reglas.Vigente(lista: { Entrada }, t: number): (number, string?)
	local mejor: Entrada? = nil
	for i = #lista, 1, -1 do
		local e = lista[i]
		if e.Hasta <= t then
			table.remove(lista, i)
		elseif mejor == nil or e.Factor < mejor.Factor or (e.Factor == mejor.Factor and e.Orden < mejor.Orden) then
			mejor = e
		end
	end
	if mejor then
		return mejor.Factor, mejor.Fuente
	end
	return 1, nil
end

------------------------------------------------------------------------
-- Cadena
------------------------------------------------------------------------

export type Punto = { Id: number, Pos: Vector3 }

-- Desde `inicial`, salta al no visitado más cercano dentro de `salto`, hasta
-- `maximo` objetivos distintos (el inicial incluido). Desempate por Id.
function Reglas.Cadena(inicial: Punto, candidatos: { Punto }, maximo: number, salto: number): { number }
	local ids = { inicial.Id }
	local vistos = { [inicial.Id] = true }
	local actual = inicial
	while #ids < maximo do
		local mejor: Punto? = nil
		local dMejor = math.huge
		for _, p in candidatos do
			if not vistos[p.Id] then
				local d = (p.Pos - actual.Pos).Magnitude
				if d <= salto and (d < dMejor or (d == dMejor and mejor ~= nil and p.Id < mejor.Id)) then
					mejor, dMejor = p, d
				end
			end
		end
		if not mejor then
			break
		end
		vistos[mejor.Id] = true
		table.insert(ids, mejor.Id)
		actual = mejor
	end
	return ids
end

------------------------------------------------------------------------
-- Campo de Éxtasis
------------------------------------------------------------------------

-- ¿Intentó desplazarse? Distancia horizontal en la muestra (no la dirección
-- que diga un cliente). Un salto o una caída solos no cuentan.
function Reglas.SeMovio(antes: Vector3, ahora: Vector3, umbral: number): boolean
	local d = Vector3.new(ahora.X - antes.X, 0, ahora.Z - antes.Z).Magnitude
	return finito(d) and d >= umbral
end

-- ¿Se lo castiga ahora? Sí si se movió y su recarga interna ya pasó; la
-- recarga empieza al castigar. `hasta`: [clave] = cuándo puede volver a
-- ser castigado.
function Reglas.Castigar(hasta: { [any]: number }, clave: any, t: number, recargaInterna: number): boolean
	if (hasta[clave] or 0) > t then
		return false
	end
	hasta[clave] = t + recargaInterna
	return true
end

------------------------------------------------------------------------
-- Legado del Primer Chamán: daño evitado real
------------------------------------------------------------------------

export type Golpe = {
	-- Lo que quedó tras los modificadores de daño (con la maldición puesta).
	Modificado: number,
	-- Factor de la maldición atribuida (0 < f < 1) que entró en `Modificado`.
	Factor: number,
	Bloqueado: number,
	-- Lo que se absorbió de este golpe y lo que le quedaba de escudo después.
	Absorbido: number,
	EscudoRestante: number,
	-- Vida que le sacó de verdad y la que tenía antes del golpe.
	AHp: number,
	VidaAntes: number,
	-- El golpe no sacó vida por otra razón (parry, inmune, muerte prevenida).
	Anulado: boolean,
}

-- Daño a la vida que la maldición evitó en este golpe: lo que habría sacado
-- sin ella (mismo bloqueo, mismo escudo disponible, tope de su vida) menos
-- lo que sacó. Nunca negativo; 0 si el golpe se anuló por otra cosa.
function Reglas.Evitado(g: Golpe): number
	if g.Anulado then
		return 0
	end
	if not (finito(g.Modificado) and finito(g.Factor) and g.Factor > 0 and g.Factor < 1) then
		return 0
	end
	local sin = g.Modificado / g.Factor
	local escudo = math.max(0, (if finito(g.Absorbido) then g.Absorbido else 0))
		+ math.max(0, (if finito(g.EscudoRestante) then g.EscudoRestante else 0))
	local bloqueado = math.max(0, if finito(g.Bloqueado) then g.Bloqueado else 0)
	local vida = math.max(0, if finito(g.VidaAntes) then g.VidaAntes else 0)
	local habria = math.clamp(sin - bloqueado - escudo, 0, vida)
	local saco = math.max(0, if finito(g.AHp) then g.AHp else 0)
	return math.max(0, habria - saco)
end

export type Libro = {
	Vistos: { [number]: boolean },
	Acreditado: number, -- daño evitado acreditado (no escudo)
	Escudos: number, -- escudo total dado
	PorAliado: { [any]: number },
}

function Reglas.NuevoLibro(): Libro
	return { Vistos = {}, Acreditado = 0, Escudos = 0, PorAliado = {} }
end

export type TopesLegado = {
	Conversion: number, -- escudo por punto de daño evitado (0..1)
	TopeTotal: number, -- escudo total de un Legado
	TopeAliado: number, -- escudo total por aliado en un Legado
}

-- Acredita UNA vez el golpe `id`: devuelve cuánto escudo dar a `aliado`
-- (0 si ya se contó, si no evitó nada o si se llegó a un tope).
function Reglas.Acreditar(libro: Libro, id: number, evitado: number, aliado: any, topes: TopesLegado): number
	if libro.Vistos[id] then
		return 0
	end
	libro.Vistos[id] = true
	if not finito(evitado) or evitado <= 0 then
		return 0
	end
	local conv = math.clamp(if finito(topes.Conversion) then topes.Conversion else 0, 0, 1)
	local escudo = evitado * conv
	escudo = math.min(escudo, math.max(0, topes.TopeTotal - libro.Escudos))
	escudo = math.min(escudo, math.max(0, topes.TopeAliado - (libro.PorAliado[aliado] or 0)))
	escudo = math.floor(escudo)
	if escudo <= 0 then
		return 0
	end
	libro.Acreditado += evitado
	libro.Escudos += escudo
	libro.PorAliado[aliado] = (libro.PorAliado[aliado] or 0) + escudo
	return escudo
end

------------------------------------------------------------------------
-- Varios
------------------------------------------------------------------------

-- Radio efectivo: ×2 durante el Avatar para lo que lo admite.
function Reglas.Radio(base: number, avatar: boolean, admite: boolean): number
	return if avatar and admite then base * 2 else base
end

-- ¿Una posición pedida es válida para colocar? Finita y dentro del alcance
-- (en el plano: la altura la decide el suelo).
function Reglas.Colocable(origen: Vector3, punto: Vector3, alcance: number): boolean
	if not (finito(punto.X) and finito(punto.Y) and finito(punto.Z)) then
		return false
	end
	local d = Vector3.new(punto.X - origen.X, 0, punto.Z - origen.Z).Magnitude
	return d <= alcance
end

return Reglas
