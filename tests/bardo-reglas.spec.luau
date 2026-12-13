--!nocheck
-- Efecto funcional de cada Canto y Baile (y de los debuffs del Bufón) sobre
-- lo que calcula el motor, con ReglasBardo (puro) y reloj simulado.
--
-- Pruebas PURAS. `mitigado` reproduce la fórmula de CombatManager
-- (statEfectivo + mitigación Defensa/(Defensa+100)); el contrato estático de
-- statEfectivo ata ese orden en el código real. Nada de esto ejecuta Roblox.

local B = cargar("ReplicatedStorage/Configs/BardoBufonConfig")
local E = cargar("ReplicatedStorage/Modules/EstadosBardo")
local R = cargar("ReplicatedStorage/Modules/ReglasBardo")
local EC = cargar("ReplicatedStorage/Modules/EfectosCombate")
local AA = cargar("ReplicatedStorage/Modules/AcumulacionAuras")
local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local SummonerConfig = cargar("ReplicatedStorage/Configs/SummonerConfig")

local DUR = B.Balance.DuracionBuff

local function con(...)
	local e = E.Nuevo()
	for i, id in { ... } do
		E.AplicarBuff(e, id, tostring(i), 0, DUR)
	end
	return e
end

-- Daño que recibe un objetivo con defensa base `def` (fórmula del motor).
local function mitigado(bruto, def, e, escuela, aurasExtra)
	local extra = (aurasExtra or 0) + R.Stat(e, 1, "Defensa")
	extra = math.max(extra, -ClassConfig.ReduccionDefensaMaxima) + R.Defensa(e, 1, escuela)
	local d = def * (1 + extra / 100)
	return bruto * (1 - d / (d + 100)) * R.Recibido(e, 1, escuela)
end

local function cerca(a, b)
	return math.abs(a - b) < 1e-6
end

local FISICO = { Id = "Golpe", Efectos = { { Tipo = "Danio", Escuela = "Fisico" } } }
local HECHIZO = { Id = "Bola", Efectos = { { Tipo = "Danio", Escuela = "Magico" } } }
local CURA = { Id = "Cura", Efectos = { { Tipo = "Cura" } } }
local HECHIZO_EXACTO = { Id = "Meteoro", RecargaExacta = true, Efectos = { { Tipo = "Danio", Escuela = "Magico" } } }

-- ── Cantos (defensa) ──────────────────────────────────────────────────

prueba("bardo reglas: 001 Balada: +20 % defensa SOLO contra magia", function()
	local e = con("BaladaBastionArcano")
	exigir(R.Defensa(e, 1, "Magico") == 20 and R.Defensa(e, 1, "Fisico") == 0, "solo mágica")
	exigir(mitigado(100, 50, e, "Magico") < mitigado(100, 50, nil, "Magico"), "recibe menos magia")
	exigir(cerca(mitigado(100, 50, e, "Fisico"), mitigado(100, 50, nil, "Fisico")), "el físico no cambia")
	exigir(R.Stat(e, 1, "Defensa") == 0, "no sube la Defensa global")
end)

prueba("bardo reglas: 002 Himno: +20 % defensa SOLO contra golpes físicos", function()
	local e = con("HimnoMuroBronce")
	exigir(R.Defensa(e, 1, "Fisico") == 20 and R.Defensa(e, 1, "Magico") == 0, "solo física")
	exigir(mitigado(100, 50, e, "Fisico") < mitigado(100, 50, nil, "Fisico"), "recibe menos físico")
end)

prueba("bardo reglas: 009 Aria: +30 % mágica y suma con la Balada", function()
	exigir(R.Defensa(con("AriaRefugioAstral"), 1, "Magico") == 30, "+30")
	exigir(R.Defensa(con("AriaRefugioAstral", "BaladaBastionArcano"), 1, "Magico") == 50, "+50")
end)

prueba("bardo reglas: 010 Sinfonía del Guardián: +35 % física y −20 % de empuje (no inmunidad)", function()
	local e = con("SinfoniaGuardianHierro")
	exigir(R.Defensa(e, 1, "Fisico") == 35, "+35")
	exigir(cerca(R.Empuje(e, 1), 0.8), "empuje ×0,8")
	exigir(R.Empuje(e, 1) > 0, "no es inmunidad")
end)

