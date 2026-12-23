--!nocheck
-- Integración ejecutada (sin Roblox): los módulos que deciden juntos, en el
-- mismo orden en que los usan CerradurasManager, TrampasManager y
-- DesafiosGanzua. NO reemplaza la prueba en Studio: acá no hay red, Humanoid,
-- ProximityPrompt ni reloj real; sí están las reglas reales, encadenadas.

local M = cargar("ReplicatedStorage/Modules/Mecanismos")
local G = cargar("ReplicatedStorage/Modules/Ganzua")
local C = cargar("ReplicatedStorage/Configs/MecanismosConfig")

local A, B, X = 1, 2, 3 -- dos del grupo y uno de afuera

local function semilla(s)
	local x = s
	return function()
		x = (x * 1103515245 + 12345) % 2147483648
		return x / 2147483648
	end
end

local function perfecta(d)
	local tiempos, t = {}, d.Inicio
	for i, c in d.Clavijas do
		t += C.Desafio.SeparacionMinima + 0.001
		while math.abs(G.Posicion(d, t) - c.Centro) >= c.Ancho / 4 do
			t += 0.001
		end
		tiempos[i] = t
	end
	return tiempos
end

-- Lo que hace CerradurasManager.Forzar + el AlResolver, sin Roblox.
local function forzar(cerr, usuario, ahora, fallos, responder)
	local motivo = M.PuedeForzar(cerr, "Ganzua", usuario, ahora, fallos)
	if motivo then
		return false, motivo
	end
	local p = C.Ganzua[cerr.Dificultad]
	local inicio = ahora + 0.5
	local hasta = inicio + p.Tiempo + C.Desafio.Tolerancia + C.Desafio.MargenReserva
	if not M.Reservar(cerr, usuario, ahora, hasta) then
		return false, "reservada"
	end
	local d = G.Generar("d" .. usuario, cerr.Dificultad, inicio, semilla(usuario * 7))
	local tiempos, llegada = responder(d)
	local ok = G.Validar(d, tiempos, llegada)
	if ok and M.Confirmar(cerr, usuario, llegada) then
		return true, nil
	end
	M.Liberar(cerr, usuario)
	if not ok then
		M.RegistrarFallo(fallos, usuario, llegada)
	end
	return false, "falló"
end

prueba("integración: cofre forzado por A, reclamado una vez por cada uno del grupo", function()
	local cofre = M.NuevaCerradura({ Id = "c", Instancia = "i", Tipo = "Cofre", Dificultad = "Rara" })
	local fallos = {}
	local ok = forzar(cofre, A, 0, fallos, function(d)
		local t = perfecta(d)
		return t, t[#t] + 0.05
	end)
	exigir(ok and cofre.Estado == "Desbloqueada", "A lo abre con una respuesta real")
	exigir(next(cofre.Reclamos) == nil, "abrir no entregó nada")
	exigir(M.Reclamar(cofre, A, true) and M.Reclamar(cofre, B, true), "A y B reclaman su parte")
	exigir(not M.Reclamar(cofre, A, true), "A no reclama dos veces (doble clic, dos prompts)")
	exigir(not M.Reclamar(cofre, X, false), "uno de afuera no reclama")
end)

prueba("integración: el desafío vencido no abre, libera y cuenta como fallo", function()
	local cofre = M.NuevaCerradura({ Id = "c", Instancia = "i", Tipo = "Cofre", Dificultad = "Comun" })
	local fallos = {}
	local ok = forzar(cofre, A, 0, fallos, function(d)
		local t = perfecta(d)
		return t, d.Vence + 5 -- la respuesta llegó tarde
	end)
	exigir(not ok and cofre.Estado == "Bloqueada", "no abrió y quedó libre")
	exigir(M.EsperaFallo(fallos, A, 1) > 0, "contó como fallo")
	exigir(M.PuedeForzar(cofre, "Ganzua", B, 1, fallos) == nil, "B puede intentarlo enseguida")
end)

prueba("integración: un «acerté» del cliente no abre nada", function()
	local cofre = M.NuevaCerradura({ Id = "c", Instancia = "i", Tipo = "Cofre", Dificultad = "Comun" })
	local ok = forzar(cofre, A, 0, {}, function(_d)
		return { Success = true }, 1
	end)
	exigir(not ok and cofre.Estado == "Bloqueada", "sigue cerrado")
end)

prueba("integración: el spam de intentos se frena", function()
	local cofre = M.NuevaCerradura({ Id = "c", Instancia = "i", Tipo = "Cofre", Dificultad = "Comun" })
	local fallos, t, intentos = {}, 0, 0
	for _ = 1, 50 do
		local _, motivo = forzar(cofre, A, t, fallos, function(_d)
			return {}, t + 1
		end)
		if motivo == "falló" then
			intentos += 1
		end
		t += 1
	end
	exigir(intentos <= C.Fallos.Maximo + 1, `en 50 s solo hubo {intentos} intentos de verdad`)
end)

prueba("integración: dos jugadores forzando a la vez, uno solo abre", function()
	local cofre = M.NuevaCerradura({ Id = "c", Instancia = "i", Tipo = "Cofre", Dificultad = "Comun" })
	exigir(M.Reservar(cofre, A, 0, 20), "A reserva")
	local ok, motivo = forzar(cofre, B, 0, {}, function(d)
		local t = perfecta(d)
		return t, t[#t]
	end)
	exigir(not ok and motivo == "Otro jugador la está forzando.", "B recibe el motivo y no abre")
end)

prueba("integración: trampa que salta durante un desarme cancela el desarme", function()
	local t =
		M.NuevaTrampa({ Id = "t", Instancia = "i", Dificultad = "Comun", Origen = "Mazmorra", AlFallar = "Armada" })
	M.MarcarDetectada(t, A, 30)
	exigir(M.ReservarTrampa(t, A, 0, 10), "A empieza a desarmar")
	exigir(M.Disparar(t), "B la pisa")
	exigir(not M.ConfirmarDesarme(t, A, 2), "el desarme de A ya no vale")
	exigir(not M.Disparar(t), "y no salta dos veces")
end)

prueba("integración: el arca legendaria sigue sellada con el jefe vivo, y después solo Cripto", function()
	local arca = M.NuevaCerradura({
		Id = "a",
		Instancia = "i",
		Tipo = "Cofre",
		Dificultad = "Legendaria",
		ProtegidaPorJefe = true,
	})
	exigir(not M.AbrirAlInstante(arca, A, 0, {}), "Cripto no abre con el jefe vivo")
	M.AlternativaCumplida(arca, "Jefe")
	exigir(M.PuedeForzar(arca, "Ganzua", A, 0, {}) ~= nil, "la ganzúa no abre lo legendario")
	exigir(M.AbrirAlInstante(arca, A, 0, {}), "Cripto sí, muerto el jefe")
end)
