--!nocheck
-- Barras expandibles: arrastrar y soltar (13/12). Pruebas puras de
-- BarrasVisuales.Arrastre (qué pide soltar una tarjeta o una habilidad del
-- catálogo, con la misma validación que el servidor) y de ArrastreTarjetas
-- (estado, umbral, cancelaciones y desplazamiento automático). Lo visual
-- (tarjeta flotante, resaltados, mouse, táctil y mando) va al guion de Studio.

local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local BV = cargar("ReplicatedStorage/Modules/BarrasVisuales")
local A = cargar("ReplicatedStorage/Modules/ArrastreTarjetas")

local CLASE = "Chatarrero"
local EQ = ClassConfig.BarrasPorDefecto(CLASE)

local function cats()
	local c = {}
	for _, h in ClassConfig.Clases[CLASE].Habilidades do
		local k = h.Categoria or 1
		c[k] = c[k] or {}
		table.insert(c[k], h.Id)
	end
	return c
end
local C = cats()

-- Aplica de verdad lo que pidió el arrastre (como el servidor).
local function soltar(d, origen, f, s)
	local r, args, motivo = BV.Arrastre(CLASE, d, EQ, origen, f, s)
	if r ~= "Pedir" then
		return d, r, motivo
	end
	local p = BV.LeerPedido(table.unpack(args, 1, 7))
	local nueva, m = BV.Aplicar(CLASE, d, EQ, p)
	exigir(nueva ~= nil, `el servidor rechazó lo que el cliente vio válido: {tostring(m)}`)
	return nueva, r, nil
end

local function conFilas(n)
	local d = nil
	for v = 1, n - 1 do
		d = BV.Aplicar(CLASE, d, EQ, BV.LeerPedido("Agregar", v))
	end
	return d
end

local function tarjeta(f, s)
	return { Tipo = "Tarjeta", Fila = f, Slot = s }
end
local function catalogo(id)
	return { Tipo = "Catalogo", SkillId = id }
end

prueba("arrastre de poción: inventario -> barra -> otra casilla -> fuera", function()
	local vida = BV.ReferenciaPocion("PocionVida")
	local mana = BV.ReferenciaPocion("PocionMana")
	local d = conFilas(2)
	local nueva, tipo = soltar(d, catalogo(vida), 2, 4)
	exigir(tipo == "Pedir" and BV.Vista(CLASE, nueva, EQ).Filas[2][4] == vida, "no aceptó poción desde el inventario")
	d = nueva
	d, tipo = soltar(d, catalogo(mana), 1, 5)
	exigir(tipo == "Pedir" and BV.Vista(CLASE, d, EQ).Filas[1][5] == mana, "no aceptó poción en la barra principal")
	local vista = BV.Vista(CLASE, d, EQ)
	local anterior = vista.Filas[1][6]
	d, tipo = soltar(d, tarjeta(2, 4), 1, 6)
	local v = BV.Vista(CLASE, d, EQ)
	exigir(
		tipo == "Pedir" and v.Filas[1][6] == vida and v.Filas[2][4] == anterior,
		"no intercambió poción y habilidad"
	)
	local rQ, argsQ = BV.VaciarTarjeta(CLASE, d, EQ, 1, 6, vida)
	exigir(rQ == "Pedir" and argsQ[1] == "Quitar", "clic derecho o soltar fuera no retiran una poción visual")
	local limpia = BV.Aplicar(CLASE, d, EQ, BV.LeerPedido(table.unpack(argsQ)))
	exigir(BV.Vista(CLASE, limpia, EQ).Filas[1][6] == nil, "no vació la casilla")
end)

prueba("arrastre 1: una tarjeta a una casilla vacía", function()
	local d = conFilas(2)
	d = soltar(d, catalogo(C[2][1]), 2, 1)
	local nueva, r = soltar(d, tarjeta(2, 1), 2, 9)
	exigir(r == "Pedir", "no pidió mover")
	exigir(nueva.Barras["2"]["9"] == C[2][1] and nueva.Barras["2"]["1"] == nil, "no movió a la vacía")
end)

prueba("arrastre 2: dos tarjetas ocupadas se intercambian", function()
	local d = conFilas(2)
	d = soltar(d, catalogo(C[1][1]), 2, 1)
	d = soltar(d, catalogo(C[4][1]), 2, 2)
	local nueva = soltar(d, tarjeta(2, 1), 2, 2)
	exigir(nueva.Barras["2"]["1"] == C[4][1] and nueva.Barras["2"]["2"] == C[1][1], "no intercambió")
end)

