--!nocheck
-- Auras de varios Summoners sobre el mismo aliado (AcumulacionAuras), K.6.

local A = cargar("ReplicatedStorage/Modules/AcumulacionAuras")
local S = cargar("ReplicatedStorage/Configs/SummonerConfig")
local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")

local function pulso(uid, hasta)
	return { Fuente = `PulsoVigor#{uid}`, Stat = "Ataque", Porcentaje = 15, Hasta = hasta or 100 }
end

prueba("auras: la política vigente es sumar (sin cambio de balance)", function()
	exigir(ClassConfig.PoliticaAurasRepetidas == "Sumar", "cambiar la política necesita aprobación del dueño")
end)

prueba("auras: los números del Pulso y la Égida son los del catálogo", function()
	local p, e
	for _, h in S.Habilidades do
		if h.Id == "PulsoVigor" then
			p = h
		elseif h.Id == "AuraEgida" then
			e = h
		end
	end
	exigir(p.Efectos[1].Porcentaje == 15 and e.Efectos[1].Porcentaje == 20, "+15 % y +20 %")
end)

prueba("auras: política vigente — grupo de cinco Summoners", function()
	local auras = {}
	for uid = 1, 5 do
		table.insert(auras, pulso(uid))
	end
	exigir(A.Total(auras, "Ataque", 0, "Sumar") == 75, "cinco Pulsos: +75 % (sin tope positivo)")
	local egidas = {}
	for uid = 1, 5 do
		table.insert(egidas, { Fuente = `AuraEgida#{uid}`, Stat = "Defensa", Porcentaje = 20, Hasta = 100 })
	end
	exigir(A.Total(egidas, "Defensa", 0, "Sumar") == 100, "cinco Égidas: +100 % de Defensa")
	exigir(A.Total({ pulso(1) }, "Ataque", 0, "Sumar") == 15, "uno solo: +15 %")
end)

prueba("auras: el mismo Summoner no se suma a sí mismo", function()
	-- La misma fuente renueva (CombatManager reemplaza el aura): queda una.
	exigir(A.Efecto("PulsoVigor#7") == A.Efecto("PulsoVigor#8"), "mismo efecto")
	exigir(A.Efecto("PulsoVigor#7") == "PulsoVigor", "el efecto es la habilidad")
	exigir(A.Efecto("GritoDeGuerra") == "GritoDeGuerra", "las demás clases, la fuente entera")
end)

prueba("auras: alternativa preparada — solo el mayor entre idénticos", function()
	local auras = {}
	for uid = 1, 5 do
		table.insert(auras, pulso(uid))
	end
	exigir(A.Total(auras, "Ataque", 0, "MayorPorEfecto") == 15, "cinco Pulsos: +15 %")
	-- Efectos distintos se siguen sumando.
	table.insert(auras, { Fuente = "GritoDeGuerra", Stat = "Ataque", Porcentaje = 10, Hasta = 100 })
	exigir(A.Total(auras, "Ataque", 0, "MayorPorEfecto") == 25, "Pulso + Grito")
	-- Los negativos se suman siempre.
	table.insert(auras, { Fuente = "ToqueFragilidad#9", Stat = "Ataque", Porcentaje = -5, Hasta = 100 })
	exigir(A.Total(auras, "Ataque", 0, "MayorPorEfecto") == 20, "con un debilitamiento")
end)

prueba("auras: alternativa — cada fuente conserva su expiración", function()
	local auras = {
		{ Fuente = "PulsoVigor#1", Stat = "Ataque", Porcentaje = 15, Hasta = 10 },
		{ Fuente = "PulsoVigor#2", Stat = "Ataque", Porcentaje = 12, Hasta = 50 },
	}
	exigir(A.Total(auras, "Ataque", 5, "MayorPorEfecto") == 15, "vale la mayor")
	exigir(A.Total(auras, "Ataque", 20, "MayorPorEfecto") == 12, "vencida la mayor, cuenta la que sigue")
	exigir(A.Total(auras, "Ataque", 60, "MayorPorEfecto") == 0, "vencidas todas")
end)

prueba("auras: otro stat y auras vencidas no cuentan", function()
	exigir(A.Total({ pulso(1, 5) }, "Ataque", 6, "Sumar") == 0, "vencida")
	exigir(A.Total({ pulso(1) }, "Defensa", 0, "Sumar") == 0, "otro stat")
end)
