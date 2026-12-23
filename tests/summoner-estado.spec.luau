--!nocheck
-- Estado de la entidad para el panel del Summoner (EstadoInvocacion, puro).

local E = cargar("ReplicatedStorage/Modules/EstadoInvocacion")

local function campos(t)
	local c = {
		Nombre = "Entidad Física",
		Arquetipo = "PHYSICAL",
		Skin = "FisicaBase",
		Vida = 100,
		VidaMax = 160,
		Mana = 40,
		ManaMax = 40,
		Nivel = 10,
		EstadoIA = "Siguiendo",
		Orden = "DefenderDuenio",
		DistanciaDuenio = 4,
		Ciclo = "Active",
		Efectos = {},
	}
	for k, v in t or {} do
		c[k] = v
	end
	return c
end

prueba("estado: foto inicial y cambios incrementales", function()
	local em = E.NuevoEmisor()
	local v = E.NuevaVista()
	local foto = E.Foto(em, "u1-1", 1, campos(), 0)
	exigir(foto.Tipo == "Foto" and foto.Campos.Vida == 100, "foto completa")
	exigir(E.Aplicar(v, foto), "el cliente acepta la foto")
	exigir(E.Cambio(em, "u1-1", 1, campos(), 1) == nil, "sin cambios no manda nada")
	local c = E.Cambio(em, "u1-1", 1, campos({ Vida = 80 }), 1)
	exigir(c and c.Tipo == "Cambio", "manda el cambio")
	local n = 0
	for _ in c.Campos do
		n += 1
	end
	exigir(n == 1 and c.Campos.Vida == 80, "solo el campo que cambió")
	exigir(E.Aplicar(v, c) and v.Campos.Vida == 80 and v.Campos.Nombre == "Entidad Física", "el cliente junta")
end)

prueba("estado: redondeo — un decimal no dispara un paquete", function()
	local em = E.NuevoEmisor()
	E.Foto(em, "a", 1, campos({ Vida = 100.2, DistanciaDuenio = 4.1 }), 0)
	exigir(E.Cambio(em, "a", 1, campos({ Vida = 100.4, DistanciaDuenio = 4.3 }), 5) == nil, "mismo entero")
	exigir(E.Cambio(em, "a", 1, campos({ Vida = 0 / 0 }), 6).Campos.Vida == 0, "NaN se manda como 0")
end)

prueba("estado: límite de frecuencia y cambios juntados", function()
	local em = E.NuevoEmisor()
	E.Foto(em, "a", 1, campos(), 0)
	local p1 = E.Cambio(em, "a", 1, campos({ Vida = 90 }), 0.6)
	exigir(p1 ~= nil, "primer cambio")
	exigir(E.Cambio(em, "a", 1, campos({ Vida = 80 }), 0.7) == nil and em.Pendiente, "muy pronto: pendiente")
	local p2 = E.Cambio(em, "a", 1, campos({ Vida = 70, Orden = "Pasivo" }), 1.2)
	exigir(p2 and p2.Campos.Vida == 70 and p2.Campos.Orden == "Pasivo", "sale junto con lo último")
end)

