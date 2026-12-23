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

local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SummonerConfig = require(ReplicatedStorage.Configs.SummonerConfig)
local CicloInvocacion = require(ReplicatedStorage.Modules.CicloInvocacion)
local IAInvocacion = require(ReplicatedStorage.Modules.IAInvocacion)
local Nav = require(ReplicatedStorage.Modules.NavegacionInvocacion)
local ReglasInvocacion = require(ReplicatedStorage.Modules.ReglasInvocacion)
local ZoneConfig = require(ReplicatedStorage.Configs.ZoneConfig)
local BandoManager = require(script.Parent.Parent.BandoManager)
local EstadoInvocacion = require(ReplicatedStorage.Modules.EstadoInvocacion)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local DataManager = require(script.Parent.Parent.DataManager)
local NpcManager = require(script.Parent.Parent.NpcManager)
local GrupoManager = require(script.Parent.Parent.GrupoManager)
local CombatManager = require(script.Parent.CombatManager)
local AccionesClase = require(script.Parent.AccionesClase)
local SummonerHabilidades = require(script.Parent.SummonerHabilidades)
local MedidorRendimiento = require(ReplicatedStorage.Modules.MedidorRendimiento)

type Combatiente = CombatManager.Combatiente
-- Texto ya validado contra el catálogo (arquetipoDe): los cuatro de
-- SummonerConfig.OrdenArquetipos.
type Arquetipo = string

local B = SummonerConfig.Balance

local SummonerManager = {}

-- Una entidad en el mundo, atada a su generación. Su IA vive acá adentro:
-- se va con ella (nada de lo que quede en vuelo toca a la siguiente).
type Entidad = {
	Generacion: number,
	Arquetipo: Arquetipo,
	Combatiente: Combatiente,
	-- Una de IAInvocacion.Ordenes (validada al recibirla).
	Orden: string,
	Objetivo: Combatiente?,
	-- A quién defiende con «DefenderAliado».
	Protegido: Combatiente?,
	UltimoAtaque: number,
	UltimoMovimiento: number,
	-- Navegación (hito K.1): estado puro, la Path reutilizable y un
	-- presupuesto propio (1 pedido/s, ráfaga 2) dentro del global: un jugador
	-- no puede gastar el de todos (revisión del hito K, hallazgo 1).
	Nav: Nav.Navegacion,
	Ruta: Path?,
	PresupuestoPropio: Nav.Presupuesto,
	-- Instancia del dueño al invocar: si cambia, la entidad se retira.
	Instancia: string?,
	-- Lo último que hizo la IA, para el panel (hito K.3).
	EstadoIA: string,
}

-- Panel del dueño (hito K.3): qué se le mandó a cada jugador.
local emisores: { [Player]: EstadoInvocacion.Emisor } = {}

local function summonId(player: Player, generacion: number): string
	return `{player.UserId}-{generacion}`
end

local function emitir(player: Player, paquete: EstadoInvocacion.Paquete)
	NetworkBridge.Server.FireClient("EstadoInvocacion", player, paquete)
end

local function emisorDe(player: Player): EstadoInvocacion.Emisor
	local em = emisores[player]
	if not em then
		em = EstadoInvocacion.NuevoEmisor()
		emisores[player] = em
	end
	return em
end

local TEXTO_IA: { [string]: string } = {
	Nada = "Quieta",
	Seguir = "Siguiendo",
	Volver = "Volviendo",
	Acercarse = "Acercándose",
	Atacar = "Atacando",
	SoltarObjetivo = "Soltando objetivo",
	Reubicar = "Reubicándose",
}

-- Diagnóstico opcional (hito K.7), con el mismo medidor y el mismo patrón
-- que el Arquero (ProyectilesManager): apagado no cuenta ni escribe nada.
--   workspace:SetAttribute("DiagnosticoSummoner", true)
-- escribe en F9 → Server una línea cada 5 s con: invocaciones activas,
-- pasos de IA, búsquedas de objetivo, rutas pedidas/fallidas/sin presupuesto
-- y su duración, recuperaciones por atasco y envíos del estado al HUD. Las
-- invocaciones no disparan proyectiles simulados (la Descarga Etérea es un
-- golpe directo), así que no suman a los de ProyectilesManager.
local ATRIBUTO_DIAGNOSTICO = "DiagnosticoSummoner"
local medidor = MedidorRendimiento.Nuevo(5)
local function diagnosticoActivo(): boolean
	return Workspace:GetAttribute(ATRIBUTO_DIAGNOSTICO) == true
end
local function contar(clave: string, n: number?)
	if diagnosticoActivo() then
		MedidorRendimiento.Sumar(medidor, clave, n or 1)
	end
end
local function maximo(clave: string, n: number)
	if diagnosticoActivo() then
		MedidorRendimiento.Maximo(medidor, clave, n)
	end
end

-- Presupuesto global de pedidos de ruta (todas las entidades).
local presupuestoRutas = Nav.NuevoPresupuesto(B.Navegacion.PedidosPorSegundo, B.Navegacion.Rafaga)

-- Último que le pegó a un combatiente de jugador (para «Defender»).
type Agresion = { Fuente: Combatiente, Cuando: number }
local agresores: { [Combatiente]: Agresion } = setmetatable({}, { __mode = "k" }) :: any
local MEMORIA_AGRESION = 6 -- s: pasado esto, ya no cuenta como «el que le pega»