prueba("arrastre 3: de la barra 2 a la barra 6", function()
	local d = conFilas(6)
	d = soltar(d, catalogo(C[3][2]), 2, 5)
	local nueva = soltar(d, tarjeta(2, 5), 6, 16)
	exigir(nueva.Barras["6"]["16"] == C[3][2] and nueva.Barras["2"] == nil, "no pasó de la 2 a la 6")
	-- A una barra oculta no.
	local oculta = conFilas(3)
	oculta = soltar(oculta, catalogo(C[3][2]), 2, 5)
	local _, r, motivo = soltar(oculta, tarjeta(2, 5), 5, 1)
	exigir(r == "Invalido" and motivo == "OCULTA", "soltó en una barra oculta")
end)

prueba("arrastre 4: la barra principal permite cruzar categorías visuales", function()
	local base = BV.Vista(CLASE, nil, EQ).Filas[1]
	local nueva, r = soltar(nil, tarjeta(1, 1), 1, 13)
	exigir(r == "Pedir", "no cruzó categorías visuales")
	local f1 = BV.Vista(CLASE, nueva, EQ).Filas[1]
	exigir(f1[1] == base[13] and f1[13] == base[1], "no intercambió bloques")
end)

prueba("arrastre 5: barra 1 y barras extra son intercambiables", function()
	local d = conFilas(2)
	local base = BV.Vista(CLASE, d, EQ).Filas[1]
	d = soltar(d, tarjeta(1, 4), 2, 4)
	local v = BV.Vista(CLASE, d, EQ)
	exigir(v.Filas[1][4] == nil and v.Filas[2][4] == base[4], "no movió 1.4 a 2.4")
	d = soltar(d, tarjeta(2, 4), 1, 4)
	exigir(BV.Vista(CLASE, d, EQ).Filas[1][4] == base[4], "no devolvió 2.4 a 1.4")
	d = soltar(d, catalogo(C[4][1]), 1, 1)
	exigir(BV.Vista(CLASE, d, EQ).Filas[1][1] == C[4][1], "no asignó del catálogo a barra 1")
end)

