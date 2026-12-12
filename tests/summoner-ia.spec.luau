--!nocheck
-- La IA y las órdenes de la entidad del Summoner (IAInvocacion, puro).

local IA = cargar("ReplicatedStorage/Modules/IAInvocacion")
local S = cargar("ReplicatedStorage/Configs/SummonerConfig")

local P = S.Balance.IA

-- (RangoAtaque = false hace de nil: una tabla no guarda nil.)
local function vista(t)
	local v = {
		Orden = "DefenderDuenio",
		DistDuenio = 5,
		DistObjetivo = nil,
		RangoAtaque = 7,
		DistanciaCombate = 5,
		Controlado = false,
		AtaqueListo = true,
	}
	for k, x in t do
		v[k] = x
	end
	return v
end

prueba("ia: exactamente ocho órdenes, y solo esas", function()
	exigir(#IA.Ordenes == 8, `hay {#IA.Ordenes} órdenes`)
	for _, o in IA.Ordenes do
		exigir(IA.ValidarOrden(o) == o, `{o} no valida`)
	end
	for _, malo in { "Volar", "", 5, nil, {}, "seguir", "ZarpazoBrutal" } do
		exigir(IA.ValidarOrden(malo) == nil, `aceptó {tostring(malo)}`)
	end
	exigir(IA.ValidarOrden(IA.OrdenInicial) ~= nil, "la inicial es válida")
	-- Las órdenes no son habilidades: no aparecen en el catálogo.
	for _, h in S.Habilidades do
		exigir(IA.ValidarOrden(h.Id) == nil, `{h.Id} es una orden`)
	end
end)

prueba("ia: sin objetivo, sigue al dueño a su distancia", function()
	exigir(IA.Decidir(vista({ DistDuenio = 3 }), P) == "Nada", "cerca: quieta")
	exigir(IA.Decidir(vista({ DistDuenio = P.DistanciaSeguir + 1 }), P) == "Seguir", "lejos: sigue")
	exigir(IA.Decidir(vista({ Orden = "Mantener", DistDuenio = 30 }), P) == "Nada", "mantener no se mueve")
end)

prueba("ia: correa — demasiado lejos se reubica, aun controlada", function()
	exigir(IA.Decidir(vista({ DistDuenio = P.DistanciaCorrea + 1 }), P) == "Reubicar", "correa")
	exigir(
		IA.Decidir(vista({ DistDuenio = P.DistanciaCorrea + 1, Controlado = true }), P) == "Reubicar",
		"correa con control"
	)
	exigir(IA.Decidir(vista({ DistDuenio = 0 / 0 }), P) == "Reubicar", "NaN")
	exigir(IA.Decidir(vista({ DistDuenio = math.huge }), P) == "Reubicar", "infinito")
end)

prueba("ia: controlada no hace nada", function()
	exigir(IA.Decidir(vista({ Controlado = true, DistObjetivo = 2 }), P) == "Nada", "aturdida")
end)

prueba("ia: ataca al alcance cuando la cadencia lo permite", function()
	exigir(IA.Decidir(vista({ DistObjetivo = 5 }), P) == "Atacar", "al alcance")
	exigir(IA.Decidir(vista({ DistObjetivo = 5, AtaqueListo = false }), P) == "Nada", "esperando cadencia")
	exigir(IA.Decidir(vista({ DistObjetivo = 20 }), P) == "Acercarse", "fuera de alcance: se acerca")
	exigir(IA.Decidir(vista({ Orden = "Mantener", DistObjetivo = 20 }), P) == "Nada", "mantener no persigue")
	exigir(IA.Decidir(vista({ Orden = "Mantener", DistObjetivo = 5 }), P) == "Atacar", "mantener ataca al alcance")
end)

prueba("ia: no persigue más allá del enganche", function()
	local v = vista({ DistObjetivo = 30, DistDuenio = P.DistanciaEnganche + 1 })
	exigir(IA.Decidir(v, P) == "SoltarObjetivo", "suelta al pasarse del enganche")
end)

prueba("ia: pasivo, seguir y volver no pelean", function()
	for _, o in { "Pasivo", "Seguir", "Volver" } do
		exigir(not IA.Pelea(o), `{o} pelea`)
	end
	exigir(IA.Decidir(vista({ Orden = "Pasivo", DistObjetivo = 2 }), P) == "SoltarObjetivo", "pasivo suelta")
	exigir(IA.Decidir(vista({ Orden = "Seguir", DistObjetivo = 2 }), P) == "SoltarObjetivo", "seguir suelta")
	exigir(
		IA.Decidir(vista({ Orden = "Volver", DistDuenio = 30, DistObjetivo = 2 }), P) == "Volver",
		"volver corre al dueño"
	)
	exigir(IA.Decidir(vista({ Orden = "Volver", DistDuenio = 2 }), P) == "Nada", "volver llegó")
	exigir(IA.Decidir(vista({ Orden = "Retirar" }), P) == "Nada", "retirar no la mueve")
end)

prueba("ia: sin ataque básico se queda a su distancia", function()
	exigir(
		IA.Decidir(vista({ RangoAtaque = false, DistanciaCombate = 18, DistObjetivo = 15 }), P) == "Nada",
		"a su distancia"
	)
	exigir(
		IA.Decidir(vista({ RangoAtaque = false, DistanciaCombate = 18, DistObjetivo = 40 }), P) == "Acercarse",
		"lejos: se acerca"
	)
end)

prueba("ia: cadencia y aceleración", function()
	exigir(IA.AtaqueListo(0, 1.5, 1.5, 1), "a la cadencia")
	exigir(not IA.AtaqueListo(0, 1.4, 1.5, 1), "antes no")
	exigir(IA.AtaqueListo(0, 0.75, 1.5, 2), "el doble de rápido")
	exigir(not IA.AtaqueListo(0, 1.5, 1.5, 0.7), "más lento")
	exigir(IA.AtaqueListo(0, 1.5, 1.5, 0 / 0), "aceleración inválida cuenta como 1")
	exigir(IA.AtaqueListo(0, 1.5, 1.5, -3), "aceleración negativa cuenta como 1")
end)

prueba("ia: qué órdenes piden objetivo", function()
	exigir(IA.PideObjetivo("Atacar") and IA.PideObjetivo("DefenderAliado"), "atacar y defender aliado")
	for _, o in { "Seguir", "DefenderDuenio", "Mantener", "Pasivo", "Volver", "Retirar" } do
		exigir(not IA.PideObjetivo(o), `{o} no pide objetivo`)
	end
end)
