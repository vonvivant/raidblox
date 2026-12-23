--!strict
-- DebugStudio: comandos de prueba para la barra de comandos de Studio.
--
-- La barra de comandos tiene su propia copia de los módulos (un require desde
-- ahí crea OTRO DataManager, sin tu perfil). Por eso el juego expone un
-- BindableFunction en ServerStorage que ejecuta los comandos con los módulos
-- reales. Solo existe en Studio: en un servidor público no se crea.
--
-- Uso (barra de comandos, vista de Servidor):
--   game.ServerStorage.RaidBloxDebug:Invoke("AddGold", 500)
--   game.ServerStorage.RaidBloxDebug:Invoke("AddItem", "Madera", 150)
--   game.ServerStorage.RaidBloxDebug:Invoke("AddExperience", 1000)
--   game.ServerStorage.RaidBloxDebug:Invoke("Ver")              -- imprime tus datos
--   game.ServerStorage.RaidBloxDebug:Invoke("Npcs")             -- lista los NPC y dónde están
--   game.ServerStorage.RaidBloxDebug:Invoke("Ir", "Banquero")   -- te lleva a ese NPC
--   game.ServerStorage.RaidBloxDebug:Invoke("Ir", -30, 0, 32)   -- te lleva a esa posición
-- Cualquier función de DataManager que reciba (player, ...) sirve. Se aplica al
-- primer jugador; para otro: Invoke("@NombreDeUsuario", "AddGold", 500).
--
-- Simulador de cargas lentas (docs/combate.md, «Simulador de cargas lentas»):
--   Invoke("Carga", "26")                -- la próxima carga tarda 26 s (10, 26, 49, 51, 80, 95)
--   Invoke("Carga", "Tardia")            -- vuelve después del timeout lógico (30 s)
--   Invoke("Carga", "Colgada")           -- no vuelve hasta Invoke("Carga", "Liberar")
--   Invoke("Carga", "Excepcion")         -- la carga lanza un error controlado
--   Invoke("Carga", "Falla")             -- la carga falla sin llamar a Roblox
--   Invoke("Carga", "Retraso", 12, 2)    -- a mano: segundos y cuántas cargas
--   Invoke("Carga", "Forzar")            -- pide una reaparición forzada (dispara la carga)
--   Invoke("Carga", "Concurrentes")      -- dos pedidos a la vez: el segundo tiene que dar Ocupado
--   Invoke("Carga", "ColgarTodos")       -- Colgada para todos los jugadores (incidente de plataforma)
--   Invoke("Carga", "LiberarTodos")
--   Invoke("Carga", "Informe")           -- registro, máximo simultáneo y estado final
--   Invoke("Carga", "Diagnostico")       -- métricas e incidente del coordinador
--   Invoke("Carga", "Apagar")

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local AntiCheat = require(script.Parent.AntiCheat)
local DataManager = require(script.Parent.DataManager)
local Resurrecciones = require(script.Parent.Combate.Resurrecciones)
local SimuladorCargas = require(script.Parent.Pruebas.SimuladorCargas)

local DebugStudio = {}

-- NPC de servicio que hay en el mundo (los que dibuja el minimapa).
local function npcs(): { { Nombre: string, Posicion: Vector3 } }
	local lista: { { Nombre: string, Posicion: Vector3 } } = {}
	for _, parte in CollectionService:GetTagged("NpcServicio") do
		local modelo = parte:FindFirstAncestorOfClass("Model")
		if parte:IsA("BasePart") then
			local numero = parte:GetAttribute("Numero")
			local nombre = if modelo then modelo.Name else parte.Name
			table.insert(lista, {
				Nombre = if typeof(numero) == "number" then `#{numero} {nombre}` else nombre,
				Posicion = parte.Position,
			})
		end
	end
	table.sort(lista, function(a, b): boolean
		return a.Nombre < b.Nombre
	end)
	return lista
end

local function listarNpcs()
	local lista = npcs()
	print(`[Debug] {#lista} NPC de servicio:`)
	for _, npc in lista do
		print(
			`  {npc.Nombre}  ->  Invoke("Ir", {math.round(npc.Posicion.X)}, {math.round(npc.Posicion.Y)}, {math.round(
				npc.Posicion.Z
			)})`
		)
	end
end

-- Te lleva a una posición o al NPC cuyo nombre contenga ese texto.
local function ir(player: Player, a: unknown, b: unknown, c: unknown): boolean
	local personaje = player.Character
	local raiz = personaje and personaje:FindFirstChild("HumanoidRootPart")
	if not raiz or not raiz:IsA("BasePart") then
		warn("[Debug] No tenés personaje")
		return false
	end
	local destino: Vector3? = nil
	if typeof(a) == "number" and typeof(b) == "number" and typeof(c) == "number" then
		destino = Vector3.new(a, b, c)
	elseif typeof(a) == "string" then
		local buscado = string.lower(a)
		for _, npc in npcs() do
			if string.find(string.lower(npc.Nombre), buscado, 1, true) then
				-- Un paso adelante del NPC, no encima.
				destino = npc.Posicion + Vector3.new(0, 0, 4)
				print(`[Debug] Vas a {npc.Nombre}`)
				break
			end
		end
		if not destino then
			warn(`[Debug] No encontré un NPC que diga "{a}". Probá Invoke("Npcs")`)
			return false
		end
	else
		warn('[Debug] Usá Invoke("Ir", "nombre") o Invoke("Ir", x, y, z)')
		return false
	end
	-- Por `AntiCheat.Mover`: también en Studio el anti-cheat está mirando, y un
	-- "Ir" sin gracia devolvía al probador al punto de partida.
	return AntiCheat.Mover(player, CFrame.new((destino :: Vector3) + Vector3.new(0, 3, 0)))
