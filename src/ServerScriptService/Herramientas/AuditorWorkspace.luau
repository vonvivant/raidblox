--!strict
-- Inventario y validación de SOLO LECTURA del Workspace.
--
-- Para qué: saber qué hay colocado en el mundo, qué le falta a cada objeto para
-- que el software lo reconozca, y qué nombre técnico le correspondería. El
-- software identifica los objetos por etiqueta y atributos, nunca por
-- `Instance.Name`, así que un objeto mal nombrado funciona igual: el nombre
-- técnico es para que una persona pueda encontrarlo en el Explorador.
--
-- Cómo se corre, desde la barra de comandos de Studio (no hace falta Play):
--
--   require(game.ServerScriptService.Herramientas.AuditorWorkspace).Correr()
--
-- y variantes: `.Inventario()` (solo el CSV) y `.Validar()` (solo los hallazgos).
-- Las instrucciones completas están en docs/auditoria-workspace.md.
--
-- GARANTÍAS, y son el punto de este módulo:
--
-- * NO crea, renombra, etiqueta, mueve, redimensiona ni elimina nada. Lo único
--   que hace es leer y escribir en la consola. Se puede revisar: no hay una sola
--   asignación a una propiedad de instancia en todo el archivo, ni un
--   Instance.new, ni un :Destroy(), ni un :Clone().
-- * NO exporta código fuente. Cuando encuentra un script adentro de un modelo
--   informa su clase y su nombre, nunca su contenido: saber que hay un script
--   es lo que importa para decidir, leerlo no.
-- * NO exporta nada del jugador ni del perfil. Solo mira el Workspace.
--
-- Qué NO puede hacer, para que quede escrito: esto lee la estructura. No prueba
-- que un rig se anime, que un enemigo camine ni que una habilidad pegue. Eso se
-- prueba con Play, y el resultado lo tiene que informar una persona.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Configs = ReplicatedStorage:WaitForChild("Configs")

local AuditorWorkspace = {}

------------------------------------------------------------------------
-- Contratos: qué pide cada etiqueta
------------------------------------------------------------------------
-- Una fila por etiqueta que algún sistema consume. `tests/estaticas.py` verifica
-- que no falte ninguna, así que esta tabla no puede quedar vieja en silencio.
--
-- Clase: "Model" | "BasePart" | "Cualquiera"
-- Id: el atributo que lleva el identificador lógico, si hay uno
-- Valores: la función que devuelve el conjunto de ids válidos, si se puede saber

type Contrato = {
	Etiqueta: string,
	Categoria: string,
	Clase: string,
	Atributos: { string },
	Id: string?,
	ConFaccion: boolean,
	ExigeRaiz: boolean,
	Valores: (() -> { [string]: true })?,
	Sistema: string,
}

local function claves(tabla: { [string]: any }): { [string]: true }
	local salida: { [string]: true } = {}
	for k in tabla do
		salida[k] = true
	end
	return salida
end

local function cargar(nombre: string): any?
	local modulo = Configs:FindFirstChild(nombre)
	if not modulo or not modulo:IsA("ModuleScript") then
		return nil
	end
	local ok, resultado = pcall(require, modulo)
	return if ok then resultado else nil
end

local function idsDe(config: string, camino: { string }): () -> { [string]: true }
	return function(): { [string]: true }
		local tabla = cargar(config)
		for _, paso in camino do
			if typeof(tabla) ~= "table" then
				return {}
			end
			tabla = tabla[paso]
		end
		if typeof(tabla) ~= "table" then
			return {}
		end
		return claves(tabla)
	end
end

