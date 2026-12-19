--!nocheck
-- El PaladinManager REAL ejecutado con dobles de sus dependencias (orden del
-- 15/12, 19:59). Cada prueba arranca un manejador limpio: registra los
-- manejadores PA_* en un CombatManager de prueba y los usa como lo haría el
-- motor (Puede → cobro de maná/recarga → Hacer), y mide el efecto real a
-- través de los enganches que el Paladín le registra al motor (Recibido,
-- Bloqueo, Absorber, VidaMaxima, Efectos, redirección, prevención letal,
-- ImpactoResuelto). Esto NO es Roblox: el motor de daño, la física, la red y la
-- interfaz son dobles. Lo que se prueba es la lógica de cada manejador.

local PaladinConfig = cargar("ReplicatedStorage/Configs/PaladinConfig")
local Balance = cargar("ReplicatedStorage/Configs/PaladinBalanceConfig")

local RUTA_PM = "ServerScriptService/Systems/Combate/PaladinManager"
local RUTAS_DOBLES = {
	CM = "ServerScriptService/Systems/Combate/CombatManager",
	ZC = "ServerScriptService/Systems/Combate/ZonasCombate",
	DS = "ServerScriptService/Systems/Combate/Desplazamiento",
	RS = "ServerScriptService/Systems/Combate/Resurrecciones",
	DM = "ServerScriptService/Systems/DataManager",
	GM = "ServerScriptService/Systems/GrupoManager",
	BM = "ServerScriptService/Systems/BandoManager",
	NB = "ReplicatedStorage/Modules/NetworkBridge",
}

local function hab(id)
	for _, h in PaladinConfig.Habilidades do
		if h.Id == id then
			return h
		end
	end
	error("no existe " .. id)
end
local function ficha(id)
	return Balance.Fichas[id]
end

local function senal()
	local s = { fns = {} }
	function s:Connect(fn)
		table.insert(self.fns, fn)
		return { Disconnect = function() end }
	end
	function s:Fire(...)
		for _, fn in self.fns do
			fn(...)
		end
	end
	return s
end