end

-- Comandos del simulador de cargas (solo Studio: el simulador es nil fuera).
local function carga(player: Player, accion: unknown, a: unknown, b: unknown): any
	local sim = Resurrecciones.SimuladorCargas()
	if not sim or not RunService:IsStudio() then
		warn("[Debug] El simulador de cargas solo existe en Studio")
		return nil
	end
	local preajuste = if typeof(accion) == "string" then (SimuladorCargas.Preajustes :: any)[accion] else nil
	if preajuste then
		local ok, motivo = sim:Programar(player, preajuste.Modo, preajuste.Segundos, a or 1)
		print(`[Carga] {player.Name}: {accion} ->`, ok, motivo or "")
		return ok
	elseif typeof(accion) == "string" and SimuladorCargas.Modos[accion] then
		local ok, motivo = sim:Programar(player, accion, a, b)
		print(`[Carga] {player.Name}: {accion} {tostring(a)} s x{tostring(b or 1)} ->`, ok, motivo or "")
		return ok
	elseif accion == "Liberar" then
		return sim:Liberar(player)
	elseif accion == "Forzar" then
		local ok = Resurrecciones.Forzar(player)
		print(`[Carga] {player.Name}: Forzar ->`, ok)
		return ok
	elseif accion == "Concurrentes" then
		-- Dos pedidos seguidos sobre el mismo jugador mientras la primera carga
		-- está en vuelo: el segundo (y la voluntaria) tienen que dar Ocupado.
		sim:Programar(player, "Retraso", 10, 1)
		local coord = Resurrecciones.Coordinador()
		local ok1, m1 = coord:Forzar(player)
		local ok2, m2 = coord:Forzar(player)
		local ok3, m3 = coord:Voluntaria(player)
		print(`[Carga] Concurrentes: 1º {ok1} {m1 or ""} · 2º {ok2} {m2 or ""} · voluntaria {ok3} {m3 or ""}`)
		return { Primera = ok1, Segunda = ok2, SegundaMotivo = m2, Voluntaria = ok3, VoluntariaMotivo = m3 }
	elseif accion == "ColgarTodos" or accion == "LiberarTodos" then
		for _, p in Players:GetPlayers() do
			if accion == "ColgarTodos" then
				sim:Programar(p, "Colgada", 0, 1)
				Resurrecciones.Forzar(p)
			else
				sim:Liberar(p)
			end
		end
		return true
	elseif accion == "Informe" then
		local informe = sim:Informe(player)
		print(`[Carga] Informe de {player.Name}:`)
		for _, linea in informe.Lineas do
			print("  " .. linea)
		end
		return informe.MaxSimultaneas
	elseif accion == "Diagnostico" then
		local d = Resurrecciones.Diagnostico()
		print("[Carga] Estado:", d.Estado, "· Incidente:", d.Incidente)
		print("[Carga] Métricas:", HttpService:JSONEncode(d.Metricas))
		if d.UltimoIncidente then
			print("[Carga] Último incidente:", HttpService:JSONEncode(d.UltimoIncidente))
		end
		return d
	elseif accion == "Apagar" then
		sim:Apagar(nil)
		return true
	end
	warn('[Debug] Carga: usá "26", "Colgada", "Liberar", "Concurrentes", "Informe"... (docs/combate.md)')
	return nil
end

local function ejecutar(primero: unknown, ...: any): any
	local args = table.pack(...)
	local player = Players:GetPlayers()[1]
	local metodo = primero
	if typeof(primero) == "string" and string.sub(primero, 1, 1) == "@" then
		player = Players:FindFirstChild(string.sub(primero, 2)) :: Player?
		metodo = args[1]
		args = table.pack(select(2, ...))
	end
	if not player then
		warn("[Debug] No hay jugador")
		return nil
	end
	if metodo == "Npcs" then
		listarNpcs()
		return nil
	end
	if metodo == "Ir" then
		return ir(player, args[1], args[2], args[3])
	end
	if metodo == "Carga" then
		return carga(player, args[1], args[2], args[3])
	end
	if metodo == "Ver" then
		local datos = DataManager.GetData(player)
		print(`[Debug] Datos de {player.Name}:`, HttpService:JSONEncode(datos))
		return nil
	end
	local fn = if typeof(metodo) == "string" then (DataManager :: any)[metodo] else nil
	if typeof(fn) ~= "function" then
		warn(`[Debug] DataManager no tiene la función {tostring(metodo)}`)
		return nil
	end
	local resultado = fn(player, table.unpack(args, 1, args.n))
	print(`[Debug] {metodo} ->`, resultado)
	return resultado
end

function DebugStudio.Init()
	if not RunService:IsStudio() then
		return
	end
	local bindable = Instance.new("BindableFunction")
	bindable.Name = "RaidBloxDebug"
	bindable.OnInvoke = ejecutar
	bindable.Parent = ServerStorage
	print('[Debug] Comandos de Studio listos: game.ServerStorage.RaidBloxDebug:Invoke("AddGold", 500)')
end

return DebugStudio
