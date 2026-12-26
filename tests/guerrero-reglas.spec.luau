--!nocheck
-- Guerrero (25/12): las cuentas puras de ReglasGuerrero.

local R = cargar("ReplicatedStorage/Modules/ReglasGuerrero")

prueba("guerrero reglas: la Furia respeta golpe, crítico, tope por segundo y máximo", function()
	local f, g = R.GanarFuria(0, 6, 4, false, 1, 0, 24, 100)
	exigir(f == 6 and g == 6, `golpe normal: {f}/{g}`)
	f, g = R.GanarFuria(0, 6, 4, true, 1, 0, 24, 100)
	exigir(f == 10 and g == 10, `crítico: {f}/{g}`)
	f, g = R.GanarFuria(0, 6, 4, false, 2, 0, 24, 100)
	exigir(f == 12, `con factor 2: {f}`)
	-- Tope por segundo: con 20 ya ganados solo entran 4 más.
	f, g = R.GanarFuria(30, 6, 4, false, 1, 20, 24, 100)
	exigir(f == 34 and g == 4, `tope por segundo: {f}/{g}`)
	f, g = R.GanarFuria(30, 6, 4, false, 1, 24, 24, 100)
	exigir(f == 30 and g == 0, "con el tope lleno no gana")
	-- Máximo.
	f, g = R.GanarFuria(98, 6, 4, true, 1, 0, 24, 100)
	exigir(f == 100 and g == 2, `máximo: {f}/{g}`)
	-- Basura: nunca gana ni rompe el valor.
	f, g = R.GanarFuria(0 / 0, 6, 4, false, 1, 0, 24, 100)
	exigir(f == 0 and g == 0, "NaN en la Furia")
	f, g = R.GanarFuria(50, 6, 4, false, math.huge, 0, 24, 100)
	exigir(f == 50 and g == 0, "factor infinito")
	f, g = R.GanarFuria(50, 6, 4, false, -3, 0, 24, 100)
	exigir(f == 50 and g == 0, "factor negativo")
	-- Muchos golpes en un segundo nunca pasan el tope.
	local furia, usado = 0, 0
	for _ = 1, 50 do
		local n, gana = R.GanarFuria(furia, 6, 4, true, 2, usado, 24, 100)
		furia, usado = n, usado + gana
	end
	exigir(usado == 24 and furia == 24, `spam: {usado}`)
end)

prueba("guerrero reglas: pagar Furia es todo o nada", function()
	local ok, q = R.PagarFuria(40, 20)
	exigir(ok and q == 20, "paga")
	ok, q = R.PagarFuria(19, 20)
	exigir(not ok and q == 19, "no alcanza: no toca nada")
	ok, q = R.PagarFuria(20, 20)
	exigir(ok and q == 0, "justo")
	ok, q = R.PagarFuria(0 / 0, 20)
	exigir(not ok, "NaN no paga")
	ok, q = R.PagarFuria(50, -10)
	exigir(q <= 50, "costo negativo no regala Furia")
	-- Dos cobros de 40 con 60: el segundo falla.
	local a, r = R.PagarFuria(60, 40)
	local b = R.PagarFuria(r, 40)
	exigir(a and not b, "doble cobro")
end)

prueba("guerrero reglas: decaimiento, combos y remate", function()
	exigir(R.Decaer(50, 5, 2) == 40, "decae 5 por segundo")
	exigir(R.Decaer(3, 5, 2) == 0, "nunca negativa")
	exigir(R.Decaer(50, 5, 0 / 0) == 50, "dt NaN no toca")
	exigir(R.SumarCombo(4, 1, 5) == 5 and R.SumarCombo(5, 3, 5) == 5, "tope de combos")
	exigir(R.SumarCombo(2, -4, 5) == 2, "no resta")
	exigir(R.MultiplicadorRemate(0, 0.4) == 1, "sin combos")
	exigir(math.abs(R.MultiplicadorRemate(5, 0.4) - 3) < 1e-9, "cinco combos")
	exigir(R.MultiplicadorRemate(-2, 0.4) == 1, "combos negativos")
end)

prueba("guerrero reglas: penetración parcial y nunca baja", function()
	exigir(R.MultiplicadorPenetracion(0, 40) == 1, "sin defensa")
	exigir(R.MultiplicadorPenetracion(100, 0) == 1, "sin penetración")
	-- Defensa 100, 40 %: (200) / (60 + 100) = 1,25.
	exigir(math.abs(R.MultiplicadorPenetracion(100, 40) - 1.25) < 1e-9, "1,25")
	-- Nunca ignora toda la defensa (tope 90 %).
	local m = R.MultiplicadorPenetracion(100, 100)
	exigir(math.abs(m - 200 / 110) < 1e-9, `tope: {m}`)
	exigir(R.MultiplicadorPenetracion(0 / 0, 40) == 1, "defensa NaN")
	exigir(R.MultiplicadorPenetracion(100, 20) < R.MultiplicadorPenetracion(100, 40), "jefe penetra menos")
end)

prueba("guerrero reglas: topes contra jefes y detonación", function()
	exigir(R.TopeJefe(5000, 10000, 0.08, true) == 800, "tope 8 %")
	exigir(R.TopeJefe(500, 10000, 0.08, true) == 500, "por debajo del tope")
	exigir(R.TopeJefe(5000, 10000, 0.08, false) == 5000, "no jefe")
	exigir(R.TopeJefe(0 / 0, 10000, 0.08, true) == 0, "NaN")
	exigir(R.TopeJefe(-5, 10000, 0.08, false) == 0, "negativo")
	exigir(R.DanioDetonacion({ 10, 20.5, 0 / 0, -3, math.huge }) == 30.5, "suma solo lo válido")
	exigir(R.DanioDetonacion({}) == 0, "nada que detonar")
end)
