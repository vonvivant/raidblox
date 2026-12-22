--!strict
local Reglas = {}

-- Menor proporción primero. El UserId deshace empates sin depender del orden de la Party.
function Reglas.Antes(a: number, usuarioA: number, b: number, usuarioB: number): boolean
	return a < b or (a == b and usuarioA < usuarioB)
end

function Reglas.Presupuesto(pedido: number, ventana: number, total: number): number
	return math.max(0, math.min(pedido, ventana, total))
end

-- Un resultado por reserva, incluso si un rechazo y su devolución llegan en distinto orden.
function Reglas.Resultados(cantidad: number, completar: (number) -> ()): (number, boolean) -> ()
	local vistos: { [number]: boolean } = {}
	local pendientes, exitos = cantidad, 0
	return function(indice: number, ok: boolean)
		if indice % 1 ~= 0 or indice < 1 or indice > cantidad or vistos[indice] then
			return
		end
		vistos[indice] = true
		pendientes -= 1
		if ok then
			exitos += 1
		end
		if pendientes == 0 then
			completar(exitos)
		end
	end
end

return Reglas
