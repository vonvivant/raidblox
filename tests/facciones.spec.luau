--!nocheck
-- La tabla de hostilidad entre facciones, congelada ANTES del renombre
-- Violeta → Neutral y de los equipos de facción (docs/plan-migracion-neutral.md
-- §4). Ejecuta el BandoManager REAL con dobles de sus dependencias: perfil
-- (DataManager), red, etiquetas de zona PvP y jugadores con atributos y Team.
--
-- Si el renombre o los Team mueven una regla de PvP, esto falla. La única línea
-- que cambia con el renombre es la constante NEUTRAL.

local NEUTRAL = "Violeta"

local RUTA_BM = "ServerScriptService/Systems/BandoManager"
local RUTAS_DOBLES = {
	DM = "ServerScriptService/Systems/DataManager",
	NB = "ReplicatedStorage/Modules/NetworkBridge",
	PR = "ReplicatedStorage/Modules/Pruebas",
}

local function entorno()
	local env = { avisos = {}, perfiles = {}, handlers = {} }
	local guardado = {}
	for _, ruta in RUTAS_DOBLES do
		guardado[ruta] = CACHE[ruta]
	end
	guardado[RUTA_BM] = CACHE[RUTA_BM]
	local servicios = { CollectionService = SERVICIOS.CollectionService, Workspace = SERVICIOS.Workspace }

	-- Las zonas PvP de la prueba se deciden por jugador con el atributo
	-- `QA_PvP` en vez de partes etiquetadas: dentroDe() necesita CFrame real.
	SERVICIOS.CollectionService = {
		GetTagged = function()
			return {}
		end,
		AddTag = function() end,
	}
	SERVICIOS.Workspace = {
		GetServerTimeNow = function()
			return 1000
		end,
	}

	local DM = {}
	function DM.GetData(p)
		return env.perfiles[p]
	end
	function DM.SetFaccion(p, f)
		local d = env.perfiles[p]
		if not d then
			return false
		end
		d.Faccion = f
		return true
	end
	function DM.SetCooldownLargo(p, clave, hasta)
		local d = env.perfiles[p]
		d.CooldownsLargos = d.CooldownsLargos or {}
		d.CooldownsLargos[clave] = hasta
	end

	local NB = {
		Server = {
			FireClient = function(nombre, p, texto)
				table.insert(env.avisos, { nombre, p, texto })
			end,
			OnInvoke = function(nombre, fn)
				env.handlers[nombre] = fn
			end,
		},
		Ok = function(v)
			return { Ok = true, Data = v }
		end,
		Fail = function(c)
			return { Ok = false, Code = c }
		end,
		Guard = {
			OneOf = function(v, permitidos)
				if type(v) ~= "string" or permitidos[v] == nil then
					return nil
				end
				return v
			end,
		},
	}
	local PR = {
		Activas = function()
			return false
		end,
	}

	CACHE[RUTAS_DOBLES.DM] = DM
	CACHE[RUTAS_DOBLES.NB] = NB
	CACHE[RUTAS_DOBLES.PR] = PR
	CACHE[RUTA_BM] = nil
	env.BM = cargar(RUTA_BM)
	env.BM.Init(nil)

	-- En zona PvP, según el atributo de la prueba. La zona de ZoneConfig es nil
	-- (Init(nil)) y la Guerra se marca con EnGuerra, como en el juego.
	local enZonaReal = env.BM.EnZonaPvP
	env.BM.EnZonaPvP = function(p)
		if p:GetAttribute("QA_PvP") == true then
			return true
		end
		return enZonaReal(p)
	end

	function env.cerrar()
		for ruta, v in guardado do
			CACHE[ruta] = v
		end
		SERVICIOS.CollectionService, SERVICIOS.Workspace = servicios.CollectionService, servicios.Workspace
	end

	function env.jugador(faccion, opciones)
		opciones = opciones or {}
		local attrs = { QA_PvP = opciones.pvp, EnGuerra = opciones.guerra }
		local p = {
			Name = "J" .. tostring(#env.avisos) .. faccion,
			Team = opciones.team,
			Character = nil,
			GetAttribute = function(_, k)
				return attrs[k]
			end,
		}
		env.perfiles[p] = { Faccion = faccion }
		return p
	end

	return env
end

local function con(fn)
	local env = entorno()
	local ok, err = pcall(fn, env)
	env.cerrar()
	if not ok then
		error(err, 0)
	end
end

-- atacante, objetivo, en zona PvP, en Guerra con el mismo equipo → ¿puede atacar?
local TABLA = {
	{ "Rojo", "Azul", true, false, true },
	{ "Rojo", "Azul", false, false, false },
	{ "Rojo", "Rojo", true, false, false },
	{ "Rojo", NEUTRAL, true, false, false },
	{ NEUTRAL, "Rojo", true, false, true },
	{ NEUTRAL, "Azul", true, false, true },
	{ NEUTRAL, NEUTRAL, true, false, false },
	{ "Rojo", "Azul", true, true, false },
	{ NEUTRAL, "Rojo", true, true, false },
}

prueba("facciones: la tabla de hostilidad de PuedeAtacar", function()
	for _, fila in TABLA do
		con(function(env)
			local atacante, objetivo, pvp, mismoEquipo, esperado = fila[1], fila[2], fila[3], fila[4], fila[5]
			local equipo = if mismoEquipo then { Name = "Reino" } else nil
			local a = env.jugador(atacante, { pvp = pvp, guerra = mismoEquipo or nil, team = equipo })
			local b = env.jugador(objetivo, { pvp = pvp, guerra = mismoEquipo or nil, team = equipo })
			local caso = `{atacante} → {objetivo} (pvp {tostring(pvp)}, mismo equipo {tostring(mismoEquipo)})`
			exigir(env.BM.PuedeAtacar(a, b) == esperado, `{caso}: esperaba {tostring(esperado)}`)
		end)
	end
end)

prueba("facciones: en la Guerra decide el equipo, y sin equipo no hay compañeros", function()
	con(function(env)
		local azul, rojo = { Name = "Reino Azul" }, { Name = "Reino Rojo" }
		-- Equipos distintos de la Guerra: se pueden atacar.
		local a = env.jugador("Rojo", { pvp = true, guerra = true, team = rojo })
		local b = env.jugador("Azul", { pvp = true, guerra = true, team = azul })
		exigir(env.BM.PuedeAtacar(a, b) == true, "equipos distintos de la Guerra no se pudieron atacar")
		-- Un neutral en otro equipo de la Guerra también.
		local c = env.jugador(NEUTRAL, { pvp = true, guerra = true, team = azul })
		exigir(env.BM.PuedeAtacar(c, a) == true, "el neutral del otro reino no pudo atacar")
		-- Sin equipo (nil == nil) no son compañeros: ese `~= nil` es el riesgo R1.
		local d = env.jugador("Rojo", { pvp = true, guerra = true })
		local e = env.jugador("Azul", { pvp = true, guerra = true })
		exigir(env.BM.PuedeAtacar(d, e) == true, "dos sin equipo en la Guerra quedaron como compañeros")
	end)
end)

prueba("facciones: los dos tienen que estar en zona PvP", function()
	con(function(env)
		local a = env.jugador("Rojo", { pvp = true })
		local b = env.jugador("Azul", { pvp = false })
		exigir(env.BM.PuedeAtacar(a, b) == false, "atacó a alguien fuera de la zona")
		exigir(env.BM.PuedeAtacar(b, a) == false, "atacó desde fuera de la zona")
		exigir(env.BM.SonHostiles(a, b) == false and env.BM.SonHostiles(b, a) == false, "hostiles con uno afuera")
	end)
end)

prueba("facciones: nadie se ataca a sí mismo", function()
	con(function(env)
		local a = env.jugador("Rojo", { pvp = true })
		exigir(env.BM.PuedeAtacar(a, a) == false, "se pudo atacar a sí mismo")
	end)
end)

prueba("facciones: SonHostiles es simétrica y solo Rojo contra Azul en zona PvP", function()
	for _, f1 in { "Rojo", "Azul", NEUTRAL } do
		for _, f2 in { "Rojo", "Azul", NEUTRAL } do
			for _, pvp in { true, false } do
				con(function(env)
					local a = env.jugador(f1, { pvp = pvp })
					local b = env.jugador(f2, { pvp = pvp })
					local ab, ba = env.BM.SonHostiles(a, b), env.BM.SonHostiles(b, a)
					exigir(ab == ba, `no simétrica: {f1}/{f2}`)
					local esperado = pvp and f1 ~= NEUTRAL and f2 ~= NEUTRAL and f1 ~= f2
					exigir(ab == esperado, `{f1}/{f2} pvp {tostring(pvp)}: esperaba {tostring(esperado)}`)
				end)
			end
		end
	end
end)

prueba("facciones: un equipo compartido fuera de la Guerra no cambia nada", function()
	-- Con equipos de facción, Player.Team deja de ser nil para todos (riesgo R1
	-- del plan). Fuera de la Guerra, el equipo no decide la hostilidad.
	con(function(env)
		local equipo = { Name = "Comun" }
		local a = env.jugador("Rojo", { pvp = true, team = equipo })
		local b = env.jugador("Azul", { pvp = true, team = equipo })
		exigir(env.BM.PuedeAtacar(a, b) == true, "el equipo compartido frenó un Rojo contra Azul fuera de la Guerra")
		local c = env.jugador(NEUTRAL, { pvp = true, team = equipo })
		exigir(env.BM.PuedeAtacar(c, a) == true, "el equipo compartido frenó al neutral fuera de la Guerra")
	end)
end)

prueba("facciones: el neutral que ataca toma el bando contrario al de su víctima", function()
	for _, caso in { { "Rojo", "Azul" }, { "Azul", "Rojo" } } do
		con(function(env)
			local a = env.jugador(NEUTRAL, { pvp = true })
			local b = env.jugador(caso[1], { pvp = true })
			env.BM.AlAtacar(a, b)
			exigir(env.BM.De(a) == caso[2], `atacó a {caso[1]} y quedó {env.BM.De(a)}`)
		end)
	end
	con(function(env)
		local a = env.jugador("Rojo", { pvp = true })
		local b = env.jugador("Azul", { pvp = true })
		env.BM.AlAtacar(a, b)
		exigir(env.BM.De(a) == "Rojo", "un Rojo cambió de bando al atacar")
	end)
end)

prueba("facciones: solo el neutral se une a un reino de la Guerra", function()
	con(function(env)
		local a = env.jugador(NEUTRAL)
		exigir(env.BM.Unirse(a, "Azul") == true and env.BM.De(a) == "Azul", "el neutral no se unió")
		local b = env.jugador("Rojo")
		exigir(env.BM.Unirse(b, "Azul") == false and env.BM.De(b) == "Rojo", "un Rojo se pasó de reino")
		local c = env.jugador(NEUTRAL)
		exigir(env.BM.Unirse(c, NEUTRAL) == false, "unirse al neutral cuenta como reino")
	end)
end)

prueba("facciones: el panel solo acepta las tres facciones", function()
	con(function(env)
		local a = env.jugador("Rojo")
		local elegir = env.handlers.BandoElegir
		exigir(elegir(a, "Verde").Ok == false, "aceptó Verde")
		exigir(elegir(a, 3).Ok == false, "aceptó un número")
		exigir(elegir(a, NEUTRAL).Ok == true and env.BM.De(a) == NEUTRAL, "no aceptó el neutral")
	end)
end)

prueba("facciones: sin perfil cargado, el jugador cuenta como neutral", function()
	con(function(env)
		local a = env.jugador("Rojo")
		env.perfiles[a] = nil
		exigir(env.BM.De(a) == NEUTRAL, "sin perfil no es neutral")
	end)
end)