local CONTRATOS: { Contrato } = {
	{
		Etiqueta = "NpcArquetipo",
		Categoria = "NPC",
		Clase = "Model",
		Atributos = { "Arquetipo", "Faccion" },
		Id = "Arquetipo",
		ConFaccion = true,
		ExigeRaiz = true,
		Valores = idsDe("NpcArquetiposConfig", { "Arquetipos" }),
		Sistema = "NpcManager",
	},
	{
		Etiqueta = "NpcServicio",
		Categoria = "NPC",
		Clase = "Model",
		Atributos = {},
		Id = nil,
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = nil,
		Sistema = "NpcManager (minimapa)",
	},
	{
		Etiqueta = "NpcMision",
		Categoria = "NPC",
		Clase = "Model",
		Atributos = {},
		Id = nil,
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = nil,
		Sistema = "MisionManager",
	},
	{
		Etiqueta = "NpcPersonalizador",
		Categoria = "NPC",
		Clase = "Model",
		Atributos = { "Arquetipo" },
		Id = "Arquetipo",
		ConFaccion = false,
		ExigeRaiz = true,
		Valores = nil,
		Sistema = "PersonalizadorManager",
	},
	{
		Etiqueta = "NodoRecoleccion",
		Categoria = "NODE",
		Clase = "BasePart",
		Atributos = { "Nodo" },
		Id = "Nodo",
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = idsDe("ProfesionesConfig", { "Nodos" }),
		Sistema = "RecoleccionManager",
	},
	{
		Etiqueta = "EstacionCrafteo",
		Categoria = "STATION",
		Clase = "BasePart",
		Atributos = { "Estacion" },
		Id = "Estacion",
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = nil,
		Sistema = "CraftingManager",
	},
	{
		Etiqueta = "Portal",
		Categoria = "PORTAL",
		Clase = "BasePart",
		Atributos = { "Destino" },
		Id = "Destino",
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = idsDe("ZoneConfig", { "Zonas" }),
		Sistema = "ZoneManager",
	},
	{
		Etiqueta = "PiedraTeleport",
		Categoria = "STONE",
		Clase = "BasePart",
		Atributos = { "Piedra" },
		Id = "Piedra",
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = idsDe("ExploracionConfig", { "Piedras" }),
		Sistema = "ExploracionManager",
	},
	{
		Etiqueta = "PuntoInteres",
		Categoria = "POI",
		Clase = "BasePart",
		Atributos = {},
		Id = nil,
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = nil,
		Sistema = "ExploracionManager",
	},
	{
		Etiqueta = "MuelleRuta",
		Categoria = "INTERACT",
		Clase = "BasePart",
		Atributos = {},
		Id = nil,
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = nil,
		Sistema = "NavegacionManager",
	},
	{
		Etiqueta = "CasaSubastas",
		Categoria = "INTERACT",
		Clase = "BasePart",
		Atributos = {},
		Id = nil,
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = nil,
		Sistema = "AuctionManager",
	},
	{
		Etiqueta = "BancoVault",
		Categoria = "INTERACT",
		Clase = "BasePart",
		Atributos = {},
		Id = nil,
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = nil,
		Sistema = "VaultManager",
	},
	{
		Etiqueta = "CofreVault",
		Categoria = "CHEST",
		Clase = "BasePart",
		Atributos = {},
		Id = nil,
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = nil,
		Sistema = "VaultManager",
	},
	{
		Etiqueta = "YunqueVault",
		Categoria = "STATION",
		Clase = "BasePart",
		Atributos = {},
		Id = nil,
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = nil,
		Sistema = "VaultManager",
	},
	{
		Etiqueta = "NucleoCastillo",
		Categoria = "CORE",
		Clase = "Model",
		Atributos = {},
		Id = nil,
		ConFaccion = true,
		ExigeRaiz = true,
		Valores = nil,
		Sistema = "AsedioManager",
	},
	{
		Etiqueta = "ZonaPvP",
		Categoria = "AREA",
		Clase = "BasePart",
		Atributos = {},
		Id = nil,
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = nil,
		Sistema = "BandoManager",
	},
	{
		Etiqueta = "PiedraCastillo",
		Categoria = "BUILDING",
		Clase = "BasePart",
		Atributos = {},
		Id = nil,
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = nil,
		Sistema = "AspectoPiedra (Cantero)",
	},
	{
		Etiqueta = "YunquePortatil",
		Categoria = "STATION",
		Clase = "BasePart",
		Atributos = {},
		Id = nil,
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = nil,
		Sistema = "ForjaManager (lo crea el servidor)",
	},
	{
		Etiqueta = "RestosSpoil",
		Categoria = "INTERACT",
		Clase = "BasePart",
		Atributos = {},
		Id = nil,
		ConFaccion = false,
		ExigeRaiz = false,
		Valores = nil,
		Sistema = "ChatarreroManager (lo crea el servidor)",
	},
}

