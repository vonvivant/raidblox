--!nocheck
-- Mago Elemental en el HUD de siempre (6 barras × 16 casillas): una
-- disposición por elemento con la clave "MagoElemental/<ELEMENTO>", 4/3/2/1
-- tarjetas iniciales y seis huecos, sin mezclar elementos, con pociones
-- `item:` y sin que una tarjeta autorice nada. La UI la prueba el guion.

local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local BV = cargar("ReplicatedStorage/Modules/BarrasVisuales")
local M = cargar("ReplicatedStorage/Configs/MagoElementalConfig")
local R = cargar("ReplicatedStorage/Modules/ReglasElementales")

local CLASE = "MagoElemental"

local function vista(e)
	return ClassConfig.ClaveVista(CLASE, e)
end

local function aplicar(clave, crudo, ...)
	local p = BV.LeerPedido(...)
	exigir(p ~= nil, "pedido inválido en la prueba")
	return BV.Aplicar(clave, crudo, ClassConfig.HabilidadesDisponibles(clave), p)
end

-- Como aplicar, pero el pedido TIENE que valer.
local function aplicarOk(clave, crudo, ...)
	local d, motivo = aplicar(clave, crudo, ...)
	exigir(d ~= nil, `pedido rechazado: {tostring(motivo)}`)
	return d
end

prueba("vista: claves por elemento y clases sin elementos intactas", function()
	exigir(vista("FIRE") == "MagoElemental/FIRE", "clave de Fuego")
	exigir(vista(nil) == CLASE and vista("ICE") == CLASE and vista(5) == CLASE, "clave sin elemento válido")
	exigir(ClassConfig.ClaveVista("Guerrero", "FIRE") == "Guerrero", "una clase sin elementos tomó un elemento")
	exigir(ClassConfig.ClaveVista("Summoner", "AIR") == "Summoner", "el Summoner tomó un elemento")
	local c, e = ClassConfig.LeerVista("MagoElemental/AIR")
	exigir(c == CLASE and e == "AIR", "LeerVista")
	for _, mala in { "Guerrero/FIRE", "MagoElemental/ICE", "MagoElemental/", "Nada/FIRE" } do
		local c2 = ClassConfig.LeerVista(mala)
		exigir(c2 == nil, `aceptó la clave {mala}`)
	end
end)

