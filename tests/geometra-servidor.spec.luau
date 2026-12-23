--!nocheck
-- El GeometraManager REAL con dobles de sus dependencias (orden del 20/12,
-- 14:05). Cada prueba arranca un manejador limpio, registra los GE_* en un
-- CombatManager de prueba y los usa como lo haría el motor (Puede → cobro →
-- Hacer). Esto NO es Roblox: la física, el suelo, la red y la interfaz son
-- dobles. Lo que se prueba es la lógica de cada manejador, la seguridad de la
-- construcción rápida y la resurrección.

local GeometraConfig = cargar("ReplicatedStorage/Configs/GeometraConfig")
local Balance = cargar("ReplicatedStorage/Configs/GeometraBalanceConfig")
local Reglas = cargar("ReplicatedStorage/Modules/ReglasGeometria")
local Plano = cargar("ServerScriptService/Systems/Combate/PlanoGeometra")

local RUTA_GM = "ServerScriptService/Systems/Combate/GeometraManager"
local RUTAS_DOBLES = {
	CM = "ServerScriptService/Systems/Combate/CombatManager",
	DS = "ServerScriptService/Systems/Combate/Desplazamiento",
	RS = "ServerScriptService/Systems/Combate/Resurrecciones",
	PM = "ServerScriptService/Systems/Combate/ProyectilesManager",
	AC = "ServerScriptService/Systems/Combate/AccionesClase",
	DM = "ServerScriptService/Systems/DataManager",
	GM = "ServerScriptService/Systems/GrupoManager",
	BM = "ServerScriptService/Systems/BandoManager",
	CE = "ServerScriptService/Systems/Mecanismos/CerradurasManager",
	NB = "ReplicatedStorage/Modules/NetworkBridge",
}

local function v(x, z, y)
	return Vector3.new(x, y or 0, z)
end

local function hab(id)
	return GeometraConfig.Habilidades[GeometraConfig.Indice(id)]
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

-- Un objeto de Roblox mínimo: propiedades libres, atributos, IsA, Destroy.
local function objeto(clase, props)
	local o = { ClassName = clase, attrs = {} }
	for k, x in props or {} do
		o[k] = x
	end
	function o:SetAttribute(k, x)
		self.attrs[k] = x
	end
	function o:GetAttribute(k)
		return self.attrs[k]
	end
	function o:IsA(c)
		return self.ClassName == c or (c == "BasePart" and (self.ClassName == "Part" or self.ClassName == "Terrain"))
	end
	function o:Destroy()
		self.Destruido = true
		self.Parent = nil
	end
	function o:FindFirstAncestorOfClass()
		return nil
	end
	return o
end

