--!strict
-- ZonasCombate: áreas en el suelo que actúan cada tanto mientras duran.
--
-- Una zona tiene dueño (un combatiente), centro, radio, duración e intervalo,
-- y una función que corre en cada pulso. Las usa el Pozo de Ácido del Asesino
-- y las va a usar el Campo de Ejecución (hito 5). No aplica efectos por su
-- cuenta: el pulso llama al motor (CombatManager), que sigue siendo el único
-- que daña, debilita y cuenta amenaza.
--
-- El aviso visual es una pieza temporal: se crea en `Workspace.ZonasCombate`,
-- sin colisión ni consultas, y se destruye al terminar la zona. No toca nada
-- del mapa.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CombatManager = require(script.Parent.CombatManager)

type Combatiente = CombatManager.Combatiente

export type Parametros = {
	Duenio: Combatiente,
	Centro: Vector3,
	Radio: number,
	Duracion: number,
	Intervalo: number,
	-- Corre en cada pulso con los enemigos del dueño dentro del radio. No
	-- debería ceder el hilo; si falla, la zona sigue (y se avisa en la salida).
	AlPulso: (enemigos: { Combatiente }, zona: Zona) -> (),
	Nombre: string,
	Color: Color3?,
	-- "Disco" (por defecto, un círculo en el suelo) o "Cupula" (media esfera:
	-- el Campo de Ejecución). Es solo el aviso visual; el área es el radio.
	Forma: string?,
}

export type Zona = {
	Parametros: Parametros,
	Hasta: number,
	Siguiente: number,
	Pieza: Part?,
}

local ZonasCombate = {}

local zonas: { Zona } = {}
local carpeta: Folder? = nil
local iniciado = false

local function carpetaZonas(): Folder
	local c = carpeta
	if c and c.Parent then
		return c
	end
	local nueva = Instance.new("Folder")
	nueva.Name = "ZonasCombate"
	nueva:SetAttribute("Temporal", true) -- creada por el software, no es del mapa
	nueva.Parent = Workspace
	carpeta = nueva
	return nueva
end

local paramsSuelo = RaycastParams.new()
paramsSuelo.FilterType = Enum.RaycastFilterType.Exclude
paramsSuelo.RespectCanCollide = true

-- El centro apoyado en el suelo (si hay suelo cerca).
function ZonasCombate.AlSuelo(centro: Vector3, excluir: { Instance }): Vector3
	paramsSuelo.FilterDescendantsInstances = excluir
	local r = Workspace:Raycast(centro + Vector3.new(0, 3, 0), Vector3.new(0, -20, 0), paramsSuelo)
	return if r then r.Position else centro - Vector3.new(0, 3, 0)
end

local function crearPieza(p: Parametros): Part
	local pieza = Instance.new("Part")
	pieza.Name = p.Nombre
	pieza.Shape = Enum.PartType.Cylinder
	pieza.Anchored = true
	pieza.CanCollide = false
	pieza.CanQuery = false
	pieza.CanTouch = false
	pieza.CastShadow = false
	pieza.Material = Enum.Material.Neon
	pieza.Color = p.Color or Color3.fromRGB(120, 220, 60)
	pieza.Transparency = 0.6
	if p.Forma == "Cupula" then
		pieza.Shape = Enum.PartType.Ball
		pieza.Material = Enum.Material.ForceField
		pieza.Size = Vector3.one * p.Radio * 2
		pieza.CFrame = CFrame.new(p.Centro)
	else
		pieza.Size = Vector3.new(0.3, p.Radio * 2, p.Radio * 2)
		pieza.CFrame = CFrame.new(p.Centro + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	end
	pieza.Parent = carpetaZonas()
	return pieza
end

local function terminar(i: number)
	local z = zonas[i]
	table.remove(zonas, i)
	local pieza = z.Pieza
	if pieza then
		pieza:Destroy()
	end
end

-- Crea una zona. El primer pulso es inmediato.
function ZonasCombate.Crear(p: Parametros): Zona
	assert(p.Intervalo > 0.05, "ZonasCombate: intervalo demasiado chico")
	local t = CombatManager.Ahora()
	local z: Zona = {
		Parametros = p,
		Hasta = t + p.Duracion,
		Siguiente = t,
		Pieza = crearPieza(p),
	}
	table.insert(zonas, z)
	return z
end

-- Termina antes de tiempo las zonas de un dueño (murió, se fue).
function ZonasCombate.TerminarDe(duenio: Combatiente)
	for i = #zonas, 1, -1 do
		if zonas[i].Parametros.Duenio == duenio then
			terminar(i)
		end
	end
end

function ZonasCombate.Activas(): number
	return #zonas
end

local function pulsar(z: Zona)
	local p = z.Parametros
	local enemigos = CombatManager.EnemigosEnRadio(p.Duenio, p.Centro, p.Radio)
	local ok, err = pcall(function()
		p.AlPulso(enemigos, z)
	end)
	if not ok then
		warn(`[ZonasCombate] {p.Nombre}: {err}`)
	end
end

function ZonasCombate.Init()
	assert(not iniciado, "ZonasCombate.Init() se llamó dos veces")
	iniciado = true

	RunService.Heartbeat:Connect(function()
		local t = CombatManager.Ahora()
		for i = #zonas, 1, -1 do
			local z = zonas[i]
			if t >= z.Hasta or not CombatManager.EstaVivo(z.Parametros.Duenio) then
				terminar(i)
				continue
			end
			if t >= z.Siguiente then
				z.Siguiente = t + z.Parametros.Intervalo
				pulsar(z)
			end
		end
	end)

	-- Un dueño que se va no deja zonas atrás (ni la referencia a su combatiente).
	Players.PlayerRemoving:Connect(function(player: Player)
		for i = #zonas, 1, -1 do
			if zonas[i].Parametros.Duenio.Player == player then
				terminar(i)
			end
		end
	end)
end

return ZonasCombate
