--!nocheck
-- Mago Elemental: reglas puras (ReglasElementales). La autorización por
-- elemento con la matriz completa 8 × 80, el saneo del perfil, la generación
-- y la matemática de las mecánicas (cadenas, contagio, detonación, robo de
-- vida sobre el daño efectivo, sacrificio no letal, escudos, pulsos,
-- arrastre). Lo que pasa en Roblox (física, red, DataStore) va al guion.

local M = cargar("ReplicatedStorage/Configs/MagoElementalConfig")
local R = cargar("ReplicatedStorage/Modules/ReglasElementales")
local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")

local function estado(e, g)
	return R.Sanear({ Elemento = e, Generacion = g or 0 })
end

prueba("autoriza: sin consagración, ninguna de las 80", function()
	for _, h in M.Habilidades do
		exigir(R.Autoriza(true, estado(nil), h) ~= nil, `{h.Id} se pudo lanzar sin consagración`)
		exigir(R.Autoriza(true, nil, h) ~= nil, `{h.Id} se pudo lanzar sin estado`)
	end
end)

prueba("autoriza: matriz 8 × 80, solo las diez del elemento consagrado", function()
	for _, e in M.Orden do
		local s = estado(e, 3)
		local permitidas = 0
		for _, h in M.Habilidades do
			local motivo = R.Autoriza(true, s, h)
			if h.ElementId == e then
				exigir(motivo == nil, `{e}: rechazó {h.Id}: {motivo}`)
				permitidas += 1
			else
				exigir(motivo ~= nil, `{e}: dejó lanzar {h.Id} de otro elemento`)
			end
		end
		exigir(permitidas == 10, `{e}: {permitidas} permitidas`)
	end
end)

prueba("autoriza: falla cerrada con habilidades sin elemento o elementos inventados", function()
	local s = estado("FIRE")
	exigir(R.Autoriza(true, s, { Id = "X" }) ~= nil, "una habilidad sin elemento pasó")
	exigir(R.Autoriza(true, s, { Id = "X", ElementId = "ICE" }) ~= nil, "un elemento inventado pasó")
	exigir(
		R.Autoriza(true, { Elemento = "ICE", Generacion = 0 }, { Id = "X", ElementId = "ICE" }) ~= nil,
		"estado sin sanear pasó"
	)
	-- Las demás clases no tienen esta restricción.
	for clase, def in ClassConfig.Clases do
		if not def.Elemental then
			for _, h in def.Habilidades do
				exigir(R.Autoriza(def.Elemental, nil, h) == nil, `{clase}/{h.Id} quedó restringida`)
			end
		end
	end
end)

prueba("sanear: nunca inventa un elemento y acota la generación", function()
	local casos = {
		{ nil, nil, 0 },
		{ "texto", nil, 0 },
		{ 5, nil, 0 },
		{ { Elemento = "FIRE", Generacion = 2 }, "FIRE", 2 },
		{ { Elemento = "ICE", Generacion = 2 }, nil, 2 },
		{ { Elemento = "fire", Generacion = 1 }, nil, 1 },
		{ { Elemento = {}, Generacion = 0 / 0 }, nil, 0 },
		{ { Elemento = "AIR", Generacion = -4 }, "AIR", 0 },
		{ { Elemento = "AIR", Generacion = 3.7 }, "AIR", 3 },
		{ { Elemento = "POISON", Generacion = math.huge }, "POISON", 2 ^ 40 },
		{ { Elemento = "ELEMENTAL_MAGE" }, nil, 0 },
	}
	for i, c in casos do
		local s = R.Sanear(c[1])
		exigir(s.Elemento == c[2], `caso {i}: elemento {tostring(s.Elemento)}`)
		exigir(s.Generacion == c[3], `caso {i}: generación {s.Generacion}`)
	end
end)

