--!nocheck
-- Ejecuta ChamanManager real con reloj, motor y servicios de mentira: lo que
-- se prueba es la lógica del Chamán (cupos, Avatar, maldiciones, Legado,
-- restricciones), no el motor. El motor de verdad se prueba en Studio.
local Ch = cargar("ReplicatedStorage/Configs/ChamanConfig")
local ruta = "ServerScriptService/Systems/Combate/ChamanManager"
local combate = "ServerScriptService/Systems/Combate/"
local sistemas = "ServerScriptService/Systems/"

local function senal()
	local obs = {}
	return {
		Connect = function(_, fn)
			table.insert(obs, fn)
		end,
		Fire = function(_, ...)
			for _, fn in obs do
				fn(...)
			end
		end,
	}
end

local function objeto(clase)
	local attrs = {}
	local o = { ClassName = clase, Atributos = attrs }
	function o:SetAttribute(k, v)
		attrs[k] = v
	end
	function o:GetAttribute(k)
		return attrs[k]
	end
	function o:FindFirstChild(nombre)
		return rawget(o, "_hijo_" .. nombre)
	end
	function o:Destroy()
		o.Destruido = true
	end
	return o
end

local idx = {}
for i, h in Ch.Habilidades do
	idx[h.Id] = i
end

local function ejecutar(casos)
	local mundo =
		{ t = 100, heartbeat = senal(), zonas = {}, efectos = {}, quitadas = 0, aturdidos = {}, entidades = {} }
	local players = {}
	local porUid = {}
	local originales = {}
	local viejos = { SERVICIOS.Players, SERVICIOS.RunService, SERVICIOS.Workspace, DOBLES.Instance }
	SERVICIOS.Players = {
		GetPlayers = function()
			return players
		end,
		GetPlayerByUserId = function(_, uid)
			return porUid[uid]
		end,
		PlayerRemoving = senal(),
	}
	SERVICIOS.RunService = { Heartbeat = mundo.heartbeat }
	SERVICIOS.Workspace = objeto("Workspace")
	DOBLES.Instance = {
		new = function(clase)
			return objeto(clase)
		end,
	}
	local function doble(nombre, valor)
		originales[nombre] = { existente = CACHE[nombre] }
		CACHE[nombre] = valor
	end
	local function combatiente(pos, extra)
		local modelo = objeto("Model")
		modelo.Parent = SERVICIOS.Workspace
		local raiz = objeto("Part")
		raiz.Position = pos
		raiz.CFrame = { LookVector = Vector3.new(0, 0, -1), RightVector = Vector3.new(1, 0, 0) }
		local c = {
			Modelo = modelo,
			Raiz = raiz,
			Humanoid = { Health = 100, MaxHealth = 100 },
			Stats = { VidaMax = 100, ManaMax = 100, RoboVida = 0 },
			Mana = 50,
			Escudo = 0,
			EscudoHasta = 0,
			CegadoHasta = 0,
			Estado = "Idle",
			Instancia = "A",
			Bando = "Jugadores",
			Rango = "Comun",
		}
		for k, v in extra or {} do
			c[k] = v
		end
		return c
	end
	local function jugador(id, clase, pos, grupo)
		local p = objeto("Player")
		p.UserId, p.Clase, p.Grupo = id, clase, grupo
		local c = combatiente(pos or Vector3.new(0, 0, 0))
		c.Player = p
		p.Co = c
		table.insert(players, p)
		porUid[id] = p
		return c
	end
	local function enemigo(pos, extra)
		local c = combatiente(pos, extra)
		c.Bando = "Enemigos"
		table.insert(mundo.efectos, nil)
		mundo.enemigos = mundo.enemigos or {}
		table.insert(mundo.enemigos, c)
		return c
	end
	local especial, hooks = {}, nil
	local function vivo(c)
		return c.Humanoid.Health > 0 and not c.Quitado
	end
	local function registrar(tipo, o, extra)
		table.insert(mundo.efectos, { Tipo = tipo, O = o, Extra = extra })
	end
	local CM = {
		Ahora = function()
			return mundo.t
		end,
		DeJugador = function(p)
			return p.Co
		end,
		JugadorDe = function(c)
			return c.Player or (c.Duenio and c.Duenio.Player)
		end,
		InstanciaDe = function(c)
			return (c.Duenio or c).Instancia
		end,
		MismaInstancia = function(a, b)
			return (a.Duenio or a).Instancia == (b.Duenio or b).Instancia
		end,
		EstaVivo = vivo,
		LineaDeVision = function()
			return mundo.pared ~= true
		end,
		EnemigosEnRadio = function(c, centro, r)
			local salida = {}
			for _, e in mundo.enemigos or {} do
				if vivo(e) and (e.Raiz.Position - centro).Magnitude <= r then
					table.insert(salida, e)
				end
			end
			for _, p in players do
				local o = p.Co
				if o ~= c and p.Rival == c.Player and vivo(o) and (o.Raiz.Position - centro).Magnitude <= r then
					table.insert(salida, o)
				end
			end
			return salida
		end,
		PuedeAtacarA = function(c, o)
			return vivo(o) and (o.Duenio or o).Instancia == (c.Duenio or c).Instancia and not o.Invisible
		end,
		EsInvisible = function(o)
			return o.Invisible == true
		end,
		Revelar = function(o)
			o.Invisible = false
			registrar("Revelar", o)
		end,
		ResultadoControl = function(o)
			if o.Modelo:GetAttribute("Invulnerable") then
				return "Fase"
			end
			return if o.InmuneControl then "Inmune" else "Aplicable"
		end,
		AplicarEfecto = function(_f, o, efecto)
			if o.Modelo:GetAttribute("Invulnerable") then
				return
			end
			registrar(efecto.Tipo, o, efecto)
		end,
		PublicarEfectos = function() end,
		Anunciar = function() end,
		PenalizarProximaRecarga = function(o, f, d)
			registrar("Penalizar", o, { Factor = f, Duracion = d })
		end,
		Confundir = function(o, d)
			o.ConfusoHasta = mundo.t + d
			return true
		end,
		Confundido = function(o)
			return (o.ConfusoHasta or 0) > mundo.t
		end,
		Desplazable = function()
			return true
		end,
		RalentizarAtaques = function(o, fuente, pct, d)
			registrar("RalentizarAtaques", o, { Fuente = fuente, Porcentaje = pct, Duracion = d })
		end,
		Desarmado = function(o)
			return (o.DesarmadoHasta or 0) > mundo.t
		end,
		Desarmar = function(o, d)
			o.DesarmadoHasta = mundo.t + d
			registrar("Desarmar", o)
		end,
		AplicarFactorVelocidad = function(o, nombre, f)
			registrar("Velocidad", o, { Nombre = nombre, Factor = f })
		end,
		Jerarquia = function(o)
			return o.Rango
		end,
		EsJefe = function(o)
			return o.Rango == "Jefe" or o.Rango == "RaidBoss"
		end,
		Silenciado = function(o)
			return (o.SilencioHasta or 0) > mundo.t
		end,
		Silenciar = function(o, d)
			o.SilencioHasta = mundo.t + d
			registrar("Silenciar", o)
			return true
		end,
		ReducirEscudo = function(o, n)
			o.Escudo = math.max(0, o.Escudo - n)
		end,
		DarEscudo = function(o, n, d)
			o.Escudo, o.EscudoHasta = n, mundo.t + d
		end,
		Aturdir = function(o, d, ignorar)
			table.insert(mundo.aturdidos, { O = o, D = d, Ignorar = ignorar })
		end,
		Inmovilizar = function(o)
			registrar("Inmovilizar", o)
		end,
		RegistrarInvocacion = function(duenio, modelo, nombre, stats)
			local e = combatiente(Vector3.new(0, 0, 0))
			e.Modelo, e.Duenio, e.EsInvocacion, e.Nombre = modelo, duenio, true, nombre
			e.Humanoid = { Health = stats.VidaMax, MaxHealth = stats.VidaMax }
			table.insert(mundo.entidades, e)
			return e
		end,
		QuitarInvocacion = function(e)
			if not e.Quitado then
				e.Quitado = true
				mundo.quitadas += 1
			end
		end,
		RegistrarEspecial = function(n, e)
			especial[n] = e
		end,
		RegistrarModificadores = function(h)
			hooks = h
		end,
		RegistrarCambioClase = function(fn)
			mundo.cambioClase = fn
		end,
		ImpactoResuelto = senal(),
		Murio = senal(),
	}
	-- El Chamán no cura, no revive ni da maná: si lo intentara, la prueba cae.
	for _, prohibida in { "Curar", "FijarRecurso", "RestaurarMana", "TransferirMana", "FijarManaExacto" } do
		CM[prohibida] = function()
			error("el Chamán no puede llamar a CombatManager." .. prohibida)
		end
	end
	doble(combate .. "CombatManager", CM)
	doble(combate .. "Desplazamiento", {
		LugarSeguro = function(_, _, punto)
			return CFrame.new(punto)
		end,
		Mover = function(o)
			registrar("Mover", o)
			return true
		end,
	})
	doble(combate .. "ZonasCombate", {
		AlSuelo = function(p)
			return p
		end,
		Crear = function(p)
			local zona = { Parametros = p, Hasta = mundo.t + p.Duracion }
			table.insert(mundo.zonas, zona)
			return zona
		end,
	})
	doble(sistemas .. "DataManager", {
		GetData = function(p)
			return { Clase = p.Clase }
		end,
	})
	doble(sistemas .. "GrupoManager", {
		MismoGrupo = function(a, b)
			return a.Grupo ~= nil and a.Grupo == b.Grupo
		end,
	})
	CACHE[ruta] = nil
	local Manager = cargar(ruta)
	Manager.Init()
	local function usar(id, c, o, punto)
		local h = Ch.Habilidades[idx[id]]
		local e = especial[h.Especial]
		assert(e, "sin especial " .. h.Especial)
		local motivo = e.Puede and e.Puede(c, h, o, punto)
		if motivo then
			return false, motivo
		end
		e.Hacer(c, h, o, punto)
		return true
	end
	local function pulsar()
		for _, z in mundo.zonas do
			if z.Hasta > mundo.t then
				local lista = CM.EnemigosEnRadio(z.Parametros.Duenio, z.Parametros.Centro, z.Parametros.Radio)
				z.Parametros.AlPulso(lista, z)
			end
		end
	end
	local function avanzar(seg)
		mundo.t += seg
		mundo.heartbeat:Fire()
	end
	local ok, err = pcall(casos, {
		mundo = mundo,
		jugador = jugador,
		enemigo = enemigo,
		usar = usar,
		pulsar = pulsar,
		avanzar = avanzar,
		hooks = function()
			return hooks
		end,
		especial = especial,
		Manager = Manager,
		CM = CM,
	})
	for nombre, o in originales do
		CACHE[nombre] = o.existente
	end
	CACHE[ruta] = nil
	SERVICIOS.Players, SERVICIOS.RunService, SERVICIOS.Workspace, DOBLES.Instance =
		viejos[1], viejos[2], viejos[3], viejos[4]
	if not ok then
		error(err, 0)
	end