prueba("bardo reglas: 017 Archimago: ×2 maná y −15 % daño mágico; sin crítico ni daño", function()
	local e = con("CantoArchimagoProtector")
	exigir(R.RegenMana(e, 1) == 2, "×2 regen")
	exigir(cerca(R.Recibido(e, 1, "Magico"), 0.85), "−15 % mágico")
	exigir(R.Recibido(e, 1, "Fisico") == 1, "físico igual")
	exigir(R.Critico(e, 1, "Magico") == 0 and R.Stat(e, 1, "Poder") == 0, "no ofensivo")
end)

prueba("bardo reglas: 023 Oda: escudo físico 25 % de la vida máx. actual y 1 % por tick", function()
	local fis, mag = R.Escudos("OdaCorazonMontana", 400, 300)
	exigir(fis == 100 and mag == 0, "100 físico, 0 mágico")
	local e = E.Nuevo()
	E.DarEscudo(e, "OdaCorazonMontana", "1", "Fisico", fis, 0, DUR)
	E.ProgramarRegen(e, "OdaCorazonMontana", "1", 0, DUR, B.Balance.IntervaloRegenVida)
	exigir(E.Absorber(e, "Magico", 50, 1) == 0, "no absorbe magia")
	exigir(E.Absorber(e, "Fisico", 50, 1) == 50, "absorbe físico")
	exigir(B.Fichas.OdaCorazonMontana.Ejes.RegenVida == 1, "1 % por tick")
	exigir(E.TicksRegen(e, 5).OdaCorazonMontana == 1, "un tick a los 5 s")
end)

prueba("bardo reglas: 025 Sinfonía Celestial: +20 % vida y escudo mágico del 25 % ORIGINAL", function()
	local e = con("SinfoniaCelestialGranJuglar")
	exigir(cerca(R.VidaMaxima(e, 1), 1.2), "×1,2")
	local fis, mag = R.Escudos("SinfoniaCelestialGranJuglar", 360, 300)
	exigir(fis == 0 and mag == 75, "25 % de 300 (no de 360)")
	-- Al aplicar y al vencer conserva el porcentaje y nunca mata.
	exigir(R.VidaConservada(150, 300, 360) == 180, "50 % → 50 %")
	exigir(R.VidaConservada(180, 360, 300) == 150, "al vencer vuelve")
	exigir(R.VidaConservada(0.4, 360, 300) >= 1, "nunca mata")
	exigir(R.VidaConservada(360, 360, 300) == 300, "no pasa la máxima")
	-- Ya no: maná cero, casteo instantáneo ni daño mágico.
	exigir(R.Costo(e, 1, HECHIZO) == 1 and R.Casteo(e, 1) == 1 and R.Stat(e, 1, "Poder") == 0, "nada viejo")
	exigir(R.VidaMaxima(con("SinfoniaCelestialGranJuglar"), DUR) == 1, "a los 120 s, nada")
end)

-- ── Bailes (ataque) ───────────────────────────────────────────────────

prueba("bardo reglas: 003 Danza del Filo: +15 % Ataque, no Poder", function()
	local e = con("DanzaFilo")
	exigir(R.Stat(e, 1, "Ataque") == 15 and R.Stat(e, 1, "Poder") == 0, "ataque físico")
end)

prueba("bardo reglas: 004 Zapateo de Chispas: +15 % Poder, no Ataque", function()
	local e = con("ZapateoChispas")
	exigir(R.Stat(e, 1, "Poder") == 15 and R.Stat(e, 1, "Ataque") == 0, "ataque mágico")
end)

prueba("bardo reglas: 011 Berserker: +30 % Ataque y ×1,2 cadencia SOLO física", function()
	local e = con("DanzaBerserker")
	exigir(R.Stat(e, 1, "Ataque") == 30, "+30")
	exigir(cerca(R.Cadencia(e, 1, FISICO), 1.2), "físico ×1,2")
	exigir(R.Cadencia(e, 1, HECHIZO) == 1, "un hechizo no")
end)