local FACCIONES: { [string]: true } = { Rojo = true, Azul = true, Neutral = true }

------------------------------------------------------------------------
-- Utilidades de lectura
------------------------------------------------------------------------

-- `ArbolRoble` -> `ARBOL_ROBLE`. Es la regla que vuelve verificable la
-- convención: el nombre técnico se deriva del id lógico, no se inventa.
local function aMayusculas(id: string): string
	local partes: { string } = {}
	for palabra in string.gmatch(id, "%u%l*%d*") do
		table.insert(partes, string.upper(palabra))
	end
	if #partes == 0 then
		return string.upper(id)
	end
	return table.concat(partes, "_")
end

local function ruta(inst: Instance): string
	local ok, completa = pcall(function()
		return inst:GetFullName()
	end)
	return if ok then completa else inst.Name
end

local function limpiar(texto: string): string
	-- El CSV usa `;`, así que ningún valor puede traerlo. Y nada de saltos de
	-- línea, que romperían el formato de una fila por objeto.
	local salida = string.gsub(texto, "[;\n\r\t]", " ")
	if #salida > 120 then
		salida = string.sub(salida, 1, 117) .. "..."
	end
	return salida
end

local function etiquetasDe(inst: Instance): { string }
	local ok, lista = pcall(function()
		return CollectionService:GetTags(inst)
	end)
	if not ok or typeof(lista) ~= "table" then
		return {}
	end
	table.sort(lista)
	return lista
end

local function atributosDe(inst: Instance): string
	local ok, mapa = pcall(function()
		return inst:GetAttributes()
	end)
	if not ok or typeof(mapa) ~= "table" then
		return ""
	end
	local pares: { string } = {}
	for clave, valor in mapa do
		table.insert(pares, `{clave}={limpiar(tostring(valor))}`)
	end
	table.sort(pares)
	return table.concat(pares, " ")
end

-- Scripts adentro: se informa clase y nombre, NUNCA el contenido.
local function scriptsDe(inst: Instance): { string }
	local encontrados: { string } = {}
	for _, d in inst:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			table.insert(encontrados, `{d.ClassName}:{d.Name}`)
			if #encontrados >= 10 then
				table.insert(encontrados, "...")
				break
			end
		end
	end
	return encontrados
end

