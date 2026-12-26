--!strict
-- Respiracion: aguantar la respiración bajo el agua (25/12, lo mínimo para
-- Kiss of Eva del Profeta). Con la cabeza dentro del agua del terreno se gasta
-- el aire; afuera se recupera rápido. Sin aire, daño del entorno cada segundo.
--
-- Solo servidor: el cliente ve el atributo `Respiracion` del jugador (0..1,
-- nil cuando está lleno) y dibuja la barra. Nada se guarda.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CombatManager = require(script.Parent.Combate.CombatManager)

local Respiracion = {}

-- Segundos de aire sin bonos; recuperación por segundo afuera; daño por
-- segundo sin aire (fracción de la vida máxima). Provisionales.
Respiracion.Base = 30
Respiracion.RecuperaPorSegundo = 10
Respiracion.DanioSinAire = 0.1

type Factor = (player: Player) -> number
local factores: { Factor } = {}
local aire: { [Player]: number } = {}
local iniciado = false

-- Un sistema (Kiss of Eva) multiplica los segundos de aire (1..5).
function Respiracion.RegistrarFactor(fn: Factor)
	table.insert(factores, fn)
end

local function maximo(player: Player): number
	local f = 1
	for _, fn in factores do
		local ok, v = pcall(fn, player)
		if ok and typeof(v) == "number" and v == v then
			f = math.max(f, math.clamp(v, 1, 5))
		end
	end
	return Respiracion.Base * f
end

-- ¿La cabeza está dentro del agua del terreno?
local function sumergido(cabeza: BasePart): boolean
	local p = cabeza.Position
	local region = Region3.new(p - Vector3.new(1, 1, 1), p + Vector3.new(1, 1, 1)):ExpandToGrid(4)
	local ok, materiales, ocupacion = pcall(function()
		return Workspace.Terrain:ReadVoxels(region, 4)
	end)
	if not ok then
		return false
	end
	local m = materiales[1] and materiales[1][1] and materiales[1][1][1]
	local o = ocupacion[1] and ocupacion[1][1] and ocupacion[1][1][1]
	return m == Enum.Material.Water and typeof(o) == "number" and o > 0.5
end

-- Aire que le queda (segundos) y el máximo (QA).
function Respiracion.Estado(player: Player): (number, number)
	local max = maximo(player)
	return aire[player] or max, max
end

function Respiracion.Init()
	assert(not iniciado, "Respiracion.Init() se llamó dos veces")
	iniciado = true
	local acumulado = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acumulado += dt
		if acumulado < 0.5 then
			return
		end
		local paso = acumulado
		acumulado = 0
		for _, player in Players:GetPlayers() do
			local personaje = player.Character
			local cabeza = personaje and personaje:FindFirstChild("Head")
			local c = CombatManager.DeJugador(player)
			if not (cabeza and cabeza:IsA("BasePart") and c and CombatManager.EstaVivo(c)) then
				aire[player] = nil
				player:SetAttribute("Respiracion", nil)
				continue
			end
			local max = maximo(player)
			local actual = math.min(aire[player] or max, max)
			if sumergido(cabeza) then
				actual = math.max(0, actual - paso)
				if actual <= 0 then
					CombatManager.DanioEntorno(c, c.Humanoid.MaxHealth * Respiracion.DanioSinAire * paso, "Fisico")
				end
			else
				actual = math.min(max, actual + Respiracion.RecuperaPorSegundo * paso)
			end
			aire[player] = actual
			player:SetAttribute("Respiracion", if actual < max then actual / max else nil)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		aire[player] = nil
	end)
end

return Respiracion
