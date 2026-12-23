--!nocheck
-- 13/12: el Bardo canta y baila SIEMPRE, solo o con cualquier Party.
--
-- Antes, cada Canto/Baile era mágico o físico y solo llegaba a quien tuviera
-- esa «afinidad» por clase (o por arma, los híbridos). Consecuencias: un
-- Guerrero no recibía los Cantos mágicos, y un Bardo solo con espada no podía
-- usar ningún buff mágico («Nadie de tu Party cerca tiene afinidad mágica»).
-- Ahora quién recibe lo decide ReglasBardo.Receptores: el Bardo siempre, y
-- su Party elegible (viva, aliada, misma instancia, radio, piso y línea de
-- visión), sin mirar clase, arma ni raza.
--
-- Partes reales: ReglasBardo.Receptores, EstadosBardo, BardoBufonConfig,
-- ClassConfig, EfectosCombate. El lanzador es un MODELO de lo que valida el
-- motor (barra, recarga, GCD, maná); los contratos estáticos atan el
-- cableado real. Nada de esto se ejecutó en Roblox Studio.

local B = cargar("ReplicatedStorage/Configs/BardoBufonConfig")
local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local GameConfig = cargar("ReplicatedStorage/Configs/GameConfig")
local E = cargar("ReplicatedStorage/Modules/EstadosBardo")
local R = cargar("ReplicatedStorage/Modules/ReglasBardo")
local EC = cargar("ReplicatedStorage/Modules/EfectosCombate")

local RADIO, ALTURA = B.Balance.RadioBuffParty, B.Balance.AlturaBuffParty
local DUR = B.Balance.DuracionBuff
local MAX = GameConfig.Grupos.MaxMiembros

-- Los 14 Cantos y Bailes (todos, no un ejemplo).
local BUFFS = {}
for _, h in B.Habilidades do
	local p = B.Fichas[h.Id].Pilar
	if p == "Canto" or p == "Baile" then
		table.insert(BUFFS, h)
	end
end

-- Un candidato: lo que el servidor sabe de alguien cerca. Clase y raza
-- viajan a propósito: la regla no las mira.
local function persona(nombre, clase, raza, extra)
	local c = {
		Clave = nombre,
		EsLanzador = false,
		Miembro = true,
		Vivo = true,
		MismaInstancia = true,
		Aliado = true,
		Distancia = 10,
		DeltaAltura = 0,
		Visible = true,
		Clase = clase,
		Raza = raza,
	}
	for k, v in extra or {} do
		c[k] = v
	end
	return c
end

local function bardo(nombre)
	return persona(nombre or "Bardo", "BardoBufon", "Humano", { EsLanzador = true, Distancia = 0 })
end

local function claves(lista)
	local s = {}
	for _, k in lista do
		s[k] = (s[k] or 0) + 1
	end
	return s
end

-- Lanzador mínimo (lo que valida el motor que no es del Bardo).
local function lanzador(fuente, mana, equipadas)
	local l = { Fuente = fuente, Mana = mana, Cooldowns = {}, GcdHasta = 0, Cobrado = 0, Clase = "BardoBufon" }
	function l.Lanzar(h, t, candidatos, estados)
		if l.Clase ~= "BardoBufon" then
			return "Clase"
		end
		if equipadas and not table.find(equipadas, h.Id) then
			return "NoEquipada"
		end
		if t < l.GcdHasta then
			return "GCD"
		end
		if t < (l.Cooldowns[h.Id] or 0) then
			return "Recarga"
		end
		local costo = EC.CostoEfectivo(h.CostoMana, 1)
		if not EC.PuedePagar(l.Mana, costo) then
			return "Mana"
		end
		l.Mana -= costo
		l.Cobrado += costo
		l.Cooldowns[h.Id] = t + h.Cooldown
		l.GcdHasta = t + ClassConfig.GCD
		-- Los receptores se eligen en el mismo instante en que se aplica.
		for _, k in R.Receptores(candidatos, RADIO, ALTURA) do
			estados[k] = estados[k] or E.Nuevo()
			E.AplicarBuff(estados[k], h.Id, l.Fuente, t, DUR)
		end
		return "Ok"
	end
	return l
end

local function activa(estados, k, id, t)
	return estados[k] ~= nil and E.Activos(estados[k], t)[id] ~= nil
end

------------------------------------------------------------------------

prueba("composición: el Bardo solo canta y baila los 14 y se beneficia", function()
	for _, h in BUFFS do
		local l = lanzador("1", 10000)
		local estados = {}
		exigir(l.Lanzar(h, 0, { bardo() }, estados) == "Ok", `{h.Id} solo no se lanzó`)
		exigir(activa(estados, "Bardo", h.Id, 1), `{h.Id} solo no benefició al Bardo`)
		exigir(
			E.Activos(estados.Bardo, DUR - 0.01)[h.Id] and not E.Activos(estados.Bardo, DUR + 0.01)[h.Id],
			`{h.Id}: no dura 120 s`
		)
	end
end)

