--!strict
-- SubastaConfig: reglas puras de la Casa de Subastas, en particular de las
-- publicaciones **por puja**.
--
-- Son funciones puras (no tocan nada): el servidor las usa para validar y
-- cobrar, y la ventana para mostrar cuánto hay que ofrecer. El servidor nunca
-- confía en lo que calcule el cliente.
--
-- Una publicación puede ser de dos tipos:
--   "Precio"  el de siempre: hay un precio y el primero que paga se lo lleva.
--   "Puja"    `Precio` es el precio inicial y los jugadores ofrecen de a poco.
--             El oro de cada puja se cobra en el momento; al quedar superada,
--             vuelve por el buzón. Si no se cobrara, la misma moneda podría
--             pujar en diez subastas a la vez.
--
-- Las publicaciones viejas no tienen `Tipo`: valen como "Precio".

local GameConfig = require(script.Parent.GameConfig)

export type Tipo = "Precio" | "Puja"

-- Lo que la ventana y el servidor necesitan saber de una publicación para
-- razonar sobre pujas. Es un subconjunto de la publicación real: así las
-- mismas funciones sirven con el resumen que viaja al cliente.
export type Publicacion = {
	Tipo: Tipo?,
	Precio: number,
	Puja: number?, -- puja más alta (nil = todavía nadie pujó)
	PujadorId: number?,
	Pujas: number?,
	Extensiones: number?,
	Expira: number,
	Estado: string?,
	VendedorId: number?,
}

local CFG = GameConfig.Subastas
local PUJA = CFG.Puja

local SubastaConfig = {}

SubastaConfig.Tipos = { Precio = true, Puja = true } :: { [string]: boolean }

function SubastaConfig.EsPuja(p: Publicacion): boolean
	return p.Tipo == "Puja"
end

-- Cuánto ofrece hoy la puja más alta (0 si nadie pujó).
function SubastaConfig.PujaActual(p: Publicacion): number
	local puja = p.Puja
	return if typeof(puja) == "number" then math.max(0, math.floor(puja)) else 0
end

-- Lo mínimo que hay que ofrecer ahora. La primera puja paga el precio inicial;
-- después, hay que superar la puja actual por el 5% o por el piso, el que sea
-- más alto (si no, se podría ganar una subasta de un millón por una moneda).
function SubastaConfig.MinimaPuja(p: Publicacion): number
	local actual = SubastaConfig.PujaActual(p)
	if actual <= 0 then
		return math.max(CFG.PrecioMinimo, math.floor(p.Precio))
	end
	local paso = math.max(PUJA.IncrementoPiso, math.ceil(actual * PUJA.IncrementoMinimo))
	return actual + paso
end

-- ¿Ese monto sirve como puja? (No mira quién puja ni el estado: eso lo
-- resuelve el servidor, que es el único que ve la publicación de verdad.)
function SubastaConfig.MontoValido(p: Publicacion, monto: number): boolean
	if typeof(monto) ~= "number" or monto ~= math.floor(monto) or monto ~= monto then
		return false
	end
	return monto >= SubastaConfig.MinimaPuja(p) and monto <= CFG.PrecioMaximo
end

-- Una puja en los últimos minutos corre el cierre, hasta un tope de
-- extensiones: así no se gana apareciendo un segundo antes del final, y
-- tampoco se puede estirar una subasta para siempre.
function SubastaConfig.NuevoCierre(p: Publicacion, ahora: number): number
	local extensiones = if typeof(p.Extensiones) == "number" then p.Extensiones else 0
	if extensiones >= PUJA.MaxExtensiones then
		return p.Expira
	end
	if p.Expira - ahora > PUJA.ExtensionSegundos then
		return p.Expira
	end
	return ahora + PUJA.ExtensionSegundos
end

function SubastaConfig.SeExtiende(p: Publicacion, ahora: number): boolean
	return SubastaConfig.NuevoCierre(p, ahora) > p.Expira
end

-- Una subasta con pujas no se puede cancelar: si se pudiera, el vendedor
-- esperaría a ver la oferta y la retiraría cuando no le gusta.
function SubastaConfig.PuedeCancelar(p: Publicacion): boolean
	return not (SubastaConfig.EsPuja(p) and SubastaConfig.PujaActual(p) > 0)
end

-- Oro que le queda al vendedor después del impuesto.
function SubastaConfig.Neto(monto: number): number
	return monto - math.floor(monto * CFG.Impuesto)
end

-- Depósito que se cobra (y se quema) al publicar. En una puja se calcula sobre
-- el precio inicial: es lo único que se conoce al publicar.
function SubastaConfig.Deposito(precio: number): number
	return math.max(1, math.floor(precio * CFG.Deposito))
end

-- Lo que paga el que se la lleva: la puja ganadora, o el precio si es de las
-- de precio fijo.
function SubastaConfig.PrecioFinal(p: Publicacion): number
	if SubastaConfig.EsPuja(p) then
		return SubastaConfig.PujaActual(p)
	end
	return math.floor(p.Precio)
end

-- Texto corto para la ventana: qué hay que pagar y cómo.
function SubastaConfig.Texto(p: Publicacion): string
	if not SubastaConfig.EsPuja(p) then
		return `{math.floor(p.Precio)} de oro`
	end
	local actual = SubastaConfig.PujaActual(p)
	if actual <= 0 then
		return `desde {math.floor(p.Precio)} de oro`
	end
	return `puja: {actual} de oro`
end

return SubastaConfig