local function banco()
	local env = {
		T = 100,
		especiales = {},
		combatientes = {},
		porJugador = {},
		datos = {},
		party = {},
		cobros = {},
		reembolsos = {},
		curas = {},
		avisos = {},
		anuncios = {},
		zonas = {},
		diferidos = {},
		estados = {},
		empujes = {},
		ventanas = {},
		caidas = {},
		revivir = {},
		reservasHechas = 0,
		liberadas = 0,
		moverOk = true,
		lugarSeguro = { Destino = true },
		rivales = false,
	}
	local guardado = {}
	for _, ruta in RUTAS_DOBLES do
		guardado[ruta] = CACHE[ruta]
	end
	guardado[RUTA_PM] = CACHE[RUTA_PM]
	local servicios = { Players = SERVICIOS.Players, Workspace = SERVICIOS.Workspace }
	local dobles = { task = DOBLES.task, Instance = DOBLES.Instance, RaycastParams = DOBLES.RaycastParams }

	-- Globales de Roblox.
	DOBLES.task = {
		delay = function(t, fn)
			table.insert(env.diferidos, { T = env.T + t, fn = fn })
		end,
		spawn = function() end, -- el bucle de poda no corre solo: la prueba no avanza el reloj real
		wait = function() end,
	}
	DOBLES.Instance = {
		new = function(clase)
			local o = { ClassName = clase }
			function o:Destroy()
				self.Destruido = true
				self.Parent = nil
			end
			return o
		end,
	}
	DOBLES.RaycastParams = {
		new = function()
			return {}
		end,
	}
	env.PlayerRemoving = senal()
	SERVICIOS.Players = { PlayerRemoving = env.PlayerRemoving }
	SERVICIOS.Workspace = {
		FindFirstChild = function()
			return nil
		end,
		Raycast = function()
			return nil -- sin paredes
		end,
	}

	local function enParty(a, b)
		return a.Player ~= nil and b.Player ~= nil and env.party[a.Player] and env.party[b.Player] or a == b
	end

	-- CombatManager de prueba.
	local CM = {
		ImpactoResuelto = senal(),
		Murio = senal(),
		JugadorListo = senal(),
	}
	function CM.Ahora()
		return env.T
	end
	function CM.EstaVivo(c)
		return c ~= nil and c.Humanoid.Health > 0 and not c.Muerto
	end
	function CM.MismaInstancia(a, b)
		return a.Instancia == b.Instancia
	end
	function CM.InstanciaDe(c)
		return c.Instancia
	end
	function CM.AliadosEnRadio(c, centro, radio)
		local out = {}
		for _, o in env.combatientes do
			if o ~= c and o.Player and (o.Raiz.Position - centro).Magnitude <= radio then
				table.insert(out, o)
			end
		end
		return out
	end
	function CM.PuedeAtacarA(f, o)
		if o.ZonaSegura then
			return false
		end
		return not enParty(f, o)
	end
	function CM.Reembolsar(c)
		env.reembolsos[c] = (env.reembolsos[c] or 0) + 1
		return true
	end
	function CM.Curar(_c, o, n)
		table.insert(env.curas, { o = o, n = n })
		o.Humanoid.Health = math.min(o.Humanoid.MaxHealth, o.Humanoid.Health + n)
	end
	function CM.PurificarUno(o)
		if (o.Debuffs or 0) > 0 then
			o.Debuffs -= 1
			return true
		end
		return false
	end
	function CM.Purificar(o)
		local n = o.Debuffs or 0
		o.Debuffs = 0
		return n
	end
	function CM.PublicarEfectos() end
	function CM.RecalcularJugador() end
	function CM.InmuneEmpuje(c, d)
		env.empujes[c] = d
	end
	function CM.OtorgarEstado(c, e, d)
		env.estados[c] = { e, d }
	end
	function CM.Anunciar(c, texto)
		table.insert(env.anuncios, { c = c, texto = texto })
	end
	function CM.Inmovil(c)
		return c.Inmovil == true
	end
	function CM.DeJugador(p)
		return env.porJugador[p]
	end
	function CM.RegistrarEspecial(nombre, e)
		env.especiales[nombre] = e
	end
	function CM.RegistrarModificadores(m)
		env.mods = m
	end
	function CM.RegistrarRedireccion(fn)
		env.redirigir = fn
	end
	function CM.RegistrarPrevencionMuerte(fn)
		env.prevenir = fn
	end
	function CM.RegistrarCambioClase(fn)
		env.alCambiarClase = fn
	end

	local DM = { DatosCambiados = senal() }
	function DM.GetData(p)
		return env.datos[p]
	end
	function DM.AddItem(p, id, n)
		local d = env.datos[p]
		env.altas = (env.altas or 0) + n
		table.insert(d.Inventario.Slots, { ItemId = id, Uid = `u{#d.Inventario.Slots + 10}` })
		return true
	end
	function DM.EquiparItem(p, uid)
		local d = env.datos[p]
		for i, it in d.Inventario.Slots do
			if it.Uid == uid then
				d.Equipamiento.ArmaSecundaria = it
				table.remove(d.Inventario.Slots, i)
				return true
			end
		end
		return false
	end
	function DM.MarcarRegaloClase(p, clave)
		local d = env.datos[p]
		d.RegalosClase = d.RegalosClase or {}
		if d.RegalosClase[clave] then
			return false
		end
		d.RegalosClase[clave] = true
		return true
	end

	local GM = {}
	function GM.MiembrosDe(p)
		local out = {}
		if env.party[p] then
			for q in env.party do
				table.insert(out, q)
			end
		end
		return out
	end
	local BM = {
		SonRivales = function()
			return env.rivales
		end,
	}

	local ZC = {}
	function ZC.Crear(params)
		local z = {
			Parametros = { Centro = params.Centro, Radio = params.Radio, Duenio = params.Duenio },
			Hasta = env.T + params.Duracion,
			Params = params,
		}
		table.insert(env.zonas, z)
		return z
	end
	function ZC.AlSuelo(p)
		return p
	end
	local DS = {
		LugarSeguro = function(_c, desde, punto, mirar, opciones)
			env.ultimoLugar = { Desde = desde, Punto = punto, Mirar = mirar, Opciones = opciones }
			return env.lugarSeguro
		end,
		Mover = function()
			return env.moverOk
		end,
	}

	local RS = {}
	function RS.Candidatas(_c, _centro, _radio, _ventana, permitido)
		local out = {}
		for _, ca in env.caidas do
			if permitido(ca.Jugador) and not ca.Fuera then
				table.insert(out, ca)
			end
		end
		return out, if #out == 0 then "No hay nadie caído cerca." else nil
	end
	function RS.Reservar(caida)
		if caida.Reservada then
			return nil
		end
		caida.Reservada = true
		env.reservasHechas += 1
		return `token-{env.reservasHechas}-xxxx`
	end
	function RS.Liberar(caida)
		if caida.Reservada then
			env.liberadas += 1
		end
		caida.Reservada = false
	end
	function RS.Revivir(caida, _token, op)
		local r = env.revivir[caida]
		if r == "noarranca" then
			return false
		end
		caida.Revivida = (caida.Revivida or 0) + 1
		caida.Opciones = op
		if r == "pendiente" then
			return true
		end
		op.AlTerminar(r ~= false)
		return true
	end
	function RS.ExtenderVentana(p, s, d)
		env.ventanas[p] = { s, d }
	end

	local NB = {
		Server = {
			FireClient = function(_nombre, p, texto)
				table.insert(env.avisos, { p = p, texto = texto })
			end,
		},
	}

	CACHE[RUTAS_DOBLES.CM] = CM
	CACHE[RUTAS_DOBLES.ZC] = ZC
	CACHE[RUTAS_DOBLES.DS] = DS
	CACHE[RUTAS_DOBLES.RS] = RS
	CACHE[RUTAS_DOBLES.DM] = DM
	CACHE[RUTAS_DOBLES.GM] = GM
	CACHE[RUTAS_DOBLES.BM] = BM
	CACHE[RUTAS_DOBLES.NB] = NB
	CACHE[RUTA_PM] = nil
	env.CM, env.DM = CM, DM
	env.PM = cargar(RUTA_PM)
	env.PM.Init()

	function env.cerrar()
		for ruta, v in guardado do
			CACHE[ruta] = v
		end
		SERVICIOS.Players, SERVICIOS.Workspace = servicios.Players, servicios.Workspace
		DOBLES.task, DOBLES.Instance, DOBLES.RaycastParams = dobles.task, dobles.Instance, dobles.RaycastParams
	end

	local siguienteId = 0
	function env.jugador(nombre)
		siguienteId += 1
		local p = { Name = nombre, UserId = siguienteId, Parent = SERVICIOS.Players, attrs = {} }
		function p:SetAttribute(k, v)
			self.attrs[k] = v
		end
		function p:GetAttribute(k)
			return self.attrs[k]
		end
		return p
	end
	-- Un combatiente. op: clase, pos, party, instancia, escudo, npc, vida.
	function env.nuevo(nombre, op)
		op = op or {}
		local p = if op.npc then nil else env.jugador(nombre)
		local modelo = { attrs = op.attrs or {}, tam = op.tam or Vector3.new(4, 5.5, 2.4) }
		function modelo:GetAttribute(k)
			return self.attrs[k]
		end
		function modelo:GetExtentsSize()
			return self.tam
		end
		local c = {
			Nombre = nombre,
			Player = p,
			Humanoid = { Health = op.vida or 1000, MaxHealth = op.vidaMax or 1000 },
			Raiz = { Position = op.pos or Vector3.zero },
			Modelo = modelo,
			Stats = { Poder = op.poder or 50 },
			Instancia = op.instancia or "I1",
		}
		table.insert(env.combatientes, c)
		if p then
			env.porJugador[p] = c
			env.datos[p] = {
				Clase = op.clase or "Guerrero",
				Equipamiento = { ArmaSecundaria = if op.escudo then { ItemId = "EscudoRoble", Uid = "e1" } else nil },
				Inventario = { Slots = {} },
			}
			if op.party ~= false then
				env.party[p] = true
			end
		end
		return c
	end
	function env.paladin(op)
		op = op or {}
		op.clase = "Paladin"
		if op.escudo == nil then
			op.escudo = true
		end
		return env.nuevo(op.nombre or "Pala", op)
	end
	function env.fe(c, n)
		-- Fe real: golpes hostiles distintos, respetando el intervalo.
		local enemigo = env.enemigoFe or env.nuevo("Lobo", { npc = true, pos = Vector3.new(500, 0, 0) })
		env.enemigoFe = enemigo
		for _ = 1, n do
			env.idGolpe = (env.idGolpe or 0) + 1
			env.T += 2
			env.CM.ImpactoResuelto:Fire({
				Id = env.idGolpe,
				Objetivo = c,
				Fuente = enemigo,
				AHp = 10,
				Bloqueado = 0,
				Absorbido = 0,
				Parry = false,
			})
		end
		return c.Player.attrs.FeCargas
	end
	-- Usa una habilidad como el motor: Puede → cobro → Hacer.
	function env.usar(c, id, objetivo, apunte)
		local h = hab(id)
		local e = env.especiales[h.Especial]
		assert(e, "sin manejador " .. tostring(h.Especial))
		local motivo = if e.Puede then e.Puede(c, h, objetivo, apunte) else nil
		if motivo then
			return false, motivo
		end
		env.cobros[c] = (env.cobros[c] or 0) + 1
		e.Hacer(c, h, objetivo, apunte)
		return true
	end
	function env.neto(c)
		return (env.cobros[c] or 0) - (env.reembolsos[c] or 0)
	end
	function env.absorber(o, escuela, n)
		return env.mods.Absorber(o, escuela or "Fisico", n)
	end
	function env.recibido(o)
		return env.mods.Recibido(o, "Fisico")
	end
	function env.avanzar(dt)
		env.T += dt
		table.sort(env.diferidos, function(a, b)
			return a.T < b.T
		end)
		while env.diferidos[1] and env.diferidos[1].T <= env.T do
			table.remove(env.diferidos, 1).fn()
		end
	end
	function env.efectos(o)
		local n = {}
		for _, e in env.mods.Efectos(o) do
			n[e.Nombre:match("^%S+ %S+") or e.Nombre] = true
			n[e.Nombre] = true
		end
		return n
	end
	return env
end

-- Cada prueba en un banco nuevo, que se cierra aunque la prueba falle.
local function caso(nombre, fn)
	prueba("paladín servidor: " .. nombre, function()
		local e = banco()
		local ok, err = pcall(fn, e)
		e.cerrar()
		if not ok then
			error(err, 0)
		end
	end)
end

------------------------------------------------------------------------
-- Registro de los 30
------------------------------------------------------------------------