prueba("composición: con un Guerrero, con un Mago, mixtos y de razas distintas, todos reciben", function()
	local parties = {
		{ persona("G", "Guerrero", "Humano") },
		{ persona("M", "Mago", "Elfo") },
		{ persona("T", "Tanque", "Enano"), persona("A", "Arquero", "Orco") },
		{
			persona("H", "Healer", "Elfo"),
			persona("D", "Druida", "Humano"),
			persona("C", "Chatarrero", "Enano"),
			persona("S", "Summoner", "Orco"),
		},
	}
	for i, otros in parties do
		for _, h in BUFFS do
			local l = lanzador("1", 10000)
			local estados = {}
			local cands = { bardo() }
			for _, o in otros do
				table.insert(cands, o)
			end
			exigir(l.Lanzar(h, 0, cands, estados) == "Ok", `party {i}: {h.Id} no se lanzó`)
			exigir(activa(estados, "Bardo", h.Id, 1), `party {i}: {h.Id} no le llegó al Bardo`)
			for _, o in otros do
				exigir(activa(estados, o.Clave, h.Id, 1), `party {i}: {h.Id} no le llegó a {o.Clase}`)
			end
		end
	end
end)

prueba("composición: la clase y la raza no cambian quién recibe", function()
	local base = { bardo(), persona("X", "Guerrero", "Humano"), persona("Y", "Mago", "Elfo") }
	local esperado = claves(R.Receptores(base, RADIO, ALTURA))
	local clases = {}
	for id in ClassConfig.Clases do
		table.insert(clases, id)
	end
	for i, clase in clases do
		local variante = {
			bardo(),
			persona("X", clase, "Orco"),
			persona("Y", clases[(i % #clases) + 1], "Enano"),
		}
		local obtenido = claves(R.Receptores(variante, RADIO, ALTURA))
		for k in esperado do
			exigir(obtenido[k] == 1, `con {clase} cambió quién recibe`)
		end
	end
end)

prueba("composición: varios Bardos en la Party, todos lanzan y el mismo buff no se duplica", function()
	local estados = {}
	local cands1 = { bardo("B1"), persona("B2", "BardoBufon", "Elfo"), persona("B3", "BardoBufon", "Orco") }
	local cands2 = { bardo("B2"), persona("B1", "BardoBufon", "Humano"), persona("B3", "BardoBufon", "Orco") }
	local l1, l2 = lanzador("1", 10000), lanzador("2", 10000)
	for _, h in BUFFS do
		exigir(l1.Lanzar(h, 0, cands1, estados) == "Ok", `B1 no lanzó {h.Id}`)
		exigir(l2.Lanzar(h, 0, cands2, estados) == "Ok", `B2 no lanzó {h.Id}`)
		l1.GcdHasta, l2.GcdHasta = 0, 0
	end
	-- La misma habilidad de dos Bardos cuenta una vez (la mayor por SkillId).
	for _, k in { "B1", "B2", "B3" } do
		local activos = E.Activos(estados[k], 1)
		local n = 0
		for _ in activos do
			n += 1
		end
		exigir(n == #BUFFS, `{k} tiene {n} habilidades activas, tendrían que ser {#BUFFS}`)
	end
end)

prueba("composición: party sin magos, sin guerreros, sin tanques, de dos y llena", function()
	local casos = {
		sinMagos = { persona("G", "Guerrero", "Humano"), persona("A", "Arquero", "Elfo") },
		sinGuerreros = { persona("M", "Mago", "Humano"), persona("H", "Healer", "Elfo") },
		sinTanques = { persona("As", "Asesino", "Orco") },
		deDos = { persona("D", "Druida", "Enano") },
	}
	local llena = {}
	for i = 1, MAX - 1 do
		table.insert(llena, persona(`P{i}`, "Buffer", "Humano"))
	end
	casos.llena = llena
	for nombre, otros in casos do
		local estados = {}
		local l = lanzador("1", 100000)
		local cands = { bardo() }
		for _, o in otros do
			table.insert(cands, o)
		end
		local t = 0
		for _, h in BUFFS do
			exigir(l.Lanzar(h, t, cands, estados) == "Ok", `{nombre}: {h.Id}`)
			t += ClassConfig.GCD
		end
		for _, o in otros do
			exigir(activa(estados, o.Clave, BUFFS[1].Id, t), `{nombre}: {o.Clave} no recibió`)
		end
		exigir(#R.Receptores(cands, RADIO, ALTURA) == #otros + 1, `{nombre}: faltan receptores`)
	end
end)

prueba("composición: el Bardo listado también como miembro recibe una sola vez", function()
	local cands = { bardo(), persona("Bardo", "BardoBufon", "Humano"), persona("G", "Guerrero", "Humano") }
	local lista = R.Receptores(cands, RADIO, ALTURA)
	exigir(claves(lista).Bardo == 1 and #lista == 2, "el Bardo figura dos veces")
	local estados = {}
	lanzador("1", 1000).Lanzar(BUFFS[1], 0, cands, estados)
	exigir(E.CantidadBuffs(estados.Bardo) == 1, "una ejecución le dio dos buffs al Bardo")
end)

prueba("composición: alcance, altura, visión, vida e instancia se conservan; ajenos no reciben", function()
	local cands = {
		bardo(),
		persona("Lejos", "Mago", "Humano", { Distancia = RADIO + 0.1 }),
		persona("Borde", "Mago", "Humano", { Distancia = RADIO }),
		persona("Arriba", "Mago", "Humano", { DeltaAltura = ALTURA + 1 }),
		persona("Pared", "Mago", "Humano", { Visible = false }),
		persona("Muerto", "Mago", "Humano", { Vivo = false }),
		persona("OtraInstancia", "Mago", "Humano", { MismaInstancia = false }),
		persona("Ajeno", "Mago", "Humano", { Miembro = false }),
		persona("Rival", "Mago", "Humano", { Aliado = false }),
	}
	local s = claves(R.Receptores(cands, RADIO, ALTURA))
	exigir(s.Bardo and s.Borde, "faltan el Bardo o el del borde del radio")
	for _, k in { "Lejos", "Arriba", "Pared", "Muerto", "OtraInstancia", "Ajeno", "Rival" } do
		exigir(not s[k], `{k} recibió el buff`)
	end
	-- El lanzador vivo siempre recibe, aunque el grupo no lo liste ni haya
	-- nadie más (no hace falta una Party ficticia).
	local solo = bardo()
	solo.Miembro, solo.Visible, solo.Aliado = false, false, false
	exigir(claves(R.Receptores({ solo }, RADIO, ALTURA)).Bardo == 1, "el Bardo solo no se recibe a sí mismo")
	-- Un Bardo muerto no se da nada a sí mismo.
	exigir(#R.Receptores({ bardo(), persona("G", "Guerrero", "Humano") }, RADIO, ALTURA) == 2, "base")
	local muerto = bardo()
	muerto.Vivo = false
	exigir(not claves(R.Receptores({ muerto }, RADIO, ALTURA)).Bardo, "un Bardo muerto se buffeó")
end)

prueba("composición: maná, recarga, barra y clase siguen rechazando", function()
	local h = BUFFS[1]
	local estados = {}
	local pobre = lanzador("1", h.CostoMana - 1)
	exigir(pobre.Lanzar(h, 0, { bardo() }, estados) == "Mana", "sin maná se lanzó")
	local l = lanzador("1", 10000)
	exigir(l.Lanzar(h, 0, { bardo() }, estados) == "Ok", "base")
	exigir(l.Lanzar(h, ClassConfig.GCD, { bardo() }, estados) == "Recarga", "en recarga se lanzó")
	local sinEquipar = lanzador("1", 10000, {})
	exigir(sinEquipar.Lanzar(h, 0, { bardo() }, estados) == "NoEquipada", "sin equipar se lanzó")
	local otro = lanzador("1", 10000)
	otro.Clase = "Mago" -- cambió de clase: el motor ya no tiene esa habilidad
	exigir(otro.Lanzar(h, 0, { bardo() }, estados) == "Clase", "con otra clase se lanzó")
end)

prueba("composición: la Party cambia después de lanzar y no se aplica a nadie más", function()
	local estados = {}
	local cands = { bardo(), persona("G", "Guerrero", "Humano") }
	local l = lanzador("1", 10000)
	l.Lanzar(BUFFS[1], 0, cands, estados)
	-- Entra alguien y G se va después: lo aplicado quedó; el nuevo no recibió.
	table.insert(cands, persona("Nuevo", "Mago", "Humano"))
	cands[2].Miembro = false
	exigir(activa(estados, "G", BUFFS[1].Id, 1), "a G se le quitó lo ya aplicado")
	exigir(not estados.Nuevo, "el que entró después recibió un buff que no se lanzó para él")
end)

prueba("composición: pedidos duplicados no cobran ni aplican dos veces", function()
	local estados = {}
	local l = lanzador("1", 10000)
	local h = BUFFS[1]
	exigir(l.Lanzar(h, 0, { bardo() }, estados) == "Ok", "primero")
	exigir(l.Lanzar(h, 0, { bardo() }, estados) == "GCD", "el duplicado pasó")
	exigir(l.Cobrado == EC.CostoEfectivo(h.CostoMana, 1), "se cobró dos veces")
	exigir(E.CantidadBuffs(estados.Bardo) == 1, "se aplicó dos veces")
end)
