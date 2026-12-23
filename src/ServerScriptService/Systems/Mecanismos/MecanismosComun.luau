--!strict
-- MecanismosComun: lo que comparten las cerraduras y las trampas.
--
--   * Las instancias: cada mecanismo pertenece a una instancia (una mazmorra
--     en curso) y solo sus miembros lo pueden usar. La tabla de miembros es la
--     misma que lleva MazmorraManager (se pasa por referencia), así que quien
--     sale de la mazmorra deja de estar autorizado en el acto.
--   * Los fallos: un solo contador por jugador para cerraduras y trampas, para
--     que fallar no sea gratis en ninguna de las dos.
--   * Quién puede ver lo que detecta un jugador: él y su grupo, si están en la
--     misma instancia (GrupoManager). Nadie más recibe posiciones de trampas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Mecanismos = require(ReplicatedStorage.Modules.Mecanismos)
local Signal = require(ReplicatedStorage.Modules.Signal)
local GrupoManager = require(script.Parent.Parent.GrupoManager)
local CombatManager = require(script.Parent.Parent.Combate.CombatManager)

local MecanismosComun = {}

local miembros: { [string]: { [Player]: boolean } } = {}

MecanismosComun.Fallos = {} :: Mecanismos.Fallos

-- (clave): una instancia se cerró; los registros borran lo suyo.
MecanismosComun.InstanciaCerrada = Signal.new() :: Signal.Signal<string>

function MecanismosComun.AbrirInstancia(clave: string, tabla: { [Player]: boolean })
	miembros[clave] = tabla
end

function MecanismosComun.CerrarInstancia(clave: string)
	if miembros[clave] then
		miembros[clave] = nil
		MecanismosComun.InstanciaCerrada:Fire(clave)
	end
end

function MecanismosComun.Existe(clave: string): boolean
	return miembros[clave] ~= nil
end

function MecanismosComun.Autorizado(player: Player, clave: string): boolean
	local t = miembros[clave]
	return t ~= nil and t[player] == true and player.Parent == Players
end

function MecanismosComun.Miembros(clave: string): { Player }
	local lista: { Player } = {}
	local tabla: { [Player]: boolean } = miembros[clave] or {}
	for player, esta in tabla do
		if esta and player.Parent == Players then
			table.insert(lista, player)
		end
	end
	return lista
end

-- La instancia de un jugador (o nil).
function MecanismosComun.InstanciaDe(player: Player): string?
	for clave, t in miembros do
		if t[player] then
			return clave
		end
	end
	return nil
end

-- Quiénes pueden recibir lo que detectó `player` en `clave`: él, y los de su
-- grupo que estén en la misma instancia.
function MecanismosComun.Receptores(player: Player, clave: string): { Player }
	local lista: { Player } = {}
	for _, otro in MecanismosComun.Miembros(clave) do
		if otro == player or GrupoManager.MismoGrupo(otro, player) then
			table.insert(lista, otro)
		end
	end
	return lista
end

function MecanismosComun.Init()
	-- Le enseña al motor de qué instancia es cada combatiente: los jugadores,
	-- por esta tabla; los NPC de mazmorra, por su atributo `Instancia`.
	CombatManager.SetInstanciaDe(function(c: CombatManager.Combatiente): string?
		local player = c.Player
		if player then
			return MecanismosComun.InstanciaDe(player)
		end
		local attr = c.Modelo:GetAttribute("Instancia")
		return if typeof(attr) == "string" then attr else nil
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		MecanismosComun.Fallos[player.UserId] = nil
	end)
end

return MecanismosComun
