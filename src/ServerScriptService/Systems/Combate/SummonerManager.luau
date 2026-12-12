--!strict
-- SummonerManager: la invocación del Summoner en el servidor (docs/summoner.md).
--
-- Hito C: invocar, reemplazar, retirar, morir y limpiar. El ciclo de vida
-- (generaciones, una operación a la vez, reembolso idempotente) es el módulo
-- puro CicloInvocacion; este archivo pone el mundo alrededor:
--   · el especial "Invocar" (las cuatro invocaciones del selector);
--   · el rig procedural (no hay arte en el repo: cuerpo de bloques con el
--     color del arquetipo, sin AssetIds);
--   · el registro en el motor con CombatManager.RegistrarInvocacion;
--   · las salidas: muerte de la entidad, muerte o reaparición del dueño,
--     cambio de clase, salida del jugador y cierre del servidor.
--
-- Todo lo que decide sale del servidor: el cliente solo pide usar la
-- habilidad por índice (UsarHabilidad), como en las demás clases.
--
-- Estado: Implementado sin verificar en Studio.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local SummonerConfig = require(ReplicatedStorage.Configs.SummonerConfig)
local CicloInvocacion = require(ReplicatedStorage.Modules.CicloInvocacion)
local DataManager = require(script.Parent.Parent.DataManager)
local CombatManager = require(script.Parent.CombatManager)

type Combatiente = CombatManager.Combatiente
-- Texto ya validado contra el catálogo (arquetipoDe): los cuatro de
-- SummonerConfig.OrdenArquetipos.
type Arquetipo = string

local B = SummonerConfig.Balance

local SummonerManager = {}

-- Una entidad en el mundo, atada a su generación.
type Entidad = {
	Generacion: number,
	Arquetipo: Arquetipo,
	Combatiente: Combatiente,
}

local ciclos: { [Player]: CicloInvocacion.Ciclo } = {}
local entidades: { [Player]: Entidad } = {}
local porCombatiente: { [Combatiente]: Player } = {}
local carpeta: Folder? = nil
local iniciado = false

local COLORES: { [string]: Color3 } = {
	PHYSICAL = Color3.fromRGB(150, 90, 50),
	MAGICAL = Color3.fromRGB(90, 120, 230),
	BUFFER = Color3.fromRGB(235, 200, 90),
	DEBUFFER = Color3.fromRGB(120, 60, 150),
}

local MOTIVOS: { [string]: string } = {
	OCUPADO = "Tu entidad todavía se está invocando.",
	BLOQUEADO = "Esperá un momento antes de cambiar de entidad.",
	MISMO = "Esa entidad ya está invocada.",
	DESTRUIDO = "No podés invocar ahora.",
}

local function ahora(): number
	return Workspace:GetServerTimeNow()
end

local function esSummoner(player: Player): boolean
	local datos = DataManager.GetData(player)
	return datos ~= nil and datos.Clase == "Summoner"
end

local function cicloDe(player: Player): CicloInvocacion.Ciclo
	local c = ciclos[player]
	if not c then
		c = CicloInvocacion.Nuevo()
		ciclos[player] = c
	end
	return c
end

local function obtenerCarpeta(): Folder
	local f = carpeta
	if f and f.Parent then
		return f
	end
	local nueva = Instance.new("Folder")
	nueva.Name = "Invocaciones"
	nueva.Parent = Workspace
	carpeta = nueva
	return nueva
end

-- Saca del mundo la entidad de esa generación, si es la que está. Sin
-- recompensas (QuitarInvocacion dispara Murio sin asesino).
local function quitarEntidad(player: Player, generacion: number?)
	local e = entidades[player]
	if not e or (generacion ~= nil and e.Generacion ~= generacion) then
		return
	end
	entidades[player] = nil
	porCombatiente[e.Combatiente] = nil
	CombatManager.QuitarInvocacion(e.Combatiente)
	player:SetAttribute("InvocacionArquetipo", nil)
end

-- Corta todo lo que haya (muerte del dueño, cambio de clase, reaparición).
local function cortar(player: Player)
	local c = ciclos[player]
	if not c then
		return
	end
	for _, g in CicloInvocacion.Cortar(c) do
		quitarEntidad(player, g)
	end
	quitarEntidad(player, nil) -- por las dudas: nunca queda una suelta
end

------------------------------------------------------------------------
-- Rig procedural
------------------------------------------------------------------------

local function parte(nombre: string, tamanio: Vector3, color: Color3, padre: Model): Part
	local p = Instance.new("Part")
	p.Name = nombre
	p.Size = tamanio
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Parent = padre
	return p
end

