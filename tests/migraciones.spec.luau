--!nocheck
-- Las migraciones del perfil (MigracionesDatos, el mismo módulo que usa
-- DataManager al cargar), con foco en la v5 → v6: Violeta pasa a Neutral
-- (docs/plan-migracion-neutral.md §4, «Pruebas de migración»).

local M = cargar("ServerScriptService/Systems/MigracionesDatos")
local GameConfig = cargar("ReplicatedStorage/Configs/GameConfig")
local V = GameConfig.Datos.VersionEsquema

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

-- Igualdad campo por campo, recursiva (no "parece igual").
local function iguales(a, b, ruta)
	ruta = ruta or "datos"
	if type(a) ~= type(b) then
		return false, `{ruta}: {type(a)} contra {type(b)}`
	end
	if type(a) ~= "table" then
		return a == b, `{ruta}: {tostring(a)} contra {tostring(b)}`
	end
	for k, v in a do
		local ok, donde = iguales(v, b[k], `{ruta}.{tostring(k)}`)
		if not ok then
			return false, donde
		end
	end
	for k in b do
		if a[k] == nil then
			return false, `{ruta}.{tostring(k)}: sobra`
		end
	end
	return true, ""
end

local function perfilV5(faccion)
	return {
		Version = 5,
		Faccion = faccion,
		Nivel = 37,
		Experiencia = 12345,
		Oro = 9876,
		Clase = "Paladin",
		Honor = 40,
		Titulos = { "Pionero" },
		Inventario = {
			{ Uid = "u-1", Id = "EspadaHierro", Cantidad = 1, Rareza = "Raro", Meta = { Gemas = { "Rubi" } } },
			{ Uid = "u-2", Id = "Madera", Cantidad = 25 },
		},
		Equipo = { Arma = "u-1" },
		Misiones = { Activas = { M1 = { AceptadaEn = 100, Objetivos = { Lobos = 3 } } } },
		Profesiones = { Herreria = { Nivel = 4, Xp = 120 } },
		Talentos = { Puntos = 2 },
		Ajustes = { Genero = "Avatar", ChatVisible = true },
		Pendientes = { Subastas = {}, Compras = {} },
		MensajesSubasta = {},
		SecuenciaGuardado = 7,
		CooldownsLargos = { ["bando:cambio"] = 5000 },
	}
end

prueba("migraciones: la config y los pasos llegan a la misma versión", function()
	exigir(V == 7, `VersionEsquema es {V}, esperaba 7`)
	exigir(M.Ultima() == V, `los pasos llegan a v{M.Ultima()}, la config dice v{V}`)
end)

prueba("migraciones: un perfil v5 Violeta queda Neutral y todo lo demás intacto", function()
	local antes = perfilV5("Violeta")
	local d = copia(antes)
	M.Migrar(d, V)
	exigir(d.Faccion == "Neutral", `quedó {tostring(d.Faccion)}`)
	exigir(d.Version == 7, `versión {d.Version}`)
	local esperado = copia(antes)
	esperado.Faccion, esperado.Version = "Neutral", 7
	local ok, donde = iguales(d, esperado)
	exigir(ok, `la migración tocó otra cosa: {donde}`)
end)

prueba("migraciones: Rojo y Azul no cambian", function()
	for _, f in { "Rojo", "Azul" } do
		local d = perfilV5(f)
		M.Migrar(d, V)
		exigir(d.Faccion == f, `{f} quedó {tostring(d.Faccion)}`)
	end
end)

prueba("migraciones: el paso v5 → v6 es idempotente", function()
	local d = perfilV5("Violeta")
	M.Migrar(d, V)
	local una = copia(d)
	-- Volver a aplicar el paso (como si el perfil se hubiera guardado a medias).
	d.Version = 5
	M.Migrar(d, V)
	local ok, donde = iguales(d, una)
	exigir(ok, `dos pasadas no dan lo mismo: {donde}`)
end)

