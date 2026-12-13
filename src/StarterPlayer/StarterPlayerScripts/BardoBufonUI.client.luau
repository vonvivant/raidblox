--!strict
-- BardoBufonUI: la interfaz complementaria del Bardo y Bufón
-- (docs/bardo-bufon.md §4.1). No duplica las barras: las 4 × 4 siguen en
-- CombatClient y su editor en BarrasManager.
--
--   · Panel del Bardo (solo su clase): qué hacen los Cantos (♪ defensa) y los
--     Bailes (✦ ataque), solo informativo: desde el hito L no hay posturas y
--     ambos se usan directo desde sus ranuras. Además, la escuela de su arma
--     según el SERVIDOR (`EscuelaBardo`) y la Danza de la Muerte en curso con
--     su botón de cancelar.
--   · Buffs del Bardo en la Party (para TODAS las clases): para uno mismo y
--     los de su grupo (atributo `GrupoId`), cada buff con nombre, quién lo dio
--     y lo que le queda (120 → 0), escudos por escuela con su reserva. Lo lee
--     del atributo `BardoEfectos` de cada personaje, que escribe el servidor;
--     el tiempo se cuenta con el reloj del servidor (GetServerTimeNow).
--   · Caos Absoluto (hito K.3): mientras el personaje propio tenga
--     `CaosBardoHasta` vigente (lo decide el servidor), los controles de
--     movimiento se INVIERTEN de verdad: se envuelve la `moveFunction` del
--     ControlModule de Roblox, por donde pasan teclado, stick del mando y
--     joystick táctil. No se tocan la cámara, el salto, las habilidades, las
--     pociones ni la navegación de interfaces. Al vencer, morir o cambiar de
--     personaje se restaura en el mismo cuadro. Las penalizaciones de combate
--     siguen siendo del servidor.
--   · Mando: R1 + → corta la Danza de la Muerte (acción de clase que manda
--     CombatClient). R1 + ↓ del Bardo no tiene acción asignada. Este script no
--     enlaza ningún botón del mando.
--
-- Nada de esto decide combate: es lectura de atributos del servidor y pedidos.
-- Estado: Implementado sin verificar en Studio.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BardoBufonConfig = require(ReplicatedStorage.Configs.BardoBufonConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local ControlCaos = require(ReplicatedStorage.Modules.ControlCaos)
local UIKit = require(ReplicatedStorage.Modules.UIKit)
local Hud = require(ReplicatedStorage.Modules.Hud)

local jugador = Players.LocalPlayer

local gui = UIKit.Gui("BardoBufonUI", 41)
Hud.Registrar(gui)

local ANCHO = 260

local NOMBRES: { [string]: string } = {}
local PILARES: { [string]: string } = {}
for _, h in BardoBufonConfig.Habilidades do
	NOMBRES[h.Id] = h.Nombre
	PILARES[h.Id] = BardoBufonConfig.Fichas[h.Id].Pilar
end
NOMBRES.EscudoFisico = "Escudo físico"
NOMBRES.EscudoMagico = "Escudo mágico"

local function esBardo(): boolean
	return jugador:GetAttribute("Clase") == "BardoBufon"
end

local function marco(nombre: string, alto: number, pos: UDim2): Frame
	local f = Instance.new("Frame")
	f.Name = nombre
	f.Size = UDim2.fromOffset(ANCHO, alto)
	f.Position = pos
	f.AnchorPoint = Vector2.new(1, 0)
	f.BackgroundColor3 = Color3.fromRGB(28, 22, 34)
	f.BackgroundTransparency = 0.2
	f.Parent = gui
	UIKit.Esquinas(f, 8)
	return f
end

------------------------------------------------------------------------
-- Panel del Bardo: pilares (informativo), arma y canal
------------------------------------------------------------------------

local panel = marco("PanelBardo", 128, UDim2.new(1, -12, 0.30, 0))
UIKit.Texto(panel, "Bardo y Bufón", UDim2.fromOffset(ANCHO - 12, 20), UDim2.fromOffset(6, 4))
-- Solo texto: no son botones ni cambian nada del personaje.
local cantos =
	UIKit.Texto(panel, "♪ Cantos: defensa y protección", UDim2.fromOffset(ANCHO - 12, 16), UDim2.fromOffset(6, 26))
cantos.TextColor3 = Color3.fromRGB(150, 185, 255)
local bailes =
	UIKit.Texto(panel, "✦ Bailes: ataque y potenciación", UDim2.fromOffset(ANCHO - 12, 16), UDim2.fromOffset(6, 43))
bailes.TextColor3 = Color3.fromRGB(255, 170, 130)
local nota = UIKit.Texto(
	panel,
	"Siempre disponibles: a vos y a toda tu Party, solo o en grupo.",
	UDim2.fromOffset(ANCHO - 12, 14),
	UDim2.fromOffset(6, 60)
)
nota.TextScaled = true
for _, x in { cantos, bailes, nota } do
	x.TextXAlignment = Enum.TextXAlignment.Left
end
local textoArma = UIKit.Texto(panel, "", UDim2.fromOffset(ANCHO - 12, 18), UDim2.fromOffset(6, 78))
local textoCanal = UIKit.Texto(panel, "", UDim2.fromOffset(160, 24), UDim2.fromOffset(6, 100))
-- Grande para el tacto; es lo único accionable del panel.
local botonCancelar =
	UIKit.Boton(panel, "Cancelar", UDim2.fromOffset(84, 26), UDim2.fromOffset(170, 99), Color3.fromRGB(110, 40, 40))
botonCancelar.Visible = false

botonCancelar.Activated:Connect(function()
	NetworkBridge.Client.Fire("AccionClase", "CancelarCanal")
end)

local function dibujarArma()
	local escuela = jugador:GetAttribute("EscuelaBardo")
	textoArma.Text = if escuela == "Fisico"
		then "Arma: daño FÍSICO (escala con Ataque)"
		elseif escuela == "Magico" then "Arma: daño MÁGICO (escala con Poder)"
		else "Arma: no sirve para el Bardo"
end

------------------------------------------------------------------------
-- Buffs del Bardo en la Party (todas las clases)
------------------------------------------------------------------------

local panelParty = marco("PartyBardo", 40, UDim2.new(1, -12, 0.30, 140))
UIKit.Texto(panelParty, "Cantos y Bailes en la Party", UDim2.fromOffset(ANCHO - 12, 18), UDim2.fromOffset(6, 2))
local cuerpoParty = UIKit.Texto(panelParty, "", UDim2.fromOffset(ANCHO - 12, 20), UDim2.fromOffset(6, 20))
cuerpoParty.TextXAlignment = Enum.TextXAlignment.Left
cuerpoParty.TextYAlignment = Enum.TextYAlignment.Top
cuerpoParty.TextWrapped = true

local function nombreDe(userId: number?): string
	if not userId then
		return "?"
	end
	local p = Players:GetPlayerByUserId(userId)
	return if p then p.DisplayName else "un Bardo"
end

-- Miembros visibles: uno mismo y los de su grupo (atributo del servidor).
local function miembros(): { Player }
	local lista: { Player } = { jugador }
	local grupo = jugador:GetAttribute("GrupoId")
	if grupo ~= nil then
		for _, p in Players:GetPlayers() do
			if p ~= jugador and p:GetAttribute("GrupoId") == grupo then
				table.insert(lista, p)
			end
		end
	end
	return lista
end

-- "Id|Hasta|Fuente|Valor;…" → líneas legibles con lo que queda.
local function lineasDe(texto: string, t: number): { string }
	local salida: { string } = {}
	for parte in string.gmatch(texto, "[^;]+") do
		local id, hasta, fuente, valor = string.match(parte, "^([%w]+)|([%d%.]+)|(%d+)|(%-?%d+)$")
		local h = tonumber(hasta)
		if id and h and h > t then
			local resta = math.ceil(h - t)
			local v = tonumber(valor) or 0
			local nombre = NOMBRES[id] or id
			if v > 0 then
				table.insert(salida, `  {nombre} {v} · {resta} s · de {nombreDe(tonumber(fuente))}`)
			elseif v == 0 then
				local pilar = PILARES[id]
				local marca = if pilar == "Canto" then "♪" elseif pilar == "Baile" then "✦" else "·"
				table.insert(salida, `  {marca} {nombre} · {resta} s · de {nombreDe(tonumber(fuente))}`)
			end
			-- v < 0: debuffs del Bufón; los muestra el marco de objetivo.
		end
	end
	table.sort(salida)
	return salida
end

local function dibujarParty(t: number)
	local lineas: { string } = {}
	for _, p in miembros() do
		local personaje = p.Character
		local texto = personaje and personaje:GetAttribute("BardoEfectos")
		if typeof(texto) == "string" and texto ~= "" then
			local propias = lineasDe(texto, t)
			if #propias > 0 then
				table.insert(lineas, if p == jugador then "Vos:" else `{p.DisplayName}:`)
				for _, l in propias do
					table.insert(lineas, l)
				end
			end
		end
	end
	panelParty.Visible = #lineas > 0
	cuerpoParty.Text = table.concat(lineas, "\n")
	local alto = 22 + 15 * #lineas
	cuerpoParty.Size = UDim2.fromOffset(ANCHO - 12, alto - 20)
	panelParty.Size = UDim2.fromOffset(ANCHO, alto + 4)
end

------------------------------------------------------------------------
-- Caos Absoluto: inversión real del movimiento (hito K.3) y aviso
------------------------------------------------------------------------

local mareo = Instance.new("Frame")
mareo.Name = "MareoCaos"
mareo.Size = UDim2.fromScale(1, 1)
mareo.BackgroundColor3 = Color3.fromRGB(150, 40, 180)
mareo.BackgroundTransparency = 0.85
mareo.Visible = false
mareo.Parent = gui
mareo.Active = false -- no captura toques ni clics: la interfaz sigue usable
local textoMareo =
	UIKit.Texto(mareo, "¡Caos! Controles invertidos", UDim2.fromOffset(320, 30), UDim2.new(0.5, -160, 0.2, 0))

-- El ControlModule del PlayerModule estándar. Si el juego no lo tuviera (o
-- lo reemplazara por uno sin `moveFunction`), no hay inversión: queda el aviso
-- y las penalizaciones del servidor (limitación declarada en la doc).
local controles: any = nil
local function obtenerControles(): any
	if controles then
		return controles
	end
	local ok, resultado = pcall(function(): any
		local scripts = jugador:FindFirstChild("PlayerScripts")
		local modulo = scripts and scripts:FindFirstChild("PlayerModule")
		if modulo and modulo:IsA("ModuleScript") then
			return (require :: any)(modulo):GetControls()
		end
		return nil
	end)
	controles = if ok then resultado else nil
	return controles
end

local moveOriginal: any = nil
local moveInvertido: any = nil
local invertido = false

local function activarInversion(): boolean
	if moveOriginal then
		return true
	end
	local cm = obtenerControles()
	local original = cm and cm.moveFunction
	if typeof(original) ~= "function" then
		return false
	end
	moveOriginal = original
	moveInvertido = function(p: Player, v: Vector3, relativo: boolean)
		original(p, ControlCaos.InvertirVector(v), relativo)
	end
	cm.moveFunction = moveInvertido
	return true
end

local function restaurarInversion()
	-- Solo se restaura si la función puesta sigue siendo la nuestra: no se pisa
	-- lo que otro sistema haya cambiado entre medio.
	if moveOriginal and controles and controles.moveFunction == moveInvertido then
		controles.moveFunction = moveOriginal
	end
	moveOriginal = nil
	moveInvertido = nil
end

-- Hasta cuándo dura (cacheado: el atributo del servidor en el personaje).
local caosHasta: unknown = nil
local conexionesCaos: { RBXScriptConnection } = {}

-- Si el ControlModule no estaba listo, se reintenta como mucho una vez por
-- segundo mientras dure el Caos (revisión del hito K).
local proximoIntento = 0

local function actualizarCaos(t: number)
	local activo = ControlCaos.Activo(caosHasta, t)
	local accion = ControlCaos.Transicion(invertido, activo)
	if accion == "Activar" then
		invertido = true
		local ok = activarInversion()
		textoMareo.Text = if ok then "¡Caos! Controles invertidos" else "¡Caos! Lento y sin defensa"
		proximoIntento = if ok then math.huge else os.clock() + 1
	elseif accion == "Restaurar" then
		restaurarInversion()
		invertido = false
		-- La marca ya venció: el bucle por cuadro se apaga hasta la próxima.
		caosHasta = nil
	elseif activo and not moveOriginal and os.clock() >= proximoIntento then
		local ok = activarInversion()
		textoMareo.Text = if ok then "¡Caos! Controles invertidos" else "¡Caos! Lento y sin defensa"
		proximoIntento = if ok then math.huge else os.clock() + 1
	end
	mareo.Visible = activo
end

local function seguirPersonaje(personaje: Model?)
	for _, c in conexionesCaos do
		c:Disconnect()
	end
	table.clear(conexionesCaos)
	-- Personaje nuevo (o ninguno): nada del anterior sigue.
	caosHasta = nil
	actualizarCaos(Workspace:GetServerTimeNow())
	if not personaje then
		return
	end
	caosHasta = personaje:GetAttribute("CaosBardoHasta")
	table.insert(
		conexionesCaos,
		personaje:GetAttributeChangedSignal("CaosBardoHasta"):Connect(function()
			caosHasta = personaje:GetAttribute("CaosBardoHasta")
			actualizarCaos(Workspace:GetServerTimeNow())
		end)
	)
	-- El Humanoid puede llegar después del personaje: se espera un poco. (Si
	-- no llega, igual alcanza: el servidor borra la marca al morir y
	-- CharacterRemoving la borra acá.)
	task.spawn(function()
		local humanoid = personaje:WaitForChild("Humanoid", 5)
		if humanoid and humanoid:IsA("Humanoid") and jugador.Character == personaje then
			table.insert(
				conexionesCaos,
				humanoid.Died:Connect(function()
					caosHasta = nil
					actualizarCaos(Workspace:GetServerTimeNow())
				end)
			)
		end
	end)
end

jugador.CharacterAdded:Connect(seguirPersonaje)
jugador.CharacterRemoving:Connect(function()
	seguirPersonaje(nil)
end)
seguirPersonaje(jugador.Character)

-- Cada cuadro (comparar dos números): al vencer, el movimiento vuelve en el
-- mismo cuadro, sin esperar al refresco de 0,25 s de los paneles.
RunService.Heartbeat:Connect(function()
	if invertido or caosHasta ~= nil then
		actualizarCaos(Workspace:GetServerTimeNow())
	end
end)

------------------------------------------------------------------------
-- Refresco
------------------------------------------------------------------------

local function refrescar()
	local bardo = esBardo()
	panel.Visible = bardo
	dibujarArma()
end

local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	acumulado += dt
	if acumulado < 0.25 then
		return
	end
	acumulado = 0
	local t = Workspace:GetServerTimeNow()
	dibujarParty(t)
	local personaje = jugador.Character
	local canal = personaje and personaje:GetAttribute("CanalBardo")
	if typeof(canal) == "number" and canal > t then
		textoCanal.Text = `Danza de la Muerte: {math.ceil(canal - t)} s`
		botonCancelar.Visible = true
	else
		textoCanal.Text = ""
		botonCancelar.Visible = false
	end
end)

jugador:GetAttributeChangedSignal("Clase"):Connect(refrescar)
jugador:GetAttributeChangedSignal("EscuelaBardo"):Connect(dibujarArma)
refrescar()
