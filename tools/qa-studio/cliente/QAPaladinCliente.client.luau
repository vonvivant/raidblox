--!nonstrict
-- (--!nonstrict a propósito: es una herramienta de QA fuera de src/, que lee
-- la interfaz y los remotes sin sus tipos; el juego sigue en --!strict.)
-- Cliente de QA del Paladín (solo en el place de tools/qa-studio). Ejecuta lo
-- que pide el servidor de QA por los remotes REALES del juego (NetworkBridge):
-- elegir clase, equipar, usar habilidades; y lee la interfaz (PaladinUI).
-- Si no aparece QAOrden (partida normal), no hace nada.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
	return
end
local orden = ReplicatedStorage:WaitForChild("QAOrden", 60)
local respuesta = ReplicatedStorage:WaitForChild("QARespuesta", 60)
if not orden or not respuesta then
	return
end

local NetworkBridge = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("NetworkBridge"))
local jugador = Players.LocalPlayer
local DORADO = Color3.fromRGB(255, 210, 90)

local acciones = {}

-- Notificaciones de error del servidor (los motivos de rechazo).
local recibidos: { string } = {}
NetworkBridge.Client.OnEvent("Notificacion", function(texto, tipo)
	print(`[QA] CLIENTE|aviso|{tostring(texto)}|{tostring(tipo)}`)
	if typeof(texto) == "string" and tipo ~= "Info" and #recibidos < 20 then
		table.insert(recibidos, texto)
	end
end)

-- Recolección (25/12): qué carteles (ProximityPrompt) le muestra Roblox al
-- jugador de verdad. Se anotan desde que arranca el cliente.
local ProximityPromptService = game:GetService("ProximityPromptService")
local promptsVistos: { [ProximityPrompt]: boolean } = {}
ProximityPromptService.PromptShown:Connect(function(prompt)
	promptsVistos[prompt] = true
end)
ProximityPromptService.PromptHidden:Connect(function(prompt)
	promptsVistos[prompt] = nil
end)
function acciones.Prompts(nombre: string?)
	local lista = {}
	for prompt in promptsVistos do
		local padre = prompt.Parent
		table.insert(lista, `{if padre then padre.Name else "?"}:{prompt.ActionText}`)
	end
	local cercanos = {}
	local raiz = jugador.Character and jugador.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	for _, d in workspace:GetDescendants() do
		if d:IsA("ProximityPrompt") and d.Parent and d.Parent:IsA("BasePart") and raiz then
			local dist = (d.Parent.Position - raiz.Position).Magnitude
			if dist < 15 then
				table.insert(
					cercanos,
					`{d.Parent.Name} a {math.floor(dist)} (Enabled {d.Enabled}, max {d.MaxActivationDistance}, estilo {d.Style.Name}, tecla {d.KeyboardKeyCode.Name})`
				)
			end
		end
	end
	local copias = {}
	if typeof(nombre) == "string" then
		for _, d in workspace:GetDescendants() do
			if d.Name == nombre and d:IsA("BasePart") then
				local pp = d:FindFirstChildOfClass("ProximityPrompt")
				table.insert(copias, `{math.floor(d.Position.X)},{math.floor(d.Position.Y)},{math.floor(d.Position.Z)} cartel {pp ~= nil}`)
			end
		end
	end
	return {
		Raiz = if raiz then `{math.floor(raiz.Position.X)},{math.floor(raiz.Position.Y)},{math.floor(raiz.Position.Z)}` else "-",
		Streaming = workspace.StreamingEnabled,
		Copias = table.concat(copias, " | "),
		Servicio = ProximityPromptService.Enabled,
		MaxVisibles = ProximityPromptService.MaxPromptsVisible,
		Vistos = table.concat(lista, ", "),
		Cercanos = table.concat(cercanos, "; "),
	}
end

-- Mantiene la E del cartel más cercano a `pos` (como un jugador): lo que
-- llega al servidor es el Triggered de Roblox, no un remote de QA.
function acciones.Mantener(pos: Vector3, segundos: number)
	local mejor: ProximityPrompt? = nil
	local dMejor = math.huge
	for _, d in workspace:GetDescendants() do
		if d:IsA("ProximityPrompt") and d.Parent and d.Parent:IsA("BasePart") then
			local dist = (d.Parent.Position - pos).Magnitude
			if dist < dMejor then
				mejor, dMejor = d, dist
			end
		end
	end
	if not mejor or dMejor > 2 then
		return { Error = "no hay cartel en ese nodo" }
	end
	local pp = mejor :: ProximityPrompt
	pp:InputHoldBegin()
	task.wait(segundos)
	pp:InputHoldEnd()
	task.wait(0.5)
	return { Ok = true, Nombre = pp.ObjectText, Enabled = pp.Enabled }
end

function acciones.Avisos()
	local lista = recibidos
	recibidos = {}
	return { Lista = lista }
end

-- Arcanista (22/12): caminar DE VERDAD con el personaje (MoveTo del propio
-- cliente, el que tiene la física) ida y vuelta entre dos puntos, `segundos`.
function acciones.Caminar(segundos, largo)
	local personaje = jugador.Character
	local h = personaje and personaje:FindFirstChildOfClass("Humanoid")
	local raiz = personaje and personaje:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not h or not raiz then
		return { Error = "sin personaje" }
	end
	local origen = raiz.Position
	local fin = origen + raiz.CFrame.LookVector * (largo or 24)
	local t0 = os.clock()
	local hacia = fin
	while os.clock() - t0 < segundos do
		h:MoveTo(hacia)
		task.wait(0.2)
		if (raiz.Position - hacia).Magnitude < 3 then
			hacia = if hacia == fin then origen else fin
		end
	end
	h:MoveTo(raiz.Position)
	return { Recorrido = (raiz.Position - origen).Magnitude }
