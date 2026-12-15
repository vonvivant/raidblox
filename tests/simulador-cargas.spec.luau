--!nocheck
-- Simulador de cargas lentas (orden del 15/12 18:31, §5) con el coordinador
-- real. El reloj es de la prueba: `tick` avanza el tiempo, despierta a las
-- cargas que esperan y corre el pulso. Invariante en todos los casos: nunca
-- más de una LoadCharacterAsync pendiente por jugador.

local SC = cargar("ServerScriptService/Systems/Pruebas/SimuladorCargas")
local CV = cargar("ReplicatedStorage/Modules/CoordinadorVida")
local RR = cargar("ReplicatedStorage/Modules/ReglasResurreccion")
local CFG = cargar("ReplicatedStorage/Configs/ReaparicionConfig")

local function entorno(studio)
	local env = {
		T = 0,
		studio = studio ~= false,
		dormidos = {},
		conectado = {},
		reales = 0,
		enVueloReal = 0,
		maxReal = 0,
		personaje = {},
		expulsados = 0,
		eventos = {},
	}
	env.sim = SC.Nuevo({
		EsStudio = function()
			return env.studio
		end,
		Ahora = function()
			return env.T
		end,
		Esperar = function()
			table.insert(env.dormidos, coroutine.running())
			coroutine.yield()
		end,
		Conectado = function(j)
			return env.conectado[j] ~= false
		end,
		FisicaPendiente = function(j)
			return env.c:FisicaPendiente(j)
		end,
		EstadoDe = function(j)
			local v = env.c:De(j)
			return if v then v.Estado else "sin registro"
		end,
	})
	-- La «LoadCharacterAsync» de la prueba vuelve en el acto.
	local function real(j)
		env.reales += 1
		env.enVueloReal += 1
		env.maxReal = math.max(env.maxReal, env.enVueloReal)
		local nuevo = { Id = env.reales }
		env.personaje[j] = nuevo
		env.enVueloReal -= 1
		return true, nuevo
	end
	env.c = CV.Nuevo({
		Ahora = function()
			return env.T
		end,
		Lanzar = function(fn)
			local co = coroutine.create(fn)
			assert(coroutine.resume(co))
		end,
		CargarPersonaje = env.sim:Envolver(real),
		Comprobar = function(j, personaje)
			return {
				Conectado = env.conectado[j] ~= false,
				PersonajeEsperado = env.personaje[j] == personaje,
				Combatiente = true,
				Humanoid = true,
				HumanoidVivo = true,
				DelPersonaje = true,
				InstanciaCorrecta = true,
			}
		end,
		Publicar = function() end,
		Politica = function()
			return nil
		end,
		Registrar = function(evento, datos)
			env.eventos[evento] = (env.eventos[evento] or 0) + 1
			local j = datos.Jugador
			datos.Jugador = nil
			env.sim:Observar(evento, datos, j)
		end,
		SesionIrrecuperable = function()
			env.expulsados += 1
		end,
	}, CFG)
	function env.tick(dt)
		local hasta = env.T + dt
		while env.T < hasta do
			env.T = math.min(hasta, env.T + 0.5)
			local d = env.dormidos
			env.dormidos = {}
			for _, co in d do
				assert(coroutine.resume(co))
			end
			env.c:Pulso()
		end
	end
	function env.entrar(j)
		env.c:Registrar(j)
		env.c:PerfilListo(j)
		exigir(env.c:De(j).Estado == "Vivo", "no apareció")
	end
	function env.eventosDe(j)
		local lista = {}
		for _, e in env.sim.Registro[j] or {} do
			table.insert(lista, e.Evento)
		end
		return lista
	end
	function env.indice(j, evento)
		for i, e in env.eventosDe(j) do
			if e == evento then
				return i
			end
		end
		return nil
	end
	return env
end

