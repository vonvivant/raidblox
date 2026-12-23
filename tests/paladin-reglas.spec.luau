--!nocheck
-- Paladín: reglas puras (ReglasPaladin) — Fe, escudos, mitigación, bloqueo,
-- redirección 60/40 y prevención letal. Lo que pasa contra la física, el
-- personaje y la red va al guion de Studio (docs/paladin.md).

local R = cargar("ReplicatedStorage/Modules/ReglasPaladin")
local B = cargar("ReplicatedStorage/Configs/PaladinBalanceConfig")
local RB = cargar("ReplicatedStorage/Modules/ReglasBardo")

local function golpe(id, t)
	local g = { Id = id, Original = nil, Hostil = true, AHp = 10, Bloqueado = 0, Absorbido = 0, Parry = false }
	for k, v in t or {} do
		g[k] = v
	end
	return g
end

prueba("fe: solo golpes hostiles reales (vida, bloqueo, parry)", function()
	local casos = {
		{ golpe(1), true, "golpe hostil con daño" },
		{ golpe(2, { Hostil = false }), false, "daño propio, de aliado o ambiental" },
		{ golpe(3, { AHp = 0 }), false, "golpe de 0 sin bloqueo" },
		{ golpe(4, { AHp = 0, Bloqueado = 5 }), true, "bloqueo real" },
		{ golpe(5, { AHp = 0, Parry = true }), true, "parry real" },
		{ golpe(6, { AHp = 0, Absorbido = 50 }), B.Fe.PorAbsorcion, "absorbido por escudo" },
	}
	for i, c in casos do
		local e = R.NuevaFe()
		exigir(R.GanarFe(e, c[1], 100) == c[2], `caso {i}: {c[3]}`)
		exigir(e.Cargas == (if c[2] then 1 else 0), `caso {i}: cargas {e.Cargas}`)
	end
end)

prueba("fe: deduplicación, intervalo, ventana y tope 0..5", function()
	local e = R.NuevaFe()
	exigir(R.GanarFe(e, golpe(10), 0), "primera")
	exigir(not R.GanarFe(e, golpe(10), 5), "el mismo golpe dos veces")
	exigir(not R.GanarFe(e, golpe(11, { Original = 10 }), 6), "la porción redirigida del mismo golpe")
	exigir(not R.GanarFe(e, golpe(12), 0.5), "antes del intervalo mínimo")
	local t = 1
	for i = 13, 40 do
		t += B.Fe.IntervaloMinimo
		R.GanarFe(e, golpe(i), t)
		exigir(e.Cargas <= B.MaxFe and e.Cargas >= 0 and e.Cargas == math.floor(e.Cargas), `cargas {e.Cargas}`)
	end
	exigir(e.Cargas == B.MaxFe, "no llegó a 5")
	-- Ventana: en 6 s no más de MaxPorVentana.
	local f = R.NuevaFe()
	local ganadas = 0
	for i = 1, 20 do
		if R.GanarFe(f, golpe(100 + i), i * B.Fe.IntervaloMinimo) then
			ganadas += 1
		end
	end
	exigir(ganadas <= B.MaxFe, "ventana sin tope")
	local g = R.NuevaFe()
	local n = 0
	for i = 1, 8 do
		if R.GanarFe(g, golpe(200 + i), i * 0.8) then
			n += 1
		end
	end
	exigir(n <= B.Fe.MaxPorVentana, `{n} ganancias en una ventana`)
end)

prueba("fe: consumo atómico, amplificación y doble gasto imposible", function()
	local e = R.NuevaFe()
	e.Cargas = 3
	local ok, extra = R.ConsumirFe(e, 2, 3)
	exigir(ok and extra == 1 and e.Cargas == 0, `consumo: {e.Cargas} y extra {extra}`)
	local ok2 = R.ConsumirFe(e, 1, 0)
	exigir(not ok2 and e.Cargas == 0, "gastó Fe que no había (doble gasto)")
	e.Cargas = 1
	local ok3, extra3 = R.ConsumirFe(e, 0, 2)
	exigir(ok3 and extra3 == 1 and e.Cargas == 0, "amplificación opcional")
	e.Cargas = 2
	exigir(not R.ConsumirFe(e, 3, 0) and e.Cargas == 2, "falló sin tocar")
	exigir(R.ConsumirFe(e, 0 / 0, 0 / 0) and e.Cargas == 2, "NaN como costo")
	R.ReiniciarFe(e)
	exigir(e.Cargas == 0, "reinicio")
end)

local function escudo(id, fuente, skill, cap, hasta, escuela, prio)
	return {
		Id = id,
		Fuente = fuente,
		Skill = skill,
		Escuela = escuela,
		Capacidad = cap,
		Restante = cap,
		Hasta = hasta,
		Prioridad = prio or 1,
	}
end

