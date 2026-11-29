--!strict
-- Autodiagnóstico de arranque.
--
-- Hay una clase de falla que ni el tipado ni las pruebas de reglas puras pueden
-- ver, y que ya rompió el juego dos veces: **un sistema que no se enganchó**.
-- El `Init` tira error, el `pcall` de `Main.server` lo contiene para que no se
-- lleve puestos a los demás, y lo que ese sistema tenía que conectar queda sin
-- conectar. Del lado del jugador se ve como "apreté y no pasó nada": el nodo
-- muestra la E y no da nada, el botón no responde, el NPC no hace su oficio.
--
-- Esto corre al final del arranque y revisa lo que solo se puede revisar con un
-- servidor andando: que cada remote que el cliente puede disparar tenga quién lo
-- atienda, que cada cosa etiquetada en el mundo esté realmente preparada, y que
-- cada arquetipo de NPC que promete una acción la tenga registrada.
--
-- No arregla nada ni frena el arranque: deja un informe. La idea es que, cuando
-- algo no funcione en Studio, la primera pregunta ("¿esto llegó a engancharse?")
-- ya esté contestada en el log antes de empezar a reproducir el problema.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local ProfesionesConfig = require(ReplicatedStorage.Configs.ProfesionesConfig)
local NpcManager = require(script.Parent.NpcManager)

local Autodiagnostico = {}

export type Problema = {
	Que: string, -- qué está mal, en una línea
	Donde: string, -- dónde mirar
}

-- Cada nodo etiquetado tiene que tener su ProximityPrompt y un atributo `Nodo`
-- que exista en la config. Un nodo con la etiqueta y sin cartel es un nodo que
-- se ve y no se puede recolectar; uno con un atributo que no está en la config
-- es un nodo que el sistema ignoró al preparar el mundo.
local function revisarNodos(): { Problema }
	local problemas: { Problema } = {}
	for _, objeto in CollectionService:GetTagged("NodoRecoleccion") do
		if not objeto:IsA("BasePart") then
			table.insert(problemas, {
				Que = "tiene la etiqueta de nodo pero no es una Part",
				Donde = objeto:GetFullName(),
			})
			continue
		end
		local id = objeto:GetAttribute("Nodo")
		if typeof(id) ~= "string" or not ProfesionesConfig.Nodos[id :: string] then
			table.insert(problemas, {
				Que = `su atributo Nodo ({tostring(id)}) no está en ProfesionesConfig.Nodos`,
				Donde = objeto:GetFullName(),
			})
		elseif not objeto:FindFirstChildOfClass("ProximityPrompt") then
			table.insert(problemas, {
				Que = "es un nodo sin ProximityPrompt: se ve pero no se puede recolectar",
				Donde = objeto:GetFullName(),
			})
		end
	end
	return problemas
end

-- Un arquetipo que promete un servicio y no lo tiene registrado es un NPC que va
-- a decir que no puede hacer su propio oficio. Quién falta lo sabe NpcManager,
-- que es el que lleva el registro.
--
-- Esto **tiene** que revisarse en runtime y no con una regla estática: diez de
-- las acciones se registran con nombres armados (`Arena{modo}`,
-- `ComprarMontura{id}`, `Juego{id}`...), así que un grep del código las vería
-- como faltantes y reportaría diez falsos positivos. Acá se pregunta al registro
-- de verdad, ya poblado.
local function revisarNpcs(): { Problema }
	local problemas: { Problema } = {}
	for _, falta in NpcManager.SinRegistrar() do
		table.insert(problemas, {
			Que = falta,
			Donde = "el sistema que lo registra no arrancó (mirá su error más arriba)",
		})
	end
	return problemas
end

-- Etiquetas que algún sistema necesita encontrar en el mundo. Con el contenido
-- de prueba activo, que una esté vacía casi siempre significa que el sistema que
-- la crea no arrancó.
local ETIQUETAS_ESPERADAS = {
	"NodoRecoleccion",
	"EstacionCrafteo",
	"NpcArquetipo",
	"PiedraTeleport",
}

local function revisarEtiquetas(): { Problema }
	local problemas: { Problema } = {}
	for _, tag in ETIQUETAS_ESPERADAS do
		if #CollectionService:GetTagged(tag) == 0 then
			table.insert(problemas, {
				Que = `no hay ningún objeto con la etiqueta {tag}`,
				Donde = "¿arrancó el sistema que los crea? ¿está el mapa cargado?",
			})
		end
	end
	return problemas
end

local function revisarRemotes(): { Problema }
	local problemas: { Problema } = {}
	for _, nombre in NetworkBridge.Server.SinAtender() do
		table.insert(problemas, {
			Que = `el remote {nombre} no tiene handler: el cliente lo dispara y no pasa nada`,
			Donde = "el sistema que lo atiende no llegó a registrarlo (mirá su error más arriba)",
		})
	end
	return problemas
end

-- Corre todas las revisiones y deja el informe en la consola del servidor.
-- `conMundo` en false saltea las que necesitan contenido en el mundo, para
-- cuando el mapa real todavía no está puesto.
function Autodiagnostico.Correr(conMundo: boolean)
	local problemas: { Problema } = {}
	local revisiones = { revisarRemotes, revisarNpcs }
	if conMundo then
		table.insert(revisiones, revisarNodos)
		table.insert(revisiones, revisarEtiquetas)
	end
	for _, revision in revisiones do
		-- Una revisión que falle no puede tapar a las demás: el autodiagnóstico
		-- es lo último que debería dejar de funcionar.
		local ok, resultado = pcall(revision)
		if ok then
			for _, problema in resultado :: { Problema } do
				table.insert(problemas, problema)
			end
		else
			table.insert(problemas, {
				Que = `una revisión del autodiagnóstico falló: {resultado}`,
				Donde = "Autodiagnostico.luau",
			})
		end
	end

	if #problemas == 0 then
		print("[Autodiagnostico] Todo enganchado: remotes, NPC y mundo.")
		return
	end
	warn(`[Autodiagnostico] {#problemas} cosa(s) quedaron sin enganchar:`)
	for _, problema in problemas do
		warn(`[Autodiagnostico]   • {problema.Que}  →  {problema.Donde}`)
	end
end

return Autodiagnostico