prueba("bardo reglas: 012 Ballet del Conjuro: +30 % Poder y ×1,2 casteo", function()
	local e = con("BalletConjuroAcelerado")
	exigir(R.Stat(e, 1, "Poder") == 30, "+30")
	exigir(cerca(R.Casteo(e, 1), 1.2), "×1,2")
end)

prueba("bardo reglas: 018 Dios de la Guerra: ×2 cadencia física (con piso) y +15 pp de crítico físico", function()
	local e = con("DanzaDiosGuerra")
	exigir(R.Cadencia(e, 1, FISICO) == 2, "×2")
	exigir(cerca(R.Critico(e, 1, "Fisico"), 0.15) and R.Critico(e, 1, "Magico") == 0, "crítico físico")
	-- La recarga de 2 s pasa a 1 s; el GCD de 0,8 no baja del piso de 0,4.
	exigir(EC.Acelerado(2, 1 / 2, ClassConfig.GCDMinimo) == 1, "2 → 1")
	exigir(EC.Acelerado(ClassConfig.GCD, 1 / 2, ClassConfig.GCDMinimo) >= ClassConfig.GCDMinimo, "piso")
	-- Con el Berserker: 20 + 100 cortado en ×2.
	exigir(R.Cadencia(con("DanzaDiosGuerra", "DanzaBerserker"), 1, FISICO) == 2, "tope ×2")
	-- El tope global de crítico se respeta: 0,7 de base + 0,15 = 0,75.
	exigir(
		EC.Probabilidad(0.7 + R.Critico(e, 1, "Fisico"), {}, "Critico", 1, ClassConfig.CriticoMaximo) <= 0.75,
		"tope 75 %"
	)
end)

prueba(
	"bardo reglas: 024 Zapateo del Arcanista: crítico mágico, −20 % maná y −10 % recarga SOLO no exacta",
	function()
		local e = con("ZapateoArcanista")
		exigir(cerca(R.Critico(e, 1, "Magico"), 0.15) and R.Critico(e, 1, "Fisico") == 0, "+15 pp mágico")
		exigir(cerca(R.Costo(e, 1, HECHIZO), 0.8) and cerca(R.Costo(e, 1, CURA), 0.8), "hechizos −20 %")
		exigir(R.Costo(e, 1, FISICO) == 1, "golpe físico igual")
		exigir(cerca(R.Recarga(e, 1, HECHIZO), 0.9), "−10 %")
		exigir(R.Recarga(e, 1, HECHIZO_EXACTO) == 1, "una recarga exacta NUNCA")
		exigir(R.Recarga(e, 1, FISICO) == 1, "un golpe físico no")
		-- Las del propio Bardo Cat II–IV son exactas: 024 no las toca.
		for _, h in B.Habilidades do
			if h.Categoria >= 2 then
				exigir(R.Recarga(e, 1, h) == 1, `{h.Id}`)
			end
		end
	end
)

prueba("bardo reglas: 026 Ballet Épico: +50 % daño físico infligido, ni mágico ni inmunidad", function()
	local e = con("BalletEpicoHorda")
	exigir(R.Infligido(e, 1, "Fisico") == 1.5 and R.Infligido(e, 1, "Magico") == 1, "solo físico")
	exigir(R.Infligido(con("BalletEpicoHorda"), DUR, "Fisico") == 1, "vence a los 120 s")
	exigir(R.Recibido(e, 1, "Fisico") == 1, "no da defensa")
end)

-- ── Composición ───────────────────────────────────────────────────────