end

function acciones.Hola()
	return { Hola = true }
end

function acciones.ElegirClase(clase)
	return NetworkBridge.Client.Invoke("ElegirClase", clase)
end

function acciones.Equipar(uid, ranura)
	return NetworkBridge.Client.Invoke("EquiparItem", uid, ranura)
end

-- VFX (25/12): cámara fija para las capturas. `desde` nil la devuelve al jugador.
function acciones.Camara(desde: Vector3?, mirar: Vector3?)
	local cam = workspace.CurrentCamera
	if not cam then
		return { Ok = false }
	end
	if desde and mirar then
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.lookAt(desde, mirar)
	else
		cam.CameraType = Enum.CameraType.Custom
	end
	return { Ok = true }
end

-- VFX (25/12): cuántas piezas creó el cliente desde la consulta anterior
-- (los efectos cortos ya no están cuando se pregunta).
local vfxCreadas: { [string]: number } = { Piezas = 0, Emisores = 0, Luces = 0, Haces = 0 }
local function vigilarVfx(f: Instance)
	f.DescendantAdded:Connect(function(d: Instance)
		if d:IsA("BasePart") then
			vfxCreadas.Piezas += 1
		elseif d:IsA("ParticleEmitter") then
			vfxCreadas.Emisores += 1
		elseif d:IsA("PointLight") then
			vfxCreadas.Luces += 1
		elseif d:IsA("Beam") or d:IsA("Trail") then
			vfxCreadas.Haces += 1
		end
	end)
end
local vfxAcciones: { string } = {}
NetworkBridge.Client.OnEvent("CombateEvento", function(tipo: any, _modelo: any, valor: any)
	if (tipo == "Accion" or tipo == "Casteo") and typeof(valor) == "string" and #vfxAcciones < 6 then
		table.insert(vfxAcciones, `{tipo}:{valor}`)
	end
end)
if workspace:FindFirstChild("VfxLocal") then
	vigilarVfx(workspace.VfxLocal)
end
workspace.ChildAdded:Connect(function(h: Instance)
	if h.Name == "VfxLocal" then
		vigilarVfx(h)
	end
end)

-- VFX (25/12): cuánto dibujó el cliente ahora mismo (evidencia de que el
-- efecto existe), lo creado desde la consulta anterior y cuántas piezas del
-- servidor ocultó.
-- Efectos en las manos del personaje propio (Mago Elemental): cuántos
-- adjuntos y emisores encendidos hay ahora.
function acciones.VfxManos()
	local personaje = jugador.Character
	local adjuntos, emisores, estelas = 0, 0, 0
	if personaje then
		for _, d in personaje:GetDescendants() do
			if d:IsA("Attachment") and d.Name == "VfxMano" then
				adjuntos += 1
				for _, e in d:GetChildren() do
					if e:IsA("ParticleEmitter") and e.Enabled then
						emisores += 1
					end
				end
			elseif d:IsA("Trail") then
				estelas += 1
			end
		end
	end
	return { Adjuntos = adjuntos, Emisores = emisores, Estelas = estelas }
end

-- Barra de casteo sobre la cabeza propia: estado, llenado y textos.
function acciones.BarraCasteo()
	local pg = jugador:FindFirstChildOfClass("PlayerGui")
	local personaje = jugador.Character
	if not pg or not personaje then
		return { Existe = false }
	end
	for _, g in pg:GetChildren() do
		if g:IsA("BillboardGui") and g.Name == "BarraCasteo" and g.Adornee and g.Adornee:IsDescendantOf(personaje) then
			local relleno = g:FindFirstChild("Relleno", true)
			local nombre = g:FindFirstChild("Nombre", true)
			local tiempo = g:FindFirstChild("Tiempo", true)
			return {
				Existe = true,
				Estado = g:GetAttribute("Estado"),
				Progreso = if relleno and relleno:IsA("Frame") then relleno.Size.X.Scale else -1,
				Nombre = if nombre and nombre:IsA("TextLabel") then nombre.Text else "",
				Tiempo = if tiempo and tiempo:IsA("TextLabel") then tiempo.Text else "",
				Ancla = g.Adornee.Name,
				Altura = g.StudsOffsetWorldSpace.Y,
			}
		end
	end
	return { Existe = false }
end

-- Ventana de buffs recibidos: cuántos íconos hay, cuántos son del Profeta
-- (con glifo) y los tiempos que muestran.
function acciones.BuffsRecibidos()
	local pg = jugador:FindFirstChildOfClass("PlayerGui")
	local gui = pg and pg:FindFirstChild("BuffsRecibidos")
	local marco = gui and gui:FindFirstChild("BuffsRecibidos")
	local grilla = marco and marco:FindFirstChild("Grilla")
	if not (marco and grilla and marco:IsA("Frame")) then
		return { Existe = false }
	end
	local total, conGlifo = 0, 0
	local tiempos = {}
	for _, b in grilla:GetChildren() do
		if b.Name == "Buff" then
			total += 1
			local icono = b:FindFirstChild("Icono", true)
			if icono and (icono:GetAttribute("Fuente") == "Pixeles" or icono:FindFirstChild("Glifo")) then
				conGlifo += 1
			end
			local t = b:FindFirstChild("Tiempo")
			if t and t:IsA("TextLabel") then
				table.insert(tiempos, t.Text)
			end
		end
	end
	return { Existe = true, Visible = marco.Visible, Total = total, ConGlifo = conGlifo, Tiempos = table.concat(tiempos, ",") }