caso("los 29 manejadores PA_* quedan registrados y la 008 usa el motor", function(e)
	for _, h in PaladinConfig.Habilidades do
		local entrada = PaladinConfig.Entradas[h.Id]
		if entrada.Handler == "Motor" then
			exigir(h.Especial == nil and h.Id == "PALADIN_008", "solo la 008 usa el motor")
			exigir(#h.Efectos == 1 and h.Efectos[1].Tipo == "Provocar", "la 008 no provoca")
		else
			local esp = e.especiales[h.Especial]
			exigir(esp and type(esp.Hacer) == "function", `{h.Id}: {h.Especial} sin registrar`)
		end
	end
end)

------------------------------------------------------------------------
-- Cargas de Fe
------------------------------------------------------------------------

caso("Fe: golpes hostiles reales, 0..5, sin repetir golpe, intervalo y ventana", function(e)
	local c = e.paladin()
	local lobo = e.nuevo("Lobo", { npc = true })
	local function golpe(id, op)
		op = op or {}
		e.CM.ImpactoResuelto:Fire({
			Id = id,
			Original = op.Original,
			Objetivo = c,
			Fuente = op.Fuente or lobo,
			AHp = op.AHp or 10,
			Bloqueado = op.Bloqueado or 0,
			Absorbido = op.Absorbido or 0,
			Parry = op.Parry or false,
		})
		return c.Player.attrs.FeCargas or 0
	end
	exigir(golpe(1) == 1, "golpe real")
	e.T += 0.5
	exigir(golpe(2) == 1, "dentro de 0,75 s")
	e.T += 1
	exigir(golpe(1) == 1, "mismo golpe dos veces")
	exigir(golpe(3, { Original = 1 }) == 1, "porción redirigida del mismo golpe")
	exigir(golpe(4, { AHp = 0, Absorbido = 50 }) == 1, "absorbido por escudo dio Fe")
	exigir(golpe(5, { AHp = 0, Bloqueado = 20 }) == 2, "bloqueo real")
	e.T += 1
	exigir(golpe(6, { AHp = 0, Parry = true }) == 3, "parry")
	e.T += 1
	exigir(golpe(7, { Fuente = c }) == 3, "golpe propio")
	exigir(golpe(8) == 4, "cuarta")
	e.T += 1
	exigir(golpe(9) == 4, "más de 4 en 6 s")
	e.T += 6
	exigir(golpe(10) == 5 and (function()
		e.T += 1
		return golpe(11)
	end)() == 5, "tope 5")
end)

caso("Fe: un aliado de la Party no da Fe y un golpe en zona segura tampoco", function(e)
	local c = e.paladin()
	local amigo = e.nuevo("Amigo")
	e.CM.ImpactoResuelto:Fire({
		Id = 1,
		Objetivo = c,
		Fuente = amigo,
		AHp = 50,
		Bloqueado = 0,
		Absorbido = 0,
		Parry = false,
	})
	exigir((c.Player.attrs.FeCargas or 0) == 0, "Fe por fuego amigo")
	c.ZonaSegura = true
	local lobo = e.nuevo("Lobo", { npc = true })
	e.CM.ImpactoResuelto:Fire({
		Id = 2,
		Objetivo = c,
		Fuente = lobo,
		AHp = 50,
		Bloqueado = 0,
		Absorbido = 0,
		Parry = false,
	})
	exigir((c.Player.attrs.FeCargas or 0) == 0, "Fe con un golpe que no podía darse")
end)

caso("Fe: vuelve a 0 al morir, al cambiar de clase y al salir", function(e)
	local c = e.paladin()
	exigir(e.fe(c, 3) == 3, "carga")
	e.CM.Murio:Fire(c)
	exigir(c.Player.attrs.FeCargas == 0, "morir")
	e.fe(c, 2)
	e.alCambiarClase(c.Player)
	exigir(c.Player.attrs.FeCargas == 0, "cambiar de clase")
	e.fe(c, 2)
	e.PlayerRemoving:Fire(c.Player)
	exigir(c.Player.attrs.FeCargas == 0, "salir")
end)

caso("Fe: cobro exacto una vez y amplificación sin duplicar", function(e)
	local c = e.paladin()
	local aliado = e.nuevo("Ana")
	e.fe(c, 5)
	-- 024: Fe 2 obligatoria + hasta 3 de amplificación.
	exigir(e.usar(c, "PALADIN_024", aliado), "Égida Celestial")
	exigir(c.Player.attrs.FeCargas == 0, `quedaron {c.Player.attrs.FeCargas}`)
	local ok, motivo = e.usar(c, "PALADIN_024", aliado)
	exigir(not ok and motivo:find("Fe"), "sin Fe la dejó lanzar")
end)

------------------------------------------------------------------------
-- Categoría I
------------------------------------------------------------------------

caso("001 Guardia Devota: bloqueo físico solo con escudo equipado", function(e)
	local c = e.paladin({ escudo = false })
	local ok, motivo = e.usar(c, "PALADIN_001")
	exigir(not ok and motivo:find("escudo"), "sin escudo")
	e.datos[c.Player].Equipamiento.ArmaSecundaria = { ItemId = "EscudoRoble", Uid = "e1" }
	exigir(e.usar(c, "PALADIN_001"), "con escudo")
	local lobo = e.nuevo("Lobo", { npc = true })
	local total, magico = 0, 0
	for _ = 1, 400 do
		total += e.mods.Bloqueo(c, lobo, "Fisico", 100)
		magico += e.mods.Bloqueo(c, lobo, "Magico", 100)
	end
	local f = ficha("PALADIN_001").Bloqueo
	exigir(magico == 0, "bloqueó magia")
	local media = total / 400
	exigir(media > 0 and media <= 100 * f.Probabilidad * f.Eficiencia * 1.6, `media {media}`)
	-- Desequipar corta el bloqueo en el acto.
	e.datos[c.Player].Equipamiento.ArmaSecundaria = nil
	for _ = 1, 200 do
		exigir(e.mods.Bloqueo(c, lobo, "Fisico", 100) == 0, "bloqueó sin escudo")
	end
	-- Vence a los 6 s.
	e.datos[c.Player].Equipamiento.ArmaSecundaria = { ItemId = "EscudoRoble", Uid = "e1" }
	e.T += ficha("PALADIN_001").Duracion + 0.1
	for _ = 1, 50 do
		exigir(e.mods.Bloqueo(c, lobo, "Fisico", 100) == 0, "bloqueo vencido")
	end
end)

caso("001 Guardia Devota: desequipar entre Puede y Hacer no cobra", function(e)
	local c = e.paladin()
	local h = hab("PALADIN_001")
	local esp = e.especiales[h.Especial]
	exigir(esp.Puede(c, h) == nil, "puede")
	e.datos[c.Player].Equipamiento.ArmaSecundaria = nil
	e.cobros[c] = 1
	esp.Hacer(c, h)
	exigir(e.neto(c) == 0, "cobró sin escudo")
end)

caso("002 Escudo de Fe: absorción real, tope por instancia y amplificación con Fe", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana")
	exigir(e.usar(c, "PALADIN_002", ana), "lanzar")
	local f = ficha("PALADIN_002").Escudo
	local cap = math.min(f.Max, math.floor(f.Base + f.Factor * 50))
	exigir(e.absorber(ana, "Fisico", 10000) == cap, "capacidad")
	exigir(e.absorber(ana, "Fisico", 100) == 0, "se recuperó solo")
	-- Con 2 de Fe: amplificado una vez.
	e.fe(c, 2)
	e.usar(c, "PALADIN_002", ana)
	local amp = e.absorber(ana, "Fisico", 10000)
	exigir(amp > cap and amp <= math.min(f.Max, cap * 2), `amplificado {amp}`)
	exigir(c.Player.attrs.FeCargas == 0, "Fe")
end)

caso("002 Escudo de Fe: rechazos (muerto, otra instancia) sin cobrar", function(e)
	local c = e.paladin()
	local muerto = e.nuevo("Muerto", { vida = 0 })
	local lejos = e.nuevo("Otra", { instancia = "I2" })
	local ok1 = e.usar(c, "PALADIN_002", muerto)
	local ok2 = e.usar(c, "PALADIN_002", lejos)
	exigir(not ok1 and not ok2 and e.neto(c) == 0, "aceptó un objetivo inválido")
end)

caso("003 Interposición Rápida: 100 con el porcentaje de la ficha, sin recursión ni zona segura", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana")
	local lobo = e.nuevo("Lobo", { npc = true })
	exigir(e.usar(c, "PALADIN_003", ana), "lanzar")
	local pct = ficha("PALADIN_003").Redireccion.Porcentaje
	local g, parte = e.redirigir(lobo, ana, 100, "Fisico")
	exigir(g == c and math.abs(parte - 100 * pct) < 1e-6, `reparto {parte}`)
	-- Guardián en zona segura: nada.
	c.ZonaSegura = true
	exigir(e.redirigir(lobo, ana, 100, "Fisico") == nil, "redirigió a un guardián no atacable")
	c.ZonaSegura = false
	-- Fuera de alcance: nada.
	c.Raiz.Position = Vector3.new(1000, 0, 0)
	exigir(e.redirigir(lobo, ana, 100, "Fisico") == nil, "fuera de alcance")
	c.Raiz.Position = Vector3.zero
	-- El atacante no puede ser el guardián.
	exigir(e.redirigir(c, ana, 100, "Fisico") == nil, "el guardián se redirige a sí mismo")
	-- Otra instancia.
	ana.Instancia = "I2"
	exigir(e.redirigir(lobo, ana, 100, "Fisico") == nil, "entre instancias")
end)

caso("004 Bendición de Vitalidad: vida máxima temporal con tope +50 % y vencimiento", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana")
	exigir(e.usar(c, "PALADIN_004", ana), "lanzar")
	exigir(math.abs(e.mods.VidaMaxima(ana) - (1 + ficha("PALADIN_004").VidaMax)) < 1e-6, "valor")
	e.fe(c, 3)
	e.usar(c, "PALADIN_030")
	exigir(e.mods.VidaMaxima(ana) <= 1.5 + 1e-9, "pasó el +50 %")
	e.avanzar(ficha("PALADIN_030").Duracion + 1)
	exigir(e.mods.VidaMaxima(ana) == 1, "no venció")
end)

caso("005 Imposición de Manos Menor: cura por el circuito común, amplificada por Fe", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { vida = 100 })
	exigir(e.usar(c, "PALADIN_005", ana), "lanzar")
	local base = e.curas[1].n
	local f = ficha("PALADIN_005").Cura
	exigir(math.abs(base - (f.Base + f.Factor * 50)) < 1e-6, "cantidad")
	e.fe(c, 2)
	e.usar(c, "PALADIN_005", ana)
	exigir(e.curas[2].n > base, "la Fe no amplificó")
	local ok = e.usar(c, "PALADIN_005", e.nuevo("Muerto", { vida = 0 }))
	exigir(not ok and #e.curas == 2, "curó a un muerto")
end)

caso("006 Postura del Bastión: reducción, la misma no apila, tope global 60 %", function(e)
	local c = e.paladin()
	e.usar(c, "PALADIN_006")
	local r = ficha("PALADIN_006").Reduccion
	exigir(math.abs(e.recibido(c) - (1 - r)) < 1e-6, "valor")
	e.usar(c, "PALADIN_006")
	exigir(math.abs(e.recibido(c) - (1 - r)) < 1e-6, "apiló consigo misma")
	e.fe(c, 5)
	e.usar(c, "PALADIN_017")
	e.usar(c, "PALADIN_025")
	exigir(e.recibido(c) >= 1 - Balance.MaxReduccion - 1e-9, `pasó el tope: {e.recibido(c)}`)
	e.T += 1000
	exigir(e.recibido(c) == 1, "no vence")
end)

caso("007 Purificación Sagrada Menor: quita uno; sin nada que quitar no cobra", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana")
	ana.Debuffs = 2
	exigir(e.usar(c, "PALADIN_007", ana), "lanzar")
	exigir(ana.Debuffs == 1 and e.neto(c) == 1, "quitó o cobró mal")
	ana.Debuffs = 0
	e.usar(c, "PALADIN_007", ana)
	exigir(e.neto(c) == 1, "cobró sin purificar nada")
	exigir(not e.usar(c, "PALADIN_007", e.nuevo("Lejos", { instancia = "I9" })), "otra instancia")
end)

caso("008 Provocación Protectora: provoca sin daño y solo a enemigos", function(e)
	local h = hab("PALADIN_008")
	exigir(h.Objetivo == "Enemigo" and h.MismaInstancia == true, "objetivo")
	for _, ef in h.Efectos do
		exigir(ef.Tipo ~= "Danio" and ef.Tipo ~= "DanioTiempo", "hace daño")
	end
	exigir(h.Efectos[1].Duracion == ficha("PALADIN_008").Provocar, "duración")
	exigir(h.RompeSigilo == nil, "sigilo")
end)

------------------------------------------------------------------------
-- Categoría II
------------------------------------------------------------------------

caso("009 Barrera de los Justos: escudos a la Party en radio; nadie de afuera", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { pos = Vector3.new(10, 0, 0) })
	local lejos = e.nuevo("Lejos", { pos = Vector3.new(200, 0, 0) })
	local ajeno = e.nuevo("Ajeno", { party = false, pos = Vector3.new(5, 0, 0) })
	local otra = e.nuevo("Otra", { instancia = "I2", pos = Vector3.new(5, 0, 0) })
	local ok, motivo = e.usar(c, "PALADIN_009")
	exigir(not ok and motivo:find("Fe"), "sin Fe")
	e.fe(c, 1)
	exigir(e.usar(c, "PALADIN_009"), "lanzar")
	exigir(e.absorber(c, "Fisico", 1) == 1 and e.absorber(ana, "Fisico", 1) == 1, "Paladín y Ana")
	exigir(
		e.absorber(lejos, "Fisico", 1) == 0
			and e.absorber(ajeno, "Fisico", 1) == 0
			and e.absorber(otra, "Fisico", 1) == 0,
		"alcanzó a quien no debía"
	)
	exigir(c.Player.attrs.FeCargas == 0, "Fe")
end)

