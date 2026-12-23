--!strict
-- DesafiosGanzua: los desafíos del minijuego de precisión, de un solo uso.
--
-- Quien quiere que un jugador resuelva el minijuego (forzar una cerradura,
-- desarmar una trampa) llama a `Emitir` con qué hacer al resolverse. Este
-- módulo genera el desafío, lo guarda en el servidor, le manda al cliente lo
-- necesario para dibujarlo (`CerraduraDesafio`) y escucha la respuesta
-- (`CerraduraRespuesta`, un solo manejador para todo).
--
--   * Un solo uso: el desafío se borra ANTES de validar la respuesta. Una
--     segunda respuesta con el mismo id no encuentra nada.
--   * Atado al jugador: la respuesta de otro jugador con ese id se ignora.
--   * Uno a la vez: emitir otro cancela el anterior (que se resuelve como
--     fallido sin contar como fallo).
--   * Vence solo: si no llega respuesta a tiempo, se resuelve como fallido.
--   * La respuesta son instantes; el resultado lo decide Ganzua.Validar.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Ganzua = require(ReplicatedStorage.Modules.Ganzua)
local MecanismosConfig = require(ReplicatedStorage.Configs.MecanismosConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)

-- Cómo terminó: "Acierto", "Fallo" (cuenta como fallo), "Cancelado" (no).
export type Resultado = "Acierto" | "Fallo" | "Cancelado"
type AlResolver = (resultado: Resultado, motivo: string?) -> ()

type Pendiente = {
	Player: Player,
	Desafio: Ganzua.Desafio,
	AlResolver: AlResolver,
}

local DesafiosGanzua = {}

local pendientes: { [string]: Pendiente } = {}
local porJugador: { [Player]: string } = {}
local ultimaRespuesta: { [Player]: number } = {}
local aleatorio = Random.new()
local iniciado = false

local function ahora(): number
	return Workspace:GetServerTimeNow()
end

-- Saca un pendiente y avisa. El orden importa: primero se borra, después se
-- llama, así un AlResolver que emite otro desafío no se encuentra a sí mismo.
local function resolver(id: string, resultado: Resultado, motivo: string?)
	local p = pendientes[id]
	if not p then
		return
	end
	pendientes[id] = nil
	if porJugador[p.Player] == id then
		porJugador[p.Player] = nil
	end
	NetworkBridge.Server.FireClient("CerraduraDesafio", p.Player, { Id = id, Fin = resultado, Motivo = motivo })
	local ok, err = pcall(function()
		p.AlResolver(resultado, motivo)
	end)
	if not ok then
		warn(`[DesafiosGanzua] {err}`)
	end
end

-- Le pide al jugador que resuelva un desafío de esa dificultad. `titulo` es lo
-- que ve («Forzando cofre raro»). Devuelve el desafío (para saber cuándo vence)
-- o nil si la dificultad no existe.
function DesafiosGanzua.Emitir(
	player: Player,
	dificultad: string,
	titulo: string,
	alResolver: AlResolver
): Ganzua.Desafio?
	local anterior = porJugador[player]
	if anterior then
		resolver(anterior, "Cancelado", "Empezaste otro.")
	end
	local id = HttpService:GenerateGUID(false)
	-- Medio segundo para que llegue al cliente y lo dibuje antes de que corra.
	local d = Ganzua.Generar(id, dificultad, ahora() + 0.5, function(): number
		return aleatorio:NextNumber()
	end)
	if not d then
		return nil
	end
	pendientes[id] = { Player = player, Desafio = d, AlResolver = alResolver }
	porJugador[player] = id
	local publico = Ganzua.Publico(d)
	publico.Titulo = titulo
	publico.Dificultad = dificultad
	NetworkBridge.Server.FireClient("CerraduraDesafio", player, publico)
	return d
end

-- Cancela el desafío en curso de un jugador (se fue, murió, se alejó).
function DesafiosGanzua.Cancelar(player: Player, motivo: string)
	local id = porJugador[player]
	if id then
		resolver(id, "Cancelado", motivo)
	end
end

function DesafiosGanzua.Activos(): number
	local n = 0
	for _ in pendientes do
		n += 1
	end
	return n
end

function DesafiosGanzua.Init()
	assert(not iniciado, "DesafiosGanzua.Init() se llamó dos veces")
	iniciado = true

	NetworkBridge.Server.OnEvent("CerraduraRespuesta", function(player: Player, idCrudo: unknown, tiempos: unknown)
		local id = NetworkBridge.Guard.String(idCrudo, 64)
		if not id then
			return
		end
		local t = os.clock()
		if t - (ultimaRespuesta[player] or 0) < 0.2 then
			return
		end
		ultimaRespuesta[player] = t
		local p = pendientes[id]
		if not p or p.Player ~= player then
			return -- usado, vencido o ajeno
		end
		-- Un solo uso: se valida y se consume en el mismo paso, sin ceder el
		-- hilo; una segunda respuesta ya no lo encuentra.
		local d = p.Desafio
		local ok, motivo = Ganzua.Validar(d, tiempos, ahora())
		resolver(id, if ok then "Acierto" else "Fallo", motivo)
	end)

	-- Vencidos: sin respuesta a tiempo es un fallo.
	local acumulado = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acumulado += dt
		if acumulado < 0.5 then
			return
		end
		acumulado = 0
		local t = ahora()
		for id, p in table.clone(pendientes) do
			if t > p.Desafio.Vence + MecanismosConfig.Desafio.Tolerancia + 1 then
				resolver(id, "Fallo", "Se acabó el tiempo.")
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		DesafiosGanzua.Cancelar(player, "Se fue.")
		ultimaRespuesta[player] = nil
	end)
end

return DesafiosGanzua