end

-- Íconos en las tarjetas de las barras y en la ventana K.
function acciones.IconosTarjetas()
	local pg = jugador:FindFirstChildOfClass("PlayerGui")
	local n, pixeles = 0, 0
	if pg then
		for _, d in pg:GetDescendants() do
			if d.Name == "Icono" and d:GetAttribute("Fuente") ~= nil then
				n += 1
				if d:GetAttribute("Fuente") == "Pixeles" then
					pixeles += 1
				end
			end
		end
	end
	return { Iconos = n, Pixeles = pixeles }
end

function acciones.VfxConteo()
	local creadas: { [string]: any } = table.clone(vfxCreadas)
	creadas.Eventos = table.concat(vfxAcciones, ",")
	table.clear(vfxAcciones)
	for k in vfxCreadas do
		vfxCreadas[k] = 0
	end
	local carpeta = workspace:FindFirstChild("VfxLocal")
	local piezas, emisores, luces, haces = 0, 0, 0, 0
	if carpeta then
		for _, d in carpeta:GetDescendants() do
			if d:IsA("BasePart") then
				piezas += 1
			elseif d:IsA("ParticleEmitter") then
				emisores += 1
			elseif d:IsA("PointLight") then
				luces += 1
			elseif d:IsA("Beam") or d:IsA("Trail") then
				haces += 1
			end
		end
	end
	local ocultas = 0
	for _, nombre in { "EfectosElementales", "ZonasCombate" } do
		local f = workspace:FindFirstChild(nombre)
		if f then
			for _, d in f:GetDescendants() do
				if d:IsA("BasePart") and d.LocalTransparencyModifier >= 1 then
					ocultas += 1
				end
			end
		end
	end
	return { Piezas = piezas, Emisores = emisores, Luces = luces, Haces = haces, Ocultas = ocultas, Creadas = creadas }
end

-- Gemas y joyería (25/12): fabricar una receta por el remote real.
function acciones.Craftear(recetaId)
	return NetworkBridge.Client.Invoke("CraftearIniciar", recetaId)
end

-- Ranuras de equipo que dibujó la Mochila (botones con el atributo SlotEquipo).
function acciones.RanurasMochila()
	local pg = jugador:WaitForChild("PlayerGui")
	local gui = pg:FindFirstChild("InventarioUI")
	local nombres = {}
	if gui then
		for _, d in gui:GetDescendants() do
			if d:IsA("GuiButton") and typeof(d:GetAttribute("SlotEquipo")) == "string" then
				table.insert(nombres, d:GetAttribute("SlotEquipo"))
			end
		end
	end
	return { Cantidad = #nombres, Nombres = table.concat(nombres, ",") }
end

function acciones.Usar(indice, objetivo, punto, caido)
	NetworkBridge.Client.Fire("UsarHabilidad", indice, objetivo, punto, caido)
	return { Enviado = true }
end

function acciones.CaidaEnParty()
	local gui = jugador:WaitForChild("PlayerGui"):FindFirstChild("GrupoUI")
	local marcos = gui and gui:FindFirstChild("MarcosGrupo", true)
	if marcos then
		for _, texto in marcos:GetDescendants() do
			if texto:IsA("TextLabel") and string.match(texto.Text, "^Caído · %d+ s$") then
				return { Visible = true }
			end
		end
	end
	return { Visible = false }
end

function acciones.UI()
	local gui = jugador:WaitForChild("PlayerGui"):FindFirstChild("PaladinUI")
	local marco = gui and gui:FindFirstChild("CargasFe", true)
	if not marco then
		return { Visible = false, Segmentos = 0, Encendidos = 0, Error = "no hay PaladinUI.CargasFe" }
	end
	local segmentos, encendidos = 0, 0
	for _, s in marco:GetChildren() do
		if s:IsA("Frame") and string.match(s.Name, "^Carga%d+$") then
			segmentos += 1
			if s.BackgroundColor3 == DORADO then
				encendidos += 1
			end
		end
	end
	return { Visible = marco.Visible and gui.Enabled, Segmentos = segmentos, Encendidos = encendidos }
end

-- Facciones (19/12): lo que ve el cliente de su facción.
function acciones.ElegirBando(bando)
	return NetworkBridge.Client.Invoke("BandoElegir", bando)
end

function acciones.Faccion()
	local aura = workspace:FindFirstChild("AurasBando")
	local modelo = aura and aura:FindFirstChild(`Aura_{jugador.UserId}`)
	local color: Color3? = nil
	if modelo then
		for _, t in modelo:GetChildren() do
			if t:IsA("BasePart") and t.Transparency < 1 then
				color = t.Color
				break
			end
		end
	end
	local personaje = jugador.Character
	local humanoid = personaje and personaje:FindFirstChildOfClass("Humanoid")
	return {
		Bando = jugador:GetAttribute("Bando"),
		Equipo = if jugador.Team then jugador.Team.Name else nil,
		Aura = if color then { math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5) } else nil,
		Nombre = if humanoid then humanoid.DisplayName else nil,
	}
end

-- Intenta fabricar Fe del lado del cliente: el atributo no replica al servidor.
function acciones.FalsificarFe()
	jugador:SetAttribute("FeCargas", 99)
	local leido = jugador:GetAttribute("FeCargas")
	return { Leido = leido }
end

-- Geómetra (20/12): una acción de clase por el remote real y lo que muestra
-- el panel GeometraUI.
function acciones.Accion(nombre, dato)
	NetworkBridge.Client.Fire("AccionClase", nombre, dato)
	return { Enviado = true }
end

