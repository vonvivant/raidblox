--!nocheck
-- Barras expandibles (13/12): hasta seis barras de tarjetas por clase.
-- Pruebas puras de BarrasVisuales: perfil viejo, +/−, guardado y reingreso,
-- clases separadas, asignar/quitar/mover, catálogo siempre disponible,
-- selector del Summoner, cooldown compartido, pedidos malformados y repetidos.
-- La UI y Studio no se prueban acá (ver el guion).

local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local BV = cargar("ReplicatedStorage/Modules/BarrasVisuales")

local CON_BARRAS = "Chatarrero"
local BASICA = "Guerrero"

local function porCategoria(clase)
	local cats = {}
	for _, h in ClassConfig.Clases[clase].Habilidades do
		local c = h.Categoria or 1
		cats[c] = cats[c] or {}
		table.insert(cats[c], h.Id)
	end
	return cats
end

local function equipadas(clase)
	return ClassConfig.BarrasPorDefecto(clase)
end

-- Aplica un pedido armado como lo arma el remote y devuelve la disposición.
local function aplicar(clase, crudo, eq, ...)
	local p = BV.LeerPedido(...)
	exigir(p ~= nil, "pedido inválido en la prueba")
	return BV.Aplicar(clase, crudo, eq, p)
end

-- Simula la persistencia: lo que se guarda pasa por JSON-like (copia) y se
-- vuelve a leer con Sanear, como al reingresar.
local function copia(t)
	if type(t) ~= "table" then
		return t
	end
	local c = {}
	for k, v in t do
		c[k] = copia(v)
	end
	return c
end

prueba("barras visuales: perfil viejo sin campo = la barra de siempre, una sola fila", function()
	for id, def in ClassConfig.Clases do
		if def.BarrasDerivadas then
			continue
		end
		local eq = equipadas(id)
		local v = BV.Vista(id, nil, eq)
		exigir(v.Visibles == 1, `{id}: un perfil viejo tiene que ver 1 barra`)
		if def.Barras then
			-- Igual que armarBarra: en el orden del catálogo, por bloque.
			for b = 1, def.Barras do
				local pos = 0
				for _, h in def.Habilidades do
					if h.Categoria == b and table.find(eq, h.Id) and pos < 4 then
						pos += 1
						exigir(v.Filas[1][(b - 1) * 4 + pos] == h.Id, `{id}: la fila 1 no coincide en el bloque {b}`)
					end
				end
			end
		else
			for i = 1, BV.SlotsFila1(id) do
				exigir(v.Filas[1][i] == def.Habilidades[i].Id, `{id}: la fila 1 de 4 habilidades cambió`)
			end
		end
		for f = 2, 6 do
			exigir(next(v.Filas[f]) == nil, `{id}: la fila {f} tendría que estar vacía`)
		end
	end
end)

prueba("pociones: solo consumibles de la familia Pocion pueden ser tarjetas", function()
	local vida = BV.ReferenciaPocion("PocionVida")
	local mana = BV.ReferenciaPocion("PocionMana")
	exigir(vida == "item:PocionVida" and mana == "item:PocionMana", "referencias de pociones inestables")
	exigir(BV.PocionDeTarjeta(vida) == "PocionVida", "no decodificó una poción válida")
	exigir(
		BV.TarjetaValida(CON_BARRAS, vida) and BV.TarjetaValida(BASICA, mana),
		"las pociones deben poder ir en todas las clases"
	)
	for _, id in { "Madera", "Hierro", "NoExiste", "PocionFalsa", "Daga", "PocionVida:trampa" } do
		exigir(BV.ReferenciaPocion(id) == nil, `aceptó un item prohibido: {id}`)
	end
	for _, referencia in { "item:Madera", "item:NoExiste", "item:PocionFalsa", "item:", "item:item:PocionVida" } do
		exigir(not BV.TarjetaValida(CON_BARRAS, referencia), `aceptó referencia falsa: {referencia}`)
	end
	exigir(BV.ReferenciaPocion({}) == nil and BV.PocionDeTarjeta({}) == nil, "aceptó referencias malformadas")
end)

