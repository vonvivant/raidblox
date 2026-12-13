--!nocheck
-- Hito L: los Cantos y Bailes se usan directo, sin posturas.
--
-- Pruebas PURAS. Las de secuencia usan un MODELO mínimo del lanzador (recarga
-- por SkillId, GCD de ClassConfig, costo efectivo, estado de EstadosBardo) para
-- comprobar que nada del Bardo depende de un modo. Que el servidor real no
-- tenga posturas lo atan la regla estática «sin posturas del Bardo» y los
-- contratos; lo que necesita el motor real (stun, muerte, reaparición, cambio
-- de clase, barras y recargas largas persistidas) está en el guion de Studio
-- (docs/bardo-bufon.md §8) y NO se ejecutó.

local B = cargar("ReplicatedStorage/Configs/BardoBufonConfig")
local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local E = cargar("ReplicatedStorage/Modules/EstadosBardo")
local R = cargar("ReplicatedStorage/Modules/ReglasBardo")
local EC = cargar("ReplicatedStorage/Modules/EfectosCombate")

local DUR = B.Balance.DuracionBuff

local function hab(id)
	for _, h in B.Habilidades do
		if h.Id == id then
			return h
		end
	end
	error(`no existe {id}`)
end

-- Modelo del lanzador: lo que valida el motor que no es del Bardo.
local function bardo(fuente, mana)
	local b = { Fuente = fuente, Mana = mana, Cooldowns = {}, GcdHasta = 0, Cobrado = 0 }
	function b.Lanzar(id, t, receptores)
		local h = hab(id)
		if t < b.GcdHasta then
			return "GCD"
		end
		if t < (b.Cooldowns[id] or 0) then
			return "Recarga"
		end
		local costo = EC.CostoEfectivo(h.CostoMana, 1)
		if not EC.PuedePagar(b.Mana, costo) then
			return "Mana"
		end
		b.Mana -= costo
		b.Cobrado += costo
		b.Cooldowns[id] = t + h.Cooldown
		b.GcdHasta = t + ClassConfig.GCD
		for _, e in receptores do
			E.AplicarBuff(e, id, b.Fuente, t, DUR)
		end
		return "Ok"
	end
	return b
end

local function receptores(n)
	local l = {}
	for i = 1, n do
		l[i] = E.Nuevo()
	end
	return l
end

prueba("sin posturas: Canto e inmediatamente Baile (al terminar el GCD)", function()
	local b = bardo("1", 1000)
	local party = receptores(1)
	exigir(b.Lanzar("BaladaBastionArcano", 0, party) == "Ok", "Canto")
	exigir(b.Lanzar("DanzaFilo", 0.1, party) == "GCD", "dentro del GCD espera (no por postura)")
	exigir(b.Lanzar("DanzaFilo", ClassConfig.GCD, party) == "Ok", "Baile al terminar el GCD")
	exigir(R.Defensa(party[1], 1, "Magico") == 20 and R.Stat(party[1], 1, "Ataque") == 15, "conviven")
end)

prueba("sin posturas: Baile e inmediatamente Canto", function()
	local b = bardo("1", 1000)
	local party = receptores(1)
	exigir(b.Lanzar("ZapateoChispas", 0, party) == "Ok", "Baile")
	exigir(b.Lanzar("HimnoMuroBronce", ClassConfig.GCD, party) == "Ok", "Canto")
	exigir(R.Stat(party[1], 2, "Poder") == 15 and R.Defensa(party[1], 2, "Fisico") == 20, "conviven")
end)

prueba("sin posturas: el ejemplo obligatorio (Balada, Danza del Filo, Aria, Berserker)", function()
	local b = bardo("1", 1000)
	local party = receptores(1)
	local t = 0
	for _, id in { "BaladaBastionArcano", "DanzaFilo", "AriaRefugioAstral", "DanzaBerserker" } do
		exigir(b.Lanzar(id, t, party) == "Ok", id)
		t += ClassConfig.GCD
	end
	local e = party[1]
	exigir(R.Defensa(e, t, "Magico") == 50, "Balada + Aria = +50 %")
	exigir(R.Stat(e, t, "Ataque") == 45, "Filo + Berserker = +45 %")
	exigir(
		R.Cadencia(e, t, { Id = "x", Efectos = { { Tipo = "Danio", Escuela = "Fisico" } } }) == 1.2,
		"velocidad del Berserker"
	)
end)

prueba("sin posturas: alternancia repetida, sin recarga artificial entre pilares", function()
	local b = bardo("1", 100000)
	local party = receptores(1)
	local t = 0
	for i = 1, 20 do
		local id = if i % 2 == 1 then "BaladaBastionArcano" else "DanzaFilo"
		exigir(b.Lanzar(id, t, party) == "Ok", `vuelta {i} ({id})`)
		-- Cat I: 3 s de recarga cada una; alternando, cada una espera solo la suya.
		t += 3
	end
end)