caso("010 Manto de Gracia: reducción a la Party por su duración", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { pos = Vector3.new(5, 0, 0) })
	e.usar(c, "PALADIN_010")
	local r = ficha("PALADIN_010").Reduccion
	exigir(math.abs(e.recibido(ana) - (1 - r)) < 1e-6 and math.abs(e.recibido(c) - (1 - r)) < 1e-6, "valor")
	e.T += ficha("PALADIN_010").Duracion + 0.1
	exigir(e.recibido(ana) == 1, "no venció")
end)

caso("011 Vínculo del Custodio: redirección con presupuesto que se agota", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana")
	local lobo = e.nuevo("Lobo", { npc = true })
	e.fe(c, 1)
	exigir(e.usar(c, "PALADIN_011", ana), "lanzar")
	local r = ficha("PALADIN_011").Redireccion
	local presupuesto = c.Humanoid.MaxHealth * r.Presupuesto
	local llevado = 0
	for _ = 1, 200 do
		local g, parte = e.redirigir(lobo, ana, 500, "Fisico")
		if not g then
			break
		end
		llevado += parte
	end
	exigir(math.abs(llevado - presupuesto) < 1e-6, `se llevó {llevado} de {presupuesto}`)
end)

caso("012 Consagración Protectora: la zona cura y reduce en cada pulso, y se apaga al dejar la clase", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { pos = Vector3.new(3, 0, 0), vida = 100 })
	exigir(e.usar(c, "PALADIN_012", nil, Vector3.zero), "lanzar")
	local z = e.zonas[1]
	z.Params.AlPulso({}, z)
	exigir(#e.curas >= 2 and e.recibido(ana) < 1, "el pulso no hizo nada")
	e.datos[c.Player].Clase = "Guerrero"
	z.Params.AlPulso({}, z)
	exigir(z.Hasta == 0, "la zona siguió después de cambiar de clase")
end)