function acciones.GeoUI()
	local gui = jugador:WaitForChild("PlayerGui"):FindFirstChild("GeometraUI")
	local panel = gui and gui:FindFirstChild("PanelGeometra", true)
	if not panel then
		return { Visible = false, Error = "no hay GeometraUI.PanelGeometra" }
	end
	local textos = {}
	for _, t in panel:GetDescendants() do
		if t:IsA("TextLabel") and t.Text ~= "" then
			table.insert(textos, t.Text)
		end
	end
	return { Visible = panel.Visible, Textos = table.concat(textos, " / ") }
end

-- Gestor de ventanas (20/12): pruebas sobre las ventanas REALES del juego
-- por la API de QA de VentanaManager (el mismo camino que el puntero:
-- empezar, mover por eventos, soltar o cancelar). Devuelve hallazgos y datos.
local VentanaManager = require(ReplicatedStorage.Modules.VentanaManager)
local InterfazModal = require(ReplicatedStorage.Modules.InterfazModal)

local GUI_DE = {
	Habilidades = "HabilidadesUI",
	Inventario = "InventarioUI",
	Personaje = "PersonajeUI",
	Talentos = "TalentosUI",
	Misiones = "MisionesUI",
	MapaMundo = "MapaMundoUI",
	Comercio = "ComercioUI",
	Crafteo = "CrafteoUI",
	Subastas = "SubastaUI",
	Chatdevoz = "VozUI", -- id: IdDeTitulo("Chat de voz")
}

local function marcoDe(id)
	local gui = jugador.PlayerGui:FindFirstChild(GUI_DE[id] or "")
	if not gui then
		return nil
	end
	for _, d in gui:GetChildren() do
		if d:IsA("GuiObject") and d:FindFirstChild("BordeBD") then
			return d
		end
	end
	return nil
end

local function estado(id)
	for _, e in VentanaManager.Estado() do
		if e.Id == id then
			return e
		end
	end
	return nil
end

local function dentro(e)
	local g, a = e.Geo, e.Area
	return g ~= nil and g.X >= -0.5 and g.Y >= -0.5 and g.X + g.W <= a.W + 0.5 and g.Y + g.H <= a.H + 0.5
end