prueba("bardo reglas: el ataque del Bardo y el Pulso del Summoner se suman (no multiplican)", function()
	local auras = { { Fuente = "PulsoVigor#1", Stat = "Ataque", Porcentaje = 15, Hasta = 100 } }
	local summoner = AA.Total(auras, "Ataque", 1, ClassConfig.PoliticaAurasRepetidas, SummonerConfig.AurasNoAcumulables)
	local total = summoner + R.Stat(con("DanzaFilo", "DanzaBerserker"), 1, "Ataque")
	exigir(total == 60, `15 + 45 = 60, salió {total}`)
	-- Dos Summoners siguen contando una vez (su política no cambió).
	table.insert(auras, { Fuente = "PulsoVigor#2", Stat = "Ataque", Porcentaje = 15, Hasta = 100 })
	exigir(
		AA.Total(auras, "Ataque", 1, ClassConfig.PoliticaAurasRepetidas, SummonerConfig.AurasNoAcumulables) == 15,
		"15"
	)
end)

prueba("bardo reglas: los debuffs de defensa topan en −80 % y la defensa por escuela suma después", function()
	local e = E.Nuevo()
	E.AplicarDebuff(e, "BromaMacabra", "1", 0, 10, 50)
	E.AplicarDebuff(e, "CaosAbsolutoJuglar", "1", 0, 2, 80)
	exigir(R.Stat(e, 1, "Defensa") == -80, "tope −80")
	E.AplicarBuff(e, "BaladaBastionArcano", "2", 0, DUR)
	exigir(mitigado(100, 50, e, "Magico", -10) > 0, "nunca negativo")
end)

prueba("bardo reglas: sin estado del Bardo, todo neutro", function()
	exigir(R.Stat(nil, 1, "Ataque") == 0 and R.Defensa(nil, 1, "Magico") == 0, "stat")
	exigir(R.Infligido(nil, 1, "Fisico") == 1 and R.Recibido(nil, 1, "Magico") == 1, "daño")
	exigir(R.Cadencia(nil, 1, FISICO) == 1 and R.Casteo(nil, 1) == 1, "velocidad")
	exigir(R.Costo(nil, 1, HECHIZO) == 1 and R.Recarga(nil, 1, HECHIZO) == 1, "recursos")
	exigir(R.RegenMana(nil, 1) == 1 and R.VidaMaxima(nil, 1) == 1 and R.Empuje(nil, 1) == 1, "otros")
	exigir(R.CuraRecibida(nil, 1) == 1 and R.Fallo(nil, 1) == 0 and R.Restriccion(nil, 1, HECHIZO) == nil, "debuffs")
end)

-- ── Bufón (debuffs) ───────────────────────────────────────────────────

prueba("bardo reglas: 005 Burla: 15 % de fallo extra 6 s", function()
	local e = E.Nuevo()
	E.AplicarDebuff(e, "BurlaDesconcertante", "1", 0, 6, 15)
	exigir(cerca(R.Fallo(e, 5.99), 0.15) and R.Fallo(e, 6) == 0, "6 s")
end)

prueba("bardo reglas: 013 Risa: +20 % de daño recibido, se suma a la marca de la Danza con tope", function()
	local e = E.Nuevo()
	E.AplicarDebuff(e, "RisaSardonica", "1", 0, 8, 20)
	exigir(cerca(R.Recibido(e, 1, "Fisico"), 1.2) and cerca(R.Recibido(e, 1, "Magico"), 1.2), "+20 %")
	E.AplicarDebuff(e, "DanzaMuerteAcordes", "1", 0, 8, 15)
	exigir(cerca(R.Recibido(e, 1, "Fisico"), 1.35), "+35 %")
	exigir(R.Recibido(e, 8, "Fisico") == 1, "8 s")
	exigir(B.Balance.RangosVulnerables.Comun == nil, "no contra comunes")
end)

prueba("bardo reglas: 014 Imitación: bloquea magia y voz, deja golpes físicos", function()
	local e = E.Nuevo()
	E.AplicarDebuff(e, "ImitacionBurlesca", "1", 0, 4)
	exigir(R.Restriccion(e, 1, HECHIZO) ~= nil and R.Restriccion(e, 1, CURA) ~= nil, "hechizo y cura")
	exigir(R.Restriccion(e, 1, FISICO) == nil, "golpe físico permitido")
	local canto = B.Habilidades[1]
	local baile = B.Habilidades[3]
	exigir(R.Restriccion(e, 1, canto) ~= nil, "un Canto es verbal")
	exigir(R.Restriccion(e, 1, baile) == nil, "un Baile no")
	exigir(R.Restriccion(e, 4, HECHIZO) == nil, "4 s")
end)