prueba("sin posturas: GCD y recargas individuales se respetan igual", function()
	local b = bardo("1", 100000)
	local party = receptores(1)
	exigir(b.Lanzar("AriaRefugioAstral", 0, party) == "Ok", "Aria (Cat II, 120 s)")
	exigir(b.Lanzar("AriaRefugioAstral", 60, party) == "Recarga", "su recarga es suya")
	exigir(b.Lanzar("DanzaBerserker", 60, party) == "Ok", "otra Cat II no comparte recarga")
	exigir(b.Lanzar("AriaRefugioAstral", 120, party) == "Ok", "a los 120 s, de nuevo")
end)

prueba("sin posturas: el maná se cobra igual (costo efectivo)", function()
	local b = bardo("1", 35)
	local party = receptores(1)
	exigir(b.Lanzar("AriaRefugioAstral", 0, party) == "Ok", "25 de 35")
	exigir(b.Lanzar("BaladaBastionArcano", 1, party) == "Ok", "10 de 10")
	exigir(b.Lanzar("DanzaFilo", 2, party) == "Mana", "sin maná, rechazo")
	exigir(b.Cobrado == 35 and b.Mana == 0, "cobró exactamente 35")
end)

prueba("sin posturas: reaplicar refresca a 120 s y cada buff vence a sus 120 s", function()
	local b = bardo("1", 100000)
	local party = receptores(1)
	b.Lanzar("BaladaBastionArcano", 0, party)
	b.Lanzar("DanzaFilo", 1, party)
	local e = party[1]
	exigir(R.Defensa(e, 119.99, "Magico") == 20 and R.Defensa(e, 120, "Magico") == 0, "Canto: 120 s desde 0")
	exigir(R.Stat(e, 120.99, "Ataque") == 15 and R.Stat(e, 121, "Ataque") == 0, "Baile: 120 s desde 1")
	b.Lanzar("BaladaBastionArcano", 130, party)
	b.Lanzar("BaladaBastionArcano", 200, party)
	exigir(R.Defensa(e, 319.99, "Magico") == 20 and R.Defensa(e, 320, "Magico") == 0, "refresco a 120 desde 200")
	E.Purgar(e, 201) -- el Baile ya venció a los 121
	exigir(E.CantidadBuffs(e) == 1, "sin copias de la Balada")
end)

prueba("sin posturas: dos Bardos con Cantos y Bailes en una Party de cinco", function()
	local b1, b2 = bardo("1", 100000), bardo("2", 100000)
	local party = receptores(5)
	b1.Lanzar("BaladaBastionArcano", 0, party)
	b2.Lanzar("BaladaBastionArcano", 0, party)
	b1.Lanzar("DanzaFilo", 1, party)
	b2.Lanzar("DanzaBerserker", 1, party)
	for i, e in party do
		exigir(R.Defensa(e, 2, "Magico") == 20, `miembro {i}: la misma Balada de dos Bardos cuenta una vez`)
		exigir(R.Stat(e, 2, "Ataque") == 45, `miembro {i}: Filo + Berserker suman`)
	end
end)

prueba("sin posturas: el silencio selectivo sigue distinguiendo voz, magia y físico", function()
	local e = E.Nuevo()
	E.AplicarDebuff(e, "ImitacionBurlesca", "9", 0, 4)
	for _, h in B.Habilidades do
		local f = B.Fichas[h.Id]
		local bloqueada = R.Restriccion(e, 1, h, nil, "Fisico") ~= nil
		if f.Pilar == "Canto" then
			exigir(bloqueada, `{h.Id}: un Canto es verbal`)
		elseif f.Pilar == "Baile" then
			exigir(not bloqueada, `{h.Id}: un Baile no es verbal`)
		end
	end
	exigir(R.Restriccion(e, 1, hab("AcordeAsalto"), nil, "Magico") ~= nil, "ataque con báculo: magia")
	exigir(R.Restriccion(e, 1, hab("AcordeAsalto"), nil, "Fisico") == nil, "con espada: físico permitido")
end)

prueba("sin posturas: la Danza de la Muerte sigue bloqueando lo demás mientras canaliza", function()
	exigir(R.Restriccion(nil, 1, hab("DanzaFilo"), "DanzaMuerteAcordes") ~= nil, "canal en curso")
	exigir(R.Restriccion(nil, 1, hab("DanzaFilo"), nil) == nil, "sin canal, libre")
end)

prueba("sin posturas: el Caos Absoluto no cambió", function()
	local h = hab("CaosAbsolutoJuglar")
	exigir(h.Radio == 25 and h.Cooldown == 1200 and B.Fichas[h.Id].Debuff.Duracion == 8, "25 studs, 8 s, 1200 s")
end)
