--!strict
-- SeleccionEspectador: reglas puras del espectador de la pantalla de muerte
-- (docs/interfaz.md, «Pantalla de muerte»). Las usan el servidor (validar el
-- pedido de foco) y MuerteUI (a quién mirar y dónde va la cámara). Probadas
-- en tests/espectador.spec.luau.
--
-- Con StreamingEnabled un compañero lejano puede no estar en el cliente
-- aunque el servidor lo autorice: el cliente pide al servidor que mueva el
-- foco de replicación (Player.ReplicationFocus + RequestStreamAroundAsync) y,
-- mientras no llega, muestra «Compañero fuera del alcance de visualización»
-- y prueba con otro, sin dejar la cámara en un personaje inexistente.

local SeleccionEspectador = {}

SeleccionEspectador.TEXTO_FUERA_DE_ALCANCE = "Compañero fuera del alcance de visualización"
SeleccionEspectador.TEXTO_SIN_COMPANEROS = "No hay compañeros para espectar"

-- Pedido de foco del cliente: nil = dejar de espectar. Devuelve (aceptado,
-- id). Solo un UserId entero, positivo y que el servidor haya autorizado
-- para este jugador (Party, vivo, misma instancia, sin sigilo).
function SeleccionEspectador.ValidarObjetivo(arg: unknown, permitidos: { number }): (boolean, number?)
	if arg == nil then
		return true, nil
	end
	if typeof(arg) ~= "number" then
		return false, nil
	end
	local n = arg :: number
	if n ~= n or n <= 0 or n ~= math.floor(n) or n > 2 ^ 53 then
		return false, nil
	end
	if not table.find(permitidos, n) then
		return false, nil
	end
	return true, n
end

export type Resultado = "Ok" | "SinCompaneros" | "FueraDeAlcance"

-- El siguiente compañero disponible (cargado en este cliente) a partir de
-- `actual`, en la dirección `paso` (1 o -1). Recorre la lista una sola vez
-- (nunca un bucle infinito). Si nadie está disponible, devuelve también el
-- siguiente de la lista (`pedir`) para pedir su foco al servidor.
function SeleccionEspectador.Siguiente(
	lista: { number },
	actual: number?,
	paso: number,
	disponible: (number) -> boolean
): (number?, Resultado, number?)
	local n = #lista
	if n == 0 then
		return nil, "SinCompaneros", nil
	end
	local dir = if paso < 0 then -1 else 1
	local desde = if actual then table.find(lista, actual) else nil
	local inicio = if desde then desde else (if dir > 0 then 0 else 1)
	local primero: number? = nil
	for k = 1, n do
		local i = ((inicio - 1 + dir * k) % n) + 1
		local id = lista[i]
		if primero == nil then
			primero = id
		end
		if disponible(id) then
			return id, "Ok", nil
		end
	end
	return nil, "FueraDeAlcance", primero
end

-- Dónde tiene que estar la cámara: en el compañero solo si el jugador sigue
-- caído, está espectando y ese compañero está cargado; en cualquier otro
-- caso (revivió, reapareció, el compañero no está), en el personaje propio.
function SeleccionEspectador.Camara(estado: string, espectando: number?, disponible: boolean): "Propio" | "Companero"
	local caido = estado == "Caido" or estado == "Reservado"
	if caido and espectando ~= nil and disponible then
		return "Companero"
	end
	return "Propio"
end

return SeleccionEspectador
