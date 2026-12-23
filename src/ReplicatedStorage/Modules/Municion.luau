--!strict
-- Municion: el libro de cobros de munición y la regla de reembolso.
--
-- Política (docs/arquero.md §5.2): se cobra al confirmar el disparo; si
-- después de cobrar el proyectil no se puede crear, se devuelve UNA vez. El
-- libro guarda cada cobro por id de disparo y marca el reembolso, así que
-- devolver dos veces el mismo disparo no da flechas gratis. Puro: el
-- servidor (ArqueroManager) lo usa con DataManager y tests/municion.spec lo
-- prueba.

local Municion = {}

-- `Usadas`: cuántas de las cobradas ya salieron (la ráfaga las va marcando).
export type Cobro = { ItemId: string, Cantidad: number, Usadas: number, Devuelto: boolean, En: number }
export type Libro = { Cobros: { [string]: Cobro }, Orden: { string }, Maximo: number }

-- `maximo`: cuántos cobros recuerda (los viejos se olvidan; un reembolso
-- llega en el mismo frame, no minutos después).
function Municion.Libro(maximo: number?): Libro
	return { Cobros = {}, Orden = {}, Maximo = maximo or 64 }
end

-- Cantidad a cobrar para un disparo: entero ≥ 1 (una habilidad mal escrita
-- no puede disparar gratis ni cobrar fracciones).
function Municion.Costo(cantidad: number?): number
	local c = cantidad or 1
	if c ~= c or c == math.huge then
		return 1
	end
	return math.max(1, math.floor(c))
end

-- Anota un cobro hecho. Un id repetido no se anota dos veces (devuelve false).
function Municion.Anotar(libro: Libro, id: string, itemId: string, cantidad: number, ahora: number): boolean
	if libro.Cobros[id] then
		return false
	end
	libro.Cobros[id] = { ItemId = itemId, Cantidad = cantidad, Usadas = 0, Devuelto = false, En = ahora }
	table.insert(libro.Orden, id)
	while #libro.Orden > libro.Maximo do
		local viejo = table.remove(libro.Orden, 1)
		if viejo then
			libro.Cobros[viejo] = nil
		end
	end
	return true
end

-- Qué hay que devolver por el disparo `id`, una sola vez: (itemId, cantidad)
-- o nil si nunca se cobró o ya se devolvió.
function Municion.Reembolsar(libro: Libro, id: string): (string?, number)
	local cobro = libro.Cobros[id]
	if not cobro or cobro.Devuelto then
		return nil, 0
	end
	cobro.Devuelto = true
	return cobro.ItemId, cobro.Cantidad
end

-- Marca `n` unidades del cobro como disparadas. No pasa de lo cobrado ni
-- marca después de cerrar. Devuelve si pudo.
function Municion.Usar(libro: Libro, id: string, n: number): boolean
	local cobro = libro.Cobros[id]
	if not cobro or cobro.Devuelto or n < 1 or n ~= n or cobro.Usadas + n > cobro.Cantidad then
		return false
	end
	cobro.Usadas += math.floor(n)
	return true
end

-- Cierra un cobro parcial (la ráfaga terminó o se cortó): devuelve una sola
-- vez lo que no se disparó. (itemId, cantidad) o nil si no hay nada.
function Municion.Cerrar(libro: Libro, id: string): (string?, number)
	local cobro = libro.Cobros[id]
	if not cobro or cobro.Devuelto then
		return nil, 0
	end
	cobro.Devuelto = true
	local sobran = cobro.Cantidad - cobro.Usadas
	if sobran <= 0 then
		return nil, 0
	end
	return cobro.ItemId, sobran
end

return Municion