caso("013 Resurrección Sagrada: una sola caída, reserva y vida correcta", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { vida = 0 })
	local bea = e.nuevo("Bea", { vida = 0 })
	local ca = { Jugador = ana.Player, Posicion = Vector3.new(3, 0, 0), Instancia = "I1" }
	local cb = { Jugador = bea.Player, Posicion = Vector3.new(6, 0, 0), Instancia = "I1" }
	e.caidas = { ca, cb }
	local ok, motivo = e.usar(c, "PALADIN_013")
	exigir(not ok and motivo:find("Fe"), "sin Fe")
	e.fe(c, 1)
	exigir(e.usar(c, "PALADIN_013", nil, Vector3.new(6, 0, 0)), "lanzar")
	exigir(e.reservasHechas == 1 and cb.Reservada and not ca.Reservada, "reservó más de una o la equivocada")
	exigir(cb.Revivida == 1 and ca.Revivida == nil, "revivió a quien no era")
	local rv = ficha("PALADIN_013").Revive
	exigir(math.abs(cb.Opciones.Vida - rv.Hp) < 1e-6 and cb.Opciones.Recurso == rv.Mp, "vida o recurso")
	exigir(e.neto(c) == 1 and (e.reembolsos[c] or 0) == 0, "reembolsó un éxito")
end)

caso("013 Resurrección Sagrada: fuera de la Party, otra instancia o rival no", function(e)
	local c = e.paladin()
	e.fe(c, 1)
	local ajeno = e.nuevo("Ajeno", { vida = 0, party = false })
	e.caidas = { { Jugador = ajeno.Player, Posicion = Vector3.zero, Instancia = "I1" } }
	local ok = e.usar(c, "PALADIN_013")
	exigir(not ok, "revivió fuera de la Party")
	local ana = e.nuevo("Ana", { vida = 0 })
	local ca = { Jugador = ana.Player, Posicion = Vector3.zero, Instancia = "I2" }
	e.caidas = { ca }
	exigir(e.usar(c, "PALADIN_013"), "reserva")
	exigir(ca.Revivida == nil and e.reembolsos[c] == 1, "revivió entre instancias o no devolvió")
	exigir(c.Player.attrs.FeCargas == 1, "no devolvió la Fe")
end)

caso("014 Juramento de Guardia: un solo golpe peligroso", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana")
	local lobo = e.nuevo("Lobo", { npc = true })
	e.fe(c, 1)
	e.usar(c, "PALADIN_014", ana)
	local r = ficha("PALADIN_014").Redireccion
	local umbral = ana.Humanoid.MaxHealth * r.Umbral
	exigir(e.redirigir(lobo, ana, umbral - 1, "Fisico") == nil, "redirigió un golpe chico")
	local g = e.redirigir(lobo, ana, umbral + 1, "Fisico")
	exigir(g == c, "no tomó el golpe peligroso")
	exigir(e.redirigir(lobo, ana, umbral + 1, "Fisico") == nil, "se usó dos veces")
end)

caso("015 Égida de Luz: escudo real con su escuela", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana")
	e.usar(c, "PALADIN_015", ana)
	local esc = ficha("PALADIN_015").Escudo
	local otra = if esc.Escuela == "Fisico" then "Magico" elseif esc.Escuela == "Magico" then "Fisico" else nil
	if otra then
		exigir(e.absorber(ana, otra, 100) == 0, "absorbió otra escuela")
	end
	exigir(e.absorber(ana, esc.Escuela or "Fisico", 100) > 0, "no absorbe")
end)

caso("016 Expiación Protectora: purifica a toda la Party en radio", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { pos = Vector3.new(5, 0, 0) })
	local ajeno = e.nuevo("Ajeno", { party = false, pos = Vector3.new(5, 0, 0) })
	ana.Debuffs, ajeno.Debuffs, c.Debuffs = 3, 3, 1
	e.usar(c, "PALADIN_016")
	exigir(ana.Debuffs < 3 and c.Debuffs == 0 and ajeno.Debuffs == 3, "purificación")
end)

------------------------------------------------------------------------
-- Categoría III
------------------------------------------------------------------------

caso("017 Bastión Inquebrantable: reducción e inmunidad al empuje", function(e)
	local c = e.paladin()
	e.fe(c, 1)
	e.usar(c, "PALADIN_017")
	exigir(e.recibido(c) < 1 and e.empujes[c] and e.empujes[c] >= ficha("PALADIN_017").Duracion, "efecto")
end)

caso("018 Alas de Custodia: se mueve seguro y escuda; sin camino no cobra", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { pos = Vector3.new(20, 0, 0) })
	e.fe(c, 1)
	exigir(e.usar(c, "PALADIN_018", ana), "lanzar")
	exigir(e.absorber(ana, "Fisico", 1) == 1, "sin escudo")
	-- Llega al lado del aliado sin meterse en su cuerpo, y el aliado no es
	-- obstáculo (regresión de la QA de Studio del 19/12).
	local l = e.ultimoLugar
	local ign = l.Opciones and l.Opciones.Ignorar
	exigir(ign and table.find(ign, ana.Modelo) ~= nil, "el aliado cuenta como obstáculo")
	local sep = (l.Punto - ana.Raiz.Position).Magnitude
	exigir(sep >= (4 + 4) / 2 and sep < 6, `separación {sep}`)
	-- Mover falla: devuelve Fe y maná.
	e.fe(c, 1)
	e.moverOk = false
	e.usar(c, "PALADIN_018", ana)
	exigir(c.Player.attrs.FeCargas == 1 and e.reembolsos[c] == 1, "cobró un desplazamiento fallido")
	-- Sin lugar seguro: ni se lanza.
	e.lugarSeguro = nil
	local ok, motivo = e.usar(c, "PALADIN_018", ana)
	exigir(not ok and motivo:find("camino"), "sin camino")
	-- Demasiado lejos.
	e.lugarSeguro = { Destino = true }
	ana.Raiz.Position = Vector3.new(1000, 0, 0)
	exigir(not e.usar(c, "PALADIN_018", ana), "lejos")
	c.Inmovil = true
	ana.Raiz.Position = Vector3.new(20, 0, 0)
	exigir(not e.usar(c, "PALADIN_018", ana), "inmovilizado")
end)

caso("019 Voto de Sacrificio: vínculo a cada compañero cercano, no a sí mismo", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { pos = Vector3.new(5, 0, 0) })
	local bea = e.nuevo("Bea", { pos = Vector3.new(8, 0, 0) })
	local lobo = e.nuevo("Lobo", { npc = true })
	local ok = e.usar(c, "PALADIN_019")
	exigir(not ok, "sin Fe")
	e.fe(c, 2)
	exigir(e.usar(c, "PALADIN_019"), "lanzar")
	exigir(e.redirigir(lobo, ana, 100, "Fisico") == c and e.redirigir(lobo, bea, 100, "Fisico") == c, "vínculos")
	exigir(e.redirigir(lobo, c, 100, "Fisico") == nil, "se vinculó a sí mismo")
end)

caso("019 Voto de Sacrificio: sin nadie cerca no cobra", function(e)
	local c = e.paladin()
	e.fe(c, 2)
	e.usar(c, "PALADIN_019")
	exigir(e.reembolsos[c] == 1 and c.Player.attrs.FeCargas == 2, "cobró sin destinos")
end)

caso("020 Llama de Redención: cura y purifica a la Party", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { pos = Vector3.new(5, 0, 0), vida = 100 })
	ana.Debuffs = 1
	e.fe(c, 1)
	e.usar(c, "PALADIN_020")
	exigir(ana.Humanoid.Health > 100 and ana.Debuffs == 0, "efecto")
