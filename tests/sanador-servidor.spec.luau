--!nocheck
-- Ejecuta HealerManager real con reloj y dependencias controlados.
local H = cargar("ReplicatedStorage/Configs/HealerConfig")
local ruta = "ServerScriptService/Systems/Combate/HealerManager"
local combate = "ServerScriptService/Systems/Combate/"
local sistemas = "ServerScriptService/Systems/"
local function senal()
	local observadores = {}
	return {
		Connect = function(_, fn)
			table.insert(observadores, fn)
		end,
		Fire = function(_, ...)
			for _, fn in observadores do
				fn(...)
			end
		end,
	}
end

local function ejecutar(casos)
	local mundo = { t = 100, heartbeat = senal(), curas = {}, zonas = {}, efectos = {}, cobros = {}, devueltos = 0 }
	local players = {}
	local originales = {}
	local vieja = CACHE[ruta]
	local viejoPlayers, viejoRun = SERVICIOS.Players, SERVICIOS.RunService
	SERVICIOS.Players, SERVICIOS.RunService = players, { Heartbeat = mundo.heartbeat }
	local function doble(nombre, valor)
		originales[nombre] = { existente = CACHE[nombre] }
		CACHE[nombre] = valor
	end
	local function jugador(id, clase, hp, mp, party)
		local p = { UserId = id, Parent = players, Character = {}, Clase = clase, Grupo = party, Gen = 0 }
		local c = {
			Player = p,
			Modelo = p.Character,
			Nombre = tostring(id),
			Humanoid = { Health = hp, MaxHealth = 100 },
			Mana = mp,
			Stats = { ManaMax = 100 },
			Raiz = { Position = Vector3.new(id, 0, 0) },
			Bando = "Jugadores",
			Instancia = "A",
		}
		p.Co = c
		table.insert(players, p)
		return c
	end
	local especial, revalidar = {}, {}
	local hooks
	local letal
	local function vivo(c)
		return c.Humanoid.Health > 0
	end
	local function esMana(c)
		return c.Player.Clase ~= "Chatarrero"
	end
	local CM = {
		Ahora = function()
			return mundo.t
		end,
		DeJugador = function(p)
			return p.Co
		end,
		GeneracionClase = function(p)
			return p.Gen
		end,
		InstanciaDe = function(c)
			return c.Instancia
		end,
		EstaVivo = vivo,
		PuedeAsistir = function(c, o)
			return vivo(c) and vivo(o) and c.Instancia == o.Instancia
		end,
		LineaDeVision = function()
			return mundo.pared ~= true
		end,
		AlcanceDe = function(_, h)
			return h.Rango
		end,
		PoderEfectivo = function()
			return 10
		end,
		ProbabilidadCritico = function()
			return 0
		end,
		RegistrarEspecial = function(n, e, v)
			especial[n], revalidar[n] = e, v
		end,
		RegistrarPrevencionMuerte = function(f)
			letal = f
		end,
		RegistrarModificadores = function(h)
			hooks = h
		end,
		RegistrarCambioClase = function() end,
		Murio = senal(),
		PublicarEfectos = function() end,
		Anunciar = function() end,
		EmitirVisual = function() end,
		UltimoCobro = function(c)
			return mundo.cobros[c]
		end,
		Reembolsar = function(c, h, sec)
			if mundo.cobros[c] == sec then
				mundo.cobros[c] = nil
				mundo.devueltos += 1
				c.Mana += h.CostoMana
				return true
			end
			return false
		end,
		PrevencionReciente = function(c)
			return (c.ProtegidoHasta or 0) > mundo.t
		end,
		PausarPrevencion = function(c, d)
			c.ProtegidoHasta = mundo.t + d
		end,
		UsaMana = esMana,
	}
	function CM.Curar(c, o, pedido, _critico, tope)
		local real = if vivo(o) then math.min(math.floor(pedido), tope or math.huge, 100 - o.Humanoid.Health) else 0
		if real > 0 then
			o.Humanoid.Health += real
			table.insert(mundo.curas, { C = c, O = o, Vida = real })
		end
		return real
	end
	function CM.RestaurarMana(o, pedido)
		if not esMana(o) then
			return 0
		end
		local real = math.min(pedido, 100 - o.Mana)
		o.Mana += real
		return real
	end
	function CM.ManaTransferible(c, o, max, hab)
		if c == o or not esMana(o) then
			return 0
		end
		return math.max(0, math.min(max, c.Mana - (hab and hab.CostoMana or 0), 100 - o.Mana))
	end
	function CM.TransferirMana(c, o, max)
		local real = CM.ManaTransferible(c, o, max)
		c.Mana -= real
		o.Mana += real
		return real
	end
	function CM.DisiparSelectivo(o, n, max, consulta)
		local cantidad = 0
		for _, d in o.Debuffs or {} do
			if d.Disipable and not d.Quitado and d.Nivel <= n and cantidad < max then
				cantidad += 1
				if not consulta then
					d.Quitado = true
				end
			end
		end
		return cantidad
	end
	function CM.DarEscudo(o, puntos)
		o.Escudo = puntos
	end
	doble(combate .. "CombatManager", CM)
	doble(sistemas .. "DataManager", {
		GetData = function(p)
			return p
		end,
	})
	doble(sistemas .. "GrupoManager", {
		MismoGrupo = function(a, b)
			return a.Grupo == b.Grupo and a.Grupo ~= nil
		end,
		MiembrosDe = function(p)
			local miembros = {}
			for _, o in players do
				if o == p or o.Grupo ~= nil and o.Grupo == p.Grupo then
					table.insert(miembros, o)
				end
			end
			return miembros
		end,
	})
	doble(sistemas .. "BandoManager", {
		SonRivales = function(a, b)
			return a.Rival == b
		end,
		De = function(p)
			return p.Faccion or "Neutral"
		end,
		EnZonaPvP = function(p)
			return p.PvP == true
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
	local caidas, confirmar = {}, {}
	doble(combate .. "Resurrecciones", {
		Candidatas = function(_, _, _, _, permitido)
			local salida = {}
			for _, x in caidas do
				if permitido(x.Jugador) then
					table.insert(salida, x)
				end
			end
			return salida
		end,
		Reservar = function(x, _, ttl)
			if x.Token then
				return nil
			end
			x.Token, x.ReservaHasta = "reserva", mundo.t + ttl
			return x.Token
		end,
		Liberar = function(x, t)
			if x.Token == t then
				x.Token = nil
			end
		end,
		Revivir = function(x, t, opciones)
			if t ~= x.Token then
				return false
			end
			confirmar[x.Jugador] = opciones.AlTerminar
			return true
		end,
	})
	local function crearCaida(o)
		o.Humanoid.Health = 0
		local x = { Jugador = o.Player, Instancia = o.Instancia, Posicion = o.Raiz.Position }
		table.insert(caidas, x)
		return x
	end
	CACHE[ruta] = nil
	cargar(ruta).Init()
	local seq = 0
	local function usar(i, c, o, punto, caido, antesDeTerminar)
		local h = H.Habilidades[i]
		local e = especial[h.Especial]
		local motivo = e.Puede and e.Puede(c, h, o, punto, caido)
		if motivo then
			return false, motivo
		end
		if h.TiempoCasteo > 0 then
			if antesDeTerminar then
				antesDeTerminar()
			end
			local validar = revalidar[h.Especial] or e.Puede
			motivo = validar and validar(c, h, o, punto, caido)
			if motivo then
				return false, motivo
			end
		end
		seq += 1
		mundo.cobros[c] = seq
		c.Mana -= h.CostoMana
		e.Hacer(c, h, o, punto, caido)
		return true
	end
	local ok, err = pcall(casos, mundo, jugador, usar, hooks, letal, crearCaida, confirmar, especial)
	for nombre, valor in originales do
		CACHE[nombre] = valor.existente
	end
	CACHE[ruta] = vieja
	SERVICIOS.Players, SERVICIOS.RunService = viejoPlayers, viejoRun
	if not ok then
		error(err)
	end
end

prueba("sanador servidor: registra 29 técnicas especiales y valida objetivos al completar", function()
	ejecutar(function(m, jugador, usar, _, _, _, _, especiales)
		for i = 2, 30 do
			exigir(especiales[H.Habilidades[i].Especial] ~= nil, H.Habilidades[i].Id)
		end
		local c = jugador(1, "Healer", 100, 100, "grupo")
		local a = jugador(2, "Druida", 20, 70, "grupo")
		local fuera = jugador(3, "Druida", 20, 70, "otro")
		exigir(not usar(2, c, fuera) and c.Mana == 100, "solo Party")
		exigir(not usar(2, c, a, nil, nil, function()
			a.Instancia = "B"
		end), "revalida instancia al completar")
		a.Instancia = "A"
		exigir(usar(2, c, a) and a.Humanoid.Health == 59 and #m.curas == 1, "cura aplicada una vez")
		exigir(fuera.Humanoid.Health == 20, "otro grupo")
	end)
end)

prueba("sanador servidor: Renovar refresca por fuente y expira con la generación", function()
	ejecutar(function(m, jugador, usar)
		local c = jugador(1, "Healer", 100, 100, "grupo")
		local a = jugador(2, "Druida", 20, 70, "grupo")
		exigir(usar(3, c, a) and #m.curas == 0, "sin pulso al lanzar")
		m.t = 102
		m.heartbeat:Fire()
		exigir(#m.curas == 1 and a.Humanoid.Health == 30, "pulso a los 2 s")
		m.t = 103
		usar(3, c, a)
		m.t = 104
		m.heartbeat:Fire()
		exigir(#m.curas == 1, "renovar reemplaza el intento anterior")
		m.t = 105
		m.heartbeat:Fire()
		exigir(#m.curas == 2, "pulso del nuevo lanzamiento")
		c.Player.Gen += 1
		m.t = 107
		m.heartbeat:Fire()
		exigir(#m.curas == 2, "sin pulsos de una generación anterior")
	end)
end)

prueba("sanador servidor: maná conservado en transferencia y stamina excluida", function()
	ejecutar(function(_, jugador, usar)
		local c = jugador(1, "Healer", 100, 100, "grupo")
		local a = jugador(2, "Druida", 50, 90, "grupo")
		local g = jugador(3, "Chatarrero", 20, 50, "grupo")
		exigir(not usar(13, c, c) and not usar(8, c, g), "destinos incompatibles")
		exigir(usar(13, c, a) and c.Mana == 80 and a.Mana == 100, "solo cede el espacio disponible")
		exigir(not usar(13, c, a) and c.Mana == 80, "maná lleno no cobra")
	end)
end)

prueba("sanador servidor: santuario, limpieza selectiva y prevención de un uso", function()
	ejecutar(function(m, jugador, usar, hooks, letal)
		local c = jugador(1, "Healer", 100, 100, "grupo")
		local a = jugador(2, "Druida", 20, 70, "grupo")
		a.Debuffs =
			{ { Nivel = 3, Disipable = true }, { Nivel = 1, Disipable = false }, { Nivel = 1, Disipable = true } }
		exigir(usar(5, c, a) and a.Debuffs[3].Quitado and not a.Debuffs[2].Quitado, "disipación menor")
		exigir(usar(21, c) and hooks.DuracionDebuff(a, 2) == 0.7, "protección en el área")
		local z = m.zonas[1]
		z.Parametros.AlPulso({}, z)
		exigir(a.Humanoid.Health > 20, "curación en zona")
		a.Raiz.Position = Vector3.new(80, 0, 0)
		exigir(hooks.DuracionDebuff(a, 2) == 1, "la resistencia desaparece al salir")
		a.Raiz.Position = Vector3.new(2, 0, 0)
		c.Mana = 100
		exigir(usar(22, c, a) and letal(a, nil, 100) == 18, "se previene antes de llegar a cero")
		exigir(letal(a, nil, 100) == nil, "una sola vez")
		c.Mana = 100
		usar(29, c)
		exigir(letal(a, nil, 100) == nil and letal(c, nil, 100) == 20, "prohibición de encadenamiento por jugador")
	end)
end)

prueba("sanador servidor: reservas concurrentes y fallo parcial sin doble compensación", function()
	ejecutar(function(m, jugador, usar, _, _, nuevaCaida, completar, especiales)
		local c = jugador(1, "Healer", 100, 100, "grupo")
		local d = jugador(2, "Druida", 20, 70, "grupo")
		local p = jugador(3, "Paladin", 20, 70, "grupo")
		local otro = jugador(4, "Healer", 100, 100, "grupo")
		local x = nuevaCaida(d)
		nuevaCaida(p)
		x.Token = "otro-reanimador"
		exigir(not usar(14, c, nil, nil, d.Player), "respeta una reserva previa")
		x.Token = nil
		exigir(usar(26, c), "reserva masiva")
		exigir(especiales.HE_Resucitar.Puede(otro, H.Habilidades[14], nil, nil, d.Player) ~= nil, "segundo Sanador")
		completar[d.Player](false)
		completar[p.Player](true)
		completar[d.Player](false)
		exigir(m.devueltos == 0 and c.Mana == 15, "éxito parcial conserva el costo")
		x.Token = nil
		exigir(usar(14, otro, nil, nil, d.Player), "otro intento")
		completar[d.Player](false)
		completar[d.Player](false)
		exigir(m.devueltos == 1 and otro.Mana == 100, "un solo reembolso sin éxitos")
	end)
end)

prueba("sanador servidor: Chispa, Fuente y Manantial tienen topes y respetan el tipo de recurso", function()
	ejecutar(function(m, jugador, usar)
		local c = jugador(1, "Healer", 100, 40, "grupo")
		local a = jugador(2, "Druida", 70, 10, "grupo")
		local b = jugador(3, "Chatarrero", 40, 0, "grupo")
		exigir(usar(8, c, c) and c.Mana == 37, "Chispa no gana maná propio")
		c.Mana = 100
		exigir(usar(10, c), "Fuente colocada")
		local z = m.zonas[1]
		for _ = 1, 10 do
			z.Parametros.AlPulso({}, z)
		end
		exigir(a.Mana == 52 and b.Mana == 0, "seis pulsos de siete, stamina excluida")
		c.Mana = 100
		exigir(usar(18, c) and a.Mana == 78 and b.Mana == 0, "Manantial restaura solo maná")
	end)
end)

prueba("sanador servidor: prioridad de Onda y Oleada, Alivio y Restauración Plena", function()
	ejecutar(function(m, jugador, usar)
		local c = jugador(1, "Healer", 100, 100, "grupo")
		local alto = jugador(2, "Druida", 80, 70, "grupo")
		local bajo = jugador(3, "Druida", 10, 70, "grupo")
		local muerto = jugador(4, "Druida", 0, 70, "grupo")
		exigir(usar(9, c) and m.curas[1].O == bajo, "Onda prioriza porcentaje faltante")
		c.Mana = 100
		exigir(usar(6, c, bajo) and bajo.Humanoid.Health > 70, "Alivio es directo")
		c.Mana = 100
		exigir(
			usar(17, c) and alto.Humanoid.Health == 100 and bajo.Humanoid.Health == 100,
			"Oleada cura a la Party viva"
		)
		bajo.Humanoid.Health = 12
		c.Mana = 100
		exigir(usar(27, c) and bajo.Humanoid.Health == 100 and muerto.Humanoid.Health == 0, "Plena no revive")
	end)
end)

prueba("sanador servidor: HoTs simultáneos de dos fuentes con técnicas independientes", function()
	ejecutar(function(m, jugador, usar)
		local c = jugador(1, "Healer", 100, 100, "grupo")
		local d = jugador(2, "Healer", 100, 100, "grupo")
		local a = jugador(3, "Druida", 1, 70, "grupo")
		usar(3, c, a)
		usar(7, c, a)
		usar(12, d, a)
		m.t = 101
		m.heartbeat:Fire()
		exigir(#m.curas == 1 and m.curas[1].Vida == 6, "Rezo pulsa antes")
		m.t = 102
		m.heartbeat:Fire()
		exigir(#m.curas == 4 and a.Humanoid.Health == 42, "se combinan las técnicas y cada una emite su cura")
	end)
end)

prueba("sanador servidor: Purificación de Grupo, Superior y Paraíso respetan metadata", function()
	ejecutar(function(m, jugador, usar)
		local c = jugador(1, "Healer", 100, 100, "grupo")
		local a = jugador(2, "Druida", 20, 40, "grupo")
		a.Debuffs = {
			{ Nivel = 3, Disipable = true },
			{ Nivel = 2, Disipable = true },
			{ Nivel = 1, Disipable = true },
			{ Nivel = 1, Disipable = false },
		}
		usar(11, c)
		exigir(a.Debuffs[2].Quitado and a.Debuffs[3].Quitado and not a.Debuffs[1].Quitado, "grupo hasta nivel dos")
		c.Mana = 100
		usar(19, c, a)
		exigir(a.Debuffs[1].Quitado and not a.Debuffs[4].Quitado, "superior sin limpiar lo protegido")
		a.Debuffs[2].Quitado = false
		c.Mana = 100
		usar(28, c)
		local z = m.zonas[1]
		z.Parametros.AlPulso({}, z)
		exigir(a.Humanoid.Health > 20 and a.Mana > 40 and a.Debuffs[2].Quitado, "Paraíso cura, restaura y disipa")
	end)
end)

prueba("sanador servidor: Vínculo no propaga sus propias curas y Oración revalida el umbral", function()
	ejecutar(function(m, jugador, usar)
		local c = jugador(1, "Healer", 100, 100, "grupo")
		local a = jugador(2, "Druida", 20, 70, "grupo")
		local b = jugador(3, "Druida", 20, 70, "grupo")
		usar(20, c)
		usar(2, c, a)
		exigir(
			#m.curas == 2 and m.curas[1].O == a and m.curas[2].O == b and m.curas[2].Vida == 9,
			"una sola cura derivada"
		)
		c.Mana = 100
		exigir(not usar(23, c, b, nil, nil, function()
			b.Humanoid.Health = 40
		end) and c.Mana == 100, "cambio de PV antes de completar")
	end)
end)

prueba("sanador servidor: Aurora, Avatar y Legado expiran y aplican topes por efecto", function()
	ejecutar(function(m, jugador, usar, mod)
		local c = jugador(1, "Healer", 100, 100, "grupo")
		local a = jugador(2, "Druida", 20, 70, "grupo")
		exigir(usar(24, c) and mod.RegenMana(a) == 1.25 and mod.CuraRecibida(a) == 1.15, "Aurora")
		c.Mana = 100
		exigir(usar(25, c) and mod.Casteo(c) == 1.2 and mod.ResisteInterrupcion(c) == 0.25, "Avatar")
		c.Mana = 100
		exigir(
			usar(30, c) and a.Escudo == 20 and mod.Recibido(a) == 0.86 and mod.CuraRecibida(a) == 1.18,
			"Legado limita escudo y usa la mayor mejora"
		)
		m.t = 123
		m.heartbeat:Fire()
		exigir(mod.RegenMana(a) == 1 and mod.Recibido(a) == 1 and mod.Casteo(c) == 1, "vencimiento")
	end)
end)