local ciclos: { [Player]: CicloInvocacion.Ciclo } = {}
-- Modo de la Transferencia Vital por jugador ("Cura" o "Sacrificio").
local modos: { [Player]: string } = {}
-- Sobrecarga del Nexo vigente, atada a una generación.
type Sobrecarga = { Generacion: number, Hasta: number, Originales: { [BasePart]: { Size: Vector3, Offset: CFrame } } }
local sobrecargas: { [Player]: Sobrecarga } = {}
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

------------------------------------------------------------------------
-- Estado para el panel (hito K.3). Lo calcula el servidor; el cliente solo
-- lo muestra.
------------------------------------------------------------------------

local NOMBRES_STAT: { [string]: string } = { Ataque = "Ataque", Poder = "Poder", Defensa = "Defensa" }

local function camposDe(player: Player, e: Entidad): EstadoInvocacion.Campos
	local inv = e.Combatiente
	local t = ahora()
	local def = SummonerConfig.Arquetipos[e.Arquetipo :: any]
	local efectos: { EstadoInvocacion.Efecto } = {}
	for _, b in inv.Buffs do
		if b.Hasta > t then
			-- La fuente sin el sufijo «#UserId» de las del Buffer.
			local fuente = string.match(b.Fuente, "^([^#:]+)") or "Efecto"
			table.insert(efectos, {
				Nombre = `{fuente} ({NOMBRES_STAT[b.Stat] or b.Stat})`,
				Porcentaje = b.Porcentaje,
				Hasta = b.Hasta,
			})
		end
	end
	if inv.InmuneControlHasta > t then
		table.insert(efectos, { Nombre = "Inmune a control", Hasta = inv.InmuneControlHasta })
	end
	if inv.SilenciadoHasta > t then
		table.insert(efectos, { Nombre = "Silenciada", Hasta = inv.SilenciadoHasta })
	end
	local s = sobrecargas[player]
	if s and s.Generacion == e.Generacion and s.Hasta > t then
		table.insert(efectos, { Nombre = "Sobrecarga del Nexo", Hasta = s.Hasta })
	end
	local duenio = inv.Duenio
	local objetivo = e.Objetivo
	local ciclo = ciclos[player]
	return {
		Nombre = def.Nombre,
		Arquetipo = e.Arquetipo,
		Skin = inv.Modelo:GetAttribute("Skin") :: string?,
		Vida = inv.Humanoid.Health,
		VidaMax = inv.Humanoid.MaxHealth,
		Mana = inv.Mana,
		ManaMax = inv.Stats.ManaMax,
		Nivel = inv.Nivel,
		EstadoIA = e.EstadoIA,
		Orden = e.Orden,
		Objetivo = if objetivo then objetivo.Nombre else nil,
		DistanciaDuenio = if duenio then (inv.Raiz.Position - duenio.Raiz.Position).Magnitude else nil,
		Ciclo = if ciclo then ciclo.Estado else nil,
		Efectos = efectos,
	}
end

-- Foto de la entidad actual (al crearla, reemplazarla o pedirla el cliente).
local function mandarFoto(player: Player)
	local e = entidades[player]
	if not e then
		return
	end
	emitir(
		player,
		EstadoInvocacion.Foto(
			emisorDe(player),
			summonId(player, e.Generacion),
			e.Generacion,
			camposDe(player, e),
			ahora()
		)
	)
	contar("envios_estado")
end

-- La entidad de esa generación se fue (retiro, muerte, reemplazo).
local function mandarFin(player: Player, generacion: number)
	if player.Parent then
		emitir(player, EstadoInvocacion.Fin(emisorDe(player), summonId(player, generacion), generacion))
		contar("envios_estado")
	end
end

-- La ruta de una entidad que se va: cancelada (lo que llegue tarde se
-- descarta) y la Path destruida.
local function soltarNavegacion(e: Entidad)
	Nav.Cancelar(e.Nav)
	local r = e.Ruta
	e.Ruta = nil
	if r then
		r:Destroy()
	end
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
	sobrecargas[player] = nil -- se cancela con su entidad
	soltarNavegacion(e)
	mandarFin(player, e.Generacion)
	SummonerHabilidades.Limpiar(e.Combatiente)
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
local paramsLugar = RaycastParams.new()
paramsLugar.FilterType = Enum.RaycastFilterType.Exclude

-- Dónde aparece (o se reubica) la entidad: el primer lugar alrededor del
-- dueño con línea libre desde él (no del otro lado de una pared o una puerta
-- cerrada), suelo debajo y poco desnivel (ReglasInvocacion). nil = ninguno
-- sirve: la invocación falla y se reembolsa.
local function lugarDeAparicion(duenio: Combatiente): CFrame?
	local base = duenio.Raiz.CFrame
	local origen = base.Position
	paramsLugar.FilterDescendantsInstances = { duenio.Modelo, obtenerCarpeta() }
	paramsLugar.RespectCanCollide = true
	local candidatos = ReglasInvocacion.Candidatos(B.Invocacion.DistanciaAparicion)
	local evaluaciones: { ReglasInvocacion.Evaluacion } = {}
	local puntos: { Vector3 } = {}
	local pies = origen.Y - 3
	for i, desplazamiento in candidatos do
		local punto = (base * CFrame.new(desplazamiento)).Position
		puntos[i] = punto
		local pared = Workspace:Raycast(origen, punto - origen, paramsLugar) ~= nil
		local suelo = Workspace:Raycast(punto + Vector3.new(0, 3, 0), Vector3.new(0, -12, 0), paramsLugar)
		evaluaciones[i] = {
			ParedEnMedio = pared,
			Suelo = if suelo then suelo.Position.Y else nil,
			AlturaDuenio = pies,
		}
	end
	local elegido = ReglasInvocacion.Elegir(evaluaciones)
	if not elegido then
		return nil
	end
	local suelo = evaluaciones[elegido].Suelo :: number
	local p = puntos[elegido]
	local pos = Vector3.new(p.X, suelo + 3, p.Z)
	return CFrame.lookAt(pos, pos + base.LookVector * Vector3.new(1, 0, 1) + Vector3.new(0, 0, 0.001))