prueba("arrastre 6-7: del catálogo a una casilla, reemplazando y repitiendo", function()
	local d = conFilas(3)
	d = soltar(d, catalogo(C[2][1]), 2, 4)
	exigir(d.Barras["2"]["4"] == C[2][1], "no asignó desde el catálogo")
	d = soltar(d, catalogo(C[4][2]), 2, 4)
	exigir(d.Barras["2"]["4"] == C[4][2], "no reemplazó")
	d = soltar(d, catalogo(C[4][2]), 3, 4)
	d = soltar(d, catalogo(C[4][2]), 3, 12)
	exigir(d.Barras["3"]["4"] == C[4][2] and d.Barras["3"]["12"] == C[4][2], "no deja repetir")
	-- Soltar la misma habilidad donde ya está: nada.
	local _, r = soltar(d, catalogo(C[4][2]), 3, 4)
	exigir(r == "Nada", "repetir en el mismo lugar pidió algo")
	-- El equipamiento no cambió.
	exigir(#ClassConfig.BarrasPorDefecto(CLASE) == #EQ, "el arrastre tocó lo equipado")
	-- Fuera del antiguo loadout inicial: también es ejecutable porque
	-- todas las habilidades propias están disponibles automáticamente.
	local noEq = nil
	for _, id in C[1] do
		if not table.find(EQ, id) then
			noEq = id
		end
	end
	if noEq then
		d = soltar(d, catalogo(noEq), 2, 16)
		exigir(d.Barras["2"]["16"] == noEq, "no deja poner una no equipada")
		exigir(
			BV.Ejecutable(CLASE, noEq, 2, EQ),
			"toda habilidad propia debe estar disponible aunque no figure en el loadout viejo"
		)
	end
end)

prueba("arrastre 8: todas las copias usan el mismo índice (recarga compartida)", function()
	local d = conFilas(4)
	local id = EQ[1]
	for f = 2, 4 do
		d = soltar(d, catalogo(id), f, f)
	end
	local v = BV.Vista(CLASE, d, EQ)
	local indice = BV.Indice(CLASE, id)
	for f = 1, 4 do
		for s = 1, 16 do
			if v.Filas[f][s] == id then
				exigir(BV.Indice(CLASE, v.Filas[f][s]) == indice, "una copia con otro índice")
			end
		end
	end
end)

prueba("arrastre: misma casilla no hace nada; casilla vacía no se arrastra; selector no", function()
	local d = conFilas(2)
	d = soltar(d, catalogo(C[1][1]), 2, 1)
	local _, r = soltar(d, tarjeta(2, 1), 2, 1)
	exigir(r == "Nada", "soltar en la misma casilla pidió algo")
	local _, r2, m2 = soltar(d, tarjeta(2, 7), 2, 8)
	exigir(r2 == "Invalido" and m2 == "VACIA", "arrastró una casilla vacía")
	-- Summoner: las invocaciones del selector no se sueltan en tarjetas, y su
	-- fila 1 no se reordena.
	local sel
	for _, h in ClassConfig.Clases.Summoner.Habilidades do
		if h.Selector then
			sel = h.Id
		end
	end
	local ds = BV.Aplicar("Summoner", nil, {}, BV.LeerPedido("Agregar", 1))
	local r3, _, m3 = BV.Arrastre("Summoner", ds, {}, catalogo(sel), 2, 1)
	exigir(r3 == "Invalido" and m3 == "HABILIDAD", "soltó una invocación en una tarjeta")
	local r4, _, m4 = BV.Arrastre("Summoner", ds, {}, tarjeta(1, 1), 1, 2)
	exigir(r4 == "Invalido" and (m4 == "DERIVADA" or m4 == "VACIA"), "reordenó la fila 1 del Summoner")
end)

prueba("arrastre: lo que el cliente ve válido es exactamente lo que acepta el servidor", function()
	local d = conFilas(3)
	d = soltar(d, catalogo(C[1][1]), 2, 1)
	d = soltar(d, catalogo(C[2][1]), 3, 16)
	local origenes = { tarjeta(1, 1), tarjeta(1, 6), tarjeta(2, 1), tarjeta(3, 16), catalogo(C[4][1]) }
	local n = 0
	for _, o in origenes do
		for f = 1, 6 do
			for s = 1, 16 do
				local r, args = BV.Arrastre(CLASE, d, EQ, o, f, s)
				if r == "Pedir" then
					local nueva = BV.Aplicar(CLASE, d, EQ, BV.LeerPedido(table.unpack(args, 1, 7)))
					exigir(nueva ~= nil, "cliente y servidor no coinciden")
					n += 1
				end
			end
		end
	end
	exigir(n > 0, "no hubo ningún destino válido")
end)

prueba("vaciar: clic derecho y soltar fuera comparten pedido seguro de quitar", function()
	local d = conFilas(2)
	local id = BV.Vista(CLASE, d, EQ).Filas[1][4]
	exigir(id ~= nil, "falta habilidad inicial")
	local resultado, args, motivo = BV.VaciarTarjeta(CLASE, d, EQ, 1, 4, id)
	exigir(
		resultado == "Pedir" and args[1] == "Quitar" and args[4] == id and motivo == nil,
		"vaciar no construyó el pedido con identidad esperada"
	)
	local pedido = BV.LeerPedido(table.unpack(args, 1, 4))
	local nueva, rechazo = BV.Aplicar(CLASE, d, EQ, pedido)
	exigir(nueva ~= nil and rechazo == nil, "servidor rechazó quitar visualmente")
	exigir(BV.Vista(CLASE, nueva, EQ).Filas[1][4] == nil, "la casilla volvió a rellenarse")
	exigir(BV.Ejecutable(CLASE, id, 2, EQ), "quitar visualmente cambió el equipamiento")

	-- Duplicado y condición de carrera: una eliminación vieja no quita otra tarjeta.
	local _, obsoleto = BV.Aplicar(CLASE, nueva, EQ, pedido)
	exigir(obsoleto == "DESACTUALIZADO", "aceptó un vaciado repetido contra otra versión")
	local mal, _, motivoMal = BV.VaciarTarjeta(CLASE, d, EQ, 1, 4, C[3][1])
	exigir(mal == "Invalido" and motivoMal == "DESACTUALIZADO", "no rechazó origen desactualizado")

	-- Las barras adicionales también pueden vaciarse por ambos gestos.
	local poner = BV.LeerPedido("Asignar", 2, 7, C[2][1])
	local conTarjeta = BV.Aplicar(CLASE, nueva, EQ, poner)
	local rExtra, argsExtra = BV.VaciarTarjeta(CLASE, conTarjeta, EQ, 2, 7, C[2][1])
	exigir(rExtra == "Pedir", "no dejó vaciar la barra adicional")
	local vaciada = BV.Aplicar(CLASE, conTarjeta, EQ, BV.LeerPedido(table.unpack(argsExtra)))
	exigir(BV.Vista(CLASE, vaciada, EQ).Filas[2][7] == nil, "no quitó la tarjeta adicional")
	local vacia, _, porque = BV.VaciarTarjeta(CLASE, vaciada, EQ, 2, 7, C[2][1])
	exigir(vacia == "Invalido" and porque == "VACIA", "quitó una casilla vacía")
	local invalido = BV.LeerPedido("Quitar", 2, 7, {})
	exigir(invalido == nil, "aceptó identidad esperada malformada")
end)

prueba("arrastre 9-11: soltar cancelado o perder foco no quita tarjetas", function()
	local e = A.Nuevo()
	exigir(A.Presionar(e, tarjeta(2, 1), 100, 100, "mouse"), "no empezó")
	exigir(A.Mover(e, 103, 102) == nil, "un temblor es un arrastre")
	exigir(A.Mover(e, 130, 100) == "Empezo" and A.Activo(e), "no pasó a arrastre")
	exigir(A.Mover(e, 140, 100) == "Sigue", "no sigue")
	-- Soltar afuera: la máquina solo devuelve el origen y vuelve a Libre.
	-- El cliente genera Quitar si fue un arrastre válido (no cancelado).
	local era, origen = A.Soltar(e)
	exigir(era and origen.Fila == 2 and e.Fase == "Libre", "soltar no cerró el arrastre")
	-- Cerrar el editor / cambiar de clase / morir / perder el foco = Cancelar.
	A.Presionar(e, tarjeta(2, 1), 0, 0, "toque")
	A.Mover(e, 50, 0)
	exigir(A.Cancelar(e) and e.Fase == "Libre" and e.Origen == nil, "cancelar no limpió")
	exigir(not A.Cancelar(e), "una segunda cancelación encontró algo")
	-- Un clic (sin pasar el umbral) no es arrastre: lo maneja el clic de siempre.
	A.Presionar(e, tarjeta(2, 1), 0, 0, "mouse")
	local fue = A.Soltar(e)
	exigir(not fue, "un clic se tomó como arrastre")
	-- Un segundo dedo no pisa un arrastre en curso.
	A.Presionar(e, tarjeta(2, 1), 0, 0, "dedo1")
	exigir(not A.Presionar(e, tarjeta(3, 1), 5, 5, "dedo2"), "otro dedo pisó el arrastre")
	A.Cancelar(e)
end)

prueba("arrastre 12-13: ocultar, desplegar y reconectar no pierde tarjetas", function()
	local d = conFilas(4)
	d = soltar(d, catalogo(C[2][2]), 4, 8)
	d = soltar(d, tarjeta(4, 8), 3, 1)
	local antes = BV.Vista(CLASE, d, EQ)
	for v = 4, 2, -1 do
		d = BV.Aplicar(CLASE, d, EQ, BV.LeerPedido("Ocultar", v))
	end
	for v = 1, 3 do
		d = BV.Aplicar(CLASE, d, EQ, BV.LeerPedido("Agregar", v))
	end
	local vuelta = BV.ParaCliente(CLASE, { [CLASE] = d }) -- como al reconectar
	local despues = BV.Vista(CLASE, vuelta, EQ)
	for f = 1, 6 do
		for s = 1, 16 do
			exigir(antes.Filas[f][s] == despues.Filas[f][s], `fila {f} botón {s} cambió`)
		end
	end
end)

prueba("arrastre 14: desplazamiento automático cerca de los bordes", function()
	-- Contenedor de y=100 a y=400.
	exigir(A.AutoDesplazar(250, 100, 400, 0.1) == 0, "desplaza en el medio")
	exigir(A.AutoDesplazar(105, 100, 400, 0.1) < 0, "no sube cerca del borde de arriba")
	exigir(A.AutoDesplazar(395, 100, 400, 0.1) > 0, "no baja cerca del borde de abajo")
	exigir(A.AutoDesplazar(50, 100, 400, 0.1) == 0, "desplaza desde afuera")
	exigir(
		math.abs(A.AutoDesplazar(100, 100, 400, 0.1)) > math.abs(A.AutoDesplazar(120, 100, 400, 0.1)),
		"no acelera hacia el borde"
	)
	exigir(A.Dentro(10, 10, 0, 0, 46, 46) and not A.Dentro(50, 10, 0, 0, 46, 46), "Dentro falla")
end)
