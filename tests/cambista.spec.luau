--!nocheck
-- Pruebas del Cambista: que lo que el NPC promete y lo que entrega sean el
-- mismo número, a cualquier tasa de conversión.
--
-- Por qué existen: hasta el 06/12 las tres descripciones decían "Recibís
-- 5 / 50 / 500 de oro" escritas a mano, y el oro verdadero salía de
-- `Cambio.OroPorHonor`. Coincidían por casualidad —`floor(10 * 0.5) = 5`— así
-- que nada se veía raro. El día que alguien tocara la constante, las tres
-- descripciones habrían mentido y ninguna prueba lo habría notado. Un jugador
-- al que el NPC le promete 5 y le da 3 no reporta "cambió la constante":
-- reporta que el juego le robó.
--
-- Lo que arregló el bug no fue una prueba sino la estructura: las
-- descripciones ahora se generan desde la misma constante, así que un cambio
-- de tasa las mueve a las tres y divergir es imposible. Lo verifiqué: cambiar
-- la tasa a 0.3 no hace fallar ninguna de estas pruebas, porque ya no hay nada
-- que pueda quedar desalineado.
--
-- Entonces, para que quede claro qué cubre cada una:
--   * la primera atrapa una descripción escrita a mano con el número
--     equivocado, que es el único camino que queda para volver a mentir;
--   * la tercera atrapa un error en la fórmula, porque compara contra valores
--     calculados a mano y no contra la misma expresión que prueba.
-- Las dos fallan si se las muta, y eso está verificado.
--
-- Lo que NO demuestran: que el número llegue a la pantalla. En la ventana el
-- botón muestra la `Etiqueta` ("10 honor", lo que el jugador paga), porque
-- tiene prioridad sobre la cotización en el cliente; el oro que va a recibir
-- lo lee en la descripción. Eso se prueba con Play y lo informa una persona.

local C = cargar("ReplicatedStorage/Configs/NpcArquetiposConfig")

local LOTES = { 10, 100, 1000 }

prueba("cambista: la descripción de cada servicio dice el oro que la fórmula entrega", function()
	local cambista = C.Arquetipos.Prestamista
	exigir(cambista ~= nil, "no existe el arquetipo Prestamista")
	local servicios = cambista.Servicios or {}
	exigir(#servicios == 3, "el Cambista tiene que tener tres lotes, tiene " .. #servicios)

	for _, s in servicios do
		exigir(s.Lote ~= nil, s.Id .. " no declara Lote")
		exigir(s.Cotiza == true, s.Id .. " tiene que cotizar")
		exigir(s.Accion == "CambiarHonor", s.Id .. " tiene que usar la acción CambiarHonor")

		-- El número que lee el jugador, sacado del texto, contra la fórmula.
		-- Hoy los dos salen de la misma expresión, así que esto no puede fallar
		-- por un cambio de tasa: falla si alguien vuelve a escribir el texto a
		-- mano con otro número.
		local escrito = tonumber(string.match(s.Descripcion, "(%d+)"))
		exigir(escrito ~= nil, s.Id .. " no dice ningún número en su descripción: " .. s.Descripcion)
		local calculado = C.OroDeLote(s.Lote)
		exigir(
			escrito == calculado,
			string.format("%s promete %d de oro y la fórmula entrega %d (lote %d)", s.Id, escrito, calculado, s.Lote)
		)
		exigir(calculado >= 1, s.Id .. " entregaría " .. calculado .. " de oro: ningún lote puede dar cero")
	end
end)

prueba("cambista: los tres ids se pueden buscar en el repo", function()
	local esperados = { Cambiar10 = true, Cambiar100 = true, Cambiar1000 = true }
	for _, s in C.Arquetipos.Prestamista.Servicios do
		exigir(esperados[s.Id], "id inesperado: " .. tostring(s.Id))
		esperados[s.Id] = nil
	end
	local faltan = {}
	for id in esperados do
		table.insert(faltan, id)
	end
	exigir(#faltan == 0, "faltan servicios: " .. table.concat(faltan, ", "))
end)

prueba("cambista: la fórmula es correcta a tasas distintas de la actual", function()
	-- Valores calculados a mano, no con la misma expresión que se prueba: si
	-- la fórmula y la expectativa salieran del mismo cálculo, la prueba pasaría
	-- siempre y no diría nada.
	local casos = {
		{ tasa = 0.5, oro = { 5, 50, 500 } }, -- la de hoy
		{ tasa = 1, oro = { 10, 100, 1000 } }, -- uno a uno
		{ tasa = 2, oro = { 20, 200, 2000 } }, -- más oro que honor
		{ tasa = 0.33, oro = { 3, 33, 330 } }, -- redondea para abajo: 3.3 -> 3
		{ tasa = 0.07, oro = { 0, 7, 70 } }, -- el lote chico daría cero
	}
	for _, caso in casos do
		for i, lote in LOTES do
			local dio = C.OroDeLote(lote, caso.tasa)
			exigir(
				dio == caso.oro[i],
				string.format(
					"a tasa %s, el lote %d tendría que dar %d y dio %d",
					tostring(caso.tasa),
					lote,
					caso.oro[i],
					dio
				)
			)
		end
	end
end)

prueba("cambista: nunca devuelve oro negativo ni fracciones", function()
	for _, lote in LOTES do
		local oro = C.OroDeLote(lote)
		exigir(oro == math.floor(oro), "el oro tiene que ser entero, dio " .. tostring(oro))
		exigir(oro >= 0, "el oro no puede ser negativo, dio " .. tostring(oro))
	end
	-- Un lote de cero o negativo no puede generar oro. La acción además exige
	-- lote >= 1 y oro >= 1 antes de tocar los datos del jugador.
	exigir(C.OroDeLote(0) == 0, "el lote cero tendría que dar cero")
	exigir(C.OroDeLote(-100) <= 0, "un lote negativo no puede dar oro positivo")
end)

prueba("cambista: la tasa exportada y la fórmula no pueden divergir", function()
	-- `Cambio.OroPorHonor` quedó para quien solo quiera la tasa. Si alguien
	-- cambiara una de las dos sin la otra, esto lo encuentra.
	local tasa = C.Cambio.OroPorHonor
	exigir(type(tasa) == "number" and tasa > 0, "Cambio.OroPorHonor tiene que ser un número positivo")
	for _, lote in LOTES do
		exigir(
			C.OroDeLote(lote) == math.floor(lote * tasa),
			"OroDeLote no coincide con Cambio.OroPorHonor en el lote " .. lote
		)
	end
end)
