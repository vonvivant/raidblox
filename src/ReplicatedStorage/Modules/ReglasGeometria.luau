--!strict
-- ReglasGeometria: la matemática del Geómetra (docs/geometra.md), pura y sin
-- instancias. La usan el servidor (que decide) y el cliente (que solo
-- previsualiza): el mismo código, así la vista previa no promete lo que el
-- servidor después rechaza.
--
-- Todo polígono se valida en el PLANO HORIZONTAL (X, Z) con su desnivel
-- acotado: un hexágono cuyos vértices están a distintas alturas no es válido
-- solo porque desde la cámara parezca cerrado. Contener un punto mira el
-- polígono real (ray casting en XZ) y una banda de altura, nunca una caja.
--
-- Tolerancias configurables (GeometraBalanceConfig.Geometria). Ninguna
-- función confía en la entrada: NaN, infinitos y coordenadas enormes se
-- rechazan antes de cualquier cuenta.

local ReglasGeometria = {}

export type Modo = "PHYSICAL" | "MAGICAL"
export type Forma = "Triangulo" | "Cuadrilatero" | "Hexagono"

export type Tolerancias = {
	Epsilon: number, -- cero numérico (studs)
	LadoMin: number, -- arista más corta (y distancia mínima entre vértices)
	LadoMax: number, -- arista más larga
	AreaMin: number, -- studs²
	AreaMax: number,
	DesnivelMax: number, -- diferencia de altura entre vértices
	SenoMin: number, -- |sen| mínimo del ángulo en cada vértice (sin tres alineados)
}

export type EstadoNodo = "Colocandose" | "Activo" | "Movil" | "Conectado" | "Consumido" | "Expirado" | "Destruido"
export type EstadoFigura = "Valida" | "Suspendida" | "EnUso" | "Consumida" | "Destruida" | "Expirada"

ReglasGeometria.Formas = { Triangulo = 3, Cuadrilatero = 4, Hexagono = 6 } :: { [string]: number }
ReglasGeometria.FormaDe = { [3] = "Triangulo", [4] = "Cuadrilatero", [6] = "Hexagono" } :: { [number]: Forma }
ReglasGeometria.Orden = { "Triangulo", "Cuadrilatero", "Hexagono" } :: { Forma }

------------------------------------------------------------------------
-- Entrada
------------------------------------------------------------------------

