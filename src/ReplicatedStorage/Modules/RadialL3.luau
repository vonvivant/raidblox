--!strict
-- RadialL3: la lógica del botón L3 del gamepad, sin Roblox (se prueba en
-- tests/radial-l3.spec.luau). La interfaz vive en AccionesRadialUI.client.
--
--   * Pulsación corta (< Umbral): montar o desmontar.
--   * Mantener ≥ Umbral: se abre el menú radial con las acciones disponibles.
--     Se elige con el stick derecho; al soltar L3 se ejecuta la elegida. Con
--     el stick al centro, soltar cancela.
--   * Mantener ≥ Umbral sin acciones: soltar no hace nada. Nunca una
--     pulsación larga termina en montura por accidente.

local RadialL3 = {}
local requisitos: { [string]: () -> boolean } = {}

export type Estado = { Presionado: boolean, Desde: number, Abierto: boolean }
export type Resultado = "Montura" | "Accion" | "Cancelar" | "Nada"

function RadialL3.Nuevo(): Estado
	return { Presionado = false, Desde = 0, Abierto = false }
end

function RadialL3.Presionar(e: Estado, ahora: number)
	if e.Presionado then
		return
	end
	e.Presionado = true
	e.Desde = ahora
	e.Abierto = false
end

-- Cada cuadro mientras se mantiene. Devuelve true en el instante en que hay
-- que abrir el menú (una sola vez por pulsación).
function RadialL3.Tick(e: Estado, ahora: number, umbral: number): boolean
	if not e.Presionado or e.Abierto then
		return false
	end
	if ahora >= e.Desde + umbral then
		e.Abierto = true
		return true
	end
	return false
end

-- Al soltar. `seleccion` es la opción bajo el stick (o nil).
function RadialL3.Soltar(e: Estado, ahora: number, umbral: number, seleccion: number?): Resultado
	if not e.Presionado then
		return "Nada"
	end
	e.Presionado = false
	if e.Abierto then
		e.Abierto = false
		return if seleccion then "Accion" else "Cancelar"
	end
	return if ahora < e.Desde + umbral then "Montura" else "Cancelar"
end

-- Algo interrumpió (se abrió el chat, murió, cambió de clase): se olvida la
-- pulsación sin ejecutar nada.
function RadialL3.Cancelar(e: Estado)
	e.Presionado = false
	e.Abierto = false
end

-- Qué opción señala el stick: `n` sectores iguales, el 1 arriba y en sentido
-- horario. `y` positivo es arriba (como Thumbstick2). nil si el stick está en
-- la zona muerta o no hay opciones.
function RadialL3.Centrado(x: number, y: number, zonaMuerta: number): boolean
	return x * x + y * y < zonaMuerta * zonaMuerta
end

function RadialL3.Sector(n: number, x: number, y: number, zonaMuerta: number): number?
	if n <= 0 or x ~= x or y ~= y or RadialL3.Centrado(x, y, zonaMuerta) then
		return nil
	end
	local angulo = math.atan2(x, y) -- 0 arriba, positivo a la derecha
	if angulo < 0 then
		angulo += 2 * math.pi
	end
	local ancho = 2 * math.pi / n
	return math.floor((angulo + ancho / 2) / ancho) % n + 1
end

function RadialL3.RegistrarRequisito(nombre: string, disponible: () -> boolean)
	assert(requisitos[nombre] == nil, `{nombre}: requisito del radial duplicado`)
	requisitos[nombre] = disponible
end

-- La interfaz consulta requisitos locales al abrir, al pintar y al soltar.
function RadialL3.Cumple(nombre: string?): boolean
	if nombre == nil then
		return true
	end
	local disponible = requisitos[nombre]
	return disponible ~= nil and disponible()
end

function RadialL3.Disponibles<A>(acciones: { A }, requisito: (A) -> string?): { A }
	local salida: { A } = {}
	for _, a in acciones do
		if RadialL3.Cumple(requisito(a)) then
			table.insert(salida, a)
		end
	end
	return salida
end

return RadialL3
