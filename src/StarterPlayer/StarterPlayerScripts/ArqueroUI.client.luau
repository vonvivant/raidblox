--!strict
-- ArqueroUI: lo que el cliente del Arquero muestra de sus estados con tiempo
-- (Instinto de Cazador, Dominio de la Distancia, Ojo del Caza-Dioses y
-- Legado del Bosque Eterno). Lee los atributos `...Hasta` que pone el
-- servidor; el servidor nunca lee nada de esto.
--
-- Solo visual. El alcance real del ataque básico lo estira el servidor
-- (ArqueroManager, modificador de alcance); acá se muestra el tiempo que
-- queda y se estira la «visión»: la distancia máxima de la cámara, ×1,2
-- durante el Instinto, y vuelve a la de antes al terminar. El servidor nunca
-- lee nada de esto.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ArqueroConfig = require(ReplicatedStorage.Configs.ArqueroConfig)
local UIKit = require(ReplicatedStorage.Modules.UIKit)

local jugador = Players.LocalPlayer
local FACTOR = ArqueroConfig.Balance.Instinto.Factor

local gui = UIKit.Gui("ArqueroUI", 41)
gui.Enabled = false

local texto = UIKit.Texto(gui, "", UDim2.fromOffset(240, 22), UDim2.new(0.5, -120, 1, -176))
texto.Name = "Instinto"
texto.TextColor3 = Color3.fromRGB(150, 230, 140)

-- Los demás estados con tiempo: una línea cada uno, encima del Instinto.
local ESTADOS: { { Atributo: string, Nombre: string } } = {
	{ Atributo = "DominioHasta", Nombre = "Dominio de la Distancia" },
	{ Atributo = "OjoCazaDiosesHasta", Nombre = "Ojo del Caza-Dioses" },
	{ Atributo = "LegadoBosqueHasta", Nombre = "Legado del Bosque: protegido" },
}
local lineas: { TextLabel } = {}
for i, e in ESTADOS do
	local l = UIKit.Texto(gui, "", UDim2.fromOffset(240, 22), UDim2.new(0.5, -120, 1, -176 - 24 * i))
	l.Name = e.Atributo
	l.TextColor3 = Color3.fromRGB(240, 220, 140)
	l.Visible = false
	lineas[i] = l
end

-- Zoom de antes del Instinto (nil = no hay Instinto aplicado).
local zoomBase: number? = nil

local function restaDe(atributo: string): number
	local hasta = jugador:GetAttribute(atributo)
	return if typeof(hasta) == "number" then hasta - Workspace:GetServerTimeNow() else 0
end

local function aplicar()
	local alguno = false
	for i, e in ESTADOS do
		local r = restaDe(e.Atributo)
		lineas[i].Visible = r > 0
		if r > 0 then
			alguno = true
			lineas[i].Text = string.format("%s · %.0f s", e.Nombre, r)
		end
	end
	local resta = restaDe("InstintoCazadorHasta")
	texto.Visible = resta > 0
	if resta > 0 then
		if not zoomBase then
			local base = jugador.CameraMaxZoomDistance
			zoomBase = base
			jugador.CameraMaxZoomDistance = base * FACTOR
		end
		gui.Enabled = true
		texto.Text =
			string.format("Instinto de Cazador: alcance +%d %% · %.0f s", math.floor((FACTOR - 1) * 100 + 0.5), resta)
	else
		if zoomBase then
			jugador.CameraMaxZoomDistance = zoomBase
			zoomBase = nil
		end
		gui.Enabled = alguno
	end
end

jugador:GetAttributeChangedSignal("InstintoCazadorHasta"):Connect(aplicar)
for _, e in ESTADOS do
	jugador:GetAttributeChangedSignal(e.Atributo):Connect(aplicar)
end
-- Una vez por cuarto de segundo alcanza para el contador.
local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	acumulado += dt
	if acumulado >= 0.25 then
		acumulado = 0
		if gui.Enabled or zoomBase then
			aplicar()
		end
	end
end)
aplicar()