local function soldar(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = a
end

-- Dónde aparece: al costado del dueño, sobre el piso. nil si no hay piso
-- (vacío, agua profunda): la invocación falla y se reembolsa.
local function lugarDeAparicion(duenio: Combatiente): CFrame?
	local base = duenio.Raiz.CFrame
	local desde = (base * CFrame.new(B.Invocacion.DistanciaAparicion, 0, 0)).Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { duenio.Modelo, obtenerCarpeta() }
	local hit = Workspace:Raycast(desde + Vector3.new(0, 3, 0), Vector3.new(0, -12, 0), params)
	if not hit then
		return nil
	end
	local pos = hit.Position + Vector3.new(0, 3, 0)
	return CFrame.lookAt(pos, pos + base.LookVector * Vector3.new(1, 0, 1) + Vector3.new(0, 0, 0.001))
end

local function armarRig(player: Player, arquetipo: Arquetipo, cframe: CFrame, generacion: number): Model
	local def = SummonerConfig.Arquetipos[arquetipo :: any]
	local color = COLORES[arquetipo]
	local modelo = Instance.new("Model")
	modelo.Name = `{def.Nombre} de {player.Name}`
	local raiz = parte("HumanoidRootPart", Vector3.new(2, 2, 1), color, modelo)
	raiz.Transparency = 1
	raiz.Massless = false
	raiz.CanCollide = false
	local cuerpo = parte(
		"Torso",
		if arquetipo == "PHYSICAL" then Vector3.new(3, 2.5, 2) else Vector3.new(2, 2.2, 1.4),
		color,
		modelo
	)
	local cabeza = parte("Head", Vector3.new(1.4, 1.4, 1.4), color:Lerp(Color3.new(1, 1, 1), 0.25), modelo)
	if arquetipo == "MAGICAL" or arquetipo == "DEBUFFER" then
		cuerpo.Material = Enum.Material.Neon
		cuerpo.Transparency = 0.25
	end
	modelo.PrimaryPart = raiz
	-- Se arma en el origen y se lleva entero a su lugar: es un modelo nuevo
	-- del servidor, no el personaje de nadie (el anti-cheat no interviene).
	cabeza.CFrame = CFrame.new(0, 2, 0)
	soldar(raiz, cuerpo)
	soldar(raiz, cabeza)
	-- Patas: solo para que se lea como criatura y no flote.
	for i, x in { -0.8, 0.8 } do
		local pata = parte(`Pata{i}`, Vector3.new(0.6, 1.6, 0.6), color:Lerp(Color3.new(0, 0, 0), 0.3), modelo)
		pata.CFrame = CFrame.new(x, -1.8, 0)
		soldar(raiz, pata)
	end
	modelo:PivotTo(cframe)
	local humanoid = Instance.new("Humanoid")
	humanoid.HipHeight = 2.6
	humanoid.WalkSpeed = def.Perfil.VelocidadMovimiento
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.Parent = modelo
	modelo:SetAttribute("Arquetipo", arquetipo)
	modelo:SetAttribute("Generacion", generacion)
	modelo:SetAttribute("Skin", def.SkinPorDefecto)
	modelo.Parent = obtenerCarpeta()
	-- Autoridad del servidor: la física de la entidad no es de ningún cliente.
	raiz:SetNetworkOwner(nil)
	return modelo
end

------------------------------------------------------------------------
-- Invocar
------------------------------------------------------------------------

local function arquetipoDe(hab: any): Arquetipo?
	-- Solo un arquetipo del catálogo: el Id sale de la definición, no del pedido.
	local a = hab.Invoca
	if type(a) ~= "string" then
		return nil
	end
	local def = SummonerConfig.Arquetipos[a :: any]
	return if def then def.Id else nil
end

local function puedeInvocar(c: Combatiente, hab: any): string?
	local player = c.Player
	local arquetipo = arquetipoDe(hab)
	if not player or c.EsInvocacion or not arquetipo then
		return "No podés invocar."
	end
	if not esSummoner(player) then
		return "Solo un Summoner invoca."
	end
	if c.Estado == "Dead" then
		return "No podés invocar estando caído."
	end
	local motivo = CicloInvocacion.PuedeIniciar(cicloDe(player), arquetipo, ahora())
	return if motivo then (MOTIVOS[motivo] or "No podés invocar ahora.") else nil
end

local function invocar(c: Combatiente, hab: any)
	local player = c.Player
	local quizas = arquetipoDe(hab)
	if not player or not quizas then
		return
	end
	local arquetipo = quizas
	local ciclo = cicloDe(player)
	local generacion, saliente = CicloInvocacion.Iniciar(ciclo, arquetipo, ahora(), B.Invocacion.RecargaReemplazo)
	if not generacion then
		-- Puede ya lo validó en el mismo cuadro: si cambió, se devuelve lo cobrado.
		CombatManager.Reembolsar(c, hab)
		return
	end
	-- Nunca dos: la saliente se va antes de armar la nueva.
	if saliente then
		quitarEntidad(player, saliente)
	end
	local ok, resultado = pcall(function(): Combatiente?
		local lugar = lugarDeAparicion(c)
		if not lugar then
			return nil
		end
		local modelo = armarRig(player, arquetipo, lugar, generacion)
		local def = SummonerConfig.Arquetipos[arquetipo :: any]
		local inv = CombatManager.RegistrarInvocacion(
			c,
			modelo,
			def.Nombre,
			SummonerConfig.StatsDe(arquetipo :: any, c.Nivel) :: any
		)
		if not inv then
			modelo:Destroy()
		end
		return inv
	end)
	local inv: Combatiente? = if ok then resultado else nil
	if not ok then
		warn(`[Summoner] No se pudo invocar para {player.Name}: {resultado}`)
	end
	if inv and CicloInvocacion.Confirmar(ciclo, generacion) then
		entidades[player] = { Generacion = generacion, Arquetipo = arquetipo, Combatiente = inv }
		porCombatiente[inv] = player
		player:SetAttribute("InvocacionArquetipo", arquetipo)
		return
	end
	-- Falló o quedó obsoleta mientras se armaba.
	if inv then
		CombatManager.QuitarInvocacion(inv)
	end
	if CicloInvocacion.Fallar(ciclo, generacion) then
		CombatManager.Reembolsar(c, hab)
		CombatManager.Anunciar(c, "No hay lugar para invocar acá.")
	end
end

------------------------------------------------------------------------
-- Consultas para el motor y para los hitos siguientes
------------------------------------------------------------------------

-- La entidad activa de un jugador (viva y vigente), o nil.
function SummonerManager.Activa(player: Player): (Combatiente?, Arquetipo?)
	local e = entidades[player]
	local c = ciclos[player]
	if not e or not c or not CicloInvocacion.Activa(c) or not CicloInvocacion.Vigente(c, e.Generacion) then
		return nil, nil
	end
	if e.Combatiente.Estado == "Dead" then
		return nil, nil
	end
	return e.Combatiente, e.Arquetipo
end

-- El dueño de una invocación (para la IA y las órdenes).
function SummonerManager.DuenioDe(c: Combatiente): Player?
	return porCombatiente[c]
end

-- La retira el jugador (orden «Retirar», hito D) o el sistema.
function SummonerManager.Retirar(player: Player): boolean
	local c = ciclos[player]
	if not c then
		return false
	end
	local g = CicloInvocacion.Retirar(c)
	if not g then
		return false
	end
	quitarEntidad(player, g)
	CicloInvocacion.Terminar(c, g)
	return true
end

------------------------------------------------------------------------
-- Arranque y salidas
------------------------------------------------------------------------

function SummonerManager.Init()
	if iniciado then
		return
	end
	iniciado = true

	CombatManager.RegistrarEspecial("Invocar", {
		Puede = function(c: Combatiente, hab: any): string?
			return puedeInvocar(c, hab)
		end,
		Hacer = function(c: Combatiente, hab: any)
			invocar(c, hab)
		end,
	})

	-- Las habilidades de la entidad las lanza la entidad activa de ESE
	-- arquetipo; si no hay (o es otra), no hay lanzador.
	CombatManager.SetLanzadorInvocacion(function(player: Player, hab: any): Combatiente?
		local inv, arquetipo = SummonerManager.Activa(player)
		if inv and arquetipo == hab.Arquetipo then
			return inv
		end
		return nil
	end)

	CombatManager.Murio:Connect(function(c: Combatiente)
		-- Murió una entidad: su generación termina (sin revivir nada).
		local duenio = porCombatiente[c]
		if duenio then
			local ciclo = ciclos[duenio]
			local e = entidades[duenio]
			if ciclo and e and e.Combatiente == c then
				if CicloInvocacion.Morir(ciclo, e.Generacion) then
					local g = e.Generacion
					entidades[duenio] = nil
					porCombatiente[c] = nil
					duenio:SetAttribute("InvocacionArquetipo", nil)
					CicloInvocacion.Terminar(ciclo, g)
					-- El cuerpo se va enseguida: no queda nada que se pueda
					-- seleccionar ni atacar.
					task.delay(1, function()
						CombatManager.Quitar(c.Modelo)
						if c.Modelo.Parent then
							c.Modelo:Destroy()
						end
					end)
				end
			end
			return
		end
		-- Murió un Summoner: su entidad se va con él.
		local player = c.Player
		if player and ciclos[player] then
			cortar(player)
		end
	end)

	-- Reaparecer crea otro combatiente para el jugador: la entidad atada al
	-- anterior no sobrevive.
	CombatManager.JugadorListo:Connect(function(player: Player)
		cortar(player)
	end)

	DataManager.DatosCambiados:Connect(function(player: Player, seccion: string)
		if seccion == "Clase" and not esSummoner(player) then
			cortar(player)
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		local c = ciclos[player]
		if c then
			for _, g in CicloInvocacion.Destruir(c) do
				quitarEntidad(player, g)
			end
		end
		quitarEntidad(player, nil)
		ciclos[player] = nil
	end)

	game:BindToClose(function()
		for player in ciclos do
			quitarEntidad(player, nil)
		end
	end)
end

return SummonerManager
