--!nocheck
-- PlanoGeometra: el registro autoritativo de nodos, aristas y figuras.
-- Límites, propiedad, instancia, generación, consumo único, construcción
-- rápida transaccional, nodos móviles y vencimientos.

local P = cargar("ServerScriptService/Systems/Combate/PlanoGeometra")
local R = cargar("ReplicatedStorage/Modules/ReglasGeometria")
local B = cargar("ReplicatedStorage/Configs/GeometraBalanceConfig")
local TOL = B.Geometria
local LIM = { Nodos = B.Limites.Nodos, Aristas = B.Limites.Aristas, Figuras = B.Limites.Figuras }
local LARGO = B.Colocacion.LargoArista

local function v(x, z, y)
	return Vector3.new(x, y or 0, z)
end

local function plano(inst)
	return P.Nuevo(42, inst or "Mundo", 1)
end

local function nodo(p, pos, t, extra)
	local d = { Posicion = pos, Modo = "PHYSICAL", Skill = "GEOMETER_001", Duracion = 45 }
	for k, x in extra or {} do
		d[k] = x
	end
	local n, m = P.AgregarNodo(p, d, t or 0, LIM)
	return n, m
end

-- Un triángulo cerrado a mano. Devuelve la figura y los nodos.
local function triangulo(p, base, t)
	base = base or v(0, 0)
	local a = nodo(p, base, t)
	local b = nodo(p, base + v(10, 0), t)
	local c = nodo(p, base + v(5, 8), t)
	P.Conectar(p, a.NodeId, b.NodeId, "PHYSICAL", t or 0, LIM, TOL, LARGO)
	P.Conectar(p, b.NodeId, c.NodeId, "PHYSICAL", t or 0, LIM, TOL, LARGO)
	local _, fig = P.Conectar(p, c.NodeId, a.NodeId, "PHYSICAL", t or 0, LIM, TOL, LARGO)
	return fig, { a, b, c }
end

prueba("plano: un nodo nuevo queda Activo, con todos sus datos", function()
	local p = plano()
	local n = nodo(p, v(1, 2), 10)
	exigir(n.State == "Activo", n.State)
	exigir(n.OwnerUserId == 42 and n.InstanceId == "Mundo" and n.GenerationId == 1, "dueño, instancia, generación")
	exigir(n.SourceSkillId == "GEOMETER_001" and n.RuneMode == "PHYSICAL", "habilidad y runa")
	exigir(n.CreatedAt == 10 and n.ExpiresAt == 55, "tiempos")
	exigir(n.NodeType == "Estatico" and n.MovementPolicy.Tipo == "Fijo", "estático")
end)

prueba("plano: máximo de nodos (y nunca infinitos)", function()
	local p = plano()
	for i = 1, LIM.Nodos do
		exigir(nodo(p, v(i * 3, 0)) ~= nil, `nodo {i}`)
	end
	local n, m = nodo(p, v(100, 100))
	exigir(n == nil and m ~= nil, "aceptó un nodo de más")
	exigir((P.Contar(p)) == LIM.Nodos, "contó mal")
	exigir(nodo(p, Vector3.new(0 / 0, 0, 0)) == nil, "aceptó un nodo NaN")
end)

prueba("plano: límites con transformación, siempre bajo el tope", function()
	local l = P.Limites(LIM, 1.5, B.Limites.Tope)
	exigir(l.Nodos == 18 and l.Aristas == 27 and l.Figuras == 3, `{l.Nodos}/{l.Aristas}/{l.Figuras}`)
	local l2 = P.Limites(LIM, 100, B.Limites.Tope)
	exigir(l2.Nodos == B.Limites.Tope.Nodos and l2.Figuras == B.Limites.Tope.Figuras, "pasó el tope")
	local l3 = P.Limites(LIM, 0 / 0, B.Limites.Tope)
	exigir(l3.Nodos == LIM.Nodos, "factor NaN")
end)