end)

caso("021 Ciudadela de la Fe: escudos y reducción por pulso, renovación sin pasar topes", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { pos = Vector3.new(3, 0, 0) })
	e.fe(c, 1)
	exigir(e.usar(c, "PALADIN_021", nil, Vector3.zero), "lanzar")
	local z = e.zonas[1]
	local esc = ficha("PALADIN_021").Escudo
	local cap = math.min(esc.Max, math.floor(esc.Base + esc.Factor * 50))
	for _ = 1, 10 do
		z.Params.AlPulso({}, z)
	end
	exigir(e.absorber(ana, "Fisico", 100000) == cap, "renovar sumó capacidad")
	exigir(e.recibido(ana) < 1, "sin reducción")
	-- Fuera de la zona: no recibe.
	ana.Raiz.Position = Vector3.new(500, 0, 0)
	z.Params.AlPulso({}, z)
	exigir(e.absorber(ana, "Fisico", 100) == 0, "escudó fuera de la zona")
end)

caso("022 Corazón de Mártir: un uso; no contra daño inevitable", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana")
	local lobo = e.nuevo("Lobo", { npc = true })
	local jefe = e.nuevo("Jefe", { npc = true, attrs = { DanioInevitable = true } })
	e.fe(c, 2)
	exigir(e.usar(c, "PALADIN_022", ana), "lanzar")
	exigir(e.prevenir(ana, jefe, -50) == nil, "previno daño inevitable")
	local vida = e.prevenir(ana, lobo, -50)
	exigir(vida and vida >= 1, "no previno")
	exigir(e.prevenir(ana, lobo, -50) == nil, "previno dos veces")
end)

caso("022 Corazón de Mártir: solo a la Party", function(e)
	local c = e.paladin()
	local ajeno = e.nuevo("Ajeno", { party = false })
	local lobo = e.nuevo("Lobo", { npc = true })
	e.fe(c, 2)
	e.usar(c, "PALADIN_022", ajeno)
	exigir(e.neto(c) == 0 and c.Player.attrs.FeCargas == 2, "cobró por alguien fuera de la Party")
	exigir(e.prevenir(ajeno, lobo, -1) == nil, "protegió a alguien fuera de la Party")
end)

caso("023 Guardia de los Caídos: reducción solo bajo 35 %, ventana +30, sin curar", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { vida = 900 })
	e.fe(c, 1)
	exigir(e.usar(c, "PALADIN_023", ana), "lanzar")
	local g = ficha("PALADIN_023").Guardia
	exigir(g.Umbral == 0.35 and g.VentanaExtra <= 30, "contrato")
	exigir(e.recibido(ana) == 1, "redujo con vida alta")
	ana.Humanoid.Health = 300
	exigir(math.abs(e.recibido(ana) - (1 - g.Reduccion)) < 1e-6, "no redujo bajo 35 %")
	exigir(e.ventanas[ana.Player][1] == g.VentanaExtra, "ventana")
	exigir(#e.curas == 0 and ana.Humanoid.Health == 300, "curó")
	e.T += ficha("PALADIN_023").Duracion + 0.1
	exigir(e.recibido(ana) == 1, "no venció")
end)

caso("024 Égida Celestial: escudo con amplificación de hasta 3 Fe y tope ×2", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { vidaMax = 100000 })
	e.fe(c, 5)
	e.usar(c, "PALADIN_024", ana)
	local esc = ficha("PALADIN_024").Escudo
	local base = math.min(esc.Max, math.floor(esc.Base + esc.Factor * 50))
	local a = e.absorber(ana, esc.Escuela or "Fisico", 1000000)
	exigir(a > base and a <= math.min(esc.Max, base * 2), `capacidad {a}`)
end)

------------------------------------------------------------------------
-- Categoría IV
------------------------------------------------------------------------

caso("025 Avatar: reducción, bloqueo, control y escudos amplificados; se apaga al morir", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { vidaMax = 100000 })
	e.usar(c, "PALADIN_002", ana)
	local sinAvatar = e.absorber(ana, "Fisico", 1000000)
	e.fe(c, 2)
	exigir(e.usar(c, "PALADIN_025"), "lanzar")
	exigir(e.estados[c][1] == "InmuneControl" and e.empujes[c], "control y empuje")
	exigir(e.recibido(c) < 1, "reducción")
	e.usar(c, "PALADIN_002", ana)
	exigir(e.absorber(ana, "Fisico", 1000000) > sinAvatar, "no amplificó")
	exigir(e.efectos(c)["Avatar del Protector"], "sin estado visible")
	e.CM.Murio:Fire(c)
	exigir(e.recibido(c) == 1 and not e.efectos(c)["Avatar del Protector"], "siguió después de morir")
end)

caso("026 Resurrección Masiva: hasta 4, una activación, éxito parcial sin reembolso", function(e)
	local c = e.paladin()
	local caidas = {}
	for i = 1, 6 do
		local o = e.nuevo(`C{i}`, { vida = 0 })
		local ca = { Jugador = o.Player, Posicion = Vector3.new(i, 0, 0), Instancia = "I1" }
		table.insert(caidas, ca)
	end
	e.caidas = caidas
	e.revivir[caidas[1]] = false -- falla después
	e.revivir[caidas[2]] = "noarranca"
	e.fe(c, 2)
	exigir(e.usar(c, "PALADIN_026"), "lanzar")
	exigir(e.reservasHechas == ficha("PALADIN_026").Revive.Max, `reservas {e.reservasHechas}`)
	exigir(e.neto(c) == 1 and (e.reembolsos[c] or 0) == 0, "éxito parcial reembolsado")
	local revividas = 0
	for _, ca in caidas do
		revividas += ca.Revivida or 0
	end
	exigir(revividas == 3, `intentos de revivir {revividas}`)
end)

caso("026 Resurrección Masiva: si no vuelve nadie, se devuelve una sola vez", function(e)
	local c = e.paladin()
	local caidas = {}
	for i = 1, 4 do
		local o = e.nuevo(`C{i}`, { vida = 0 })
		local ca = { Jugador = o.Player, Posicion = Vector3.new(i, 0, 0), Instancia = "I1" }
		table.insert(caidas, ca)
		e.revivir[ca] = "pendiente"
	end
	e.caidas = caidas
	e.fe(c, 5)
	e.usar(c, "PALADIN_026")
	exigir(c.Player.attrs.FeCargas == 0 and (e.reembolsos[c] or 0) == 0, "cobro")
	for _, ca in caidas do
		ca.Opciones.AlTerminar(false)
	end
	exigir(e.reembolsos[c] == 1, `reembolsos {e.reembolsos[c]}`)
	exigir(c.Player.attrs.FeCargas == 5, "Fe devuelta")
	-- Un resultado repetido no devuelve otra vez.
	caidas[1].Opciones.AlTerminar(false)
	exigir(e.reembolsos[c] == 1, "doble reembolso")
end)

caso("026 Resurrección Masiva: un objetivo que sale (desconexión) no anula a los demás", function(e)
	local c = e.paladin()
	local caidas = {}
	for i = 1, 3 do
		local o = e.nuevo(`C{i}`, { vida = 0 })
		table.insert(caidas, { Jugador = o.Player, Posicion = Vector3.new(i, 0, 0), Instancia = "I1" })
	end
	e.caidas = caidas
	e.fe(c, 2)
	local h = hab("PALADIN_026")
	local esp = e.especiales[h.Especial]
	exigir(esp.Puede(c, h) == nil, "puede")
	e.party[caidas[2].Jugador] = nil -- salió (o dejó la Party) durante el casteo
	e.cobros[c] = 1
	esp.Hacer(c, h)
	exigir(caidas[1].Revivida == 1 and caidas[3].Revivida == 1 and caidas[2].Revivida == nil, "parcial")
	exigir(e.neto(c) == 1, "reembolso indebido")
	exigir(not caidas[2].Reservada, "la reserva del que salió quedó tomada")
end)