prueba("generación: crece con cada consagración y lo viejo deja de valer", function()
	local s = estado(nil, 0)
	local f = R.Consagrado(s, "FIRE")
	exigir(f.Elemento == "FIRE" and f.Generacion == 1, "primera consagración")
	exigir(R.Vigente(1, f) and not R.Vigente(0, f), "vigencia")
	local a = R.Consagrado(f, "AIR")
	local f2 = R.Consagrado(a, "FIRE")
	exigir(f2.Generacion == 3, "volver a FIRE no reinicia la generación")
	exigir(not R.Vigente(1, f2), "lo empezado con el FIRE anterior no vuelve a valer")
	exigir(R.Consagrado(s, "ICE") == nil, "consagró a un elemento inventado")
	exigir(not R.Vigente(nil, f) and not R.Vigente(1, nil), "vigencia sin datos")
	-- El estado tiene solo elemento y generación: la consagración no toca
	-- vida, maná, recargas ni ítems (no los conoce).
	local claves = 0
	for _ in f2 do
		claves += 1
	end
	exigir(claves == 2, "la consagración cambió algo más que elemento y generación")
end)

local function cand(clave, x, z, valido)
	return { Clave = clave, Posicion = Vector3.new(x, 0, z), Valido = valido ~= false }
end
local function siempre()
	return true
end

