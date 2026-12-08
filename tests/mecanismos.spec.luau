--!nocheck
-- Cerraduras, cofres y trampas (módulo Mecanismos) y el minijuego (Ganzua):
-- permisos, concurrencia, recompensas una sola vez, spam de fallos y la vía
-- sin Asesino de las mazmorras.

local M = cargar("ReplicatedStorage/Modules/Mecanismos")
local G = cargar("ReplicatedStorage/Modules/Ganzua")
local C = cargar("ReplicatedStorage/Configs/MecanismosConfig")
local MazmorrasConfig = cargar("ReplicatedStorage/Configs/MazmorrasConfig")

local A, B = 101, 202 -- dos jugadores

local function cofre(extra)
	local def = { Id = "c1", Instancia = "i1", Tipo = "Cofre", Dificultad = "Rara" }
	for k, v in extra or {} do
		def[k] = v
	end
	local c, err = M.NuevaCerradura(def)
	exigir(c ~= nil, err)
	return c
end

local function trampa(extra)
	local def = { Id = "t1", Instancia = "i1", Dificultad = "Comun", Origen = "Mazmorra", AlFallar = "Armada" }
	for k, v in extra or {} do
		def[k] = v
	end
	local t, err = M.NuevaTrampa(def)
	exigir(t ~= nil, err)
	return t
end

-- Generador con semilla: las pruebas no dependen del azar.
local function semilla(s)
	local x = s
	return function()
		x = (x * 1103515245 + 12345) % 2147483648
		return x / 2147483648
	end
end

-- Un instante en que el indicador está en el centro de la clavija i, después de `desde`.
local function instanteJusto(d, i, desde)
	local c = d.Clavijas[i].Centro
	local t = desde
	while t < d.Vence do
		if math.abs(G.Posicion(d, t) - c) < d.Clavijas[i].Ancho / 4 then
			return t
		end
		t += 0.001
	end
	error("no encontré instante")
end

local function respuestaPerfecta(d)
	local tiempos, t = {}, d.Inicio
	for i = 1, #d.Clavijas do
		t = instanteJusto(d, i, t + C.Desafio.SeparacionMinima + 0.001)
		tiempos[i] = t
	end
	return tiempos
end

------------------------------------------------------------------------
-- Vía sin Asesino
------------------------------------------------------------------------

prueba("mecanismos: requerida sin alternativa se rechaza, salvo que la instancia exija la clase", function()
	exigir(
		M.Validar({ Id = "p", Instancia = "i", Tipo = "Puerta", Dificultad = "Rara", Requerida = true }) ~= nil,
		"una puerta requerida sin vía sin Asesino es inválida"
	)
	exigir(M.Validar({
		Id = "p",
		Instancia = "i",
		Tipo = "Puerta",
		Dificultad = "Rara",
		Requerida = true,
		ExigeClase = "Asesino",
	}) == nil, "salvo que la instancia exija la clase")
	exigir(M.Validar({
		Id = "p",
		Instancia = "i",
		Tipo = "Puerta",
		Dificultad = "Rara",
		Requerida = true,
		Alternativa = "Jefe",
		ProtegidaPorJefe = true,
	}) == nil, "con alternativa del jefe, válida")
	exigir(
		M.Validar({ Id = "p", Instancia = "i", Tipo = "Puerta", Dificultad = "Rara", Alternativa = "Jefe" }) ~= nil,
		"alternativa del jefe sin estar atada al jefe es inválida"
	)
	exigir(
		M.Validar({ Id = "p", Instancia = "i", Tipo = "Cofre", Dificultad = "Mitica" }) ~= nil,
		"dificultad desconocida"
	)
end)

prueba("mecanismos: toda mazmorra configurada se puede completar sin Asesino", function()
	for clave, def in MazmorrasConfig.Mazmorras do
		local mec = def.Mecanismos
		for _, c in (mec and mec.Cerraduras) or {} do
			local d = table.clone(c)
			d.Id, d.Instancia = d.Id or "x", clave
			exigir(M.Validar(d) == nil, `{clave}: {M.Validar(d)}`)
			if d.Requerida and not d.ExigeClase then
				exigir(d.Alternativa ~= nil, `{clave}/{d.Id}: requerida sin vía sin Asesino`)
			end
		end
		for _, t in (mec and mec.Trampas) or {} do
			exigir(C.Ganzua[t.Dificultad] ~= nil, `{clave}: trampa con dificultad desconocida`)
			exigir(C.DanioTrampa[t.Dificultad] < 0.5, `{clave}: una trampa no puede matar de un golpe`)
		end
	end
end)

