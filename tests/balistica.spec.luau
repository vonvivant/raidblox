--!nocheck
-- Física del proyectil (Balistica), tensión del arco (Tension) y libro de
-- munición (Municion). Todo puro: lo que acá se prueba es lo mismo que corre
-- en el servidor.

local B = cargar("ReplicatedStorage/Modules/Balistica")
local T = cargar("ReplicatedStorage/Modules/Tension")
local M = cargar("ReplicatedStorage/Modules/Municion")
local A = cargar("ReplicatedStorage/Configs/ArqueroConfig")

local function cerca(a: number, b: number, tol: number?): boolean
	return math.abs(a - b) <= (tol or 1e-6)
end

local NAN = 0 / 0
local INF = math.huge
local O = Vector3.new(0, 0, 0)

------------------------------------------------------------------ balística

prueba("balística: sin gravedad va en línea recta", function()
	local p = B.Posicion(O, Vector3.new(10, 0, 0), 0, 2)
	exigir(cerca(p.X, 20) and cerca(p.Y, 0), `fue a {p}`)
end)

prueba("balística: la gravedad hace caer ½·g·t²", function()
	local p = B.Posicion(O, Vector3.new(100, 0, 0), 60, 1)
	exigir(cerca(p.X, 100) and cerca(p.Y, -30), `fue a {p}`)
	local v = B.Velocidad(Vector3.new(100, 0, 0), 60, 1)
	exigir(cerca(v.Y, -60), "la velocidad vertical crece con g")
end)

prueba("balística: muchos pasos chicos dan la posición exacta", function()
	local pos, vel = O, Vector3.new(80, 40, 0)
	for _ = 1, 60 do
		pos, vel = B.Paso(pos, vel, 60, 1 / 60)
	end
	local exacta = B.Posicion(O, Vector3.new(80, 40, 0), 60, 1)
	exigir((pos - exacta).Magnitude < 1e-6, `deriva {(pos - exacta).Magnitude}`)
end)

prueba("balística: subpasos acotados, y cero con tiempos inválidos", function()
	exigir(B.Subpasos(1 / 30, 1 / 60) == 2, "1/30 s son dos subpasos de 1/60")
	exigir(B.Subpasos(1 / 60, 1 / 60) == 1, "un paso justo es un subpaso")
	exigir(B.Subpasos(10, 1 / 60) == 16, "un frame enorme no hace cientos de raycasts")
	exigir(B.Subpasos(NAN, 1 / 60) == 0 and B.Subpasos(-1, 1 / 60) == 0, "tiempos inválidos")
	exigir(B.Subpasos(INF, 1 / 60) == 0, "infinito")
end)

prueba("balística: rechaza direcciones NaN, infinitas o nulas", function()
	local mirada = Vector3.new(0, 0, -1)
	exigir(B.DireccionValida(Vector3.new(NAN, 0, -1), mirada, 100) == nil, "NaN")
	exigir(B.DireccionValida(Vector3.new(INF, 0, -1), mirada, 100) == nil, "infinito")
	exigir(B.DireccionValida(Vector3.new(0, 0, 0), mirada, 100) == nil, "nula")
	exigir(B.DireccionValida(Vector3.new(1e-5, 0, 0), mirada, 100) == nil, "degenerada")
	local d = B.DireccionValida(Vector3.new(0, 0, -5), mirada, 100)
	exigir(d and cerca(d.Magnitude, 1), "una válida sale unitaria")
end)

prueba("balística: no se dispara para atrás de donde mira el personaje", function()
	local mirada = Vector3.new(0, 0, -1)
	exigir(B.DireccionValida(Vector3.new(0, 0, 1), mirada, 100) == nil, "180° atrás")
	exigir(B.DireccionValida(Vector3.new(1, 0, -1), mirada, 100) ~= nil, "45° al costado vale")
	exigir(B.DireccionValida(Vector3.new(0, 1, 0), mirada, 100) ~= nil, "vertical vale (no hay horizontal)")
end)