end

-- ¿Se puede invocar donde está el dueño? Zona (ZoneConfig.SinInvocaciones)
-- o área con la etiqueta (ReglasInvocacion.Etiqueta). Hoy ninguna lo usa.
local function invocacionPermitida(duenio: Combatiente): (boolean, string?)
	local zonaId = Workspace:GetAttribute("Zona")
	local zona = if type(zonaId) == "string" then ZoneConfig.Zonas[zonaId] else nil
	local area = false
	local pos = duenio.Raiz.Position
	for _, marcada in CollectionService:GetTagged(ReglasInvocacion.Etiqueta) do
		if marcada:IsA("BasePart") and BandoManager.DentroDeArea(marcada, pos) then
			area = true
			break
		end
	end
	return ReglasInvocacion.Permitida({
		ZonaProhibe = zona ~= nil and zona.SinInvocaciones == true,
		AreaProhibe = area,
	})
end

-- La skin de la próxima invocación de ese arquetipo (lo guardado, validado).
local function skinDe(player: Player, arquetipo: Arquetipo): string
	local datos = DataManager.GetData(player)
	return SummonerConfig.SkinsEfectivas(if datos then datos.SummonerSkins else nil)[arquetipo]
		or SummonerConfig.Arquetipos[arquetipo :: any].SkinPorDefecto
end

local function armarRig(player: Player, arquetipo: Arquetipo, cframe: CFrame, generacion: number): Model
	local def = SummonerConfig.Arquetipos[arquetipo :: any]
	local color = COLORES[arquetipo]
	local modelo = Instance.new("Model")
	modelo.Name = `{def.Nombre} de {player.Name}`
	local raiz = parte("HumanoidRootPart", Vector3.new(2, 2, 1), color, modelo)
	raiz.Transparency = 1
	raiz.Massless = false
	-- La raíz choca con el mundo: la entidad no atraviesa paredes ni puertas
	-- aunque un MoveTo apunte del otro lado (las piezas cosméticas no chocan).
	raiz.CanCollide = true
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
	-- Solo estética: la skin no toca estadísticas, alcance ni hitbox.
	modelo:SetAttribute("Skin", skinDe(player, arquetipo))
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
	local permitida, porQue = invocacionPermitida(c)
	if not permitida then
		return porQue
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
	-- Panel: «invocando» / «reemplazando» (la Foto llega al confirmar).
	emitir(player, EstadoInvocacion.Ciclo(emisorDe(player), summonId(player, generacion), generacion, ciclo.Estado))
	-- El modelo queda afuera del pcall: si algo falla después de armarlo, se
	-- destruye igual (no queda un modelo huérfano en el mundo; hallazgo 6).
	local modelo: Model? = nil
	local ok, resultado = pcall(function(): Combatiente?
		local lugar = lugarDeAparicion(c)
		if not lugar then
			return nil
		end
		local armado = armarRig(player, arquetipo, lugar, generacion)
		modelo = armado
		local def = SummonerConfig.Arquetipos[arquetipo :: any]
		return CombatManager.RegistrarInvocacion(
			c,
			armado,
			def.Nombre,
			SummonerConfig.StatsDe(arquetipo :: any, c.Nivel) :: any
		)
	end)
	local inv: Combatiente? = if ok then resultado else nil
	if not ok then
		warn(`[Summoner] No se pudo invocar para {player.Name}: {resultado}`)
	end
	if inv and CicloInvocacion.Confirmar(ciclo, generacion) then
		entidades[player] = {
			Generacion = generacion,
			Arquetipo = arquetipo,
			Combatiente = inv,
			Orden = IAInvocacion.OrdenInicial :: string,
			Objetivo = nil,
			Protegido = nil,
			UltimoAtaque = 0,
			UltimoMovimiento = 0,
			Nav = Nav.Nueva(),
			Ruta = nil,
			PresupuestoPropio = Nav.NuevoPresupuesto(1, 2),
			Instancia = CombatManager.InstanciaDe(c),
			EstadoIA = "Quieta",
		}
		porCombatiente[inv] = player
		player:SetAttribute("InvocacionArquetipo", arquetipo)
		mandarFoto(player)
		return
	end
	-- Falló o quedó obsoleta mientras se armaba.
	if inv then
		CombatManager.QuitarInvocacion(inv)
	end
	local huerfano = modelo
	if huerfano and huerfano.Parent then
		huerfano:Destroy()
	end
	-- Panel: no quedó nada (un Fin de la que no llegó a existir).
	mandarFin(player, generacion)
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
-- IA (docs/summoner.md §4.6). Decide IAInvocacion (puro); acá se aplica.
------------------------------------------------------------------------

local function agresorDe(c: Combatiente?, t: number): Combatiente?
	local a = c and agresores[c]
	if a and t - a.Cuando <= MEMORIA_AGRESION then
		return a.Fuente
	end
	return nil
end

