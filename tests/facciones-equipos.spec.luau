--!nocheck
-- FaccionesManager REAL con dobles de Roblox (Teams, Players, Instance) y del
-- perfil: los tres equipos de facción, el reflejo de la facción en
-- Player.Team, y el préstamo a la Guerra (Reclamar/Soltar) que devuelve al
-- jugador a su facción en vez de dejarlo sin equipo (riesgo R2 del plan).

local RUTA_FM = "ServerScriptService/Systems/FaccionesManager"
local RUTAS_DOBLES = {
	DM = "ServerScriptService/Systems/DataManager",
	BM = "ServerScriptService/Systems/BandoManager",
}

local function senal()
	local s = { fns = {} }
	function s:Connect(fn)
		table.insert(self.fns, fn)
	end
	function s:Fire(...)
		for _, fn in self.fns do
			fn(...)
		end
	end
	return s
end

local function equipoDoble(nombre)
	local t = { Name = nombre, ClassName = "Team", AutoAssignable = true, TeamColor = nil, Parent = nil }
	function t:IsA(c)
		return c == "Team"
	end
	return t
end

local function entorno(previos)
	local env = { perfiles = {}, creados = 0 }
	local guardado = {}
	for _, ruta in RUTAS_DOBLES do
		guardado[ruta] = CACHE[ruta]
	end
	guardado[RUTA_FM] = CACHE[RUTA_FM]
	local servicios = { Players = SERVICIOS.Players, Teams = SERVICIOS.Teams }
	local dobles = { Instance = DOBLES.Instance }

	local hijos = {}
	for _, t in previos or {} do
		hijos[t.Name] = t
	end
	env.teams = {
		FindFirstChild = function(_, n)
			return hijos[n]
		end,
		hijos = hijos,
	}
	DOBLES.Instance = {
		new = function(clase)
			assert(clase == "Team", "solo se esperaban Team")
			env.creados += 1
			local t = equipoDoble("")
			return setmetatable({}, {
				__index = t,
				__newindex = function(proxy, k, v)
					t[k] = v
					if k == "Parent" and v == env.teams then
						hijos[t.Name] = proxy
					end
				end,
			})
		end,
	}
	local quitar = senal()
	env.jugadores = {}
	SERVICIOS.Players = {
		PlayerRemoving = quitar,
		GetPlayers = function()
			return env.jugadores
		end,
	}
	env.quitar = quitar
	SERVICIOS.Teams = env.teams

	local DM = { PerfilCargado = senal(), DatosCambiados = senal() }
	function DM.GetData(p)
		return env.perfiles[p]
	end
	local BM = {}
	function BM.De(p)
		local d = env.perfiles[p]
		return if d then d.Faccion else "Neutral"
	end
	env.DM = DM

	CACHE[RUTAS_DOBLES.DM] = DM
	CACHE[RUTAS_DOBLES.BM] = BM
	CACHE[RUTA_FM] = nil
	env.FM = cargar(RUTA_FM)
	env.FM.Init()

	function env.cerrar()
		for ruta, v in guardado do
			CACHE[ruta] = v
		end
		SERVICIOS.Players, SERVICIOS.Teams = servicios.Players, servicios.Teams
		DOBLES.Instance = dobles.Instance
	end
	function env.jugador(faccion)
		local p = { Name = "J" .. tostring(#env.jugadores + 1), Team = nil, Neutral = true, Parent = SERVICIOS.Players }
		table.insert(env.jugadores, p)
		if faccion then
			env.perfiles[p] = { Faccion = faccion }
		end
		return p
	end
	function env.cargar(p, faccion)
		env.perfiles[p] = { Faccion = faccion }
		DM.PerfilCargado:Fire(p, env.perfiles[p])
	end
	function env.cambiar(p, faccion)
		env.perfiles[p].Faccion = faccion
		DM.DatosCambiados:Fire(p, "Faccion")
	end
	return env
end

local function con(previos, fn)
	local env = entorno(previos)
	local ok, err = pcall(fn, env)
	env.cerrar()
	if not ok then
		error(err, 0)
	end
end

prueba("equipos de facción: crea los tres con sus colores y sin autoasignar", function()
	con(nil, function(env)
		exigir(env.creados == 3, `creó {env.creados}`)
		for nombre, color in { Neutral = "White", Rojo = "Really red", Azul = "Really blue" } do
			local t = env.teams.hijos[nombre]
			exigir(t ~= nil, `falta {nombre}`)
			exigir(t.TeamColor and t.TeamColor.Name == color, `{nombre}: color {t.TeamColor and t.TeamColor.Name}`)
			exigir(t.AutoAssignable == false, `{nombre} se autoasigna`)
			exigir(env.FM.EquipoDe(nombre) == t, `EquipoDe({nombre}) no es el del servicio`)
		end
	end)
end)

prueba("equipos de facción: si ya existen (hechos a mano) los usa y corrige", function()
	local previo = equipoDoble("Rojo")
	previo.TeamColor = BrickColor.new("Bright red")
	con({ previo }, function(env)
		exigir(env.creados == 2, `creó {env.creados}, tenía que crear 2`)
		exigir(env.FM.EquipoDe("Rojo") == previo, "no usó el equipo que ya estaba")
		exigir(previo.TeamColor.Name == "Really red" and previo.AutoAssignable == false, "no lo corrigió")
	end)
end)

prueba("equipos de facción: al cargar el perfil va al equipo de su facción", function()
	con(nil, function(env)
		for _, f in { "Neutral", "Rojo", "Azul" } do
			local p = env.jugador()
			exigir(p.Team == nil, "tenía equipo antes del perfil")
			env.cargar(p, f)
			exigir(p.Team == env.FM.EquipoDe(f), `{f}: quedó en {p.Team and p.Team.Name}`)
			exigir(p.Neutral == false, "Player.Neutral siguió en true")
		end
	end)
end)

prueba("equipos de facción: sin perfil no lo toca", function()
	con(nil, function(env)
		local p = env.jugador()
		env.FM.Restaurar(p)
		exigir(p.Team == nil, "le puso equipo sin saber la facción")
	end)
end)

prueba("equipos de facción: cambiar de bando cambia de equipo", function()
	con(nil, function(env)
		local p = env.jugador()
		env.cargar(p, "Neutral")
		env.cambiar(p, "Azul")
		exigir(p.Team == env.FM.EquipoDe("Azul"), "no pasó a Azul")
		env.cambiar(p, "Neutral")
		exigir(p.Team == env.FM.EquipoDe("Neutral"), "no volvió a Neutral")
	end)
end)

prueba("equipos de facción: la Guerra lo toma prestado y al soltarlo vuelve a su facción", function()
	con(nil, function(env)
		local p = env.jugador()
		env.cargar(p, "Rojo")
		local reino = { Name = "Reino Rojo" }
		env.FM.Reclamar(p, "Guerra")
		p.Team = reino
		-- Mientras juega, ni la carga del perfil ni un cambio de bando lo sacan.
		env.DM.PerfilCargado:Fire(p, env.perfiles[p])
		env.cambiar(p, "Azul")
		exigir(p.Team == reino, "le sacaron el equipo de la Guerra")
		exigir(env.FM.Reclamado(p) == "Guerra", "no figura reclamado")
		-- Al salir de la Guerra, a su facción (la de ahora), no sin equipo.
		env.FM.Soltar(p)
		exigir(p.Team == env.FM.EquipoDe("Azul"), `quedó en {p.Team and p.Team.Name}`)
		exigir(env.FM.Reclamado(p) == nil, "siguió reclamado")
	end)
end)

prueba("equipos de facción: al irse se olvida el préstamo", function()
	con(nil, function(env)
		local p = env.jugador()
		env.cargar(p, "Neutral")
		env.FM.Reclamar(p, "Guerra")
		env.quitar:Fire(p)
		exigir(env.FM.Reclamado(p) == nil, "quedó reclamado después de irse")
	end)
end)