prueba("pociones: colocar, intercambiar, guardar y reingresar sin perder el tipo", function()
	local eq = equipadas(CON_BARRAS)
	local vida, mana = BV.ReferenciaPocion("PocionVida"), BV.ReferenciaPocion("PocionMana")
	local d = aplicar(CON_BARRAS, nil, eq, "Agregar", 1)
	local inicial = BV.Vista(CON_BARRAS, d, eq).Filas[1][1]
	d = aplicar(CON_BARRAS, d, eq, "Asignar", 2, 5, vida)
	d = aplicar(CON_BARRAS, d, eq, "Asignar", 1, 2, mana)
	exigir(d ~= nil, "no colocó pociones como skills")
	local d2 = aplicar(CON_BARRAS, d, eq, "Mover", 2, 5, vida, 1, 1, inicial)
	local vista = BV.Vista(CON_BARRAS, d2, eq)
	exigir(vista.Filas[1][1] == vida and vista.Filas[2][5] == inicial, "no intercambió la poción y la skill")
	local guardado = BV.Sanear(CON_BARRAS, copia(d2))
	local regreso = BV.Vista(CON_BARRAS, guardado, eq)
	exigir(
		regreso.Filas[1][1] == vida and regreso.Filas[1][2] == mana,
		"desaparecieron las pociones al volver a entrar"
	)
	d2 = aplicar(CON_BARRAS, guardado, eq, "Quitar", 1, 1, vida)
	exigir(
		BV.Vista(CON_BARRAS, d2, eq).Filas[1][1] == nil,
		"no permitió vaciar la casilla de poción con click derecho"
	)
	-- La ranura del inventario no se guarda; solo el tipo de item.
	exigir(
		not string.find(vida, "Uid", 1, true) and not string.find(vida, "slot", 1, true),
		"referencia de poción acoplada al inventario"
	)
end)

prueba("pociones: primera casilla vacía y reglas de clase no se alteran", function()
	local vida = BV.ReferenciaPocion("PocionVida")
	local mana = BV.ReferenciaPocion("PocionMana")
	local eq = equipadas(BASICA)
	local d = aplicar(BASICA, nil, eq, "Quitar", 1, 2)
	d = aplicar(BASICA, d, eq, "ColocarPrimera", vida)
	exigir(BV.Vista(BASICA, d, eq).Filas[1][2] == vida, "la clase básica no puede colocar una poción")
	local no, ocupada = aplicar(BASICA, d, eq, "AsignarVacia", 1, 2, mana)
	exigir(no == nil and ocupada == "OCUPADA", "un + obsoleto reemplazó una poción")
	local malo, motivo = aplicar(BASICA, d, eq, "Asignar", 1, 3, "item:Madera")
	exigir(malo == nil and motivo == "HABILIDAD", "se coló un objeto no consumible")
end)

prueba("barras visuales: + de 1 a 6; el séptimo no crea fila", function()
	local eq = equipadas(CON_BARRAS)
	local d = nil
	for n = 1, 5 do
		local nueva, motivo = aplicar(CON_BARRAS, d, eq, "Agregar", n)
		exigir(nueva and nueva.Visibles == n + 1, `+ con {n} visibles: {tostring(motivo)}`)
		d = nueva
	end
	local nada, motivo = aplicar(CON_BARRAS, d, eq, "Agregar", 6)
	exigir(nada == nil and motivo == "MAXIMO", "el séptimo + tendría que rechazarse")
end)