local function distanciaEntre(a: Combatiente, b: Combatiente): number
	return (a.Raiz.Position - b.Raiz.Position).Magnitude
end

-- Lleva la entidad junto al dueño. Es la EXCEPCIÓN, no la forma de
-- esquivar obstáculos (para eso está la ruta): la piden la correa (más de 90
-- studs) o la recuperación tras varios fallos seguidos de navegación. Es un
-- modelo del servidor, no el personaje de nadie: no pasa por el anti-cheat.
-- El destino es un lugar con suelo junto al dueño (lugarDeAparicion) y, por
-- construcción, en su misma instancia; si la instancia cambió, se retira.
local function reubicar(player: Player, e: Entidad, duenio: Combatiente): boolean
	local inv = e.Combatiente
	if CombatManager.InstanciaDe(duenio) ~= e.Instancia then
		SummonerManager.Retirar(player)
		return true
	end
	local lugar = lugarDeAparicion(duenio)
	if not lugar then
		return false
	end
	local modelo = inv.Modelo
	modelo:PivotTo(lugar)
	e.Objetivo = nil
	Nav.Recuperado(e.Nav, ahora())
	contar("recuperaciones")
	return true
end

-- El objetivo de este paso: el vigente si sigue siendo atacable; si no, el
-- que corresponda a la orden.
local function objetivoDe(e: Entidad, duenio: Combatiente, t: number): Combatiente?
	local inv = e.Combatiente
	local actual = e.Objetivo
	if actual and CombatManager.PuedeAtacarA(inv, actual) then
		return actual
	end
	e.Objetivo = nil
	if e.Orden == "Atacar" then
		-- El objetivo mandado ya no está: vuelve a la de por defecto.
		e.Orden = IAInvocacion.OrdenInicial :: string
	end
	local candidato: Combatiente? = nil
	contar("busquedas_objetivo")
	if e.Orden == "DefenderDuenio" or e.Orden == "Mantener" then
		candidato = agresorDe(duenio, t) or agresorDe(inv, t)
	elseif e.Orden == "DefenderAliado" then
		candidato = agresorDe(e.Protegido, t) or agresorDe(inv, t)
	end
	if candidato and CombatManager.PuedeAtacarA(inv, candidato) then
		e.Objetivo = candidato
		return candidato
	end
	return nil
end

------------------------------------------------------------------------
-- Navegación (hito K.1): directo si hay camino libre; si no, ruta de
-- PathfindingService con presupuesto, intervalo mínimo y backoff.
------------------------------------------------------------------------

local paramsCamino = RaycastParams.new()
paramsCamino.FilterType = Enum.RaycastFilterType.Exclude
paramsCamino.RespectCanCollide = true

-- ¿Hay pared entre la entidad y el destino? Dos rayos (pies y pecho) que
-- respetan CanCollide: una puerta cerrada o un límite de mazmorra bloquean;
-- la decoración sin colisión, no. Se ignoran los combatientes (no son
-- paredes: los rodea el Humanoid) y las invocaciones.
local function caminoLibre(e: Entidad, destino: Vector3, excluir: { Instance }): boolean
	local raiz = e.Combatiente.Raiz.Position
	paramsCamino.FilterDescendantsInstances = excluir
	paramsCamino.RespectCanCollide = true
	for _, alto in { -1.5, 1 } do
		local desde = raiz + Vector3.new(0, alto, 0)
		local hasta = destino + Vector3.new(0, alto, 0)
		if Workspace:Raycast(desde, hasta - desde, paramsCamino) then
			return false
		end
	end
	-- Suelo a lo largo del camino (revisión del hito K, hallazgo 3): un pozo,
	-- una cornisa o un desnivel grande no son «camino libre» aunque no haya
	-- pared; ahí decide la ruta de PathfindingService.
	local plano = Vector3.new(destino.X - raiz.X, 0, destino.Z - raiz.Z)
	local largo = plano.Magnitude
	if largo < 1 then
		return true
	end
	local muestras = math.clamp(math.ceil(largo / 4), 1, 12)
	local pies = raiz.Y - 3
	for i = 1, muestras do
		local punto = raiz + plano * (i / muestras)
		local suelo = Workspace:Raycast(punto + Vector3.new(0, 2, 0), Vector3.new(0, -14, 0), paramsCamino)
		if not suelo or math.abs(suelo.Position.Y - pies) > ReglasInvocacion.DesnivelMaximo then
			return false
		end
	end
	return true
end

local function rutaDe(e: Entidad): Path
	local r = e.Ruta
	if not r then
		r = PathfindingService:CreatePath({
			AgentRadius = B.Navegacion.RadioAgente,
			AgentHeight = B.Navegacion.AltoAgente,
			AgentCanJump = false,
			AgentCanClimb = false,
			WaypointSpacing = 4,
		})
		e.Ruta = r
	end
	return r :: Path
end