local function banco()
	local env = {
		T = 100,
		especiales = {},
		acciones = {},
		combatientes = {},
		porJugador = {},
		datos = {},
		party = {},
		reembolsos = {},
		efectos = {},
		escudos = {},
		avisos = {},
		compuestos = {},
		caidas = {},
		revivir = {},
		instancias = {},
		movidos = {},
		aceleraciones = {},
		reservasHechas = 0,
		liberadas = 0,
		cobroOk = true,
		agua = {},
		prohibidos = {},
		puertas = {},
		paredes = false,
		dentroDeAlgo = false,
	}
	local guardado = {}
	for _, ruta in RUTAS_DOBLES do
		guardado[ruta] = CACHE[ruta]
	end
	guardado[RUTA_GM] = CACHE[RUTA_GM]
	local servicios = { Players = SERVICIOS.Players, Workspace = SERVICIOS.Workspace }
	local dobles = {
		task = DOBLES.task,
		Instance = DOBLES.Instance,
		RaycastParams = DOBLES.RaycastParams,
		OverlapParams = DOBLES.OverlapParams,
	}

	DOBLES.task = {
		spawn = function() end, -- el bucle no corre solo: la prueba llama a Tick
		delay = function() end,
		wait = function() end,
	}
	DOBLES.Instance = {
		new = function(clase)
			local o = objeto(clase)
			table.insert(env.instancias, o)
			return o
		end,
	}
	DOBLES.RaycastParams = {
		new = function()
			return {}
		end,
	}
	DOBLES.OverlapParams = {
		new = function()
			return {}
		end,
	}

	local WS = objeto("Workspace")
	env.WS = WS
	env.suelo = objeto("Part", { Parent = WS })
	env.terreno = objeto("Terrain", { Parent = WS })
	function WS:FindFirstChild()
		return nil
	end
	function WS:GetPartBoundsInBox()
		return if env.dentroDeAlgo then { objeto("Part") } else {}
	end
	-- Rayo hacia abajo: el suelo (y = 0), agua o zona prohibida según la
	-- casilla; cualquier otro rayo: pared solo si la prueba lo pide.
	function WS:Raycast(desde, dir)
		if math.abs(dir.X) < 1e-6 and math.abs(dir.Z) < 1e-6 and dir.Y < 0 then
			local clave = `{math.floor(desde.X / 10)},{math.floor(desde.Z / 10)}`
			if env.sinSuelo then
				return nil
			end
			if env.agua[clave] then
				return { Instance = env.terreno, Position = v(desde.X, desde.Z, 0), Material = Enum.Material.Water }
			end
			local inst = env.suelo
			if env.prohibidos[clave] then
				inst = objeto("Part", { Parent = WS })
				inst:SetAttribute("SinConstruccion", true)
			end
			return { Instance = inst, Position = v(desde.X, desde.Z, 0), Material = Enum.Material.Grass }
		end
		if env.paredes then
			local muro = objeto("Part", { Parent = WS })
			return { Instance = muro, Position = desde + dir * 0.5 }
		end
		return nil
	end
	env.PlayerRemoving = senal()
	SERVICIOS.Players = {
		PlayerRemoving = env.PlayerRemoving,
		GetPlayers = function()
			return {}
		end,
	}
	SERVICIOS.Workspace = WS

	-- CombatManager de prueba.
	local CM = { Murio = senal(), JugadorListo = senal() }
	function CM.Ahora()
		return env.T
	end
	function CM.EstaVivo(c)
		return c ~= nil and c.Humanoid.Health > 0
	end
	function CM.InstanciaDe(c)
		return c.Instancia
	end
	function CM.MismaInstancia(a, b)
		return a.Instancia == b.Instancia
	end
	function CM.DeJugador(p)
		return env.porJugador[p]
	end
	function CM.Obtener()
		return nil
	end
	function CM.EnemigosEnRadio(c, centro, radio)
		local out = {}
		for _, o in env.combatientes do
			if o ~= c and o.Enemigo and (o.Raiz.Position - centro).Magnitude <= radio then
				table.insert(out, o)
			end
		end
		return out
	end
	function CM.AliadosEnRadio(c, centro, radio)
		local out = {}
		for _, o in env.combatientes do
			if o ~= c and not o.Enemigo and (o.Raiz.Position - centro).Magnitude <= radio then
				table.insert(out, o)
			end
		end
		return out
	end
	function CM.PuedeImpactar(c, o)
		return o.Enemigo == true and c.Instancia == o.Instancia and CM.EstaVivo(o)
	end
	function CM.AplicarEfecto(_f, o, efecto, id)
		table.insert(env.efectos, { o = o, e = efecto, id = id })
	end
	function CM.DarEscudo(o, n, d)
		table.insert(env.escudos, { o = o, n = n, d = d })
	end
	function CM.Reembolsar(c, h)
		env.reembolsos[h.Id] = (env.reembolsos[h.Id] or 0) + 1
		return true
	end
	function CM.CobrarCompuesto(c, partes)
		table.insert(env.compuestos, partes)
		if env.cobroOk then
			return true
		end
		return false, "No tenés maná suficiente."
	end
	function CM.Inmovil()
		return false
	end
	function CM.EsJefe(o)
		return o.Jefe == true
	end
	function CM.Desplazable()
		return true
	end
	function CM.FactorEmpuje()
		return 1
	end
	function CM.PublicarEfectos() end
	function CM.EmitirVisual() end
	function CM.Anunciar() end
	function CM.AcelerarAtaques(c, f, d)
		table.insert(env.aceleraciones, { "Ataques", f, d })
	end
	function CM.AcelerarCasteo(c, id, f, d)
		table.insert(env.aceleraciones, { "Casteo", f, d })
	end
	function CM.AgresionPvP() end
	function CM.RegistrarBarrera() end
	function CM.RegistrarEspecial(nombre, e)
		env.especiales[nombre] = e
	end
	function CM.RegistrarModificadores(m)
		env.mods = m
	end
	function CM.RegistrarCambioClase(fn)
		env.alCambiarClase = fn
	end

	local DM = { DatosCambiados = senal() }
	function DM.GetData(p)
		return env.datos[p]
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
			return false
		end,
	}
	local CE = {
		CercaDePuerta = function(pos, radio)
			for _, pp in env.puertas do
				if (pp - pos).Magnitude <= radio then
					return true
				end
			end
			return false
		end,
	}
	local DS = {
		LugarSeguro = function(_c, _desde, punto)
			return CFrame.new(punto)
		end,
		Mover = function(quien, cf)
			table.insert(env.movidos, { quien = quien, cf = cf })
			return true
		end,
	}
	local PM = {
		RegistrarDesvio = function(fn)
			env.desvio = fn
		end,
	}
	local AC = {
		Registrar = function(clase, nombre, fn)
			env.acciones[nombre] = { Clase = clase, fn = fn }
		end,
	}

	local RS = {}
	function RS.Candidatas(_c, centro, radio, _ventana, permitido)
		local out = {}
		for _, ca in env.caidas do
			if permitido(ca.Jugador) and (ca.Posicion - centro).Magnitude <= radio then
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
		return `token-{env.reservasHechas}`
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

	local NB = {
		Server = {
			FireClient = function(_n, p, texto)
				table.insert(env.avisos, { p = p, texto = texto })
			end,
		},
	}

	CACHE[RUTAS_DOBLES.CM] = CM
	CACHE[RUTAS_DOBLES.DS] = DS
	CACHE[RUTAS_DOBLES.RS] = RS
	CACHE[RUTAS_DOBLES.PM] = PM
	CACHE[RUTAS_DOBLES.AC] = AC
	CACHE[RUTAS_DOBLES.DM] = DM
	CACHE[RUTAS_DOBLES.GM] = GM
	CACHE[RUTAS_DOBLES.BM] = BM
	CACHE[RUTAS_DOBLES.CE] = CE
	CACHE[RUTAS_DOBLES.NB] = NB
	CACHE[RUTA_GM] = nil
	env.CM, env.DM = CM, DM
	env.GE = cargar(RUTA_GM)
	env.GE.Init()

	function env.cerrar()
		for ruta, x in guardado do
			CACHE[ruta] = x
		end
		SERVICIOS.Players, SERVICIOS.Workspace = servicios.Players, servicios.Workspace
		DOBLES.task, DOBLES.Instance = dobles.task, dobles.Instance
		DOBLES.RaycastParams, DOBLES.OverlapParams = dobles.RaycastParams, dobles.OverlapParams
	end

	local siguienteId = 0
	-- Un combatiente. op: clase, arma, pos, enemigo, instancia, party.
	function env.nuevo(nombre, op)
		op = op or {}
		siguienteId += 1
		local p = nil
		if not op.npc then
			p = { Name = nombre, UserId = siguienteId, Parent = SERVICIOS.Players, attrs = {} }
			function p:SetAttribute(k, x)
				self.attrs[k] = x
			end
			function p:GetAttribute(k)
				return self.attrs[k]
			end
		end
		local c = {
			Nombre = nombre,
			Player = p,
			Humanoid = { Health = 1000, MaxHealth = 1000 },
			Raiz = { Position = op.pos or Vector3.zero, CFrame = { LookVector = v(0, 1) } },
			Modelo = objeto("Model"),
			Stats = { Ataque = 40, Poder = 60 },
			Instancia = op.instancia or "Mundo",
			Enemigo = op.enemigo == true,
		}
		table.insert(env.combatientes, c)
		if p then
			env.porJugador[p] = c
			env.datos[p] = {
				Clase = op.clase or "Geometra",
				Equipamiento = { ArmaPrincipal = if op.arma then { ItemId = op.arma } else nil },
			}
			if op.party ~= false then
				env.party[p] = true
			end
		end
		return c
	end
	function env.geometra(op)
		op = op or {}
		return env.nuevo(op.nombre or "Geo", op)
	end
	function env.enemigo(pos, op)
		op = op or {}
		op.npc = true
		op.enemigo = true
		op.pos = pos
		return env.nuevo(op.nombre or "Lobo", op)
	end
	function env.armar(c, item)
		env.datos[c.Player].Equipamiento.ArmaPrincipal = if item then { ItemId = item } else nil
	end
	-- Uso como el motor: Puede → (cobro) → Hacer. Devuelve el motivo si no.
	function env.usar(c, id, objetivo, apunte)
		local h = hab(id)
		local e = env.especiales[h.Especial]
		assert(e, "sin manejador " .. h.Especial)
		local m = e.Puede(c, h, objetivo, apunte)
		if m then
			return m
		end
		e.Hacer(c, h, objetivo, apunte)
		return nil
	end
	function env.plano(c)
		return env.GE.PlanoDe(c.Player)
	end
	function env.nodos(c)
		local p = env.plano(c)
		return if p then (Plano.Contar(p)) else 0
	end
	-- Anclar en cada punto y conectar en orden hasta cerrar.
	function env.construir(c, pts)
		for _, pt in pts do
			local m = env.usar(c, "GEOMETER_001", nil, pt)
			assert(m == nil, "anclar: " .. tostring(m))
		end
		-- La selección queda en el último: se conecta 1→2→…→n→1.
		local plano = env.plano(c)
		local ids = {}
		for _, n in Plano.NodosVivos(plano) do
			table.insert(ids, n.NodeId)
		end
		table.sort(ids, function(a, b)
			return tonumber(string.match(a, "(%d+)$")) < tonumber(string.match(b, "(%d+)$"))
		end)
		local nuevos = {}
		for i = #ids - #pts + 1, #ids do
			table.insert(nuevos, ids[i])
		end
		plano.Seleccion = nuevos[1]
		for i = 2, #pts + 1 do
			local destino = pts[(i - 1) % #pts + 1]
			local m = env.usar(c, "GEOMETER_004", nil, destino)
			assert(m == nil, "conectar: " .. tostring(m))
		end
	end
	function env.rapida(c, forma, centro, solicitud, giro)
		env.acciones.GeoRapida.fn(c.Player, { Forma = forma, Centro = centro, Giro = giro or 0, Solicitud = solicitud })
	end
	function env.danios(o)
		local n = 0
		for _, x in env.efectos do
			if x.o == o and x.e.Tipo == "Danio" then
				n += 1
			end
		end
		return n
	end
	function env.ultimoAviso()
		local a = env.avisos[#env.avisos]
		return a and a.texto
	end
	function env.caida(jugadorC, pos)
		local ca = { Jugador = jugadorC.Player, Posicion = pos, Instancia = jugadorC.Instancia }
		jugadorC.Humanoid.Health = 0
		table.insert(env.caidas, ca)
		return ca
	end
	return env
end

local function con(fn)
	local env = banco()
	local ok, err = pcall(fn, env)
	env.cerrar()
	if not ok then
		error(err, 0)
	end
end

local TRI = { v(0, 0), v(10, 0), v(5, 8) }
local CUAD = { v(0, 0), v(10, 0), v(10, 10), v(0, 10) }

------------------------------------------------------------------------
-- Registro
------------------------------------------------------------------------

prueba("geómetra servidor: los 30 manejadores y los enganches quedan registrados", function()
	con(function(env)
		for _, h in GeometraConfig.Habilidades do
			local e = env.especiales[h.Especial]
			exigir(e and type(e.Puede) == "function" and type(e.Hacer) == "function", "falta " .. h.Especial)
		end
		exigir(env.mods and env.mods.Recibido and env.mods.Absorber and env.mods.Infligido, "modificadores")
		exigir(type(env.desvio) == "function", "desvío de proyectiles")
		for _, a in { "GeoRapida", "GeoSeleccionar", "GeoCancelar" } do
			exigir(env.acciones[a] and env.acciones[a].Clase == "Geometra", "acción " .. a)
		end
	end)
end)

------------------------------------------------------------------------
-- Runas
------------------------------------------------------------------------

prueba("geómetra servidor: la runa sale del arma del PERFIL", function()
	con(function(env)
		local g = env.geometra()
		exigir(env.GE.Modo(g.Player) == "PHYSICAL", "sin arma = física")
		env.armar(g, "EspadaHierro")
		exigir(env.GE.Modo(g.Player) == "PHYSICAL", "espada")
		env.armar(g, "DagaHierro")
		exigir(env.GE.Modo(g.Player) == "PHYSICAL", "daga")
		env.armar(g, "BaculoRoble")
		exigir(env.GE.Modo(g.Player) == "MAGICAL", "báculo")
		env.armar(g, "ArcoCorto")
		exigir(env.GE.Modo(g.Player) == nil, "el arco no sirve")
		local m = env.usar(g, "GEOMETER_001", nil, v(5, 5))
		exigir(m ~= nil and string.find(m, "arma"), tostring(m))
		exigir(env.nodos(g) == 0, "ancló con arco")
	end)
end)

prueba("geómetra servidor: otra clase no usa nada del Geómetra", function()
	con(function(env)
		local g = env.geometra({ clase = "Guerrero" })
		exigir(env.usar(g, "GEOMETER_001", nil, v(5, 5)) ~= nil, "ancló un Guerrero")
		env.rapida(g, "Triangulo", v(10, 0), "s1")
		exigir(#env.compuestos == 0 and env.plano(g) == nil, "construyó un Guerrero")
	end)
end)

prueba("geómetra servidor: una figura guarda la runa con la que se hizo", function()
	con(function(env)
		local g = env.geometra({ arma = "EspadaHierro" })
		local lobo = env.enemigo(v(5, 3))
		env.construir(g, TRI)
		env.armar(g, "BaculoRoble") -- cambia de arma después de construir
		exigir(env.usar(g, "GEOMETER_009", nil, v(5, 3)) == nil, "convergencia")
		local danio
		for _, x in env.efectos do
			if x.o == lobo and x.e.Tipo == "Danio" then
				danio = x.e
			end
		end
		exigir(danio and danio.Escuela == "Fisico" and danio.Escala == "Ataque", "no usó la runa física de la figura")
	end)
end)

------------------------------------------------------------------------
-- Anclaje (001) y conexión (004)
------------------------------------------------------------------------

prueba("geómetra servidor: anclar valida el lugar en el servidor", function()
	con(function(env)
		local g = env.geometra()
		exigir(env.usar(g, "GEOMETER_001", nil, nil) ~= nil, "sin punto")
		exigir(env.usar(g, "GEOMETER_001", nil, Vector3.new(0 / 0, 0, 0)) ~= nil, "NaN")
		exigir(env.usar(g, "GEOMETER_001", nil, v(1e9, 0)) ~= nil, "fuera del mapa")
		exigir(env.usar(g, "GEOMETER_001", nil, v(80, 0)) == "Está demasiado lejos.", "lejos")
		env.agua["2,2"] = true
		exigir(env.usar(g, "GEOMETER_001", nil, v(25, 25)) == "No se puede anclar sobre el agua.", "agua")
		env.prohibidos["-2,-2"] = true
		exigir(env.usar(g, "GEOMETER_001", nil, v(-15, -15)) == "Acá no se puede construir.", "zona prohibida")
		table.insert(env.puertas, v(0, 12, 1.5))
		exigir(env.usar(g, "GEOMETER_001", nil, v(0, 12)) == "No se puede anclar junto a una puerta.", "puerta")
		env.dentroDeAlgo = true
		exigir(env.usar(g, "GEOMETER_001", nil, v(5, -5)) == "Ese punto está dentro de algo.", "dentro de algo")
		env.dentroDeAlgo = false
		env.paredes = true
		exigir(env.usar(g, "GEOMETER_001", nil, v(5, -5)) == "Hay algo en el medio.", "pared")
		env.paredes = false
		env.sinSuelo = true
		exigir(env.usar(g, "GEOMETER_001", nil, v(5, -5)) == "No hay suelo ahí.", "sin suelo")
		env.sinSuelo = false
		exigir(env.nodos(g) == 0, "quedó algún nodo")
		exigir(env.usar(g, "GEOMETER_001", nil, v(5, -5)) == nil, "un lugar válido")
		exigir(env.nodos(g) == 1, "no ancló")
		local n = Plano.NodosVivos(env.plano(g))[1]
		exigir(n.Position.Y == Balance.Colocacion.NodoSobreSuelo, "el nodo no se apoyó en el suelo del servidor")
	end)
end)

prueba("geómetra servidor: máximo de nodos (12) y nunca más", function()
	con(function(env)
		local g = env.geometra()
		for i = 1, Balance.Limites.Nodos do
			exigir(env.usar(g, "GEOMETER_001", nil, v((i % 4) * 4, math.floor(i / 4) * 4)) == nil, `nodo {i}`)
		end
		local m = env.usar(g, "GEOMETER_001", nil, v(20, 20))
		exigir(m and string.find(m, "12"), tostring(m))
		exigir(env.nodos(g) == Balance.Limites.Nodos, "pasó el máximo")
	end)
end)

prueba("geómetra servidor: anclar y conectar a mano cierra la figura y la publica", function()
	con(function(env)
		local g = env.geometra()
		env.construir(g, TRI)
		local _, a, f = Plano.Contar(env.plano(g))
		exigir(a == 3 and f == 1, `{a} aristas, {f} figuras`)
		local attr = g.Player.attrs.GeoFiguras
		exigir(type(attr) == "string" and string.find(attr, "Triangulo|Valida|PHYSICAL"), tostring(attr))
		exigir(string.find(env.ultimoAviso() or "", "listo"), tostring(env.ultimoAviso()))
	end)
end)

prueba("geómetra servidor: conectar sin destino válido no cobra nada", function()
	con(function(env)
		local g = env.geometra()
		exigir(env.usar(g, "GEOMETER_004", nil, v(5, 5)) ~= nil, "sin selección")
		env.usar(g, "GEOMETER_001", nil, v(0, 0))
		exigir(env.usar(g, "GEOMETER_004", nil, v(30, 30)) ~= nil, "a la nada")
		-- Dos nodos dentro del rango del Geómetra pero a 55 studs entre sí
		-- (la arista máxima es 40).
		env.usar(g, "GEOMETER_001", nil, v(-30, 0))
		env.usar(g, "GEOMETER_001", nil, v(25, 0))
		env.plano(g).Seleccion = Plano.NodoCerca(env.plano(g), v(-30, 0), 2).NodeId
		local m = env.usar(g, "GEOMETER_004", nil, v(25, 0))
		exigir(m == "Están demasiado lejos para conectarlos.", "conectó 55 studs: " .. tostring(m))
		-- Un nodo de OTRO Geómetra no aparece como destino.
		local otro = env.geometra({ nombre = "Otro", pos = v(5, 0) })
		env.usar(otro, "GEOMETER_001", nil, v(8, 0))
		exigir(env.usar(g, "GEOMETER_004", nil, v(8, 0)) ~= nil, "conectó un nodo ajeno")
	end)
end)

------------------------------------------------------------------------
-- Figuras (II) y campos
------------------------------------------------------------------------

prueba("geómetra servidor: sin figura, las técnicas de figura no salen", function()
	con(function(env)
		local g = env.geometra()
		for _, id in
			{
				"GEOMETER_009",
				"GEOMETER_011",
				"GEOMETER_017",
				"GEOMETER_019",
				"GEOMETER_022",
				"GEOMETER_026",
				"GEOMETER_027",
			}
		do
			exigir(env.usar(g, id, nil, v(0, 0)) ~= nil, id .. " salió sin figura")
		end
	end)
end)

prueba("geómetra servidor: Convergencia pega DENTRO del triángulo y lo consume", function()
	con(function(env)
		local g = env.geometra()
		local adentro = env.enemigo(v(5, 3))
		local afuera = env.enemigo(v(5, 9.5))
		env.construir(g, TRI)
		exigir(env.usar(g, "GEOMETER_009", nil, v(5, 3)) == nil, "convergencia")
		exigir(env.danios(adentro) == 1, "no le pegó al de adentro")
		exigir(env.danios(afuera) == 0, "le pegó al de afuera")
		exigir(env.nodos(g) == 0, "la figura no se consumió")
		exigir(env.usar(g, "GEOMETER_009", nil, v(5, 3)) ~= nil, "se usó dos veces")
	end)
end)

prueba("geómetra servidor: Colapso multiplica por forma y consume", function()
	con(function(env)
		local g = env.geometra()
		local lobo = env.enemigo(v(5, 5))
		env.construir(g, CUAD)
		exigir(env.usar(g, "GEOMETER_026", nil, nil) == nil, "colapso")
		local d
		for _, x in env.efectos do
			if x.o == lobo and x.e.Tipo == "Danio" then
				d = x.e
			end
		end
		local base = Balance.Fichas.GEOMETER_026.Fisico.Danio.Base
		exigir(d and math.abs(d.Base - base * 2) < 1e-6, "multiplicador del cuadrilátero")
		exigir((select(3, Plano.Contar(env.plano(g)))) == 0, "no se consumió")
	end)
end)

prueba("geómetra servidor: un campo ocupa su figura y al terminar la suelta", function()
	con(function(env)
		local g = env.geometra({ arma = "BaculoRoble" })
		local aliado = env.nuevo("Ami", { pos = v(5, 5) })
		env.construir(g, CUAD)
		exigir(env.usar(g, "GEOMETER_011", nil, v(5, 5)) == nil, "protección")
		local fig = Plano.Elegir(env.plano(g), { Convexa = false }, "Mundo")
		exigir(fig == nil, "la figura ocupada se pudo volver a elegir")
		exigir(env.usar(g, "GEOMETER_011", nil, v(5, 5)) ~= nil, "dos campos en una figura")
		env.GE.Tick(0.2)
		local escudado = false
		for _, e in env.escudos do
			escudado = escudado or e.o == aliado
		end
		exigir(escudado, "el aliado de adentro no recibió el escudo mágico")
		env.T += Balance.Fichas.GEOMETER_011.Campo.Duracion + 1
		env.GE.Tick(0.2)
		local libre = Plano.Elegir(env.plano(g), { Forma = "Cuadrilatero", Convexa = false }, "Mundo")
		exigir(libre ~= nil, "la figura quedó ocupada para siempre")
	end)
end)

prueba("geómetra servidor: un campo no cuenta fuera de la figura ni pasa el máximo por objetivo", function()
	con(function(env)
		local g = env.geometra()
		local adentro = env.enemigo(v(5, 5))
		local afuera = env.enemigo(v(5, 13))
		env.construir(g, Reglas.PoligonoRegular(v(5, 5), 7, 6, 0))
		exigir(env.usar(g, "GEOMETER_017", nil, v(5, 5)) == nil, "hexágono de dominio")
		local maxPulsos = Balance.Fichas.GEOMETER_017.Campo.MaxPulsosPorObjetivo
		for _ = 1, maxPulsos + 5 do
			env.T += Balance.Fichas.GEOMETER_017.Campo.Intervalo
			env.GE.Tick(0.2)
		end
		exigir(env.danios(afuera) == 0, "pegó afuera")
		exigir(env.danios(adentro) > 0 and env.danios(adentro) <= maxPulsos, "pulsos: " .. env.danios(adentro))
	end)
end)

------------------------------------------------------------------------
-- Construcción rápida (GeoRapida)
------------------------------------------------------------------------

prueba("rápida: cuesta exactamente n×001 + n×004 y construye todo", function()
	con(function(env)
		local g = env.geometra()
		env.rapida(g, "Hexagono", v(10, 0), "s1")
		exigir(#env.compuestos == 1, "cobros: " .. #env.compuestos)
		local partes = env.compuestos[1]
		exigir(partes[1].Id == "GEOMETER_001" and partes[1].Veces == 6, "anclajes")
		exigir(partes[2].Id == "GEOMETER_004" and partes[2].Veces == 6, "conexiones")
		local n, a, f = Plano.Contar(env.plano(g))
		exigir(n == 6 and a == 6 and f == 1, `{n}/{a}/{f}`)
	end)
end)

prueba("rápida: la misma solicitud no se confirma dos veces", function()
	con(function(env)
		local g = env.geometra()
		env.rapida(g, "Triangulo", v(10, 0), "s1")
		env.rapida(g, "Triangulo", v(-10, 0), "s1")
		exigir(#env.compuestos == 1, "cobró dos veces")
		exigir((select(3, Plano.Contar(env.plano(g)))) == 1, "dos figuras")
		env.rapida(g, "Triangulo", v(-10, 0), "s2")
		exigir(#env.compuestos == 2, "otra solicitud se rechazó")
	end)
end)

prueba("rápida: sin maná/recarga no queda NADA construido", function()
	con(function(env)
		local g = env.geometra()
		env.cobroOk = false
		env.rapida(g, "Triangulo", v(10, 0), "s1")
		exigir(#env.compuestos == 1, "no intentó cobrar")
		exigir(env.nodos(g) == 0, "quedaron nodos sin pagar")
	end)
end)

prueba("rápida: un vértice inválido cancela antes de cobrar", function()
	con(function(env)
		local g = env.geometra()
		env.agua["1,0"] = true -- un vértice cae en el agua
		env.rapida(g, "Hexagono", v(10, 0), "s1")
		exigir(#env.compuestos == 0, "cobró con un vértice en el agua")
		exigir(env.nodos(g) == 0, "construyó a medias")
		exigir(string.find(env.ultimoAviso() or "", "Vértice"), tostring(env.ultimoAviso()))
	end)
end)

prueba("rápida: cargas hostiles se ignoran sin cobrar", function()
	con(function(env)
		local g = env.geometra()
		local fn = env.acciones.GeoRapida.fn
		local malos = {
			nil,
			"hola",
			42,
			{},
			{ Forma = "Pentagono", Centro = v(5, 0), Giro = 0, Solicitud = "a" },
			{ Forma = "Triangulo", Centro = Vector3.new(0 / 0, 0, 0), Giro = 0, Solicitud = "b" },
			{ Forma = "Triangulo", Centro = v(1e9, 0), Giro = 0, Solicitud = "c" },
			{ Forma = "Triangulo", Centro = { X = 1, Y = 2, Z = 3 }, Giro = 0, Solicitud = "d" },
			{ Forma = "Triangulo", Centro = v(5, 0), Giro = 0 / 0, Solicitud = "e" },
			{ Forma = "Triangulo", Centro = v(5, 0), Giro = math.huge, Solicitud = "f" },
			{ Forma = "Triangulo", Centro = v(5, 0), Giro = 0, Solicitud = string.rep("x", 41) },
			{ Forma = "Triangulo", Centro = v(5, 0), Giro = 0, Solicitud = 7 },
			{ Forma = "Triangulo", Centro = v(200, 0), Giro = 0, Solicitud = "g" },
		}
		for i = 1, 13 do
			local ok = pcall(fn, g.Player, malos[i])
			exigir(ok, `la carga {i} rompió el manejador`)
		end
		exigir(#env.compuestos == 0, "cobró con una carga hostil")
		exigir(env.nodos(g) == 0, "construyó con una carga hostil")
	end)
end)

prueba("rápida: respeta el máximo de figuras sin cobrar de más", function()
	con(function(env)
		local g = env.geometra()
		env.rapida(g, "Triangulo", v(10, 0), "s1")
		env.rapida(g, "Triangulo", v(-10, 0), "s2")
		env.rapida(g, "Triangulo", v(0, 15), "s3")
		exigir(#env.compuestos == 2, "cobró la tercera: " .. #env.compuestos)
		exigir((select(3, Plano.Contar(env.plano(g)))) == 2, "más de 2 figuras")
	end)
end)

------------------------------------------------------------------------
-- Resurrección (027)
------------------------------------------------------------------------

local function hexagono(env, g)
	env.rapida(g, "Hexagono", v(10, 0), "hex")
	return Plano.Elegir(env.plano(g), { Forma = "Hexagono", Convexa = true }, "Mundo")
end

prueba("ascensión: revive dentro del hexágono, consume la figura y no reembolsa", function()
	con(function(env)
		local g = env.geometra()
		local ami = env.nuevo("Ami", { pos = v(10, 0) })
		local fig = hexagono(env, g)
		exigir(fig ~= nil, "sin hexágono")
		local ca = env.caida(ami, v(10, 0))
		exigir(env.usar(g, "GEOMETER_027", nil, v(10, 0)) == nil, "ascensión")
		exigir(ca.Revivida == 1, "no revivió")
		exigir(ca.Opciones.Vida == 0.4 and ca.Opciones.Recurso == 0.3, "vida/recurso")
		exigir(fig.Estado == "Consumida", fig.Estado)
		exigir(env.reembolsos.GEOMETER_027 == nil, "reembolsó un éxito")
	end)
end)

prueba("ascensión: fuera del hexágono o fuera de la Party no cuenta", function()
	con(function(env)
		local g = env.geometra()
		local lejos = env.nuevo("Lejos", { pos = v(40, 0) })
		local extra = env.nuevo("Extra", { pos = v(10, 0), party = false })
		hexagono(env, g)
		env.caida(lejos, v(40, 0))
		env.caida(extra, v(10, 0))
		exigir(env.usar(g, "GEOMETER_027", nil, v(10, 0)) ~= nil, "revivió a alguien que no correspondía")
		exigir(env.reservasHechas == 0, "reservó")
	end)
end)

prueba("ascensión: si el hexágono se rompe durante el casteo, se cancela y reembolsa UNA vez", function()
	con(function(env)
		local g = env.geometra()
		local ami = env.nuevo("Ami", { pos = v(10, 0) })
		local fig = hexagono(env, g)
		local ca = env.caida(ami, v(10, 0))
		local h = hab("GEOMETER_027")
		local e = env.especiales[h.Especial]
		exigir(e.Puede(g, h, nil, v(10, 0)) == nil, "puede")
		exigir(fig.Estado == "EnUso" and ca.Reservada, "no reservó ni ocupó")
		Plano.DestruirNodo(env.plano(g), fig.Nodos[1], "Destruido") -- rompen un vértice
		e.Hacer(g, h, nil, v(10, 0))
		exigir(ca.Revivida == nil, "revivió con la figura rota")
		exigir(env.reembolsos.GEOMETER_027 == 1, "reembolsos: " .. tostring(env.reembolsos.GEOMETER_027))
		exigir(not ca.Reservada and env.liberadas == 1, "no soltó la reserva")
	end)
end)

prueba("ascensión: si nadie vuelve, devuelve el costo UNA vez (aunque terminen después)", function()
	con(function(env)
		local g = env.geometra()
		local a1 = env.nuevo("A1", { pos = v(10, 0) })
		local a2 = env.nuevo("A2", { pos = v(11, 1) })
		hexagono(env, g)
		local c1 = env.caida(a1, v(10, 0))
		local c2 = env.caida(a2, v(11, 1))
		env.revivir[c1] = "pendiente"
		env.revivir[c2] = "pendiente"
		exigir(env.usar(g, "GEOMETER_027", nil, v(10, 0)) == nil, "ascensión")
		exigir(env.reembolsos.GEOMETER_027 == nil, "reembolsó antes de tiempo")
		c1.Opciones.AlTerminar(false)
		c2.Opciones.AlTerminar(false)
		exigir(env.reembolsos.GEOMETER_027 == 1, "reembolsos: " .. tostring(env.reembolsos.GEOMETER_027))
	end)
end)

prueba("ascensión: si ninguna resurrección arranca, reembolsa una vez y la figura queda", function()
	con(function(env)
		local g = env.geometra()
		local a1 = env.nuevo("A1", { pos = v(10, 0) })
		local a2 = env.nuevo("A2", { pos = v(11, 1) })
		local fig = hexagono(env, g)
		local c1 = env.caida(a1, v(10, 0))
		local c2 = env.caida(a2, v(11, 1))
		env.revivir[c1] = "noarranca"
		env.revivir[c2] = "noarranca"
		exigir(env.usar(g, "GEOMETER_027", nil, v(10, 0)) == nil, "ascensión")
		exigir(env.reembolsos.GEOMETER_027 == 1, "reembolsos: " .. tostring(env.reembolsos.GEOMETER_027))
		exigir(fig.Estado == "Valida", "se consumió sin revivir a nadie: " .. fig.Estado)
		exigir(not c1.Reservada and not c2.Reservada, "reservas colgadas")
	end)
end)

prueba("ascensión: revividos que fallan en el acto reembolsan UNA vez", function()
	con(function(env)
		local g = env.geometra()
		local a1 = env.nuevo("A1", { pos = v(10, 0) })
		hexagono(env, g)
		local c1 = env.caida(a1, v(10, 0))
		env.revivir[c1] = false -- arranca pero termina mal en el acto
		exigir(env.usar(g, "GEOMETER_027", nil, v(10, 0)) == nil, "ascensión")
		exigir(env.reembolsos.GEOMETER_027 == 1, "reembolsos: " .. tostring(env.reembolsos.GEOMETER_027))
	end)
end)

prueba("ascensión: compite con el Paladín por la reserva (nunca dos resurrecciones)", function()
	con(function(env)
		local g = env.geometra()
		local ami = env.nuevo("Ami", { pos = v(10, 0) })
		local fig = hexagono(env, g)
		local ca = env.caida(ami, v(10, 0))
		ca.Reservada = true -- el Paladín la reservó antes
		local m = env.usar(g, "GEOMETER_027", nil, v(10, 0))
		exigir(m == "Otro ya lo está resucitando.", tostring(m))
		exigir(fig.Estado == "Valida", "la figura quedó ocupada: " .. fig.Estado)
		exigir(ca.Revivida == nil, "dos resurrecciones")
	end)
end)

prueba("ascensión: un casteo cortado suelta sus reservas por vencimiento", function()
	con(function(env)
		local g = env.geometra()
		local ami = env.nuevo("Ami", { pos = v(10, 0) })
		local fig = hexagono(env, g)
		local ca = env.caida(ami, v(10, 0))
		local h = hab("GEOMETER_027")
		exigir(env.especiales[h.Especial].Puede(g, h, nil, v(10, 0)) == nil, "puede")
		-- El casteo se corta: Hacer nunca llega.
		env.T += h.TiempoCasteo + Balance.Fichas.GEOMETER_027.Extra.Reserva + 1
		env.GE.Tick(0.2)
		exigir(not ca.Reservada, "la reserva quedó colgada")
		exigir(fig.Estado == "Valida", "la figura quedó ocupada: " .. fig.Estado)
	end)
end)

------------------------------------------------------------------------
-- Limpieza: nada temporal sobrevive
------------------------------------------------------------------------

prueba("limpieza: al morir, todo se va y sube la generación", function()
	con(function(env)
		local g = env.geometra()
		env.construir(g, TRI)
		local gen = env.plano(g).Generacion
		env.CM.Murio:Fire(g)
		local n, a, f = Plano.Contar(env.plano(g))
		exigir(n == 0 and a == 0 and f == 0, "quedó algo")
		exigir(env.plano(g).Generacion == gen + 1, "generación")
		exigir(g.Player.attrs.GeoFiguras == nil, "quedó publicado")
	end)
end)

prueba("limpieza: cambiar de instancia borra lo construido", function()
	con(function(env)
		local g = env.geometra()
		env.construir(g, TRI)
		g.Instancia = "Cripta-7"
		env.GE.Tick(0.2)
		exigir(env.nodos(g) == 0, "el plano viajó de instancia")
		exigir(env.plano(g).InstanceId == "Cripta-7", "instancia del plano")
	end)
end)

prueba("limpieza: cambio de clase y salida del jugador", function()
	con(function(env)
		local g = env.geometra()
		env.construir(g, TRI)
		env.alCambiarClase(g.Player)
		exigir(env.nodos(g) == 0, "sobrevivió al cambio de clase")
		env.construir(g, TRI)
		env.PlayerRemoving:Fire(g.Player)
		exigir(env.GE.PlanoDe(g.Player) == nil, "el plano quedó en memoria")
	end)
end)

prueba("limpieza: los nodos vencen solos", function()
	con(function(env)
		local g = env.geometra()
		env.construir(g, TRI)
		env.T += Balance.Colocacion.DuracionNodo + 1
		env.GE.Tick(0.2)
		exigir(env.nodos(g) == 0, "no vencieron")
	end)
end)

------------------------------------------------------------------------
-- Selección (GeoSeleccionar)
------------------------------------------------------------------------

prueba("selección: solo nodos propios y vivos", function()
	con(function(env)
		local g = env.geometra()
		local otro = env.geometra({ nombre = "Otro" })
		env.usar(g, "GEOMETER_001", nil, v(0, 0))
		env.usar(g, "GEOMETER_001", nil, v(5, 0))
		env.usar(otro, "GEOMETER_001", nil, v(9, 0))
		local sel = env.acciones.GeoSeleccionar.fn
		local primero = Plano.NodosVivos(env.plano(g))[1].NodeId
		env.plano(g).Seleccion = nil
		sel(g.Player, primero)
		exigir(env.plano(g).Seleccion == primero, "no seleccionó")
		local ajeno = Plano.NodosVivos(env.plano(otro))[1].NodeId
		sel(g.Player, ajeno)
		sel(g.Player, ajeno .. "x")
		sel(g.Player, { 1 })
		sel(g.Player, string.rep("N", 50))
		exigir(env.plano(g).Seleccion == primero, "cambió con basura o un nodo ajeno")
	end)
end)

------------------------------------------------------------------------
-- Matriz por SkillId: cada técnica, activación válida con efecto medible.
-- (Los casos 001, 004, 009, 011, 017, 026 y 027 tienen además sus pruebas
-- propias arriba.) La regla estática 25 exige un caso por SkillId.
------------------------------------------------------------------------

local function caso(nombre, fn)
	prueba("matriz geómetra " .. nombre, function()
		con(fn)
	end)
end

local function efectosDe(env, o, tipo)
	local n = 0
	for _, x in env.efectos do
		if x.o == o and x.e.Tipo == tipo then
			n += 1
		end
	end
	return n
end

caso("001 Punto de Anclaje: un nodo en el suelo del servidor", function(env)
	local g = env.geometra()
	exigir(env.usar(g, "GEOMETER_001", nil, v(6, 6)) == nil, "anclaje")
	exigir(env.nodos(g) == 1 and env.plano(g).Seleccion ~= nil, "nodo y selección")
end)

caso("002 Vector Cortante: corta en línea, al enemigo o hasta un nodo", function(env)
	local g = env.geometra()
	local lobo = env.enemigo(v(10, 0))
	exigir(env.usar(g, "GEOMETER_002", lobo, nil) == nil, "vector")
	exigir(env.danios(lobo) == 1, "no cortó")
	env.efectos = {}
	env.usar(g, "GEOMETER_001", nil, v(20, 0))
	exigir(env.usar(g, "GEOMETER_002", nil, v(20, 0)) == nil, "vector a un nodo")
	local d
	for _, x in env.efectos do
		if x.o == lobo and x.e.Tipo == "Danio" then
			d = x.e
		end
	end
	local base = Balance.Fichas.GEOMETER_002.Fisico.Danio.Base
	exigir(d and d.Base > base, "sin bono de nodo")
	exigir(env.usar(g, "GEOMETER_002", nil, v(5, 25)) ~= nil, "a la nada")
end)

caso("003 Desplazamiento Vectorial: mueve y protege", function(env)
	local g = env.geometra()
	exigir(env.usar(g, "GEOMETER_003", nil, v(10, 0)) == nil, "desplazamiento")
	exigir(#env.movidos == 1 and env.movidos[1].quien == g, "no se movió")
	exigir(env.mods.Recibido(g, "Fisico") < 1, "sin reducción física")
end)

caso("004 Conexión de Vértices: arista entre dos nodos propios", function(env)
	local g = env.geometra()
	env.usar(g, "GEOMETER_001", nil, v(0, 0))
	env.usar(g, "GEOMETER_001", nil, v(10, 0))
	exigir(env.usar(g, "GEOMETER_004", nil, v(0, 0)) == nil, "conexión")
	exigir((select(2, Plano.Contar(env.plano(g)))) == 1, "sin arista")
end)

caso("005 Corte Tangencial: daño y sangrado (física) / lentitud (mágica)", function(env)
	local g = env.geometra()
	local lobo = env.enemigo(v(3, 0))
	exigir(env.usar(g, "GEOMETER_005", lobo) == nil, "corte")
	exigir(env.danios(lobo) == 1 and efectosDe(env, lobo, "DanioTiempo") == 1, "física")
	env.armar(g, "BaculoRoble")
	exigir(env.usar(g, "GEOMETER_005", lobo) == nil, "corte mágico")
	exigir(efectosDe(env, lobo, "Ralentizar") == 1, "mágica")
	exigir(env.usar(g, "GEOMETER_005", nil) ~= nil, "sin objetivo")
	exigir(env.usar(g, "GEOMETER_005", env.nuevo("Ami")) ~= nil, "a un aliado")
end)

caso("006 Runa de Estabilidad: reducción (y escudo mágico)", function(env)
	local g = env.geometra({ arma = "BaculoRoble" })
	exigir(env.usar(g, "GEOMETER_006") == nil, "estabilidad")
	exigir(env.mods.Recibido(g, "Magico") < 1, "sin reducción")
	exigir(#env.escudos == 1 and env.escudos[1].o == g, "sin escudo mágico")
end)

caso("007 Impulso de Coordenadas: empuja (nunca a un jefe)", function(env)
	local g = env.geometra()
	local lobo = env.enemigo(v(5, 0))
	exigir(env.usar(g, "GEOMETER_007", lobo) == nil, "impulso")
	exigir(#env.movidos == 1 and env.movidos[1].quien == lobo, "no lo movió")
	local jefe = env.enemigo(v(5, 2), { Jefe = true })
	jefe.Jefe = true
	exigir(env.usar(g, "GEOMETER_007", jefe) == "No se lo puede mover.", "movió a un jefe")
end)

caso("008 Lectura del Plano: publica cierres y amplía el alcance", function(env)
	local g = env.geometra()
	env.usar(g, "GEOMETER_001", nil, v(0, 0))
	env.usar(g, "GEOMETER_001", nil, v(10, 0))
	env.usar(g, "GEOMETER_001", nil, v(5, 8))
	env.plano(g).Seleccion = Plano.NodoCerca(env.plano(g), v(0, 0), 2).NodeId
	env.usar(g, "GEOMETER_004", nil, v(10, 0))
	env.usar(g, "GEOMETER_004", nil, v(5, 8))
	exigir(env.usar(g, "GEOMETER_008") == nil, "lectura")
	exigir(g.Player.attrs.GeoLecturaHasta ~= nil, "sin duración publicada")
	exigir(type(g.Player.attrs.GeoCierres) == "string" and #g.Player.attrs.GeoCierres > 0, "sin cierres")
	-- Con la lectura, un anclaje a 40 studs (más que el rango base 35) vale.
	exigir(env.usar(g, "GEOMETER_001", nil, v(40, 0)) == nil, "no amplió el alcance")
end)

caso("009 Triángulo de Convergencia: pega dentro y consume", function(env)
	local g = env.geometra()
	local lobo = env.enemigo(v(5, 3))
	env.construir(g, TRI)
	exigir(env.usar(g, "GEOMETER_009", nil, v(5, 3)) == nil and env.danios(lobo) == 1, "convergencia")
end)

caso("010 Muralla de Vectores: muro sólido (física) / barrera (mágica) sobre una arista", function(env)
	local g = env.geometra()
	env.usar(g, "GEOMETER_001", nil, v(0, 10))
	env.usar(g, "GEOMETER_001", nil, v(12, 10))
	env.plano(g).Seleccion = Plano.NodoCerca(env.plano(g), v(0, 10), 2).NodeId
	env.usar(g, "GEOMETER_004", nil, v(12, 10))
	exigir(env.usar(g, "GEOMETER_010", nil, v(6, 10)) == nil, "muralla")
	local muro
	for _, o in env.instancias do
		if o.Name == "MurallaDeVectores" then
			muro = o
		end
	end
	exigir(muro and muro.CanCollide == true and muro.attrs.Temporal, "muro físico")
	env.armar(g, "BaculoRoble")
	exigir(env.usar(g, "GEOMETER_010", nil, v(6, 10)) == nil, "barrera mágica")
	local ultimo = env.instancias[#env.instancias]
	exigir(ultimo.Name == "MurallaDeVectores" and ultimo.CanCollide == false, "la mágica no frena cuerpos")
	exigir(env.usar(g, "GEOMETER_010", nil, v(30, 30)) ~= nil, "muro sin arista")
	-- Vence solo.
	env.T += 20
	env.GE.Tick(0.2)
	exigir(muro.Destruido and ultimo.Destruido, "los muros no vencieron")
end)

caso("011 Cuadrilátero de Protección: escudo y reducción a la Party de adentro", function(env)
	local g = env.geometra({ arma = "BaculoRoble" })
	local ami = env.nuevo("Ami", { pos = v(5, 5) })
	env.construir(g, CUAD)
	exigir(env.usar(g, "GEOMETER_011", nil, v(5, 5)) == nil, "protección")
	env.GE.Tick(0.2)
	exigir(env.mods.Recibido(ami, "Magico") < 1, "sin reducción")
end)

caso("012 Prisma de Contención: control al objetivo", function(env)
	local g = env.geometra()
	local lobo = env.enemigo(v(8, 0))
	exigir(env.usar(g, "GEOMETER_012", lobo) == nil, "prisma")
	exigir(#env.efectos > 0, "sin efecto")
	exigir(env.usar(g, "GEOMETER_012", nil) ~= nil, "sin objetivo")
end)

caso("013 Intersección de Filos: pega en el cruce, una vez por enemigo", function(env)
	local g = env.geometra()
	local lobo = env.enemigo(v(5, 5))
	for _, p in { v(0, 0), v(10, 10), v(10, 0), v(0, 10) } do
		env.usar(g, "GEOMETER_001", nil, p)
	end
	local P = env.plano(g)
	P.Seleccion = Plano.NodoCerca(P, v(0, 0), 2).NodeId
	env.usar(g, "GEOMETER_004", nil, v(10, 10))
	P.Seleccion = Plano.NodoCerca(P, v(10, 0), 2).NodeId
	env.usar(g, "GEOMETER_004", nil, v(0, 10))
	exigir(env.usar(g, "GEOMETER_013", nil, v(5, 5)) == nil, "intersección")
	exigir(env.danios(lobo) == 1, "golpes: " .. env.danios(lobo))
	local h = env.geometra({ nombre = "Sin" })
	exigir(env.usar(h, "GEOMETER_013", nil, v(5, 5)) ~= nil, "sin cruces")
end)

caso("014 Runa de Descomposición: debilita la defensa de la escuela", function(env)
	local g = env.geometra()
	local lobo = env.enemigo(v(8, 0))
	exigir(env.usar(g, "GEOMETER_014", lobo) == nil, "descomposición")
	exigir(env.mods.Defensa(lobo, "Fisico") ~= 0, "no debilitó")
end)

caso("015 Nodo de Traslación: nodo móvil o traslado a un nodo propio", function(env)
	local g = env.geometra()
	exigir(env.usar(g, "GEOMETER_015", nil, v(8, 0)) == nil, "nodo móvil")
	local n = Plano.NodosVivos(env.plano(g))[1]
	exigir(n and n.NodeType == "Movil", "no es móvil")
	-- El nodo móvil sigue al Geómetra.
	g.Raiz.Position = v(0, -20)
	local antes = n.Position
	env.GE.Tick(0.2)
	exigir((n.Position - antes).Magnitude > 0.1, "no se movió")
	-- Traslado: a un nodo propio fijo.
	env.usar(g, "GEOMETER_001", nil, v(15, -20))
	exigir(env.usar(g, "GEOMETER_015", nil, v(15, -20)) == nil, "traslado")
	exigir(#env.movidos == 1 and env.movidos[1].quien == g, "no trasladó")
end)

caso("016 Campo de Paralelismo: campo entre dos paralelas", function(env)
	local g = env.geometra()
	local ami = env.nuevo("Ami", { pos = v(5, 4) })
	for _, p in { v(0, 0), v(10, 0), v(0, 8), v(10, 8) } do
		env.usar(g, "GEOMETER_001", nil, p)
	end
	local P = env.plano(g)
	P.Seleccion = Plano.NodoCerca(P, v(0, 0), 2).NodeId
	env.usar(g, "GEOMETER_004", nil, v(10, 0))
	P.Seleccion = Plano.NodoCerca(P, v(0, 8), 2).NodeId
	env.usar(g, "GEOMETER_004", nil, v(10, 8))
	exigir(env.usar(g, "GEOMETER_016", nil, v(5, 4)) == nil, "paralelismo")
	env.GE.Tick(0.2)
	exigir(env.mods.Recibido(ami, "Fisico") < 1, "el aliado de adentro sin reducción")
	local h = env.geometra({ nombre = "Sin" })
	exigir(env.usar(h, "GEOMETER_016", nil, v(5, 4)) ~= nil, "sin paralelas")
end)

caso("017 Hexágono de Dominio: pulsos de daño dentro", function(env)
	local g = env.geometra()
	local lobo = env.enemigo(v(5, 5))
	env.construir(g, Reglas.PoligonoRegular(v(5, 5), 7, 6, 0))
	exigir(env.usar(g, "GEOMETER_017", nil, v(5, 5)) == nil, "dominio")
	env.GE.Tick(0.2)
	exigir(env.danios(lobo) == 1, "sin pulso")
end)

caso("018 Ruptura del Plano: área en el punto, no atraviesa paredes", function(env)
	local g = env.geometra()
	local lobo = env.enemigo(v(20, 0))
	exigir(env.usar(g, "GEOMETER_018", nil, v(20, 0)) == nil, "ruptura")
	exigir(env.danios(lobo) == 1, "sin daño")
	env.paredes = true
	env.efectos = {}
	env.usar(g, "GEOMETER_018", nil, v(23, 0))
	exigir(env.danios(lobo) == 0, "atravesó una pared")
	env.paredes = false
	exigir(env.usar(g, "GEOMETER_018", nil, v(200, 0)) ~= nil, "lejos")
end)

caso("019 Estasis Poligonal: control por pulso con tope total", function(env)
	local g = env.geometra()
	local lobo = env.enemigo(v(5, 3))
	env.construir(g, TRI)
	exigir(env.usar(g, "GEOMETER_019", nil, v(5, 3)) == nil, "estasis")
	local f = Balance.Fichas.GEOMETER_019
	for _ = 1, f.Campo.Duracion + 2 do
		env.GE.Tick(0.2)
		env.T += f.Campo.Intervalo
	end
	local total = efectosDe(env, lobo, "Inmovilizar") * f.Fisico.Inmovilizar
	exigir(total > 0 and total <= f.Extra.TopeControl, "control total: " .. total)
end)

caso("020 Fortaleza Euclidiana: reducción a la Party cercana", function(env)
	local g = env.geometra()
	local ami = env.nuevo("Ami", { pos = v(5, 0) })
	local lejos = env.nuevo("Lejos", { pos = v(60, 0) })
	exigir(env.usar(g, "GEOMETER_020") == nil, "fortaleza")
	exigir(env.mods.Recibido(ami, "Fisico") < 1, "aliado")
	exigir(env.mods.Recibido(lejos, "Fisico") == 1, "llegó lejos")
end)

caso("021 Refracción de Trayectorias: frena proyectiles hacia la Party, con usos", function(env)
	local g = env.geometra()
	local ami = env.nuevo("Ami", { pos = v(5, 0) })
	local lobo = env.enemigo(v(30, 0))
	exigir(env.usar(g, "GEOMETER_021") == nil, "refracción")
	local n = 0
	for _ = 1, 20 do
		if env.desvio(lobo, ami, {}) then
			n += 1
		end
	end
	exigir(n == Balance.Fichas.GEOMETER_021.Fisico.Desvios, "desvíos: " .. n)
	exigir(not env.desvio(g, ami, {}), "frenó un proyectil propio")
end)

caso("022 Gravedad de los Seis Vértices: atrae (mágica), nunca a un jefe", function(env)
	local g = env.geometra({ arma = "BaculoRoble" })
	local lobo = env.enemigo(v(14, 0))
	local jefe = env.enemigo(v(10, 4))
	jefe.Jefe = true
	env.rapida(g, "Hexagono", v(10, 0), "hex")
	exigir(env.usar(g, "GEOMETER_022", nil, v(10, 0)) == nil, "gravedad")
	env.GE.Tick(0.2)
	local movioLobo, movioJefe = false, false
	for _, m in env.movidos do
		movioLobo = movioLobo or m.quien == lobo
		movioJefe = movioJefe or m.quien == jefe
	end
	exigir(movioLobo and not movioJefe, "atracción")
end)

caso("023 Simetría de Protección: reserva compartida con un aliado", function(env)
	local g = env.geometra()
	local ami = env.nuevo("Ami", { pos = v(5, 0) })
	exigir(env.usar(g, "GEOMETER_023", ami) == nil, "simetría")
	local absorbido = env.mods.Absorber(ami, "Fisico", 50)
	exigir(absorbido > 0, "no absorbió")
	exigir(env.usar(g, "GEOMETER_023", env.nuevo("Ajeno", { party = false })) ~= nil, "fuera de la Party")
	exigir(env.usar(g, "GEOMETER_023", g) ~= nil, "consigo mismo")
end)

caso("023 Simetría: la reserva nunca absorbe más que su total y vence", function(env)
	local g = env.geometra()
	local ami = env.nuevo("Ami", { pos = v(5, 0) })
	exigir(env.usar(g, "GEOMETER_023", ami) == nil, "simetría")
	local total = 0
	for _ = 1, 50 do
		total += env.mods.Absorber(ami, "Fisico", 37)
		total += env.mods.Absorber(g, "Fisico", 41)
	end
	local f = Balance.Fichas.GEOMETER_023.Fisico.Reserva
	local tope = f.Base + f.Factor * 60
	exigir(total > 0 and total <= tope, "absorbió " .. total)
	exigir(env.mods.Absorber(ami, "Fisico", 100) == 0, "la reserva agotada siguió absorbiendo")
	-- Física: no absorbe daño mágico.
	local h = env.geometra({ nombre = "Geo2" })
	local b = env.nuevo("Bea", { pos = v(4, 0) })
	env.usar(h, "GEOMETER_023", b)
	exigir(env.mods.Absorber(b, "Magico", 50) == 0, "la física absorbió magia")
	-- Vence a los 15 s.
	env.T += Balance.Fichas.GEOMETER_023.Duracion + 0.1
	exigir(env.mods.Absorber(b, "Fisico", 50) == 0, "absorbió después de vencer")
end)

caso("023 Simetría: dos Geómetras sobre el mismo aliado, y uno muere", function(env)
	local g1 = env.geometra({ nombre = "G1" })
	local g2 = env.geometra({ nombre = "G2", pos = v(2, 2) })
	local ami = env.nuevo("Ami", { pos = v(5, 0) })
	exigir(env.usar(g1, "GEOMETER_023", ami) == nil, "primera")
	exigir(env.usar(g2, "GEOMETER_023", ami) == nil, "segunda")
	-- El aliado queda en UNA reserva (la última): no se suman.
	local a = env.mods.Absorber(ami, "Fisico", 10)
	exigir(a == 10, "absorción del aliado " .. a)
	-- Muere el primer Geómetra: la reserva del segundo sobre el aliado sigue.
	env.CM.Murio:Fire(g1)
	exigir(env.mods.Absorber(ami, "Fisico", 10) == 10, "la muerte del primero borró la reserva del segundo")
	exigir(env.mods.Absorber(g1, "Fisico", 10) == 0, "el muerto conserva reserva")
end)

caso("024 Aceleración del Continuo: acelera ataques (física) o casteos (mágica)", function(env)
	local g = env.geometra()
	exigir(env.usar(g, "GEOMETER_024") == nil, "aceleración")
	exigir(env.aceleraciones[1][1] == "Ataques", "física")
	env.armar(g, "BaculoRoble")
	env.usar(g, "GEOMETER_024")
	exigir(env.aceleraciones[2][1] == "Casteo", "mágica")
end)

caso("025 Arquitecto del Infinito: más límites (con tope) por un tiempo", function(env)
	local g = env.geometra()
	exigir(env.usar(g, "GEOMETER_025") == nil, "transformación")
	for i = 1, 14 do
		exigir(env.usar(g, "GEOMETER_001", nil, v((i % 5) * 4, math.floor(i / 5) * 4)) == nil, `nodo {i}`)
	end
	exigir(env.nodos(g) == 14, "no amplió el límite")
	env.T += Balance.Fichas.GEOMETER_025.Duracion + 2
	env.GE.Tick(0.2)
	exigir(env.usar(g, "GEOMETER_001", nil, v(-8, -8)) ~= nil, "el límite no volvió")
end)

caso("026 Colapso de las Dimensiones: consume cualquier figura", function(env)
	local g = env.geometra()
	local lobo = env.enemigo(v(5, 3))
	env.construir(g, TRI)
	exigir(env.usar(g, "GEOMETER_026") == nil and env.danios(lobo) == 1, "colapso")
end)

caso("027 Círculo de Ascensión Geométrica: resurrección por el coordinador", function(env)
	local g = env.geometra()
	local ami = env.nuevo("Ami", { pos = v(10, 0) })
	env.rapida(g, "Hexagono", v(10, 0), "hex")
	local ca = env.caida(ami, v(10, 0))
	exigir(env.usar(g, "GEOMETER_027", nil, v(10, 0)) == nil and ca.Revivida == 1, "ascensión")
end)

caso("028 Dominio Absoluto de las Coordenadas: campo circular alrededor", function(env)
	local g = env.geometra()
	local lobo = env.enemigo(v(8, 0))
	local lejos = env.enemigo(v(60, 0))
	exigir(env.usar(g, "GEOMETER_028") == nil, "dominio absoluto")
	env.GE.Tick(0.2)
	exigir(env.danios(lobo) == 1 and env.danios(lejos) == 0, "pulso")
	exigir(efectosDe(env, lobo, "Inmovilizar") + efectosDe(env, lobo, "Aturdir") <= 2, "control")
end)

caso("029 Teorema Final: usa figuras y aristas, con tope por objetivo", function(env)
	local g = env.geometra()
	local lobo = env.enemigo(v(5, 3))
	env.construir(g, TRI)
	exigir(env.usar(g, "GEOMETER_029") == nil, "teorema")
	local n = env.danios(lobo)
	exigir(n >= 1 and n <= Balance.Fichas.GEOMETER_029.Extra.MaxGolpesPorObjetivo, "golpes: " .. n)
	-- Sin construcción: estalla alrededor.
	local h = env.geometra({ nombre = "Sin", pos = v(100, 100) })
	local cerca = env.enemigo(v(103, 100))
	env.usar(h, "GEOMETER_029")
	exigir(env.danios(cerca) == 1, "sin construcción no estalló")
end)

caso("030 El Legado del Geómetra: protege a la Party en las dos escuelas", function(env)
	local g = env.geometra()
	local ami = env.nuevo("Ami", { pos = v(5, 0) })
	exigir(env.usar(g, "GEOMETER_030") == nil, "legado")
	exigir(env.mods.Recibido(ami, "Fisico") < 1 and env.mods.Recibido(ami, "Magico") < 1, "reducciones")
end)

prueba("matriz geómetra: con un arma inválida NINGUNA técnica sale", function()
	con(function(env)
		local g = env.geometra({ arma = "ArcoCorto" })
		local lobo = env.enemigo(v(5, 0))
		local ami = env.nuevo("Ami", { pos = v(3, 0) })
		for _, h in GeometraConfig.Habilidades do
			local objetivo = if h.Objetivo == "Enemigo" then lobo elseif h.Objetivo == "Aliado" then ami else nil
			local m = env.usar(g, h.Id, objetivo, v(5, 0))
			exigir(m ~= nil, h.Id .. " salió con arco")
		end
		exigir(#env.efectos == 0 and #env.escudos == 0 and #env.movidos == 0, "hubo efectos")
		exigir(env.nodos(g) == 0, "hubo nodos")
	end)
end)