end

local function cuenta(mundo, tipo, o)
	local n = 0
	for _, e in mundo.efectos do
		if e and e.Tipo == tipo and (o == nil or e.O == o) then
			n += 1
		end
	end
	return n
end

prueba("chaman servidor: catálogo de 30, 8/8/8/6, calidades, recargas y especiales registrados", function()
	local calidades = {
		"Comun",
		"Inusual",
		"Comun",
		"Inusual",
		"Inusual",
		"Comun",
		"Inusual",
		"Inusual",
		"Rara",
		"Rara",
		"Rara",
		"Rara",
		"Rara",
		"Epica",
		"Epica",
		"Rara",
		"Epica",
		"Epica",
		"Epica",
		"Epica",
		"Epica",
		"Epica",
		"Epica",
		"Epica",
		"Legendaria",
		"Legendaria",
		"Legendaria",
		"Legendaria",
		"Legendaria",
		"Legendaria",
	}
	local recargasI = { 2.5, 2.5, 2.5, 3, 3, 2.5, 3, 3 }
	exigir(#Ch.Habilidades == 30, "30 habilidades")
	local cats = { 0, 0, 0, 0 }
	for i, h in Ch.Habilidades do
		exigir(h.Id == string.format("CHAMAN_%03d", i), "Id consecutivo " .. h.Id)
		exigir(h.Calidad == calidades[i], h.Id .. " calidad " .. tostring(h.Calidad))
		cats[h.Categoria] += 1
		if h.Categoria == 1 then
			exigir(h.Cooldown == recargasI[i] and not h.RecargaExacta, h.Id .. " recarga I")
		else
			exigir(h.Cooldown == ({ 0, 120, 600, 1200 })[h.Categoria] and h.RecargaExacta, h.Id .. " recarga exacta")
		end
		exigir(h.CostoMana > 0 and h.ResuelveEspecial and h.MismaInstancia, h.Id .. " costo y resolución")
	end
	exigir(table.concat(cats, "/") == "8/8/8/6", table.concat(cats, "/"))
	exigir(Ch.Habilidades[14].Categoria == 2 and Ch.Habilidades[15].Categoria == 2, "014 y 015: Épicas de Cat II")
	local totems = {}
	for id in Ch.Totems do
		table.insert(totems, id)
	end
	table.sort(totems)
	exigir(
		table.concat(totems, ",") == "CHAMAN_001,CHAMAN_004,CHAMAN_009,CHAMAN_013,CHAMAN_017,CHAMAN_021",
		"tótems: " .. table.concat(totems, ",")
	)
	exigir(Ch.Habilidades[28].TiempoCasteo == 6, "Juicio: canaliza 6 s")
	ejecutar(function(x)
		for _, h in Ch.Habilidades do
			exigir(x.especial[h.Especial] ~= nil, h.Id .. " sin manejador " .. h.Especial)
		end
	end)
end)

prueba("chaman servidor: cupo 2, reemplazo atómico del más viejo y gemelos de dos plazas", function()
	ejecutar(function(x)
		local c = x.jugador(1, "Chaman")
		local e = x.enemigo(Vector3.new(5, 0, 0))
		exigir(x.usar("CHAMAN_001", c, nil, Vector3.new(4, 0, 0)), "primer tótem")
		exigir(not x.usar("CHAMAN_004", c, nil, Vector3.new(4, 0, 0)), "ritmo mínimo entre tótems")
		x.avanzar(1)
		exigir(not x.usar("CHAMAN_004", c, nil, Vector3.new(200, 0, 0)), "fuera de alcance")
		exigir(not x.usar("CHAMAN_004", c, nil, Vector3.new(0 / 0, 0, 0)), "NaN")
		x.mundo.pared = true
		exigir(not x.usar("CHAMAN_004", c, nil, Vector3.new(4, 0, 0)), "detrás de una pared")
		exigir(not x.usar("CHAMAN_011", c, nil, Vector3.new(4, 0, 0)), "campo detrás de una pared")
		x.mundo.pared = false
		exigir(x.usar("CHAMAN_004", c, nil, Vector3.new(4, 0, 0)), "segundo")
		exigir(x.Manager.Totems(c.Player) == 2, "dos")
		x.avanzar(1)
		x.usar("CHAMAN_009", c, nil, Vector3.new(4, 0, 0))
		exigir(x.Manager.Totems(c.Player) == 2 and x.mundo.quitadas == 1, "tercero: sale el más viejo")
		x.avanzar(1)
		x.usar("CHAMAN_021", c, nil, Vector3.new(4, 0, 0))
		exigir(x.Manager.Totems(c.Player) == 2 and x.mundo.quitadas == 3, "gemelos: ocupan las dos plazas")
		exigir(c.Player:GetAttribute("TotemsChaman") == 2, "atributo para la interfaz")
		-- Los gemelos pulsan: −60 % de velocidad de ataque a quien está cerca.
		x.pulsar()
		exigir(cuenta(x.mundo, "RalentizarAtaques", e) >= 2, "pulso real de los gemelos")
	end)
end)

prueba("chaman servidor: un tótem destruido deja de pulsar y sale del cupo", function()
	ejecutar(function(x)
		local c = x.jugador(1, "Chaman")
		local e = x.enemigo(Vector3.new(5, 0, 0))
		x.usar("CHAMAN_001", c, nil, Vector3.new(4, 0, 0))
		x.pulsar()
		exigir(cuenta(x.mundo, "Ralentizar", e) == 1, "pulso con el tótem en pie")
		local entidad = x.mundo.entidades[1]
		exigir(entidad and entidad.Humanoid.MaxHealth == 25, "vida propia: 25 % del Chamán")
		-- Lo destruyen (vida 0): el motor dispara Murio.
		entidad.Humanoid.Health = 0
		x.CM.Murio:Fire(entidad, e)
		exigir(x.Manager.Totems(c.Player) == 0, "sale del cupo")
		x.mundo.efectos = {}
		local z = x.mundo.zonas[1]
		z.Parametros.AlPulso({ e }, z)
		exigir(cuenta(x.mundo, "Ralentizar", e) == 0, "sin tótem, sin pulso")
		-- Muere el Chamán: sus tótems se van.
		x.mundo.t += 2
		x.usar("CHAMAN_001", c, nil, Vector3.new(4, 0, 0))
		exigir(x.Manager.Totems(c.Player) == 1, "uno nuevo")
		c.Humanoid.Health = 0
		x.CM.Murio:Fire(c, e)
		exigir(x.Manager.Totems(c.Player) == 0, "al morir no quedan tótems huérfanos")
	end)
end)

prueba("chaman servidor: Avatar 20 s — cupo 4, tótems sin recarga, radios ×2 y recorte al terminar", function()
	ejecutar(function(x)
		local c = x.jugador(1, "Chaman")
		local h = x.hooks()
		local totem = Ch.Habilidades[idx.CHAMAN_001]
		local otra = Ch.Habilidades[idx.CHAMAN_002]
		exigir(not h.SinRecarga(c, totem), "sin Avatar, los tótems tienen recarga")
		x.usar("CHAMAN_025", c)
		exigir(h.SinRecarga(c, totem) and not h.SinRecarga(c, otra), "en Avatar: solo los tótems")
		for i = 1, 4 do
			x.avanzar(1)
			exigir(x.usar("CHAMAN_001", c, nil, Vector3.new(i, 0, 0)), "tótem " .. i)
		end
		exigir(x.Manager.Totems(c.Player) == 4, "cuatro en Avatar")
		x.avanzar(1)
		x.usar("CHAMAN_004", c, nil, Vector3.new(1, 0, 0))
		exigir(x.Manager.Totems(c.Player) == 4, "nunca más de cuatro")
		local ultima = x.mundo.zonas[#x.mundo.zonas]
		exigir(ultima.Parametros.Radio == 24, "radio duplicado: " .. ultima.Parametros.Radio)
		x.avanzar(20)
		exigir(x.Manager.Totems(c.Player) <= 2, "fin: cupo normal (" .. x.Manager.Totems(c.Player) .. ")")
		exigir(not h.SinRecarga(c, totem), "fin: vuelven las recargas")
		exigir(ultima.Hasta == 0 or ultima.Parametros.Radio == 12, "radio restaurado o tótem retirado")
	end)
end)

prueba("chaman servidor: maldiciones en la defensa efectiva por escuela, sin acumular y vencen", function()
	ejecutar(function(x)
		local c = x.jugador(1, "Chaman")
		local c2 = x.jugador(2, "Chaman")
		local e = x.enemigo(Vector3.new(5, 0, 0))
		local h = x.hooks()
		x.usar("CHAMAN_002", c, e)
		exigir(h.DefensaFactor(e, "Fisico") == 0.8 and h.DefensaFactor(e, "Magico") == 1, "Fragilidad: −20 % física")
		x.usar("CHAMAN_002", c, e)
		exigir(h.DefensaFactor(e, "Fisico") == 0.8, "relanzar no acumula")
		x.usar("CHAMAN_012", c2, nil, Vector3.new(5, 0, 0))
		x.pulsar()
		exigir(
			h.DefensaFactor(e, "Fisico") == 0.65 and h.DefensaFactor(e, "Magico") == 0.65,
			"Vórtice: vale el más fuerte"
		)
		x.avanzar(9)
		exigir(h.DefensaFactor(e, "Fisico") == 1, "todo vence")
		local jefe = x.enemigo(Vector3.new(6, 0, 0), { Rango = "RaidBoss" })
		exigir(not x.usar("CHAMAN_028", c, e), "Juicio: solo jefes")
		exigir(x.usar("CHAMAN_028", c, jefe), "Juicio sobre jefe")
		exigir(
			h.DefensaFactor(jefe, "Fisico") == 0
				and h.DefensaFactor(jefe, "Magico") == 0
				and h.NeutralizarDefensa(jefe)
				and h.IgnorarResistenciaElemental(jefe),
			"defensas y resistencias efectivas en cero"
		)
		x.avanzar(12.5)
		exigir(h.DefensaFactor(jefe, "Fisico") == 1 and not h.IgnorarResistenciaElemental(jefe), "12 s y vuelve")
		exigir(not x.usar("CHAMAN_015", c, e), "Inversión: un común no")
		exigir(x.usar("CHAMAN_015", c, jefe) and h.NeutralizarDefensa(jefe), "Inversión en jefe")
		local fase = x.enemigo(Vector3.new(7, 0, 0), { Rango = "RaidBoss" })
		fase.Modelo:SetAttribute("Invulnerable", true)
		exigir(not x.usar("CHAMAN_028", c, fase), "fase protegida: rechazado")
	end)
end)

prueba("chaman servidor: Supresión −15 % daño mágico y regeneración; Debilidad −15 % físico", function()
	ejecutar(function(x)
		local c = x.jugador(1, "Chaman")
		local e = x.enemigo(Vector3.new(5, 0, 0))
		local a = x.jugador(3, "Guerrero", Vector3.new(6, 0, 0))
		local h = x.hooks()
		x.usar("CHAMAN_004", c, nil, Vector3.new(4, 0, 0))
		x.pulsar()
		exigir(h.Infligido(e, a, "Magico") == 0.85 and h.Infligido(e, a, "Fisico") == 1, "mágico −15 %")
		exigir(h.RegenMana(e) == 0.85, "regeneración −15 %")
		x.usar("CHAMAN_006", c, e)
		exigir(h.Infligido(e, a, "Fisico") == 0.85, "físico −15 %")
	end)
end)

prueba("chaman servidor: Legado convierte el daño EVITADO real en escudo, una vez por golpe", function()
	ejecutar(function(x)
		-- UserId negativo, como los jugadores de prueba de Studio.
		local c = x.jugador(-1, "Chaman", nil, "g")
		local a = x.jugador(2, "Guerrero", Vector3.new(3, 0, 0), "g")
		local ajeno = x.jugador(3, "Mago", Vector3.new(4, 0, 0), nil)
		local e = x.enemigo(Vector3.new(5, 0, 0))
		local h = x.hooks()
		local function golpe(id, victima, modificado, ahp)
			local f = h.Infligido(e, victima, "Fisico")
			x.CM.ImpactoResuelto:Fire({
				Id = id,
				Fuente = e,
				Objetivo = victima,
				Escuela = "Fisico",
				Entrante = 100,
				Modificado = modificado or 100 * f,
				Bloqueado = 0,
				Absorbido = 0,
				Redirigido = 0,
				AHp = ahp or 100 * f,
				Parry = false,
				Prevenido = false,
				Inmune = false,
			})
		end
		x.usar("CHAMAN_006", c, e)
		golpe(1, a)
		exigir(a.Escudo == 0, "sin Legado no hay escudo")
		x.usar("CHAMAN_030", c)
		golpe(2, a)
		exigir(a.Escudo == 7, "100 → 85: evitó 15, escudo 7 (×0,5): " .. a.Escudo)
		x.CM.ImpactoResuelto:Fire({
			Id = 2,
			Fuente = e,
			Objetivo = a,
			Escuela = "Fisico",
			Modificado = 85,
			Bloqueado = 0,
			Absorbido = 0,
			AHp = 85,
		})
		exigir(a.Escudo == 7, "el mismo golpe no suma dos veces")
		golpe(3, ajeno)
		exigir(ajeno.Escudo == 0, "fuera de la Party: nada")
		local acreditado = x.Manager.Legado(c)
		exigir(acreditado == 15, "acreditado = daño evitado real: " .. tostring(acreditado))
		-- Otro Chamán con una maldición más fuerte: el crédito es suyo, no del
		-- que tiene el Legado (atribución determinista, sin doble crédito).
		local c2 = x.jugador(4, "Chaman")
		x.mundo.t += 1
		local h6 = Ch.Balance.Habilidad.CHAMAN_006
		local viejo = h6.Factor
		h6.Factor = 0.5
		x.usar("CHAMAN_006", c2, e)
		h6.Factor = viejo
		golpe(4, a)
		exigir(a.Escudo == 7, "la maldición vigente es de otro Chamán: sin escudo")
		x.avanzar(16)
		exigir(select(1, x.Manager.Legado(c)) == 0, "a los 15 s deja de generar")
	end)
end)

prueba("chaman servidor: cura externa bloqueada, críticos de la Party, confusión, marca y cúpula", function()
	ejecutar(function(x)
		local c = x.jugador(1, "Chaman", nil, "g")
		local aliado = x.jugador(2, "Asesino", Vector3.new(2, 0, 0), "g")
		local otro = x.jugador(3, "Asesino", Vector3.new(2, 0, 0), nil)
		local e = x.enemigo(Vector3.new(5, 0, 0))
		local h = x.hooks()
		x.usar("CHAMAN_018", c, nil, Vector3.new(5, 0, 0))
		x.pulsar()
		exigir(h.BloqueaCura(aliado, e) and h.DefensaFactor(e, "Magico") == 0.5, "Vacío: cura externa y −50 %")
		x.usar("CHAMAN_024", c)
		exigir(h.CriticoRecibido(aliado, e) == 1.4 and h.CriticoRecibido(c, e) == 1.4, "+40 % crítico de la Party")
		exigir(h.CriticoRecibido(otro, e) == 1, "otro jugador no")
		-- Confusión en PvP: golpes directos fallan la mitad.
		otro.Player.Rival = c.Player
		x.usar("CHAMAN_005", c, otro)
		exigir(h.Fallo(otro) == 0.5 and h.Fallo(aliado) == 0, "confundido en PvP")
		-- Marca: revela y bloquea el sigilo 10 s.
		otro.Invisible = true
		x.usar("CHAMAN_008", c, nil, Vector3.new(2, 0, 0))
		exigir(not otro.Invisible and h.BloqueaSigilo(otro) ~= nil, "revelado y marcado")
		x.avanzar(10.5)
		exigir(h.BloqueaSigilo(otro) == nil, "la marca vence a los 10 s")
		-- Cúpula: el jugador rival no puede lanzar; un monstruo queda desarmado.
		x.usar("CHAMAN_029", c)
		x.pulsar()
		exigir(h.Restriccion(otro, Ch.Habilidades[1]) ~= nil, "Cúpula: sin habilidades")
		exigir(cuenta(x.mundo, "Desarmar", e) == 1, "monstruo desarmado en la Cúpula")
		x.avanzar(13)
		exigir(h.Restriccion(otro, Ch.Habilidades[1]) == nil, "al terminar, todo vuelve")
	end)
end)

prueba("chaman servidor: Tormenta canaliza solo con tótem y se corta al perderlo", function()
	ejecutar(function(x)
		local c = x.jugador(1, "Chaman")
		local e = x.enemigo(Vector3.new(5, 0, 0))
		local h = x.hooks()
		exigir(not x.usar("CHAMAN_020", c), "sin tótem no hay Tormenta")
		x.usar("CHAMAN_001", c, nil, Vector3.new(4, 0, 0))
		exigir(x.usar("CHAMAN_020", c), "con tótem sí")
		exigir(h.Restriccion(c, Ch.Habilidades[2]) ~= nil, "canalizando: lo demás espera")
		x.avanzar(0.3)
		exigir(cuenta(x.mundo, "Inmovilizar", e) == 1, "pulso de raíz")
		-- Sin tótems (cambio de clase limpia todo): el canal se corta.
		c.Player.Clase = "Guerrero"
		x.avanzar(1.1)
		exigir(h.Restriccion(c, Ch.Habilidades[2]) == nil, "canal cortado")
	end)
end)

prueba("chaman servidor: Congelar ignora la resistencia común pero no la fase protegida", function()
	ejecutar(function(x)
		local c = x.jugador(1, "Chaman")
		local e = x.enemigo(Vector3.new(5, 0, 0), { Rango = "RaidBoss" })
		local fase = x.enemigo(Vector3.new(6, 0, 0))
		fase.Modelo:SetAttribute("Invulnerable", true)
		x.usar("CHAMAN_027", c)
		exigir(#x.mundo.aturdidos == 1 and x.mundo.aturdidos[1].O == e, "solo el que no está en fase")
		exigir(x.mundo.aturdidos[1].D == 8 and x.mundo.aturdidos[1].Ignorar == true, "8 s sin resistencia común")
	end)
end)

prueba("chaman servidor: ninguna de las 30 cura, revive ni da maná", function()
	ejecutar(function(x)
		local c = x.jugador(1, "Chaman")
		local jefe = x.enemigo(Vector3.new(5, 0, 0), { Rango = "RaidBoss" })
		x.usar("CHAMAN_001", c, nil, Vector3.new(4, 0, 0))
		for _, hab in Ch.Habilidades do
			x.mundo.t += 2
			local ok, err = pcall(x.usar, hab.Id, c, jefe, Vector3.new(5, 0, 0))
			exigir(ok, hab.Id .. ": " .. tostring(err))
			local okP, errP = pcall(x.pulsar)
			exigir(okP, hab.Id .. " (pulso): " .. tostring(errP))
		end
		exigir(c.Mana == 50, "el Chamán no se da maná")
	end)
end)