prueba("bardo reglas: 016 Corte: crítico seguro solo con un debuff del Bufón vigente", function()
	local e = E.Nuevo()
	exigir(not R.CriticoCorte(e, 1), "sin debuff")
	E.AplicarDebuff(e, "DanzaMuerteAcordes", "1", 0, 8, 15)
	exigir(not R.CriticoCorte(e, 1), "la marca de la Danza no es del Bufón")
	E.AplicarDebuff(e, "ZancadillaGrotesca", "1", 0, 4, 30)
	exigir(R.CriticoCorte(e, 3.9) and not R.CriticoCorte(e, 4), "con la Zancadilla, hasta los 4 s")
end)

prueba("bardo reglas: 019 Broma: defensas al 50 % 10 s", function()
	local e = E.Nuevo()
	E.AplicarDebuff(e, "BromaMacabra", "1", 0, 10, 50)
	exigir(R.Stat(e, 1, "Defensa") == -50 and R.Stat(e, 10, "Defensa") == 0, "−50 % hasta 10 s")
end)

prueba("bardo reglas: 027 Banquete: curas recortadas según la matriz, nunca negativas", function()
	for rango, fila in B.Balance.Banquete do
		local e = E.Nuevo()
		local d = E.AplicarDebuff(e, "BanqueteBufon", "1", 0, 6, -fila.Defensa)
		d.Extra = fila.CuraRecibida
		exigir(R.CuraRecibida(e, 1) == fila.CuraRecibida, rango)
		exigir(R.Stat(e, 1, "Defensa") == fila.Defensa, `{rango}: defensa`)
		exigir(R.CuraRecibida(e, 6) == 1, `{rango}: 6 s`)
	end
	exigir(
		B.Balance.Banquete.RaidBoss.CuraRecibida > 0 and not B.Balance.Banquete.RaidBoss.Desarme,
		"un Raid Boss no queda sin curas ni desarmado"
	)
	exigir(B.Balance.Banquete.Jefe.Silencio < 1, "un jefe, silencio a la mitad")
end)

prueba("bardo reglas: 028 Caos: un jefe conserva defensas mínimas", function()
	exigir(B.Balance.Caos.DefensaJefe > B.Balance.Caos.Defensa, "el jefe baja menos")
	exigir(-B.Balance.Caos.Defensa <= ClassConfig.ReduccionDefensaMaxima, "nunca bajo el tope global")
end)

prueba("bardo reglas: canal en curso bloquea lo demás, no a sí mismo", function()
	exigir(R.Restriccion(nil, 1, FISICO, "DanzaMuerteAcordes") ~= nil, "bloquea")
	exigir(
		R.Restriccion(nil, 1, { Id = "DanzaMuerteAcordes", Efectos = {} }, "DanzaMuerteAcordes") == nil,
		"no a sí misma"
	)
end)

-- ── Geometría del daño adaptativo ─────────────────────────────────────

prueba("bardo reglas: 015 cono de 30° y 20 studs, sin otro piso", function()
	local o, f = Vector3.new(0, 0, 0), Vector3.new(0, 0, -1)
	exigir(R.EnCono(o, f, 30, 20, 8, Vector3.new(0, 0, -15)), "adelante")
	exigir(R.EnCono(o, f, 30, 20, 8, Vector3.new(5, 0, -15)), "dentro del ángulo")
	exigir(not R.EnCono(o, f, 30, 20, 8, Vector3.new(15, 0, -5)), "fuera del ángulo")
	exigir(not R.EnCono(o, f, 30, 20, 8, Vector3.new(0, 0, 15)), "atrás")
	exigir(not R.EnCono(o, f, 30, 20, 8, Vector3.new(0, 0, -25)), "lejos")
	exigir(not R.EnCono(o, f, 30, 20, 8, Vector3.new(0, 12, -10)), "otro piso")
	exigir(R.EnCono(o, f, 30, 20, 8, Vector3.new(1, 0, 1)), "pegado entra")
end)