prueba("migraciones: un valor corrupto o ausente queda Neutral", function()
	for _, f in { "", "Verde", "violeta", 3, "Ninguna" } do
		local d = perfilV5(f)
		M.Migrar(d, V)
		exigir(d.Faccion == "Neutral", `{tostring(f)} quedó {tostring(d.Faccion)}`)
	end
	local d = perfilV5("Rojo")
	d.Faccion = nil
	M.Migrar(d, V)
	exigir(d.Faccion == "Neutral", "ausente no quedó Neutral")
end)

prueba("migraciones: un perfil v1 recorre v1 → v7 y termina Neutral", function()
	-- El paso v3 → v4 (histórico) escribe "Violeta"; el v5 → v6 lo normaliza.
	local d = { Version = 1, Faccion = "Ninguna", Oro = 50, Inventario = {} }
	M.Migrar(d, V)
	exigir(d.Version == 7, `versión {d.Version}`)
	exigir(d.Faccion == "Neutral", `quedó {tostring(d.Faccion)}`)
	exigir(d.Oro == 50, "tocó el oro")
	local r = { Version = 1, Faccion = "Rojo", Inventario = {} }
	M.Migrar(r, V)
	exigir(r.Faccion == "Rojo", "un Rojo de v1 no siguió Rojo")
end)

prueba("migraciones: datos de una versión más nueva no se cargan", function()
	local d = perfilV5("Rojo")
	d.Version = 8
	local ok = pcall(M.Migrar, d, V)
	exigir(not ok, "cargó datos v8 en un servidor v7")
	exigir(d.Version == 8 and d.Faccion == "Rojo", "tocó datos que no podía cargar")
end)

-- v6 → v7 (25/12): las dos ranuras de accesorio pasan a ser los dos primeros anillos.
local function perfilV6()
	local d = perfilV5("Rojo")
	d.Version = 6
	d.Equipamiento = {
		Casco = { Uid = "c", ItemId = "CascoCuero", Cantidad = 1, Rareza = "Comun" },
		Accesorio1 = { Uid = "a1", ItemId = "AnilloCobre", Cantidad = 1, Rareza = "Comun" },
		Accesorio2 = { Uid = "a2", ItemId = "AnilloPlata", Cantidad = 1, Rareza = "Raro" },
	}
	d.Inventario = { MaxSlots = 20, Slots = {} }
	return d
end

prueba("migraciones: v6 → v7 pasa Accesorio1/2 a Anillo1/2 sin tocar el resto", function()
	local d = perfilV6()
	M.Migrar(d, V)
	local e = d.Equipamiento
	exigir(e.Anillo1 and e.Anillo1.Uid == "a1", "Accesorio1 no quedó en Anillo1")
	exigir(e.Anillo2 and e.Anillo2.Uid == "a2", "Accesorio2 no quedó en Anillo2")
	exigir(e.Accesorio1 == nil and e.Accesorio2 == nil, "quedaron las ranuras viejas")
	exigir(e.Casco and e.Casco.Uid == "c", "tocó el casco")
	exigir(next(d.Inventario.Slots) == nil, "movió algo a la mochila")
end)

prueba("migraciones: v6 → v7 es idempotente y nunca pierde un accesorio", function()
	local d = perfilV6()
	M.Migrar(d, V)
	local una = copia(d)
	d.Version = 6
	M.Migrar(d, V)
	local ok, donde = iguales(d, una)
	exigir(ok, `dos pasadas no dan lo mismo: {donde}`)
	-- Si la ranura nueva ya está ocupada, el accesorio va a la mochila.
	local c = perfilV6()
	c.Equipamiento.Anillo1 = { Uid = "x", ItemId = "AnilloCobre", Cantidad = 1, Rareza = "Comun" }
	M.Migrar(c, V)
	exigir(c.Equipamiento.Anillo1.Uid == "x", "pisó el anillo que ya estaba")
	exigir(c.Inventario.Slots["1"] and c.Inventario.Slots["1"].Uid == "a1", "el accesorio no fue a la mochila")
end)