prueba("estado: efectos con tope, ordenados y comparados", function()
	local em = E.NuevoEmisor()
	local muchos = {}
	for i = 1, 10 do
		table.insert(muchos, { Nombre = `E{i}`, Hasta = i })
	end
	local foto = E.Foto(em, "a", 1, campos({ Efectos = muchos }), 0)
	exigir(#foto.Campos.Efectos == E.MaxEfectos, "con tope")
	exigir(foto.Campos.Efectos[1].Nombre == "E10", "los más largos primero")
	exigir(E.Cambio(em, "a", 1, campos({ Efectos = muchos }), 5) == nil, "los mismos efectos: nada")
	local c = E.Cambio(em, "a", 1, campos({ Efectos = {} }), 6)
	exigir(c and #c.Campos.Efectos == 0, "se fueron: manda lista vacía")
end)

prueba("estado: reemplazo — nada de la entidad anterior vuelve al HUD", function()
	local em = E.NuevoEmisor()
	local v = E.NuevaVista()
	exigir(E.Aplicar(v, E.Foto(em, "u-1", 1, campos(), 0)), "foto 1")
	local tardio = E.Cambio(em, "u-1", 1, campos({ Vida = 5 }), 1) -- se demora en la red
	local fin = E.Fin(em, "u-1", 1)
	local ciclo = E.Ciclo(em, "u-2", 2, "Replacing")
	local foto2 = E.Foto(em, "u-2", 2, campos({ Arquetipo = "MAGICAL", Vida = 100 }), 2)
	exigir(E.Aplicar(v, fin) and E.Aplicar(v, ciclo) and E.Aplicar(v, foto2), "en orden")
	exigir(v.SummonId == "u-2" and v.Campos.Arquetipo == "MAGICAL", "muestra la nueva")
	exigir(not E.Aplicar(v, tardio), "el cambio tardío de la anterior se descarta")
	exigir(v.Campos.Vida == 100, "la vida sigue siendo la de la nueva")
end)

prueba("estado: duplicados, desorden y generaciones viejas", function()
	local em = E.NuevoEmisor()
	local v = E.NuevaVista()
	local f = E.Foto(em, "a", 3, campos(), 0)
	exigir(E.Aplicar(v, f) and not E.Aplicar(v, f), "un duplicado no se aplica dos veces")
	local viejo = { Tipo = "Foto", SummonId = "z", Generacion = 2, Secuencia = 99, Campos = campos() }
	exigir(not E.Aplicar(v, viejo), "generación anterior")
	local ajeno = { Tipo = "Cambio", SummonId = "otro", Generacion = 3, Secuencia = 100, Campos = { Vida = 1 } }
	exigir(not E.Aplicar(v, ajeno), "cambio de otra entidad")
	local finAjeno = { Tipo = "Fin", SummonId = "otro", Generacion = 3, Secuencia = 101 }
	exigir(not E.Aplicar(v, finAjeno) and v.SummonId == "a", "un Fin ajeno no borra la actual")
end)

prueba("estado: un cambio sin foto previa no se aplica", function()
	local v = E.NuevaVista()
	local c = { Tipo = "Cambio", SummonId = "a", Generacion = 1, Secuencia = 1, Campos = { Vida = 3 } }
	exigir(not E.Aplicar(v, c), "sin foto no hay a qué aplicarlo")
end)

prueba("estado: paquetes con mala forma se ignoran", function()
	local v = E.NuevaVista()
	for _, malo in
		{
			nil,
			5,
			"Foto",
			{},
			{ Tipo = "Otro", SummonId = "a", Generacion = 1, Secuencia = 1 },
			{ Tipo = "Foto", SummonId = 1, Generacion = 1, Secuencia = 1 },
			{ Tipo = "Foto", SummonId = "a", Generacion = 0 / 0, Secuencia = 1 },
			{ Tipo = "Foto", SummonId = "a", Generacion = 1, Secuencia = math.huge },
			{ Tipo = "Foto", SummonId = "a", Generacion = 1, Secuencia = 1, Campos = "x" },
		}
	do
		exigir(not E.Aplicar(v, malo), `aceptó {tostring(malo)}`)
	end
	exigir(v.Secuencia == 0, "nada cambió")
end)

prueba("estado: el emisor manda foto si cambió la entidad", function()
	local em = E.NuevoEmisor()
	E.Foto(em, "a", 1, campos(), 0)
	local p = E.Cambio(em, "b", 2, campos(), 0.1)
	exigir(p.Tipo == "Foto" and p.SummonId == "b", "otra entidad: foto, no cambio")
end)

prueba("estado: la retirada deja el panel vacío", function()
	local em = E.NuevoEmisor()
	local v = E.NuevaVista()
	E.Aplicar(v, E.Foto(em, "a", 1, campos(), 0))
	exigir(E.Aplicar(v, E.Fin(em, "a", 1)), "fin")
	exigir(v.SummonId == nil and next(v.Campos) == nil, "vacío")
	exigir(E.Aplicar(v, E.Ciclo(em, "b", 2, "Summoning")) and v.Ciclo == "Summoning", "invocando otra")
end)

prueba("estado: un campo que pasa a vacío se borra en el cliente", function()
	local em = E.NuevoEmisor()
	local v = E.NuevaVista()
	E.Aplicar(v, E.Foto(em, "a", 1, campos({ Objetivo = "Goblin" }), 0))
	exigir(v.Campos.Objetivo == "Goblin", "con objetivo")
	local c = campos()
	c.Objetivo = nil -- murió el objetivo
	local p = E.Cambio(em, "a", 1, c, 1)
	exigir(p and p.Borrados and p.Borrados[1] == "Objetivo", "lo nombra en Borrados")
	exigir(E.Aplicar(v, p) and v.Campos.Objetivo == nil, "el panel ya no lo muestra")
	exigir(v.Campos.Vida == 100, "lo demás queda")
end)