prueba("barras visuales: − de 6 a 1 sin borrar; + restaura las tarjetas exactas", function()
	local eq = equipadas(CON_BARRAS)
	local cats = porCategoria(CON_BARRAS)
	local d = nil
	for n = 1, 5 do
		d = aplicar(CON_BARRAS, d, eq, "Agregar", n)
	end
	-- Una tarjeta distinta en cada fila extra.
	for f = 2, 6 do
		d = aplicar(CON_BARRAS, d, eq, "Asignar", f, f, cats[4][1])
		d = aplicar(CON_BARRAS, d, eq, "Asignar", f, 16, cats[1][f - 1])
	end
	local antes = copia(d.Barras)
	for n = 6, 2, -1 do
		d = aplicar(CON_BARRAS, d, eq, "Ocultar", n)
		exigir(d.Visibles == n - 1, "− tendría que bajar de a una")
	end
	local nada, motivo = aplicar(CON_BARRAS, d, eq, "Ocultar", 1)
	exigir(nada == nil and motivo == "MINIMO", "la fila 1 no se oculta")
	for n = 1, 5 do
		d = aplicar(CON_BARRAS, d, eq, "Agregar", n)
	end
	for f = 2, 6 do
		for s, id in antes[tostring(f)] do
			exigir(d.Barras[tostring(f)][s] == id, `la fila {f} perdió la tarjeta {s} al ocultar`)
		end
	end
end)

prueba("barras visuales: guardar y reingresar deja cada tarjeta en su botón", function()
	local eq = equipadas(CON_BARRAS)
	local cats = porCategoria(CON_BARRAS)
	local d = aplicar(CON_BARRAS, nil, eq, "Agregar", 1)
	d = aplicar(CON_BARRAS, d, eq, "Agregar", 2)
	d = aplicar(CON_BARRAS, d, eq, "Asignar", 3, 7, cats[2][3])
	d = aplicar(CON_BARRAS, d, eq, "Asignar", 2, 1, cats[3][1])
	local perfil = { [CON_BARRAS] = copia(d) }
	local vuelta = BV.ParaCliente(CON_BARRAS, perfil)
	exigir(vuelta and vuelta.Visibles == 3, "al reingresar tienen que verse 3 barras")
	local v1, v2 = BV.Vista(CON_BARRAS, d, eq), BV.Vista(CON_BARRAS, vuelta, eq)
	for f = 1, 6 do
		for s = 1, 16 do
			exigir(v1.Filas[f][s] == v2.Filas[f][s], `fila {f} botón {s} cambió al reingresar`)
		end
	end
	exigir(v2.Filas[3][7] == cats[2][3] and v2.Filas[2][1] == cats[3][1], "las tarjetas no volvieron a su lugar")
end)

prueba("barras visuales: cada clase guarda su propia distribución", function()
	local perfil = {}
	local eqA, eqB = equipadas(CON_BARRAS), equipadas(BASICA)
	local a = aplicar(CON_BARRAS, perfil[CON_BARRAS], eqA, "Agregar", 1)
	perfil[CON_BARRAS] = a
	local b = aplicar(BASICA, perfil[BASICA], eqB, "Agregar", 1)
	b = aplicar(BASICA, b, eqB, "Agregar", 2)
	b = aplicar(BASICA, b, eqB, "Asignar", 3, 2, ClassConfig.Clases[BASICA].Habilidades[1].Id)
	perfil[BASICA] = b
	-- Volver a la primera clase: la suya, intacta.
	local vueltaA = BV.ParaCliente(CON_BARRAS, perfil)
	exigir(vueltaA.Visibles == 2 and vueltaA.Barras["3"] == nil, "la clase A tomó la distribución de la B")
	local vueltaB = BV.ParaCliente(BASICA, perfil)
	exigir(vueltaB.Visibles == 3, "la clase B perdió sus barras")
	-- Una habilidad de otra clase no entra.
	local ajena = ClassConfig.Clases[CON_BARRAS].Habilidades[1].Id
	local nada, motivo = aplicar(BASICA, b, eqB, "Asignar", 2, 1, ajena)
	exigir(nada == nil and motivo == "HABILIDAD", "aceptó una habilidad de otra clase")
end)