-- Pide la ruta sin frenar la IA (ComputeAsync cede el hilo). La respuesta
-- solo se usa si la entidad, su generación y el número de pedido siguen
-- siendo los mismos (NavegacionInvocacion.Responder).
local function pedirRuta(player: Player, e: Entidad, destino: Vector3, t: number)
	local numero = Nav.Pedir(e.Nav, destino, t, Nav.Defecto)
	local desde = e.Combatiente.Raiz.Position
	local ruta = rutaDe(e)
	contar("rutas_pedidas")
	task.spawn(function()
		local inicio = os.clock()
		local ok = pcall(function()
			ruta:ComputeAsync(desde, destino)
		end)
		maximo("ruta_ms", (os.clock() - inicio) * 1000)
		-- Terminó el cálculo sobre esta Path (sirva o no): se puede pedir otro.
		Nav.Termino(e.Nav)
		local vigente = entidades[player]
		if vigente ~= e or not e.Combatiente.Modelo.Parent then
			return -- la entidad ya no está: nada que hacer
		end
		local puntos: { Vector3 } = {}
		local exito = ok and ruta.Status == Enum.PathStatus.Success
		if exito then
			for _, w in ruta:GetWaypoints() do
				table.insert(puntos, w.Position)
			end
		end
		if not exito then
			contar("rutas_fallidas")
		end
		Nav.Responder(e.Nav, numero, exito, puntos, ahora(), Nav.Defecto)
	end)
end

-- Mueve la entidad hacia `destino` este paso. `excluir`: los modelos que no
-- cuentan como pared (la entidad, el dueño, el objetivo).
local function moverHacia(player: Player, e: Entidad, destino: Vector3, t: number, excluir: { Instance })
	local inv = e.Combatiente
	local n = e.Nav
	-- Bloqueo con ruta (puerta que se cerró, otro cuerpo): cancela y cuenta.
	Nav.Avance(n, inv.Raiz.Position, t, Nav.Defecto)
	local accion = Nav.Decidir(n, destino, caminoLibre(e, destino, excluir), t, Nav.Defecto)
	if accion == "MoverDirecto" then
		if t - e.UltimoMovimiento >= B.IA.RecalculoRuta then
			e.UltimoMovimiento = t
			inv.Humanoid:MoveTo(destino)
		end
	elseif accion == "SeguirRuta" then
		local punto = Nav.Siguiente(n, inv.Raiz.Position, Nav.Defecto)
		if punto then
			inv.Humanoid:MoveTo(punto)
		end
	else
		-- Sin camino directo ni ruta todavía: se frena (no sigue caminando
		-- hacia el último destino directo; revisión del hito K, hallazgo 2).
		inv.Humanoid:MoveTo(inv.Raiz.Position)
		if accion == "PedirRuta" then
			-- Primero el presupuesto propio y después el global.
			if Nav.Gastar(e.PresupuestoPropio, t) and Nav.Gastar(presupuestoRutas, t) then
				pedirRuta(player, e, destino, t)
			else
				contar("rutas_sin_presupuesto")
			end
		elseif accion == "Recuperar" then
			-- Varios fallos seguidos y lejos del dueño: excepción. Cerca del
			-- dueño no se teletransporta: espera (backoff) a que se libere.
			local duenio = inv.Duenio
			if duenio and (inv.Raiz.Position - duenio.Raiz.Position).Magnitude > B.IA.DistanciaSeguir * 2 then
				if not reubicar(player, e, duenio) then
					Nav.RecuperacionFallida(n, t, Nav.Defecto)
				end
			else
				Nav.Recuperado(n, t)
				n.ProximoPedido = t + Nav.Defecto.BackoffMaximo
			end
		end
	end
end

local function pasoIA(player: Player, e: Entidad, t: number)
	local inv = e.Combatiente
	local duenio = inv.Duenio
	if not duenio or duenio.Estado == "Dead" or inv.Estado == "Dead" then
		return
	end
	-- El dueño cambió de instancia (entró a una mazmorra, salió de la
	-- arena): la entidad no lo sigue a otra instancia; se retira.
	if CombatManager.InstanciaDe(duenio) ~= e.Instancia then
		SummonerManager.Retirar(player)
		return
	end
	-- Zona o área sin invocaciones (cambio de zona): la entidad se retira.
	local permitida, porQue = invocacionPermitida(duenio)
	if not permitida then
		SummonerManager.Retirar(player)
		if porQue then
			CombatManager.Anunciar(duenio, porQue)
		end
		return
	end
	-- Autoridad del servidor sobre la física de la entidad, aunque algo la
	-- haya cambiado (p. ej. una pieza suelta que tocó un jugador).
	local raiz = inv.Raiz
	if raiz:CanSetNetworkOwnership() and raiz:GetNetworkOwner() ~= nil then
		raiz:SetNetworkOwner(nil)
	end
	local def = SummonerConfig.Arquetipos[e.Arquetipo :: any]
	local orden: IAInvocacion.Orden = e.Orden :: any
	local objetivo = if IAInvocacion.Pelea(orden) then objetivoDe(e, duenio, t) else e.Objetivo
	local auto = def.IA.Autoataque
	local distDuenio = distanciaEntre(inv, duenio)
	local accion = IAInvocacion.Decidir({
		Orden = orden,
		DistDuenio = distDuenio,
		DistObjetivo = if objetivo then distanciaEntre(inv, objetivo) else nil,
		RangoAtaque = if auto then auto.Rango else nil,
		DistanciaCombate = def.IA.DistanciaCombate,
		Controlado = CombatManager.Controlado(inv),
		AtaqueListo = if auto
			then IAInvocacion.AtaqueListo(
				e.UltimoAtaque,
				t,
				auto.Cadencia,
				SummonerHabilidades.Aceleracion(inv, t) / CombatManager.FactorCadencia(inv)
			)
			else false,
	}, B.IA)

	-- Clave de navegación: cambiar de objetivo, orden, generación o instancia
	-- cancela la ruta vieja.
	Nav.CambiarClave(
		e.Nav,
		Nav.Clave(e.Generacion, e.Orden, if objetivo then objetivo.Modelo:GetFullName() else nil, e.Instancia)
	)
	local excluir: { Instance } = { inv.Modelo, duenio.Modelo }
	if objetivo then
		table.insert(excluir, objetivo.Modelo)
	end

	e.EstadoIA = TEXTO_IA[accion] or accion
	if e.Nav.Modo == "Ruta" and (accion == "Seguir" or accion == "Volver" or accion == "Acercarse") then
		e.EstadoIA ..= " (ruta)"
	end
	if accion == "Reubicar" then
		reubicar(player, e, duenio)
	elseif accion == "SoltarObjetivo" then
		e.Objetivo = nil
	elseif accion == "Seguir" or accion == "Volver" then
		if accion == "Volver" then
			e.Objetivo = nil
		end
		local atras = duenio.Raiz.CFrame * CFrame.new(3, 0, 4)
		moverHacia(player, e, atras.Position, t, excluir)
	elseif accion == "Acercarse" and objetivo then
		local desde = objetivo.Raiz.Position
		local hacia = inv.Raiz.Position - desde
		local dir = if hacia.Magnitude > 0.01 then hacia.Unit else Vector3.new(0, 0, 1)
		moverHacia(player, e, desde + dir * math.max(def.IA.DistanciaCombate - 1, 2), t, excluir)
	elseif accion == "Atacar" and objetivo and auto then
		inv.Humanoid:MoveTo(inv.Raiz.Position) -- frena
		if
			CombatManager.AutoataqueInvocacion(
				inv,
				objetivo,
				auto.Escuela,
				auto.Base,
				auto.Escala,
				auto.Factor,
				auto.Rango
			)
		then
			e.UltimoAtaque = t
			SummonerHabilidades.AlAtacar(inv, objetivo, t)
		end
	end
	if e.Orden == "Volver" and distDuenio <= B.IA.DistanciaSeguir then
		e.Orden = "Seguir" -- llegó
	end
