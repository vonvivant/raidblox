--!nocheck
-- Espectador de la pantalla de muerte (SeleccionEspectador): validación del
-- pedido de foco, selección con compañeros no replicados (StreamingEnabled)
-- y dónde va la cámara. La cámara real y el streaming van al guion de Studio.

local SE = cargar("ReplicatedStorage/Modules/SeleccionEspectador")

prueba("espectador: el servidor solo acepta compañeros autorizados", function()
	local permitidos = { 101, 202 }
	local malos = {
		{ 303, "otra Party o enemigo" },
		{ "101", "texto" },
		{ { 101 }, "tabla" },
		{ 0 / 0, "NaN" },
		{ math.huge, "infinito" },
		{ -101, "negativo" },
		{ 101.5, "fracción" },
		{ true, "booleano" },
	}
	for _, m in malos do
		local ok = SE.ValidarObjetivo(m[1], permitidos)
		exigir(not ok, `aceptó {m[2]}`)
	end
	local ok, id = SE.ValidarObjetivo(202, permitidos)
	exigir(ok and id == 202, "rechazó un compañero autorizado")
	local ok2, id2 = SE.ValidarObjetivo(nil, permitidos)
	exigir(ok2 and id2 == nil, "dejar de espectar")
	exigir(not SE.ValidarObjetivo(101, {}), "sin compañeros autorizados aceptó uno")
end)

prueba("espectador: compañero cercano cargado y paso entre compañeros", function()
	local disp = function()
		return true
	end
	local id, res = SE.Siguiente({ 1, 2, 3 }, nil, 1, disp)
	exigir(id == 1 and res == "Ok", "primero")
	exigir(SE.Siguiente({ 1, 2, 3 }, 1, 1, disp) == 2, "siguiente")
	exigir(SE.Siguiente({ 1, 2, 3 }, 3, 1, disp) == 1, "vuelta")
	exigir(SE.Siguiente({ 1, 2, 3 }, 1, -1, disp) == 3, "anterior")
end)

prueba("espectador: compañero lejano sin replicar → otro disponible o fuera de alcance", function()
	local cargados = { [2] = true }
	local id, res = SE.Siguiente({ 1, 2, 3 }, nil, 1, function(x)
		return cargados[x] == true
	end)
	exigir(id == 2 and res == "Ok", "no saltó al disponible")
	local nadie, res2, pedir = SE.Siguiente({ 1, 3 }, nil, 1, function()
		return false
	end)
	exigir(nadie == nil and res2 == "FueraDeAlcance" and pedir == 1, "fuera de alcance sin pedido de foco")
	exigir(SE.TEXTO_FUERA_DE_ALCANCE == "Compañero fuera del alcance de visualización", "texto")
end)

prueba("espectador: entra y sale del streaming, muere o deja la Party", function()
	local cargado = { [1] = true, [2] = true }
	local disp = function(x)
		return cargado[x] == true
	end
	local id = SE.Siguiente({ 1, 2 }, nil, 1, disp)
	exigir(id == 1, "inicio")
	cargado[1] = nil -- salió del streaming o murió
	exigir(SE.Siguiente({ 1, 2 }, 1, 1, disp) == 2, "no pasó al otro")
	-- Dejó la Party: el servidor ya no lo lista.
	local otro, res = SE.Siguiente({ 2 }, 1, 1, disp)
	exigir(otro == 2 and res == "Ok", "lista nueva sin el que se fue")
end)

prueba("espectador: sin compañeros (o desconexión de todos)", function()
	local id, res = SE.Siguiente({}, nil, 1, function()
		return true
	end)
	exigir(id == nil and res == "SinCompaneros", "sin compañeros")
end)

prueba("espectador: la selección recorre la lista una vez (sin bucles infinitos)", function()
	local llamadas = 0
	SE.Siguiente({ 1, 2, 3, 4, 5 }, 3, 1, function()
		llamadas += 1
		return false
	end)
	exigir(llamadas == 5, `{llamadas} consultas`)
end)

prueba("espectador: la cámara vuelve al personaje propio al revivir o reaparecer", function()
	exigir(SE.Camara("Caido", 1, true) == "Companero", "espectando")
	exigir(SE.Camara("Reservado", 1, true) == "Companero", "espectando con rescate")
	for _, e in { "Vivo", "Reviviendo", "Reapareciendo", "SinPersonaje" } do
		exigir(SE.Camara(e, 1, true) == "Propio", `{e}: la cámara siguió en el compañero`)
	end
	exigir(SE.Camara("Caido", 1, false) == "Propio", "cámara en un personaje no cargado")
	exigir(SE.Camara("Caido", nil, true) == "Propio", "sin espectar")
end)
