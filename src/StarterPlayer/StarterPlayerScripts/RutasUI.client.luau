--!strict
-- RutasUI: los horarios del Navegante (NPC-022).
--
-- Muestra las rutas que salen de esta zona, cuánto falta para cada salida y el
-- precio, y deja subir o bajarse. Nada se decide acá: el botón pide y el
-- servidor contesta. El reloj de la cuenta regresiva se dibuja en el cliente a
-- partir de la hora de salida que mandó el servidor, así que no hace falta
-- preguntar cada segundo.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local UIKit = require(ReplicatedStorage.Modules.UIKit)

local jugador = Players.LocalPlayer
local gui = UIKit.Gui("RutasUI", 48)
local ventana, contenido = UIKit.Ventana(gui, "Rutas", UDim2.fromScale(0.52, 0.6))
ventana.Visible = false

local cabecera = UIKit.Texto(contenido, "", UDim2.new(1, 0, 0, 40))
cabecera.TextXAlignment = Enum.TextXAlignment.Left
cabecera.TextYAlignment = Enum.TextYAlignment.Top
cabecera.TextWrapped = true

local lista = UIKit.Lista(contenido, UDim2.new(1, 0, 1, -88), UDim2.fromOffset(0, 44))
local botonCerrar = UIKit.Boton(contenido, "Cerrar", UDim2.new(0.22, 0, 0, 34), UDim2.new(0, 0, 1, -38))

local estado: { [string]: any }? = nil
local pidiendo = false
-- Las cuentas regresivas que hay que ir actualizando: etiqueta -> cuándo sale.
local relojes: { [TextLabel]: number } = {}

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
		if nombre ~= "RutasEstado" then
			-- Subir o bajar cambia todo: se vuelve a pedir el estado completo.
			pedir("RutasEstado")
			return
		end
		if respuesta and respuesta.Success and typeof(respuesta.Data) == "table" then
			estado = respuesta.Data :: any
			dibujar()
		end
	end)
	return nil
end

local function textoFalta(sale: number): string
	local falta = math.max(0, sale - os.time())
	if falta >= 120 then
		return `sale en {math.floor(falta / 60)} min`
	end
	return `sale en {falta} s`
end

dibujar = function()
	UIKit.Limpiar(lista)
	table.clear(relojes)
	local e = estado
	if not e then
		cabecera.Text = "Cargando…"
		return
	end
	local rutas: { any } = if typeof(e.Rutas) == "table" then e.Rutas else {}
	cabecera.Text = "El pasaje sale menos que el portal, pero el vehículo tiene horario:"
		.. ` se sube en el último {tostring(e.Ventana)} s antes de la salida, estando en el muelle.`
	if #rutas == 0 then
		UIKit.Texto(lista, "De esta zona no sale ninguna ruta.", UDim2.new(1, -8, 0, 28))
		return
	end

	for i, ruta in rutas do
		local datos: { [string]: any } = ruta
		local f = Instance.new("Frame")
		f.Size = UDim2.new(1, -8, 0, 58)
		f.BackgroundColor3 = UIKit.Colores.Fondo
		f.LayoutOrder = i
		UIKit.Esquinas(f, 6)

		local titulo = UIKit.Texto(f, tostring(datos.Nombre), UDim2.new(0.7, 0, 0, 22), UDim2.fromOffset(8, 4))
		titulo.TextXAlignment = Enum.TextXAlignment.Left

		local sale = math.floor(tonumber(datos.Sale) or 0)
		local detalle = UIKit.Texto(
			f,
			`{textoFalta(sale)}  ·  {tostring(datos.Costo)} de oro  ·  {tostring(datos.Vehiculo)}`
				.. `  ·  nivel {tostring(datos.NivelMinimo)}`,
			UDim2.new(0.7, 0, 0, 22),
			UDim2.fromOffset(8, 28)
		)
		detalle.TextXAlignment = Enum.TextXAlignment.Left
		detalle.TextColor3 = UIKit.Colores.TextoSuave
		relojes[detalle] = sale

		local aBordo = datos.ABordo == true
		local abordando = datos.Abordando == true
		local enMuelle = datos.EnElMuelle == true
		-- El servidor es el que decide; acá solo se evita ofrecer un botón que
		-- ya se sabe que va a rebotar, y se dice por qué.
		local etiqueta = if aBordo
			then "Bajarme"
			elseif not abordando then "Todavía no"
			elseif not enMuelle then "Lejos del muelle"
			else "Subir"
		local puede = aBordo or (abordando and enMuelle)
		local b = UIKit.Boton(
			f,
			etiqueta,
			UDim2.new(0.26, 0, 0, 30),
			UDim2.new(0.73, 0, 0, 14),
			if aBordo
				then UIKit.Colores.BotonPeligro
				elseif puede then UIKit.Colores.BotonPrimario
				else UIKit.Colores.Panel
		)
		b.AutoButtonColor = puede
		b.Activated:Connect(function()
			if not puede then
				return
			end
			pedir(if aBordo then "RutasBajar" else "RutasSubir", datos.Id)
		end)
		f.Parent = lista
	end
end

botonCerrar.Activated:Connect(function()
	ventana.Visible = false
end)

NetworkBridge.Client.OnEvent("RutasPanel", function(abrir: any)
	if abrir ~= true then
		ventana.Visible = false
		return
	end
	estado = nil
	dibujar()
	ventana.Visible = true
	pedir("RutasEstado")
end)

-- La cuenta regresiva se mueve sola; el estado completo se pide cada 10 s, que
-- es cuando pueden cambiar las cosas que no son el reloj (si subí, si me alejé).
task.spawn(function()
	local tic = 0
	while true do
		task.wait(1)
		if not ventana.Visible or jugador.Parent ~= Players then
			continue
		end
		for etiqueta, sale in relojes do
			if etiqueta.Parent then
				local partes = string.split(etiqueta.Text, "  ·  ")
				partes[1] = textoFalta(sale)
				etiqueta.Text = table.concat(partes, "  ·  ")
			end
		end
		tic += 1
		if tic % 10 == 0 and not pidiendo then
			pedir("RutasEstado")
		end
	end
end)