end

------------------------------------------------------------------------
-- Órdenes (AccionesClase: una acción por orden, con el objetivo como dato)
------------------------------------------------------------------------

-- Un combatiente a partir de lo que mandó el cliente: un Model registrado.
local function combatienteDe(dato: unknown): Combatiente?
	if typeof(dato) ~= "Instance" then
		return nil
	end
	local inst = dato :: Instance
	if not inst:IsA("Model") or not inst:IsDescendantOf(Workspace) then
		return nil
	end
	return CombatManager.Obtener(inst)
end

function SummonerManager.Ordenar(player: Player, orden: string, dato: unknown): boolean
	if not IAInvocacion.ValidarOrden(orden) then
		return false
	end
	local inv = SummonerManager.Activa(player)
	local e = entidades[player]
	if not inv or not e or e.Combatiente ~= inv then
		return false
	end
	local duenio = inv.Duenio
	if not duenio then
		return false
	end
	if orden == "Retirar" then
		return SummonerManager.Retirar(player)
	end
	if orden == "Atacar" then
		local o = combatienteDe(dato)
		if not o or not CombatManager.PuedeAtacarA(inv, o) then
			return false
		end
		if distanciaEntre(duenio, o) > B.IA.DistanciaEnganche then
			CombatManager.Anunciar(duenio, "Está demasiado lejos.")
			return false
		end
		e.Objetivo = o
	elseif orden == "DefenderAliado" then
		local o = combatienteDe(dato)
		local aliado = o and o.Player
		if not o or not aliado or o.EsInvocacion then
			return false
		end
		if aliado ~= player and not GrupoManager.MismoGrupo(player, aliado) then
			return false -- solo alguien de su grupo (o él mismo)
		end
		if distanciaEntre(duenio, o) > B.IA.DistanciaEnganche then
			return false
		end
		e.Protegido = o
		e.Objetivo = nil
	elseif not IAInvocacion.Pelea(orden :: any) then
		e.Objetivo = nil
	end
	e.Orden = orden
	inv.Modelo:SetAttribute("Orden", orden)
	return true
end

------------------------------------------------------------------------
-- Personales (hito G): Transferencia Vital y Sobrecarga del Nexo
------------------------------------------------------------------------

local function modoDe(player: Player): string
	return modos[player] or "Cura"
end

local function puedeTransferir(c: Combatiente, _hab: any): string?
	local player = c.Player
	if not player or c.EsInvocacion then
		return "No podés."
	end
	local inv = SummonerManager.Activa(player)
	if not inv then
		return "Necesitás una entidad invocada."
	end
	if modoDe(player) == "Sacrificio" then
		return nil
	end
	local vida = c.Humanoid.Health
	if vida < B.Transferencia.VidaMinima then
		return "No te queda vida para transferir."
	end
	if math.floor(vida * B.Transferencia.FraccionVidaActual) < 1 then
		return "No te queda vida para transferir."
	end
	if inv.Humanoid.Health >= inv.Humanoid.MaxHealth then
		return "Tu entidad está entera."
	end
	return nil
end

