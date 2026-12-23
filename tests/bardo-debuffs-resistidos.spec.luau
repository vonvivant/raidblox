--!nocheck
-- Hito K.2: un debuff del Bufón resistido o bloqueado no deja marca, y el
-- Corte Armónico solo fuerza el crítico con un debuff realmente vigente.
-- Pruebas PURAS: el resultado del motor (CombatManager.ResultadoControl) se
-- simula con sus cuatro valores posibles; un contrato estático ata que el
-- manager clasifica ANTES de anotar.

local E = cargar("ReplicatedStorage/Modules/EstadosBardo")
local R = cargar("ReplicatedStorage/Modules/ReglasBardo")
local EC = cargar("ReplicatedStorage/Modules/EfectosCombate")

-- Lo que hace el manager con cada resultado (anotar solo si "Aplicado").
local function intentar(e, id, control, fuente, t, dur)
	local resultado = R.ClasificarDebuff(id, control)
	if resultado ~= "Aplicado" then
		return resultado
	end
	local _, refrescado = E.AplicarDebuff(e, id, fuente, t, dur, 30)
	return if refrescado then "Refrescado" else "Aplicado"
end

-- Lo que devolvería ResultadoControl para Ralentizar según el objetivo.
local function controlPara(rango, inmuneControl, fase)
	if fase then
		return "Fase"
	end
	if inmuneControl or EC.InmunePorRango(rango, "Ralentizar") then
		return "Inmune"
	end
	return "Aplicable"
end

prueba("debuffs K.2 · 1: Zancadilla contra un común entra y vale para el Corte", function()
	local e = E.Nuevo()
	exigir(intentar(e, "ZancadillaGrotesca", controlPara("Comun", false, false), "1", 0, 4) == "Aplicado", "aplicado")
	exigir(R.CriticoCorte(e, 1), "el Corte fuerza crítico")
end)

prueba("debuffs K.2 · 2: Zancadilla contra un jefe inmune a control se resiste y no marca", function()
	local e = E.Nuevo()
	exigir(intentar(e, "ZancadillaGrotesca", controlPara("Jefe", true, false), "1", 0, 4) == "Resistido", "resistido")
	exigir(E.Debuff(e, "ZancadillaGrotesca", 1) == nil, "sin marca")
end)

prueba("debuffs K.2 · 3: Zancadilla contra un Raid Boss (sin inmunidad activa) entra", function()
	-- La lentitud no está en la lista de inmunidades por rango de los jefes.
	local e = E.Nuevo()
	exigir(EC.InmunePorRango("RaidBoss", "Ralentizar") == false, "regla del motor")
	exigir(
		intentar(e, "ZancadillaGrotesca", controlPara("RaidBoss", false, false), "1", 0, 4) == "Aplicado",
		"aplicado"
	)
end)

prueba("debuffs K.2 · 4: una fase Invulnerable bloquea cualquier debuff y no marca", function()
	for _, id in
		{
			"ZancadillaGrotesca",
			"BurlaDesconcertante",
			"RisaSardonica",
			"BromaMacabra",
			"FintaHumillante",
			"BanqueteBufon",
			"ImitacionBurlesca",
		}
	do
		local e = E.Nuevo()
		exigir(intentar(e, id, "Fase", "1", 0, 4) == "Bloqueado", id)
		exigir(next(e.Debuffs) == nil, `{id}: sin marca`)
	end
	exigir(R.ClasificarDebuff("ZancadillaGrotesca", "Invalido") == "Invalido", "objetivo inválido")
end)

prueba("debuffs K.2 · 5: el debuff vence y el Corte deja de forzar", function()
	local e = E.Nuevo()
	intentar(e, "ZancadillaGrotesca", "Aplicable", "1", 0, 4)
	exigir(R.CriticoCorte(e, 3.99) and not R.CriticoCorte(e, 4), "hasta los 4 s")
end)

prueba("debuffs K.2 · 6: la purificación lo quita y el Corte deja de forzar", function()
	local e = E.Nuevo()
	intentar(e, "ZancadillaGrotesca", "Aplicable", "1", 0, 4)
	E.QuitarDebuffs(e)
	exigir(not R.CriticoCorte(e, 1), "purificado")
end)

prueba("debuffs K.2 · 7: reaplicado después de vencer es nuevo, no refresco", function()
	local e = E.Nuevo()
	intentar(e, "ZancadillaGrotesca", "Aplicable", "1", 0, 4)
	exigir(intentar(e, "ZancadillaGrotesca", "Aplicable", "1", 10, 4) == "Aplicado", "nuevo")
	exigir(R.CriticoCorte(e, 11), "vigente otra vez")
end)

prueba("debuffs K.2 · 8: varios Bardos con el mismo debuff refrescan, no apilan", function()
	local e = E.Nuevo()
	exigir(intentar(e, "ZancadillaGrotesca", "Aplicable", "1", 0, 4) == "Aplicado", "primero")
	exigir(intentar(e, "ZancadillaGrotesca", "Aplicable", "2", 2, 4) == "Refrescado", "segundo refresca")
	local n = 0
	for _ in e.Debuffs do
		n += 1
	end
	exigir(n == 1 and E.Debuff(e, "ZancadillaGrotesca", 5.9) ~= nil, "uno solo, hasta 6")
end)

prueba("debuffs K.2 · 9: Corte Armónico con un debuff efectivo fuerza el crítico", function()
	local e = E.Nuevo()
	intentar(e, "BurlaDesconcertante", "Inmune", "1", 0, 6) -- la Burla no es control: entra igual
	exigir(R.CriticoCorte(e, 1), "un inmune a control igual tiene la Burla")
end)

prueba("debuffs K.2 · 10: Corte Armónico con un debuff resistido NO fuerza el crítico", function()
	local e = E.Nuevo()
	intentar(e, "ZancadillaGrotesca", "Inmune", "1", 0, 4)
	intentar(e, "ImitacionBurlesca", "Inmune", "1", 0, 4)
	exigir(not R.CriticoCorte(e, 1), "nada vigente: sin crítico forzado")
end)

prueba("debuffs K.2: solo Zancadilla e Imitación son controles", function()
	exigir(R.Controles.ZancadillaGrotesca == "Ralentizar" and R.Controles.ImitacionBurlesca == "Silenciar", "controles")
	for _, id in { "BurlaDesconcertante", "RisaSardonica", "BromaMacabra", "FintaHumillante", "BanqueteBufon" } do
		exigir(R.ClasificarDebuff(id, "Inmune") == "Aplicado", `{id} no es control`)
	end
end)