prueba("simulador: fuera de Studio no se puede programar ni altera la carga", function()
	local e = entorno(false)
	local ok, motivo = e.sim:Programar("A", "Colgada", 0, 1)
	exigir(not ok and motivo == "SoloStudio", "se programó fuera de Studio")
	-- Aun con un escenario metido a mano, la envoltura llama directo a la real.
	e.sim.Programados.A = { Modo = "Colgada", Segundos = 0, Veces = 5 }
	e.sim.Observados.A = true
	e.entrar("A")
	exigir(e.reales == 1 and #e.dormidos == 0, "esperó o no llamó a la carga real")
	exigir(e.sim.Registro.A == nil and e.sim.MaxSimultaneas == 0, "anotó fuera de Studio")
	exigir(not e.sim:Liberar("A"), "liberó fuera de Studio")
	exigir(e.sim.Programados.A.Veces == 5, "consumió un escenario fuera de Studio")
end)

prueba("simulador: valida lo que se le programa", function()
	local e = entorno()
	for _, caso in
		{
			{ "Volar", 1, 1, "Modo" },
			{ "Retraso", 0 / 0, 1, "Segundos" },
			{ "Retraso", -1, 1, "Segundos" },
			{ "Retraso", 601, 1, "Segundos" },
			{ "Retraso", 5, 0, "Veces" },
			{ "Retraso", 5, 21, "Veces" },
			{ 5, 5, 1, "Modo" },
		}
	do
		local ok, motivo = e.sim:Programar("A", caso[1], caso[2], caso[3])
		exigir(not ok and motivo == caso[4], `aceptó {tostring(caso[1])} {tostring(caso[2])} {tostring(caso[3])}`)
	end
	exigir(e.sim.Programados.A == nil, "quedó algo programado")
end)

prueba("simulador: cargas de 10, 26, 49, 51 y 80 s con una sola física por jugador", function()
	for _, s in { 10, 26, 49, 51, 80 } do
		local e = entorno()
		e.entrar("A")
		e.c:Morir("A", e.personaje.A, e.personaje.A, RR.Nueva("D1", "A", Vector3.zero, 0, "I1"))
		exigir(e.sim:Programar("A", "Retraso", s, 1), "programar")
		exigir(e.c:Forzar("A"), "forzar")
		-- Durante toda la espera, nada se superpone.
		for _ = 1, 3 do
			e.tick(s / 4)
			local ok, motivo = e.c:Forzar("A")
			exigir(not ok and motivo == "Ocupado", `aceptó otra carga a los {e.T} s de {s}`)
		end
		e.tick(s / 4 + 1)
		exigir(e.c:De("A").Estado == "Vivo", `no terminó la carga de {s} s`)
		exigir(e.sim.MaxSimultaneas == 1 and e.maxReal == 1, `dos cargas físicas con {s} s`)
		exigir(e.reales == 2, "llamadas reales")
		local vencio = s >= CFG.TimeoutCarga
		exigir((e.eventos.TimeoutLogico or 0) == (if vencio then 1 else 0), `timeout lógico con {s} s`)
		exigir((e.eventos.Reconciliada or 0) == (if vencio then 1 else 0), `reconciliación con {s} s`)
		exigir(e.expulsados == 0, "expulsó antes de 90 s")
		local informe = e.sim:Informe("A")
		exigir(informe.MaxSimultaneas == 1, "informe: máximo simultáneo")
		exigir(string.find(informe.Lineas[#informe.Lineas], "Vivo", 1, true) ~= nil, "informe: estado final")
	end
end)

prueba("simulador: el registro muestra timeout, bloqueo vigente, rechazo, fin y reconciliación en orden", function()
	local e = entorno()
	e.entrar("A")
	e.sim:Programar("A", "Retraso", 30, 1) -- resultado tardío
	e.c:Forzar("A")
	e.tick(CFG.TimeoutCarga + 1)
	e.c:Forzar("A") -- rechazada
	e.tick(10)
	local orden = {
		"EscenarioProgramado",
		"OperacionLogicaIniciada",
		"CargaFisicaIniciada",
		"InvocacionFisicaInicio",
		"BloqueoFisicoVigente",
		"TimeoutLogico",
		"CargaRechazada",
		"InvocacionFisicaFin",
		"CargaFisicaFinalizada",
		"Reconciliada",
	}
	local ultimo = 0
	for _, ev in orden do
		local i = nil
		for k, nombre in e.eventosDe("A") do
			if k > ultimo and nombre == ev then
				i = k
				break
			end
		end
		exigir(i ~= nil, `falta {ev} (o está fuera de orden)`)
		ultimo = i
	end
	for _, entrada in e.sim.Registro.A do
		if entrada.Evento == "BloqueoFisicoVigente" then
			exigir(entrada.Datos.Pendiente == true, "el bloqueo físico se soltó durante la espera")
		end
	end
	exigir(e.c:De("A").Estado == "Vivo", "estado final")
end)

prueba("simulador: más de 90 s pide recuperar la sesión una vez y sin otra carga encima", function()
	local e = entorno()
	e.entrar("A")
	e.sim:Programar("A", "Retraso", 95, 1)
	e.c:Forzar("A")
	e.tick(CFG.CargaIrrecuperable + 0.5)
	exigir(e.expulsados == 1, "no se pidió recuperar la sesión")
	e.tick(3)
	exigir(e.expulsados == 1, "se pidió dos veces")
	exigir(e.c:FisicaPendiente("A"), "se soltó el bloqueo")
	e.tick(3)
	exigir(not e.c:FisicaPendiente("A") and e.sim.MaxSimultaneas == 1 and e.reales == 2, "superposición")
end)

prueba("simulador: una carga colgada no termina hasta que se la libera", function()
	local e = entorno()
	e.entrar("A")
	e.sim:Programar("A", "Colgada", 0, 1)
	e.c:Forzar("A")
	e.tick(200)
	exigir(e.c:FisicaPendiente("A") and e.reales == 1, "la colgada terminó sola o llamó a Roblox")
	exigir(e.expulsados == 1, "expulsiones de la colgada")
	e.sim:Liberar("A")
	e.tick(1)
	exigir(not e.c:FisicaPendiente("A") and e.reales == 2, "no volvió al liberarla")
	exigir(e.sim.MaxSimultaneas == 1, "superposición")
end)

prueba("simulador: excepción controlada y falla simulada no dejan nada colgado", function()
	for _, modo in { "Excepcion", "Falla" } do
		local e = entorno()
		e.entrar("A")
		e.c:Morir("A", e.personaje.A, e.personaje.A, RR.Nueva("D1", "A", Vector3.zero, 0, "I1"))
		e.sim:Programar("A", modo, 0, 1)
		local ok = e.c:Forzar("A")
		exigir(ok, "no arrancó")
		exigir(not e.c:FisicaPendiente("A") and (e.sim.EnVuelo.A or 0) == 0, `{modo}: quedó en vuelo`)
		exigir(e.c:De("A").Estado == "Caido" and e.reales == 1, `{modo}: llamó a Roblox o no falló`)
		exigir(e.eventos.CargaFallida == 1, `{modo}: sin resultado`)
		e.tick(CFG.Recuperacion + 0.5)
		exigir(e.c:De("A").Estado == "Vivo", `{modo}: no se recuperó`)
	end
end)

prueba("simulador: dos solicitudes concurrentes sobre el mismo jugador", function()
	local e = entorno()
	e.entrar("A")
	e.sim:Programar("A", "Retraso", 10, 1)
	local ok1 = e.c:Forzar("A")
	local ok2, m2 = e.c:Forzar("A")
	local ok3, m3 = e.c:Voluntaria("A")
	exigir(ok1 and not ok2 and m2 == "Ocupado" and not ok3, `concurrentes: {tostring(m2)} {tostring(m3)}`)
	e.tick(11)
	exigir(e.sim.MaxSimultaneas == 1 and e.reales == 2, "dos cargas físicas")
	exigir(e.c.Metricas.CargasRechazadas >= 1, "rechazo sin contar")
end)

prueba("simulador: el escenario dura las cargas pedidas y después todo es normal", function()
	local e = entorno()
	e.entrar("A")
	e.sim:Programar("A", "Retraso", 5, 2)
	for _ = 1, 2 do
		e.c:Forzar("A")
		exigir(#e.dormidos == 1, "no esperó")
		e.tick(6)
	end
	e.c:Forzar("A")
	exigir(#e.dormidos == 0 and e.c:De("A").Estado == "Vivo", "la tercera también esperó")
end)

prueba("simulador: desconectarse durante una colgada termina sin llamar a Roblox y no retiene nada", function()
	local e = entorno()
	e.entrar("A")
	e.sim:Programar("A", "Colgada", 0, 1)
	e.c:Forzar("A")
	e.conectado.A = false
	e.c:Olvidar("A")
	e.sim:Olvidar("A")
	e.tick(1)
	exigir(e.reales == 1, "llamó a Roblox con el jugador afuera")
	exigir(e.sim.Registro.A == nil and e.sim.Programados.A == nil and e.sim.EnVuelo.A == nil, "retuvo al jugador")
end)

prueba("simulador: Apagar libera la colgada en curso y deja de observar", function()
	local e = entorno()
	e.entrar("A")
	e.sim:Programar("A", "Colgada", 0, 3)
	e.c:Forzar("A")
	e.sim:Apagar(nil)
	e.tick(1)
	exigir(not e.c:FisicaPendiente("A") and e.sim.Programados.A == nil, "Apagar no liberó")
	local antes = #(e.sim.Registro.A or {})
	e.c:Forzar("A")
	exigir(#(e.sim.Registro.A or {}) == antes, "siguió observando")
end)

prueba("simulador: su contador independiente detecta una superposición si la hubiera", function()
	-- Sin coordinador: dos llamadas envueltas a la vez sobre el mismo jugador.
	local e = entorno()
	local envuelta = e.sim:Envolver(function()
		return true, {}
	end)
	e.sim:Programar("A", "Retraso", 5, 2)
	for _ = 1, 2 do
		local co = coroutine.create(envuelta)
		assert(coroutine.resume(co, "A"))
	end
	exigir(e.sim.MaxSimultaneas == 2 and e.sim:Informe("A").MaxSimultaneas == 2, "no vio dos cargas a la vez")
	e.tick(6)
	exigir((e.sim.EnVuelo.A or 0) == 0, "quedaron en vuelo")
end)