prueba("barras visuales: asignar, quitar, mover e intercambiar no pierden otras tarjetas", function()
	local eq = equipadas(CON_BARRAS)
	local cats = porCategoria(CON_BARRAS)
	local d = aplicar(CON_BARRAS, nil, eq, "Agregar", 1)
	d = aplicar(CON_BARRAS, d, eq, "Agregar", 2)
	d = aplicar(CON_BARRAS, d, eq, "Asignar", 2, 1, cats[1][1])
	d = aplicar(CON_BARRAS, d, eq, "Asignar", 2, 2, cats[2][1])
	d = aplicar(CON_BARRAS, d, eq, "Asignar", 3, 9, cats[3][1])
	-- Intercambio entre filas extra.
	d = aplicar(CON_BARRAS, d, eq, "Mover", 2, 1, cats[1][1], 3, 9, cats[3][1])
	exigir(d.Barras["2"]["1"] == cats[3][1] and d.Barras["3"]["9"] == cats[1][1], "no intercambió")
	exigir(d.Barras["2"]["2"] == cats[2][1], "el intercambio tocó otra tarjeta")
	-- Mover a un lugar vacío.
	d = aplicar(CON_BARRAS, d, eq, "Mover", 2, 2, cats[2][1], 2, 16, "")
	exigir(d.Barras["2"]["2"] == nil and d.Barras["2"]["16"] == cats[2][1], "no movió al vacío")
	-- Quitar una deja las demás.
	d = aplicar(CON_BARRAS, d, eq, "Quitar", 2, 16)
	exigir(d.Barras["2"]["16"] == nil and d.Barras["2"]["1"] == cats[3][1], "quitar borró de más")
	-- Repetir la misma tarjeta en dos lugares está permitido.
	d = aplicar(CON_BARRAS, d, eq, "Asignar", 3, 1, cats[3][1])
	exigir(d.Barras["3"]["1"] == cats[3][1] and d.Barras["2"]["1"] == cats[3][1], "no deja repetir")
	-- La fila 1 queda como estaba.
	local v = BV.Vista(CON_BARRAS, d, eq)
	local base = BV.Vista(CON_BARRAS, nil, eq)
	for s = 1, 16 do
		exigir(v.Filas[1][s] == base.Filas[1][s], "editar las filas extra cambió la fila 1")
	end
end)

prueba("barras visuales: ubicaciones libres y persistentes en todas las filas", function()
	local eq = equipadas(CON_BARRAS)
	local base = BV.Vista(CON_BARRAS, nil, eq).Filas[1]
	-- Dentro del bloque I: sí.
	local d = aplicar(CON_BARRAS, nil, eq, "Mover", 1, 1, base[1], 1, 4, base[4])
	local f1 = BV.Vista(CON_BARRAS, d, eq).Filas[1]
	exigir(f1[1] == base[4] and f1[4] == base[1], "no reordenó dentro del bloque")
	-- Los bloques ya no limitan la ubicación visual.
	local cruzada = aplicar(CON_BARRAS, nil, eq, "Mover", 1, 1, base[1], 1, 13, base[13])
	exigir(BV.Vista(CON_BARRAS, cruzada, eq).Filas[1][13] == base[1], "no cruzó bloques")
	-- Asignar no cambia lo equipado; puede duplicar en la barra 1.
	local asignada = aplicar(CON_BARRAS, nil, eq, "Asignar", 1, 1, base[2])
	exigir(BV.Vista(CON_BARRAS, asignada, eq).Filas[1][1] == base[2], "no asignó en barra 1")
	-- Mover entre barras libera el origen, sin que Vista lo autocomplemente.
	local d2 = aplicar(CON_BARRAS, nil, eq, "Agregar", 1)
	d2 = aplicar(CON_BARRAS, d2, eq, "Mover", 1, 4, base[4], 2, 4, "")
	local v2 = BV.Vista(CON_BARRAS, d2, eq)
	exigir(v2.Filas[1][4] == nil and v2.Filas[2][4] == base[4], "no movió 1.4 a 2.4")
	exigir(d2.Version == 2, "movimiento no migró a v2")
	-- Quitar una equipada solo borra su tarjeta, nunca la desequipa.
	local quitada = aplicar(CON_BARRAS, nil, eq, "Quitar", 1, 1)
	exigir(BV.Vista(CON_BARRAS, quitada, eq).Filas[1][1] == nil, "no conservó el hueco")
	-- El pedido seguro de Quitar compara la identidad visible.
	local esperado = BV.LeerPedido("Quitar", 1, 1, base[1])
	local _, motivoObsoleto = BV.Aplicar(CON_BARRAS, asignada, eq, esperado)
	exigir(motivoObsoleto == "DESACTUALIZADO", "Quitar borraría una tarjeta distinta")
	-- Un guardado manipulado con Cat IV en el bloque I no se lee.
	local cats = porCategoria(CON_BARRAS)
	local s = BV.Sanear(CON_BARRAS, { Version = 1, Visibles = 1, Barras = { ["1"] = { ["1"] = cats[4][1] } } })
	exigir(s.Barras["1"] == nil, "Sanear dejó una Cat IV en el bloque I")
end)

