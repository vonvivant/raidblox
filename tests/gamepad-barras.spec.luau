--!nocheck
-- Mando: las cuatro barras con el modificador R1 (ModificadorGamepad) y las
-- acciones de clase (ControlesGamepad). Puras: que se vea y se sienta bien en
-- un mando real queda para Studio (docs/arquero.md §8).

local M = cargar("ReplicatedStorage/Modules/ModificadorGamepad")
local CG = cargar("ReplicatedStorage/Configs/ControlesGamepad")
local E = cargar("ReplicatedStorage/Modules/EfectosCombate")

local LIBRE = { Bloqueado = false, Barras = 4 }
local BLOQ = { Bloqueado = true, Barras = 4 }

local function en(e, boton, fase, ctx)
	return M.Entrada(e, boton, fase, ctx or LIBRE)
end

local function tocar(e, boton, ctx)
	local a = en(e, boton, "Begin", ctx)
	local b = en(e, boton, "End", ctx)
	return a, b
end

prueba("mando: R1 + X/Y/B/↑ elige las cuatro barras", function()
	local e = M.Nuevo()
	for i, boton in { "X", "Y", "B", "Arriba" } do
		en(e, "R1", "Begin")
		local a = tocar(e, boton)
		exigir(a.Tipo == "Barra" and a.Barra == i, `barra {i}: {a.Tipo}`)
		local r = en(e, "R1", "End")
		exigir(r.Tipo == "Ninguna", "con combinación, soltar R1 no abre el mapa")
		exigir(e.Barra == i, "queda elegida")
	end
end)

prueba("mando: X/Y/B/↑ usan las cuatro posiciones de la barra activa", function()
	for barra = 1, 4 do
		local e = M.Nuevo()
		e.Barra = barra
		for pos, boton in { "X", "Y", "B", "Arriba" } do
			local a, b = tocar(e, boton)
			exigir(a.Tipo == "Usar" and a.Barra == barra and a.Pos == pos, `usar {barra}.{pos}`)
			exigir(b.Tipo == "Soltar" and b.Barra == barra and b.Pos == pos, `soltar {barra}.{pos}`)
		end
	end
end)

prueba("mando: R1 solo abre el mapa al soltar, nunca al apretar", function()
	local e = M.Nuevo()
	exigir(en(e, "R1", "Begin").Tipo == "Ninguna", "apretar no abre")
	exigir(en(e, "R1", "End").Tipo == "AlternarMapa", "soltar sin combinación abre")
	-- Cancelado (mando desconectado a mitad): no abre.
	en(e, "R1", "Begin")
	exigir(en(e, "R1", "Cancel").Tipo == "Ninguna", "cancelado: no abre")
	-- R1 + ← (sin uso): igual cuenta como combinación y no toma la poción.
	en(e, "R1", "Begin")
	exigir(en(e, "Izquierda", "Begin").Tipo == "Ninguna", "R1+←: nada")
	en(e, "Izquierda", "End")
	exigir(en(e, "R1", "End").Tipo == "Ninguna", "R1+←: no abre el mapa")
end)

prueba("mando: sin R1, ↓ ← → pasan a la mochila y las pociones", function()
	local e = M.Nuevo()
	for _, boton in { "Abajo", "Izquierda", "Derecha" } do
		local a, b = tocar(e, boton)
		exigir(a.Tipo == "Pasar" and b.Tipo == "Pasar", boton)
	end
end)

prueba("mando: R1 + ↓/→ son las acciones de clase 1 y 2", function()
	local e = M.Nuevo()
	en(e, "R1", "Begin")
	local a = tocar(e, "Abajo")
	local b = tocar(e, "Derecha")
	exigir(a.Tipo == "AccionClase" and a.Ranura == 1, "ranura 1")
	exigir(b.Tipo == "AccionClase" and b.Ranura == 2, "ranura 2")
	exigir(en(e, "R1", "End").Tipo == "Ninguna", "no abre el mapa")
	exigir(e.Barra == 1, "no cambió la barra")
end)

prueba("mando: el arco tensado con X se suelta con X aunque se apriete R1 en el medio", function()
	local e = M.Nuevo()
	e.Barra = 2
	local a = en(e, "X", "Begin")
	exigir(a.Tipo == "Usar" and a.Barra == 2, "tensa la 2.1")
	en(e, "R1", "Begin")
	local cambio = tocar(e, "Arriba")
	exigir(cambio.Tipo == "Barra" and e.Barra == 4, "cambia a la barra IV mientras tensa")
	local s = en(e, "X", "End")
	exigir(s.Tipo == "Soltar" and s.Barra == 2 and s.Pos == 1, "suelta la que tensó (2.1), no la 4.1")
	exigir(en(e, "R1", "End").Tipo == "Ninguna", "sin mapa")
end)