prueba("bardo reglas: 029 pasillo recto acotado por la pared", function()
	local o, d = Vector3.new(0, 0, 0), Vector3.new(1, 0, 0)
	exigir(R.EnPasillo(o, d, 30, 4, 8, Vector3.new(10, 0, 2)) == 10, "a 10 en el pasillo")
	exigir(R.EnPasillo(o, d, 30, 4, 8, Vector3.new(10, 0, 5)) == nil, "fuera del ancho")
	exigir(R.EnPasillo(o, d, 12, 4, 8, Vector3.new(20, 0, 0)) == nil, "detrás de la pared (largo cortado)")
	exigir(R.EnPasillo(o, d, 30, 4, 8, Vector3.new(-3, 0, 0)) == nil, "atrás")
	exigir(R.EnPasillo(o, d, 30, 4, 8, Vector3.new(10, 9, 0)) == nil, "otro piso")
end)

prueba("bardo reglas: daño adaptativo: escala y canal", function()
	local D = B.Fichas
	exigir(D.GranFinale.Danio.Golpes == 4 and D.DanzaMuerteAcordes.Danio.Golpes == 6, "x4 y 6 pulsos")
	exigir(
		D.DanzaMuerteAcordes.Danio.Golpes * D.DanzaMuerteAcordes.Danio.Intervalo == B.Balance.Canal.Duracion,
		"6 × 1 s = 6 s"
	)
	exigir(D.DanzaCuchillosAcordes.Danio.Golpes == 5 and D.MalabarismoOfensivo.Danio.Golpes == 3, "series")
	for id, f in D do
		if f.Pilar == "Danio" then
			exigir(f.Danio.Base > 0 and f.Danio.Factor > 0 and f.Danio.Factor < 3, `{id}: daño acotado`)
		end
	end
end)

-- ── Revisión independiente del hito J ─────────────────────────────────

prueba("bardo reglas (rev. J): la Imitación bloquea los ataques del Bardo con arma mágica", function()
	local e = E.Nuevo()
	E.AplicarDebuff(e, "ImitacionBurlesca", "1", 0, 4)
	for _, id in
		{ "AcordeAsalto", "OndasChoqueSonicas", "CorteArmonico", "ConciertoRuina", "GranFinale", "DanzaMuerteAcordes" }
	do
		local h
		for _, x in B.Habilidades do
			if x.Id == id then
				h = x
			end
		end
		exigir(R.Restriccion(e, 1, h, nil, "Magico") ~= nil, `{id} con báculo: bloqueada`)
		exigir(R.Restriccion(e, 1, h, nil, "Fisico") == nil, `{id} con espada: permitida`)
	end
end)

prueba("bardo reglas (rev. J): el Zapateo abarata los ataques MÁGICOS del propio Bardo", function()
	local e = con("ZapateoArcanista")
	local acorde = B.Habilidades[7]
	exigir(cerca(R.Costo(e, 1, acorde, "Magico"), 0.8), "con báculo, −20 %")
	exigir(R.Costo(e, 1, acorde, "Fisico") == 1, "con espada, nada")
	exigir(R.Recarga(e, 1, acorde, "Magico") < 1, "Cat I no exacta: −10 %")
	exigir(R.Recarga(e, 1, B.Habilidades[29], "Magico") == 1, "el Finale es exacto")
end)

prueba("bardo reglas (rev. J): los debuffs de defensa del Bufón topan por rango", function()
	local e = E.Nuevo()
	E.AplicarDebuff(e, "BromaMacabra", "1", 0, 10, 50)
	E.AplicarDebuff(e, "CaosAbsolutoJuglar", "1", 0, 2, 30)
	exigir(R.Stat(e, 1, "Defensa") == -80, "sin rango: −80")
	exigir(R.Stat(e, 1, "Defensa", B.Balance.TopeDefensaBufon.RaidBoss) == -30, "Raid Boss: −30")
	exigir(R.Stat(e, 1, "Defensa", B.Balance.TopeDefensaBufon.Jefe) == -40, "jefe: −40")
	exigir(B.Balance.AlturaBuffParty <= 12, "un piso como mucho")
end)
