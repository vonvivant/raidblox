--!strict
-- AsediosUI: los castillos de hermandad. La abre el Estratega de Asedio
-- (NPC-039).
--
-- Muestra de quién es cada castillo, qué renta deja y en qué estado está, y
-- desde ahí un oficial puede declarar un asedio. Nada se decide acá: el botón
-- pide y el servidor contesta con el estado nuevo, que es el que se dibuja.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local UIKit = require(ReplicatedStorage.Modules.UIKit)

local jugador = Players.LocalPlayer
local gui = UIKit.Gui("AsediosUI", 47)
local ventana, contenido = UIKit.Ventana(gui, "Castillos", UDim2.fromScale(0.58, 0.68))
ventana.Visible = false

local cabecera = UIKit.Texto(contenido, "", UDim2.new(1, 0, 0, 44))
cabecera.TextXAlignment = Enum.TextXAlignment.Left
cabecera.TextYAlignment = Enum.TextYAlignment.Top
cabecera.TextWrapped = true

local lista = UIKit.Lista(contenido, UDim2.new(1, 0, 1, -92), UDim2.fromOffset(0, 48))
local botonCerrar = UIKit.Boton(contenido, "Cerrar", UDim2.new(0.22, 0, 0, 34), UDim2.new(0, 0, 1, -38))

local estado: { [string]: any }? = nil
local pidiendo = false
local confirmando: string? = nil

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
		-- Declarar devuelve un castillo; listar devuelve todos. En los dos
		-- casos se vuelve a pedir la lista, que es la única vista completa.
		if nombre ~= "AsedioListar" and respuesta and respuesta.Success then
			confirmando = nil
			pedir("AsedioListar")
			return
		end
		if respuesta and respuesta.Success and typeof(respuesta.Data) == "table" then
			estado = respuesta.Data :: any
			dibujar()
		end
	end)
	return nil
end

-- "en 3 h" / "en 12 min": cuánto falta para una fecha del servidor.
local function falta(cuando: number): string
	local segundos = math.max(0, cuando - os.time())
	if segundos >= 3600 then
		return `en {math.floor(segundos / 3600)} h`
	end
	return `en {math.max(1, math.floor(segundos / 60))} min`
end

dibujar = function()
	UIKit.Limpiar(lista)
	local e = estado
	if not e then
		cabecera.Text = "Cargando…"
		return
	end
	local castillos: { any } = if typeof(e.Castillos) == "table" then e.Castillos else {}
	if not e.MiHermandad then
		cabecera.Text = "Los castillos son de las hermandades. Entrá a una para poder declarar un asedio."
	else
		cabecera.Text = `Declarar un asedio cuesta {tostring(e.Costo)} de oro de tu bolsillo y hace falta ser líder u oficial`
			.. ` de una hermandad de {tostring(e.MiembrosMinimos)} miembros o más.`
			.. `\nSe agenda con aviso para que los defensores puedan juntarse. Al castillo solo entra su hermandad,`
			.. ` salvo durante el asedio.`
	end

	for i, castillo in castillos do
		local datos: { [string]: any } = castillo
		local asedio: { [string]: any }? = datos.Asedio
		local f = Instance.new("Frame")
		f.Size = UDim2.new(1, -8, 0, 62)
		f.BackgroundColor3 = UIKit.Colores.Fondo
		f.LayoutOrder = i
		UIKit.Esquinas(f, 6)

		local titulo = UIKit.Texto(f, tostring(datos.Nombre), UDim2.new(0.7, 0, 0, 22), UDim2.fromOffset(8, 4))
		titulo.TextXAlignment = Enum.TextXAlignment.Left
		titulo.TextColor3 = if datos.EsMia == true then UIKit.Colores.Oro else UIKit.Colores.Texto

		local lineas = `{tostring(datos.Texto)}  ·  renta {tostring(datos.Renta)} de oro por día al banco`
		if datos.Dueno ~= nil then
			lineas ..= if datos.PuedoEntrar == true then "  ·  podés entrar" else "  ·  recinto cerrado"
		end
		if asedio then
			lineas ..= if asedio.EnCurso == true
				then `\n¡Asedio en curso! {tostring(asedio.Hermandad)} termina {falta(tonumber(asedio.Termina) or 0)}`
				else `\nAsedio de {tostring(asedio.Hermandad)}, empieza {falta(tonumber(asedio.Empieza) or 0)}`
		end
		local detalle = UIKit.Texto(f, lineas, UDim2.new(0.72, 0, 0, 32), UDim2.fromOffset(8, 26))
		detalle.TextXAlignment = Enum.TextXAlignment.Left
		detalle.TextYAlignment = Enum.TextYAlignment.Top
		detalle.TextColor3 = UIKit.Colores.TextoSuave

		-- El servidor es el que decide si se puede declarar; acá solo se evita
		-- ofrecer el botón cuando ya se ve que no tiene sentido.
		local propio = datos.EsMia == true
		local ocupado = asedio ~= nil and (tonumber(asedio.Termina) or 0) > os.time()
		local puede = e.MiHermandad ~= nil and not propio and not ocupado
		local etiqueta = if propio
			then "Es de tu hermandad"
			elseif ocupado then "Ya tiene asedio"
			elseif confirmando == datos.Id then `¿Pagar {tostring(e.Costo)}?`
			else "Declarar asedio"
		local b = UIKit.Boton(
			f,
			etiqueta,
			UDim2.new(0.26, 0, 0, 30),
			UDim2.new(0.73, 0, 0, 16),
			if puede then UIKit.Colores.BotonPeligro else UIKit.Colores.Panel
		)
		b.AutoButtonColor = puede
		b.Activated:Connect(function()
			if not puede then
				return
			end
			-- Dos clics: 25.000 de oro y una guerra no se declaran sin querer.
			if confirmando ~= datos.Id then
				confirmando = tostring(datos.Id)
				dibujar()
				return
			end
			pedir("AsedioDeclarar", datos.Id)
		end)
		f.Parent = lista
	end
end

botonCerrar.Activated:Connect(function()
	ventana.Visible = false
	confirmando = nil
end)

NetworkBridge.Client.OnEvent("AsedioPanel", function(abrir: any)
	if abrir ~= true then
		ventana.Visible = false
		return
	end
	estado = nil
	confirmando = nil
	dibujar()
	ventana.Visible = true
	pedir("AsedioListar")
end)

-- Mientras la ventana está abierta se refresca sola: un asedio puede empezar o
-- declararse en este momento, y lo puede hacer otro servidor.
task.spawn(function()
	while true do
		task.wait(15)
		if ventana.Visible and jugador.Parent == Players and not pidiendo then
			pedir("AsedioListar")
		end
	end
end)