prueba("mecanismos: el jefe vivo sella; al morir queda forzable y abre las que lo tienen de alternativa", function()
	local sellada = cofre({ ProtegidaPorJefe = true, Dificultad = "Epica" })
	exigir(M.PuedeForzar(sellada, "Ganzua", A, 0, {}) ~= nil, "sellada con el jefe vivo")
	exigir(M.AlternativaCumplida(sellada, "Jefe") == false, "sin alternativa no se abre sola")
	exigir(M.PuedeForzar(sellada, "Ganzua", A, 0, {}) == nil, "muerto el jefe, se puede forzar")
	local puerta = cofre({ Tipo = "Puerta", ProtegidaPorJefe = true, Alternativa = "Jefe", Requerida = true })
	exigir(M.AlternativaCumplida(puerta, "Jefe") == true and puerta.Estado == "Desbloqueada", "abre sin Asesino")
	exigir(puerta.AbiertaPor == 0, "abierta por la alternativa, no por un jugador")
end)

------------------------------------------------------------------------
-- Métodos y permisos
------------------------------------------------------------------------

prueba("mecanismos: la ganzúa no abre lo legendario; Cripto solo épico y legendario", function()
	exigir(M.PuedeForzar(cofre({ Dificultad = "Legendaria" }), "Ganzua", A, 0, {}) ~= nil, "ganzúa vs legendaria")
	exigir(M.PuedeForzar(cofre({ Dificultad = "Epica" }), "Ganzua", A, 0, {}) == nil, "ganzúa vs épica: sí")
	exigir(M.PuedeForzar(cofre({ Dificultad = "Rara" }), "Cripto", A, 0, {}) ~= nil, "Cripto vs rara: no")
	local ok = M.AbrirAlInstante(cofre({ Dificultad = "Legendaria" }), A, 0, {})
	exigir(ok, "Cripto abre una legendaria al instante")
end)

prueba("mecanismos: una cerradura abierta no se vuelve a forzar ni a abrir", function()
	local c = cofre()
	exigir(M.Reservar(c, A, 0, 10), "reserva")
	exigir(M.Confirmar(c, A, 1), "abre")
	exigir(M.PuedeForzar(c, "Ganzua", B, 2, {}) ~= nil, "ya abierta")
	exigir(not M.Reservar(c, B, 2, 10), "no se reserva abierta")
end)

------------------------------------------------------------------------
-- Concurrencia
------------------------------------------------------------------------

prueba("concurrencia: dos jugadores sobre la misma cerradura, uno solo la reserva y la abre", function()
	local c = cofre()
	exigir(M.Reservar(c, A, 0, 10), "A reserva")
	exigir(not M.Reservar(c, B, 0, 10), "B no puede reservar lo reservado")
	exigir(M.PuedeForzar(c, "Ganzua", B, 0, {}) == "Otro jugador la está forzando.", "B recibe el motivo")
	exigir(not M.Confirmar(c, B, 1), "B no puede confirmar la reserva de A")
	exigir(M.Confirmar(c, A, 1), "A confirma")
	exigir(not M.Confirmar(c, A, 1), "confirmar dos veces no abre dos veces")
end)

prueba("concurrencia: una reserva vencida o liberada deja pasar al siguiente", function()
	local c = cofre()
	M.Reservar(c, A, 0, 5)
	exigir(not M.Confirmar(c, A, 6), "A no confirma con la reserva vencida")
	M.Vencer(c, 6)
	exigir(c.Estado == "Bloqueada", "vencida, vuelve a bloqueada")
	exigir(M.Reservar(c, B, 6, 15), "B reserva")
	M.Liberar(c, A)
	exigir(c.Estado == "Abriendose", "A no puede liberar la reserva de B")
	M.Liberar(c, B)
	exigir(c.Estado == "Bloqueada", "B libera la suya")
end)

