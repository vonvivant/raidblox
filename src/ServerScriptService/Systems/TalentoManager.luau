--!strict
-- TalentoManager: los talentos del jugador (TalentosConfig).
--
-- Un talento modifica una habilidad concreta: menos recarga, menos costo, más
-- potencia, más alcance, más radio. El combate no sabe de talentos: este módulo
-- le registra un gancho (`CombatManager.SetTalentos`) y CombatManager pregunta
-- cuando hace falta, igual que con los consumibles.
--
-- Los atienden dos NPC:
--   * Entrenador de Clase (NPC-028): abre el árbol y sube talentos.
--   * Borrador de Recuerdos (NPC-004): devuelve todos los puntos. El primero es
--     gratis y después cada uno cuesta el doble, como el deshacer de
--     Cosméticos: arrepentirse una vez es parte del juego, hacerlo todo el
--     tiempo no.
--
-- Subir un talento **no se puede deshacer de a uno**: o se sigue para adelante,
-- o se resetea todo. Así una decisión del árbol vale algo.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CFG = require(ReplicatedStorage.Configs.TalentosConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local Types = require(ReplicatedStorage.Shared.Types)
local DataManager = require(script.Parent.DataManager)
local NpcManager = require(script.Parent.NpcManager)
local CombatManager = require(script.Parent.Combate.CombatManager)

local TalentoManager = {}

local iniciado = false

local function avisar(player: Player, texto: string, tipo: string?)
	NetworkBridge.Server.FireClient("Notificacion", player, texto, tipo or "Error")
end

-- Clase y talentos puestos. Sin clase elegida todavía no hay árbol.
local function estado(player: Player): (string?, { [string]: number }, number, number)
	local datos = DataManager.GetData(player)
	if not datos then
		return nil, {}, 0, 0
	end
	local libre: { [string]: any } = datos :: any
	local puestos: { [string]: number } = libre.Talentos or {}
	local resets: number = libre.TalentosResets or 0
	return datos.Clase, puestos, datos.Nivel, resets
end

-- Multiplicadores de una habilidad para ese jugador. Lo llama CombatManager en
-- cada uso de habilidad, así que no toca el DataStore ni cede el hilo.
function TalentoManager.Modificadores(player: Player, habilidadId: string): { [string]: number }
	local clase, puestos = estado(player)
	if not clase then
		return { Recarga = 1, Costo = 1, Danio = 1, Rango = 1, Radio = 1 }
	end
	return CFG.Modificadores(clase, puestos, habilidadId) :: any
end

-- Lo que la ventana necesita para dibujar el árbol: los puntos, lo puesto y lo
-- que cuesta el próximo reseteo.
local function resumen(player: Player): Types.Respuesta
	local clase, puestos, nivel, resets = estado(player)
	if not clase then
		return NetworkBridge.Fail("DATA_NOT_LOADED")
	end
	return NetworkBridge.Ok({
		Clase = clase,
		Nivel = nivel,
		Puestos = puestos,
		Disponibles = CFG.Disponibles(clase, nivel, puestos),
		Gastados = CFG.Gastados(clase, puestos),
		Totales = CFG.PuntosTotales(nivel),
		Resets = resets,
		CostoReset = CFG.CostoReset(resets),
	})
end

local function subir(player: Player, id: string): Types.Respuesta
	local clase, puestos, nivel = estado(player)
	if not clase then
		return NetworkBridge.Fail("DATA_NOT_LOADED")
	end
	-- Toda la validación es del config (puras): clase, tope de rangos,
	-- profundidad abierta y puntos que alcanzan.
	local motivo = CFG.MotivoNoSubir(clase, nivel, puestos, id)
	if motivo then
		avisar(player, motivo)
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local talento = CFG.Buscar(clase, id)
	if not talento then
		return NetworkBridge.Fail("NOT_FOUND")
	end
	local nuevos = table.clone(puestos)
	local rangos = (nuevos[talento.Id] or 0) + 1
	nuevos[talento.Id] = rangos
	DataManager.Mutar(player, "Talentos", function(d)
		local libre: { [string]: any } = d :: any
		libre.Talentos = nuevos
	end)
	avisar(player, `{talento.Nombre} {rangos}/{CFG.MaximoPorTalento}: {CFG.TextoTalento(talento, rangos)}.`, "Oro")
	return resumen(player)
end

local function resetear(player: Player): Types.Respuesta
	local clase, puestos, _nivel, resets = estado(player)
	if not clase then
		return NetworkBridge.Fail("DATA_NOT_LOADED")
	end
	if next(puestos) == nil then
		avisar(player, "No tenés ningún talento puesto.", "Info")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local costo = CFG.CostoReset(resets)
	-- Se cobra primero y después se borra: si el cobro falla, nada cambió.
	if costo > 0 and not DataManager.SpendGold(player, costo) then
		avisar(player, `Olvidar tus talentos cuesta {costo} de oro.`)
		return NetworkBridge.Fail("INSUFFICIENT_FUNDS")
	end
	DataManager.Mutar(player, "Talentos", function(d)
		local libre: { [string]: any } = d :: any
		libre.Talentos = {}
		libre.TalentosResets = resets + 1
	end)
	local siguiente = CFG.TextoReset(resets + 1)
	avisar(
		player,
		`Olvidaste tus talentos{if costo > 0 then ` por {costo} de oro` else " (el primero es gratis)"}. El próximo sale {siguiente}.`,
		"Exito"
	)
	return resumen(player)
end

function TalentoManager.Init()
	assert(not iniciado, "TalentoManager.Init() se llamó dos veces")
	iniciado = true

	-- El combate pregunta por los modificadores; no requiere este módulo.
	CombatManager.SetTalentos(TalentoManager.Modificadores)

	-- NPC-028 Entrenador de Clase: abre el árbol.
	NpcManager.RegistrarAccion("TalentosAbrir", function(player: Player, npc: NpcManager.Npc): boolean
		NetworkBridge.Server.FireClient("TalentosPanel", player, true, npc.Id)
		return true
	end)
	-- NPC-004 Borrador de Recuerdos: el reseteo se pide desde el panel, pero el
	-- NPC también lo abre (con el cartel de lo que cuesta).
	NpcManager.RegistrarAccion("TalentosOlvidar", function(player: Player, npc: NpcManager.Npc): boolean
		NetworkBridge.Server.FireClient("TalentosPanel", player, true, npc.Id)
		return true
	end)
	NpcManager.RegistrarCotizacion("TalentosOlvidar", function(player: Player): number
		local _clase, _puestos, _nivel, resets = estado(player)
		return CFG.CostoReset(resets)
	end)

	NetworkBridge.Server.OnInvoke("TalentosEstado", function(player: Player): Types.Respuesta
		return resumen(player)
	end)

	NetworkBridge.Server.OnInvoke("TalentosSubir", function(player: Player, id: unknown): Types.Respuesta
		local clave = NetworkBridge.Guard.String(id, 48)
		if not clave then
			return NetworkBridge.Fail("INVALID_ARGS")
		end
		return subir(player, clave)
	end)

	-- Resetear exige estar al lado del Borrador de Recuerdos: es el oficio de
	-- ese NPC, no algo que se haga desde cualquier lado.
	NetworkBridge.Server.OnInvoke("TalentosResetear", function(player: Player, npcId: unknown): Types.Respuesta
		if not NpcManager.Cerca(player, npcId, "BorradorRecuerdos") then
			return NetworkBridge.Fail("NOT_ALLOWED")
		end
		return resetear(player)
	end)
end

return TalentoManager
