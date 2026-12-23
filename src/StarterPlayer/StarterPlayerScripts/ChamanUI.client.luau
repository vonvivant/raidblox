--!strict
-- ChamanUI: el estado del Chamán junto a vida y maná (la misma línea extra
-- del marco del jugador que usa el Arcanista) y la oscuridad de las
-- Tinieblas para el jugador cegado. Solo muestra lo que publica el servidor
-- (atributos del jugador): tótems activos y cupo, Avatar, Legado y canal.
-- El cliente no decide nada: ni tótems, ni radios, ni recargas.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local jugador = Players.LocalPlayer
local CLASE = "Chaman"
local VERDE = Color3.fromRGB(90, 200, 120)
local HUMO = Color3.fromRGB(120, 90, 160)

local hud = jugador:WaitForChild("PlayerGui"):WaitForChild("CombateUI")
local marco = hud:WaitForChild("MarcoJugador") :: Frame

local linea = Instance.new("TextLabel")
linea.Name = "EstadoChaman"
linea.Position = UDim2.fromOffset(98, 92)
linea.Size = UDim2.fromOffset(202, 14)
linea.BackgroundColor3 = Color3.fromRGB(26, 30, 28)
linea.BorderSizePixel = 0
linea.Font = Enum.Font.GothamBold
linea.TextScaled = true
linea.TextColor3 = VERDE
linea.TextStrokeTransparency = 0.6
linea.Text = ""
linea.Visible = false
local esquinas = Instance.new("UICorner")
esquinas.CornerRadius = UDim.new(0, 4)
esquinas.Parent = linea
linea.Parent = marco

-- Tinieblas: solo para quien está cegado, translúcida y sin capturar
-- clics (no tapa la interfaz ni impide jugar); vence sola.
local gui = Instance.new("ScreenGui")
gui.Name = "CegueraChaman"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 2
local velo = Instance.new("Frame")
velo.Size = UDim2.fromScale(1, 1)
velo.BackgroundColor3 = Color3.fromRGB(8, 6, 14)
velo.BackgroundTransparency = 0.45
velo.BorderSizePixel = 0
velo.Active = false
velo.Visible = false
velo.Parent = gui
gui.Parent = jugador:WaitForChild("PlayerGui")

local function restante(nombre: string): number
	local hasta = jugador:GetAttribute(nombre)
	if typeof(hasta) ~= "number" then
		return 0
	end
	return math.max(0, hasta - Workspace:GetServerTimeNow())
end

local ultimo = 0
RunService.Heartbeat:Connect(function()
	local t = os.clock()
	if t - ultimo < 0.2 then
		return
	end
	ultimo = t
	velo.Visible = restante("CegueraChamanHasta") > 0
	local esChaman = jugador:GetAttribute("Clase") == CLASE
	linea.Visible = esChaman
	if not esChaman then
		return
	end
	local n = jugador:GetAttribute("TotemsChaman")
	local cupo = jugador:GetAttribute("CupoTotemsChaman")
	local partes = {
		`Tótems {if typeof(n) == "number" then n else 0}/{if typeof(cupo) == "number" then cupo else 2}`,
	}
	local avatar = restante("AvatarChamanHasta")
	if avatar > 0 then
		table.insert(partes, `Avatar {math.ceil(avatar)} s`)
	end
	local legado = restante("LegadoChamanHasta")
	if legado > 0 then
		table.insert(partes, `Legado {math.ceil(legado)} s`)
	end
	if restante("CanalChamanHasta") > 0 then
		table.insert(partes, "Canalizando")
	end
	linea.Text = table.concat(partes, " · ")
	linea.TextColor3 = if avatar > 0 then HUMO else VERDE
end)
