--!nocheck
-- Backstab, visión y puntos de combo: las cuentas puras.
--
-- Son las del documento maestro (pruebas 1-26 de la sección 37) que se pueden
-- hacer sin un servidor: de frente no hay espalda, de costado depende del
-- ángulo, detrás sí, girar el objetivo lo recalcula, un salto encima no
-- cuenta; y los combos no pasan del máximo, no se usan dos veces, no se
-- trasladan de objetivo y vencen.

local G = cargar("ReplicatedStorage/Modules/Geometria")
local C = cargar("ReplicatedStorage/Modules/Combos")

local UMBRAL = -0.5
local ORIGEN = Vector3.new(0, 0, 0)
local MIRA_NORTE = Vector3.new(0, 0, -1) -- el objetivo mira hacia -Z

prueba("espalda: de frente no", function()
	exigir(not G.EsEspalda(ORIGEN, MIRA_NORTE, Vector3.new(0, 0, -5), UMBRAL), "de frente contó como espalda")
end)

prueba("espalda: detrás sí", function()
	exigir(G.EsEspalda(ORIGEN, MIRA_NORTE, Vector3.new(0, 0, 5), UMBRAL), "detrás no contó como espalda")
end)

prueba("espalda: de costado no, en diagonal trasera sí", function()
	exigir(not G.EsEspalda(ORIGEN, MIRA_NORTE, Vector3.new(5, 0, 0), UMBRAL), "un costado exacto contó como espalda")
	-- 45° detrás: producto punto -0,707, menor que -0,5.
	exigir(G.EsEspalda(ORIGEN, MIRA_NORTE, Vector3.new(4, 0, 4), UMBRAL), "45° detrás tendría que contar")
	-- 70° desde el costado hacia atrás ≈ -0,34: no llega al umbral del documento.
	exigir(
		not G.EsEspalda(ORIGEN, MIRA_NORTE, Vector3.new(5, 0, 1.8), UMBRAL),
		"casi de costado no tendría que contar"
	)
end)

prueba("espalda: girar el objetivo recalcula", function()
	local atacante = Vector3.new(0, 0, 5)
	exigir(G.EsEspalda(ORIGEN, MIRA_NORTE, atacante, UMBRAL), "detrás tendría que contar")
	exigir(not G.EsEspalda(ORIGEN, Vector3.new(0, 0, 1), atacante, UMBRAL), "si el objetivo se da vuelta, ya no")
end)

prueba("espalda: saltar encima no es estar detrás", function()
	exigir(not G.EsEspalda(ORIGEN, MIRA_NORTE, Vector3.new(0, 6, 0), UMBRAL), "estar encima contó como espalda")
	-- Detrás y más alto: cuenta igual, porque se mide en el plano.
	exigir(
		G.EsEspalda(ORIGEN, MIRA_NORTE, Vector3.new(0, 3, 5), UMBRAL),
		"detrás y en un escalón tendría que contar"
	)
end)

prueba("espalda: el umbral es configurable", function()
	local casiCostado = Vector3.new(5, 0, 1.8)
	exigir(G.EsEspalda(ORIGEN, MIRA_NORTE, casiCostado, -0.3), "con un umbral más permisivo tendría que contar")
end)

prueba("visión: delante sí, detrás no, pegado siempre", function()
	exigir(G.EnVision(ORIGEN, MIRA_NORTE, Vector3.new(0, 0, -5), 60), "delante tendría que verse")
	exigir(not G.EnVision(ORIGEN, MIRA_NORTE, Vector3.new(0, 0, 5), 60), "detrás no tendría que verse")
	exigir(not G.EnVision(ORIGEN, MIRA_NORTE, Vector3.new(5, 0, 0), 60), "un costado exacto queda fuera de 120°")
	exigir(G.EnVision(ORIGEN, MIRA_NORTE, Vector3.new(5, 0, 0), 90), "con 180° el costado se ve")
	exigir(G.EnVision(ORIGEN, MIRA_NORTE, Vector3.new(0.2, 0, 0.2), 60), "pegado se ve siempre")
end)