prueba("concurrencia: Cripto no pisa a quien está forzando con ganzúa", function()
	local c = cofre({ Dificultad = "Epica" })
	M.Reservar(c, A, 0, 10)
	local ok = M.AbrirAlInstante(c, B, 1, {})
	exigir(not ok, "B no la abre mientras A la tiene reservada")
end)

prueba("concurrencia: dos desarmes de la misma trampa, uno solo", function()
	local t = trampa()
	M.MarcarDetectada(t, A, 30)
	M.MarcarDetectada(t, B, 30)
	exigir(M.ReservarTrampa(t, A, 0, 10), "A reserva")
	exigir(not M.ReservarTrampa(t, B, 0, 10), "B no")
	exigir(M.PuedeDesarmar(t, B, 0, true, {}) == "Otro jugador la está desarmando.", "motivo")
	exigir(not M.ConfirmarDesarme(t, B, 1), "B no confirma")
	exigir(M.ConfirmarDesarme(t, A, 1), "A desarma")
	exigir(not M.Disparar(t), "desarmada no se dispara")
end)

------------------------------------------------------------------------
-- Recompensas
------------------------------------------------------------------------

prueba("recompensas: abrir no entrega; cada jugador de la instancia reclama una sola vez", function()
	local c = cofre()
	exigir(not M.Reclamar(c, A, true), "cerrado no se reclama")
	M.Reservar(c, A, 0, 10)
	M.Confirmar(c, A, 1)
	exigir(next(c.Reclamos) == nil, "abrir no reclama nada")
	exigir(M.Reclamar(c, A, true), "A reclama")
	local ok, motivo = M.Reclamar(c, A, true)
	exigir(not ok and motivo == "Ya tomaste tu parte.", "A no reclama dos veces")
	exigir(M.Reclamar(c, B, true), "B (del grupo) reclama la suya")
	exigir(not M.Reclamar(c, 303, false), "uno de afuera no reclama")
	exigir(M.IdReclamo(c, A) == "cofre:i1:c1:101", "id de reclamo estable")
end)

prueba("recompensas: una puerta o un mecanismo no se reclaman", function()
	local p = cofre({ Tipo = "Puerta" })
	M.Reservar(p, A, 0, 10)
	M.Confirmar(p, A, 1)
	exigir(not M.Reclamar(p, A, true), "una puerta no tiene botín")
end)

------------------------------------------------------------------------
-- Spam de fallos
------------------------------------------------------------------------

prueba("fallos: espera tras cada fallo y tope por ventana", function()
	local f = {}
	local F = C.Fallos
	M.RegistrarFallo(f, A, 0)
	exigir(math.abs(M.EsperaFallo(f, A, 1) - (F.Espera - 1)) < 1e-9, "espera tras un fallo")
	exigir(M.EsperaFallo(f, A, F.Espera) == 0, "pasada la espera, puede")
	exigir(M.EsperaFallo(f, B, 0) == 0, "los fallos de A no frenan a B")
	local c = cofre()
	M.RegistrarFallo(f, A, 10)
	exigir(M.PuedeForzar(c, "Ganzua", A, 11, f) ~= nil, "PuedeForzar respeta la espera")
	local g = {}
	for i = 0, F.Maximo - 1 do
		M.RegistrarFallo(g, A, i * (F.Espera + 1))
	end
	local ultimo = (F.Maximo - 1) * (F.Espera + 1)
	exigir(
		M.EsperaFallo(g, A, ultimo + F.Espera + 1) > 0,
		"con el máximo de fallos, bloqueado hasta salir de la ventana"
	)
	exigir(M.EsperaFallo(g, A, F.Ventana + 0.01) <= F.Espera, "el más viejo salió de la ventana")
end)

------------------------------------------------------------------------
-- Trampas
------------------------------------------------------------------------

