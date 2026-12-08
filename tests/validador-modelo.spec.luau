--!nocheck
-- Pruebas de ValidadorModelo con instancias falsas.
--
-- Por qué instancias falsas y no Roblox: este arnés corre con el intérprete
-- `luau` suelto, sin motor. Las falsas imitan lo que el validador realmente usa
-- de la API —IsA con su jerarquía, GetDescendants, FindFirstChild,
-- FindFirstChildOfClass, GetAttribute, Archivable, Clone— y nada más.
--
-- Lo que estas pruebas SÍ demuestran: que la lógica de decisión del validador
-- es la que dice ser (qué aprueba, qué rechaza y con qué código).
-- Lo que NO demuestran: que un rig funcione en Roblox. Eso se prueba con Play
-- y lo informa una persona; los criterios están en docs/auditoria-workspace.md.

local V = cargar("ReplicatedStorage/Modules/ValidadorModelo")

------------------------------------------------------------------------
-- Instancias falsas
------------------------------------------------------------------------

-- Jerarquía de clases, solo la parte que el validador consulta. `Bone` hereda
-- de `Attachment` y NO de Motor6D, que es justamente el punto del rig skinneado.
local PADRES = {
	Script = "LuaSourceContainer",
	LocalScript = "LuaSourceContainer",
	ModuleScript = "LuaSourceContainer",
	Part = "BasePart",
	MeshPart = "BasePart",
	Motor6D = "JointInstance",
	Bone = "Attachment",
}

local Falsa = {}
Falsa.__index = Falsa

local function instancia(clase, nombre, campos)
	local self = setmetatable({
		ClassName = clase,
		Name = nombre or clase,
		Archivable = true,
		Hijos = {},
	}, Falsa)
	for clave, valor in campos or {} do
		self[clave] = valor
	end
	return self
end

function Falsa.IsA(self, clase)
	local actual = self.ClassName
	while actual do
		if actual == clase then
			return true
		end
		actual = PADRES[actual]
	end
	return clase == "Instance"
end

function Falsa.Agregar(self, hijo)
	table.insert(self.Hijos, hijo)
	return hijo
end

function Falsa.GetDescendants(self)
	local salida = {}
	for _, hijo in self.Hijos do
		table.insert(salida, hijo)
		for _, nieto in hijo:GetDescendants() do
			table.insert(salida, nieto)
		end
	end
	return salida
end

function Falsa.FindFirstChild(self, nombre)
	for _, hijo in self.Hijos do
		if hijo.Name == nombre then
			return hijo
		end
	end
	return nil
end

function Falsa.FindFirstChildOfClass(self, clase)
	for _, hijo in self.Hijos do
		if hijo.ClassName == clase then
			return hijo
		end
	end
	return nil
end

function Falsa.GetAttribute(self, nombre)
	return (self.Atributos or {})[nombre]
end

function Falsa.Destroy(self)
	self.Destruida = true
end

-- Clone con la semántica real: nil si la instancia misma no es archivable, y
-- omitiendo en silencio los descendientes que no lo sean. `OmitirAlClonar`
-- existe para probar la red de atrás (la comparación de cuentas) sin pasar por
-- Archivable, o sea para simular que el motor omitió algo que no vimos venir.
function Falsa.Clone(self)
	if self.ClonNulo or self.Archivable == false then
		return nil
	end
	local copia = instancia(self.ClassName, self.Name, { Atributos = self.Atributos })
	for _, hijo in self.Hijos do
		if hijo.Archivable ~= false and not hijo.OmitirAlClonar then
			copia:Agregar(hijo:Clone())
		end
	end
	return copia
end

------------------------------------------------------------------------
-- Constructores de casos
------------------------------------------------------------------------

local R15 = Enum.HumanoidRigType.R15
local R6 = Enum.HumanoidRigType.R6

