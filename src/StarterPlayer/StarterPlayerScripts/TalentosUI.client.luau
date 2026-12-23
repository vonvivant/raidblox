--!strict
-- TalentosUI: el árbol de talentos. Lo abre el Entrenador de Clase (NPC-028) y
-- también el Borrador de Recuerdos (NPC-004), que es el que cobra el reseteo.
--
-- Los talentos se agrupan por **habilidad**, porque es lo que modifican: la
-- columna de una habilidad muestra todo lo que se le puede afinar. Nada se
-- decide acá: cada botón pide y el servidor contesta con el estado nuevo, que
-- es el que se dibuja.
--
-- Lo que se muestra de cada talento sale de `TalentosConfig.TextoTalento`, el
-- mismo lugar del que sale el efecto, así no puede decir una cosa y hacer otra.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CFG = require(ReplicatedStorage.Configs.TalentosConfig)
local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local UIKit = require(ReplicatedStorage.Modules.UIKit)

local jugador = Players.LocalPlayer
local gui = UIKit.Gui("TalentosUI", 46)
local ventana, contenido =
	UIKit.Ventana(gui, "Talentos", UDim2.fromScale(0.6, 0.72), { Id = "Talentos", MinW = 380, MinH = 300 })
ventana.Visible = false

local cabecera = UIKit.Texto(contenido, "", UDim2.new(1, 0, 0, 44))
cabecera.TextXAlignment = Enum.TextXAlignment.Left
cabecera.TextYAlignment = Enum.TextYAlignment.Top
cabecera.TextWrapped = true

local lista = UIKit.Lista(contenido, UDim2.new(1, 0, 1, -92), UDim2.fromOffset(0, 48))

local pie = Instance.new("Frame")
pie.BackgroundTransparency = 1
pie.Position = UDim2.new(0, 0, 1, -40)
pie.Size = UDim2.new(1, 0, 0, 36)
pie.Parent = contenido
local filaPie = Instance.new("UIListLayout")
filaPie.FillDirection = Enum.FillDirection.Horizontal
filaPie.Padding = UDim.new(0, 6)
filaPie.Parent = pie

local botonOlvidar = UIKit.Boton(pie, "Olvidar mis talentos", UDim2.new(0.42, 0, 1, 0), nil, UIKit.Colores.BotonPeligro)
local botonCerrar = UIKit.Boton(pie, "Cerrar", UDim2.new(0.2, 0, 1, 0))

local estado: { [string]: any }? = nil
local npcAbierto: string? = nil -- id del NPC que abrió la ventana (hace falta para olvidar)
local pidiendo = false

local dibujar: () -> ()

local function pedir(nombre: string, ...): nil
	if pidiendo then
		return nil
	end
	pidiendo = true
	local argumentos = table.pack(...)
	task.spawn(function()
		local respuesta = NetworkBridge.Client.Invoke(nombre, table.unpack(argumentos, 1, argumentos.n))
		pidiendo = false
		if respuesta and respuesta.Success and typeof(respuesta.Data) == "table" then
			estado = respuesta.Data :: any
			dibujar()
		end
	end)
	return nil
end

-- Nombre lindo de una habilidad de la clase (los talentos del Chatarrero valen
-- para todas, y ahí no hay una sola habilidad que nombrar).
local function nombreHabilidad(clase: string, id: string): string
	if id == "*" then
		return "Todas tus habilidades"
	end
	local definicion = ClassConfig.Clases[clase]
	local habilidades: { ClassConfig.Habilidad } = if definicion then definicion.Habilidades else {}
	for _, hab in habilidades do
		if hab.Id == id then
			return hab.Nombre
		end
	end
	return id
end

