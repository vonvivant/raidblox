--!nocheck
-- Mando del Summoner: paneles de selector y órdenes (PanelGamepad) y su
-- convivencia con el modificador R1 (ModificadorGamepad), hito K.2.

local P = cargar("ReplicatedStorage/Modules/PanelGamepad")
local M = cargar("ReplicatedStorage/Modules/ModificadorGamepad")
local C = cargar("ReplicatedStorage/Configs/ControlesGamepad")

local OK = { EsSummoner = true, OtraInterfaz = false }

prueba("gamepad summoner: R1+↓ y R1+→ son interfaces del Summoner, el Asesino no cambia", function()
	local s = C.AccionesClase.Summoner
	exigir(s and s[1].Interfaz == "Selector" and s[2].Interfaz == "Ordenes", "Summoner: selector y órdenes")
	exigir(s[1].Accion == nil and s[2].Accion == nil, "no mandan nada al servidor al apretarse")
	local a = C.AccionesClase.Asesino
	exigir(a[1].Accion == "Sigilo" and a[2].Accion == "Desarmar" and a[2].RequiereDisponible, "el Asesino igual")
end)

prueba("gamepad summoner: la combinación del modificador sigue siendo la de siempre", function()
	local e = M.Nuevo()
	local ctx = { Bloqueado = false, Barras = 4 }
	M.Entrada(e, "R1", "Begin", ctx)
	local a = M.Entrada(e, "Abajo", "Begin", ctx)
	exigir(a.Tipo == "AccionClase" and a.Ranura == 1, "R1 + ↓ = ranura 1")
	M.Entrada(e, "Abajo", "End", ctx)
	exigir(M.Entrada(e, "R1", "End", ctx).Tipo == "Ninguna", "con combinación, soltar R1 no abre el mapa")
end)

prueba("gamepad summoner: abrir no ejecuta nada y pone el foco en el primero", function()
	local e = P.Nuevo()
	local a = P.Alternar(e, "Selector", OK)
	exigir(a.Tipo == "Abrir" and a.Panel == "Selector" and e.Foco == 1, "abierto con foco 1")
	exigir(P.Alternar(e, "Selector", OK).Tipo == "Cerrar", "la misma combinación lo cierra")
	exigir(e.Abierto == nil, "cerrado")
end)

prueba("gamepad summoner: R1+→ con el selector abierto cambia a órdenes", function()
	local e = P.Nuevo()
	P.Alternar(e, "Selector", OK)
	local a = P.Alternar(e, "Ordenes", OK)
	exigir(a.Tipo == "Abrir" and e.Abierto == "Ordenes" and e.Foco == 1, "una sola ventana a la vez")
end)

prueba("gamepad summoner: navegación por grilla con bordes", function()
	local e = P.Nuevo()
	P.Alternar(e, "Ordenes", OK) -- 8 en 4 columnas
	exigir(P.Entrada(e, "Izquierda", "Begin", OK).Tipo == "Ninguna", "borde izquierdo")
	exigir(P.Entrada(e, "Derecha", "Begin", OK).Indice == 2, "derecha")
	exigir(P.Entrada(e, "Abajo", "Begin", OK).Indice == 6, "abajo a la segunda fila")
	exigir(P.Entrada(e, "Abajo", "Begin", OK).Tipo == "Ninguna", "borde de abajo")
	for _ = 1, 5 do
		P.Entrada(e, "Derecha", "Begin", OK)
	end
	exigir(e.Foco == 8, "no se pasa del último")
	P.Entrada(e, "B", "Begin", OK)
	P.Alternar(e, "Selector", OK) -- 4 en una fila
	exigir(P.Entrada(e, "Abajo", "Begin", OK).Tipo == "Ninguna", "selector de una fila")
end)

prueba("gamepad summoner: A confirma una vez por pulsación", function()
	local e = P.Nuevo()
	P.Alternar(e, "Selector", OK)
	P.Entrada(e, "Derecha", "Begin", OK)
	local a = P.Entrada(e, "A", "Begin", OK)
	exigir(a.Tipo == "Confirmar" and a.Panel == "Selector" and a.Indice == 2, "confirma el del foco")
	exigir(P.Entrada(e, "A", "Begin", OK).Tipo == "Ninguna", "sostener A no repite")
	P.Entrada(e, "A", "End", OK)
	exigir(P.Entrada(e, "A", "Begin", OK).Tipo == "Confirmar", "otra pulsación sí")
	exigir(e.Abierto == "Selector", "confirmar no cierra")
end)

prueba("gamepad summoner: B cierra y vuelve al combate", function()
	local e = P.Nuevo()
	P.Alternar(e, "Ordenes", OK)
	exigir(P.Entrada(e, "B", "Begin", OK).Tipo == "Cerrar" and e.Abierto == nil, "cerrado")
	exigir(P.Entrada(e, "A", "Begin", OK).Tipo == "Ninguna", "cerrado: A no confirma nada")
end)

prueba("gamepad summoner: ventanas superpuestas y otra interfaz", function()
	local e = P.Nuevo()
	local ocupada = { EsSummoner = true, OtraInterfaz = true }
	exigir(P.Alternar(e, "Selector", ocupada).Tipo == "Ninguna", "con el chat o el menú no abre")
	P.Alternar(e, "Selector", OK)
	exigir(P.Entrada(e, "Derecha", "Begin", ocupada).Tipo == "Cerrar", "si otra toma el mando, se cierra")
end)

prueba("gamepad summoner: cambio de clase y desconexión", function()
	local e = P.Nuevo()
	exigir(
		P.Alternar(e, "Selector", { EsSummoner = false, OtraInterfaz = false }).Tipo == "Ninguna",
		"otra clase no abre"
	)
	P.Alternar(e, "Selector", OK)
	exigir(
		P.Entrada(e, "A", "Begin", { EsSummoner = false, OtraInterfaz = false }).Tipo == "Cerrar",
		"dejó de ser Summoner: cierra sin confirmar"
	)
	P.Alternar(e, "Ordenes", OK)
	exigir(P.Reiniciar(e).Tipo == "Cerrar" and e.Abierto == nil, "mando desconectado o ventana sin foco")
	exigir(P.Reiniciar(e).Tipo == "Ninguna", "reiniciar cerrado no hace nada")
end)

prueba("gamepad summoner: con el panel abierto el modificador no usa nada", function()
	-- CombatClient le pasa Bloqueado = true mientras InterfazModal tiene algo.
	local e = M.Nuevo()
	local bloq = { Bloqueado = true, Barras = 4 }
	exigir(M.Entrada(e, "X", "Begin", bloq).Tipo == "Pasar", "X no usa habilidad")
	exigir(M.Entrada(e, "R1", "Begin", bloq).Tipo == "Pasar", "R1 no se arma")
	exigir(M.Entrada(e, "R1", "End", bloq).Tipo == "Pasar", "soltar R1 no abre el mapa")
end)

prueba("gamepad summoner: stick con zona muerta", function()
	exigir(P.DireccionStick(0.1, 0.1, 0.5) == nil, "centro")
	exigir(P.DireccionStick(0.9, 0.2, 0.5) == "Derecha", "derecha")
	exigir(P.DireccionStick(-0.2, -0.9, 0.5) == "Abajo", "abajo")
	exigir(P.DireccionStick(0 / 0, 1, 0.5) == nil, "NaN")
end)
