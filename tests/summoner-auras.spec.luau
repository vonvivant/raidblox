--!nocheck
-- Auras de varios Summoners sobre el mismo aliado (AcumulacionAuras).
-- Política "MayorPorEfecto" aprobada por el dueño el 12/12, delimitada a las
-- auras del Buffer del Summoner (SummonerConfig.AurasNoAcumulables).

local A = cargar("ReplicatedStorage/Modules/AcumulacionAuras")
local S = cargar("ReplicatedStorage/Configs/SummonerConfig")
local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")

local POL = ClassConfig.PoliticaAurasRepetidas
local LIM = S.AurasNoAcumulables

local function aura(efecto, uid, stat, pct, hasta)
	return { Fuente = `{efecto}#{uid}`, Stat = stat, Porcentaje = pct, Hasta = hasta or 100 }
end

-- El Pulso de Vigor de un Summoner: dos auras (Ataque y Poder), como lo
-- aplica SummonerHabilidades.
local function pulso(lista, uid, pct, hasta)
	table.insert(lista, aura("PulsoVigor", uid, "Ataque", pct or 15, hasta))
	table.insert(lista, aura("PulsoVigor", uid, "Poder", pct or 15, hasta))
end

local function sinFuente(lista, uid)
	for i = #lista, 1, -1 do
		if string.match(lista[i].Fuente, "#(%d+)$") == tostring(uid) then
			table.remove(lista, i)
		end
	end
end

prueba("auras: la política vigente es la aprobada y está delimitada", function()
	exigir(POL == "MayorPorEfecto", "política aprobada el 12/12")
	local n = 0
	for id in LIM do
		n += 1
		exigir(id == "PulsoVigor" or id == "AuraEgida", `{id} no debería estar limitada`)
	end
	exigir(n == 2, "solo Pulso de Vigor y Aura de Égida")
end)

prueba("auras: dos y cinco Summoners con Pulso de Vigor no suman Ataque ni Poder", function()
	for _, cuantos in { 2, 5 } do
		local auras = {}
		for uid = 1, cuantos do
			pulso(auras, uid)
		end
		exigir(A.Total(auras, "Ataque", 0, POL, LIM) == 15, `{cuantos} Summoners: +15 % de Ataque`)
		exigir(A.Total(auras, "Poder", 0, POL, LIM) == 15, `{cuantos} Summoners: +15 % de Poder`)
	end
end)

prueba("auras: el Aura de Égida sigue la misma regla para Defensa", function()
	for _, cuantos in { 2, 5 } do
		local auras = {}
		for uid = 1, cuantos do
			table.insert(auras, aura("AuraEgida", uid, "Defensa", 20))
		end
		exigir(A.Total(auras, "Defensa", 0, POL, LIM) == 20, `{cuantos} Summoners: +20 % de Defensa`)
	end
end)

prueba("auras: distintas magnitudes — cuenta la mayor", function()
	local auras = {}
	pulso(auras, 1, 15)
	pulso(auras, 2, 18) -- p. ej. con talentos
	pulso(auras, 3, 12)
	exigir(A.Total(auras, "Ataque", 0, POL, LIM) == 18, "la de 18")
end)

prueba("auras: distintas duraciones — al vencer la mayor, cuenta la siguiente", function()
	local auras = {}
	pulso(auras, 1, 18, 10)
	pulso(auras, 2, 15, 50)
	exigir(A.Total(auras, "Ataque", 5, POL, LIM) == 18, "vale la mayor")
	exigir(A.Total(auras, "Ataque", 20, POL, LIM) == 15, "vencida, la siguiente")
	exigir(A.Total(auras, "Ataque", 60, POL, LIM) == 0, "vencidas todas")
end)

prueba("auras: muerte, desconexión, reemplazo o cambio de clase quitan esa fuente y se recalcula", function()
	-- En los cuatro casos la entidad se va y SummonerHabilidades.Limpiar quita
	-- sus auras dependientes (QuitarAuras con su fuente `Efecto#UserId`).
	for _, caso in { "muerte", "desconexión", "reemplazo", "cambio de clase" } do
		local auras = {}
		pulso(auras, 1, 18)
		pulso(auras, 2, 15)
		table.insert(auras, aura("AuraEgida", 1, "Defensa", 20))
		sinFuente(auras, 1)
		exigir(A.Total(auras, "Ataque", 0, POL, LIM) == 15, `{caso}: queda la del otro Summoner`)
		exigir(A.Total(auras, "Defensa", 0, POL, LIM) == 0, `{caso}: su Égida también se va`)
		sinFuente(auras, 2)
		exigir(A.Total(auras, "Ataque", 0, POL, LIM) == 0, `{caso}: sin Summoners, nada`)
	end
end)

