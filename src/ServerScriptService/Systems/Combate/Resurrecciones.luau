--!strict
-- Resurrecciones: el ÚNICO registro de caídas y el único camino para
-- resucitar a un jugador (docs/paladin.md §7). Lo usan el desfibrilador del
-- Chatarrero y las resurrecciones del Paladín; las de otras clases futuras se
-- conectan acá.
--
--   * Al morir un jugador, el servidor anota su caída con un DeathId único,
--     posición, hora e instancia. Una sola caída vigente por jugador: morir
--     otra vez la reemplaza.
--   * La caída deja de servir si el jugador reaparece solo, sale o vuelve a
--     morir (ReglasResurreccion: Invalida).
--   * Resucitar: Reservar (token, vencimiento) → Revivir. Solo quien tiene la
--     reserva vigente revive, una vez. Nunca a alguien vivo: si ya tiene un
--     personaje vivo, se anula. El personaje se recarga por la ruta real
--     (LoadCharacterAsync), con gracia del AntiCheat, en el lugar donde cayó y
--     con la vida/recurso de la habilidad. Las recargas largas las restaura
--     CombatManager como en cualquier reaparición; no se reinicia nada.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local ReglasResurreccion = require(ReplicatedStorage.Modules.ReglasResurreccion)
local CombatManager = require(script.Parent.CombatManager)
local AntiCheat = require(script.Parent.Parent.AntiCheat)

type Combatiente = CombatManager.Combatiente
type Caida = ReglasResurreccion.Caida

local Resurrecciones = {}

local caidas: { [Player]: Caida } = {}
local iniciado = false

local function ahora(): number
	return CombatManager.Ahora()
end

local function vivo(player: Player): boolean
	local c = CombatManager.DeJugador(player)
	return c ~= nil and CombatManager.EstaVivo(c) and c.Modelo == player.Character
end

-- La caída vigente de un jugador (o nil).
function Resurrecciones.De(player: Player): Caida?
	return caidas[player]
end

-- Caídas que `reanimador` puede resucitar desde `centro`, de la más cercana a
-- la más lejana. `permitido(player)` decide Party, bandos y encuentro.
-- Devuelve también el motivo de la más cercana descartada (para avisar).
function Resurrecciones.Candidatas(
	reanimador: Combatiente,
	centro: Vector3,
	radio: number,
	ventana: number,
	permitido: (Player) -> boolean
): ({ Caida }, string?)
	local t = ahora()
	local salida: { Caida } = {}
	local motivo: string? = nil
	local menor = math.huge
	local instancia = CombatManager.InstanciaDe(reanimador)
	for player, caida in caidas do
		if player == reanimador.Player then
			continue
		end
		local d = (caida.Posicion - centro).Magnitude
		local m = ReglasResurreccion.Elegible(caida, t, ventana, {
			Conectado = player.Parent == Players,
			Vivo = vivo(player),
			MismaInstancia = caida.Instancia == instancia,
			Distancia = d,
			Radio = radio,
			Permitido = permitido(player),
		})
		if m then
			if d < menor and d <= radio * 2 then
				menor, motivo = d, m
			end
		else
			table.insert(salida, caida)
		end
	end
	table.sort(salida, function(a, b)
		return (a.Posicion - centro).Magnitude < (b.Posicion - centro).Magnitude
	end)
	return salida, motivo
end

-- Reserva una caída (devuelve el token o nil).
function Resurrecciones.Reservar(caida: Caida, ejecutor: Combatiente, ttl: number): string?
	local token = HttpService:GenerateGUID(false)
	if ReglasResurreccion.Reservar(caida, token, ejecutor, ahora(), ttl) then
		return token
	end
	return nil
end

function Resurrecciones.Liberar(caida: Caida, token: string?)
	ReglasResurreccion.Liberar(caida, token)
end

-- Más tiempo para resucitar la próxima caída de `player` (Guardia de los
-- Caídos): se aplica a la caída vigente o a la que se anote mientras dure.
local ventanasExtra: { [Player]: { Segundos: number, Hasta: number } } = {}
function Resurrecciones.ExtenderVentana(player: Player, segundos: number, duracion: number)
	ventanasExtra[player] = { Segundos = math.clamp(segundos, 0, 120), Hasta = ahora() + duracion }
end

-- `AlTerminar(ok)`: el resultado real, cuando termina la recarga del
-- personaje (para devolver lo cobrado si no volvió nadie).
export type Opciones = { Vida: number, Recurso: number?, Aviso: string?, AlTerminar: ((boolean) -> ())? }