dibujar = function()
	UIKit.Limpiar(lista)
	local e = estado
	if not e then
		cabecera.Text = "Cargando…"
		return
	end
	local clase = tostring(e.Clase)
	local arbol: { CFG.Talento } = CFG.Arbol[clase] or {}
	local puestos: { [string]: number } = if typeof(e.Puestos) == "table" then e.Puestos else {}
	local disponibles = math.floor(tonumber(e.Disponibles) or 0)
	local gastados = math.floor(tonumber(e.Gastados) or 0)

	if #arbol == 0 then
		cabecera.Text = "Tu clase todavía no tiene árbol de talentos."
	elseif tonumber(e.Totales) == 0 then
		cabecera.Text = `Los talentos se abren en el nivel {CFG.NivelInicial}. Vas por el {tostring(e.Nivel)}.`
	else
		cabecera.Text = `Puntos sin gastar: {disponibles}  ·  gastados: {gastados}`
			.. `\nUn punto por nivel desde el {CFG.NivelInicial}. Subir no se deshace de a uno: o seguís, o olvidás todo.`
	end
	botonOlvidar.Text = `Olvidar mis talentos ({CFG.TextoReset(math.floor(tonumber(e.Resets) or 0))})`

	-- Agrupados por habilidad y, dentro, por profundidad.
	local porHabilidad: { [string]: { CFG.Talento } } = {}
	local orden: { string } = {}
	for _, talento in arbol do
		local grupo = porHabilidad[talento.Habilidad]
		if not grupo then
			grupo = {}
			porHabilidad[talento.Habilidad] = grupo
			table.insert(orden, talento.Habilidad)
		end
		table.insert(grupo, talento)
	end

	local fila = 0
	for _, habilidad in orden do
		fila += 1
		local encabezado = UIKit.Texto(lista, nombreHabilidad(clase, habilidad), UDim2.new(1, -8, 0, 24))
		encabezado.LayoutOrder = fila
		encabezado.TextXAlignment = Enum.TextXAlignment.Left
		encabezado.TextColor3 = UIKit.Colores.Oro

		local grupo = porHabilidad[habilidad]
		table.sort(grupo, function(a: CFG.Talento, b: CFG.Talento)
			if a.Nivel ~= b.Nivel then
				return a.Nivel < b.Nivel
			end
			return a.Id < b.Id
		end)
		for _, talento in grupo do
			fila += 1
			local rangos = math.floor(tonumber(puestos[talento.Id]) or 0)
			local costo = CFG.CostoRango(talento)
			local requisito = CFG.RequisitoPorNivel[talento.Nivel] or 0
			local abierto = gastados >= requisito
			local lleno = rangos >= CFG.MaximoPorTalento
			local alcanza = disponibles >= costo
			local f = Instance.new("Frame")
			f.Size = UDim2.new(1, -8, 0, 34)
			f.BackgroundColor3 = UIKit.Colores.Fondo
			f.LayoutOrder = fila
			UIKit.Esquinas(f, 6)

			local texto = `{talento.Nombre}  {rangos}/{CFG.MaximoPorTalento}  ·  {CFG.TextoTalento(
				talento,
				math.max(rangos, 1)
			)}`
			local t = UIKit.Texto(f, texto, UDim2.new(0.72, 0, 1, -8), UDim2.fromOffset(8, 4))
			t.TextXAlignment = Enum.TextXAlignment.Left
			t.TextColor3 = if rangos > 0 then UIKit.Colores.Texto else UIKit.Colores.TextoSuave

			-- Lo bloqueado se muestra igual, diciendo qué falta: así se ve para
			-- dónde se puede crecer antes de gastar el primer punto.
			local etiqueta = if lleno
				then "Máximo"
				elseif not abierto then `Faltan {requisito}`
				elseif not alcanza then `Cuesta {costo}`
				else `Subir ({costo})`
			local puede = abierto and not lleno and alcanza
			local b = UIKit.Boton(
				f,
				etiqueta,
				UDim2.new(0.25, 0, 1, -10),
				UDim2.new(0.74, 0, 0, 5),
				if puede then UIKit.Colores.BotonPrimario else UIKit.Colores.Panel
			)
			b.AutoButtonColor = puede
			b.Activated:Connect(function()
				if puede then
					pedir("TalentosSubir", talento.Id)
				end
			end)
			f.Parent = lista
		end
	end
end

botonOlvidar.Activated:Connect(function()
	-- Olvidar solo vale junto al Borrador de Recuerdos: es su oficio. Si la
	-- ventana la abrió el Entrenador, el servidor va a rechazarlo y avisa.
	pedir("TalentosResetear", npcAbierto)
end)

botonCerrar.Activated:Connect(function()
	ventana.Visible = false
end)

NetworkBridge.Client.OnEvent("TalentosPanel", function(abrir: any, npcId: any)
	if abrir ~= true then
		ventana.Visible = false
		return
	end
	npcAbierto = if typeof(npcId) == "string" then npcId else nil
	estado = nil
	dibujar()
	ventana.Visible = true
	pedir("TalentosEstado")
end)

-- Al subir de nivel aparecen puntos nuevos: si la ventana está abierta, se
-- refresca sola.
task.spawn(function()
	while true do
		task.wait(8)
		if ventana.Visible and jugador.Parent == Players and not pidiendo then
			pedir("TalentosEstado")
		end
	end
end)
