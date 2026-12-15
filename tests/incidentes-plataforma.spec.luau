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
	e.avanzar(e.T + 1)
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
	e.avanzar(e.T + 1)
	exigir(e.c.Incidente == nil and e.c.Metricas.IncidentesResueltos == 1, "el episodio no se cerró al bajar a tres")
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