prueba("plano: cerrar un triángulo registra la figura", function()
	local p = plano()
	local fig, ns = triangulo(p)
	exigir(fig ~= nil, "no se cerró")
	exigir(fig.Forma == "Triangulo" and fig.Estado == "Valida" and #fig.Nodos == 3 and #fig.Aristas == 3, "figura")
	exigir(fig.Modo == "PHYSICAL" and fig.OwnerUserId == 42 and fig.InstanceId == "Mundo", "snapshot")
	for _, n in ns do
		exigir(n.State == "Conectado", n.State)
	end
end)

prueba("plano: cuadrilátero y hexágono a mano", function()
	local p = plano()
	local ids = {}
	for _, pos in { v(0, 0), v(10, 0), v(10, 10), v(0, 10) } do
		table.insert(ids, nodo(p, pos).NodeId)
	end
	for i = 1, 3 do
		P.Conectar(p, ids[i], ids[i + 1], "MAGICAL", 0, LIM, TOL, LARGO)
	end
	local _, fig = P.Conectar(p, ids[4], ids[1], "MAGICAL", 0, LIM, TOL, LARGO)
	exigir(fig and fig.Forma == "Cuadrilatero" and fig.Modo == "MAGICAL", "cuadrilátero")
	local q = plano()
	local hex = {}
	for _, pos in R.PoligonoRegular(v(0, 0), 8, 6, 0) do
		table.insert(hex, nodo(q, pos).NodeId)
	end
	for i = 1, 5 do
		P.Conectar(q, hex[i], hex[i + 1], "PHYSICAL", 0, LIM, TOL, LARGO)
	end
	local _, fh = P.Conectar(q, hex[6], hex[1], "PHYSICAL", 0, LIM, TOL, LARGO)
	exigir(fh and fh.Forma == "Hexagono" and fh.Convexa, "hexágono")
end)

prueba("plano: un ciclo inválido no es figura (la arista sí queda)", function()
	local p = plano()
	local a = nodo(p, v(0, 0))
	local b = nodo(p, v(10, 10))
	local c = nodo(p, v(10, 0))
	local d = nodo(p, v(0, 10))
	P.Conectar(p, a.NodeId, b.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)
	P.Conectar(p, b.NodeId, c.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)
	P.Conectar(p, c.NodeId, d.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)
	local ar, fig, aviso = P.Conectar(p, d.NodeId, a.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)
	exigir(ar ~= nil and fig == nil, "un moño formó figura")
	exigir(aviso == "Las aristas se cruzan.", tostring(aviso))
end)

prueba("plano: conexiones que se rechazan", function()
	local p = plano()
	local a = nodo(p, v(0, 0))
	local b = nodo(p, v(10, 0))
	local lejos = nodo(p, v(50, 0))
	exigir(select(3, P.Conectar(p, a.NodeId, a.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)) ~= nil, "consigo mismo")
	exigir(select(3, P.Conectar(p, a.NodeId, lejos.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)) ~= nil, "50 studs")
	exigir(select(3, P.Conectar(p, a.NodeId, "N999", "PHYSICAL", 0, LIM, TOL, LARGO)) ~= nil, "inexistente")
	P.Conectar(p, a.NodeId, b.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)
	exigir(select(3, P.Conectar(p, b.NodeId, a.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)) ~= nil, "repetida")
end)

prueba("plano: un nodo AJENO no se conecta ni se usa", function()
	local mio, otro = P.Nuevo(1, "Mundo", 1), P.Nuevo(2, "Mundo", 1)
	local a = nodo(mio, v(0, 0))
	local x = nodo(otro, v(5, 0))
	exigir(
		select(3, P.Conectar(mio, a.NodeId, x.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)) == "Ese nodo no es tuyo.",
		"ajeno"
	)
	-- Aunque alguien meta el nodo ajeno en la tabla de mi plano.
	mio.Nodos[x.NodeId] = x
	exigir(
		select(3, P.Conectar(mio, a.NodeId, x.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)) == "Ese nodo no es tuyo.",
		"forzado"
	)
end)

prueba("plano: otra instancia y otra generación no valen", function()
	local p = plano("Cripta-1")
	local a = nodo(p, v(0, 0))
	local b = nodo(p, v(10, 0))
	b.InstanceId = "Cripta-2"
	exigir(select(3, P.Conectar(p, a.NodeId, b.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)) ~= nil, "instancia")
	b.InstanceId = "Cripta-1"
	b.GenerationId = 0
	exigir(select(3, P.Conectar(p, a.NodeId, b.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)) ~= nil, "generación")
	local q = plano("Cripta-1")
	triangulo(q)
	exigir(P.Elegir(q, { Forma = "Triangulo", Convexa = false }, "Cripta-2") == nil, "elegir desde otra instancia")
end)

prueba("plano: una figura se consume UNA vez", function()
	local p = plano()
	local fig = triangulo(p)
	exigir(P.Consumir(p, fig.ShapeId, p.Generacion), "primer consumo")
	exigir(not P.Consumir(p, fig.ShapeId, p.Generacion), "segundo consumo")
	exigir((P.Contar(p)) == 0, "los nodos consumidos siguen contando")
	exigir(P.Elegir(p, { Convexa = false }, "Mundo") == nil, "se eligió una consumida")
end)

prueba("plano: consumir con otra generación no hace nada", function()
	local p = plano()
	local fig = triangulo(p)
	exigir(not P.Consumir(p, fig.ShapeId, p.Generacion + 1), "otra generación")
	exigir(fig.Estado == "Valida", "cambió el estado")
	P.Limpiar(p)
	exigir(not P.Consumir(p, fig.ShapeId, 1), "después de limpiar")
	exigir(p.Generacion == 2, "la generación no subió")
end)

prueba("plano: ocupada no la toma otra técnica; libre, sí", function()
	local p = plano()
	local fig = triangulo(p)
	exigir(P.Ocupar(p, fig.ShapeId, p.Generacion, "campo-1"), "ocupar")
	exigir(not P.Ocupar(p, fig.ShapeId, p.Generacion, "campo-2"), "ocupar dos veces")
	local e, m = P.Elegir(p, { Forma = "Triangulo", Convexa = false }, "Mundo")
	exigir(e == nil and m == "Esa figura ya está en uso.", tostring(m))
	P.Liberar(p, fig.ShapeId, "otro")
	exigir(fig.Estado == "EnUso", "la liberó alguien que no la tenía")
	P.Liberar(p, fig.ShapeId, "campo-1")
	exigir(fig.Estado == "Valida", "no se liberó")
end)

prueba("plano: máximo de figuras", function()
	local p = plano()
	triangulo(p, v(0, 0))
	triangulo(p, v(30, 0))
	local fig = triangulo(p, v(60, 0))
	exigir(fig == nil, "una tercera figura con máximo 2")
end)

prueba("plano: vencer un nodo rompe sus aristas y su figura", function()
	local p = plano()
	local fig, ns = triangulo(p, v(0, 0), 0)
	ns[1].ExpiresAt = 5
	local idos = P.Expirar(p, 6)
	exigir(#idos == 1, "venció " .. #idos)
	exigir(fig.Estado == "Expirada", fig.Estado)
	exigir(not P.Consumir(p, fig.ShapeId, p.Generacion), "se consumió una vencida")
	local _, a = P.Contar(p)
	exigir(a == 1, "quedaron aristas sueltas: " .. a)
end)

prueba("construcción rápida: todo o nada", function()
	local p = plano()
	local pts = R.PoligonoRegular(v(0, 0), 7, 6, 0)
	local fig = P.ConstruirRapida(p, pts, "MAGICAL", 45, 0, LIM, TOL, LARGO, true)
	exigir(fig and fig.Forma == "Hexagono" and fig.Modo == "MAGICAL", "hexágono rápido")
	local n, a, f = P.Contar(p)
	exigir(n == 6 and a == 6 and f == 1, `{n}/{a}/{f}`)
	-- Falla por geometría: nada parcial.
	local antes = { P.Contar(p) }
	local malo = { v(0, 0), v(10, 10), v(10, 0), v(0, 10) }
	exigir(P.ConstruirRapida(p, malo, "MAGICAL", 45, 0, LIM, TOL, LARGO, true) == nil, "moño")
	local despues = { P.Contar(p) }
	exigir(antes[1] == despues[1] and antes[2] == despues[2] and antes[3] == despues[3], "quedaron restos")
	-- Falla por límite (6 + 6 > 12 nodos ya no, pero 6 + 6 + 6 sí).
	P.ConstruirRapida(
		p,
		R.PoligonoRegular(v(40, 0), 7, 6, 0),
		"MAGICAL",
		45,
		0,
		{ Nodos = 12, Aristas = 18, Figuras = 3 },
		TOL,
		LARGO,
		true
	)
	local _, m = P.ConstruirRapida(p, R.PoligonoRegular(v(80, 0), 7, 3, 0), "MAGICAL", 45, 0, LIM, TOL, LARGO, true)
	exigir(m ~= nil and (P.Contar(p)) == 12, "pasó el límite o dejó nodos sueltos")
end)

prueba("construcción rápida: la comprobación previa no toca nada", function()
	local p = plano()
	local pts = R.PoligonoRegular(v(0, 0), 7, 3, 0)
	exigir(P.PuedeConstruirRapida(p, pts, LIM, TOL, LARGO, true) == nil, "rechazó una válida")
	exigir((P.Contar(p)) == 0 and p.Seq == 0, "la comprobación escribió")
end)

prueba("nodos móviles: deformar suspende y volver restaura", function()
	local p = plano()
	local a = nodo(p, v(0, 0))
	local b = nodo(p, v(10, 0))
	local c = nodo(p, v(5, 8), 0, { Politica = { Tipo = "Seguir", Velocidad = 16, Separacion = 6 } })
	exigir(c.NodeType == "Movil" and c.State == "Movil", "móvil")
	P.Conectar(p, a.NodeId, b.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)
	P.Conectar(p, b.NodeId, c.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)
	local _, fig = P.Conectar(p, c.NodeId, a.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)
	exigir(fig and fig.Estado == "Valida", "figura")
	-- Aplastado sobre la base: área ~0 → suspendida.
	local cambios = P.MoverNodo(p, c.NodeId, v(5, 0.3), TOL, LARGO)
	exigir(fig.Estado == "Suspendida" and #cambios == 1, fig.Estado)
	exigir(P.Elegir(p, { Convexa = false }, "Mundo") == nil, "se eligió una deformada")
	exigir(not P.Ocupar(p, fig.ShapeId, p.Generacion, "x"), "se ocupó una deformada")
	-- Vuelve a su lugar: restaurada.
	P.MoverNodo(p, c.NodeId, v(5, 8), TOL, LARGO)
	exigir(fig.Estado == "Valida", "no se restauró")
	-- Demasiado lejos: la arista se rompe y la figura se destruye.
	P.MoverNodo(p, c.NodeId, v(5, 60), TOL, LARGO)
	exigir(fig.Estado == "Destruida", fig.Estado)
end)

prueba("plano: limpiar borra todo y cambia de instancia", function()
	local p = plano("A")
	triangulo(p)
	local gen = P.Limpiar(p, "B")
	local n, a, f = P.Contar(p)
	exigir(n == 0 and a == 0 and f == 0, "quedaron cosas")
	exigir(gen == 2 and p.InstanceId == "B", "generación o instancia")
	exigir(nodo(p, v(0, 0)).GenerationId == 2, "un nodo nuevo nace en la generación vieja")
end)

prueba("plano: ShapeId únicos (nunca se reutilizan)", function()
	local p = plano()
	local vistos = {}
	for i = 1, 5 do
		local fig = triangulo(p, v(i * 30, 0))
		vistos[fig.ShapeId] = (vistos[fig.ShapeId] or 0) + 1
		P.Consumir(p, fig.ShapeId, p.Generacion)
		P.Expirar(p, 0)
	end
	for id, n in vistos do
		exigir(n == 1, `ShapeId repetido {id}`)
	end
end)

prueba("lectura del plano: cierres posibles", function()
	local p = plano()
	local a = nodo(p, v(0, 0))
	local b = nodo(p, v(10, 0))
	local c = nodo(p, v(5, 8))
	P.Conectar(p, a.NodeId, b.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)
	P.Conectar(p, b.NodeId, c.NodeId, "PHYSICAL", 0, LIM, TOL, LARGO)
	local cierres = P.CierresPosibles(p, 6)
	exigir(#cierres == 1, "cierres: " .. #cierres)
	local par = cierres[1]
	exigir((par[1] == a.NodeId and par[2] == c.NodeId) or (par[1] == c.NodeId and par[2] == a.NodeId), "el cierre a-c")
end)