-- Suelo bajo el lugar de la caída: si no hay (murió en el vacío o cayendo),
-- reaparece donde lo puso Roblox en vez de volver a caer.
local paramsSuelo = RaycastParams.new()
paramsSuelo.FilterType = Enum.RaycastFilterType.Exclude
local function lugarDeVuelta(pos: Vector3, excluir: Model): CFrame?
	if pos.Y < Workspace.FallenPartsDestroyHeight + 20 then
		return nil
	end
	paramsSuelo.FilterDescendantsInstances = { excluir }
	local r = Workspace:Raycast(pos + Vector3.new(0, 4, 0), Vector3.new(0, -40, 0), paramsSuelo)
	if not r then
		return nil
	end
	return CFrame.new(r.Position + Vector3.new(0, 3, 0))
end

local function terminar(op: Opciones, ok: boolean)
	local cb = op.AlTerminar
	if cb then
		task.spawn(cb, ok)
	end
end

-- Resucita con la reserva `token`. Devuelve si arrancó (el resto es
-- asíncrono: recarga del personaje; el resultado llega por AlTerminar). Si
-- el jugador ya está vivo o se fue, no arranca.
function Resurrecciones.Revivir(caida: Caida, token: string, op: Opciones): boolean
	local player = caida.Jugador :: Player
	if player.Parent ~= Players or vivo(player) then
		ReglasResurreccion.Invalidar(caida)
		return false
	end
	if not ReglasResurreccion.Iniciar(caida, token, ahora()) then
		return false
	end
	task.spawn(function()
		if player.Parent ~= Players or vivo(player) then
			ReglasResurreccion.Invalidar(caida)
			if caidas[player] == caida then
				caidas[player] = nil
			end
			terminar(op, false)
			return
		end
		local ok = pcall(function()
			player:LoadCharacterAsync()
		end)
		if not ok then
			ReglasResurreccion.Invalidar(caida)
			terminar(op, false)
			return
		end
		local limite = os.clock() + 8
		local co: Combatiente? = nil
		repeat
			task.wait(0.2)
			co = CombatManager.DeJugador(player)
		until (co and CombatManager.EstaVivo(co) and co.Modelo == player.Character) or os.clock() > limite
		if not co or player.Parent ~= Players or co.Modelo ~= player.Character then
			ReglasResurreccion.Invalidar(caida)
			if caidas[player] == caida then
				caidas[player] = nil
			end
			terminar(op, false)
			return
		end
		AntiCheat.Gracia(player, 3)
		local destino = lugarDeVuelta(caida.Posicion, co.Modelo)
		if destino then
			co.Modelo:PivotTo(destino)
		end
		co.Humanoid.Health = math.max(1, co.Humanoid.MaxHealth * math.clamp(op.Vida, 0.05, 1))
		local rec = op.Recurso
		if rec then
			CombatManager.FijarRecurso(co, rec)
		end
		ReglasResurreccion.Consumir(caida)
		if caidas[player] == caida then
			caidas[player] = nil
		end
		terminar(op, true)
		CombatManager.Anunciar(co, "¡Revivido!")
		local aviso = op.Aviso
		if aviso then
			NetworkBridge.Server.FireClient("Notificacion", player, aviso, "Oro")
		end
	end)
	return true
end

function Resurrecciones.Init()
	assert(not iniciado, "Resurrecciones.Init() se llamó dos veces")
	iniciado = true

	CombatManager.Murio:Connect(function(c: Combatiente)
		local player = c.Player
		if not player then
			return
		end
		local vieja = caidas[player]
		if vieja then
			ReglasResurreccion.Invalidar(vieja)
		end
		local nueva = ReglasResurreccion.Nueva(
			HttpService:GenerateGUID(false),
			player,
			c.Raiz.Position,
			ahora(),
			CombatManager.InstanciaDe(c)
		)
		local extra = ventanasExtra[player]
		if extra and extra.Hasta > ahora() then
			nueva.VentanaExtra = extra.Segundos
		end
		ventanasExtra[player] = nil
		caidas[player] = nueva
	end)
	-- Reapareció (solo o por un admin): la caída ya no autoriza nada, salvo
	-- la que se está resucitando ahora mismo.
	CombatManager.JugadorListo:Connect(function(player: Player)
		local caida = caidas[player]
		if caida and caida.Estado ~= "Reviviendo" then
			ReglasResurreccion.Invalidar(caida)
			caidas[player] = nil
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local caida = caidas[player]
		if caida then
			ReglasResurreccion.Invalidar(caida)
		end
		caidas[player] = nil
		ventanasExtra[player] = nil
	end)
end

return Resurrecciones
