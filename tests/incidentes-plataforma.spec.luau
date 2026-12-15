--!nocheck
-- Incidentes de plataforma (orden del 15/12 18:31, §4). Con más de
-- `MaxColgadasParaExpulsar` cargas colgadas a la vez no se expulsa a nadie y
-- se abre UN episodio: inicio y fin una sola vez, cada invocación afectada
-- una sola vez, diagnóstico periódico acotado. Nunca dos LoadCharacterAsync
-- pendientes por jugador.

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
		lista = {},
		expulsados = {},
	}
	env.c = CV.Nuevo({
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
			local nuevo = { Id = env.llamadas }
			table.insert(env.pendientes, { co = coroutine.running(), j = j })
			local r = coroutine.yield()
			env.enVuelo[j] -= 1
			if r then
				env.personaje[j] = nuevo
				return true, nuevo
			end
			return false, nil
		end,
		Comprobar = function(j, personaje)
			return {
				Conectado = true,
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
			table.insert(env.lista, { Evento = evento, Datos = datos })
		end,
		SesionIrrecuperable = function(j)
			env.expulsados[j] = (env.expulsados[j] or 0) + 1
		end,
	}, CFG)
	function env.volver(r, j)
		for i, p in env.pendientes do
			if j == nil or p.j == j then
				table.remove(env.pendientes, i)
				assert(coroutine.resume(p.co, r))
				return
			end
		end
		error("no hay carga pendiente")
	end
	function env.entrar(j)
		env.c:Registrar(j)
		env.c:PerfilListo(j)
		env.volver(true, j)
	end
	function env.matar(j)
		local p = env.personaje[j]
		exigir(env.c:Morir(j, p, p, RR.Nueva(`D-{j}-{env.T}`, j, Vector3.zero, env.T, "I1")), "no murió")
	end
	function env.avanzar(hasta)
		while env.T < hasta do
			env.T = math.min(hasta, env.T + CFG.Pulso)
			env.c:Pulso()
		end
	end
	-- Cada jugador queda con una LoadCharacterAsync que no vuelve.
	function env.colgar(js)
		for _, j in js do
			env.matar(j)
		end
		env.T += CFG.VoluntariaTras
		for _, j in js do
			exigir(env.c:Voluntaria(j), `no arrancó la carga de {j}`)
		end
	end
	function env.contar(evento)
		return env.eventos[evento] or 0
	end
	return env
end

local CINCO = { "A", "B", "C", "D", "E" }
local function expulsiones(e)
	local n = 0
	for _, k in e.expulsados do
		n += k
	end
	return n
end

prueba("incidente: cinco cargas colgadas durante tres minutos son un solo episodio", function()
	local e = entorno()
	for _, j in CINCO do
		e.entrar(j)
	end
	local base = e.llamadas
	e.colgar(CINCO)
	local inicio = e.T
	local antesEventos = #e.lista
	e.avanzar(inicio + CFG.CargaIrrecuperable + 180)
	local m = e.c.Metricas
	exigir(
		m.IncidentesIniciados == 1 and e.contar("IncidentePlataformaIniciado") == 1,
		`episodios: {m.IncidentesIniciados}`
	)
	exigir(m.IncidentesResueltos == 0 and e.c:EstadoIncidente() == "IncidenteActivo", "se cerró solo")
	exigir(m.ExpulsionesEvitadas == 5, `ExpulsionesEvitadas infladas: {m.ExpulsionesEvitadas}`)
	exigir(m.JugadoresAfectados == 5 and e.contar("IncidenteAfectado") == 5, `afectados: {m.JugadoresAfectados}`)
	local persiste = e.contar("IncidentePlataformaPersiste")
	exigir(persiste >= 1 and persiste <= math.ceil(180 / CFG.DiagnosticoIncidente), `diagnósticos: {persiste}`)
	exigir(m.ExpulsionesSolicitadas == 0 and expulsiones(e) == 0, "expulsó durante el incidente")
	exigir(e.llamadas == base + 5 and e.maxPorJugador == 1, "cargas superpuestas")
	exigir(m.Pendientes == 5, "pendientes")
	for _, j in CINCO do
		exigir(e.c:FisicaPendiente(j), `se soltó el bloqueo de {j}`)
	end
	exigir(m.DuracionMaxColgada >= CFG.CargaIrrecuperable + 180, "duración máxima colgada")
	-- Por invocación: TimeoutLogico + CargaFallida (cierre único de la operación)
	-- + IncidenteAfectado; más 1 inicio y los diagnósticos periódicos. Nada por pulso.
	local nuevos = #e.lista - antesEventos
	exigir(
		nuevos <= 3 * 5 + 1 + math.ceil(180 / CFG.DiagnosticoIncidente),
		`registro ruidoso: {nuevos} eventos en 360 pulsos`
	)
end)

prueba("incidente: se cierra al recuperarse la plataforma, y uno nuevo es otro episodio", function()
	local e = entorno()
	for _, j in CINCO do
		e.entrar(j)
	end
	e.colgar(CINCO)
	e.avanzar(e.T + CFG.CargaIrrecuperable + 10)
	while #e.pendientes > 0 do
		e.volver(true)
	end
	e.avanzar(e.T + CFG.EstabilidadIncidente - 1)
	exigir(
		e.c:EstadoIncidente() == "Estabilizando" and e.c.Metricas.IncidentesResueltos == 0,
		"cerró antes de la estabilidad"
	)
	e.avanzar(e.T + 1.5)
	local m = e.c.Metricas
	exigir(m.IncidentesResueltos == 1 and e.contar("IncidentePlataformaResuelto") == 1, "no se cerró")
	exigir(e.c:EstadoIncidente() == "Normal" and e.c.Incidente == nil, "sigue abierto")
	exigir(e.c.UltimoIncidente and e.c.UltimoIncidente.Afectados == 5, "resumen")
	exigir(m.Pendientes == 0, "pendientes después de volver")
	e.avanzar(e.T + 60)
	exigir(e.contar("IncidentePlataformaResuelto") == 1, "cierre repetido")
	-- Segundo episodio independiente.
	e.colgar(CINCO)
	e.avanzar(e.T + CFG.CargaIrrecuperable + 5)
	exigir(m.IncidentesIniciados == 2 and e.c.Incidente.Id == 2, "el segundo episodio no se registró")
	exigir(m.ExpulsionesEvitadas == 10 and m.JugadoresAfectados == 10, "conteo del segundo episodio")
	exigir(expulsiones(e) == 0 and e.maxPorJugador == 1, "expulsiones o superposición")
end)

prueba("incidente: salir del servidor no deja referencias y puede cerrar el episodio", function()
	local e = entorno()
	for _, j in CINCO do
		e.entrar(j)
	end
	e.colgar(CINCO)
	e.avanzar(e.T + CFG.CargaIrrecuperable + 1)
	for k in e.c.Incidente.Afectadas do
		exigir(type(k) == "number", "el episodio guarda referencias a jugadores")
	end
	e.c:Olvidar("A")
	e.c:Olvidar("B")
	e.avanzar(e.T + CFG.EstabilidadIncidente - 1)
	exigir(expulsiones(e) == 0, "expulsó a protegidos durante la observación")
	e.avanzar(e.T + 1.5)
	exigir(
		e.c.Incidente == nil and e.c.Metricas.IncidentesResueltos == 1,
		"el episodio no se cerró tras la estabilidad"
	)
	-- Las tres que quedan colgadas, ya sin incidente, se recuperan una vez cada una.
	e.avanzar(e.T + 30)
	exigir(expulsiones(e) == 3 and e.c.Metricas.ExpulsionesSolicitadas == 3, `expulsiones: {expulsiones(e)}`)
	for _, j in { "C", "D", "E" } do
		exigir(e.expulsados[j] == 1, `{j} expulsado {e.expulsados[j]} veces`)
	end
	exigir(e.c.Fisicas.A == nil and e.c.Fisicas.B == nil, "retiene a los que salieron")
end)

prueba("incidente: con tres colgadas (el umbral) no hay episodio y se recupera cada sesión una vez", function()
	local e = entorno()
	for _, j in { "A", "B", "C" } do
		e.entrar(j)
	end
	e.colgar({ "A", "B", "C" })
	e.avanzar(e.T + CFG.CargaIrrecuperable + 60)
	exigir(
		e.c.Metricas.IncidentesIniciados == 0 and e.contar("IncidentePlataformaIniciado") == 0,
		"episodio con pocas colgadas"
	)
	exigir(expulsiones(e) == 3 and e.c.Metricas.ExpulsionesSolicitadas == 3, "expulsiones repetidas o faltantes")
	exigir(e.c.Metricas.ExpulsionesEvitadas == 0, "evitadas sin episodio")
end)

prueba("incidente: el diagnóstico periódico respeta su frecuencia", function()
	local e = entorno()
	for _, j in CINCO do
		e.entrar(j)
	end
	e.colgar(CINCO)
	e.avanzar(e.T + CFG.CargaIrrecuperable)
	local abierto = e.T
	e.avanzar(abierto + CFG.DiagnosticoIncidente - CFG.Pulso)
	exigir(e.contar("IncidentePlataformaPersiste") == 0, "diagnóstico antes de tiempo")
	e.avanzar(abierto + CFG.DiagnosticoIncidente)
	exigir(e.contar("IncidentePlataformaPersiste") == 1, "falta el diagnóstico periódico")
	e.avanzar(abierto + 2 * CFG.DiagnosticoIncidente - CFG.Pulso)
	exigir(e.contar("IncidentePlataformaPersiste") == 1, "diagnóstico repetido")
end)

prueba("incidente: una invocación que entra tarde al episodio se cuenta una vez", function()
	local e = entorno()
	local seis = { "A", "B", "C", "D", "E", "F" }
	for _, j in seis do
		e.entrar(j)
	end
	e.colgar(CINCO)
	e.avanzar(e.T + CFG.CargaIrrecuperable + 5)
	e.colgar({ "F" })
	e.avanzar(e.T + CFG.CargaIrrecuperable + 30)
	local m = e.c.Metricas
	exigir(m.IncidentesIniciados == 1, "un episodio por la invocación tardía")
	exigir(m.JugadoresAfectados == 6 and m.ExpulsionesEvitadas == 6, `conteo: {m.JugadoresAfectados}`)
	exigir(e.maxPorJugador == 1, "superposición")
end)

prueba("incidente: un pedido con la física pendiente se rechaza y queda registrado", function()
	local e = entorno()
	e.entrar("A")
	e.colgar({ "A" })
	local ok, motivo = e.c:Forzar("A")
	exigir(not ok and motivo == "Ocupado", "aceptó otra carga encima")
	exigir(e.c.Metricas.CargasRechazadas == 1 and e.contar("CargaRechazada") == 1, "rechazo sin registrar")
	exigir(e.maxPorJugador == 1, "superposición")
end)

prueba("incidente: un cliente que insiste con la física pendiente no llena el registro", function()
	local e = entorno()
	e.entrar("A")
	e.colgar({ "A" })
	local antes = e.contar("CargaRechazada")
	for _ = 1, 50 do
		e.c:Voluntaria("A")
	end
	exigir(e.c.Metricas.CargasRechazadas == 50, "la métrica no cuenta cada rechazo")
	exigir(e.contar("CargaRechazada") - antes == 1, `eventos de rechazo: {e.contar("CargaRechazada") - antes}`)
	e.volver(true, "A")
	local ultimo = nil
	for _, x in e.lista do
		if x.Evento == "CargaFisicaFinalizada" then
			ultimo = x
		end
	end
	exigir(ultimo and ultimo.Datos.Rechazos == 50, "el total de rechazos no quedó en el fin de la invocación")
end)

-- Estabilidad del incidente (orden del 15/12, 19:37).

-- A..D colgadas desde t0; E colgada 15 s después (llega a 90 s más tarde).
local function oscilacion()
	local e = entorno()
	for _, j in { "A", "B", "C", "D", "E" } do
		e.entrar(j)
	end
	e.colgar({ "A", "B", "C", "D" })
	local t0 = e.T
	e.avanzar(t0 + 10)
	e.colgar({ "E" }) -- E arrancó en t0 + 15
	e.avanzar(t0 + CFG.CargaIrrecuperable + 1) -- 4 colgadas: incidente
	exigir(e.c:EstadoIncidente() == "IncidenteActivo", "no abrió con 4")
	return e, t0
end

prueba("estabilidad: oscilación 4 → 3 → 4 → 3 es un solo episodio, con una apertura y un cierre", function()
	local e, t0 = oscilacion()
	e.volver(true, "D") -- 3 colgadas: observación
	e.avanzar(e.T + 1)
	exigir(e.c:EstadoIncidente() == "Estabilizando", "no pasó a observación con 3")
	e.avanzar(t0 + 15 + CFG.CargaIrrecuperable + 1) -- E llega a 90 s: otra vez 4
	exigir(
		e.c:EstadoIncidente() == "IncidenteActivo" and e.c.Incidente.Reactivaciones == 1,
		"no siguió el mismo episodio"
	)
	e.volver(true, "E") -- 3 otra vez
	e.avanzar(e.T + CFG.EstabilidadIncidente + 1)
	local m = e.c.Metricas
	exigir(
		m.IncidentesIniciados == 1 and m.IncidentesResueltos == 1,
		`episodios {m.IncidentesIniciados}/{m.IncidentesResueltos}`
	)
	exigir(
		e.contar("IncidentePlataformaIniciado") == 1 and e.contar("IncidentePlataformaResuelto") == 1,
		"aperturas o cierres repetidos"
	)
	exigir(
		m.JugadoresAfectados == 5 and m.ExpulsionesEvitadas == 5,
		`afectados {m.JugadoresAfectados}, evitadas {m.ExpulsionesEvitadas}`
	)
	-- Cerrado: las tres que siguen colgadas pasan a la política normal, una vez cada una.
	e.avanzar(e.T + 30)
	exigir(expulsiones(e) == 3 and m.ExpulsionesSolicitadas == 3, `expulsiones: {expulsiones(e)}`)
	for _, j in { "A", "B", "C" } do
		exigir(
			e.expulsados[j] == 1 and e.c:FisicaPendiente(j),
			`{j}: expulsado {e.expulsados[j]} veces o bloqueo suelto`
		)
	end
	exigir(e.maxPorJugador == 1, "dos cargas físicas")
end)

prueba("estabilidad: recuperación interrumpida reinicia la observación", function()
	local e, t0 = oscilacion()
	e.volver(true, "D")
	local calma1 = e.T
	e.avanzar(t0 + 15 + CFG.CargaIrrecuperable + 1) -- vuelve a 4 antes de los 20 s
	e.volver(true, "E")
	local calma2 = e.T
	-- Pasaron más de 20 s desde la primera calma, pero no desde la segunda.
	e.avanzar(math.max(calma1 + CFG.EstabilidadIncidente + 1, calma2 + CFG.EstabilidadIncidente - 1))
	exigir(e.c.Incidente ~= nil, "contó la calma interrumpida")
	exigir(expulsiones(e) == 0, "expulsó a protegidos durante la observación")
	e.avanzar(calma2 + CFG.EstabilidadIncidente + 0.5)
	exigir(e.c.Incidente == nil and e.c.Metricas.IncidentesResueltos == 1, "no cerró tras 20 s seguidos")
end)

prueba("estabilidad: el cierre ocurre a los 20 s exactos de calma, no antes", function()
	local e = entorno()
	for _, j in CINCO do
		e.entrar(j)
	end
	e.colgar(CINCO)
	e.avanzar(e.T + CFG.CargaIrrecuperable + 1)
	e.volver(true, "D")
	e.volver(true, "E")
	e.c:Pulso() -- primer pulso con 3: empieza la calma
	local calma = e.T
	e.avanzar(calma + CFG.EstabilidadIncidente - CFG.Pulso)
	exigir(e.c.Incidente ~= nil, "cerró antes de los 20 s")
	e.avanzar(calma + CFG.EstabilidadIncidente)
	exigir(e.c.Incidente == nil, "no cerró a los 20 s")
	exigir(e.c.UltimoIncidente.Fin == calma + CFG.EstabilidadIncidente, "hora del cierre")
end)

prueba("estabilidad: una carga protegida que termina tarde durante la observación no se expulsa nunca", function()
	local e = entorno()
	for _, j in CINCO do
		e.entrar(j)
	end
	e.colgar(CINCO)
	e.avanzar(e.T + CFG.CargaIrrecuperable + 1)
	e.volver(true, "D")
	e.volver(true, "E") -- 3: observación
	e.avanzar(e.T + 5)
	e.volver(true, "C") -- termina tarde, protegida: reconciliada
	exigir(e.c:De("C").Estado == "Vivo", "la carga tardía no se reconcilió")
	e.avanzar(e.T + CFG.EstabilidadIncidente + 30)
	exigir(e.expulsados.C == nil, "expulsó a quien ya volvió")
	exigir(expulsiones(e) == 2 and e.expulsados.A == 1 and e.expulsados.B == 1, `expulsiones: {expulsiones(e)}`)
	exigir(not e.c:FisicaPendiente("C") and e.maxPorJugador == 1, "física")
	-- Las dos expulsadas terminan después: sin otra expulsión ni otra carga.
	e.volver(true, "A")
	e.avanzar(e.T + 10)
	exigir(e.expulsados.A == 1 and e.c.Metricas.ExpulsionesSolicitadas == 2, "expulsión duplicada")
end)

prueba(
	"estabilidad: una colgada nueva durante la observación no es del episodio (política normal, una vez)",
	function()
		local e = entorno()
		local js = { "A", "B", "C", "D", "F" }
		for _, j in js do
			e.entrar(j)
		end
		e.colgar({ "A", "B", "C", "D" })
		local t0 = e.T
		e.avanzar(t0 + CFG.CargaIrrecuperable + 1) -- 4: incidente
		e.volver(true, "C")
		e.volver(true, "D") -- 2: observación
		e.avanzar(e.T + 1)
		e.colgar({ "F" })
		local tF = e.T
		-- F llega a 90 s mucho después de cerrado el episodio de A y B.
		e.avanzar(tF + CFG.CargaIrrecuperable + 1)
		exigir(e.c.Metricas.IncidentesResueltos == 1, "no cerró")
		exigir(e.expulsados.F == 1 and e.c.Metricas.JugadoresAfectados == 4, "F contado en el episodio o no recuperado")
		e.avanzar(e.T + 20)
		exigir(e.expulsados.F == 1 and e.expulsados.A == 1 and e.expulsados.B == 1, "expulsiones repetidas")
	end
)

prueba(
	"estabilidad: con varias colgadas protegidas durante la observación, una no protegida se expulsa y las otras no",
	function()
		local e = entorno()
		for _, j in { "A", "B", "C", "D", "E", "F" } do
			e.entrar(j)
		end
		e.colgar({ "A", "B", "C", "D", "E" })
		local t0 = e.T
		e.avanzar(t0 + 10)
		e.colgar({ "F" }) -- F empieza 15 s después: cumple 90 s durante la observación
		e.avanzar(t0 + CFG.CargaIrrecuperable + 5) -- A..E pasan los 90: incidente con 5
		e.volver(true, "C")
		e.volver(true, "D")
		e.volver(true, "E") -- 2 protegidas (A, B): observación
		e.avanzar(e.T + 1)
		local calma = e.T
		-- F cumple 90 s durante la observación: 3 colgadas (sigue observando), F sin protección.
		e.avanzar(calma + CFG.EstabilidadIncidente - 2)
		exigir(e.c:EstadoIncidente() == "Estabilizando", "estado")
		exigir(e.expulsados.F == 1 and e.expulsados.A == nil and e.expulsados.B == nil, "protección equivocada")
	end
)