-- Un rig clásico R15: Humanoid con Animator, raíz, torso y un Motor6D sano.
local function rigR15(campos)
	local m = instancia("Model", "Lobo", campos)
	local raiz = m:Agregar(instancia("Part", "HumanoidRootPart"))
	local torso = m:Agregar(instancia("Part", "UpperTorso"))
	m:Agregar(instancia("Part", "LowerTorso"))
	local hum = m:Agregar(instancia("Humanoid", "Humanoid", { RigType = R15, WalkSpeed = 12 }))
	hum:Agregar(instancia("Animator", "Animator"))
	m:Agregar(instancia("Motor6D", "Cintura", { Part0 = raiz, Part1 = torso }))
	m.Atributos = { Visual = "Placeholder" }
	return m
end

-- Un rig skinneado: un solo MeshPart con Bones, sin Motor6D y sin partes con
-- los nombres clásicos. Es válido en Roblox y no se puede rechazar.
local function rigSkinneado()
	local m = instancia("Model", "Serpiente")
	local mesh = m:Agregar(instancia("MeshPart", "Cuerpo"))
	m.PrimaryPart = mesh
	local hum = m:Agregar(instancia("Humanoid", "Humanoid", { RigType = R15, WalkSpeed = 10 }))
	hum:Agregar(instancia("Animator", "Animator"))
	local raizHueso = mesh:Agregar(instancia("Bone", "Root"))
	raizHueso:Agregar(instancia("Bone", "Spine01"))
	m.Atributos = { Visual = "Definitivo" }
	return m
end

local function rigR6()
	local m = instancia("Model", "Goblin")
	local raiz = m:Agregar(instancia("Part", "HumanoidRootPart"))
	local torso = m:Agregar(instancia("Part", "Torso"))
	local hum = m:Agregar(instancia("Humanoid", "Humanoid", { RigType = R6, WalkSpeed = 14 }))
	hum:Agregar(instancia("Animator", "Animator"))
	m:Agregar(instancia("Motor6D", "Cuello", { Part0 = raiz, Part1 = torso }))
	m.Atributos = { Visual = "Placeholder" }
	return m
end

-- Un objeto: un cofre. Ni Humanoid, ni Animator, ni articulaciones.
local function objeto()
	local m = instancia("Model", "CofreComun")
	local tapa = m:Agregar(instancia("Part", "Tapa"))
	m.PrimaryPart = tapa
	m.Atributos = { Visual = "Placeholder" }
	return m
end

local function tiene(lista, prefijo)
	for _, entrada in lista do
		if string.find(entrada, prefijo, 1, true) == 1 then
			return true
		end
	end
	return false
end

------------------------------------------------------------------------
-- Modelos válidos
------------------------------------------------------------------------

prueba("validador: un rig R15 clásico aprueba como MOB", function()
	local r = V.Revisar(rigR15(), "MOB")
	exigir(r.Aprobado, "tendría que aprobar: " .. table.concat(r.Problemas, " "))
	exigir(r.Categoria == "MOB", "la categoría es la que se pasó")
	exigir(not r.CopiaCompleta, "Revisar no clona, así que no puede afirmar que la copia esté completa")
end)

prueba("validador: un rig R6 clásico aprueba", function()
	local r = V.Revisar(rigR6(), "NPC")
	exigir(r.Aprobado, "tendría que aprobar: " .. table.concat(r.Problemas, " "))
end)

prueba("validador: un rig skinneado con Bones y sin Motor6D aprueba", function()
	-- El caso que no se puede rechazar: Bone hereda de Attachment, no de
	-- Motor6D, y un mesh con jerarquía de Bones anima igual que un R15.
	local r = V.Revisar(rigSkinneado(), "BOSS")
	exigir(r.Aprobado, "un rig skinneado es válido: " .. table.concat(r.Problemas, " "))
end)

