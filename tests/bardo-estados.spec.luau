--!nocheck
-- Estado puro de los buffs y debuffs del Bardo (EstadosBardo), con reloj
-- simulado. Pruebas PURAS: no ejecutan Roblox ni el servidor.

local E = cargar("ReplicatedStorage/Modules/EstadosBardo")
local B = cargar("ReplicatedStorage/Configs/BardoBufonConfig")

local DUR = B.Balance.DuracionBuff
local TOPES = B.Balance.Topes

local function ejes()
	local t = {}
	for id, f in B.Fichas do
		t[id] = f.Ejes
	end
	return t
end
local EJES = ejes()

local BUFFS = {}
for _, h in B.Habilidades do
	local p = B.Fichas[h.Id].Pilar
	if p == "Canto" or p == "Baile" then
		table.insert(BUFFS, h)
	end
end

local function cerca(a, b)
	return math.abs(a - b) < 1e-9
end

-- 14 pruebas individuales: vigente a 119,99, vencido a 120,00 y a 120,01.
for _, h in BUFFS do
	prueba(`bardo estados: {h.Ref} {h.Id} dura 120 s exactos (119,99 / 120,00 / 120,01)`, function()
		local e = E.Nuevo()
		local t0 = 1000
		E.AplicarBuff(e, h.Id, "7", t0, DUR)
		local eje, valor = next(B.Fichas[h.Id].Ejes)
		exigir(E.Eje(e, t0 + 119.99, eje, EJES, TOPES) == valor, "a 119,99 sigue")
		exigir(E.Eje(e, t0 + 120.00, eje, EJES, TOPES) == 0, "a 120,00 ya venció")
		exigir(E.Eje(e, t0 + 120.01, eje, EJES, TOPES) == 0, "a 120,01 vencido")
		local vencidos = E.Purgar(e, t0 + 120)
		exigir(#vencidos == 1 and vencidos[1].SkillId == h.Id, "Purgar lo devuelve")
		exigir(E.CantidadBuffs(e) == 0, "no deja residuos")
	end)
end

-- 14 pruebas individuales: la duración no es la recarga.
for _, h in BUFFS do
	prueba(`bardo estados: {h.Ref} {h.Id} Cooldown ≠ Duración`, function()
		local esperado = ({ 3, 120, 600, 1200 })[h.Categoria]
		exigir(h.Cooldown == esperado, `recarga {h.Cooldown}`)
		local e = E.Nuevo()
		E.AplicarBuff(e, h.Id, "7", 0, DUR)
		local hasta = E.Activos(e, 0)[h.Id]
		exigir(hasta == 120, `el buff vence a los 120 s, no a los {h.Cooldown}`)
		if h.Categoria ~= 2 then
			exigir(hasta ~= h.Cooldown, "duración distinta de la recarga")
		end
	end)
end

prueba("bardo estados: la misma habilidad de la misma fuente refresca, no duplica", function()
	local e = E.Nuevo()
	local _, nueva = E.AplicarBuff(e, "DanzaFilo", "7", 0, DUR)
	exigir(nueva, "primera es nueva")
	local entrada, nueva2 = E.AplicarBuff(e, "DanzaFilo", "7", 50, DUR)
	exigir(not nueva2, "la segunda refresca")
	exigir(entrada.Hasta == 170, "refresca hasta 120 s desde el nuevo lanzamiento")
	exigir(E.CantidadBuffs(e) == 1, "una sola entrada")
	exigir(E.Eje(e, 60, "AtaqueFisico", EJES, TOPES) == 15, "no suma porcentaje duplicado")
	exigir(E.Eje(e, 169.99, "AtaqueFisico", EJES, TOPES) == 15, "vigente hasta 170")
	exigir(E.Eje(e, 170, "AtaqueFisico", EJES, TOPES) == 0, "vence a 170")
end)

for _, n in { 2, 3, 4, 5 } do
	prueba(`bardo estados: {n} Bardos con el mismo SkillId cuentan una sola vez`, function()
		local e = E.Nuevo()
		for i = 1, n do
			E.AplicarBuff(e, "AriaRefugioAstral", tostring(i), i, DUR)
			E.AplicarBuff(e, "DanzaDiosGuerra", tostring(i), i, DUR)
		end
		exigir(E.CantidadBuffs(e) == 2 * n, "cada fuente conserva su entrada y su reloj")
		exigir(E.Eje(e, 10, "DefensaMagica", EJES, TOPES) == 30, "+30, no +30×n")
		exigir(E.Eje(e, 10, "VelocidadAtaque", EJES, TOPES) == 100, "×2, no ×2^n")
		exigir(E.Eje(e, 10, "CriticoFisico", EJES, TOPES) == 15, "+15 pp")
		-- La primera fuente vence; sigue valiendo por las otras.
		E.Purgar(e, 121.5)
		exigir(E.Eje(e, 121.5, "DefensaMagica", EJES, TOPES) == (if n >= 2 then 30 else 0), "sigue por otra fuente")
		E.Purgar(e, n + 120)
		exigir(E.Eje(e, n + 120, "DefensaMagica", EJES, TOPES) == 0, "al vencer la última, nada")
	end)
end

prueba("bardo estados: con magnitudes distintas cuenta la más potente", function()
	local e = E.Nuevo()
	E.AplicarBuff(e, "DanzaFilo", "1", 0, DUR, 1)
	E.AplicarBuff(e, "DanzaFilo", "2", 0, DUR, 1.5)
	E.AplicarBuff(e, "DanzaFilo", "3", 0, 30, 2)
	exigir(E.Eje(e, 10, "AtaqueFisico", EJES, TOPES) == 30, "15×2 (la más potente)")
	E.Purgar(e, 31)
	exigir(cerca(E.Eje(e, 31, "AtaqueFisico", EJES, TOPES), 22.5), "al vencer, la siguiente (15×1,5)")
end)

prueba("bardo estados: habilidades distintas se suman (001 + 009 = +50 % M.Def)", function()
	local e = E.Nuevo()
	E.AplicarBuff(e, "BaladaBastionArcano", "1", 0, DUR)
	E.AplicarBuff(e, "AriaRefugioAstral", "1", 0, DUR)
	exigir(E.Eje(e, 5, "DefensaMagica", EJES, TOPES) == 50, "+50")
	E.AplicarBuff(e, "HimnoMuroBronce", "1", 0, DUR)
	E.AplicarBuff(e, "SinfoniaGuardianHierro", "1", 0, DUR)
	exigir(E.Eje(e, 5, "DefensaFisica", EJES, TOPES) == 55, "+55 física")
	E.AplicarBuff(e, "DanzaFilo", "1", 0, DUR)
	E.AplicarBuff(e, "DanzaBerserker", "1", 0, DUR)
	exigir(E.Eje(e, 5, "AtaqueFisico", EJES, TOPES) == 45, "+45 ataque físico")
	exigir(E.Eje(e, 5, "VelocidadAtaque", EJES, TOPES) == 20, "+20 velocidad")
	-- Un Canto y un Baile coexisten: bailar no borra el Canto.
	exigir(E.Eje(e, 5, "DefensaMagica", EJES, TOPES) == 50, "el Canto sigue")
end)

prueba("bardo estados: topes del agregado (cadencia ×2 máx., ataque +60 %)", function()
	local e = E.Nuevo()
	E.AplicarBuff(e, "DanzaBerserker", "1", 0, DUR)
	E.AplicarBuff(e, "DanzaDiosGuerra", "1", 0, DUR)
	exigir(E.Eje(e, 1, "VelocidadAtaque", EJES, TOPES) == 100, "20 + 100 cortado en 100")
	E.AplicarBuff(e, "DanzaFilo", "1", 0, DUR, 2) -- 30
	E.AplicarBuff(e, "DanzaBerserker", "2", 0, DUR, 1.5) -- 45
	exigir(E.Eje(e, 1, "AtaqueFisico", EJES, TOPES) == 60, "30 + 45 cortado en 60")
end)

prueba("bardo estados: un eje sin tope declarado vale 0 (falla cerrado)", function()
	local e = E.Nuevo()
	E.AplicarBuff(e, "DanzaFilo", "1", 0, DUR)
	exigir(E.Eje(e, 1, "AtaqueFisico", EJES, {}) == 0, "sin tope, 0")
end)

prueba("bardo estados: el agregado no depende del orden de aplicación", function()
	local ordenes = {
		{ "DanzaFilo#1", "DanzaBerserker#2", "DanzaFilo#3", "DanzaDiosGuerra#1" },
		{ "DanzaDiosGuerra#1", "DanzaFilo#3", "DanzaBerserker#2", "DanzaFilo#1" },
	}
	local resultados = {}
	for i, orden in ordenes do
		local e = E.Nuevo()
		for _, x in orden do
			local id, f = string.match(x, "^(%w+)#(%w+)$")
			E.AplicarBuff(e, id, f, 0, DUR, if f == "3" then 1.2 else 1)
		end
		resultados[i] = {
			E.Eje(e, 1, "AtaqueFisico", EJES, TOPES),
			E.Eje(e, 1, "VelocidadAtaque", EJES, TOPES),
			E.Eje(e, 1, "CriticoFisico", EJES, TOPES),
		}
	end
	for k = 1, 3 do
		exigir(cerca(resultados[1][k], resultados[2][k]), `eje {k} depende del orden`)
	end
end)

prueba("bardo estados: escudos separados por escuela (023 físico, 025 mágico)", function()
	local e = E.Nuevo()
	E.DarEscudo(e, "OdaCorazonMontana", "1", "Fisico", 250, 0, DUR)
	E.DarEscudo(e, "SinfoniaCelestialGranJuglar", "1", "Magico", 200, 0, DUR)
	exigir(E.Absorber(e, "Magico", 50, 1) == 50, "el mágico absorbe magia")
	exigir(E.EscudoTotal(e, "Fisico", 1) == 250, "el físico no se tocó")
	exigir(E.Absorber(e, "Fisico", 300, 1) == 250, "el físico absorbe hasta su reserva")
	exigir(E.EscudoTotal(e, "Magico", 1) == 150, "el mágico no se tocó")
	exigir(E.Absorber(e, "Fisico", 10, 1) == 0, "agotado no absorbe")
	exigir(E.Absorber(e, "Magico", 10, 120) == 0, "a los 120 s venció")
	E.Purgar(e, 120)
	exigir(next(e.Escudos) == nil, "sin residuos")
end)

prueba("bardo estados: otro Bardo renueva el escudo al mayor, sin sumarlo", function()
	local e = E.Nuevo()
	E.DarEscudo(e, "OdaCorazonMontana", "1", "Fisico", 250, 0, DUR)
	E.Absorber(e, "Fisico", 200, 1)
	E.DarEscudo(e, "OdaCorazonMontana", "2", "Fisico", 100, 10, DUR)
	exigir(E.EscudoTotal(e, "Fisico", 11) == 100, "50 restantes vs 100: el mayor, no 150")
	E.DarEscudo(e, "OdaCorazonMontana", "3", "Fisico", 40, 20, DUR)
	exigir(E.EscudoTotal(e, "Fisico", 21) == 100, "no baja")
	exigir(E.Absorber(e, "Fisico", 1000, 139.99) == 100, "vence a 20 + 120")
end)

prueba("bardo estados: regeneración de 24 ticks y refrescar no regala ticks", function()
	local e = E.Nuevo()
	E.ProgramarRegen(e, "OdaCorazonMontana", "1", 0, DUR, 5)
	local total = 0
	for t = 0, 130, 0.5 do
		local ticks = E.TicksRegen(e, t)
		total += ticks.OdaCorazonMontana or 0
	end
	exigir(total == 24, `24 ticks, salieron {total}`)
	-- Refresco a mitad: extiende el final, no adelanta el próximo tick.
	local e2 = E.Nuevo()
	E.ProgramarRegen(e2, "OdaCorazonMontana", "1", 0, DUR, 5)
	local antes = 0
	for t = 0, 62, 1 do
		antes += E.TicksRegen(e2, t).OdaCorazonMontana or 0
	end
	exigir(antes == 12, "12 ticks hasta 62")
	E.ProgramarRegen(e2, "OdaCorazonMontana", "2", 62, DUR, 5)
	exigir((E.TicksRegen(e2, 62).OdaCorazonMontana or 0) == 0, "refrescar no da un tick inmediato")
	local despues = 0
	for t = 63, 200, 1 do
		despues += E.TicksRegen(e2, t).OdaCorazonMontana or 0
	end
	exigir(despues == 24, `de 65 a 180: 24 ticks, salieron {despues}`)
end)

prueba("bardo estados: un servidor lento entrega los ticks tarde, no de más", function()
	local e = E.Nuevo()
	E.ProgramarRegen(e, "OdaCorazonMontana", "1", 0, DUR, 5)
	exigir((E.TicksRegen(e, 4.99).OdaCorazonMontana or 0) == 0, "ninguno antes de su hora")
	exigir(E.TicksRegen(e, 500).OdaCorazonMontana == 24, "salto de 500 s: 24, no 100")
	exigir(next(E.TicksRegen(e, 600)) == nil, "después, nada")
end)

prueba("bardo estados: debuffs uno por SkillId, renovar no suma", function()
	local e = E.Nuevo()
	E.AplicarDebuff(e, "RisaSardonica", "1", 0, 8, 20)
	E.AplicarDebuff(e, "RisaSardonica", "2", 3, 8, 20)
	local ids = { RisaSardonica = true, DanzaMuerteAcordes = true }
	exigir(E.SumaDebuffs(e, 4, ids, 40) == 20, "dos Bardos: +20, no +40")
	exigir(E.Debuff(e, "RisaSardonica", 10.99) ~= nil, "renovado hasta 11")
	exigir(E.Debuff(e, "RisaSardonica", 11) == nil, "a los 11 venció")
	E.AplicarDebuff(e, "RisaSardonica", "1", 20, 8, 20)
	E.AplicarDebuff(e, "DanzaMuerteAcordes", "1", 20, 8, 15)
	exigir(E.SumaDebuffs(e, 21, ids, 40) == 35, "distintos se suman")
	exigir(E.SumaDebuffs(e, 21, ids, 30) == 30, "con tope")
end)

prueba("bardo estados: la Finta se consume una sola vez", function()
	local e = E.Nuevo()
	E.AplicarDebuff(e, "FintaHumillante", "1", 0, 10)
	exigir(E.ConsumirDebuff(e, "FintaHumillante", 1) == true, "primer crítico garantizado: se anula")
	exigir(E.ConsumirDebuff(e, "FintaHumillante", 1) == false, "el segundo golpe simultáneo no")
	E.AplicarDebuff(e, "FintaHumillante", "1", 0, 10)
	exigir(E.ConsumirDebuff(e, "FintaHumillante", 10) == false, "vencida no anula")
end)

prueba("bardo estados: Vaciar (muerte) y QuitarDebuffs (purificación)", function()
	local e = E.Nuevo()
	E.AplicarBuff(e, "DanzaFilo", "1", 0, DUR)
	E.DarEscudo(e, "OdaCorazonMontana", "1", "Fisico", 10, 0, DUR)
	E.ProgramarRegen(e, "OdaCorazonMontana", "1", 0, DUR, 5)
	E.AplicarDebuff(e, "BromaMacabra", "1", 0, 10, 50)
	E.AplicarDebuff(e, "ZancadillaGrotesca", "1", 0, 4, 30)
	exigir(E.QuitarDebuffs(e) == 2, "dos debuffs")
	exigir(E.CantidadBuffs(e) == 1, "purificar no toca los buffs")
	E.Vaciar(e)
	exigir(E.Vacio(e), "muerte: nada")
end)

prueba("bardo estados: entradas inválidas fallan (NaN, infinito, duración 0)", function()
	local e = E.Nuevo()
	exigir(not pcall(E.AplicarBuff, e, "DanzaFilo", "1", 0 / 0, DUR), "NaN")
	exigir(not pcall(E.AplicarBuff, e, "DanzaFilo", "1", 0, math.huge), "infinito")
	exigir(not pcall(E.AplicarBuff, e, "DanzaFilo", "1", 0, 0), "duración 0")
	exigir(not pcall(E.AplicarBuff, e, "DanzaFilo", "1", 0, DUR, 0), "potencia 0")
	exigir(not pcall(E.ProgramarRegen, e, "Oda", "1", 0, DUR, 0), "intervalo 0 (bucle infinito)")
	exigir(E.CantidadBuffs(e) == 0, "nada quedó a medias")
end)