prueba("barras visuales: ids inexistentes, ajenos y el selector del Summoner", function()
	local eq = equipadas(CON_BARRAS)
	local d = aplicar(CON_BARRAS, nil, eq, "Agregar", 1)
	for _, malo in { "NoExiste", string.rep("x", 41) } do
		local p = BV.LeerPedido("Asignar", 2, 1, malo)
		if p then
			local nada, motivo = BV.Aplicar(CON_BARRAS, d, eq, p)
			exigir(nada == nil and motivo == "HABILIDAD", `aceptó {malo}`)
		end
	end
	-- Summoner: las invocaciones (Selector) no van en tarjetas; su fila 1 no se edita.
	local sel = nil
	for _, h in ClassConfig.Clases.Summoner.Habilidades do
		if h.Selector then
			sel = h.Id
		end
	end
	exigir(sel ~= nil, "el Summoner tendría que tener habilidades del selector")
	local ds = aplicar("Summoner", nil, {}, "Agregar", 1)
	local nada, motivo = aplicar("Summoner", ds, {}, "Asignar", 2, 1, sel)
	exigir(nada == nil and motivo == "HABILIDAD", "dejó poner una invocación en una tarjeta")
	nada, motivo = aplicar("Summoner", ds, {}, "Mover", 1, 1, "", 1, 2, "")
	exigir(nada == nil and motivo == "DERIVADA", "dejó editar la fila 1 del Summoner")
	exigir(not BV.Ejecutable("Summoner", sel, 2, { sel }), "una invocación sería ejecutable desde una tarjeta")
	-- Una habilidad de un arquetipo que no está activo: tarjeta deshabilitada.
	local otra = nil
	for _, h in ClassConfig.Clases.Summoner.Habilidades do
		if not h.Selector and h.Dueno == "Invocacion" then
			otra = h.Id
			break
		end
	end
	if otra then
		exigir(not BV.Ejecutable("Summoner", otra, 2, {}), "una habilidad de otro arquetipo sería ejecutable")
	end
	-- Clase inexistente.
	local x, m = BV.Aplicar("NoEsClase", nil, {}, BV.LeerPedido("Agregar", 1))
	exigir(x == nil and m == "CLASE", "aceptó una clase inexistente")
end)