prueba("auras: auras diferentes siguen siendo compatibles", function()
	local auras = {}
	pulso(auras, 1)
	pulso(auras, 2)
	table.insert(auras, { Fuente = "GritoDeGuerra", Stat = "Ataque", Porcentaje = 10, Hasta = 100 })
	table.insert(auras, { Fuente = "AuraFuerza", Stat = "Ataque", Porcentaje = 12, Hasta = 100 })
	exigir(A.Total(auras, "Ataque", 0, POL, LIM) == 37, "Pulso 15 + Grito 10 + Aura de Fuerza 12")
	-- Pulso (Ataque) y Égida (Defensa) no se tocan entre sí.
	table.insert(auras, aura("AuraEgida", 1, "Defensa", 20))
	exigir(A.Total(auras, "Defensa", 0, POL, LIM) == 20, "Égida aparte")
end)

prueba("auras: los debilitamientos se suman como siempre", function()
	local auras = {
		aura("ToqueFragilidad", 1, "Defensa", -20),
		aura("ToqueFragilidad", 2, "Defensa", -20),
		aura("DominioAbismo", 3, "Defensa", -70),
	}
	exigir(A.Total(auras, "Defensa", 0, POL, LIM) == -110, "suma sin regla del mayor (el motor aplica el tope)")
	exigir(math.max(-110, -ClassConfig.ReduccionDefensaMaxima) == -80, "el tope de −80 % sigue")
	table.insert(auras, aura("AuraEgida", 4, "Defensa", 20))
	table.insert(auras, aura("AuraEgida", 5, "Defensa", 20))
	exigir(A.Total(auras, "Defensa", 0, POL, LIM) == -90, "−110 + 20 (una sola Égida)")
end)

prueba("auras: ninguna aura de otra clase cambia de comportamiento", function()
	for claseId, def in ClassConfig.Clases do
		if claseId == "Summoner" then
			continue
		end
		for _, h in def.Habilidades do
			for _, e in h.Efectos do
				if e.Tipo == "Aura" then
					exigir(not LIM[h.Id], `{claseId}.{h.Id} quedó limitada`)
					-- Aun si dos fuentes de esa habilidad llevaran la marca `#`,
					-- se suman: la regla del mayor no las alcanza.
					local auras = {
						{ Fuente = h.Id, Stat = e.Stat, Porcentaje = e.Porcentaje, Hasta = 100 },
						{ Fuente = `{h.Id}#2`, Stat = e.Stat, Porcentaje = e.Porcentaje, Hasta = 100 },
					}
					local esperado = 2 * e.Porcentaje
					exigir(A.Total(auras, e.Stat, 0, POL, LIM) == esperado, `{claseId}.{h.Id} dejó de sumarse`)
					exigir(
						A.Total(auras, e.Stat, 0, POL, LIM) == A.Total(auras, e.Stat, 0, "Sumar", LIM),
						`{claseId}.{h.Id}: igual que con la política anterior`
					)
				end
			end
		end
	end
end)

prueba("auras: sin la lista de limitadas, la política no limita nada", function()
	local auras = {}
	pulso(auras, 1)
	pulso(auras, 2)
	exigir(A.Total(auras, "Ataque", 0, POL, nil) == 30, "delimitación explícita: sin lista, suma")
end)

prueba("auras: el mismo Summoner no se suma a sí mismo", function()
	exigir(A.Efecto("PulsoVigor#7") == A.Efecto("PulsoVigor#8"), "mismo efecto")
	exigir(A.Efecto("PulsoVigor#7") == "PulsoVigor", "el efecto es la habilidad")
	exigir(A.Efecto("GritoDeGuerra") == "GritoDeGuerra", "las demás clases, la fuente entera")
end)

prueba("auras: política anterior (Sumar) conservada para comparar", function()
	local auras = {}
	for uid = 1, 5 do
		pulso(auras, uid)
	end
	exigir(A.Total(auras, "Ataque", 0, "Sumar", LIM) == 75, "con Sumar eran +75 %")
end)

prueba("auras: otro stat y auras vencidas no cuentan", function()
	local auras = {}
	pulso(auras, 1, 15, 5)
	exigir(A.Total(auras, "Ataque", 6, POL, LIM) == 0, "vencida")
	exigir(A.Total(auras, "Defensa", 0, POL, LIM) == 0, "otro stat")
end)
