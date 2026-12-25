--!strict
-- MigracionesDatos: los pasos que llevan un perfil guardado de una versión del
-- esquema a la siguiente. Puro (sin servicios de Roblox): DataManager lo llama
-- sobre una COPIA del perfil al cargarlo, y tests/migraciones.spec.luau lo
-- ejecuta fuera de Roblox.

local MigracionesDatos = {}

-- MIGRACIONES[n] transforma datos de la versión n a la n+1.
-- Reconcile completa campos nuevos con valores por defecto; una migración solo
-- hace falta cuando hay que transformar datos existentes.
--
-- Es un registro histórico: un paso viejo no se reescribe aunque use nombres
-- que ya no existen (el v3→v4 sigue escribiendo "Violeta"; el v5→v6 lo
-- normaliza). Cambiar un paso pasado cambia lo que les pasó a datos que ya se
-- migraron.
local MIGRACIONES: { [number]: (any) -> any } = {
	-- v1 -> v2: honor, títulos y skins de estructura (Guerra de Arquitectos).
	[1] = function(datos)
		datos.PuntosHonor = datos.PuntosHonor or 0
		datos.Titulos = datos.Titulos or {}
		datos.SkinsEstructura = datos.SkinsEstructura or { "Ninguna" }
		datos.SkinEstructuraEquipada = datos.SkinEstructuraEquipada or "Ninguna"
		return datos
	end,
	-- v2 -> v3: profesiones y kit inicial de herramientas.
	[2] = function(datos)
		datos.Profesiones = datos.Profesiones or {}
		if datos.KitInicialEntregado == nil then
			datos.KitInicialEntregado = false
		end
		return datos
	end,
	-- v3 -> v4: bandos (la facción "Ninguna" pasa a ser Violeta) y ajustes.
	[3] = function(datos)
		if datos.Faccion ~= "Rojo" and datos.Faccion ~= "Azul" then
			datos.Faccion = "Violeta"
		end
		datos.Ajustes = datos.Ajustes
			or { Genero = "Avatar", ChatPosicion = "Izquierda", ChatTamano = "Normal", ChatVisible = true }
		return datos
	end,
	-- v4 -> v5: diario de subastas y dedupe largo de mensajes de subasta.
	[4] = function(datos)
		datos.Pendientes = datos.Pendientes or { Subastas = {}, Compras = {} }
		datos.MensajesSubasta = datos.MensajesSubasta or {}
		datos.SecuenciaGuardado = datos.SecuenciaGuardado or 0
		return datos
	end,
	-- v5 -> v6: la facción Violeta pasa a llamarse Neutral (se ve blanca).
	-- Idempotente: todo lo que no es Rojo ni Azul queda Neutral, así que
	-- correrla dos veces da lo mismo y además repara un valor corrupto o
	-- ausente. Es el único campo persistido con una facción
	-- (docs/plan-migracion-neutral.md §0b).
	[5] = function(datos)
		if datos.Faccion ~= "Rojo" and datos.Faccion ~= "Azul" then
			datos.Faccion = "Neutral"
		end
		return datos
	end,
	-- v6 -> v7: equipo de 18 ranuras (25/12). Accesorio1/2 pasan a ser
	-- Anillo1/2. Idempotente: si la ranura nueva ya tiene algo no se pisa y el
	-- accesorio vuelve a la mochila (o se queda donde estaba si no hay lugar,
	-- para no perderlo nunca).
	[6] = function(datos)
		local equipo = datos.Equipamiento
		if typeof(equipo) ~= "table" then
			return datos
		end
		for viejo, nuevo in { Accesorio1 = "Anillo1", Accesorio2 = "Anillo2" } do
			local item = equipo[viejo]
			if item == nil then
				continue
			end
			if equipo[nuevo] == nil then
				equipo[nuevo] = item
				equipo[viejo] = nil
			else
				local inv = datos.Inventario
				local slots = if typeof(inv) == "table" then inv.Slots else nil
				local max = if typeof(inv) == "table" and typeof(inv.MaxSlots) == "number" then inv.MaxSlots else 0
				if typeof(slots) == "table" then
					for i = 1, max do
						if slots[tostring(i)] == nil then
							slots[tostring(i)] = item
							equipo[viejo] = nil
							break
						end
					end
				end
			end
		end
		return datos
	end,
}

-- Lleva `datos` (en el lugar) hasta `versionActual`. Falla si los datos son de
-- una versión más nueva (servidor viejo durante una actualización o tras un
-- rollback: cargarlos y guardarlos los corrompería) o si falta un paso.
function MigracionesDatos.Migrar(datos: any, versionActual: number)
	if typeof(datos.Version) ~= "number" then
		datos.Version = 1
	end
	if datos.Version > versionActual then
		error(`Datos en versión {datos.Version}, este servidor solo conoce hasta {versionActual}`)
	end
	while datos.Version < versionActual do
		local paso = MIGRACIONES[datos.Version]
		if not paso then
			error(`Falta la migración desde la versión {datos.Version}`)
		end
		paso(datos)
		datos.Version += 1
	end
end

-- La última versión a la que llevan los pasos (para comprobar que la config y
-- los pasos están de acuerdo).
function MigracionesDatos.Ultima(): number
	local n = 1
	while MIGRACIONES[n] do
		n += 1
	end
	return n
end

return MigracionesDatos
