--!strict
-- ReglasArchimago: las cuentas puras del Archimago (docs/archimago.md). Sin
-- servicios de Roblox: las usa ArchimagoManager y las prueban
-- tests/archimago-reglas.spec.luau fuera de Roblox.

local ArchimagoConfig = require(script.Parent.Parent.Configs.ArchimagoConfig)

local ReglasArchimago = {}

local function finito(x: number): boolean
	return x == x and x > -math.huge and x < math.huge
end

-- Capacidad de la Barrera Arcana: base + factor·poder, nunca negativa.
function ReglasArchimago.CapacidadBarrera(base: number, factor: number, poder: number): number
	local c = base + factor * (if finito(poder) then math.max(0, poder) else 0)
	return if finito(c) then math.max(0, math.floor(c)) else 0
end

-- Cuánto absorbe la barrera de un golpe de `cantidad`: el mínimo entre la
-- parte absorbible, lo que le queda y lo que el maná alcanza a pagar
-- (`manaPorPunto` de maná por punto). Entero hacia abajo: nunca absorbe más
-- de lo que se puede pagar. Sin maná, no absorbe nada.
function ReglasArchimago.AbsorcionBarrera(
	cantidad: number,
	porcentaje: number,
	restante: number,
	mana: number,
	manaPorPunto: number
): number
	if not (finito(cantidad) and finito(restante) and finito(mana)) or cantidad <= 0 then
		return 0
	end
	local absorbible = cantidad * math.clamp(porcentaje, 0, 100) / 100
	local pagable = if manaPorPunto > 0 then mana / manaPorPunto else math.huge
	local a = math.floor(math.min(absorbible, math.max(0, restante), math.max(0, pagable)))
	return math.max(0, a)
end

-- Frío de la Ventisca: cada pulso suma 1; al llegar al umbral congela, una
-- sola vez por objetivo y por ventisca (después sigue sumando sin congelar).
function ReglasArchimago.SumarFrio(nivel: number, umbral: number, yaCongelado: boolean): (number, boolean)
	local nuevo = nivel + 1
	return nuevo, (not yaCongelado) and nuevo >= umbral
end

-- Posiciones del Cataclismo: EXACTAMENTE `n`, la primera en el centro y las
-- demás repartidas en un anillo dentro del área (nunca fuera de `area`).
function ReglasArchimago.PosicionesCataclismo(centro: Vector3, area: number, n: number, giro: number): { Vector3 }
	local cantidad = math.max(0, math.floor(n))
	local salida: { Vector3 } = {}
	if cantidad == 0 then
		return salida
	end
	table.insert(salida, centro)
	local r = math.max(0, area) * 0.6
	for i = 1, cantidad - 1 do
		local a = giro + (i - 1) * (2 * math.pi / math.max(1, cantidad - 1))
		table.insert(salida, centro + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
	end
	return salida
end

-- Reparto del presupuesto del Apocalipsis: fracciones normalizadas a 1 (un
-- solo presupuesto total), en orden fijo Fuego, Hielo, Eléctrico.
function ReglasArchimago.RepartoApocalipsis(reparto: { [string]: number }): { { Elemento: string, Fraccion: number } }
	local orden = { "Fuego", "Hielo", "Electrico" }
	local total = 0
	for _, e in orden do
		local v = reparto[e]
		if typeof(v) == "number" and finito(v) and v > 0 then
			total += v
		end
	end
	local salida = {}
	if total <= 0 then
		return salida
	end
	for _, e in orden do
		local v = reparto[e]
		if typeof(v) == "number" and finito(v) and v > 0 then
			table.insert(salida, { Elemento = e, Fraccion = v / total })
		end
	end
	return salida
end

-- Daño que devuelve el Espejo: `porcentaje` % de la vida que sacó el golpe.
function ReglasArchimago.Reflejo(vidaPerdida: number, porcentaje: number): number
	if not finito(vidaPerdida) or vidaPerdida <= 0 then
		return 0
	end
	return math.floor(vidaPerdida * math.clamp(porcentaje, 0, 100) / 100)
end

-- ¿Se puede disparar otro rayo de la Sobrecarga? Como mucho `porSegundo` en
-- el último segundo y `porCast` en toda la activación. Limpia lo viejo.
function ReglasArchimago.ProcPermitido(
	recientes: { number },
	usados: number,
	t: number,
	porSegundo: number,
	porCast: number
): boolean
	for i = #recientes, 1, -1 do
		if t - recientes[i] >= 1 then
			table.remove(recientes, i)
		end
	end
	return usados < porCast and #recientes < porSegundo
end

-- Factor de recarga del Pozo para una recarga base `cd`: −`reduccion` %, sin
-- bajar de `piso` segundos (si el piso no deja reducir, 1).
function ReglasArchimago.FactorRecargaPozo(cd: number, reduccion: number, piso: number): number
	if not finito(cd) or cd <= 0 then
		return 1
	end
	local f = 1 - math.clamp(reduccion, 0, 50) / 100
	return math.clamp(math.max(f, piso / cd), f, 1)
end

type ConEfectos = { Id: string, Efectos: { any }? }

local function elementoDe(hab: ConEfectos?): string?
	if not hab then
		return nil
	end
	return ArchimagoConfig.Elementos[hab.Id]
end

-- ¿Es un hechizo eléctrico (para la Sobrecarga)? Por el catálogo o porque
-- uno de sus efectos es eléctrico.
function ReglasArchimago.EsElectrico(hab: ConEfectos?): boolean
	if not hab then
		return false
	end
	if elementoDe(hab) == "Electrico" then
		return true
	end
	local efectos = hab.Efectos
	if efectos then
		for _, e in efectos do
			if typeof(e) == "table" and e.Elemento == "Electrico" then
				return true
			end
		end
	end
	return false
end

-- ¿Lo potencia el Avatar? Fuego, hielo o electricidad del Archimago (no el
-- arcano, no lo de otras clases).
function ReglasArchimago.EsElemental(hab: ConEfectos?): boolean
	local e = elementoDe(hab)
	return e == "Fuego" or e == "Hielo" or e == "Electrico"
end

return ReglasArchimago