prueba("cadena: sin repetir, al más cercano, con radio, visión y tope", function()
	local a = cand("A", 0, 0)
	local lista = { cand("B", 5, 0), cand("C", 10, 0), cand("D", 30, 0), cand("E", 4, 0, false) }
	local r = R.Cadena(a, lista, 5, 12, siempre)
	exigir(#r == 3 and r[1].Clave == "A" and r[2].Clave == "B" and r[3].Clave == "C", "orden o salto de radio")
	local vistos = {}
	for _, c in r do
		exigir(not vistos[c.Clave], "repitió un objetivo")
		vistos[c.Clave] = true
	end
	-- Total 2 = el Arco Bifásico.
	exigir(#R.Cadena(a, lista, 2, 12, siempre) == 2, "tope de 2")
	-- Pedir más que el tope global no pasa del tope.
	local muchos = {}
	for i = 1, 20 do
		table.insert(muchos, cand(i, i * 2, 0))
	end
	exigir(#R.Cadena(a, muchos, 99, 5, siempre) == M.Balance.MaxCadena, "pasó el tope global de cadena")
	-- Sin visión no salta.
	exigir(#R.Cadena(a, lista, 5, 12, function()
		return false
	end) == 1, "saltó a través de una pared")
	-- Caída por salto.
	exigir(R.CaidaCadena(1, 0.7) == 1 and math.abs(R.CaidaCadena(3, 0.7) - 0.49) < 1e-9, "caída")
end)

prueba("contagio: dosis con tope y sin recursión", function()
	exigir(R.DosisContagio(5, 3) == 3 and R.DosisContagio(2, 3) == 2, "tope de dosis")
	exigir(R.DosisContagio(0 / 0, 3) == 0 and R.DosisContagio(-2, 3) == 0, "dosis inválidas")
	-- La cadena de contagio nunca vuelve al origen (no hay ciclos).
	local o = cand("O", 0, 0)
	local r = R.Cadena(o, { o, cand("B", 3, 0), cand("C", 6, 0) }, 5, 10, siempre)
	local origenes = 0
	for _, c in r do
		if c.Clave == "O" then
			origenes += 1
		end
	end
	exigir(origenes == 1, "el contagio volvió al origen")
end)

prueba("detonación: dosis y restante, con tope; sin dosis no hace nada", function()
	local cfg = M.Fichas.POISON_008.Detonar
	exigir(R.Detonacion(0, 500, cfg) == 0, "detonó sin dosis")
	exigir(R.Detonacion(2, 10, cfg) == math.floor(2 * cfg.PorDosis + 10 * cfg.FactorRestante), "fórmula")
	exigir(R.Detonacion(100, 100000, cfg) == cfg.Maximo, "sin tope")
	exigir(R.Detonacion(0 / 0, 1, cfg) == 0 and R.Detonacion(1, 0 / 0, cfg) == 0, "NaN")
end)

prueba("robo de vida: sobre el daño efectivo, con tope", function()
	-- Daño declarado alto pero el escudo absorbió todo: perdida = 0, no cura.
	exigir(R.RoboVida(0, 0.35, 500, 0.1) == 0, "curó sin daño efectivo")
	exigir(R.RoboVida(100, 0.35, 500, 0.1) == 35, "fracción")
	exigir(R.RoboVida(10000, 0.35, 500, 0.1) == 50, "tope por vida máxima")
	exigir(R.RoboVida(0 / 0, 0.35, 500, 0.1) == 0 and R.RoboVida(-10, 0.35, 500, 0.1) == 0, "valores inválidos")
end)

prueba("sacrificio: nunca letal ni por debajo del mínimo", function()
	local p = M.Fichas.DEATH_009.Pacto
	exigir(R.Sacrificio(1000, 1000, p.Costo, p.VidaMinima) == 150, "costo del 15 %")
	exigir(R.Sacrificio(105, 1000, p.Costo, p.VidaMinima) == nil, "dejó por debajo del 10 %")
	exigir(R.Sacrificio(1, 1000, p.Costo, p.VidaMinima) == nil, "con 1 de vida")
	exigir(
		R.Sacrificio(0, 1000, p.Costo, p.VidaMinima) == nil and R.Sacrificio(0 / 0, 100, 0.1, 0.1) == nil,
		"muerto o NaN"
	)
	for vida = 1, 1000, 37 do
		local paga = R.Sacrificio(vida, 1000, p.Costo, p.VidaMinima)
		if paga then
			exigir(vida - paga >= 100, `con {vida}: quedó en {vida - paga}`)
		end
	end
end)

prueba("escudos: base + factor × poder, nunca negativos ni sobre el tope", function()
	exigir(R.Escudo(60, 2.5, 100, 600) == 310, "fórmula")
	exigir(R.Escudo(60, 2.5, 1000, 600) == 600, "tope")
	exigir(R.Escudo(60, 2.5, -50, 600) == 60 and R.Escudo(60, 2.5, 0 / 0, 600) == 60, "poder inválido")
end)

prueba("pulsos: los más cercanos, tope por pulso y por zona", function()
	local centro = Vector3.zero
	local lista = { cand("A", 1, 0), cand("B", 9, 0), cand("C", 4, 0), cand("D", 2, 0, false) }
	local impactos = {}
	local r = R.ObjetivosPulso(centro, lista, 2, impactos, 3)
	exigir(#r == 2 and r[1].Clave == "A" and r[2].Clave == "C", "elección por cercanía")
	exigir(impactos.A == 1 and impactos.C == 1 and impactos.D == nil, "cuenta de impactos")
	for _ = 1, 5 do
		R.ObjetivosPulso(centro, lista, 2, impactos, 3)
	end
	exigir(impactos.A == 3 and impactos.C == 3 and impactos.B == 3, "tope de impactos por zona")
	exigir(#R.ObjetivosPulso(centro, lista, 5, impactos, 3) == 0, "siguió pegando después del tope")
end)

prueba("arrastre y punto apuntado: sin pasarse ni salir del alcance", function()
	local d = R.Arrastre(Vector3.new(10, 0, 0), Vector3.zero, 3, 2)
	exigir(d and math.abs(d.X - 7) < 1e-9, "paso de arrastre")
	local cerca = R.Arrastre(Vector3.new(3, 0, 0), Vector3.zero, 3, 2)
	exigir(cerca and math.abs(cerca.X - 2) < 1e-9, "se pasó del centro")
	exigir(R.Arrastre(Vector3.new(1, 0, 0), Vector3.zero, 3, 2) == nil, "arrastró ya dentro del centro")
	local p = R.PuntoAcotado(Vector3.zero, Vector3.new(100, 5, 0), 40)
	exigir(math.abs(p.X - 40) < 1e-9 and p.Y == 5, "punto fuera de alcance")
	local q = R.PuntoAcotado(Vector3.zero, Vector3.new(10, 0, 0), 40)
	exigir(q.X == 10, "acotó un punto dentro del alcance")
end)