prueba("barras visuales: una tarjeta repetida usa la misma habilidad (recarga por SkillId)", function()
	local eq = equipadas(CON_BARRAS)
	local id = eq[1]
	local d = aplicar(CON_BARRAS, nil, eq, "Agregar", 1)
	d = aplicar(CON_BARRAS, d, eq, "Asignar", 2, 1, id)
	d = aplicar(CON_BARRAS, d, eq, "Asignar", 2, 9, id)
	local v = BV.Vista(CON_BARRAS, d, eq)
	-- Las tres tarjetas apuntan al mismo índice: el cliente dibuja una sola
	-- recarga (cooldowns[indice]) y el servidor cobra por SkillId.
	local indice = BV.Indice(CON_BARRAS, id)
	exigir(indice > 0, "sin índice")
	local vistas = 0
	for f = 1, 2 do
		for s = 1, 16 do
			if v.Filas[f][s] == id then
				vistas += 1
				exigir(BV.Indice(CON_BARRAS, v.Filas[f][s]) == indice, "dos tarjetas con distinto índice")
			end
		end
	end
	exigir(vistas == 3, `la habilidad tendría que verse 3 veces y se ve {vistas}`)
	-- La guarda no lleva recargas por tarjeta.
	for _, fila in d.Barras do
		for _, valor in fila do
			exigir(type(valor) == "string", "se guardó algo que no es un SkillId")
		end
	end
end)