prueba("trampas: solo las desarma quien las detectó, y la detección vence", function()
	local t = trampa()
	exigir(M.PuedeDesarmar(t, A, 0, true, {}) == "No la detectaste.", "sin detectar")
	M.MarcarDetectada(t, A, 30)
	exigir(M.LaVe(t, A, 10) and not M.LaVe(t, B, 10), "la ve A, no B")
	exigir(M.PuedeDesarmar(t, A, 10, true, {}) == nil, "A puede")
	exigir(not M.LaVe(t, A, 30), "a los 30 s deja de verla")
end)

prueba("trampas: las de aliados no se tocan; las de enemigos sí", function()
	local t = trampa({ Origen = "Jugador", Duenio = B })
	M.MarcarDetectada(t, A, 30)
	exigir(M.PuedeDesarmar(t, A, 0, false, {}) == "Es la trampa de un aliado.", "aliado")
	exigir(M.PuedeDesarmar(t, A, 0, true, {}) == nil, "enemigo, sí")
	local propia = trampa({ Origen = "Jugador", Duenio = A })
	M.MarcarDetectada(propia, A, 30)
	exigir(M.PuedeDesarmar(propia, A, 0, true, {}) ~= nil, "la propia tampoco")
	exigir(
		M.NuevaTrampa({ Id = "x", Instancia = "i", Dificultad = "Comun", Origen = "Jugador", AlFallar = "Armada" })
			== nil,
		"trampa de jugador sin dueño es inválida"
	)
end)

prueba("trampas: fallar el desarme la deja armada o la activa, según la trampa", function()
	local a = trampa()
	M.MarcarDetectada(a, A, 30)
	M.ReservarTrampa(a, A, 0, 10)
	exigir(M.FallarDesarme(a, A) == false and a.Estado == "Armada", "queda armada")
	local b = trampa({ AlFallar = "Activar" })
	M.MarcarDetectada(b, A, 30)
	M.ReservarTrampa(b, A, 0, 10)
	exigir(M.FallarDesarme(b, A) == true and b.Estado == "Activada", "se activa")
	exigir(not M.Disparar(b), "y no se vuelve a disparar")
end)

prueba("trampas: se disparan una sola vez, también durante un desarme", function()
	local t = trampa()
	M.MarcarDetectada(t, A, 30)
	M.ReservarTrampa(t, A, 0, 10)
	exigir(M.Disparar(t), "pisarla la dispara aunque alguien la desarme")
	exigir(not M.Disparar(t), "un solo disparo")
	exigir(not M.ConfirmarDesarme(t, A, 1), "y ya no se puede desarmar")
end)

prueba("trampas: chance de detección decrece con la dificultad", function()
	local anterior = 2
	for _, d in C.Orden do
		local p = M.ChanceDeteccion(d)
		exigir(p > 0 and p <= 1 and p <= anterior, `{d}: {p}`)
		anterior = p
	end
end)

------------------------------------------------------------------------
-- Minijuego
------------------------------------------------------------------------

