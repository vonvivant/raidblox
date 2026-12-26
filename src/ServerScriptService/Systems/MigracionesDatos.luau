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
	-- v7 -> v8: el Mago pasa a ser el Archimago (25/12, docs/archimago.md), y
	-- las cuatro habilidades del Guerrero toman sus ids GUERRERO_001–004
	-- (docs/guerrero.md; misma habilidad, mismos números).
	-- La clase, las barras y las recargas largas de la clase vieja pasan a la
	-- nueva con los ids del catálogo de 30. Nivel, experiencia, inventario,
	-- equipo, oro, talentos (mismos ids en el árbol del Archimago) y todo lo
	-- demás quedan como estaban. Idempotente y sin pisar nada:
	--   * "Mago" exacto: "MagoElemental" y las demás clases no se tocan.
	--   * Si ya había barras del Archimago, valen esas; las del Mago solo
	--     llenan huecos, sin duplicar una tarjeta, y lo que no entra se
	--     guarda aparte (`_Legado_Mago`) en vez de perderse.
	--   * Dos recargas que caen en el mismo id: vale la que vence más tarde
	--     (nunca se suman ni se acortan). Lo no numérico o no finito se
	--     descarta (no es una recarga válida).
	--   * Un id que no está en el mapa queda tal cual (no se convierte en otro).
	[7] = function(datos)
		local MAPA: { [string]: string } = {
			ProyectilArcano = "ARCHIMAGO_007",
			BolaFuego = "ARCHIMAGO_001",
			NovaEscarcha = "ARCHIMAGO_006",
			Meteoro = "ARCHIMAGO_009",
		}
		local MAPA_GUERRERO: { [string]: string } = {
			Tajo = "GUERRERO_001",
			GolpeBrutal = "GUERRERO_002",
			Torbellino = "GUERRERO_003",
			GritoGuerra = "GUERRERO_004",
		}
		local function nuevoId(x: any): any
			if typeof(x) == "string" then
				return MAPA[x] or MAPA_GUERRERO[x] or x
			end
			return x
		end
		local function idGuerrero(x: any): any
			if typeof(x) == "string" then
				return MAPA_GUERRERO[x] or x
			end
			return x
		end
		if datos.Clase == "Mago" then
			datos.Clase = "Archimago"
		end
		-- Lista vieja única (antes de BarrasPorClase).
		if typeof(datos.Barras) == "table" then
			for i, v in datos.Barras do
				datos.Barras[i] = nuevoId(v)
			end
		end
		-- Barras por clase: listas de ids.
		local bpc = datos.BarrasPorClase
		if typeof(bpc) == "table" and typeof(bpc.Mago) == "table" then
			local mapeada = {}
			for i, v in bpc.Mago do
				mapeada[i] = nuevoId(v)
			end
			if typeof(bpc.Archimago) ~= "table" then
				bpc.Archimago = mapeada
			else
				bpc._Legado_Mago = mapeada
			end
			bpc.Mago = nil
		end
		-- Barras visuales: { Barras = { [fila] = { [boton] = id } } }.
		local bv = datos.BarrasVisualesPorClase
		if typeof(bv) == "table" and typeof(bv.Mago) == "table" then
			local vieja = bv.Mago
			local filasViejas = if typeof(vieja.Barras) == "table" then vieja.Barras else {}
			local mapeadas = {}
			for fila, botones in filasViejas do
				if typeof(botones) == "table" then
					local f = {}
					for boton, id in botones do
						f[boton] = nuevoId(id)
					end
					mapeadas[fila] = f
				end
			end
			local actual = bv.Archimago
			if typeof(actual) ~= "table" or typeof(actual.Barras) ~= "table" then
				vieja.Barras = mapeadas
				bv.Archimago = vieja
			else
				local presentes: { [any]: boolean } = {}
				for _, botones in actual.Barras do
					if typeof(botones) == "table" then
						for _, id in botones do
							presentes[id] = true
						end
					end
				end
				local sobrantes = {}
				for fila, botones in mapeadas do
					local destino = actual.Barras[fila]
					if typeof(destino) ~= "table" then
						destino = {}
						actual.Barras[fila] = destino
					end
					for boton, id in botones do
						if presentes[id] then
							continue
						end
						if destino[boton] == nil then
							destino[boton] = id
							presentes[id] = true
						else
							table.insert(sobrantes, id)
						end
					end
				end
				if #sobrantes > 0 then
					bv._Legado_Mago = { Sobrantes = sobrantes }
				end
			end
			bv.Mago = nil
		end
		-- Guerrero: sus barras, con los ids nuevos (en el mismo lugar).
		if typeof(bpc) == "table" and typeof(bpc.Guerrero) == "table" then
			for i, v in bpc.Guerrero do
				bpc.Guerrero[i] = idGuerrero(v)
			end
		end
		if typeof(bv) == "table" and typeof(bv.Guerrero) == "table" and typeof(bv.Guerrero.Barras) == "table" then
			for _, botones in bv.Guerrero.Barras do
				if typeof(botones) == "table" then
					for boton, id in botones do
						botones[boton] = idGuerrero(id)
					end
				end
			end
		end
		-- Recargas largas guardadas (vencimiento por id).
		local largos = datos.CooldownsLargos
		if typeof(largos) == "table" then
			local todos: { [string]: string } = table.clone(MAPA)
			for k, v in MAPA_GUERRERO do
				todos[k] = v
			end
			for viejo, nuevo in todos do
				local v = largos[viejo]
				if v ~= nil then
					largos[viejo] = nil
					if typeof(v) == "number" and v == v and v > -math.huge and v < math.huge then
						local previo = largos[nuevo]
						if typeof(previo) == "number" and previo == previo and previo < math.huge then
							largos[nuevo] = math.max(previo, v)
						else
							largos[nuevo] = v
						end
					end
				end
			end
		end
		return datos
	end,
	-- v8 -> v9 (25/12): el Buffer pasa a ser el Profeta, con las mismas reglas
	-- que el Mago -> Archimago: "Buffer" exacto (el Buffer del Summoner y
	-- cualquier otro uso de la palabra no se tocan), barras traducidas sin
	-- pisar ni duplicar (lo que no entra queda en `_Legado_Buffer`), recargas
	-- largas con la que vence más tarde y lo corrupto descartado. Nivel,
	-- experiencia, inventario, equipo, oro y talentos (mismos ids) no cambian.
	[8] = function(datos)
		local MAPA: { [string]: string } = {
			GolpeRunico = "PROFETA_001",
			AuraFuerza = "PROFETA_009",
			AuraProteccion = "PROFETA_010",
			Inspiracion = "PROFETA_011",
		}
		local function nuevoId(x: any): any
			if typeof(x) == "string" then
				return MAPA[x] or x
			end
			return x
		end
		local eraBuffer = datos.Clase == "Buffer"
		if eraBuffer then
			datos.Clase = "Profeta"
		end
		-- Lista vieja única: solo si el perfil era del Buffer (los mismos
		-- nombres no existen en otras clases, pero así no se toca nada ajeno).
		if eraBuffer and typeof(datos.Barras) == "table" then
			for i, v in datos.Barras do
				datos.Barras[i] = nuevoId(v)
			end
		end
		local bpc = datos.BarrasPorClase
		if typeof(bpc) == "table" and typeof(bpc.Buffer) == "table" then
			local mapeada = {}
			for i, v in bpc.Buffer do
				mapeada[i] = nuevoId(v)
			end
			if typeof(bpc.Profeta) ~= "table" then
				bpc.Profeta = mapeada
			else
				bpc._Legado_Buffer = mapeada
			end
			bpc.Buffer = nil
		end
		local bv = datos.BarrasVisualesPorClase
		if typeof(bv) == "table" and typeof(bv.Buffer) == "table" then
			local vieja = bv.Buffer
			local filasViejas = if typeof(vieja.Barras) == "table" then vieja.Barras else {}
			local mapeadas = {}
			for fila, botones in filasViejas do
				if typeof(botones) == "table" then
					local f = {}
					for boton, id in botones do
						f[boton] = nuevoId(id)
					end
					mapeadas[fila] = f
				end
			end
			local actual = bv.Profeta
			if typeof(actual) ~= "table" or typeof(actual.Barras) ~= "table" then
				vieja.Barras = mapeadas
				bv.Profeta = vieja
			else
				local presentes: { [any]: boolean } = {}
				for _, botones in actual.Barras do
					if typeof(botones) == "table" then
						for _, id in botones do
							presentes[id] = true
						end
					end
				end
				local sobrantes = {}
				for fila, botones in mapeadas do
					local destino = actual.Barras[fila]
					if typeof(destino) ~= "table" then
						destino = {}
						actual.Barras[fila] = destino
					end
					for boton, id in botones do
						if presentes[id] then
							continue
						end
						if destino[boton] == nil then
							destino[boton] = id
							presentes[id] = true
						else
							table.insert(sobrantes, id)
						end
					end
				end
				if #sobrantes > 0 then
					bv._Legado_Buffer = { Sobrantes = sobrantes }
				end
			end
			bv.Buffer = nil
		end
		local largos = datos.CooldownsLargos
		if typeof(largos) == "table" then
			for viejo, nuevo in MAPA do
				local v = largos[viejo]
				if v ~= nil then
					largos[viejo] = nil
					if typeof(v) == "number" and v == v and v > -math.huge and v < math.huge then
						local previo = largos[nuevo]
						if typeof(previo) == "number" and previo == previo and previo < math.huge then
							largos[nuevo] = math.max(previo, v)
						else
							largos[nuevo] = v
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