prueba("barras visuales: catalogo propio siempre ejecutable sin equipamiento", function()
	local eqAnterior = equipadas(CON_BARRAS)
	local todas = ClassConfig.HabilidadesDisponibles(CON_BARRAS)
	exigir(#todas > #eqAnterior, "falta una habilidad que no estaba en el loadout viejo")
	local idNuevo = nil
	for _, id in todas do
		if not table.find(eqAnterior, id) then
			idNuevo = id
			break
		end
	end
	exigir(idNuevo ~= nil, "no encontro una habilidad fuera del loadout antiguo")
	exigir(BV.Ejecutable(CON_BARRAS, idNuevo, 1, {}), "la barra 1 sigue bloqueando habilidades no equipadas")
	exigir(
		BV.Ejecutable(CON_BARRAS, idNuevo, 2, eqAnterior),
		"la barra extra sigue bloqueando habilidades no equipadas"
	)
	exigir(not BV.Ejecutable(CON_BARRAS, "HabilidadInventada", 1, todas), "aceptó una habilidad ajena al catalogo")
	local d = aplicar(CON_BARRAS, nil, todas, "Agregar", 1)
	d = aplicar(CON_BARRAS, d, todas, "Asignar", 2, 7, idNuevo)
	exigir(BV.Vista(CON_BARRAS, d, todas).Filas[2][7] == idNuevo, "no colocó la habilidad nueva")
	-- Cambiar el conjunto legado no altera la disposición v2 ni la ejecución.
	local v = BV.Vista(CON_BARRAS, d, {})
	exigir(
		v.Filas[2][7] == idNuevo and BV.Ejecutable(CON_BARRAS, idNuevo, 2, {}),
		"una lista de equipamiento vacía desactivó la habilidad"
	)
end)

prueba("colocar: K elige primera vacia visible y no reemplaza tarjetas", function()
	local clase = CON_BARRAS
	local eq = ClassConfig.HabilidadesDisponibles(clase)
	local base = BV.Vista(clase, nil, eq)
	for slot = 1, 16 do
		exigir(base.Filas[1][slot] ~= nil, "la barra inicial no esta completa")
	end
	local f0, s0 = BV.PrimerHueco(clase, nil, eq)
	exigir(f0 == nil and s0 == nil, "en una unica barra llena no hay huecos")
	local nada, motivo = aplicar(clase, nil, eq, "ColocarPrimera", eq[1])
	exigir(nada == nil and motivo == "SIN_ESPACIO", "Colocar sobrescribio barra llena")
	-- La primera casilla vacia es la primera de barra 1, aunque existan
	-- espacios libres en barras extra.
	local d = aplicar(clase, nil, eq, "Agregar", 1)
	d = aplicar(clase, d, eq, "Quitar", 1, 4)
	local f, slot = BV.PrimerHueco(clase, d, eq)
	exigir(f == 1 and slot == 4, "la prioridad de huecos es 1.4")
	local anterior = BV.Vista(clase, d, eq).Filas[1][5]
	d = aplicar(clase, d, eq, "ColocarPrimera", eq[2])
	local v = BV.Vista(clase, d, eq)
	exigir(v.Filas[1][4] == eq[2] and v.Filas[1][5] == anterior, "Colocar reemplazo otra habilidad")
	local f2, s2 = BV.PrimerHueco(clase, d, eq)
	exigir(f2 == 2 and s2 == 1, "el siguiente hueco deberia ser 2.1")
	d = aplicar(clase, d, eq, "ColocarPrimera", eq[3])
	exigir(BV.Vista(clase, d, eq).Filas[2][1] == eq[3], "Colocar no avanzo a barra 2")
end)

prueba("colocar: + asigna solo si el destino sigue vacio", function()
	local clase = CON_BARRAS
	local eq = ClassConfig.HabilidadesDisponibles(clase)
	local d = aplicar(clase, nil, eq, "Agregar", 1)
	local id = eq[#eq]
	local p = BV.LeerPedido("AsignarVacia", 2, 4, id)
	exigir(p ~= nil and p.Accion == "AsignarVacia", "pedido de + invalido")
	local nuevo, motivo = BV.Aplicar(clase, d, eq, p)
	exigir(nuevo ~= nil and motivo == nil, "no coloco en +")
	exigir(BV.Vista(clase, nuevo, eq).Filas[2][4] == id, "no coloco en el destino elegido")
	local rechazado, ocupado = BV.Aplicar(clase, nuevo, eq, p)
	exigir(rechazado == nil and ocupado == "OCUPADA", "reemplazo una casilla ocupada con un click obsoleto")
	local errado = BV.LeerPedido("AsignarVacia", 2, 5, {})
	exigir(errado == nil, "acepto skillId malformado")
	local ajena, motivoAjena = aplicar(clase, nuevo, eq, "AsignarVacia", 2, 5, "NoExiste")
	exigir(ajena == nil and motivoAjena == "HABILIDAD", "permitio skill de otra clase")
end)

prueba("colocar: elige un hueco solo en barras visibles", function()
	local clase = CON_BARRAS
	local eq = ClassConfig.HabilidadesDisponibles(clase)
	local d = aplicar(clase, nil, eq, "Agregar", 1)
	d = aplicar(clase, d, eq, "AsignarVacia", 2, 1, eq[1])
	local f, slot = BV.PrimerHueco(clase, d, eq)
	exigir(f == 2 and slot == 2, "no salteo el primer hueco ocupado")
	d = aplicar(clase, d, eq, "Ocultar", 2)
	local f2, s2 = BV.PrimerHueco(clase, d, eq)
	exigir(f2 == nil and s2 == nil, "ofrecio un hueco de una barra oculta")
	local nada, motivo = aplicar(clase, d, eq, "ColocarPrimera", eq[3])
	exigir(nada == nil and motivo == "SIN_ESPACIO", "modifico una barra oculta")
	-- El Summoner conserva su fila derivada, que no puede usarse como hueco.
	local summoner = "Summoner"
	local ds = aplicar(summoner, nil, {}, "Agregar", 1)
	local fs, ss = BV.PrimerHueco(summoner, ds, {})
	exigir(fs == 2 and ss == 1, "ofrecio la fila derivada del Summoner")
end)

prueba("barras visuales: pedidos malformados, repetidos y guardados corruptos", function()
	local malos = {
		{ "Borrar", 1 },
		{ "Agregar", 0 },
		{ "Agregar", 7 },
		{ "Agregar", 0 / 0 },
		{ "Agregar", 1.5 },
		{ "Asignar", 2, 17, "X" },
		{ "Asignar", 7, 1, "X" },
		{ "Asignar", 2, 1, "" },
		{ "Asignar", 2, 1, {} },
		{ "Quitar", 2, math.huge },
		{ "Mover", 2, 1, "a", 2 },
		{ "Mover", 2, 1, nil, 2, 2, "" },
		{ {}, 1 },
	}
	for i, args in malos do
		exigir(BV.LeerPedido(table.unpack(args, 1, 7)) == nil, `aceptó el pedido malformado {i}`)
	end
	local eq = equipadas(CON_BARRAS)
	-- Repetido: un segundo + con el mismo conteo no suma otra fila.
	local d = aplicar(CON_BARRAS, nil, eq, "Agregar", 1)
	local nada, motivo = aplicar(CON_BARRAS, d, eq, "Agregar", 1)
	exigir(nada == nil and motivo == "DESACTUALIZADO", "un + repetido sumó dos filas")
	-- Mover con lo que el cliente veía desactualizado.
	nada, motivo = aplicar(CON_BARRAS, d, eq, "Mover", 2, 1, "algo", 2, 2, "")
	exigir(nada == nil and motivo == "DESACTUALIZADO", "movió con datos viejos")
	-- Editar una fila oculta.
	nada, motivo = aplicar(CON_BARRAS, d, eq, "Asignar", 4, 1, eq[1])
	exigir(nada == nil and motivo == "OCULTA", "editó una fila oculta")
	-- Guardados corruptos: se leen sin romper.
	local corruptos = {
		"texto",
		{ Version = 1, Visibles = 0 / 0, Barras = { ["2"] = { ["1"] = 5, ["2"] = {}, ["99"] = eq[1] } } },
		{ Version = 1, Visibles = 3.5, Barras = "x" },
		{ Version = 1, Visibles = 99, Barras = { ["9"] = { ["1"] = eq[1] }, [1] = { eq[1] } } },
	}
	for i, crudo in corruptos do
		local s = BV.Sanear(CON_BARRAS, crudo)
		if s then
			exigir(s.Visibles >= 1 and s.Visibles <= 6, `corrupto {i}: Visibles fuera de rango`)
			for f, fila in s.Barras do
				exigir(tonumber(f) and tonumber(f) >= 1 and tonumber(f) <= 6, `corrupto {i}: fila {f}`)
				for k, id in fila do
					exigir(tonumber(k) and tonumber(k) <= 16 and type(id) == "string", `corrupto {i}: slot {k}`)
				end
			end
		end
	end
	-- Versión desconocida: no se pisa.
	nada, motivo = aplicar(CON_BARRAS, { Version = 3, Visibles = 3, Barras = {} }, eq, "Agregar", 3)
	exigir(nada == nil and motivo == "VERSION", "pisó una disposición de una versión más nueva")
	exigir(BV.ParaCliente(CON_BARRAS, { [CON_BARRAS] = { Version = 3 } }) == false, "mandó una versión desconocida")
	-- Sin perfil o sin clase.
	exigir(
		BV.ParaCliente(nil, {}) == false and BV.ParaCliente(CON_BARRAS, nil) == false,
		"sin datos tendría que ser false"
	)
end)

prueba("barras visuales: 6 filas de 16 entran y la guarda es chica", function()
	local eq = equipadas(CON_BARRAS)
	local habs = ClassConfig.Clases[CON_BARRAS].Habilidades
	local d = nil
	for n = 1, 5 do
		d = aplicar(CON_BARRAS, d, eq, "Agregar", n)
	end
	for f = 2, 6 do
		for s = 1, 16 do
			d = aplicar(CON_BARRAS, d, eq, "Asignar", f, s, habs[((f * 16 + s) % #habs) + 1].Id)
		end
	end
	local total = 0
	for _, fila in d.Barras do
		for _ in fila do
			total += 1
		end
	end
	exigir(total == 96, `tendrían que ser 96 tarjetas y son {total}`)
	local v = BV.Vista(CON_BARRAS, d, eq)
	exigir(v.Visibles == 6, "no se ven las 6")
end)
