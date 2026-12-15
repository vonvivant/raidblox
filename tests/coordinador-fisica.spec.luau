--!nocheck
-- Single-flight físico de LoadCharacterAsync (orden del 15/12, §4). Cada
-- llamada «cede el hilo» y la prueba decide cuándo vuelve (o si no vuelve
-- nunca, o si lanza un error). En TODOS los escenarios se comprueba:
--
--     maximoLoadCharacterAsyncSimultaneosPorJugador == 1
--
-- aunque la operación lógica venza, quede obsoleta o se pidan otras cargas
-- encima, y aun con cargas que tardan mucho más de 2 × TimeoutCarga.

local CV = cargar("ReplicatedStorage/Modules/CoordinadorVida")
local RR = cargar("ReplicatedStorage/Modules/ReglasResurreccion")
local CFG = cargar("ReplicatedStorage/Configs/ReaparicionConfig")

local function entorno()
	local env = {
		T = 0,
		pendientes = {},
		enVuelo = {},
		maxPorJugador = 0,
		llamadas = 0,
		personaje = {},
		eventos = {},
		irrecuperables = 0,
		fallaComprobar = false,
		vivoAlComprobar = true,
		comprobarEspera = false,
		comprobaciones = {},
		publicarFalla = {},
	}
	env.deps = {
		Ahora = function()
			return env.T
		end,
		Lanzar = function(fn)
			local co = coroutine.create(fn)
			local ok, err = coroutine.resume(co)
			assert(ok, err)
		end,
		CargarPersonaje = function(j)
			env.enVuelo[j] = (env.enVuelo[j] or 0) + 1
			env.maxPorJugador = math.max(env.maxPorJugador, env.enVuelo[j])
			env.llamadas += 1
			local nuevo = { Id = env.llamadas, Jugador = j }
			table.insert(env.pendientes, { co = coroutine.running(), j = j, personaje = nuevo })
			local resultado = coroutine.yield()
			env.enVuelo[j] -= 1
			if resultado == "error" then
				error("LoadCharacterAsync falló")
			end
			if resultado then
				env.personaje[j] = nuevo -- Roblox reemplazó el personaje
				return true, nuevo
			end
			return false, nil
		end,
		Comprobar = function(j, personaje)
			if env.fallaComprobar then
				error("falla durante la comprobación")
			end
			if env.comprobarEspera then
				table.insert(env.comprobaciones, coroutine.running())
				coroutine.yield()
			end
			return {
				Conectado = true,
				PersonajeEsperado = env.personaje[j] == personaje,
				Combatiente = true,
				Humanoid = true,
				HumanoidVivo = env.vivoAlComprobar,
				DelPersonaje = true,
				InstanciaCorrecta = true,
			}
		end,
		Publicar = function(j)
			if env.publicarFalla[j] then
				error("falla al publicar")
			end
		end,
		Politica = function()
			return nil
		end,
		Registrar = function(evento)
			env.eventos[evento] = (env.eventos[evento] or 0) + 1
		end,
		SesionIrrecuperable = function()
			env.irrecuperables += 1
		end,
	}
	env.c = CV.Nuevo(env.deps, CFG)
	-- Devuelve la carga pendiente más vieja (true, false o "error").
	function env.volver(resultado, j)
		for i, p in env.pendientes do
			if j == nil or p.j == j then
				table.remove(env.pendientes, i)
				local ok, err = coroutine.resume(p.co, resultado)
				assert(ok, err)
				return p
			end
		end
		error("no hay carga pendiente")
	end
	function env.volverTodas(resultado)
		while #env.pendientes > 0 do
			env.volver(resultado)
		end
	end
	function env.entrar(j)
		env.c:Registrar(j)
		env.c:PerfilListo(j)
		env.volver(true, j)
		exigir(env.c:De(j).Estado == "Vivo", `{j} no apareció`)
	end
	function env.matar(j)
		local caida = RR.Nueva(`D-{j}-{env.T}`, j, Vector3.zero, env.T, "I1")
		local p = env.personaje[j]
		exigir(env.c:Morir(j, p, p, caida), `{j} no murió`)
		return caida
	end
	-- Avanza el reloj de a medio segundo con pulsos (como el servidor).
	function env.avanzar(hasta)
		while env.T < hasta do
			env.T = math.min(hasta, env.T + 0.5)
			env.c:Pulso()
		end
	end
	function env.op()
		local r = { fin = 0, ok = nil, restaurado = 0 }
		return {
			Restaurar = function()
				r.restaurado += 1
			end,
			AlTerminar = function(ok, motivo)
				r.fin += 1
				r.ok = ok
				r.motivo = motivo
			end,
		},
			r
	end
	function env.invariante()
		exigir(env.maxPorJugador == 1, `{env.maxPorJugador} LoadCharacterAsync simultáneas para un jugador`)
		exigir(env.c.Metricas.ViolacionesInvariante == 0, "el coordinador registró una violación")
	end
	return env