prueba("mando: repeticiones y pulsaciones simultáneas no disparan dos veces", function()
	local e = M.Nuevo()
	exigir(en(e, "Y", "Begin").Tipo == "Usar", "primera")
	exigir(en(e, "Y", "Begin").Tipo == "Ninguna", "inicio repetido sin fin: ignorado")
	exigir(en(e, "Y", "End").Tipo == "Soltar", "un solo soltar")
	exigir(en(e, "Y", "End").Tipo == "Pasar", "fin repetido: nada")
	-- Dos posiciones a la vez: cada una con su propio soltar.
	local a1, a2 = en(e, "X", "Begin"), en(e, "B", "Begin")
	exigir(a1.Pos == 1 and a2.Pos == 3, "dos a la vez")
	exigir(en(e, "B", "End").Pos == 3 and en(e, "X", "End").Pos == 1, "cada una suelta la suya")
	-- R1 apretado dos veces seguidas sin soltar.
	en(e, "R1", "Begin")
	exigir(en(e, "R1", "Begin").Tipo == "Ninguna", "R1 repetido")
	exigir(en(e, "R1", "End").Tipo == "AlternarMapa", "un solo mapa")
end)

prueba("mando: botón cancelado (pérdida de foco del sistema) cancela, no dispara", function()
	local e = M.Nuevo()
	en(e, "B", "Begin")
	local c = en(e, "B", "Cancel")
	exigir(c.Tipo == "Cancelar" and c.Pos == 3, "cancela la tensión")
end)

prueba("mando: chat abierto o interfaz navegándose, nada se usa ni se arma", function()
	local e = M.Nuevo()
	for _, boton in { "R1", "X", "Y", "B", "Arriba", "Abajo", "Derecha", "Izquierda" } do
		exigir(en(e, boton, "Begin", BLOQ).Tipo == "Pasar", `{boton} pasa a la interfaz`)
		exigir(en(e, boton, "End", BLOQ).Tipo == "Pasar", `{boton}: fin sin inicio`)
	end
	exigir(not e.R1, "R1 no quedó armado")
	-- Empezado libre y terminado bloqueado: el arco se suelta igual.
	en(e, "X", "Begin")
	exigir(en(e, "X", "End", BLOQ).Tipo == "Soltar", "no queda tensado")
	-- R1 empezado libre, chat abierto antes de soltar: no abre el mapa.
	en(e, "R1", "Begin")
	exigir(en(e, "R1", "End", BLOQ).Tipo == "Ninguna", "no abre el mapa con el chat")
end)

prueba("mando: reiniciar (mando desconectado) suelta todo sin mapa y cancela tensiones", function()
	local e = M.Nuevo()
	e.Barra = 3
	en(e, "Y", "Begin")
	en(e, "R1", "Begin")
	local acciones = M.Reiniciar(e)
	exigir(
		#acciones == 1 and acciones[1].Tipo == "Cancelar" and acciones[1].Barra == 3 and acciones[1].Pos == 2,
		"cancela 3.2"
	)
	exigir(not e.R1 and next(e.Pulsados) == nil, "limpio")
	exigir(en(e, "R1", "End").Tipo == "Pasar", "el fin de R1 que llega después no abre el mapa")
	exigir(en(e, "Y", "End").Tipo == "Pasar", "ni suelta lo ya cancelado")
	exigir(e.Barra == 3, "la barra elegida se conserva")
end)

prueba("mando: clase sin barras o con menos: solo la barra I y sin cambios fuera de rango", function()
	local e = M.Nuevo()
	local una = { Bloqueado = false, Barras = 1 }
	en(e, "R1", "Begin", una)
	exigir(tocar(e, "Y", una).Tipo == "Ninguna", "R1+Y sin barra II: nada")
	exigir(en(e, "R1", "End", una).Tipo == "Ninguna", "y no abre el mapa")
	exigir(e.Barra == 1, "sigue la I")
	-- Cambio de clase con la barra IV elegida: vuelve a la I.
	e.Barra = 4
	local a = tocar(e, "X", una)
	exigir(a.Barra == 1, "usar con barra fuera de rango cae en la I")
	e.Barra = 4
	M.AjustarBarras(e, 2)
	exigir(e.Barra == 1, "ajuste al cambiar de clase")
	e.Barra = 2
	M.AjustarBarras(e, 4)
	exigir(e.Barra == 2, "dentro de rango se conserva")
end)

prueba("mando: acciones de clase configuradas solo para acciones que existen", function()
	local a = CG.AccionesClase.Asesino
	exigir(a[1].Accion == "Sigilo" and a[2].Accion == "Desarmar", "Asesino: Sigilo y UNTRAP")
	exigir(a[2].RequiereDisponible == true, "UNTRAP solo con una trampa detectada")
	exigir(CG.AccionesClase.Arquero == nil, "el Arquero no tiene acciones de clase en el mando")
	exigir(#CG.NombresPosiciones == 4 and #CG.NombresBarras == 4, "nombres")
end)

prueba("muro: frena el golpe de comunes y élites, no el de jefes ni Raid Bosses", function()
	exigir(E.BarreraFrena("Comun") and E.BarreraFrena("Elite"), "comunes y élites: frenados")
	exigir(not E.BarreraFrena("Jefe") and not E.BarreraFrena("RaidBoss"), "jefes: pegan igual")
end)