prueba("ganzúa: una respuesta exacta y en tiempo real acierta", function()
	for _, dif in C.Orden do
		local d = G.Generar("d", dif, 100, semilla(7))
		exigir(#d.Clavijas == C.Ganzua[dif].Clavijas, `{dif}: clavijas`)
		local tiempos = respuestaPerfecta(d)
		local ok, motivo = G.Validar(d, tiempos, tiempos[#tiempos] + 0.05)
		exigir(ok, `{dif}: {motivo}`)
	end
end)

prueba("ganzúa: el cliente no puede decir 'acerté'", function()
	local d = G.Generar("d", "Rara", 0, semilla(3))
	exigir(not G.Validar(d, { Success = true }, 1), "{ Success = true } no es una respuesta")
	exigir(not G.Validar(d, true, 1), "true no es una respuesta")
	exigir(not G.Validar(d, nil, 1), "nil no es una respuesta")
end)

prueba("ganzúa: rechaza instantes en el futuro, fuera de tiempo, raros o demasiado juntos", function()
	local d = G.Generar("d", "Comun", 0, semilla(11))
	local bien = respuestaPerfecta(d)
	local llegada = bien[#bien] + 0.05
	exigir(not G.Validar(d, bien, bien[#bien] - 1), "un instante del futuro del servidor")
	exigir(not G.Validar(d, bien, d.Vence + 5), "llegó tarde")
	local nan = table.clone(bien)
	nan[1] = 0 / 0
	exigir(not G.Validar(d, nan, llegada), "NaN")
	local inf = table.clone(bien)
	inf[1] = math.huge
	exigir(not G.Validar(d, inf, llegada), "infinito")
	local antes = table.clone(bien)
	antes[1] = -1
	exigir(not G.Validar(d, antes, llegada), "antes de empezar")
	exigir(not G.Validar(d, { bien[1] }, llegada), "faltan instantes")
	local extra = table.clone(bien)
	extra.Hola = 1
	exigir(not G.Validar(d, extra, llegada), "claves de más")
	local desorden = { bien[2], bien[1] }
	exigir(not G.Validar(d, desorden, llegada), "desordenados")
	local juntos = { bien[1], bien[1] + C.Desafio.SeparacionMinima / 2 }
	exigir(not G.Validar(d, juntos, llegada), "más rápido que una persona")
end)

prueba("ganzúa: pulsar fuera de la ventana falla", function()
	local d = G.Generar("d", "Rara", 0, semilla(5))
	local tiempos = respuestaPerfecta(d)
	-- Mover la primera pulsación hasta que el indicador esté lejos de la clavija.
	local t = tiempos[1]
	while math.abs(G.Posicion(d, t) - d.Clavijas[1].Centro) <= d.Clavijas[1].Ancho do
		t -= 0.01
	end
	if t >= d.Inicio then
		tiempos[1] = t
		exigir(not G.Validar(d, tiempos, tiempos[#tiempos] + 0.05), "fuera de la ventana")
	end
end)

prueba("ganzúa: el indicador barre de 0 a 1 y vuelve", function()
	local d = { Inicio = 0, Velocidad = 1, Fase = 0, Clavijas = {}, Vence = 10 }
	exigir(G.Posicion(d, 0) == 0, "empieza en 0")
	exigir(math.abs(G.Posicion(d, 0.5) - 1) < 1e-9, "a mitad de barrido, 1")
	exigir(math.abs(G.Posicion(d, 1) - 0) < 1e-9, "un barrido completo vuelve a 0")
	exigir(math.abs(G.Posicion(d, 0.25) - 0.5) < 1e-9, "lineal")
end)

prueba("ganzúa: dificultad desconocida no genera", function()
	exigir(G.Generar("d", "Mitica", 0, semilla(1)) == nil, "nil")
end)

prueba("radial: el desarme respeta la detección, la reserva y la espera por fallos", function()
	local t = trampa()
	local fallos = {}
	exigir(M.DesarmeDesde(t, A, 5, false, fallos) == nil, "trampa oculta")
	M.MarcarDetectada(t, A, 60)
	M.MarcarDetectada(t, B, 20)
	exigir(M.DesarmeDesde(t, A, 5, false, fallos) == 5, "armada y detectada")
	exigir(M.ReservarTrampa(t, A, 5, 22), "reserva activa")
	exigir(M.DesarmeDesde(t, A, 6, false, fallos) == 22, "oculta hasta liberar la reserva")
	exigir(M.DesarmeDesde(t, B, 6, false, fallos) == nil, "la detección del otro vence antes")
	M.VencerTrampa(t, 22)
	M.RegistrarFallo(fallos, A, 22)
	exigir(M.DesarmeDesde(t, A, 22, false, fallos) == 22 + C.Fallos.Espera, "espera por fallo")
	exigir(M.DesarmeDesde(t, A, 60, false, fallos) == nil, "detección vencida")
end)

prueba("radial: una trampa visible de jugador solo es candidata si es hostil", function()
	local t = trampa({ Origen = "Jugador", Duenio = A })
	M.MarcarDetectada(t, A, 60)
	M.MarcarDetectada(t, B, 60)
	exigir(M.DesarmeDesde(t, A, 5, true, {}) == nil, "trampa propia")
	exigir(M.DesarmeDesde(t, B, 5, false, {}) == nil, "trampa aliada")
	exigir(M.DesarmeDesde(t, B, 5, true, {}) == 5, "trampa hostil")
end)