caso("026 dos Paladines: una reserva por caída", function(e)
	local p1 = e.paladin({ nombre = "P1" })
	local p2 = e.paladin({ nombre = "P2" })
	local o = e.nuevo("C", { vida = 0 })
	e.caidas = { { Jugador = o.Player, Posicion = Vector3.zero, Instancia = "I1" } }
	e.fe(p1, 2)
	e.fe(p2, 2)
	local h = hab("PALADIN_026")
	local esp = e.especiales[h.Especial]
	exigir(esp.Puede(p1, h) == nil, "P1")
	local m = esp.Puede(p2, h)
	exigir(m ~= nil and m:find("Otro"), "P2 reservó la misma caída")
end)

caso("027 Cúpula de Salvación: salva una vez por persona; nunca si el Paladín murió", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { pos = Vector3.new(3, 0, 0) })
	local ajeno = e.nuevo("Ajeno", { pos = Vector3.new(3, 0, 0), party = false })
	local lobo = e.nuevo("Lobo", { npc = true })
	e.fe(c, 3)
	exigir(e.usar(c, "PALADIN_027", nil, Vector3.zero), "lanzar")
	exigir(e.prevenir(ana, lobo, -1), "no salvó")
	exigir(e.prevenir(ana, lobo, -1) == nil, "salvó dos veces")
	exigir(e.prevenir(ajeno, lobo, -1) == nil, "salvó a alguien fuera de la Party")
	local bea = e.nuevo("Bea", { pos = Vector3.new(3, 0, 0) })
	c.Humanoid.Health = 0
	exigir(e.prevenir(bea, lobo, -1) == nil, "salvó con el Paladín muerto")
end)

caso("027 Cúpula de Salvación: respeta MaxObjetivos y vence", function(e)
	local c = e.paladin()
	local lobo = e.nuevo("Lobo", { npc = true })
	e.fe(c, 3)
	e.usar(c, "PALADIN_027", nil, Vector3.zero)
	local max = ficha("PALADIN_027").MaxObjetivos
	local salvados = 0
	for i = 1, max + 3 do
		local o = e.nuevo(`O{i}`, { pos = Vector3.new(1, 0, 0) })
		if e.prevenir(o, lobo, -1) then
			salvados += 1
		end
	end
	exigir(salvados == max, `salvó a {salvados}`)
	local tarde = e.nuevo("Tarde", { pos = Vector3.new(1, 0, 0) })
	e.T += ficha("PALADIN_027").Duracion + 1
	exigir(e.prevenir(tarde, lobo, -1) == nil, "la cúpula no venció")
end)

caso("028 Juramento de Eternidad: redirección grupal con tope por golpe", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { pos = Vector3.new(5, 0, 0) })
	local lobo = e.nuevo("Lobo", { npc = true })
	e.fe(c, 3)
	exigir(e.usar(c, "PALADIN_028"), "lanzar")
	local r = ficha("PALADIN_028").Redireccion
	local g, parte = e.redirigir(lobo, ana, 100000, "Fisico")
	exigir(g == c and parte <= c.Humanoid.MaxHealth * r.MaxPorEvento + 1e-6, `tope por golpe: {parte}`)
end)

caso("029 Milagro de la Última Luz: cura, purifica y escuda a la Party viva", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { pos = Vector3.new(5, 0, 0), vida = 100 })
	local muerta = e.nuevo("Muerta", { pos = Vector3.new(5, 0, 0), vida = 0 })
	ana.Debuffs = 2
	e.fe(c, 2)
	e.usar(c, "PALADIN_029")
	exigir(ana.Humanoid.Health > 100 and ana.Debuffs == 0 and e.absorber(ana, "Fisico", 1) == 1, "efecto")
	exigir(muerta.Humanoid.Health == 0, "revivió a una muerta")
end)

caso("030 Legado: vida, reducción y amplificación de escudos recibidos, sin propagarse", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { pos = Vector3.new(5, 0, 0), vidaMax = 100000 })
	e.usar(c, "PALADIN_002", ana)
	local antes = e.absorber(ana, "Fisico", 1000000)
	e.fe(c, 3)
	exigir(e.usar(c, "PALADIN_030"), "lanzar")
	exigir(e.mods.VidaMaxima(ana) > 1 and e.recibido(ana) < 1, "vida o reducción")
	e.usar(c, "PALADIN_002", ana)
	local con = e.absorber(ana, "Fisico", 1000000)
	exigir(con > antes and con <= antes * 2, `amplificación {con}`)
end)

------------------------------------------------------------------------
-- Combinaciones y topes (025 + 027 + 028 + 030, varios Paladines)
------------------------------------------------------------------------

caso("combinación: Avatar + Legado + Égida + Bastión no pasan los topes", function(e)
	local p1 = e.paladin({ nombre = "P1" })
	local p2 = e.paladin({ nombre = "P2" })
	local ana = e.nuevo("Ana", { vidaMax = 1000 })
	for _, p in { p1, p2 } do
		e.fe(p, 5)
		e.usar(p, "PALADIN_025")
		e.fe(p, 3)
		e.usar(p, "PALADIN_030")
		e.usar(p, "PALADIN_010")
		e.usar(p, "PALADIN_006")
	end
	exigir(e.recibido(ana) >= 1 - Balance.MaxReduccion - 1e-9, "reducción por encima del 60 %")
	exigir(e.mods.VidaMaxima(ana) <= 1.5 + 1e-9, "vida por encima de +50 %")
	-- Escudos: cuatro instancias como mucho y el total no pasa la vida máxima.
	for _ = 1, 3 do
		for _, p in { p1, p2 } do
			e.fe(p, 5)
			e.usar(p, "PALADIN_024", ana)
			e.usar(p, "PALADIN_002", ana)
			e.usar(p, "PALADIN_015", ana)
		end
	end
	exigir(
		e.absorber(ana, "Fisico", 1e9) + e.absorber(ana, "Magico", 1e9) <= ana.Humanoid.MaxHealth + 1e-6,
		"escudos por encima de la vida máxima"
	)
end)

caso("combinación: dos Paladines que se protegen entre sí no hacen redirección circular", function(e)
	local p1 = e.paladin({ nombre = "P1" })
	local p2 = e.paladin({ nombre = "P2" })
	local lobo = e.nuevo("Lobo", { npc = true })
	e.usar(p1, "PALADIN_003", p2)
	e.usar(p2, "PALADIN_003", p1)
	-- El motor solo consulta la redirección para golpes originales; el
	-- reparto nunca devuelve más de lo que entra.
	local g, parte = e.redirigir(lobo, p2, 100, "Fisico")
	exigir(g == p1 and parte < 100, "reparto")
end)

caso("combinación: Corazón de Mártir de dos Paladines salva dos veces como mucho", function(e)
	local p1 = e.paladin({ nombre = "P1" })
	local p2 = e.paladin({ nombre = "P2" })
	local ana = e.nuevo("Ana")
	local lobo = e.nuevo("Lobo", { npc = true })
	for _, p in { p1, p2 } do
		e.fe(p, 2)
		e.usar(p, "PALADIN_022", ana)
		e.fe(p, 2)
		e.usar(p, "PALADIN_022", ana) -- renovar no suma otra
	end
	local salvadas = 0
	for _ = 1, 5 do
		if e.prevenir(ana, lobo, -1) then
			salvadas += 1
		end
	end
	exigir(salvadas == 2, `salvadas {salvadas}`)
end)