prueba("paso sombra: el primer punto queda detrás y a la distancia pedida", function()
	local puntos = G.PuntosDetras(ORIGEN, MIRA_NORTE, 6)
	exigir(#puntos == 4, "tendría que haber un punto principal y tres de reserva")
	exigir((puntos[1] - Vector3.new(0, 0, 6)).Magnitude < 1e-6, "el principal tendría que estar 6 studs detrás")
	for i, p in puntos do
		exigir(G.EsEspalda(ORIGEN, MIRA_NORTE, p, UMBRAL), `el punto {i} no queda detrás del objetivo`)
	end
end)

local MAX, EXP = 5, 10

prueba("combos: suman sobre el mismo objetivo y no pasan del máximo", function()
	local e = C.Nuevo()
	local lobo = {}
	for i = 1, 7 do
		C.Sumar(e, lobo, 1, i, MAX, EXP)
	end
	exigir(C.Vigentes(e, lobo, 7, EXP) == 5, `tendrían que quedar 5, quedaron {C.Vigentes(e, lobo, 7, EXP)}`)
end)

prueba("combos: nunca negativos", function()
	local e = C.Nuevo()
	local lobo = {}
	C.Sumar(e, lobo, -3, 1, MAX, EXP)
	exigir(e.Puntos == 0, "un aporte negativo no puede restar")
end)

prueba("combos: consumir los usa una sola vez", function()
	local e = C.Nuevo()
	local lobo = {}
	C.Sumar(e, lobo, 3, 1, MAX, EXP)
	exigir(C.Consumir(e, lobo, 2, EXP) == 3, "el finalizador tendría que usar los 3")
	exigir(C.Consumir(e, lobo, 2, EXP) == 0, "un segundo finalizador en el mismo instante no puede usar nada")
end)

prueba("combos: no se trasladan de un objetivo a otro", function()
	local e = C.Nuevo()
	local lobo, oso = {}, {}
	C.Sumar(e, lobo, 4, 1, MAX, EXP)
	exigir(C.Vigentes(e, oso, 2, EXP) == 0, "los combos del lobo no valen contra el oso")
	C.Sumar(e, oso, 1, 2, MAX, EXP)
	exigir(C.Vigentes(e, oso, 2, EXP) == 1, "pegarle al oso empieza de cero")
	exigir(C.Vigentes(e, lobo, 2, EXP) == 0, "y los del lobo se perdieron")
end)

prueba("combos: vencen a los 10 s sin generar", function()
	local e = C.Nuevo()
	local lobo = {}
	C.Sumar(e, lobo, 3, 100, MAX, EXP)
	exigir(C.Vigentes(e, lobo, 109, EXP) == 3, "a los 9 s siguen")
	exigir(C.Vigentes(e, lobo, 111, EXP) == 0, "a los 11 s vencieron")
	exigir(C.Consumir(e, lobo, 111, EXP) == 0, "un finalizador con combos vencidos no usa nada")
end)

prueba("combos: generar renueva la expiración", function()
	local e = C.Nuevo()
	local lobo = {}
	C.Sumar(e, lobo, 1, 100, MAX, EXP)
	C.Sumar(e, lobo, 1, 108, MAX, EXP)
	exigir(C.Vigentes(e, lobo, 115, EXP) == 2, "el segundo golpe tendría que renovar los 10 s")
end)

prueba("combos: descartar al morir el objetivo", function()
	local e = C.Nuevo()
	local lobo = {}
	C.Sumar(e, lobo, 4, 1, MAX, EXP)
	C.Descartar(e)
	exigir(C.Vigentes(e, lobo, 1, EXP) == 0, "después de descartar no queda nada")
	exigir(e.Objetivo == nil, "no puede quedar atado a un NPC que ya no existe")
end)

prueba("combos: multiplicador de apertura y de finalizador", function()
	local m, f = C.Multiplicador(false, 1.5, 0, nil)
	exigir(m == 1 and f == false, "golpe común: x1 sin crítico forzado")
	m, f = C.Multiplicador(true, 1.5, 0, nil)
	exigir(m == 1.5 and f == false, "apertura: x1.5 sin forzar crítico")
	m, f = C.Multiplicador(false, 1.5, 0, 0.4)
	exigir(m == 1 and f == false, "finalizador sin puntos: golpe común")
	m, f = C.Multiplicador(false, 1.5, 5, 0.4)
	exigir(math.abs(m - 3) < 1e-9 and f == true, `5 puntos a 40 %: x3 y crítico (dio {m})`)
	m, f = C.Multiplicador(true, 1.5, 2, 0.4)
	exigir(math.abs(m - 1.5 * 1.8) < 1e-9 and f == true, "apertura y finalizador se multiplican")
end)
