--!strict
-- FaccionesManager: los tres equipos de Roblox de las facciones (etapa E del
-- plan maestro, docs/plan-migracion-neutral.md).
--
--   Teams.Neutral  White        Teams.Rojo  Really red     Teams.Azul  Really blue
--
-- Los tres con AutoAssignable en false. Si ya existen (creados a mano en el
-- Explorador) se usan; si no, se crean. Cada jugador va al equipo de su
-- facción cuando carga su perfil y cada vez que cambia de bando.
--
-- Un jugador está en un solo equipo. Otro sistema puede tomarlo un rato con
-- Reclamar (la Guerra de Arquitectos lo pone en «Reino Azul» o «Reino Rojo»
-- mientras juega) y lo devuelve con Soltar: ahí vuelve a su facción, en vez de
-- quedar sin equipo como antes (riesgo R2 del plan).
--
-- La facción la decide BandoManager (el perfil); el equipo es solo su reflejo
-- en Roblox (lista de jugadores, colores, aparición por TeamColor). Ninguna
-- regla de PvP mira estos equipos: BandoManager solo compara equipos entre dos
-- jugadores que están jugando la Guerra (tests/facciones.spec.luau).
--
-- Tres «Neutral» distintos: `Teams.Neutral` (este equipo), `Player.Neutral`
-- (sin equipo, propiedad de Roblox; con facción queda en false) y
-- `SpawnLocation.Neutral` (cualquier equipo aparece ahí).

local Players = game:GetService("Players")
local Teams = game:GetService("Teams")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local DataManager = require(script.Parent.DataManager)
local BandoManager = require(script.Parent.BandoManager)

type Faccion = Types.Faccion

local FaccionesManager = {}

-- Nombre del equipo = id de la facción. Los colores son distintos de los de
-- los reinos de la Guerra (Bright blue / Bright red): Roblox identifica el
-- equipo de un jugador por su TeamColor, y dos equipos del mismo color se
-- confundirían.
local DEFINICIONES: { { Id: Faccion, Color: BrickColor } } = {
	{ Id = "Neutral", Color = BrickColor.new("White") },
	{ Id = "Rojo", Color = BrickColor.new("Really red") },
	{ Id = "Azul", Color = BrickColor.new("Really blue") },
}

local equipos: { [string]: Team } = {}
-- Jugador → sistema que lo tiene tomado (p. ej. "Guerra").
local reclamados: { [Player]: string } = {}
local iniciado = false

local function garantizarEquipos()
	for _, def in DEFINICIONES do
		local existente = Teams:FindFirstChild(def.Id)
		local equipo: Team
		if existente and existente:IsA("Team") then
			equipo = existente
		else
			equipo = Instance.new("Team")
			equipo.Name = def.Id
			equipo.Parent = Teams
		end
		equipo.TeamColor = def.Color
		equipo.AutoAssignable = false
		equipos[def.Id] = equipo
	end
end

-- El equipo de Roblox de una facción (nil antes de Init).
function FaccionesManager.EquipoDe(faccion: Faccion): Team?
	return equipos[faccion]
end

-- Pone al jugador en el equipo de su facción, salvo que otro sistema lo tenga
-- tomado. Sin perfil cargado no hace nada: la facción todavía no se sabe.
function FaccionesManager.Restaurar(player: Player)
	if reclamados[player] or player.Parent ~= Players then
		return
	end
	if not DataManager.GetData(player) then
		return
	end
	local equipo = equipos[BandoManager.De(player)]
	if equipo and player.Team ~= equipo then
		player.Team = equipo
	end
	if equipo then
		player.Neutral = false
	end
end

-- Otro sistema maneja el equipo del jugador hasta que llame a Soltar.
function FaccionesManager.Reclamar(player: Player, motivo: string)
	reclamados[player] = motivo
end

-- Devuelve el jugador a su facción.
function FaccionesManager.Soltar(player: Player)
	reclamados[player] = nil
	FaccionesManager.Restaurar(player)
end

function FaccionesManager.Reclamado(player: Player): string?
	return reclamados[player]
end

function FaccionesManager.Init()
	assert(not iniciado, "FaccionesManager.Init() se llamó dos veces")
	iniciado = true
	garantizarEquipos()
	DataManager.PerfilCargado:Connect(function(player: Player)
		FaccionesManager.Restaurar(player)
	end)
	DataManager.DatosCambiados:Connect(function(player: Player, seccion: Types.SeccionDatos)
		if seccion == "Faccion" then
			FaccionesManager.Restaurar(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		reclamados[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		FaccionesManager.Restaurar(player)
	end
end

return FaccionesManager