prueba("escudos: escuela, prioridad, agotamiento, vencimiento y sin recuperar capacidad", function()
	local l = {}
	R.AgregarEscudo(l, escudo(1, "A", "PALADIN_002", 50, 10, nil, 1), 1000, 0)
	R.AgregarEscudo(l, escudo(2, "A", "PALADIN_015", 80, 10, "Magico", 2), 1000, 0)
	exigir(R.Absorber(l, "Fisico", 30, 1) == 30, "físico al universal")
	exigir(R.TotalEscudos(l, 1) == 100, "total")
	exigir(R.Absorber(l, "Magico", 90, 1) == 90, "mágico: primero el de prioridad 2")
	exigir(R.TotalEscudos(l, 1) == 10, "restante tras mágico")
	exigir(R.Absorber(l, "Fisico", 100, 2) == 10, "se agota")
	exigir(R.Absorber(l, "Fisico", 100, 2) == 0 and #l == 0, "no recupera capacidad")
	local v = {}
	R.AgregarEscudo(v, escudo(3, "A", "X", 50, 5), 1000, 0)
	exigir(R.Absorber(v, "Fisico", 50, 6) == 0, "absorbió vencido")
end)

prueba("escudos: misma fuente no apila, tope de instancias y de capacidad total", function()
	local l = {}
	R.AgregarEscudo(l, escudo(1, "A", "PALADIN_002", 100, 10), 1000, 0)
	R.AgregarEscudo(l, escudo(2, "A", "PALADIN_002", 60, 20), 1000, 0)
	exigir(#l == 1 and l[1].Restante == 100 and l[1].Hasta == 20, "misma fuente: mayor y renovado")
	for i = 3, 12 do
		R.AgregarEscudo(l, escudo(i, "F" .. i, "S" .. i, 50, 30), 1000, 0)
	end
	exigir(#l <= B.Escudos.MaxPorPersonaje, `{#l} escudos`)
	exigir(R.TotalEscudos(l, 0) <= 1000 * B.Escudos.TopeVidaMax, "pasó el tope total")
	local m = {}
	for i = 1, 10 do
		R.AgregarEscudo(m, escudo(i, "F" .. i, "S" .. i, 10000, 30), 500, 0)
	end
	exigir(R.TotalEscudos(m, 0) <= 500 * B.Escudos.TopeVidaMax, "escudo de capacidad infinita")
	exigir(
		R.CapacidadEscudo(60, 1.5, 100, 400, 0) == 210 and R.CapacidadEscudo(60, 1.5, 1e9, 400, 5) == 400,
		"capacidad"
	)
	exigir(R.CapacidadEscudo(60, 1.5, 0 / 0, 400, 0 / 0) == 60, "NaN")
	-- Renovar el mismo escudo no pasa el tope (hallazgo de la revisión del 14/12).
	local r = {}
	R.AgregarEscudo(r, escudo(1, "P", "PALADIN_024", 900, 30), 1000, 0)
	R.AgregarEscudo(r, escudo(2, "P", "PALADIN_002", 300, 30), 1000, 0)
	for _ = 1, 5 do
		R.AgregarEscudo(r, escudo(3, "P", "PALADIN_002", 300, 30), 1000, 0)
	end
	exigir(R.TotalEscudos(r, 0) <= 1000 * B.Escudos.TopeVidaMax, `renovar pasó el tope: {R.TotalEscudos(r, 0)}`)
end)

prueba("mitigación y bloqueo: topes finitos, la misma habilidad no apila", function()
	local l = {
		{ Skill = "A", Valor = 0.4, Hasta = 10 },
		{ Skill = "A", Valor = 0.3, Hasta = 10 },
		{ Skill = "B", Valor = 0.4, Hasta = 10 },
		{ Skill = "C", Valor = 0.9, Hasta = 1 },
	}
	exigir(math.abs(R.FactorRecibido(l, 5) - (1 - B.MaxReduccion)) < 1e-9, "tope de reducción")
	exigir(math.abs(R.FactorRecibido({ l[1], l[2] }, 5) - 0.6) < 1e-9, "la misma habilidad apiló")
	exigir(R.FactorRecibido(l, 20) == 1, "vencidas")
	for _ = 1, 50 do
		exigir(R.FactorRecibido(l, 0) >= 1 - B.MaxReduccion, "100 % perpetuo")
	end
	exigir(R.Bloquear(0.35, 0.5, 0.1, 100) == 50, "bloqueo")
	exigir(R.Bloquear(0.35, 0.5, 0.5, 100) == 0, "falló la tirada")
	exigir(R.Bloquear(5, 5, 0.59, 100) == 100 * B.Bloqueo.MaxEficiencia, "topes de bloqueo")
	exigir(R.Bloquear(5, 5, B.Bloqueo.MaxProbabilidad, 100) == 0, "tope de probabilidad")
end)

prueba("redirección: 100 con 40 % → 40 al Paladín y 60 al aliado, sin clonar daño", function()
	local v = { Guardian = "P", Protegido = "A", Skill = "PALADIN_003", Porcentaje = 0.4, Hasta = 10, Restante = 1000 }
	local g, a = R.Repartir(100, v)
	exigir(g == 40 and a == 60 and g + a == 100, `reparto {g}/{a}`)
	v.MaxPorEvento = 25
	g, a = R.Repartir(100, v)
	exigir(g == 25 and a == 75, "tope por golpe")
	v.MaxPorEvento = nil
	v.Restante = 10
	g, a = R.Repartir(100, v)
	exigir(g == 10 and a == 90, "presupuesto")
	R.Gastar(v, g)
	exigir(v.Restante == 0, "gasto")
	local u = {
		Guardian = "P",
		Protegido = "A",
		Skill = "PALADIN_014",
		Porcentaje = 0.7,
		Hasta = 10,
		Restante = 500,
		Unica = true,
		Umbral = 50,
	}
	exigir(R.Elegir({ u }, 40, 1, function()
		return true
	end) == nil, "el juramento tomó un golpe chico")
	exigir(R.Elegir({ u }, 60, 1, function()
		return true
	end) == u, "el juramento no tomó el golpe peligroso")
	R.Gastar(u, 42)
	exigir(u.Restante == 0, "el juramento se consume una vez")
	local a1 = { Porcentaje = 0.25, Hasta = 10, Restante = 100 }
	local a2 = { Porcentaje = 0.5, Hasta = 10, Restante = 100 }
	exigir(R.Elegir({ a1, a2 }, 10, 1, function()
		return true
	end) == a2, "uno solo, el mayor")
	exigir(R.Elegir({ a1, a2 }, 10, 1, function()
		return false
	end) == nil, "guardián no apto (lejos, otra instancia, muerto)")
	exigir(select(1, R.Repartir(0 / 0, a1)) == 0, "NaN")
end)

prueba("prevención letal: un solo uso, orden estable, daño inevitable", function()
	local l = {
		{ Skill = "PALADIN_022", Fuente = "P1", Hasta = 20, VidaPost = 0.15, Usada = false },
		{ Skill = "PALADIN_022", Fuente = "P2", Hasta = 10, VidaPost = 0.3, Usada = false },
	}
	exigir(R.Prevenir(l, 1000, true, 1) == nil, "previno daño inevitable")
	exigir(R.Prevenir(l, 1000, false, 1) == 300, "primero la que vence antes")
	exigir(R.Prevenir(l, 1000, false, 1) == 150, "después la otra")
	exigir(R.Prevenir(l, 1000, false, 1) == nil, "más de un uso")
	exigir(R.Prevenir({ { Hasta = 5, VidaPost = 0.1, Usada = false } }, 1000, false, 6) == nil, "vencida")
end)

prueba("party: cualquier clase o raza recibe; fuera de Party, instancia o visión, no", function()
	local cands = {
		{
			Clave = "Paladin",
			EsLanzador = true,
			Miembro = true,
			Vivo = true,
			MismaInstancia = true,
			Aliado = true,
			Distancia = 0,
			DeltaAltura = 0,
			Visible = true,
		},
		{
			Clave = "Mago",
			EsLanzador = false,
			Miembro = true,
			Vivo = true,
			MismaInstancia = true,
			Aliado = true,
			Distancia = 10,
			DeltaAltura = 0,
			Visible = true,
		},
		{
			Clave = "Guerrero",
			EsLanzador = false,
			Miembro = true,
			Vivo = true,
			MismaInstancia = true,
			Aliado = true,
			Distancia = 12,
			DeltaAltura = 1,
			Visible = true,
		},
		{
			Clave = "Ajeno",
			EsLanzador = false,
			Miembro = false,
			Vivo = true,
			MismaInstancia = true,
			Aliado = true,
			Distancia = 5,
			DeltaAltura = 0,
			Visible = true,
		},
		{
			Clave = "OtraInstancia",
			EsLanzador = false,
			Miembro = true,
			Vivo = true,
			MismaInstancia = false,
			Aliado = true,
			Distancia = 5,
			DeltaAltura = 0,
			Visible = true,
		},
		{
			Clave = "TrasPared",
			EsLanzador = false,
			Miembro = true,
			Vivo = true,
			MismaInstancia = true,
			Aliado = true,
			Distancia = 5,
			DeltaAltura = 0,
			Visible = false,
		},
	}
	local r = RB.Receptores(cands, 30, B.AlturaParty)
	local s = {}
	for _, k in r do
		s[k] = true
	end
	exigir(s.Paladin and s.Mago and s.Guerrero, "faltan receptores válidos")
	exigir(not s.Ajeno and not s.OtraInstancia and not s.TrasPared, "receptor inválido")
	-- Solo: el Paladín recibe lo suyo.
	exigir(#RB.Receptores({ cands[1] }, 30, B.AlturaParty) == 1, "solo, sin el Paladín")
end)