function acciones.VentanasLista()
	local ids = {}
	local zonasMal = {}
	for _, e in VentanaManager.Estado() do
		table.insert(ids, e.Id)
		if e.Zonas ~= 8 then
			table.insert(zonasMal, e.Id)
		end
	end
	return { Ids = table.concat(ids, ","), Total = #ids, ZonasMal = table.concat(zonasMal, ",") }
end

-- Abre una ventana, la lleva a cada borde y esquina, la redimensiona desde
-- los ocho bordes, la maximiza y restaura, la cierra y la reabre tres veces.
function acciones.VentanaRecorrido(id)
	local marco = marcoDe(id)
	if not marco then
		return { Error = "no encontré la ventana " .. id }
	end
	local fallas = {}
	marco.Visible = true
	task.wait(0.1)
	local e = estado(id)
	if not e or not dentro(e) then
		table.insert(fallas, "abierta afuera")
	end
	local conexiones0 = e and e.Conexiones
	for _, m in { { -9000, 0 }, { 9000, 0 }, { 0, -9000 }, { 0, 9000 }, { -9000, -9000 }, { 9000, 9000 } } do
		VentanaManager.Simular(id, "Mover", m[1], m[2], 12, "Soltar")
		e = estado(id)
		if not dentro(e) then
			table.insert(fallas, `mover {m[1]},{m[2]} la sacó`)
		end
	end
	for _, b in { "I", "D", "A", "B", "AI", "AD", "BI", "BD" } do
		VentanaManager.Simular(id, b, -9000, -9000, 8, "Soltar")
		e = estado(id)
		if not dentro(e) then
			table.insert(fallas, `borde {b} (achicar) la sacó`)
		end
		VentanaManager.Simular(id, b, 9000, 9000, 8, "Soltar")
		e = estado(id)
		if not dentro(e) then
			table.insert(fallas, `borde {b} (agrandar) la sacó`)
		end
	end
	VentanaManager.Accion(id, "Restaurar")
	local antesMax = estado(id).Geo
	VentanaManager.Accion(id, "Maximizar")
	local max = estado(id)
	if not max.Max or not dentro(max) or max.Geo.W < max.Area.W - 40 then
		table.insert(fallas, "maximizar")
	end
	VentanaManager.Accion(id, "Maximizar")
	local vuelta = estado(id)
	if vuelta.Max or math.abs(vuelta.Geo.W - antesMax.W) > 1 or math.abs(vuelta.Geo.X - antesMax.X) > 1 then
		table.insert(fallas, "restaurar después de maximizar")
	end
	for _ = 1, 3 do
		marco.Visible = false
		task.wait()
		marco.Visible = true
		task.wait()
	end
	if estado(id).Conexiones ~= conexiones0 then
		table.insert(fallas, `reabrir cambió las conexiones ({conexiones0} → {estado(id).Conexiones})`)
	end
	-- Cancelar y cerrar durante el arrastre: vuelve o se descarta, sin guardar.
	local g0 = estado(id).Geo
	local pend0 = VentanaManager.Pendientes()
	VentanaManager.Simular(id, "Mover", 200, 100, 5, "Cancelar")
	local g1 = estado(id).Geo
	if math.abs(g1.X - g0.X) > 0.5 or math.abs(g1.Y - g0.Y) > 0.5 then
		table.insert(fallas, "cancelar no la devolvió")
	end
	VentanaManager.Simular(id, "BD", 200, 100, 5, "Cerrar")
	if VentanaManager.Pendientes() > pend0 then
		table.insert(fallas, "cerrar durante el arrastre marcó un guardado")
	end
	marco.Visible = true
	task.wait()
	e = estado(id)
	marco.Visible = false
	return { Fallas = table.concat(fallas, "; "), Geo = e and e.Geo, Area = e and e.Area, Conexiones = conexiones0 }
end

-- Organización rápida (21/12). La X sigue en pantalla (centro del botón
-- dentro del área de su ScreenGui).
local function cerrarVisible(marco)
	local x = marco:FindFirstChild("BotonCerrar")
	local gui = marco:FindFirstAncestorOfClass("ScreenGui")
	if not x or not gui then
		return false
	end
	local c = x.AbsolutePosition + x.AbsoluteSize / 2 - gui.AbsolutePosition
	return c.X >= 0 and c.Y >= 0 and c.X <= gui.AbsoluteSize.X and c.Y <= gui.AbsoluteSize.Y
end

local PRESETS = { "Izquierda", "Centro", "Derecha", "Compacto", "Mediano", "Completa", "Original" }

-- Cada preset en cada resolución: dentro, X visible, maximizada solo con
-- Completa; y un solo botón del gestor (⋮), sin los viejos ✥ ▢ ⟲.
function acciones.VentanaPresets(ids)
	local fallas = {}
	local medidas = {}
	for _, id in ids do
		local marco = marcoDe(id)
		if not marco then
			table.insert(fallas, id .. ": no está")
			continue
		end
		local n = 0
		for _, d in marco:GetChildren() do
			if d:IsA("TextButton") and (d.Name == "BotonOrganizar" or d.Name == "BotonMaximizar" or d.Name == "BotonRestaurar" or d.Name == "BotonAjustar") then
				n += 1
				if d.Name ~= "BotonOrganizar" then
					table.insert(fallas, id .. ": quedó " .. d.Name)
				end
			end
		end
		if n ~= 1 then
			table.insert(fallas, `{id}: {n} botones del gestor`)
		end
		marco.Visible = true
		task.wait(0.05)
		for _, r in { Vector2.new(1920, 1044), Vector2.new(1024, 732), Vector2.new(844, 354), Vector2.new(390, 808) } do
			VentanaManager.ForzarArea(r)
			for _, p in PRESETS do
				VentanaManager.Accion(id, "Preset:" .. p)
				local e = estado(id)
				if not e or not dentro(e) then
					table.insert(fallas, `{id} {p} afuera en {r.X}×{r.Y}`)
				elseif e.Max ~= (p == "Completa") then
					table.insert(fallas, `{id} {p} en {r.X}×{r.Y}: maximizada {tostring(e.Max)}`)
				end
				if id == "Talentos" and r.X == 1024 then
					table.insert(medidas, `{p} {math.floor(e.Geo.X)},{math.floor(e.Geo.Y)} {math.floor(e.Geo.W)}×{math.floor(e.Geo.H)}`)
				end
				-- Salir de pantalla completa para que el próximo preset parta de una ventana común.
				if p == "Completa" then
					VentanaManager.Accion(id, "Maximizar")
				end
			end
		end
		VentanaManager.ForzarArea(nil)
		task.wait(0.05)
		if not cerrarVisible(marco) then
			table.insert(fallas, id .. ": la X quedó fuera de pantalla")
		end
		VentanaManager.Accion(id, "Restaurar")
		marco.Visible = false
	end
	return { Fallas = table.concat(fallas, "; "), Medidas = table.concat(medidas, " | ") }
end

-- Lado a lado en tablet: Izquierda una, Derecha otra, sin pisarse.
function acciones.VentanaLadoALado(a, b)
	local ma, mb = marcoDe(a), marcoDe(b)
	if not ma or not mb then
		return { Error = "faltan ventanas" }
	end
	ma.Visible = true
	mb.Visible = true
	task.wait(0.05)
	VentanaManager.Accion(a, "Restaurar")
	VentanaManager.Accion(b, "Restaurar")
	VentanaManager.ForzarArea(Vector2.new(1024, 732))
	VentanaManager.Accion(a, "Preset:Izquierda")
	VentanaManager.Accion(b, "Preset:Derecha")
	local ea, eb = estado(a), estado(b)
	local r = {
		A = ea and ea.Geo,
		B = eb and eb.Geo,
		SinPisar = ea and eb and ea.Geo.X + ea.Geo.W <= eb.Geo.X + 0.5,
		Dentro = ea and eb and dentro(ea) and dentro(eb),
		Pendientes = VentanaManager.Pendientes(),
	}
	VentanaManager.ForzarArea(nil)
	return r
end

-- El menú ⋮: qué ofrece, que entra en pantalla y que se cierra solo.
function acciones.VentanaMenu(id, area)
	local marco = marcoDe(id)
	if not marco then
		return { Error = "no está " .. id }
	end
	marco.Visible = true
	task.wait(0.05)
	if area then
		VentanaManager.ForzarArea(area)
	end
	VentanaManager.Accion(id, "Preset:Compacto")
	VentanaManager.Accion(id, "Menu")
	task.wait(0.1)
	local m = VentanaManager.Menu()
	marco.Visible = false
	task.wait(0.05)
	local cerroAlCerrar = VentanaManager.Menu() == nil
	marco.Visible = true
	VentanaManager.Accion(id, "Menu")
	VentanaManager.Accion(id, "Menu") -- el mismo botón lo cierra
	local cerroConBoton = VentanaManager.Menu() == nil
	if area then
		VentanaManager.ForzarArea(nil)
	end
	VentanaManager.Accion(id, "Restaurar")
	marco.Visible = false
	return {
		Items = m and table.concat(m.Items, " | "),
		Dentro = m and m.Dentro,
		Tam = m and `{math.floor(m.Ancho)}×{math.floor(m.Alto)}`,
		CerroAlCerrar = cerroAlCerrar,
		CerroConBoton = cerroConBoton,
		Dispositivo = VentanaManager.Dispositivo(),
	}
end

-- Modo ajuste con el manejador del mando: LT/RT presets, LB/RB otra ventana,
-- B cancela, A confirma. (Mismo manejador; no son botones físicos.)
function acciones.VentanaAjusteMando(a, b)
	local ma, mb = marcoDe(a), marcoDe(b)
	if not ma or not mb then
		return { Error = "faltan ventanas" }
	end
	ma.Visible = true
	mb.Visible = true
	task.wait(0.05)
	VentanaManager.Accion(a, "Restaurar")
	local g0 = estado(a).Geo
	VentanaManager.Accion(a, "Ajustar")
	local enA = VentanaManager.EnAjuste()
	VentanaManager.TeclaAjuste(Enum.KeyCode.ButtonR2)
	local g1 = estado(a).Geo
	local cambioPreset = g1 and (math.abs(g1.X - g0.X) > 1 or math.abs(g1.W - g0.W) > 1)
	VentanaManager.TeclaAjuste(Enum.KeyCode.ButtonB) -- cancelar: vuelve
	local g2 = estado(a).Geo
	local volvio = g2 and math.abs(g2.X - g0.X) < 1 and math.abs(g2.W - g0.W) < 1
	VentanaManager.Accion(a, "Ajustar")
	VentanaManager.TeclaAjuste(Enum.KeyCode.ButtonR1)
	local otra = VentanaManager.EnAjuste()
	VentanaManager.TeclaAjuste(Enum.KeyCode.ButtonL1)
	local deVuelta = VentanaManager.EnAjuste()
	VentanaManager.TeclaAjuste(Enum.KeyCode.ButtonR2)
	VentanaManager.TeclaAjuste(Enum.KeyCode.ButtonA) -- confirmar
	local tras = VentanaManager.EnAjuste()
	local modal = InterfazModal.Activa and InterfazModal.Activa() or nil
	local pend = VentanaManager.Pendientes()
	VentanaManager.Accion(a, "Restaurar")
	ma.Visible = false
	mb.Visible = false
	return {
		EnA = enA,
		CambioPreset = cambioPreset,
		Volvio = volvio,
		Otra = otra,
		DeVuelta = deVuelta,
		Tras = tras,
		Modal = modal,
		Pendientes = pend,
	}
end

-- Doble clic en el título: maximiza y restaura.
function acciones.VentanaDobleClic(id)
	local marco = marcoDe(id)
	if not marco then
		return { Error = "no está " .. id }
	end
	marco.Visible = true
	task.wait(0.05)
	VentanaManager.Accion(id, "Restaurar")
	VentanaManager.ClicTitulo(id, 300, 120)
	task.wait(0.12)
	VentanaManager.ClicTitulo(id, 302, 121)
	local max1 = estado(id).Max
	task.wait(0.5)
	VentanaManager.ClicTitulo(id, 300, 120)
	task.wait(0.12)
	VentanaManager.ClicTitulo(id, 301, 120)
	local max2 = estado(id).Max
	task.wait(0.5)
	VentanaManager.ClicTitulo(id, 300, 120)
	task.wait(0.5)
	VentanaManager.ClicTitulo(id, 300, 120) -- lento: no es doble
	local max3 = estado(id).Max
	marco.Visible = false
	return { Max1 = max1, Max2 = max2, Max3 = max3 }
end

-- Un clic para arrastrar NO cambia el tamaño (reporte del 21/12: la ventana
-- en compacto se agrandaba al tocar el título y no se dejaba arrastrar,
-- porque el clic llegaba a dos receptores y contaba como doble clic).
-- Mira lo que Roblox tiene de verdad debajo del título y entrega el mismo
-- aviso dos veces.
function acciones.VentanaClicUnico(id)
	local marco = marcoDe(id)
	if not marco then
		return { Error = "no está " .. id }
	end
	marco.Visible = true
	task.wait(0.1)
	VentanaManager.Accion(id, "Restaurar")
	task.wait(0.4)
	VentanaManager.Accion(id, "Preset:Compacto")
	task.wait(0.1)
	local antes = estado(id)
	local titulo = marco:FindFirstChild("Titulo") :: GuiObject?
	local recep, total = -1, -1
	if titulo then
		local c = titulo.AbsolutePosition + titulo.AbsoluteSize / 2
		recep, total = VentanaManager.ReceptoresTitulo(id, c.X, c.Y)
		if total <= 0 then
			local inset = game:GetService("GuiService"):GetGuiInset()
			recep, total = VentanaManager.ReceptoresTitulo(id, c.X, c.Y + inset.Y)
		end
	end
	task.wait(0.5)
	VentanaManager.ClicTitulo(id, 300, 120, true)
	local despues = estado(id)
	-- Roblox reusa el MISMO InputObject en cada clic del mouse: tres
	-- pulsaciones separadas con un solo objeto tienen que empezar tres
	-- arrastres (el 21/12 solo empezaba el primero).
	task.wait(0.4)
	local reusados = VentanaManager.ArrastresConEntradaReusada(id, 3, 300, 120)
	local boton = marco:FindFirstChild("BotonOrganizar") :: TextButton?
	local puntos = 0
	if boton then
		for _, h in boton:GetChildren() do
			if h.Name == "Punto" then
				puntos += 1
			end
		end
	end
	local contenido = marco:FindFirstChild("Contenido") :: Frame?
	local g0, g1 = antes and antes.Geo, despues and despues.Geo
	local igual = g0 ~= nil
		and g1 ~= nil
		and math.abs(g0.W - g1.W) < 0.5
		and math.abs(g0.H - g1.H) < 0.5
		and math.abs(g0.X - g1.X) < 0.5
		and math.abs(g0.Y - g1.Y) < 0.5
	VentanaManager.Accion(id, "Restaurar")
	marco.Visible = false
	return {
		Receptores = recep,
		Debajo = total,
		Max = despues and despues.Max,
		Igual = igual,
		Tam = g0 and `{math.round(g0.W)}×{math.round(g0.H)}` or "?",
		TextoBoton = boton and boton.Text or "sin botón",
		Puntos = puntos,
		Recorta = contenido ~= nil and contenido.ClipsDescendants,
		Reusados = reusados,
	}
end

-- Arrastrar entre Habilidades (K) y la barra (22/12), por el camino real
-- del cliente (enganche QABarras, solo Studio) y del servidor.
function acciones.BarrasK()
	local qa = jugador:FindFirstChild("QABarras") :: BindableFunction?
	if not qa then
		return { Error = "sin QABarras" }
	end
	local function q(...)
		return qa:Invoke(...)
	end
	local function esperarCasilla(slot, valor)
		local t0 = os.clock()
		while os.clock() - t0 < 4 do
			if q("Casilla", 1, slot) == valor then
				return true
			end
			task.wait(0.1)
		end
		return false
	end
	local r = { Pasos = {} }
	local function paso(nombre, ok, detalle)
		table.insert(r.Pasos, { Nombre = nombre, Ok = ok, Detalle = detalle })
	end
	q("Preparar")
	-- Una casilla de la fila 1 ocupada y que K no tape.
	local slot, original
	for _, c in q("Casillas") do
		if c.SkillId ~= "" and not c.BajoK then
			slot, original = c.Slot, c.SkillId
			break
		end
	end
	if not slot then
		q("Bloquear")
		return { Error = "ninguna casilla ocupada fuera de K" }
	end
	local otra
	for _, id in q("Catalogo") do
		if id ~= original then
			otra = id
			break
		end
	end
	r.Slot, r.Original, r.Otra = slot, original, otra
	-- 1. Barra → K: se quita la tarjeta (la habilidad sigue en K).
	q("TarjetaAK", 1, slot)
	paso("BarraAK", esperarCasilla(slot, ""), `casilla 1.{slot} vacía después de soltar {original} sobre K`)
	-- 2. K → casilla vacía.
	q("CatalogoA", original, 1, slot)
	paso("KAVacia", esperarCasilla(slot, original), `{original} arrastrada desde K a 1.{slot}`)
	-- 3. K → casilla ocupada: la reemplaza.
	q("CatalogoA", otra, 1, slot)
	paso("KAOcupada", esperarCasilla(slot, otra), `{otra} sobre 1.{slot} ocupada: la reemplaza`)
	q("CatalogoA", original, 1, slot)
	paso("Restaurar", esperarCasilla(slot, original), `{original} de vuelta en 1.{slot}`)
	-- 4. K → soltar sobre K: nada cambia.
	q("CatalogoAK", otra)
	task.wait(1)
	paso("KSobreK", q("Casilla", 1, slot) == original, `soltar {otra} sobre K no toca 1.{slot}`)
	-- 5. Candado cerrado: arrastrar no hace nada.
	q("Bloquear")
	local bloqueado = q("CatalogoA", otra, 1, slot)
	task.wait(1)
	paso(
		"Candado",
		bloqueado and bloqueado.Empezo == false and q("Casilla", 1, slot) == original,
		`con el candado cerrado el arrastre no empieza ({tostring(bloqueado and bloqueado.Empezo)}) y 1.{slot} sigue {original}`
	)
	return r
end

function acciones.VentanaResoluciones(ids)
	local fallas = {}
	for _, id in ids do
		local m = marcoDe(id)
		if m then
			m.Visible = true
		end
	end
	task.wait(0.1)
	for _, r in {
		Vector2.new(1920, 1044),
		Vector2.new(1600, 864),
		Vector2.new(1366, 732),
		Vector2.new(1280, 684),
		Vector2.new(1024, 732),
		Vector2.new(800, 564),
		Vector2.new(390, 808),
		Vector2.new(844, 354),
		Vector2.new(3440, 1404),
	} do
		VentanaManager.ForzarArea(r)
		for _, id in ids do
			local e = estado(id)
			if e and e.Visible and not dentro(e) then
				table.insert(fallas, `{id} afuera en {r.X}×{r.Y}`)
			end
		end
	end
	VentanaManager.ForzarArea(nil)
	for _, id in ids do
		local m = marcoDe(id)
		if m then
			m.Visible = false
		end
	end
	return { Fallas = table.concat(fallas, "; ") }
end

function acciones.VentanaMover(id, dx, dy, pasos)
	local marco = marcoDe(id)
	if not marco then
		return { Error = "no está" }
	end
	marco.Visible = true
	task.wait(0.1)
	VentanaManager.Simular(id, "Mover", dx, dy, pasos, "Soltar")
	local e = estado(id)
	return { Geo = e.Geo, Area = e.Area, Pendientes = VentanaManager.Pendientes() }
end

function acciones.VentanaCerrar(id)
	local marco = marcoDe(id)
	if marco then
		marco.Visible = false
	end
	return { Ok = true }
end

function acciones.VentanaPendientes()
	return { Pendientes = VentanaManager.Pendientes() }
end

function acciones.VentanaEstado(id)
	local e = estado(id)
	return e and { Geo = e.Geo, Area = e.Area, Visible = e.Visible, Orden = e.Orden, Max = e.Max } or { Error = "no está" }
end

function acciones.VentanaFoco()
	local a, b = marcoDe("Inventario"), marcoDe("Talentos")
	a.Visible = true
	b.Visible = true
	task.wait()
	VentanaManager.Accion("Inventario", "Enfocar")
	local oa1, ob1 = estado("Inventario").Orden, estado("Talentos").Orden
	VentanaManager.Accion("Talentos", "Enfocar")
	local oa2, ob2 = estado("Inventario").Orden, estado("Talentos").Orden
	local muerte = jugador.PlayerGui:FindFirstChild("MuerteUI")
	local arrastre = jugador.PlayerGui:FindFirstChild("ArrastreTarjetasUI")
	a.Visible = false
	b.Visible = false
	return {
		Primero = oa1 > ob1,
		Despues = ob2 > oa2,
		Banda = oa1 >= 50 and ob2 <= 89,
		Muerte = muerte and muerte.DisplayOrder or -1,
		Arrastre = arrastre and arrastre.DisplayOrder or -1,
		Ordenes = `{oa1}/{ob1} → {oa2}/{ob2}`,
	}
end

function acciones.VentanaRestablecer()
	local ok = VentanaManager.RestablecerTodas()
	return { Ok = ok }
end

function acciones.VentanaAjuste(id)
	local marco = marcoDe(id)
	marco.Visible = true
	task.wait()
	VentanaManager.Accion(id, "Ajustar")
	local activa = InterfazModal.Activa()
	local ayuda = marco:FindFirstChild("AyudaAjuste") ~= nil
	VentanaManager.Accion(id, "SalirAjuste")
	local despues = InterfazModal.Activa()
	marco.Visible = false
	return { Activa = tostring(activa), Ayuda = ayuda, Despues = tostring(despues) }
end

-- Responsividad del contenido: Habilidades angosta (filas en columna, sin
-- textos encimados) y Mochila angosta (columnas de la grilla por ancho).
function acciones.VentanaContenido()
	local fallas = {}
	local hab = marcoDe("Habilidades")
	hab.Visible = true
	task.wait(0.2)
	VentanaManager.Simular("Habilidades", "I", 9000, 0, 4, "Soltar")
	task.wait(0.2)
	local fila = nil
	for _, d in hab:GetDescendants() do
		if d.Name == "HabilidadCatalogo" then
			fila = d
			break
		end
	end
	local lista = hab:FindFirstChildWhichIsA("ScrollingFrame", true)
	local detalle = `sin filas (lista con {lista and #lista:GetChildren() or -1} hijos, clase {tostring(jugador:GetAttribute("Clase"))})`
	if not fila then
		table.insert(fallas, "Habilidades abierta sin filas de catálogo")
	end
	if fila then
		local partes = {}
		for _, n in { "Nombre", "Datos", "Descripcion" } do
			local x = fila:FindFirstChild(n)
			if x then
				partes[n] = x
			end
		end
		local function encima(a, b)
			return a.AbsolutePosition.Y < b.AbsolutePosition.Y + b.AbsoluteSize.Y - 1
				and b.AbsolutePosition.Y < a.AbsolutePosition.Y + a.AbsoluteSize.Y - 1
				and a.AbsolutePosition.X < b.AbsolutePosition.X + b.AbsoluteSize.X - 1
				and b.AbsolutePosition.X < a.AbsolutePosition.X + a.AbsoluteSize.X - 1
		end
		if partes.Nombre and partes.Datos and encima(partes.Nombre, partes.Datos) then
			table.insert(fallas, "Habilidades angosta: nombre y datos encimados")
		end
		if partes.Datos and partes.Descripcion and encima(partes.Datos, partes.Descripcion) then
			table.insert(fallas, "Habilidades angosta: datos y descripción encimados")
		end
		detalle = `fila {math.floor(fila.AbsoluteSize.X)}×{math.floor(fila.AbsoluteSize.Y)}`
	end
	VentanaManager.Accion("Habilidades", "Restaurar")
	hab.Visible = false
	local inv = marcoDe("Inventario")
	inv.Visible = true
	task.wait(0.1)
	VentanaManager.Simular("Inventario", "I", 9000, 0, 4, "Soltar")
	task.wait(0.2)
	local grid = nil
	for _, d in inv:GetDescendants() do
		if d:IsA("UIGridLayout") then
			grid = d
		end
	end
	local celda = grid and grid.AbsoluteCellSize or Vector2.zero
	if celda.X < 40 then
		table.insert(fallas, `Mochila angosta: celdas de {math.floor(celda.X)} px`)
	end
	local anchoInv = math.floor(inv.AbsoluteSize.X)
	VentanaManager.Accion("Inventario", "Restaurar")
	inv.Visible = false
	return { Fallas = table.concat(fallas, "; "), Detalle = `{detalle}; Mochila {anchoInv} px, celda {math.floor(celda.X)} px` }
end

orden.OnClientEvent:Connect(function(id, accion, ...)
	if accion ~= "Avisos" and accion ~= "Hola" then
		print(`[QA] CLIENTE|orden|{tostring(accion)}`)
	end
	local fn = acciones[accion]
	local datos
	if fn then
		local ok, r = pcall(fn, ...)
		datos = if ok then r else { Error = tostring(r) }
	else
		datos = { Error = "acción desconocida " .. tostring(accion) }
	end
	respuesta:FireServer(id, datos)
end)