prueba("validador: al rig skinneado le avisa del torso pero no lo rechaza", function()
	local r = V.Revisar(rigSkinneado(), "BOSS")
	exigir(tiene(r.Avisos, "RIG_SIN_TORSO_CLASICO"), "tendría que avisar que no tiene las partes clásicas")
	exigir(not tiene(r.Problemas, "RIG_SIN_TORSO"), "y NO tendría que rechazarlo por eso")
end)

------------------------------------------------------------------------
-- Categorías
------------------------------------------------------------------------

prueba("validador: un OBJETO no necesita Humanoid ni articulaciones", function()
	local r = V.Revisar(objeto(), "OBJETO")
	exigir(r.Aprobado, "un cofre no tiene que traer rig: " .. table.concat(r.Problemas, " "))
end)

prueba("validador: el mismo objeto como MOB se rechaza por no tener Humanoid", function()
	local r = V.Revisar(objeto(), "MOB")
	exigir(not r.Aprobado, "sin Humanoid no hay vida ni movimiento")
	exigir(tiene(r.Problemas, "SIN_HUMANOID"), "y el motivo tiene que decirlo")
end)

prueba("validador: sin categoría la deduce y lo avisa", function()
	local conRig = V.Revisar(rigR15())
	exigir(conRig.Categoria == "MOB", "con Humanoid se deduce personaje")
	exigir(tiene(conRig.Avisos, "CATEGORIA_DEDUCIDA"), "y avisa que la dedujo")
	local sinRig = V.Revisar(objeto())
	exigir(sinRig.Categoria == "OBJETO", "sin Humanoid se deduce objeto")
	exigir(sinRig.Aprobado, "y no se le exige rig")
end)

prueba("validador: un objeto con Humanoid informa el rig sin exigirlo", function()
	local m = objeto()
	m:Agregar(instancia("Humanoid", "Humanoid", { RigType = R6, WalkSpeed = 0 }))
	local r = V.Revisar(m, "OBJETO")
	exigir(r.Aprobado, "es raro pero no es un problema: " .. table.concat(r.Problemas, " "))
	exigir(tiene(r.Avisos, "rig_informativo:"), "lo del rig va como aviso")
end)

------------------------------------------------------------------------
-- Seguridad
------------------------------------------------------------------------

prueba("validador: rechaza un modelo con cualquier clase de script adentro", function()
	for _, clase in { "Script", "LocalScript", "ModuleScript" } do
		local m = rigR15()
		m:Agregar(instancia(clase, "Comportamiento"))
		local r = V.Revisar(m, "MOB")
		exigir(not r.Aprobado, clase .. " adentro tiene que rechazar")
		exigir(tiene(r.Problemas, "SCRIPT_ADENTRO"), "y decir que era un script")
	end
end)

prueba("validador: encuentra un script escondido en un nieto", function()
	local m = rigR15()
	local caja = m:Agregar(instancia("Folder", "Efectos"))
	caja:Agregar(instancia("Script", "Escondido"))
	local r = V.Revisar(m, "MOB")
	exigir(not r.Aprobado, "la búsqueda es por descendientes, no por hijos")
end)

prueba("validador: rechaza canales de comunicación propios", function()
	for _, clase in { "RemoteEvent", "RemoteFunction", "BindableEvent", "BindableFunction" } do
		local m = rigR15()
		m:Agregar(instancia(clase, "Canal"))
		local r = V.Revisar(m, "MOB")
		exigir(not r.Aprobado, clase .. " adentro tiene que rechazar")
		exigir(tiene(r.Problemas, "CANAL_ADENTRO"), "y decir que era un canal")
	end
end)

prueba("validador: informa el nombre del script y no su contenido", function()
	local m = rigR15()
	local s = m:Agregar(instancia("Script", "Comportamiento"))
	s.Source = "print('esto no tiene que salir en ningún informe')"
	local r = V.Revisar(m, "MOB")
	local texto = table.concat(r.Problemas, " ") .. table.concat(r.Avisos, " ")
	exigir(string.find(texto, "Comportamiento", 1, true) ~= nil, "informa el nombre")
	exigir(string.find(texto, "esto no tiene que salir", 1, true) == nil, "y nunca el contenido")
end)