prueba("balística: DireccionHacia apunta de modo que la flecha pasa por el punto", function()
	local v, g = 180, 60
	local punto = Vector3.new(0, 2, -80)
	local dir = B.DireccionHacia(O, punto, v, g)
	exigir(dir ~= nil, "hay solución")
	local v0 = dir * v
	local horiz = Vector3.new(v0.X, 0, v0.Z).Magnitude
	local t = 80 / horiz
	local llega = B.Posicion(O, v0, g, t)
	exigir((llega - punto).Magnitude < 0.05, `pasa a {(llega - punto).Magnitude} studs del punto`)
	exigir(dir.Y > 0, "compensa la caída apuntando un poco arriba")
end)

prueba("balística: fuera de alcance tira a 45° hacia el punto", function()
	local dir = B.DireccionHacia(O, Vector3.new(0, 0, -5000), 50, 60)
	exigir(dir and cerca(dir.Y, math.sin(math.rad(45)), 1e-3), "tiro de máximo alcance")
	exigir(B.DireccionHacia(O, O, 50, 60) == nil, "punto encima del origen: sin dirección")
	exigir(B.DireccionHacia(O, Vector3.new(NAN, 0, 0), 50, 60) == nil, "punto NaN")
end)

prueba("balística: abanico de tres, simétrico y con la central intacta", function()
	local dirs = B.Abanico(Vector3.new(0, 0, -1), 3, 30)
	exigir(#dirs == 3, "tres direcciones")
	exigir(cerca(dirs[2].Z, -1) and cerca(dirs[2].X, 0), "la del medio es la original")
	exigir(cerca(dirs[1].X, -dirs[3].X) and cerca(dirs[1].Z, dirs[3].Z), "simétrico")
	local ang = math.deg(math.acos(dirs[1]:Dot(dirs[3])))
	exigir(cerca(ang, 30, 1e-3), `apertura {ang}°`)
	exigir(#B.Abanico(Vector3.new(0, 0, -1), 1, 30) == 1, "con una, una")
end)

prueba("balística: la tensión cambia la velocidad del arco, no la de la ballesta", function()
	local arco = A.Balance.Perfiles.Arco
	local llena = B.Parametros(arco, nil, 1)
	local media = B.Parametros(arco, nil, 0.5)
	local nada = B.Parametros(arco, nil, 0)
	exigir(cerca(llena.Velocidad, arco.Velocidad), "tensión llena: velocidad del perfil")
	exigir(nada.Velocidad < media.Velocidad and media.Velocidad < llena.Velocidad, "crece con la tensión")
	exigir(cerca(nada.Velocidad, arco.Velocidad * arco.TensionMinimaFactor), "piso")
	local ballesta = A.Balance.Perfiles.Ballesta
	exigir(cerca(B.Parametros(ballesta, nil, 0).Velocidad, ballesta.Velocidad), "la ballesta no se tensa")
	exigir(cerca(B.Parametros(arco, nil, NAN).Velocidad, nada.Velocidad), "tensión NaN cuenta como 0")
	exigir(cerca(B.Parametros(arco, nil, 7).Velocidad, llena.Velocidad), "tensión > 1 se recorta")
	local rail = B.Parametros(arco, { FactorVelocidad = 2, FactorGravedad = 0 }, 1)
	exigir(cerca(rail.Velocidad, arco.Velocidad * 2) and rail.Gravedad == 0, "modificadores de la habilidad")
end)

prueba("balística: el daño cae con la distancia entre efectivo y máximo", function()
	exigir(B.FactorDistancia(10, 60, 120, 0.6) == 1, "cerca: completo")
	exigir(B.FactorDistancia(60, 60, 120, 0.6) == 1, "justo en el efectivo: completo")
	exigir(cerca(B.FactorDistancia(90, 60, 120, 0.6), 0.8), "a mitad: 0,8")
	exigir(B.FactorDistancia(500, 60, 120, 0.6) == 0.6, "lejos: el piso")
end)

prueba("balística: distancia entre la flecha y el eje de un personaje", function()
	-- Flecha horizontal a la altura del pecho; personaje parado en x = 5.
	local d, s = B.DistanciaSegmentos(
		Vector3.new(0, 1, 0),
		Vector3.new(10, 1, 0),
		Vector3.new(5, -2, 0.5),
		Vector3.new(5, 2, 0.5)
	)
	exigir(cerca(d, 0.5) and cerca(s, 0.5), `d={d} s={s}`)
	-- Pasa por arriba de la cabeza.
	local d2 =
		B.DistanciaSegmentos(Vector3.new(0, 6, 0), Vector3.new(10, 6, 0), Vector3.new(5, -2, 0), Vector3.new(5, 2, 0))
	exigir(cerca(d2, 4), `por arriba: {d2}`)
	-- Segmento de largo cero (flecha quieta).
	local d3 =
		B.DistanciaSegmentos(Vector3.new(5, 0, 3), Vector3.new(5, 0, 3), Vector3.new(5, -2, 0), Vector3.new(5, 2, 0))
	exigir(cerca(d3, 3), `quieta: {d3}`)
	-- El personaje queda detrás del final del subpaso: el punto más cercano es el final.
	local d4, s4 =
		B.DistanciaSegmentos(Vector3.new(0, 0, 0), Vector3.new(4, 0, 0), Vector3.new(10, -2, 0), Vector3.new(10, 2, 0))
	exigir(cerca(d4, 6) and cerca(s4, 1), `detrás: {d4} {s4}`)
end)

------------------------------------------------------------------ tensión

local SOSTEN, RECUP = 6, 0.15

prueba("tensión: 0,8 s reales del servidor para Disparo Preciso", function()
	local t = T.Nueva()
	exigir(T.Tensar(t, 100, "DisparoPreciso", "arma1", 0.8, SOSTEN), "empieza a tensar")
	exigir(T.Actualizar(t, 100.5, SOSTEN) == "Drawing", "a los 0,5 s está tensando")
	local ok, _, motivo = T.Soltar(t, 100.5, "DisparoPreciso", "arma1", 0.8, SOSTEN, RECUP)
	exigir(not ok and motivo == "Soltaste antes de tiempo.", "a los 0,5 s no dispara")
	exigir(t.Estado == "Cancelled", "y la tensión se pierde")
end)

prueba("tensión: cargada a los 0,8 s y un solo disparo por tensión", function()
	local t = T.Nueva()
	T.Tensar(t, 10, "DisparoPreciso", "arma1", 0.8, SOSTEN)
	exigir(T.Actualizar(t, 10.8, SOSTEN) == "Charged", "a los 0,8 s: Charged")
	local ok, carga = T.Soltar(t, 10.9, "DisparoPreciso", "arma1", 0.8, SOSTEN, RECUP)
	exigir(ok and carga == 1, "suelta con carga completa")
	exigir(t.Estado == "Releasing", "queda soltando")
	local ok2, _, motivo2 = T.Soltar(t, 10.91, "DisparoPreciso", "arma1", 0.8, SOSTEN, RECUP)
	exigir(not ok2 and motivo2 == "Ya soltaste.", "un segundo soltar no crea otra flecha")
	T.Confirmar(t, 10.91, RECUP)
	exigir(t.Estado == "Recovering", "recupera")
	exigir(not T.Tensar(t, 11, "DisparoPreciso", "arma1", 0.8, SOSTEN), "no re-tensa durante la recuperación")
	exigir(T.Actualizar(t, 11.1, SOSTEN) == "Idle", "después vuelve a Idle")
end)

prueba("tensión: soltar sin tensar, tarde, o con otra habilidad o arma no dispara", function()
	local t = T.Nueva()
	exigir(not T.Soltar(t, 5, "DisparoPreciso", "arma1", 0.8, SOSTEN, RECUP), "sin tensar")
	T.Tensar(t, 5, "DisparoPreciso", "arma1", 0.8, SOSTEN)
	exigir(not T.Soltar(t, 6, "DisparoPreciso", "arma2", 0.8, SOSTEN, RECUP), "otra arma")
	T.Actualizar(t, 7, SOSTEN)
	T.Tensar(t, 7, "DisparoPreciso", "arma1", 0.8, SOSTEN)
	exigir(not T.Soltar(t, 8, "DisparoRapido", "arma1", 0.8, SOSTEN, RECUP), "otra habilidad")
	T.Actualizar(t, 9, SOSTEN)
	T.Tensar(t, 9, "DisparoPreciso", "arma1", 0.8, SOSTEN)
	exigir(T.Actualizar(t, 9 + 0.8 + SOSTEN + 0.01, SOSTEN) == "Cancelled", "sostener de más la cancela")
	exigir(t.Motivo == "Expirada", "por expirada")
	exigir(not T.Soltar(t, 9 + 0.8 + SOSTEN + 0.02, "DisparoPreciso", "arma1", 0.8, SOSTEN, RECUP), "tarde")
end)

prueba("tensión: no se re-tensa encima de una tensión, y se cancela por motivo", function()
	local t = T.Nueva()
	T.Tensar(t, 1, "DisparoPreciso", "a", 0.8, SOSTEN)
	exigir(not T.Tensar(t, 1.1, "DisparoPreciso", "a", 0.8, SOSTEN), "ya está tensando")
	exigir(T.Cancelar(t, 1.2, "Muerte", RECUP), "cancelar por muerte")
	exigir(t.Estado == "Cancelled" and t.Motivo == "Muerte", "motivo guardado")
	exigir(not T.Cancelar(t, 1.3, "Otra", RECUP), "cancelar dos veces no hace nada")
	exigir(not T.Cancelar(T.Nueva(), 0, "Nada", RECUP), "sin tensión no hay que cancelar")
end)

prueba("tensión: tiempos NaN o infinitos no tensan ni sueltan", function()
	local t = T.Nueva()
	exigir(not T.Tensar(t, NAN, "x", "a", 0.8, SOSTEN), "ahora NaN")
	exigir(not T.Tensar(t, 1, "x", "a", INF, SOSTEN), "requerida infinita")
	exigir(not T.Tensar(t, 1, "x", "a", -1, SOSTEN), "requerida negativa")
	T.Tensar(t, 1, "x", "a", 0.8, SOSTEN)
	exigir(not T.Soltar(t, NAN, "x", "a", 0.8, SOSTEN, RECUP), "soltar en NaN")
	exigir(t.Estado == "Drawing", "un soltar inválido no rompe la tensión")
end)

prueba("tensión: la carga va de 0 a 1 en el tiempo requerido", function()
	local t = T.Nueva()
	T.Tensar(t, 0, "x", "a", 0.8, SOSTEN)
	exigir(cerca(T.Carga(t, 0.4), 0.5), "a la mitad")
	exigir(T.Carga(t, 3) == 1, "tope 1")
	exigir(T.Carga(T.Nueva(), 3) == 0, "sin tensar, 0")
end)

prueba("tensión: la ballesta respeta su recarga entre disparos", function()
	local ok, lista = T.SoltarBallesta(0, 10, 0.9)
	exigir(ok and cerca(lista, 10.9), "primer disparo")
	local ok2 = T.SoltarBallesta(lista, 10.5, 0.9)
	exigir(not ok2, "antes de la recarga no")
	exigir((T.SoltarBallesta(lista, 10.9, 0.9)), "a tiempo sí")
	exigir(not T.SoltarBallesta(0, NAN, 0.9), "NaN no")
end)

------------------------------------------------------------------ munición

prueba("munición: costo entero y al menos uno", function()
	exigir(M.Costo(nil) == 1 and M.Costo(3) == 3, "por defecto 1")
	exigir(M.Costo(0) == 1 and M.Costo(-4) == 1, "nunca gratis")
	exigir(M.Costo(2.7) == 2 and M.Costo(NAN) == 1 and M.Costo(INF) == 1, "sin fracciones ni NaN")
end)

prueba("munición: un reembolso por disparo, nunca dos", function()
	local libro = M.Libro()
	exigir(M.Anotar(libro, "d1", "Flecha", 3, 0), "anota")
	exigir(not M.Anotar(libro, "d1", "Flecha", 3, 0), "el mismo id no se anota dos veces")
	local item, cant = M.Reembolsar(libro, "d1")
	exigir(item == "Flecha" and cant == 3, "devuelve lo cobrado")
	local item2, cant2 = M.Reembolsar(libro, "d1")
	exigir(item2 == nil and cant2 == 0, "la segunda vez no devuelve nada")
	exigir(M.Reembolsar(libro, "nunca") == nil, "lo que no se cobró no se devuelve")
end)

prueba("munición: el libro olvida lo viejo sin crecer sin límite", function()
	local libro = M.Libro(3)
	for i = 1, 10 do
		M.Anotar(libro, `d{i}`, "Flecha", 1, i)
	end
	exigir(#libro.Orden == 3, "recuerda solo los últimos")
	exigir(M.Reembolsar(libro, "d1") == nil, "lo olvidado no se reembolsa")
	exigir(M.Reembolsar(libro, "d10") == "Flecha", "lo reciente sí")
end)

------------------------------------------------------------------ hito C

local G = cargar("ReplicatedStorage/Modules/Geometria")

prueba("voltereta: exactamente 5 studs hacia atrás, en el plano", function()
	local d = G.DestinoVoltereta(Vector3.new(10, 3, 10), Vector3.new(0, 0, -1), 5)
	exigir(d and cerca(d.X, 10) and cerca(d.Y, 3) and cerca(d.Z, 15), `fue a {d}`)
	local d2 = G.DestinoVoltereta(Vector3.new(0, 0, 0), Vector3.new(3, 4, 4), 5)
	exigir(
		d2 and cerca(Vector3.new(d2.X, 0, d2.Z).Magnitude, 5) and cerca(d2.Y, 0),
		"mirar en diagonal: igual 5 en el plano"
	)
	exigir(G.DestinoVoltereta(O, Vector3.new(0, 1, 0), 5) == nil, "mirando al cielo no hay atrás")
	exigir(G.DestinoVoltereta(O, Vector3.new(0, 0, -1), NAN) == nil, "distancia NaN")
	exigir(G.DestinoVoltereta(O, Vector3.new(0, 0, -1), -5) == nil, "distancia negativa")
end)

prueba("retroceso: 4 studs pretendidos, después más corto, en la dirección de la flecha", function()
	local lista = G.DestinosRetroceso(Vector3.new(0, 2, 0), Vector3.new(10, -3, 0), 4, 1, 1)
	exigir(#lista == 4, `{#lista} candidatos`)
	exigir(cerca(lista[1].X, 4) and cerca(lista[1].Y, 2), "el primero, 4 studs y sin bajar")
	exigir(cerca(lista[4].X, 1), "el último, 1 stud")
	exigir(#G.DestinosRetroceso(O, Vector3.new(0, -1, 0), 4, 1, 1) == 0, "flecha vertical: no empuja")
	exigir(#G.DestinosRetroceso(O, Vector3.new(1, 0, 0), 4, 0, 1) == 0, "paso 0 no hace un bucle infinito")
end)

prueba("perforante menor: dos enemigos alineados, nunca un tercero", function()
	local golpeados, pegados = {}, {}
	local toques = { { Id = "a", S = 0.2 }, { Id = "b", S = 0.5 }, { Id = "c", S = 0.8 } }
	local n, fin = B.ResolverToques(toques, 2, golpeados, 0, 1, function(id)
		table.insert(pegados, id)
		return true
	end)
	exigir(n == 2 and fin == 0.5, `impactos {n}, termina en {fin}`)
	exigir(#pegados == 2 and pegados[1] == "a" and pegados[2] == "b", "a y b, en orden")
	exigir(not golpeados.c, "el tercero ni se tocó")
end)

prueba("perforante menor: la pared antes del segundo lo protege", function()
	local pegados = {}
	local n, fin = B.ResolverToques({ { Id = "a", S = 0.2 }, { Id = "b", S = 0.7 } }, 0.5, {}, 0, 1, function(id)
		table.insert(pegados, id)
		return true
	end)
	exigir(n == 1 and fin == nil and #pegados == 1, "solo el de este lado de la pared; la pared la termina después")
end)

prueba("perforante menor: el mismo enemigo no recibe dos veces de una flecha", function()
	local golpeados, veces = {}, 0
	local function pegar()
		veces += 1
		return true
	end
	local n = B.ResolverToques({ { Id = "a", S = 0.1 } }, 2, golpeados, 0, 1, pegar)
	n = B.ResolverToques({ { Id = "a", S = 0.3 } }, 2, golpeados, n, 1, pegar) -- subpaso siguiente
	exigir(veces == 1 and n == 1, `le pegó {veces} veces`)
end)

prueba("perforante menor: un objetivo rechazado (aliado, invisible) no gasta penetración", function()
	local pegados = {}
	local n, fin = B.ResolverToques(
		{ { Id = "aliado", S = 0.1 }, { Id = "a", S = 0.3 }, { Id = "b", S = 0.6 } },
		2,
		{},
		0,
		1,
		function(id)
			if id == "aliado" then
				return false
			end
			table.insert(pegados, id)
			return true
		end
	)
	exigir(n == 2 and fin == 0.6 and #pegados == 2, "atraviesa al aliado y pega a los dos enemigos")
end)

prueba("disparo común: sin penetración se clava en el primero; sin toques sigue de largo", function()
	local n, fin = B.ResolverToques({ { Id = "a", S = 0.4 }, { Id = "b", S = 0.6 } }, 2, {}, 0, 0, function()
		return true
	end)
	exigir(n == 1 and fin == 0.4, "se clava en el primero")
	local n2, fin2 = B.ResolverToques({}, 2, {}, 0, 0, function()
		return true
	end)
	exigir(n2 == 0 and fin2 == nil, "impacto fallido: sigue volando")
end)

prueba("objetivo móvil: la flecha alcanza a un enemigo que cruza caminando", function()
	-- Enemigo a 40 studs cruzando a 16 studs/s; la flecha sale apuntada a
	-- donde va a estar (como apunta el jugador). La física del servidor tiene
	-- que encontrarlo con los mismos subpasos que usa ProyectilesManager.
	local v, g = 180, 60
	local destino = Vector3.new(16 * (40 / 180), 0, -40)
	local dir = B.DireccionHacia(O, destino, v, g)
	local pos, vel = O, dir * v
	local enemigo = Vector3.new(0, 0, -40)
	local tocado = false
	for _ = 1, 120 do
		local dt = 1 / 60
		for _ = 1, B.Subpasos(dt, 1 / 60) do
			local nueva, nv = B.Paso(pos, vel, g, dt)
			local d =
				B.DistanciaSegmentos(pos, nueva, enemigo - Vector3.new(0, 2.6, 0), enemigo + Vector3.new(0, 2.2, 0))
			if d <= 1.3 + 0.6 then
				tocado = true
			end
			pos, vel = nueva, nv
		end
		enemigo = enemigo + Vector3.new(16 * dt, 0, 0)
		if tocado then
			break
		end
	end
	exigir(tocado, "la flecha tendría que alcanzarlo")
end)

prueba("abanico: tres direcciones finitas y distintas, tres de munición", function()
	local A3 = A.Habilidades[7]
	exigir(A3.Id == "AbanicoTresFlechas", "la 7 es el abanico")
	local dirs = B.Abanico(Vector3.new(0, 0, -1), A3.Balistica.Proyectiles, A3.Balistica.Abanico)
	exigir(#dirs == 3, "tres")
	for i, d in dirs do
		exigir(B.Finito(d) and cerca(d.Magnitude, 1), `dirección {i} válida`)
		exigir(
			B.DireccionValida(d, Vector3.new(0, 0, -1), A.Balance.Proyectiles.DesvioMaximo) ~= nil,
			"dentro del desvío"
		)
	end
	exigir(M.Costo(A3.Balistica.Municion) == 3, "cobra exactamente 3")
end)

prueba("presupuesto: el grupo entra entero o no entra", function()
	exigir(B.HayLugar(0, 0, 3, 300, 12), "vacío: entra")
	exigir(not B.HayLugar(0, 10, 3, 300, 12), "con 10 propios y tope 12, un abanico de 3 no sale (ni parcial)")
	exigir(B.HayLugar(0, 9, 3, 300, 12), "con 9 propios, justo")
	exigir(not B.HayLugar(298, 0, 3, 300, 12), "servidor saturado")
	exigir(not B.HayLugar(0, 0, 0, 300, 12) and not B.HayLugar(0, 0, NAN, 300, 12), "n inválido")
end)

prueba("instinto: ×1,2 solo al ataque básico y solo mientras dura", function()
	local f = A.Balance.Instinto.Factor
	exigir(f == 1.2 and A.Balance.Instinto.Duracion == 6, "documento: 20 % durante 6 s")
	exigir(B.FactorAlcanceBasico(true, 106, 100, f) == 1.2, "básico, vigente")
	exigir(B.FactorAlcanceBasico(false, 106, 100, f) == 1, "otra habilidad: igual")
	exigir(B.FactorAlcanceBasico(true, 106, 106, f) == 1, "venció")
	exigir(B.FactorAlcanceBasico(true, nil, 100, f) == 1, "sin instinto")
	local basicos = 0
	for _, h in A.Habilidades do
		if h.AtaqueBasico then
			basicos += 1
			exigir(h.Categoria == 1, `{h.Id} es básico y no es de Cat I`)
		end
	end
	exigir(
		basicos == 1 and A.Habilidades[1].AtaqueBasico,
		"el único básico es Disparo Rápido: las ultis no se estiran"
	)
end)

prueba("conmoción: el ralentizar del documento, solo en el impacto", function()
	local h = A.Habilidades[3]
	exigir(h.Balistica ~= nil and h.Especial == "Disparo", "es una flecha balística (los efectos van al impactar)")
	exigir(h.EfectosPropios == nil, "nada se aplica al lanzar")
end)

prueba("latencia: el servidor mide la tensión con su reloj, no con el del cliente", function()
	local t = T.Nueva()
	T.Tensar(t, 50, "DisparoPreciso", "a", 0.8, SOSTEN) -- el pedido llegó tarde: cuenta desde 50
	exigir(not T.Soltar(t, 50.5, "DisparoPreciso", "a", 0.8, SOSTEN, RECUP), "aunque el cliente haya tensado antes")
	local t2 = T.Nueva()
	T.Tensar(t2, 50, "DisparoPreciso", "a", 0.8, SOSTEN)
	exigir(
		(T.Soltar(t2, 50.9, "DisparoPreciso", "a", 0.8, SOSTEN, RECUP)),
		"un soltar demorado pero dentro del sostén sirve"
	)
end)

prueba("desconexión: cancelar deja la cuerda sin disparo pendiente", function()
	local t = T.Nueva()
	T.Tensar(t, 1, "DisparoPreciso", "a", 0.8, SOSTEN)
	exigir(T.Cancelar(t, 1.5, "Desconexion", RECUP), "cancela")
	exigir(not T.Soltar(t, 2, "DisparoPreciso", "a", 0.8, SOSTEN, RECUP), "ya no dispara")
end)