-- Modo Cura: el dueño entrega el 25 % de su vida ACTUAL (nunca hasta morir:
-- queda con al menos 1) y la entidad se cura eso mismo, sin pasar su máximo.
-- Modo Sacrificio: la entidad se retira UNA vez y el dueño recupera maná.
local function transferir(c: Combatiente, hab: any)
	local player = c.Player
	local inv = player and SummonerManager.Activa(player)
	if not player or not inv then
		CombatManager.Reembolsar(c, hab)
		return
	end
	if modoDe(player) == "Sacrificio" then
		-- Primero se consume la entidad; si ya no estaba, no hay maná.
		if not SummonerManager.Retirar(player) then
			CombatManager.Reembolsar(c, hab)
			return
		end
		local mana = math.floor(c.Stats.ManaMax * B.Transferencia.FraccionManaSacrificio)
		CombatManager.AplicarEfecto(c, c, { Tipo = "Recurso", Cantidad = mana } :: any, hab.Id)
		CombatManager.Anunciar(c, `+{mana} maná`)
		return
	end
	local vida = c.Humanoid.Health
	local costo = math.min(math.floor(vida * B.Transferencia.FraccionVidaActual), math.floor(vida) - 1)
	if costo < 1 then
		CombatManager.Reembolsar(c, hab)
		return
	end
	c.Humanoid.Health = vida - costo -- directo: no es daño (sin amenaza ni muerte)
	CombatManager.Curar(c, inv, costo)
	CombatManager.EmitirVisual(inv.Raiz.Position, "Impacto", inv.Modelo, hab.Id)
end

-- Escala visual de la entidad: solo las piezas cosméticas (la raíz, que es
-- la hitbox, no cambia: ni alcance, ni daño, ni velocidad).
local function escalarCosmetico(inv: Combatiente, factor: number, s: Sobrecarga)
	local raiz = inv.Raiz
	for _, p in inv.Modelo:GetDescendants() do
		if p:IsA("BasePart") and p ~= raiz then
			local original = s.Originales[p]
			if not original then
				original = { Size = p.Size, Offset = raiz.CFrame:ToObjectSpace(p.CFrame) }
				s.Originales[p] = original
			end
			local soldaduras: { WeldConstraint } = {}
			for _, w in p:GetChildren() do
				if w:IsA("WeldConstraint") then
					table.insert(soldaduras, w)
				end
			end
			for _, w in raiz:GetChildren() do
				if w:IsA("WeldConstraint") and w.Part1 == p then
					table.insert(soldaduras, w)
				end
			end
			for _, w in soldaduras do
				w.Enabled = false
			end
			local o = original.Offset
			p.Size = original.Size * factor
			p.CFrame = raiz.CFrame * (CFrame.new(o.Position * factor) * o.Rotation)
			for _, w in soldaduras do
				w.Enabled = true
			end
		end
	end
end

local function puedeSobrecargar(c: Combatiente, _hab: any): string?
	local player = c.Player
	if not player or c.EsInvocacion or not SummonerManager.Activa(player) then
		return "Necesitás una entidad invocada."
	end
	local s = sobrecargas[player]
	if s and s.Hasta > ahora() then
		return "La Sobrecarga ya está activa." -- no se apila
	end
	return nil
end

local function sobrecargar(c: Combatiente, hab: any)
	local player = c.Player
	local inv = player and SummonerManager.Activa(player)
	local e = player and entidades[player]
	if not player or not inv or not e then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local b = B.SobrecargaNexo
	local s: Sobrecarga = { Generacion = e.Generacion, Hasta = ahora() + b.Duracion, Originales = {} }
	sobrecargas[player] = s
	CombatManager.OtorgarEstado(inv, "InmuneControl", b.Duracion)
	pcall(escalarCosmetico, inv, b.EscalaVisual, s)
	inv.Modelo:SetAttribute("Sobrecarga", true)
	CombatManager.Anunciar(inv, "¡Sobrecarga del Nexo!")
	task.delay(b.Duracion, function()
		-- Vence solo si sigue siendo ESA (misma generación y misma activación).
		if sobrecargas[player] ~= s then
			return
		end
		sobrecargas[player] = nil
		local actual = entidades[player]
		if actual and actual.Generacion == s.Generacion and actual.Combatiente.Modelo.Parent then
			pcall(escalarCosmetico, actual.Combatiente, 1, s)
			actual.Combatiente.Modelo:SetAttribute("Sobrecarga", nil)
		end
	end)
end