------------------------------------------------------------------------
-- Clonabilidad
------------------------------------------------------------------------

prueba("validador: un modelo no archivable se rechaza antes de intentar clonar", function()
	local m = rigR15({ Archivable = false })
	local r = V.Revisar(m, "MOB")
	exigir(not r.Aprobado, "Clone devolvería nil")
	exigir(tiene(r.Problemas, "NO_ARCHIVABLE"), "y el motivo lo dice")
	local copia = V.ClonarSiAprueba(m, "MOB")
	exigir(copia == nil, "y no se entrega ninguna copia")
end)

prueba("validador: un descendiente no archivable se rechaza porque la copia saldría incompleta", function()
	-- Este es el caso silencioso: Clone funciona, devuelve un modelo que parece
	-- bien, y le falta una parte. Se tiene que ver ANTES de clonar.
	local m = rigR15()
	m:Agregar(instancia("Part", "Cola", { Archivable = false }))
	local r = V.Revisar(m, "MOB")
	exigir(not r.Aprobado, "una copia a la que le faltan partes es peor que ninguna")
	exigir(tiene(r.Problemas, "DESCENDIENTE_NO_ARCHIVABLE"), "y nombra la parte")
	exigir(string.find(table.concat(r.Problemas, " "), "Cola", 1, true) ~= nil, "la nombra de verdad")
end)