------------------------------------------------------------------------
-- Escudo físico y limpieza
------------------------------------------------------------------------

caso("Escudo de Roble: se regala una vez por cuenta, aunque lo venda y vuelva a elegir", function(e)
	local c = e.paladin({ escudo = false })
	local p = c.Player
	e.CM.JugadorListo:Fire(p)
	exigir(e.altas == 1 and e.datos[p].Equipamiento.ArmaSecundaria.ItemId == "EscudoRoble", "no se dio ni equipó")
	-- Lo vende y cambia de clase dos veces.
	e.datos[p].Equipamiento.ArmaSecundaria = nil
	for _ = 1, 20 do
		e.datos[p].Clase = "Guerrero"
		e.DM.DatosCambiados:Fire(p, "Clase")
		e.datos[p].Clase = "Paladin"
		e.DM.DatosCambiados:Fire(p, "Clase")
		e.CM.JugadorListo:Fire(p)
	end
	exigir(e.altas == 1, `regaló {e.altas} escudos`)
end)

caso("Escudo de Roble: quien ya tenía un escudo queda marcado sin recibir otro", function(e)
	local c = e.paladin({ escudo = true })
	e.CM.JugadorListo:Fire(c.Player)
	exigir((e.altas or 0) == 0 and e.datos[c.Player].RegalosClase.EscudoRoble, "regalo")
end)

caso("limpieza: cambiar de clase termina zonas, cúpulas, vínculos y lo propio", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { pos = Vector3.new(3, 0, 0) })
	local lobo = e.nuevo("Lobo", { npc = true })
	e.fe(c, 5)
	e.usar(c, "PALADIN_012", nil, Vector3.zero)
	e.fe(c, 5)
	e.usar(c, "PALADIN_027", nil, Vector3.zero)
	e.usar(c, "PALADIN_003", ana)
	e.fe(c, 5)
	e.usar(c, "PALADIN_025")
	e.alCambiarClase(c.Player)
	for _, z in e.zonas do
		exigir(z.Hasta == 0 or z.Hasta <= e.T, "zona viva")
	end
	exigir(e.redirigir(lobo, ana, 100, "Fisico") == nil, "vínculo vivo")
	exigir(e.prevenir(ana, lobo, -1) == nil, "cúpula viva")
	exigir(not e.efectos(c)["Avatar del Protector"], "avatar vivo")
end)

caso("limpieza: morir rompe los vínculos del guardián y del protegido", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana")
	local lobo = e.nuevo("Lobo", { npc = true })
	e.usar(c, "PALADIN_003", ana)
	e.CM.Murio:Fire(ana)
	ana.Humanoid.Health = 1000
	exigir(e.redirigir(lobo, ana, 100, "Fisico") == nil, "vínculo del protegido muerto")
end)

------------------------------------------------------------------------
-- Estrés (simulado)
------------------------------------------------------------------------

caso("estrés: 50 lanzamientos seguidos no acumulan escudos, vínculos ni reducciones", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { vidaMax = 1000 })
	local lobo = e.nuevo("Lobo", { npc = true })
	for i = 1, 50 do
		e.T += 3
		e.usar(c, "PALADIN_002", ana)
		e.usar(c, "PALADIN_003", ana)
		e.usar(c, "PALADIN_006")
		e.usar(c, "PALADIN_004", ana)
		exigir(e.mods.VidaMaxima(ana) <= 1.5, `vida {i}`)
	end
	exigir(e.absorber(ana, "Fisico", 1e9) <= ana.Humanoid.MaxHealth, "escudos")
	-- Un solo vínculo (el último) actúa: no hay 50 llevándose porciones.
	local _, parte = e.redirigir(lobo, ana, 100, "Fisico")
	exigir(parte <= 100 * ficha("PALADIN_003").Redireccion.Porcentaje + 1e-6, "vínculos acumulados")
	exigir(math.abs(e.recibido(c) - (1 - ficha("PALADIN_006").Reduccion)) < 1e-6, "reducción acumulada")
end)

caso("estrés: 20 ciclos de entrar/salir y cambiar de clase no dejan nada vivo", function(e)
	local lobo = e.nuevo("Lobo", { npc = true })
	local ana = e.nuevo("Ana")
	for i = 1, 20 do
		local c = e.paladin({ nombre = `P{i}` })
		e.fe(c, 5)
		e.usar(c, "PALADIN_003", ana)
		e.usar(c, "PALADIN_012", nil, Vector3.zero)
		e.fe(c, 5)
		e.usar(c, "PALADIN_027", nil, Vector3.zero)
		if i % 2 == 0 then
			e.alCambiarClase(c.Player)
		end
		e.PlayerRemoving:Fire(c.Player)
		e.porJugador[c.Player] = nil
		c.Humanoid.Health = 0
	end
	exigir(e.redirigir(lobo, ana, 100, "Fisico") == nil, "vínculos de jugadores que se fueron")
	exigir(e.prevenir(ana, lobo, -1) == nil, "cúpulas de jugadores que se fueron")
	for _, z in e.zonas do
		exigir(z.Hasta == 0 or z.Hasta <= e.T, "zonas de jugadores que se fueron")
	end
end)

caso("limpieza: cambiar de clase corta una zona y una cúpula todavía activas", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana", { pos = Vector3.new(3, 0, 0) })
	local lobo = e.nuevo("Lobo", { npc = true })
	e.fe(c, 3)
	e.usar(c, "PALADIN_012", nil, Vector3.zero)
	e.usar(c, "PALADIN_027", nil, Vector3.zero)
	for _, z in e.zonas do
		exigir(z.Hasta > e.T, "la zona ya venció: la prueba no mide nada")
	end
	e.alCambiarClase(c.Player)
	for _, z in e.zonas do
		exigir(z.Hasta == 0, "zona activa después de cambiar de clase")
	end
	exigir(e.prevenir(ana, lobo, -1) == nil, "cúpula activa después de cambiar de clase")
end)

caso("Fe: con Fe sobrante el escudo cobra solo su amplificación, una vez", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana")
	e.fe(c, 5)
	e.usar(c, "PALADIN_002", ana) -- Fe 0 obligatoria + hasta 2 de amplificación
	exigir(c.Player.attrs.FeCargas == 5 - ficha("PALADIN_002").FeAmp, `quedaron {c.Player.attrs.FeCargas}`)
end)

caso("vida máxima: el tope +50 % se respeta aunque el balance sume más", function(e)
	local f4, f30 = ficha("PALADIN_004"), ficha("PALADIN_030")
	local v4, v30 = f4.VidaMax, f30.VidaMax
	f4.VidaMax, f30.VidaMax = 0.4, 0.4 -- solo para esta prueba
	local ok, err = pcall(function()
		local c = e.paladin()
		local ana = e.nuevo("Ana", { pos = Vector3.new(3, 0, 0) })
		e.usar(c, "PALADIN_004", ana)
		e.fe(c, 3)
		e.usar(c, "PALADIN_030")
		exigir(math.abs(e.mods.VidaMaxima(ana) - 1.5) < 1e-9, `vida ×{e.mods.VidaMaxima(ana)}`)
	end)
	f4.VidaMax, f30.VidaMax = v4, v30
	if not ok then
		error(err, 0)
	end
end)

caso("limpieza: un guardián que sale del servidor (vivo) deja de redirigir", function(e)
	local c = e.paladin()
	local ana = e.nuevo("Ana")
	local lobo = e.nuevo("Lobo", { npc = true })
	e.usar(c, "PALADIN_003", ana)
	e.PlayerRemoving:Fire(c.Player)
	exigir(e.redirigir(lobo, ana, 100, "Fisico") == nil, "el vínculo de quien se fue sigue activo")
end)
