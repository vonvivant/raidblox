--!nocheck
-- Archimago (25/12): las cuentas puras de ReglasArchimago.

local R = cargar("ReplicatedStorage/Modules/ReglasArchimago")

prueba("archimago reglas: la barrera nunca absorbe más de lo que paga", function()
	-- 100 de golpe, 60 % absorbible, 1000 de capacidad, maná de sobra.
	exigir(R.AbsorcionBarrera(100, 60, 1000, 1000, 0.5) == 60, "60 % del golpe")
	-- Capacidad: no pasa lo que queda.
	exigir(R.AbsorcionBarrera(100, 60, 25, 1000, 0.5) == 25, "tope de capacidad")
	-- Maná: con 10 de maná a 0,5 por punto paga 20.
	exigir(R.AbsorcionBarrera(100, 60, 1000, 10, 0.5) == 20, "tope de maná")
	exigir(R.AbsorcionBarrera(100, 60, 1000, 0, 0.5) == 0, "sin maná no absorbe")
	exigir(R.AbsorcionBarrera(100, 60, 1000, 0.9, 0.5) == 1, "redondea para abajo")
	exigir(R.AbsorcionBarrera(0 / 0, 60, 1000, 100, 0.5) == 0, "NaN")
	exigir(R.AbsorcionBarrera(-50, 60, 1000, 100, 0.5) == 0, "negativo")
	exigir(R.AbsorcionBarrera(math.huge, 60, 1000, 100, 0.5) == 0, "infinito")
	-- Lo que se cobra (absorbido × costo) nunca pasa el maná.
	for _, mana in { 0, 1, 7, 33, 100 } do
		local a = R.AbsorcionBarrera(500, 100, 1000, mana, 0.5)
		exigir(a * 0.5 <= mana, `cobra {a * 0.5} con {mana}`)
	end
	exigir(R.CapacidadBarrera(30, 2, 50) == 130, "capacidad")
	exigir(R.CapacidadBarrera(30, 2, -10) == 30, "poder negativo no resta")
end)

prueba("archimago reglas: el frío congela una sola vez", function()
	local n, c = 0, false
	local veces = 0
	local congelado = false
	for _ = 1, 8 do
		n, c = R.SumarFrio(n, 3, congelado)
		if c then
			veces += 1
			congelado = true
		end
	end
	exigir(veces == 1 and n == 8, `congeló {veces} veces`)
end)

prueba("archimago reglas: el cataclismo cae exactamente 5 veces dentro del área", function()
	local centro = Vector3.new(10, 0, -4)
	local p = R.PosicionesCataclismo(centro, 15, 5, 0.3)
	exigir(#p == 5, `cayeron {#p}`)
	exigir(p[1] == centro, "el primero en el centro")
	for _, x in p do
		exigir((x - centro).Magnitude <= 15, "fuera del área")
	end
	exigir(#R.PosicionesCataclismo(centro, 15, 0, 0) == 0, "cero")
end)

prueba("archimago reglas: el apocalipsis reparte UN presupuesto", function()
	local r = R.RepartoApocalipsis({ Fuego = 0.4, Hielo = 0.3, Electrico = 0.3 })
	exigir(#r == 3 and r[1].Elemento == "Fuego" and r[2].Elemento == "Hielo" and r[3].Elemento == "Electrico", "orden")
	local suma = 0
	for _, x in r do
		suma += x.Fraccion
	end
	exigir(math.abs(suma - 1) < 1e-9, `suma {suma}`)
	-- Mal configurado (no suma 1): se normaliza, nunca da de más.
	local mal = R.RepartoApocalipsis({ Fuego = 2, Hielo = 2, Electrico = 0 / 0 })
	local s2 = 0
	for _, x in mal do
		s2 += x.Fraccion
	end
	exigir(#mal == 2 and math.abs(s2 - 1) < 1e-9, "normaliza y descarta NaN")
end)

prueba("archimago reglas: el espejo devuelve el 40 % de la vida perdida", function()
	exigir(R.Reflejo(100, 40) == 40, "40 %")
	exigir(R.Reflejo(0, 40) == 0 and R.Reflejo(-5, 40) == 0 and R.Reflejo(0 / 0, 40) == 0, "nada sin vida perdida")
	exigir(R.Reflejo(100, 400) == 100, "tope 100 %")
end)

prueba("archimago reglas: los rayos de la sobrecarga tienen topes", function()
	local recientes, usados = {}, 0
	local salieron = 0
	for i = 0, 9 do
		local t = i * 0.1 -- 10 golpes en un segundo
		if R.ProcPermitido(recientes, usados, t, 2, 12) then
			table.insert(recientes, t)
			usados += 1
			salieron += 1
		end
	end
	exigir(salieron == 2, `por segundo: {salieron}`)
	exigir(R.ProcPermitido(recientes, usados, 5, 2, 12), "pasado el segundo vuelve")
	exigir(not R.ProcPermitido({}, 12, 99, 2, 12), "tope por activación")
end)

prueba("archimago reglas: el pozo recorta un 10 % con piso de 2 s", function()
	exigir(math.abs(R.FactorRecargaPozo(3, 10, 2) - 0.9) < 1e-9, "3 s -> 2,7 s")
	exigir(R.FactorRecargaPozo(2, 10, 2) == 1, "2 s no baja del piso")
	exigir(math.abs(R.FactorRecargaPozo(2.1, 10, 2) * 2.1 - 2) < 1e-9, "2,1 s queda en el piso")
	exigir(R.FactorRecargaPozo(0, 10, 2) == 1 and R.FactorRecargaPozo(0 / 0, 10, 2) == 1, "valores raros")
	exigir(R.FactorRecargaPozo(100, 90, 2) >= 0.5, "reducción acotada")
end)

prueba("archimago reglas: qué potencia el avatar y qué es eléctrico", function()
	exigir(
		R.EsElemental({ Id = "ARCHIMAGO_001" })
			and R.EsElemental({ Id = "ARCHIMAGO_002" })
			and R.EsElemental({ Id = "ARCHIMAGO_011" }),
		"fuego, hielo, rayo"
	)
	exigir(not R.EsElemental({ Id = "ARCHIMAGO_007" }), "el arcano no")
	exigir(not R.EsElemental({ Id = "FIRE_001" }) and not R.EsElemental(nil), "otras clases no")
	exigir(
		R.EsElectrico({ Id = "ARCHIMAGO_003" }) and not R.EsElectrico({ Id = "ARCHIMAGO_001" }),
		"eléctrico por catálogo"
	)
	exigir(R.EsElectrico({ Id = "X", Efectos = { { Elemento = "Electrico" } } }), "eléctrico por efecto")
end)