prueba("vista: la barra inicial de cada elemento es 4/3/2/1 con seis huecos libres", function()
	for _, e in M.Orden do
		local clave = vista(e)
		local lista = ClassConfig.BarrasPorDefecto(clave)
		exigir(#lista == 10, `{e}: {#lista} tarjetas iniciales`)
		local v = BV.Vista(clave, nil, ClassConfig.HabilidadesDisponibles(clave))
		local fila = v.Filas[1]
		local ocupadas, porBloque = 0, { 0, 0, 0, 0 }
		for s = 1, 16 do
			local id = fila[s]
			if id then
				ocupadas += 1
				local b = (s - 1) // 4 + 1
				porBloque[b] += 1
				local h = BV.Tarjeta(clave, id)
				exigir(h and h.ElementId == e and h.Categoria == b, `{e}: {id} fuera de su bloque`)
			end
		end
		exigir(ocupadas == 10, `{e}: {ocupadas} ocupadas`)
		exigir(
			porBloque[1] == 4 and porBloque[2] == 3 and porBloque[3] == 2 and porBloque[4] == 1,
			`{e}: reparto {table.concat(porBloque, "/")}`
		)
		exigir(v.Visibles == 1 and BV.SlotsFila1(clave) == 16, `{e}: 16 casillas en la barra principal`)
	end
end)

prueba("vista: sin consagración no hay tarjetas de habilidad, pero sí pociones", function()
	exigir(#ClassConfig.HabilidadesDisponibles(CLASE) == 0, "habilidades sin elemento")
	exigir(#ClassConfig.BarrasPorDefecto(CLASE) == 0, "barra por defecto sin elemento")
	for _, h in M.Habilidades do
		exigir(BV.Tarjeta(CLASE, h.Id) == nil, `{h.Id} como tarjeta sin elemento`)
	end
	local pocion = BV.ReferenciaPocion("PocionVida")
	exigir(BV.TarjetaValida(CLASE, pocion), "las pociones van también sin elemento")
	aplicarOk(CLASE, nil, "Asignar", 1, 1, pocion)
end)

prueba("vista: una vista nunca dibuja ni coloca habilidades de otro elemento", function()
	for _, e in M.Orden do
		local clave = vista(e)
		for _, h in M.Habilidades do
			local t = BV.Tarjeta(clave, h.Id)
			if h.ElementId == e then
				exigir(t ~= nil, `{e}: falta {h.Id}`)
				exigir(BV.Indice(clave, h.Id) == M.IndiceDe(h.Id), `{h.Id}: índice de UsarHabilidad`)
			else
				exigir(t == nil and BV.Indice(clave, h.Id) == 0, `{e}: dejó colocar {h.Id}`)
				local d, motivo = aplicar(clave, nil, "Asignar", 2, 1, h.Id)
				exigir(d == nil and motivo ~= nil, `{e}: guardó {h.Id} en su barra`)
			end
		end
	end
end)

prueba("disposición por elemento: cambiar no destruye las otras y vuelve igual", function()
	local mapa = {}
	local fuego = vista("FIRE")
	local aire = vista("AIR")
	local pocion = BV.ReferenciaPocion("PocionMana")
	mapa[fuego] = aplicarOk(fuego, nil, "Agregar", 1)
	mapa[fuego] = aplicarOk(fuego, mapa[fuego], "Asignar", 2, 3, "FIRE_010")
	mapa[fuego] = aplicarOk(fuego, mapa[fuego], "Asignar", 2, 4, pocion)
	-- Pasa a Aire: su disposición es otra y empieza en su default.
	local vAire = BV.Vista(aire, BV.Sanear(aire, mapa[aire]), ClassConfig.HabilidadesDisponibles(aire))
	exigir(vAire.Filas[1][1] == "AIR_001" and vAire.Visibles == 1, "Aire no empezó en su default")
	mapa[aire] = aplicarOk(aire, nil, "Asignar", 1, 8, "AIR_010")
	-- Vuelve a Fuego: la suya sigue intacta (tarjeta, poción, filas visibles).
	local d = BV.Sanear(fuego, mapa[fuego])
	local v = BV.Vista(fuego, d, ClassConfig.HabilidadesDisponibles(fuego))
	exigir(v.Visibles == 2 and v.Filas[2][3] == "FIRE_010" and v.Filas[2][4] == pocion, "Fuego perdió su disposición")
	-- Un layout corrupto con habilidades de otro elemento: se filtra al
	-- leerlo (no se dibuja), sin tocar lo demás.
	local corrupto =
		{ Version = 2, Visibles = 2, Barras = { ["2"] = { ["1"] = "AIR_001", ["2"] = "FIRE_001", ["3"] = pocion } } }
	local s = BV.Sanear(fuego, corrupto)
	exigir(s and s.Barras["2"]["1"] == nil, "dibujaría AIR_001 en Fuego")
	exigir(s.Barras["2"]["2"] == "FIRE_001" and s.Barras["2"]["3"] == pocion, "perdió lo válido")
end)

prueba("tarjetas: duplicar o quitar no autoriza ni desautoriza nada", function()
	local fuego = vista("FIRE")
	local d = aplicarOk(fuego, nil, "Agregar", 1)
	d = aplicarOk(fuego, d, "Agregar", 2)
	d = aplicarOk(fuego, d, "Asignar", 2, 1, "FIRE_001")
	d = aplicarOk(fuego, d, "Asignar", 3, 16, "FIRE_001")
	local v = BV.Vista(fuego, d, ClassConfig.HabilidadesDisponibles(fuego))
	-- Las dos copias usan el mismo índice: comparten la recarga (por SkillId).
	exigir(v.Filas[2][1] == "FIRE_001" and v.Filas[3][16] == "FIRE_001", "duplicado")
	exigir(BV.Indice(fuego, v.Filas[2][1]) == BV.Indice(fuego, v.Filas[3][16]), "las copias no comparten índice")
	-- La autorización no depende de la barra: FIRE_009 sin tarjeta se puede
	-- con Fuego; AIR_001 con tarjeta guardada en otro layout, nunca.
	local s = R.Sanear({ Elemento = "FIRE", Generacion = 1 })
	exigir(
		R.Autoriza(true, s, M.Habilidades[M.IndiceDe("FIRE_009")]) == nil,
		"una habilidad sin tarjeta quedó bloqueada"
	)
	exigir(
		R.Autoriza(true, s, M.Habilidades[M.IndiceDe("AIR_001")]) ~= nil,
		"una tarjeta vieja autorizó otro elemento"
	)
end)

prueba("barra principal: el candado y el editor no cambian para las otras clases", function()
	for id, def in ClassConfig.Clases do
		if not def.Elemental then
			exigir(ClassConfig.ClaveVista(id, "FIRE") == id, `{id}: clave cambiada`)
			exigir(#ClassConfig.HabilidadesVista(id) == #def.Habilidades, `{id}: catálogo recortado`)
		end
	end
end)