local function raizDe(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	end
	if not inst:IsA("Model") then
		return nil
	end
	local primaria = inst.PrimaryPart
	if primaria then
		return primaria
	end
	local raiz = inst:FindFirstChild("HumanoidRootPart")
	return if raiz and raiz:IsA("BasePart") then raiz else nil
end

------------------------------------------------------------------------
-- Compatibilidad de rig (solo estructura)
------------------------------------------------------------------------
-- Esto NO prueba que el rig funcione: prueba que tenga las piezas que debería.
-- Que se anime, camine y colisione bien se ve con Play, y lo informa una persona.

local function revisarRig(modelo: Model): { string }
	local problemas: { string } = {}
	local humanoid = modelo:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return problemas -- no es un rig; otros contratos ya exigen la raíz
	end
	if not humanoid:FindFirstChildOfClass("Animator") then
		table.insert(problemas, "RIG_SIN_ANIMATOR")
	end
	local motores = 0
	for _, d in modelo:GetDescendants() do
		if d:IsA("Motor6D") then
			motores += 1
			if d.Part0 == nil or d.Part1 == nil then
				table.insert(problemas, `RIG_MOTOR_SUELTO:{d.Name}`)
			end
		end
	end
	if motores == 0 then
		table.insert(problemas, "RIG_SIN_MOTOR6D")
	end
	local raiz = raizDe(modelo)
	if raiz and raiz.Anchored then
		table.insert(problemas, "RIG_ANCLADO")
	end
	if raiz and not raiz.CanCollide then
		table.insert(problemas, "RIG_RAIZ_SIN_COLISION")
	end
	local esperado = if humanoid.RigType == Enum.HumanoidRigType.R15 then "UpperTorso" else "Torso"
	if not modelo:FindFirstChild(esperado) then
		table.insert(problemas, `RIG_TIPO_DUDOSO:declara_{humanoid.RigType.Name}_sin_{esperado}`)
	end
	return problemas
end

------------------------------------------------------------------------
-- Recorrido
------------------------------------------------------------------------

type Entrada = {
	Ruta: string,
	Nombre: string,
	Clase: string,
	Categoria: string,
	Id: string,
	Faccion: string,
	Etiquetas: { string },
	Atributos: string,
	Scripts: { string },
	Visual: string,
	Problemas: { string },
	Propuesto: string,
}

local function dentroDelWorkspace(inst: Instance): boolean
	return inst:IsDescendantOf(Workspace)
end

local function reunir(): ({ Entrada }, { string })
	local porInstancia: { [Instance]: Entrada } = {}
	local orden: { Instance } = {}
	local avisos: { string } = {}
	local contadores: { [string]: number } = {}
	local idsVistos: { [string]: { string } } = {}

	for _, contrato in CONTRATOS do
		local valores = if contrato.Valores then contrato.Valores() else nil
		local ok, etiquetados = pcall(function()
			return CollectionService:GetTagged(contrato.Etiqueta)
		end)
		if not ok or typeof(etiquetados) ~= "table" then
			table.insert(avisos, `no pude leer la etiqueta {contrato.Etiqueta}`)
			continue
		end
		for _, inst in etiquetados do
			if not dentroDelWorkspace(inst) then
				continue -- plantillas y cosas guardadas no son contenido colocado
			end
			local entrada = porInstancia[inst]
			if not entrada then
				local problemas: { string } = {}
				-- Clase
				local claseOk = contrato.Clase == "Cualquiera"
					or (contrato.Clase == "Model" and inst:IsA("Model"))
					or (contrato.Clase == "BasePart" and inst:IsA("BasePart"))
				if not claseOk then
					table.insert(problemas, `CLASE_INCORRECTA:esperaba_{contrato.Clase}`)
				end
				-- Raíz
				if contrato.ExigeRaiz and raizDe(inst) == nil then
					table.insert(problemas, "SIN_RAIZ:ni_PrimaryPart_ni_HumanoidRootPart")
				end
				-- Atributos obligatorios
				for _, clave in contrato.Atributos do
					if inst:GetAttribute(clave) == nil then
						table.insert(problemas, `SIN_ATRIBUTO:{clave}`)
					end
				end
				-- Scripts
				local scripts = scriptsDe(inst)
				if #scripts > 0 then
					table.insert(problemas, "SCRIPT_ADENTRO")
				end
				-- Rig
				if inst:IsA("Model") then
					for _, p in revisarRig(inst) do
						table.insert(problemas, p)
					end
				end
				-- Id lógico y su validez
				local id = ""
				if contrato.Id then
					local valor = inst:GetAttribute(contrato.Id)
					if typeof(valor) == "string" then
						id = valor
						if valores and not valores[valor] then
							table.insert(problemas, `ID_INVALIDO:{limpiar(valor)}_no_esta_en_la_config`)
						end
					end
				end
				-- Facción
				local faccion = ""
				if contrato.ConFaccion then
					local valor = inst:GetAttribute("Faccion")
					if typeof(valor) == "string" then
						faccion = valor
						if not FACCIONES[valor] then
							table.insert(problemas, `FACCION_INVALIDA:{limpiar(valor)}`)
						end
					end
				end
				-- Estado visual
				local visual = inst:GetAttribute("Visual")
				local visualTexto = if typeof(visual) == "string" then visual else "sin_declarar"
				if visualTexto == "Placeholder" or visualTexto == "Provisional" then
					table.insert(problemas, "PLACEHOLDER_PENDIENTE")
				end
				-- Nombre propuesto
				local clave = contrato.Categoria
					.. (if faccion ~= "" then "_" .. string.upper(faccion) else "")
					.. (if id ~= "" then "_" .. aMayusculas(id) else "")
				contadores[clave] = (contadores[clave] or 0) + 1
				local propuesto = `{clave}_{string.format("%03d", contadores[clave])}`
				if inst.Name ~= propuesto then
					table.insert(problemas, "NOMBRE_NO_CONVENCION")
				end
				-- Ids duplicados donde tienen que ser únicos
				if id ~= "" then
					local lista = idsVistos[`{contrato.Etiqueta}:{id}`]
					if lista then
						table.insert(lista, ruta(inst))
					else
						idsVistos[`{contrato.Etiqueta}:{id}`] = { ruta(inst) }
					end
				end

				entrada = {
					Ruta = ruta(inst),
					Nombre = inst.Name,
					Clase = inst.ClassName,
					Categoria = contrato.Categoria,
					Id = id,
					Faccion = faccion,
					Etiquetas = etiquetasDe(inst),
					Atributos = atributosDe(inst),
					Scripts = scripts,
					Visual = visualTexto,
					Problemas = problemas,
					Propuesto = propuesto,
				}
				porInstancia[inst] = entrada
				table.insert(orden, inst)
			end
		end
	end

	-- Ids repetidos: solo se marcan los que aparecen más de una vez.
	for llave, rutas in idsVistos do
		if #rutas > 1 then
			local etiqueta = string.match(llave, "^(.-):") or "?"
			local id = string.match(llave, ":(.*)$") or "?"
			table.insert(avisos, `ID_DUPLICADO {etiqueta} "{id}" en {#rutas} objetos: {table.concat(rutas, " · ")}`)
		end
	end

	local entradas: { Entrada } = {}
	for _, inst in orden do
		table.insert(entradas, porInstancia[inst])
	end
	table.sort(entradas, function(a, b)
		if a.Categoria ~= b.Categoria then
			return a.Categoria < b.Categoria
		end
		return a.Ruta < b.Ruta
	end)
	return entradas, avisos
end

-- Etiquetas puestas en el mundo que ningún contrato conoce: o es una etiqueta
-- tuya para organizarte, o es un dedo en el nombre de una que sí importa.
local function etiquetasDesconocidas(): { string }
	local conocidas: { [string]: true } = {}
	for _, c in CONTRATOS do
		conocidas[c.Etiqueta] = true
	end
	local salida: { string } = {}
	local ok, todas = pcall(function()
		return CollectionService:GetAllTags()
	end)
	if not ok or typeof(todas) ~= "table" then
		return salida
	end
	for _, etiqueta in todas do
		if conocidas[etiqueta] then
			continue
		end
		local cuantos = 0
		for _, inst in CollectionService:GetTagged(etiqueta) do
			if dentroDelWorkspace(inst) then
				cuantos += 1
			end
		end
		if cuantos > 0 then
			table.insert(salida, `{etiqueta} ({cuantos})`)
		end
	end
	table.sort(salida)
	return salida
end

------------------------------------------------------------------------
-- Identificación de versión
------------------------------------------------------------------------
-- Sin esto, un log de F9 no se puede interpretar: no se sabe qué código lo
-- produjo. Una funcionalidad no está probada si la versión que corrió no la
-- contiene.

local function versionDelPlace(): { string }
	local lineas: { string } = {}
	local sello = ReplicatedStorage:FindFirstChild("Version")
	local datos: any = nil
	if sello and sello:IsA("ModuleScript") then
		local ok, resultado = pcall(require, sello)
		if ok then
			datos = resultado
		end
	end
	if typeof(datos) == "table" then
		table.insert(lineas, `rama:        {tostring(datos.Rama)}`)
		table.insert(lineas, `commit:      {tostring(datos.Commit)}`)
		table.insert(lineas, `etiqueta:    {tostring(datos.Etiqueta)}`)
		table.insert(lineas, `sellado:     {tostring(datos.Fecha)}`)
		if tostring(datos.Commit) == "sin-sellar" then
			table.insert(lineas, "ORIGEN:      sincronización en vivo de Rojo (no es una versión publicada)")
		end
	else
		table.insert(lineas, "sello:       NO HAY ReplicatedStorage.Version — no sé qué código es éste")
	end
	table.insert(lineas, `PlaceId:     {game.PlaceId}`)
	table.insert(lineas, `JobId:       {if game.JobId == "" then "(Studio)" else game.JobId}`)
	table.insert(lineas, `en Studio:   {RunService:IsStudio()}`)
	table.insert(lineas, `corriendo:   {RunService:IsRunning()}`)

	local gameConfig = cargar("GameConfig")
	if typeof(gameConfig) == "table" then
		table.insert(lineas, `ModoPruebas: {tostring(gameConfig.ModoPruebas)}`)
		local datosCfg = gameConfig.Datos
		if typeof(datosCfg) == "table" then
			table.insert(lineas, `esquema:     v{tostring(datosCfg.VersionEsquema)}`)
		end
	end
	local carpetaModelos = ServerStorage:FindFirstChild("ModelosRaidBlox")
	table.insert(lineas, `ServerStorage.ModelosRaidBlox: {if carpetaModelos then "existe" else "no existe todavía"}`)
	return lineas
end

------------------------------------------------------------------------
-- Informes
------------------------------------------------------------------------

local COLUMNAS =
	"Ruta;Nombre;Clase;Categoria;IdLogico;Faccion;Etiquetas;Atributos;Scripts;Visual;Problemas;NombrePropuesto"

local function filaCsv(e: Entrada): string
	return table.concat({
		e.Ruta,
		e.Nombre,
		e.Clase,
		e.Categoria,
		e.Id,
		e.Faccion,
		table.concat(e.Etiquetas, " "),
		e.Atributos,
		table.concat(e.Scripts, " "),
		e.Visual,
		table.concat(e.Problemas, " "),
		e.Propuesto,
	}, ";")
end

-- Imprime el CSV listo para copiar. Va entre marcas para que el importador
-- sepa dónde empieza y dónde termina, y para que se note si la consola lo cortó.
function AuditorWorkspace.Inventario(): ()
	local entradas = reunir()
	print("===RAIDBLOX-INVENTARIO-INICIO===")
	print(COLUMNAS)
	for _, e in entradas do
		print(filaCsv(e))
	end
	print(`===RAIDBLOX-INVENTARIO-FIN:{#entradas}===`)
end

function AuditorWorkspace.Validar(): ()
	local entradas, avisos = reunir()
	local conProblemas = 0
	local porCodigo: { [string]: number } = {}
	print("--- Hallazgos ---")
	for _, e in entradas do
		if #e.Problemas == 0 then
			continue
		end
		conProblemas += 1
		print(`  {e.Ruta}`)
		for _, p in e.Problemas do
			local codigo = string.match(p, "^([A-Z_]+)") or p
			porCodigo[codigo] = (porCodigo[codigo] or 0) + 1
			print(`      {p}`)
		end
	end
	if conProblemas == 0 then
		print("  (ninguno)")
	end
	for _, aviso in avisos do
		print(`  {aviso}`)
	end
	local desconocidas = etiquetasDesconocidas()
	if #desconocidas > 0 then
		print("--- Etiquetas que ningún sistema conoce ---")
		print(`  {table.concat(desconocidas, ", ")}`)
		print("  (puede ser tu organización, o un dedo en el nombre de una que sí importa)")
	end
	print("--- Resumen ---")
	print(`  objetos con contrato: {#entradas}`)
	print(`  objetos con algo que corregir: {conProblemas}`)
	local codigos: { string } = {}
	for codigo in porCodigo do
		table.insert(codigos, codigo)
	end
	table.sort(codigos)
	for _, codigo in codigos do
		print(`  {codigo}: {porCodigo[codigo]}`)
	end
end

function AuditorWorkspace.Correr(): ()
	print("========================================")
	print(" RaidBlox — auditoría del Workspace")
	print(" SOLO LECTURA: no modifica nada")
	print("========================================")
	print("--- Versión que está corriendo ---")
	for _, linea in versionDelPlace() do
		print(`  {linea}`)
	end
	AuditorWorkspace.Validar()
	print("")
	print("Copiá desde la línea de INICIO hasta la de FIN y pegalo en un archivo.")
	print("Después: python3 tools/importar-inventario.py <archivo>")
	print("")
	AuditorWorkspace.Inventario()
end

return AuditorWorkspace