-- ¿La Sobrecarga del Nexo está activa para la entidad `inv`?
local function enSobrecarga(inv: Combatiente): boolean
	local player = porCombatiente[inv]
	local s = player and sobrecargas[player]
	local e = player and entidades[player]
	return s ~= nil and e ~= nil and e.Combatiente == inv and s.Generacion == e.Generacion and s.Hasta > ahora()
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

	SummonerHabilidades.Registrar()

	CombatManager.RegistrarEspecial("TransferenciaVital", {
		Puede = function(c: Combatiente, hab: any): string?
			return puedeTransferir(c, hab)
		end,
		Hacer = function(c: Combatiente, hab: any)
			transferir(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("SobrecargaNexo", {
		Puede = function(c: Combatiente, hab: any): string?
			return puedeSobrecargar(c, hab)
		end,
		Hacer = function(c: Combatiente, hab: any)
			sobrecargar(c, hab)
		end,
	})
	-- Barras del Summoner: las arma la entidad activa (las del perfil no
	-- cuentan). Las demás clases siguen con su lista guardada.
	CombatManager.SetBarrasDe(function(player: Player, datos: any): { string }
		if datos.Clase == "Summoner" then
			local _, arquetipo = SummonerManager.Activa(player)
			return SummonerConfig.BarrasDerivadas(arquetipo)
		end
		return DataManager.Barras(datos)
	end)

	-- ×0,5 a las habilidades de la entidad que empiezan durante la Sobrecarga.
	CombatManager.SetFactorRecargaInvocacion(function(inv: Combatiente, hab: any): number
		if hab.Dueno == "Invocacion" and enSobrecarga(inv) then
			return B.SobrecargaNexo.FactorRecarga
		end
		return 1
	end)
	-- Gran Maestro (NPC-040): NpcManager ya validó la cercanía y la facción.
	NpcManager.RegistrarAccion("SummonerConsejo", function(player: Player): boolean
		local c = CombatManager.DeJugador(player)
		if not c then
			return false -- caído o reapareciendo (hallazgo 8)
		end
		CombatManager.Anunciar(
			c,
			"Una entidad a la vez: elegila en el selector, dale órdenes y usá sus habilidades desde las barras."
		)
		return true
	end)
	for _, arq in SummonerConfig.OrdenArquetipos do
		NpcManager.RegistrarAccion(`SummonerSkin{arq}`, function(player: Player): boolean
			local datos = DataManager.GetData(player)
			if not datos or datos.Clase ~= "Summoner" then
				return false
			end
			local actual = skinDe(player, arq)
			local siguiente = SummonerConfig.SiguienteSkin(arq, actual)
			local c = CombatManager.DeJugador(player)
			if not siguiente then
				if c then
					CombatManager.Anunciar(c, "No hay otra apariencia disponible todavía.")
				end
				return false
			end
			-- Por DataManager: guarda en el perfil y avisa al cliente (K.4).
			if not DataManager.ElegirSkinSummoner(player, arq, siguiente) then
				return false
			end
			if c then
				CombatManager.Anunciar(c, "Apariencia elegida: se verá en la próxima invocación.")
			end
			return true
		end)
	end

	-- Elegir una skin concreta desde el panel (hito K.4): "ARQUETIPO:SkinId".
	-- Solo junto al Gran Maestro (NPC-040) y con la clase Summoner (lo exige
	-- AccionesClase). Idempotente: repetir el pedido no cambia nada más.
	AccionesClase.Registrar("Summoner", "ElegirSkin", function(player: Player, dato: unknown)
		local c = CombatManager.DeJugador(player)
		if type(dato) ~= "string" or #dato > 64 then
			return
		end
		local arquetipo, skinId = string.match(dato, "^(%u+):(%w+)$")
		if not arquetipo or not skinId then
			return
		end
		if not NpcManager.CercaDeArquetipo(player, "SummonerGrandMaster") then
			if c then
				CombatManager.Anunciar(c, "Elegí la apariencia junto al Gran Maestro Invocador.")
			end
			return
		end
		local ok = DataManager.ElegirSkinSummoner(player, arquetipo, skinId)
		if c then
			CombatManager.Anunciar(
				c,
				if ok
					then "Apariencia elegida: se verá en la próxima invocación."
					else "Esa apariencia no está disponible."
			)
		end
	end, 0.5)

	-- El panel pide la foto al abrirse (por si se armó después de la última
	-- invocación). Solo la de SU entidad; con espera.
	AccionesClase.Registrar("Summoner", "PedirEstado", function(player: Player, _dato: unknown)
		mandarFoto(player)
	end, 1)

	AccionesClase.Registrar("Summoner", "ModoTransferencia", function(player: Player, dato: unknown)
		if dato == "Cura" or dato == "Sacrificio" then
			modos[player] = dato :: string
			player:SetAttribute("ModoTransferencia", dato)
		end
	end, 0.25)

	for _, orden: string in IAInvocacion.Ordenes :: { any } do
		AccionesClase.Registrar("Summoner", orden, function(player: Player, dato: unknown)
			SummonerManager.Ordenar(player, orden, dato)
		end, IAInvocacion.EsperaOrden)
	end

	-- Quién le pega a quién (para «Defender»): solo combatientes de jugador
	-- y las invocaciones.
	CombatManager.DanioAplicado:Connect(function(fuente: Combatiente?, objetivo: Combatiente)
		if fuente and fuente ~= objetivo and (objetivo.Player or objetivo.EsInvocacion) then
			agresores[objetivo] = { Fuente = fuente, Cuando = ahora() }
		end
	end)

	local acumulado = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acumulado += dt
		if acumulado < B.IA.Tick then
			return
		end
		acumulado = 0
		local t = ahora()
		if diagnosticoActivo() then
			local n = 0
			for _ in entidades do
				n += 1
			end
			maximo("invocaciones_activas", n)
			contar("pasos_ia", n)
			local linea = MedidorRendimiento.Frame(medidor, os.clock())
			if linea then
				print(`[Summoner] diagnóstico: {linea}`)
			end
		end
		for player, e in entidades do
			local ok, err = pcall(function(): nil
				pasoIA(player, e, t)
				return nil
			end)
			if not ok then
				warn(`[Summoner] IA de {player.Name}: {err}`)
			end
			-- Panel del dueño: solo lo que cambió, con límite de frecuencia.
			if entidades[player] == e then
				local p = EstadoInvocacion.Cambio(
					emisorDe(player),
					summonId(player, e.Generacion),
					e.Generacion,
					camposDe(player, e),
					t
				)
				if p then
					emitir(player, p)
					contar("envios_estado")
				end
			end
		end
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
					soltarNavegacion(e)
					mandarFin(duenio, g)
					entidades[duenio] = nil
					porCombatiente[c] = nil
					sobrecargas[duenio] = nil
					SummonerHabilidades.Limpiar(c)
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
		emisores[player] = nil
		modos[player] = nil
		sobrecargas[player] = nil
	end)

	game:BindToClose(function()
		for player in ciclos do
			quitarEntidad(player, nil)
		end
	end)
end

return SummonerManager