local function finito(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

-- ¿Un punto que llegó de afuera se puede usar? Finito y dentro de `limite`
-- en cada eje.
function ReglasGeometria.PuntoValido(p: any, limite: number): boolean
	if typeof(p) ~= "Vector3" then
		return false
	end
	local v = p :: Vector3
	return finito(v.X)
		and finito(v.Y)
		and finito(v.Z)
		and math.abs(v.X) <= limite
		and math.abs(v.Y) <= limite
		and math.abs(v.Z) <= limite
end

------------------------------------------------------------------------
-- Runas duales: el modo sale del arma del PERFIL (nunca del cliente)
------------------------------------------------------------------------

-- Tipos de arma de cada runa. Sin arma, la runa física (vectores a mano).
-- Un arma rota, un arco, una ballesta o un escudo en la mano principal no
-- habilitan ninguna: nil.
ReglasGeometria.ArmasFisicas = { Espada = true, Daga = true, DagaDoble = true } :: { [string]: boolean }
ReglasGeometria.ArmasMagicas = { Baculo = true } :: { [string]: boolean }

function ReglasGeometria.ModoDeArma(armado: boolean, tipoArma: string?, rota: boolean?): Modo?
	if not armado then
		return "PHYSICAL"
	end
	if rota or tipoArma == nil then
		return nil
	end
	if ReglasGeometria.ArmasFisicas[tipoArma] then
		return "PHYSICAL"
	elseif ReglasGeometria.ArmasMagicas[tipoArma] then
		return "MAGICAL"
	end
	return nil
end

-- La estadística del motor con la que escala cada runa.
function ReglasGeometria.Escala(modo: Modo): "Ataque" | "Poder"
	return if modo == "MAGICAL" then "Poder" else "Ataque"
end

function ReglasGeometria.Escuela(modo: Modo): "Fisico" | "Magico"
	return if modo == "MAGICAL" then "Magico" else "Fisico"
end

------------------------------------------------------------------------
-- Polígonos en XZ
------------------------------------------------------------------------

local function cruz(ax: number, az: number, bx: number, bz: number): number
	return ax * bz - az * bx
end

-- Área con signo (fórmula del cordón): positiva = antihoraria vista desde
-- arriba con X a la derecha y Z hacia abajo.
function ReglasGeometria.AreaConSigno(pts: { Vector3 }): number
	local n = #pts
	local s = 0
	for i = 1, n do
		local a, b = pts[i], pts[i % n + 1]
		s += a.X * b.Z - b.X * a.Z
	end
	return s / 2
end

function ReglasGeometria.Area(pts: { Vector3 }): number
	return math.abs(ReglasGeometria.AreaConSigno(pts))
end

function ReglasGeometria.Desnivel(pts: { Vector3 }): number
	local lo, hi = math.huge, -math.huge
	for _, p in pts do
		lo = math.min(lo, p.Y)
		hi = math.max(hi, p.Y)
	end
	return if #pts > 0 then hi - lo else 0
end

function ReglasGeometria.Centroide(pts: { Vector3 }): Vector3
	local s = Vector3.zero
	for _, p in pts do
		s += p
	end
	return if #pts > 0 then s / #pts else s
end

function ReglasGeometria.RadioCircunscrito(pts: { Vector3 }, centro: Vector3): number
	local r = 0
	for _, p in pts do
		r = math.max(r, Vector3.new(p.X - centro.X, 0, p.Z - centro.Z).Magnitude)
	end
	return r
end

local function lado(a: Vector3, b: Vector3): number
	return Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
end
ReglasGeometria.Largo = lado

-- Orientación de c respecto de a→b: >0 izquierda, <0 derecha, 0 alineado.
local function orient(a: Vector3, b: Vector3, c: Vector3): number
	return cruz(b.X - a.X, b.Z - a.Z, c.X - a.X, c.Z - a.Z)
end

local function enSegmento(a: Vector3, b: Vector3, p: Vector3, eps: number): boolean
	return math.min(a.X, b.X) - eps <= p.X
		and p.X <= math.max(a.X, b.X) + eps
		and math.min(a.Z, b.Z) - eps <= p.Z
		and p.Z <= math.max(a.Z, b.Z) + eps
end

-- ¿Se tocan los segmentos ab y cd (incluye tocarse en un extremo)?
function ReglasGeometria.SegmentosCruzan(a: Vector3, b: Vector3, c: Vector3, d: Vector3, eps: number): boolean
	local o1, o2 = orient(a, b, c), orient(a, b, d)
	local o3, o4 = orient(c, d, a), orient(c, d, b)
	local e = eps * math.max(1, lado(a, b), lado(c, d))
	if ((o1 > e and o2 < -e) or (o1 < -e and o2 > e)) and ((o3 > e and o4 < -e) or (o3 < -e and o4 > e)) then
		return true
	end
	if math.abs(o1) <= e and enSegmento(a, b, c, eps) then
		return true
	end
	if math.abs(o2) <= e and enSegmento(a, b, d, eps) then
		return true
	end
	if math.abs(o3) <= e and enSegmento(c, d, a, eps) then
		return true
	end
	if math.abs(o4) <= e and enSegmento(c, d, b, eps) then
		return true
	end
	return false
end

-- Punto de cruce PROPIO de ab y cd (ni extremos compartidos ni paralelos), en
-- XZ; la altura es el promedio de las cuatro. nil si no se cruzan así.
function ReglasGeometria.Interseccion(a: Vector3, b: Vector3, c: Vector3, d: Vector3, eps: number): Vector3?
	local rx, rz = b.X - a.X, b.Z - a.Z
	local sx, sz = d.X - c.X, d.Z - c.Z
	local den = cruz(rx, rz, sx, sz)
	if math.abs(den) <= eps then
		return nil
	end
	local qx, qz = c.X - a.X, c.Z - a.Z
	local t = cruz(qx, qz, sx, sz) / den
	local u = cruz(qx, qz, rx, rz) / den
	local margen = 0.02
	if t <= margen or t >= 1 - margen or u <= margen or u >= 1 - margen then
		return nil
	end
	return Vector3.new(a.X + t * rx, (a.Y + b.Y + c.Y + d.Y) / 4, a.Z + t * rz)
end

-- Polígono simple: ningún par de aristas no consecutivas se toca.
function ReglasGeometria.EsSimple(pts: { Vector3 }, eps: number): boolean
	local n = #pts
	for i = 1, n do
		local a, b = pts[i], pts[i % n + 1]
		for j = i + 1, n do
			-- Consecutivas (comparten un vértice): no se comparan.
			if j == i + 1 or (i == 1 and j == n) then
				continue
			end
			local c, d = pts[j], pts[j % n + 1]
			if ReglasGeometria.SegmentosCruzan(a, b, c, d, eps) then
				return false
			end
		end
	end
	return true
end

-- Convexo: todos los giros del mismo lado (con tolerancia).
function ReglasGeometria.EsConvexo(pts: { Vector3 }, eps: number): boolean
	local n = #pts
	local signo = 0
	for i = 1, n do
		local o = orient(pts[i], pts[i % n + 1], pts[(i + 1) % n + 1])
		if math.abs(o) > eps then
			local s = if o > 0 then 1 else -1
			if signo == 0 then
				signo = s
			elseif s ~= signo then
				return false
			end
		end
	end
	return true
end

-- Valida un polígono cerrado de 3, 4 o 6 vértices (en orden de recorrido).
-- Devuelve nil si sirve, o el motivo (texto para el jugador).
function ReglasGeometria.ValidarPoligono(pts: { Vector3 }, tol: Tolerancias, requiereConvexo: boolean): string?
	local n = #pts
	if not ReglasGeometria.FormaDe[n] then
		return "La figura necesita 3, 4 o 6 vértices."
	end
	for _, p in pts do
		if not ReglasGeometria.PuntoValido(p, 1e6) then
			return "Vértice inválido."
		end
	end
	for i = 1, n do
		for j = i + 1, n do
			if lado(pts[i], pts[j]) < tol.LadoMin then
				return "Hay vértices repetidos."
			end
		end
	end
	for i = 1, n do
		local l = lado(pts[i], pts[i % n + 1])
		if l < tol.LadoMin then
			return "Una arista es demasiado corta."
		elseif l > tol.LadoMax then
			return "Una arista es demasiado larga."
		end
	end
	if ReglasGeometria.Desnivel(pts) > tol.DesnivelMax then
		return "Los vértices no están en el mismo plano."
	end
	-- Tres vértices seguidos casi alineados: la figura degenera.
	for i = 1, n do
		local a, b, c = pts[i], pts[i % n + 1], pts[(i + 1) % n + 1]
		local la, lb = lado(a, b), lado(b, c)
		if la > tol.Epsilon and lb > tol.Epsilon then
			local seno = math.abs(orient(a, b, c)) / (la * lb)
			if seno < tol.SenoMin then
				return "Tres vértices están alineados."
			end
		end
	end
	-- Primero los cruces: un moño tiene área con signo casi nula y si no
	-- avisaría «demasiado chica» en vez del motivo real.
	if not ReglasGeometria.EsSimple(pts, tol.Epsilon) then
		return "Las aristas se cruzan."
	end
	local area = ReglasGeometria.Area(pts)
	if area < tol.AreaMin then
		return "La figura es demasiado chica."
	elseif area > tol.AreaMax then
		return "La figura es demasiado grande."
	end
	if requiereConvexo and not ReglasGeometria.EsConvexo(pts, tol.Epsilon) then
		return "La figura tiene que ser convexa."
	end
	return nil
end

-- ¿El punto está dentro del polígono (XZ) y en su banda de altura?
function ReglasGeometria.Contiene(pts: { Vector3 }, p: Vector3, alturaMax: number): boolean
	local n = #pts
	if n < 3 or not ReglasGeometria.PuntoValido(p, 1e6) then
		return false
	end
	local medio = ReglasGeometria.Centroide(pts).Y
	if math.abs(p.Y - medio) > alturaMax then
		return false
	end
	local dentro = false
	local j = n
	for i = 1, n do
		local a, b = pts[i], pts[j]
		if (a.Z > p.Z) ~= (b.Z > p.Z) then
			local x = (b.X - a.X) * (p.Z - a.Z) / (b.Z - a.Z) + a.X
			if p.X < x then
				dentro = not dentro
			end
		end
		j = i
	end
	return dentro
end

-- Vértices de un polígono regular de `n` lados alrededor de `centro`, a la
-- altura del centro. `giro` en grados.
function ReglasGeometria.PoligonoRegular(centro: Vector3, radio: number, n: number, giro: number): { Vector3 }
	local out: { Vector3 } = {}
	local base = math.rad(giro)
	for i = 0, n - 1 do
		local a = base + i * 2 * math.pi / n
		table.insert(out, centro + Vector3.new(math.cos(a) * radio, 0, math.sin(a) * radio))
	end
	return out
end

-- Distancia (XZ) de p al segmento ab, y el parámetro 0..1 del punto más cercano.
function ReglasGeometria.DistanciaSegmento(p: Vector3, a: Vector3, b: Vector3): (number, number)
	local dx, dz = b.X - a.X, b.Z - a.Z
	local largo2 = dx * dx + dz * dz
	local t = 0
	if largo2 > 1e-9 then
		t = math.clamp(((p.X - a.X) * dx + (p.Z - a.Z) * dz) / largo2, 0, 1)
	end
	local cx, cz = a.X + t * dx, a.Z + t * dz
	return Vector3.new(p.X - cx, 0, p.Z - cz).Magnitude, t
end

-- Dos aristas paralelas que encierran un campo (Campo de Paralelismo): ángulo
-- entre ellas ≤ `angulo` grados, separación entre `sepMin` y `sepMax`, y que
-- se solapen al proyectarse (al menos `solapeMin` studs). Devuelve el
-- cuadrilátero que encierran (orden de recorrido) o el motivo.
function ReglasGeometria.Paralelas(
	a1: Vector3,
	a2: Vector3,
	b1: Vector3,
	b2: Vector3,
	angulo: number,
	sepMin: number,
	sepMax: number,
	solapeMin: number
): ({ Vector3 }?, string?)
	local da = Vector3.new(a2.X - a1.X, 0, a2.Z - a1.Z)
	local db = Vector3.new(b2.X - b1.X, 0, b2.Z - b1.Z)
	if da.Magnitude < 1e-6 or db.Magnitude < 1e-6 then
		return nil, "Arista degenerada."
	end
	local ua, ub = da.Unit, db.Unit
	local coseno = math.abs(ua:Dot(ub))
	if coseno < math.cos(math.rad(angulo)) then
		return nil, "Las aristas no son paralelas."
	end
	if ua:Dot(ub) < 0 then
		b1, b2 = b2, b1
	end
	-- Separación: distancia de los extremos de b a la recta de a.
	local normal = Vector3.new(-ua.Z, 0, ua.X)
	local s1 = (Vector3.new(b1.X - a1.X, 0, b1.Z - a1.Z)):Dot(normal)
	local s2 = (Vector3.new(b2.X - a1.X, 0, b2.Z - a1.Z)):Dot(normal)
	local sep = math.abs((s1 + s2) / 2)
	if sep < sepMin then
		return nil, "Las paralelas están demasiado juntas."
	elseif sep > sepMax then
		return nil, "Las paralelas están demasiado separadas."
	end
	-- Solape de las proyecciones sobre la dirección de a.
	local function proy(p: Vector3): number
		return Vector3.new(p.X - a1.X, 0, p.Z - a1.Z):Dot(ua)
	end
	local loA, hiA = 0, da.Magnitude
	local pb1, pb2 = proy(b1), proy(b2)
	local loB, hiB = math.min(pb1, pb2), math.max(pb1, pb2)
	if math.min(hiA, hiB) - math.max(loA, loB) < solapeMin then
		return nil, "Las paralelas no se enfrentan."
	end
	return { a1, a2, b2, b1 }, nil
end

------------------------------------------------------------------------
-- Ciclos en el grafo de conexiones (figuras manuales)
------------------------------------------------------------------------

-- Al agregar la arista desde–hasta, ¿cierra un ciclo de alguno de los
-- `largos` (en número de vértices)? Busca un camino simple hasta→…→desde que
-- no use la arista nueva, del largo pedido. Devuelve los vértices en orden de
-- recorrido (empezando por `desde`), o nil. Grafos chicos (≤ ~30 nodos): DFS
-- acotado por profundidad.
function ReglasGeometria.BuscarCiclo(
	ady: { [string]: { string } },
	desde: string,
	hasta: string,
	largos: { number }
): { string }?
	for _, largo in largos do
		local camino: { string } = { hasta }
		local usados: { [string]: boolean } = { [hasta] = true }
		local encontrado: { string }? = nil
		local function dfs(actual: string)
			if encontrado then
				return
			end
			if #camino == largo then
				-- El último tiene que tocar `desde`... y `desde` es el siguiente.
				return
			end
			local vecinos: { string } = ady[actual] or {}
			for _, sig in vecinos do
				if encontrado then
					return
				end
				if #camino == largo - 1 then
					if sig == desde and actual ~= hasta then
						local ciclo = table.clone(camino)
						table.insert(ciclo, desde)
						encontrado = ciclo
						return
					end
					continue
				end
				if sig ~= desde and not usados[sig] then
					usados[sig] = true
					table.insert(camino, sig)
					dfs(sig)
					table.remove(camino)
					usados[sig] = nil
				end
			end
		end
		if largo >= 3 then
			dfs(hasta)
		end
		local e = encontrado
		if e then
			-- Orden de recorrido empezando por `desde`: desde, hasta, …
			local ciclo: { string } = { desde }
			for i = 1, #e - 1 do
				table.insert(ciclo, e[i])
			end
			return ciclo
		end
	end
	return nil
end

-- Clave de un conjunto de vértices (para no registrar dos veces la misma figura).
function ReglasGeometria.ClaveCiclo(ids: { string }): string
	local copia = table.clone(ids)
	table.sort(copia)
	return table.concat(copia, ",")
end

------------------------------------------------------------------------
-- Estados (transiciones explícitas)
------------------------------------------------------------------------

local TRANS_NODO: { [string]: { [string]: boolean } } = {
	Colocandose = { Activo = true, Movil = true, Destruido = true },
	Activo = { Movil = true, Conectado = true, Consumido = true, Expirado = true, Destruido = true },
	Movil = { Activo = true, Conectado = true, Consumido = true, Expirado = true, Destruido = true },
	Conectado = { Activo = true, Movil = true, Consumido = true, Expirado = true, Destruido = true },
	Consumido = {},
	Expirado = {},
	Destruido = {},
}

local TRANS_FIGURA: { [string]: { [string]: boolean } } = {
	Valida = { Suspendida = true, EnUso = true, Consumida = true, Destruida = true, Expirada = true },
	Suspendida = { Valida = true, Destruida = true, Expirada = true },
	EnUso = { Valida = true, Suspendida = true, Consumida = true, Destruida = true, Expirada = true },
	Consumida = {},
	Destruida = {},
	Expirada = {},
}

function ReglasGeometria.TransicionNodo(desde: EstadoNodo, hacia: EstadoNodo): boolean
	local t = TRANS_NODO[desde]
	return t ~= nil and t[hacia] == true
end

function ReglasGeometria.TransicionFigura(desde: EstadoFigura, hacia: EstadoFigura): boolean
	local t = TRANS_FIGURA[desde]
	return t ~= nil and t[hacia] == true
end

-- ¿Un nodo en ese estado sigue en el plano (cuenta para el límite, se puede
-- conectar)?
function ReglasGeometria.NodoVivo(e: EstadoNodo): boolean
	return e == "Activo" or e == "Movil" or e == "Conectado" or e == "Colocandose"
end

-- Paso de un nodo móvil hacia `destino`: como mucho `velMax * dt` studs.
function ReglasGeometria.PasoMovil(pos: Vector3, destino: Vector3, velMax: number, dt: number): Vector3
	local d = destino - pos
	local max = math.max(0, velMax * dt)
	if d.Magnitude <= max or d.Magnitude < 1e-6 then
		return destino
	end
	return pos + d.Unit * max
end

return ReglasGeometria