prueba("validador: ClonarSiAprueba entrega la copia de un modelo válido, sin parentarla", function()
	local m = rigR15()
	local copia, r = V.ClonarSiAprueba(m, "MOB")
	exigir(copia ~= nil, "tendría que entregar la copia: " .. table.concat(r.Problemas, " "))
	exigir(r.CopiaCompleta, "y afirmar que está completa")
	exigir(copia ~= m, "es una copia, no el original")
	exigir(copia.Parent == nil, "no la parentea: eso lo decide quien llama")
	exigir(#copia:GetDescendants() == #m:GetDescendants(), "con todos los descendientes")
end)

prueba("validador: si Clone devuelve nil no informa aprobación", function()
	local m = rigR15()
	m.ClonNulo = true -- el origen aprueba pero el motor no entrega nada
	local copia, r = V.ClonarSiAprueba(m, "MOB")
	exigir(copia == nil, "no hay copia")
	exigir(not r.Aprobado, "y el resultado no puede quedar aprobado")
	exigir(tiene(r.Problemas, "CLON_NULO"), "con el motivo")
	exigir(not r.CopiaCompleta, "ni afirmar que la copia está completa")
end)

prueba("validador: si la copia sale incompleta se descarta y no se informa aprobación", function()
	-- La red de atrás: el origen aprueba (nada marcado como no archivable) pero
	-- el clon omite una parte igual. Prueba que la comparación de cuentas
	-- funciona sin depender del chequeo de Archivable.
	local m = rigR15()
	m:Agregar(instancia("Part", "Cola", { OmitirAlClonar = true }))
	local antes = V.Revisar(m, "MOB")
	exigir(antes.Aprobado, "el origen aprueba: nada lo delata antes de clonar")

	local copia, r = V.ClonarSiAprueba(m, "MOB")
	exigir(copia == nil, "no se entrega una copia incompleta")
	exigir(not r.Aprobado, "y el resultado no queda aprobado")
	exigir(not r.CopiaCompleta, "ni se afirma que esté completa")
	exigir(tiene(r.Problemas, "COPIA_INCOMPLETA"), "con el motivo y las dos cuentas")
end)

------------------------------------------------------------------------
-- Rigs roídos
------------------------------------------------------------------------

prueba("validador: rechaza un rig sin Animator", function()
	local m = rigR15()
	local hum = m:FindFirstChildOfClass("Humanoid")
	hum.Hijos = {} -- le saco el Animator
	local r = V.Revisar(m, "MOB")
	exigir(not r.Aprobado, "sin Animator no se reproduce ninguna animación")
	exigir(tiene(r.Problemas, "RIG_SIN_ANIMATOR"), "y el motivo lo dice")
end)

prueba("validador: rechaza un rig sin ninguna articulación", function()
	local m = instancia("Model", "Bloque")
	local raiz = m:Agregar(instancia("Part", "HumanoidRootPart"))
	m.PrimaryPart = raiz
	local hum = m:Agregar(instancia("Humanoid", "Humanoid", { RigType = R15, WalkSpeed = 10 }))
	hum:Agregar(instancia("Animator", "Animator"))
	local r = V.Revisar(m, "MOB")
	exigir(not r.Aprobado, "sin Motor6D ni Bone se desliza en vez de animarse")
	exigir(tiene(r.Problemas, "RIG_SIN_ARTICULACION"), "y el motivo lo dice")
end)

prueba("validador: rechaza un Motor6D con una punta suelta", function()
	local m = rigR15()
	m:Agregar(instancia("Motor6D", "Roto", { Part0 = nil, Part1 = nil }))
	local r = V.Revisar(m, "MOB")
	exigir(not r.Aprobado, "un Motor6D sin Part0 o Part1 no articula nada")
	exigir(tiene(r.Problemas, "RIG_MOTOR_SUELTO"), "y nombra el motor")
end)

prueba("validador: rechaza cualquier parte anclada, no solo la raíz", function()
	local m = rigR15()
	local pata = m:Agregar(instancia("Part", "PataIzquierda", { Anchored = true }))
	exigir(pata ~= nil, "la pata existe")
	local r = V.Revisar(m, "MOB")
	exigir(not r.Aprobado, "con una sola parte anclada el modelo no camina")
	exigir(
		string.find(table.concat(r.Problemas, " "), "PataIzquierda", 1, true) ~= nil,
		"y nombra la parte, que es lo que hay que destildar"
	)
end)

prueba("validador: no dice nada de colisiones", function()
	-- El motor reescribe CanCollide en tiempo de ejecución, así que leerlo antes
	-- no predice nada. Que esta prueba exista evita que alguien lo reponga.
	local m = rigR15()
	m:FindFirstChild("HumanoidRootPart").CanCollide = false
	local r = V.Revisar(m, "MOB")
	exigir(r.Aprobado, "una raíz sin colisión es lo normal en un rig")
	local texto = table.concat(r.Problemas, " ") .. " " .. table.concat(r.Avisos, " ")
	exigir(string.find(texto, "COLISION") == nil, "y no se menciona ninguna colisión")
end)

------------------------------------------------------------------------
-- Estructura
------------------------------------------------------------------------

prueba("validador: rechaza lo que no es un Model", function()
	local r = V.Revisar(instancia("Part", "Suelta"), "OBJETO")
	exigir(not r.Aprobado, "el software clona Models")
	exigir(tiene(r.Problemas, "NO_ES_MODEL"), "y dice qué era")
end)

prueba("validador: rechaza un Model sin raíz", function()
	local m = instancia("Model", "SinRaiz")
	m:Agregar(instancia("Part", "Pedazo")) -- ni PrimaryPart ni HumanoidRootPart
	local r = V.Revisar(m, "OBJETO")
	exigir(not r.Aprobado, "sin raíz no hay posición")
	exigir(tiene(r.Problemas, "SIN_RAIZ"), "y el motivo lo dice")
end)

prueba("validador: avisa cuando el modelo no declara su estado visual", function()
	local m = objeto()
	m.Atributos = {}
	local r = V.Revisar(m, "OBJETO")
	exigir(r.Aprobado, "no declararlo no impide usarlo")
	exigir(tiene(r.Avisos, "SIN_ATRIBUTO_VISUAL"), "pero se avisa")
end)
