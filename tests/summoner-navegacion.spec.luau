--!nocheck
-- Navegación de la entidad del Summoner (NavegacionInvocacion, puro).

local Nav = cargar("ReplicatedStorage/Modules/NavegacionInvocacion")
local P = Nav.Defecto
local DEST = Vector3.new(20, 0, 0)

prueba("nav: con camino libre va directo y descarta la ruta", function()
	local n = Nav.Nueva()
	exigir(Nav.Decidir(n, DEST, true, 0, P) == "MoverDirecto", "libre: directo")
	local k = Nav.Pedir(n, DEST, 0, P)
	Nav.Responder(n, k, true, { Vector3.new(5, 0, 0), DEST }, 0.5, P)
	exigir(n.Modo == "Ruta", "tenía ruta")
	exigir(Nav.Decidir(n, DEST, true, 1, P) == "MoverDirecto", "se liberó el camino: directo")
	exigir(n.Modo == "Directo" and #n.Waypoints == 0, "la ruta se tiró")
end)

prueba("nav: bloqueado pide ruta una vez y no apila pedidos", function()
	local n = Nav.Nueva()
	exigir(Nav.Decidir(n, DEST, false, 0, P) == "PedirRuta", "bloqueado: pide")
	Nav.Pedir(n, DEST, 0, P)
	exigir(Nav.Decidir(n, DEST, false, 0.25, P) == "Esperar", "en vuelo: espera")
	exigir(Nav.Decidir(n, DEST, false, 5, P) == "Esperar", "sigue en vuelo aunque pase el tiempo")
end)

prueba("nav: intervalo mínimo entre pedidos", function()
	local n = Nav.Nueva()
	local k = Nav.Pedir(n, DEST, 0, P)
	Nav.Termino(n)
	Nav.Responder(n, k, true, { DEST }, 0.1, P)
	Nav.Cancelar(n)
	exigir(Nav.Decidir(n, DEST, false, 0.5, P) == "Esperar", "antes del intervalo no pide")
	exigir(Nav.Decidir(n, DEST, false, P.IntervaloMinimo, P) == "PedirRuta", "al intervalo sí")
end)

prueba("nav: backoff exponencial con tope, y recuperar solo tras varios fallos", function()
	local n = Nav.Nueva()
	local t = 0
	local esperas = {}
	for i = 1, P.FallosParaRecuperar do
		exigir(Nav.Decidir(n, DEST, false, t, P) == "PedirRuta", `pide en el intento {i}`)
		local k = Nav.Pedir(n, DEST, t, P)
		Nav.Termino(n)
		Nav.Responder(n, k, false, nil, t, P)
		esperas[i] = n.ProximoPedido - t
		t = n.ProximoPedido
	end
	exigir(esperas[2] > esperas[1] and esperas[3] > esperas[2], "cada fallo espera más")
	exigir(Nav.Decidir(n, DEST, false, t, P) == "Recuperar", "tras los fallos: recuperación")
	for _ = 1, 20 do
		n.Fallos += 1
	end
	n.Fallos = 1
	local k = Nav.Pedir(n, DEST, 100, P)
	n.Fallos = 30
	Nav.Responder(n, k, false, nil, 100, P)
	exigir(n.ProximoPedido - 100 <= P.BackoffMaximo, "el backoff tiene tope")
end)

prueba("nav: una respuesta vieja se descarta", function()
	local n = Nav.Nueva()
	local k = Nav.Pedir(n, DEST, 0, P)
	Nav.CambiarClave(n, "otra")
	exigir(Nav.Responder(n, k, true, { DEST }, 1, P) == false, "la clave cambió: descartada")
	exigir(n.Modo == "Directo" and #n.Waypoints == 0, "no quedó la ruta vieja")
	local k2 = Nav.Pedir(n, DEST, 2, P)
	exigir(Nav.Responder(n, k, true, { DEST }, 2.1, P) == false, "otro número: descartada")
	exigir(Nav.Responder(n, k2, true, { DEST }, 2.2, P) == true, "la vigente sí")
end)

prueba("nav: cambiar la clave cancela la ruta pero no el intervalo ni el backoff", function()
	local n = Nav.Nueva()
	Nav.CambiarClave(n, Nav.Clave(1, "Seguir", nil, "A"))
	local k = Nav.Pedir(n, DEST, 0, P)
	Nav.Termino(n)
	Nav.Responder(n, k, false, nil, 0, P)
	exigir(n.Fallos == 1, "un fallo")
	exigir(not Nav.CambiarClave(n, Nav.Clave(1, "Seguir", nil, "A")), "la misma clave no cancela")
	-- Cada parte de la clave cuenta como cambio.
	for _, clave in
		{
			Nav.Clave(2, "Seguir", nil, "A"),
			Nav.Clave(2, "Atacar", nil, "A"),
			Nav.Clave(2, "Atacar", "npc1", "A"),
			Nav.Clave(2, "Atacar", "npc1", "B"),
		}
	do
		exigir(Nav.CambiarClave(n, clave), `{clave} cambia`)
		exigir(n.PedidoEnVuelo == nil and n.Modo == "Directo", "ruta cancelada")
		exigir(n.Fallos == 1 and n.ProximoPedido >= P.IntervaloMinimo, "intervalo y fallos intactos")
	end
end)

prueba("nav: alternar órdenes no fuerza un pedido por paso (abuso del presupuesto)", function()
	local n = Nav.Nueva()
	local pedidos = 0
	for i = 0, 39 do -- 10 s de pasos de 0,25 s alternando la orden
		local t = i * 0.25
		Nav.CambiarClave(n, Nav.Clave(1, if i % 2 == 0 then "Seguir" else "Mantener", nil, "A"))
		if Nav.Decidir(n, DEST, false, t, P) == "PedirRuta" then
			pedidos += 1
			local k = Nav.Pedir(n, DEST, t, P)
			Nav.Termino(n)
			Nav.Responder(n, k, false, nil, t, P)
		end
	end
	exigir(pedidos <= 6, `pidió {pedidos} rutas en 10 s`)
end)

prueba("nav: no empieza otro cálculo mientras corre el anterior", function()
	local n = Nav.Nueva()
	Nav.Pedir(n, DEST, 0, P)
	Nav.CambiarClave(n, "otra") -- la respuesta ya no va a servir...
	exigir(Nav.Decidir(n, DEST, false, 5, P) == "Esperar", "...pero el cálculo sigue en la Path")
	Nav.Termino(n)
	exigir(Nav.Decidir(n, DEST, false, 5, P) == "PedirRuta", "terminado, sí")
end)

prueba("nav: una recuperación fallida espera el backoff", function()
	local n = Nav.Nueva()
	n.Fallos = P.FallosParaRecuperar
	exigir(Nav.Decidir(n, DEST, false, 0, P) == "Recuperar", "recupera")
	Nav.RecuperacionFallida(n, 0, P)
	exigir(Nav.Decidir(n, DEST, false, 0.25, P) == "Esperar", "no reintenta en el paso siguiente")
	exigir(Nav.Decidir(n, DEST, false, P.BackoffMaximo, P) == "Recuperar", "después del backoff, otra vez")
end)

prueba("nav: la ruta caduca o se recalcula si el destino se mueve", function()
	local n = Nav.Nueva()
	local k = Nav.Pedir(n, DEST, 0, P)
	Nav.Termino(n)
	Nav.Responder(n, k, true, { Vector3.new(5, 0, 0), DEST }, 0, P)
	exigir(Nav.Decidir(n, DEST, false, 1, P) == "SeguirRuta", "vigente")
	exigir(
		Nav.Decidir(n, DEST + Vector3.new(P.DesvioDestino + 1, 0, 0), false, 1.5, P) == "PedirRuta",
		"el destino se movió"
	)
	local k2 = Nav.Pedir(n, DEST, 2, P)
	Nav.Termino(n)
	Nav.Responder(n, k2, true, { DEST }, 2, P)
	exigir(Nav.Decidir(n, DEST, false, 2 + P.Caducidad + 0.1, P) == "PedirRuta", "caducó")
end)

prueba("nav: sigue los waypoints en orden y termina", function()
	local n = Nav.Nueva()
	local a, b = Vector3.new(10, 0, 0), Vector3.new(10, 0, 10)
	local k = Nav.Pedir(n, b, 0, P)
	Nav.Responder(n, k, true, { Vector3.new(0, 0, 0), a, b }, 0, P)
	exigir(Nav.Siguiente(n, Vector3.new(0, 3, 0), P) == a, "salta el primero (ya está ahí, la altura no cuenta)")
	exigir(Nav.Siguiente(n, Vector3.new(9, 0, 1), P) == b, "llegó a a")
	exigir(Nav.Siguiente(n, Vector3.new(10, 0, 9), P) == nil, "terminó")
	exigir(not Nav.RutaVigente(n, b, 0.1, P), "una ruta terminada no está vigente")
end)

prueba("nav: sin avanzar con ruta se considera bloqueada", function()
	local n = Nav.Nueva()
	local k = Nav.Pedir(n, DEST, 0, P)
	Nav.Responder(n, k, true, { DEST }, 0, P)
	local quieta = Vector3.new(1, 0, 0)
	exigir(not Nav.Avance(n, quieta, 0, P), "primer dato")
	exigir(not Nav.Avance(n, quieta, 1, P), "todavía no")
	exigir(Nav.Avance(n, quieta, 2.1, P), "bloqueada")
	exigir(n.Modo == "Directo" and n.Fallos == 1, "cancelada y cuenta como fallo")
	-- Moviéndose, nunca se bloquea.
	local m = Nav.Nueva()
	local k2 = Nav.Pedir(m, DEST, 0, P)
	Nav.Responder(m, k2, true, { DEST }, 0, P)
	for i = 0, 20 do
		exigir(not Nav.Avance(m, Vector3.new(i, 0, 0), i * 0.25, P), `se movía en {i}`)
	end
end)

prueba("nav: presupuesto global con ráfaga y recarga", function()
	local p = Nav.NuevoPresupuesto(4, 2)
	exigir(Nav.Gastar(p, 0) and Nav.Gastar(p, 0), "ráfaga de 2")
	exigir(not Nav.Gastar(p, 0), "sin fichas")
	exigir(Nav.Gastar(p, 0.25), "recarga 4 por segundo")
	exigir(not Nav.Gastar(p, 0.25), "una sola por cuarto de segundo")
	exigir(Nav.Gastar(p, 10) and Nav.Gastar(p, 10) and not Nav.Gastar(p, 10), "la ráfaga no pasa su tope")
end)

prueba("nav: destinos inválidos no hacen nada", function()
	local n = Nav.Nueva()
	exigir(Nav.Decidir(n, Vector3.new(0 / 0, 0, 0), false, 0, P) == "Esperar", "NaN")
	exigir(Nav.Decidir(n, Vector3.new(math.huge, 0, 0), true, 0, P) == "Esperar", "infinito")
end)

prueba("nav: recuperar reinicia todo", function()
	local n = Nav.Nueva()
	n.Fallos = 5
	n.ProximoPedido = 99
	Nav.Recuperado(n, 3)
	exigir(n.Fallos == 0 and n.ProximoPedido == 3 and n.Modo == "Directo", "de cero")
end)