end

-- Un revive en curso que se cuelga `segundos` y después vuelve bien.
local function reviveColgado(segundos)
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	RR.Reservar(c, "token-paladin1", "P", 0, 5)
	local opts, r = e.op()
	exigir(e.c:Revivir("C", c, "token-paladin1", opts), "no arrancó")
	e.avanzar(segundos)
	-- Durante todo ese tiempo, nadie pudo empezar otra.
	exigir(#e.pendientes == 1 and e.llamadas == 2, `{e.llamadas} llamadas en {segundos} s`)
	exigir(r.fin == 1 and r.ok == false and r.motivo == "Tiempo", "el que pidió no se enteró del vencimiento")
	exigir(e.c:FisicaPendiente("C"), "la física se soltó por tiempo")
	e.volver(true)
	exigir(r.fin == 1 and r.restaurado == 0, "la vieja confirmó o restauró")
	exigir(c.Estado == "Invalida", "consumió la muerte")
	exigir(e.c:De("C").Estado == "Vivo", "no reconcilió el personaje que creó Roblox")
	exigir(not e.c:FisicaPendiente("C"), "la física no se soltó al volver")
	e.invariante()
	return e
end

prueba("física 1-3: cargas de 26, 49 y 51 s no se superponen", function()
	for _, s in { 26, 49, 51 } do
		reviveColgado(s)
	end
	local e = reviveColgado(CFG.TimeoutCarga * 2 + 30)
	exigir(e.c.Metricas.Vencidas == 1 and e.c.Metricas.Reconciliadas == 1, "métricas")
end)

prueba("física 4: una carga que no vuelve nunca no habilita otra; se recupera la sesión una vez", function()
	local e = entorno()
	e.entrar("C")
	e.matar("C")
	e.T = 5
	e.c:Voluntaria("C")
	e.avanzar(400)
	exigir(e.llamadas == 2 and #e.pendientes == 1, "empezó otra carga")
	exigir(e.irrecuperables == 1, `{e.irrecuperables} pedidos de recuperar la sesión`)
	exigir(e.c.Metricas.ExpulsionesSolicitadas == 1, "métrica")
	-- La recuperación oficial (expulsar para que vuelva a entrar).
	e.c:Olvidar("C")
	e.volver(true) -- ni siquiera si vuelve después
	exigir(e.c:De("C") == nil, "quedó estado")
	e.invariante()
end)

prueba("física 5: la vieja vuelve tarde con error: sigue caído y después recupera", function()
	local e = entorno()
	e.entrar("C")
	e.matar("C")
	e.T = 5
	local opts, r = e.op()
	e.c:Cargar("C", "Voluntaria", opts)
	e.avanzar(5 + CFG.TimeoutCarga + 1)
	e.volver(false)
	exigir(r.fin == 1 and r.motivo == "Tiempo", "dos resultados")
	exigir(e.c:De("C").Estado == "Caido", "estado tras volver con error")
	e.avanzar(e.T + CFG.Recuperacion + 1)
	exigir(#e.pendientes == 1, "no reintentó tras soltar legítimamente")
	e.volver(true)
	exigir(e.c:De("C").Estado == "Vivo", "no se recuperó")
	e.invariante()
end)

prueba("física 6-8: nadie carga encima de una física pendiente (revive, reaparecer, admin)", function()
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	e.T = 5
	e.c:Voluntaria("C")
	e.avanzar(5 + CFG.TimeoutCarga + 1) -- la operación venció, la física no volvió
	exigir(e.c:De("C").Estado == "Caido", "estado lógico tras vencer")
	exigir(select(2, e.c:Voluntaria("C")) == "Ocupado", "reaparecer encima")
	exigir(select(2, e.c:Forzar("C")) == "Ocupado", "admin encima")
	exigir(not RR.Reservar(c, "token-otro1234", "P", e.T, 5), "reservar una muerte invalidada")
	exigir(e.c:De("C").Revivible == false, "revivible")
	e.avanzar(e.T + 200)
	exigir(e.llamadas == 2, "vencimiento automático encima")
	e.volver(true)
	e.invariante()
end)

prueba("física 7: revive y reaparición simultáneos, una sola llamada", function()
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	e.T = 6
	RR.Reservar(c, "token-paladin1", "P", 6, 5)
	exigir(e.c:Revivir("C", c, "token-paladin1", e.op()), "revive")
	for _ = 1, 5 do
		exigir(not e.c:Voluntaria("C"), "reapareció encima")
	end
	e.volver(true)
	exigir(e.llamadas == 2, "dos llamadas")
	e.invariante()
end)

prueba("física 9 y 14: desconexión durante la carga y reingreso en sesión nueva", function()
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	RR.Reservar(c, "token-paladin1", "P", 0, 5)
	local opts, r = e.op()
	e.c:Revivir("C", c, "token-paladin1", opts)
	e.c:Olvidar("C")
	exigir(r.fin == 1 and r.ok == false, "no avisó al salir")
	-- El mismo usuario entra de nuevo: es otro Player (otra clave).
	e.c:Registrar("C#2")
	e.c:PerfilListo("C#2")
	e.volver(true, "C") -- vuelve la vieja: no toca la sesión nueva
	exigir(r.fin == 1 and r.restaurado == 0, "la vieja actuó")
	e.volver(true, "C#2")
	exigir(e.c:De("C#2").Estado == "Vivo", "la sesión nueva no apareció")
	e.invariante()
end)

prueba("física 10: LoadCharacterAsync lanza un error: se suelta y se recupera", function()
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	RR.Reservar(c, "token-paladin1", "P", 0, 5)
	local opts, r = e.op()
	e.c:Revivir("C", c, "token-paladin1", opts)
	e.volver("error")
	exigir(r.fin == 1 and r.ok == false and r.motivo == "Carga", `motivo {r.motivo}`)
	exigir(not e.c:FisicaPendiente("C") and e.c:De("C").Estado == "Caido", "estado")
	e.avanzar(CFG.Recuperacion + 1)
	e.volver(true)
	exigir(e.c:De("C").Estado == "Vivo", "no se recuperó")
	e.invariante()
end)

prueba("física 11: aparición real tras una operación obsoleta se reconcilia, no antes", function()
	local e = entorno()
	e.entrar("C")
	e.matar("C")
	e.T = 5
	e.c:Voluntaria("C")
	e.avanzar(5 + CFG.TimeoutCarga + 1)
	-- JugadorListo de un personaje mientras la física sigue pendiente: no decide.
	exigir(not e.c:AparicionExterna("C", true), "una aparición ajena se adelantó a la física")
	e.vivoAlComprobar = false -- el personaje que creó Roblox llegó muerto
	e.volver(true)
	exigir(e.c:De("C").Estado == "Caido", "un personaje muerto se dio por vivo")
	e.vivoAlComprobar = true
	e.avanzar(e.T + CFG.Recuperacion + 1)
	e.volver(true)
	exigir(e.c:De("C").Estado == "Vivo", "no se recuperó")
	e.invariante()
end)

prueba("física 12: resultado duplicado (vencimiento + vuelta tardía) llega una vez", function()
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	RR.Reservar(c, "token-paladin1", "P", 0, 5)
	local opts, r = e.op()
	e.c:Revivir("C", c, "token-paladin1", opts)
	e.avanzar(CFG.TimeoutCarga + 1)
	e.volver(false)
	e.c:Olvidar("C")
	exigir(r.fin == 1, `{r.fin} resultados`)
	e.invariante()
end)

prueba("física 15: falla durante la reconciliación: caído y recuperación", function()
	local e = entorno()
	e.entrar("C")
	e.matar("C")
	e.T = 5
	e.c:Voluntaria("C")
	e.avanzar(5 + CFG.TimeoutCarga + 1)
	e.fallaComprobar = true
	e.volver(true)
	e.fallaComprobar = false
	exigir(e.c.Metricas.RecuperacionesFallidas == 1, "no se registró la falla")
	exigir(e.c:De("C").Estado == "Caido", "estado tras la falla")
	e.avanzar(e.T + CFG.Recuperacion + 1)
	e.volver(true)
	exigir(e.c:De("C").Estado == "Vivo", "no se recuperó")
	e.invariante()
end)

prueba("física: métricas y eventos del ciclo de vida", function()
	local e = reviveColgado(30)
	local m = e.c.Metricas
	exigir(m.CargasIniciadas == 2 and m.CargasTerminadas == 2 and m.Pendientes == 0, "contadores")
	exigir(m.DuracionMax >= 29 and m.MaxSimultaneasPorJugador == 1, "duración o máximo")
	exigir(m.ResurreccionesFallidas == 1 and m.ResurreccionesOk == 0, "resultados de resurrección")
	for _, ev in
		{
			"CargaFisicaIniciada",
			"CargaFisicaFinalizada",
			"TimeoutLogico",
			"MuerteRegistrada",
			"Reconciliada",
			"CargaFallida",
		}
	do
		exigir((e.eventos[ev] or 0) > 0, `falta el evento {ev}`)
	end
end)

prueba("física: cinco muertos con resurrección masiva, una llamada por jugador", function()
	local e = entorno()
	local js = { "A", "B", "C", "D", "E" }
	for _, j in js do
		e.entrar(j)
	end
	local caidas = {}
	for _, j in js do
		caidas[j] = e.matar(j)
	end
	-- Dos Paladines reservan a la vez: cada muerte queda para uno solo.
	local reservadas = 0
	for i, j in js do
		local a = RR.Reservar(caidas[j], `token-palA{i}xx`, "PalA", 0, 5)
		local b = RR.Reservar(caidas[j], `token-palB{i}xx`, "PalB", 0, 5)
		exigir(not (a and b), `{j} reservado por dos`)
		if a then
			reservadas += 1
		end
	end
	exigir(reservadas == 5, "reservas")
	-- La masiva revive hasta cuatro; uno falla al cargar.
	local rs = {}
	for i = 1, 4 do
		local j = js[i]
		local opts, r = e.op()
		exigir(e.c:Revivir(j, caidas[j], `token-palA{i}xx`, opts), `{j} no arrancó`)
		exigir(not e.c:Revivir(j, caidas[j], `token-palA{i}xx`, e.op()), `{j} dos veces`)
		rs[j] = r
	end
	for _, j in { "A", "B", "C" } do
		e.volver(true, j)
	end
	e.volver(false, "D")
	local ok = 0
	for j, r in rs do
		exigir(r.fin == 1, `{j}: {r.fin}`)
		if r.ok then
			ok += 1
		end
	end
	exigir(ok == 3 and rs.D.ok == false, "fallo parcial mal contado")
	exigir(caidas.E.Estado == "Reservado", "el quinto no tenía que tocarse")
	e.invariante()
end)

-- Revisión independiente del 15/12 sobre 05bb704.
prueba("revisión A (alta): la reconciliación tardía no pisa un estado más nuevo", function()
	local e = entorno()
	e.entrar("C")
	e.matar("C")
	e.T = 5
	e.c:Voluntaria("C")
	e.avanzar(5 + CFG.TimeoutCarga + 1) -- venció
	e.comprobarEspera = true
	e.volver(true) -- vuelve a los ~31 s y empieza a reconciliar (espera al combatiente)
	exigir(#e.comprobaciones == 1, "no empezó a reconciliar")
	-- Mientras reconcilia, nada nuevo arranca: ni el vencimiento ni el botón.
	e.avanzar(e.T + CFG.Recuperacion + 5)
	exigir(select(2, e.c:Voluntaria("C")) == "Ocupado", "reapareció encima de la reconciliación")
	exigir(select(2, e.c:Forzar("C")) == "Ocupado", "admin encima de la reconciliación")
	exigir(e.llamadas == 2, "otra carga durante la reconciliación")
	exigir(not e.c:AparicionExterna("C", true), "una aparición ajena se coló")
	e.comprobarEspera = false
	assert(coroutine.resume(table.remove(e.comprobaciones, 1)))
	exigir(e.c:De("C").Estado == "Vivo", "no incorporó el personaje")
	e.invariante()
end)

prueba("revisión A (alta): un personaje que ya no es el suyo no cambia el estado", function()
	local e = entorno()
	e.entrar("C")
	e.matar("C")
	e.T = 5
	e.c:Voluntaria("C")
	e.avanzar(5 + CFG.TimeoutCarga + 1)
	local v = e.c:De("C")
	local version = v.Version
	e.comprobarEspera = true
	local p = e.volver(true)
	e.personaje.C = { Id = "otro" } -- Roblox ya lo reemplazó
	e.comprobarEspera = false
	assert(coroutine.resume(table.remove(e.comprobaciones, 1)))
	exigir(v.Version == version and v.Estado == "Caido", "un personaje viejo cambió el estado")
	exigir(p ~= nil, "pendiente")
	e.avanzar(e.T + CFG.Recuperacion + 1)
	e.volver(true)
	exigir(v.Estado == "Vivo", "no se recuperó")
	e.invariante()
end)

prueba("revisión B: un error al restaurar no deja la operación colgada", function()
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	RR.Reservar(c, "token-paladin1", "P", 0, 5)
	local r = { fin = 0 }
	e.c:Revivir("C", c, "token-paladin1", {
		Restaurar = function()
			error("falla al restaurar")
		end,
		AlTerminar = function(ok, motivo)
			r.fin += 1
			r.ok, r.motivo = ok, motivo
		end,
	})
	e.volver(true)
	exigir(r.fin == 1 and r.ok == false and r.motivo == "Error", `resultado {r.motivo}`)
	exigir(e.c:De("C").Carga == nil and e.c.Metricas.ErroresCarga == 1, "operación colgada")
	e.invariante()
end)

prueba("revisión B: una operación vencida que se reemplaza antes del pulso avisa su resultado", function()
	local e = entorno()
	e.entrar("C")
	e.matar("C")
	e.T = 5
	local opts, r = e.op()
	e.c:Cargar("C", "Voluntaria", opts)
	e.comprobarEspera = true
	e.volver(true) -- la física vuelve; queda esperando al combatiente
	e.T += CFG.TimeoutCarga + 1 -- la lógica vence, sin pulso todavía
	e.comprobarEspera = false
	exigir(e.c:Forzar("C"), "el admin no pudo cargar")
	exigir(r.fin == 1 and r.motivo == "Tiempo", `la vencida no avisó: {r.motivo}`)
	assert(coroutine.resume(table.remove(e.comprobaciones, 1))) -- vuelve la espera vieja
	exigir(r.fin == 1, "dos resultados")
	e.volver(true)
	exigir(e.c:De("C").Estado == "Vivo", "la forzada no terminó")
	e.invariante()
end)

prueba("revisión C: caída de la plataforma (muchas cargas colgadas) no expulsa a nadie", function()
	local e = entorno()
	local js = { "A", "B", "C", "D", "E" }
	for _, j in js do
		e.entrar(j)
		e.matar(j)
	end
	e.T = 5
	for _, j in js do
		e.c:Voluntaria(j)
	end
	e.pendientes = {} -- ninguna vuelve
	e.avanzar(5 + CFG.CargaIrrecuperable + 5)
	exigir(e.irrecuperables == 0, `{e.irrecuperables} expulsados en una caída de la plataforma`)
	exigir(e.c.Metricas.ExpulsionesEvitadas > 0, "no se registró")
	exigir(e.llamadas == 10, "cargas superpuestas mientras tanto")
	-- Se recuperan cuatro (salen): queda una colgada y esa sí se recupera.
	for _, j in { "A", "B", "C", "D" } do
		e.c:Olvidar(j)
	end
	-- Con la estabilidad del incidente: protegida hasta que se cierra.
	e.avanzar(e.T + CFG.EstabilidadIncidente - 1)
	exigir(e.irrecuperables == 0, "se expulsó durante la observación del incidente")
	e.avanzar(e.T + 2)
	exigir(e.irrecuperables == 1, "la colgada sola no se recuperó")
	e.invariante()
end)

prueba("revisión F: salir con una física pendiente no retiene nada", function()
	local e = entorno()
	e.entrar("C")
	e.matar("C")
	e.T = 5
	e.c:Voluntaria("C")
	e.c:Olvidar("C")
	exigir(e.c.Fisicas.C == nil and e.c.Metricas.Pendientes == 0, "marca retenida")
	e.volver(true)
	exigir(e.c.Metricas.Pendientes == 0, "métrica negativa o doble")
	e.invariante()
end)

prueba("revisión G: un error con un jugador no deja a los demás sin pulso", function()
	local e = entorno()
	for _, j in { "A", "B" } do
		e.entrar(j)
		e.matar(j)
	end
	e.publicarFalla.A = true
	e.avanzar(CFG.Ventana + 1)
	exigir(#e.pendientes >= 1, "B no venció por culpa de A")
	exigir(e.c.Metricas.ErroresPulso > 0, "el error no quedó registrado")
end)
