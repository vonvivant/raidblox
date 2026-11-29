--!strict
-- AsedioManager: castillos de hermandad y asedios (NPC-039 Estratega de Asedio).
--
-- Un castillo es de **una hermandad a la vez y en todos los servidores**, así
-- que la verdad vive en un DataStore global (`Castillos_v1`), una clave por
-- castillo, y toda transición pasa por `UpdateAsync`. Es el mismo patrón que
-- las parcelas, por el mismo motivo: dos servidores no pueden tener cada uno su
-- propia idea de quién es el dueño.
--
-- Declarar un asedio lo paga de su bolsillo quien lo organiza (un oficial o el
-- líder), no el banco de la hermandad: el banco es de todos y la guerra la
-- decide quien manda. Se **cobra primero y después se escribe**, con devolución
-- si la escritura no entra, igual que en las parcelas.
--
-- El asedio se agenda con aviso (12 h, o 3 min en Studio) para que los
-- defensores puedan juntarse. Un asedio sorpresa sería solo una forma de robar
-- castillos de madrugada.
--
-- Lo que gana la hermandad dueña es **acceso exclusivo** hasta el próximo
-- asedio: a quien no sea de la hermandad, el recinto lo empuja afuera. En la
-- ventana del asedio el exclusivo se cae, porque de eso se trata un asedio.
--
-- En la ventana del asedio aparece el **núcleo** del castillo: un objetivo con
-- mucha vida que **solo puede golpear la hermandad atacante** (CombatManager lo
-- respeta con el campo `SoloLoAtaca` del combatiente). Si cae, el castillo
-- cambia de dueño; si la ventana termina, lo conserva quien lo tenía. Fuera de
-- la ventana el núcleo existe pero no se puede tocar.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local CFG = require(ReplicatedStorage.Configs.AsedioConfig)
local Pruebas = require(ReplicatedStorage.Modules.Pruebas)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local Types = require(ReplicatedStorage.Shared.Types)
local AntiCheat = require(script.Parent.Parent.AntiCheat)
local DataManager = require(script.Parent.Parent.DataManager)
local Buzon = require(script.Parent.Parent.Buzon)
local NpcManager = require(script.Parent.Parent.NpcManager)
local HermandadManager = require(script.Parent.Parent.HermandadManager)
local CombatManager = require(script.Parent.Parent.Combate.CombatManager)
local Estadisticas = require(script.Parent.Parent.Combate.Estadisticas)
local ZoneManager = require(script.Parent.Parent.ZoneManager)

type Castillo = CFG.Castillo

-- Lo que se guarda de cada castillo. Todo opcional: un castillo sin registro es
-- un castillo sin dueño.
type Registro = {
	Id: string,
	Dueno: string?, -- id de la hermandad
	DuenoNombre: string?,
	Desde: number?,
	-- Asedio declarado (o el último, si ya terminó).
	Asedio: { Hermandad: string, HermandadNombre: string, Declaro: number, Empieza: number, Termina: number }?,
	UltimoAsedio: number?,
	-- Último día que se pagó la renta, para no pagarla dos veces.
	RentaDia: number?,
}

local AsedioManager = {}

local NOMBRE_STORE = "Castillos_v1"
local REFRESCO = 60 -- segundos que vale una lectura en caché

local store: DataStore? = nil
local sinCache: DataStoreGetOptions? = nil
local iniciado = false
local enCurso: { [Player]: boolean } = {}
local cache: { [string]: { hora: number, registro: Registro? } } = {}
-- Cuándo se le avisó por última vez a cada jugador que el recinto no es suyo.
local ultimoAvisoRecinto: { [Player]: number } = {}
local AVISO_RECINTO = 8 -- segundos entre avisos del recinto, por jugador

local function avisar(player: Player, texto: string, tipo: string?)
	if player.Parent == Players then
		NetworkBridge.Server.FireClient("Notificacion", player, texto, tipo or "Error")
	end
end

local function conReintentos<T>(intentos: number, fn: () -> T): (boolean, T?)
	local espera = 0.5
	for intento = 1, intentos do
		local ok, resultado = pcall(fn)
		if ok then
			return true, resultado
		end
		warn(`[Asedios] Intento {intento}/{intentos} falló: {resultado}`)
		if intento < intentos then
			task.wait(espera)
			espera *= 2
		end
	end
	return false, nil
end

local function obtenerStore(): DataStore
	assert(store, "AsedioManager.Init() no se llamó")
	return store
end

local function clave(id: string): string
	return `C_{id}`
end

local function leer(id: string, frescura: number?): Registro?
	local guardado = cache[id]
	local vale = frescura or REFRESCO
	if guardado and os.clock() - guardado.hora <= vale then
		return guardado.registro
	end
	local ok, valor = conReintentos(3, function()
		return obtenerStore():GetAsync(clave(id), sinCache)
	end)
	if not ok then
		return if guardado then guardado.registro else nil
	end
	local registro = if typeof(valor) == "table" then valor :: Registro else nil
	cache[id] = { hora = os.clock(), registro = registro }
	return registro
end

-- Aplica `cambiar` al castillo. Devuelve (ganó, registro). No cede el hilo
-- adentro de `cambiar`.
local function escribir(id: string, cambiar: (Registro?) -> Registro?): (boolean, Registro?)
	local escrito: Registro? = nil
	local gano = false
	local ok = conReintentos(3, function()
		escrito = nil
		gano = false
		obtenerStore():UpdateAsync(clave(id), function(actual: Registro?): Registro?
			local nuevo = cambiar(actual)
			if nuevo == nil then
				return nil
			end
			escrito = nuevo
			gano = true
			return nuevo
		end)
		return true
	end)
	if ok and gano then
		cache[id] = { hora = os.clock(), registro = escrito }
		return true, escrito
	end
	return false, nil
end

-- Estado del castillo como lo mira AsedioConfig (sin los nombres).
local function comoEstado(registro: Registro?): CFG.Estado?
	if not registro then
		return nil
	end
	local asedio = registro.Asedio
	return {
		Dueno = registro.Dueno,
		Desde = registro.Desde,
		Asedio = if asedio
			then { Hermandad = asedio.Hermandad, Empieza = asedio.Empieza, Termina = asedio.Termina }
			else nil,
		UltimoAsedio = registro.UltimoAsedio,
	}
end

-- Cierra un asedio cuya ventana ya pasó sin que cayera el núcleo: el castillo
-- queda para quien lo tenía y empieza a correr la espera. Lo llama cualquiera
-- que toque el castillo, igual que los vencimientos de las subastas.
local function cerrarVencido(id: string, registro: Registro?): Registro?
	local asedio = if registro then registro.Asedio else nil
	if not registro or not asedio or os.time() < asedio.Termina then
		return registro
	end
	if registro.UltimoAsedio == asedio.Termina then
		return registro -- ya se cerró
	end
	local ok, cerrado = escribir(id, function(actual: Registro?): Registro?
		local a = if actual then actual.Asedio else nil
		if not actual or not a or os.time() < a.Termina or actual.UltimoAsedio == a.Termina then
			return nil
		end
		actual.UltimoAsedio = a.Termina
		return actual
	end)
	if ok then
		return cerrado
	end
	return leer(id, 0)
end

-- Renta diaria al banco de la hermandad dueña. El id de la operación lleva el
-- día, así que dos servidores que la paguen a la vez pagan una sola.
local function pagarRenta(castillo: Castillo, registro: Registro?)
	local dueno = if registro then registro.Dueno else nil
	if not registro or not dueno then
		return
	end
	local dia = CFG.DiaDe(os.time())
	if registro.RentaDia == dia then
		return
	end
	local monto = CFG.RentaDe(castillo)
	local opId = `asedio:{castillo.Id}:{dia}`
	-- Se marca el día **antes** de pagar: si el depósito falla, se reintenta
	-- mañana. Al revés podría pagar dos veces, y esto es oro que se crea.
	local ok = escribir(castillo.Id, function(actual: Registro?): Registro?
		if not actual or actual.Dueno ~= dueno or actual.RentaDia == dia then
			return nil
		end
		actual.RentaDia = dia
		return actual
	end)
	if not ok then
		return
	end
	if HermandadManager.DepositarDelSistemaAsync(dueno, monto, `Renta de {castillo.Nombre}`, opId) then
		print(`[Asedios] {castillo.Nombre}: renta de {monto} al banco de {dueno}`)
	else
		warn(`[Asedios] No se pudo pagar la renta de {castillo.Nombre} a {dueno} (se reintenta mañana)`)
	end
end

------------------------------------------------------------------------
-- El castillo en el mundo: el núcleo y su cartel
------------------------------------------------------------------------

local TAG_NUCLEO = "NucleoCastillo"

type Vivo = {
	Castillo: Castillo,
	Modelo: Model,
	Nucleo: BasePart,
	Cartel: TextLabel,
	Combatiente: CombatManager.Combatiente?,
	Atacante: string?, -- hermandad que lo está asediando ahora
}

local vivos: { [string]: Vivo } = {}

local function carpeta(): Folder
	local existente = Workspace:FindFirstChild("Castillos")
	if existente and existente:IsA("Folder") then
		return existente
	end
	local nueva = Instance.new("Folder")
	nueva.Name = "Castillos"
	nueva.Parent = Workspace
	return nueva
end

-- Dibuja el castillo: una base, el núcleo y un cartel. Es a propósito simple:
-- cuando existan los mapas reales, esto se reemplaza por el modelo del castillo
-- y lo único que importa es que el núcleo tenga el tag y el atributo.
local function construir(castillo: Castillo)
	if vivos[castillo.Id] then
		return
	end
	local modelo = Instance.new("Model")
	modelo.Name = `Castillo_{castillo.Id}`

	local base = Instance.new("Part")
	base.Name = "Base"
	base.Size = Vector3.new(60, 2, 60)
	base.Position = castillo.Centro
	base.Anchored = true
	base.Material = Enum.Material.Slate
	base.Color = Color3.fromRGB(80, 80, 90)
	base.Parent = modelo

	-- El núcleo tiene un Humanoid porque así es un combatiente como cualquier
	-- otro: el daño, los números flotantes y la muerte salen gratis.
	local nucleoModelo = Instance.new("Model")
	nucleoModelo.Name = `Nucleo_{castillo.Id}`
	local nucleo = Instance.new("Part")
	nucleo.Name = "HumanoidRootPart"
	nucleo.Size = Vector3.new(8, 12, 8)
	nucleo.Position = castillo.Centro + Vector3.new(0, 7, 0)
	nucleo.Anchored = true
	nucleo.Material = Enum.Material.Neon
	nucleo.Color = Color3.fromRGB(120, 120, 140)
	nucleo.Parent = nucleoModelo
	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = castillo.VidaNucleo
	humanoid.Health = castillo.VidaNucleo
	humanoid.DisplayName = `Núcleo de {castillo.Nombre}`
	humanoid.BreakJointsOnDeath = false
	humanoid.Parent = nucleoModelo
	nucleoModelo.PrimaryPart = nucleo
	nucleoModelo:SetAttribute("Castillo", castillo.Id)
	CollectionService:AddTag(nucleoModelo, TAG_NUCLEO)
	nucleoModelo.Parent = modelo

	local letrero = Instance.new("BillboardGui")
	letrero.Size = UDim2.fromScale(14, 3)
	letrero.StudsOffsetWorldSpace = Vector3.new(0, 10, 0)
	letrero.AlwaysOnTop = true
	letrero.Parent = nucleo
	local cartel = Instance.new("TextLabel")
	cartel.Size = UDim2.fromScale(1, 1)
	cartel.BackgroundTransparency = 1
	cartel.Font = Enum.Font.GothamBold
	cartel.TextScaled = true
	cartel.TextColor3 = Color3.fromRGB(255, 240, 200)
	cartel.TextStrokeTransparency = 0.4
	cartel.Text = castillo.Nombre
	cartel.Parent = letrero

	modelo.Parent = carpeta()
	vivos[castillo.Id] = { Castillo = castillo, Modelo = modelo, Nucleo = nucleo, Cartel = cartel }
end

local function refrescarCartel(castillo: Castillo, registro: Registro?)
	local vivo = vivos[castillo.Id]
	if not vivo then
		return
	end
	local dueno = if registro then registro.DuenoNombre else nil
	local estado = CFG.Texto(comoEstado(registro), dueno, os.time())
	vivo.Cartel.Text = `{castillo.Nombre}\n{estado}`
	local enAsedio = vivo.Combatiente ~= nil
	vivo.Nucleo.Color = if enAsedio then Color3.fromRGB(230, 80, 60) else Color3.fromRGB(120, 120, 140)
end

-- El castillo cambia de dueño: lo tomó la hermandad que estaba asediando.
local function capturar(castillo: Castillo, atacante: string)
	local info = HermandadManager.InfoAsync(atacante)
	local ahora = os.time()
	local ok, escrito = escribir(castillo.Id, function(actual: Registro?): Registro?
		local asedio = if actual then actual.Asedio else nil
		-- Solo cuenta si el asedio sigue siendo de ese atacante y en su ventana:
		-- si la ventana ya cerró, el núcleo cayó tarde y no vale.
		if not actual or not asedio or asedio.Hermandad ~= atacante then
			return nil
		end
		if not CFG.EnCurso(asedio.Empieza, asedio.Termina, os.time()) then
			return nil
		end
		actual.Dueno = atacante
		actual.DuenoNombre = if info then info.Nombre else atacante
		actual.Desde = ahora
		actual.UltimoAsedio = ahora
		actual.Asedio = nil
		-- La renta del día la cobra el dueño nuevo, no el que acaba de perderlo.
		actual.RentaDia = nil
		return actual
	end)
	if not ok then
		-- El núcleo cayó pero la escritura no entró: el castillo no cambia de
		-- dueño y el repaso lo reabre con vida completa en menos de un minuto,
		-- así que hay que tirarlo otra vez con lo que quede de ventana. Antes no
		-- se decía nada y la hermandad atacante creía que había ganado.
		warn(`[Asedios] no se pudo escribir la captura de {castillo.Nombre} por {atacante}`)
		for _, player in Players:GetPlayers() do
			if HermandadManager.HermandadDe(player) == atacante then
				avisar(
					player,
					`La toma de {castillo.Nombre} no se pudo registrar. El núcleo vuelve: tiralo otra vez.`,
					"Aviso"
				)
			end
		end
		return
	end
	local nombre = if info then info.Nombre else atacante
	print(`[Asedios] {nombre} tomó {castillo.Nombre}`)
	NetworkBridge.Server.FireAll("AnuncioGlobal", `¡{nombre} tomó {castillo.Nombre}!`, Color3.fromRGB(255, 200, 80))
	refrescarCartel(castillo, escrito)
end

-- Abre la ventana: el núcleo pasa a ser un combatiente al que solo puede
-- pegarle la hermandad atacante.
local function abrirAsedio(castillo: Castillo, registro: Registro, atacante: string)
	local vivo = vivos[castillo.Id]
	if not vivo or vivo.Combatiente then
		return
	end
	local nucleoModelo = vivo.Nucleo.Parent
	if not nucleoModelo or not nucleoModelo:IsA("Model") then
		return
	end
	local humanoid = nucleoModelo:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.MaxHealth = castillo.VidaNucleo
		humanoid.Health = castillo.VidaNucleo
	end
	-- Un núcleo no se defiende: no pega ni esquiva, solo aguanta.
	local stats = Estadisticas.DeEnemigo(castillo.VidaNucleo, 0, 0)
	local c = CombatManager.RegistrarNpc(nucleoModelo, `Núcleo de {castillo.Nombre}`, 1, stats)
	if not c then
		return
	end
	c.SoloLoAtaca = function(otro: CombatManager.Combatiente): boolean
		local player = otro.Player
		return player ~= nil and HermandadManager.HermandadDe(player) == atacante
	end
	vivo.Combatiente = c
	vivo.Atacante = atacante
	refrescarCartel(castillo, registro)
	NetworkBridge.Server.FireAll(
		"AnuncioGlobal",
		`¡Empezó el asedio a {castillo.Nombre}!`,
		Color3.fromRGB(230, 80, 60)
	)
end

-- Cierra la ventana: el núcleo vuelve a ser intocable y se cura.
local function cerrarAsedio(castillo: Castillo, registro: Registro?)
	local vivo = vivos[castillo.Id]
	if not vivo or not vivo.Combatiente then
		return
	end
	local nucleoModelo = vivo.Nucleo.Parent
	if nucleoModelo and nucleoModelo:IsA("Model") then
		CombatManager.Quitar(nucleoModelo)
		local humanoid = nucleoModelo:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Health = humanoid.MaxHealth
		end
	end
	vivo.Combatiente = nil
	vivo.Atacante = nil
	refrescarCartel(castillo, registro)
end

-- Repasa un castillo: abre o cierra su ventana y refresca el cartel. Lo corre
-- el bucle de este servidor, y solo para los castillos de su zona.
local function repasar(castillo: Castillo)
	local registro = cerrarVencido(castillo.Id, leer(castillo.Id, 0))
	pagarRenta(castillo, registro)
	local asedio = if registro then registro.Asedio else nil
	local abierto = asedio ~= nil and CFG.EnCurso(asedio.Empieza, asedio.Termina, os.time())
	local vivo = vivos[castillo.Id]
	if not vivo then
		refrescarCartel(castillo, registro)
		return
	end
	if abierto and not vivo.Combatiente and registro and asedio then
		abrirAsedio(castillo, registro, asedio.Hermandad)
	elseif not abierto and vivo.Combatiente then
		cerrarAsedio(castillo, registro)
	else
		refrescarCartel(castillo, registro)
	end
end

-- Lo que la ventana necesita de cada castillo.
local function resumen(castillo: Castillo, registro: Registro?, player: Player?): { [string]: any }
	local ahora = os.time()
	local asedio = if registro then registro.Asedio else nil
	local mia = player ~= nil and registro ~= nil and registro.Dueno == HermandadManager.HermandadDe(player)
	return {
		Id = castillo.Id,
		Nombre = castillo.Nombre,
		Zona = castillo.Zona,
		Renta = CFG.RentaDe(castillo),
		VidaNucleo = castillo.VidaNucleo,
		Dueno = if registro then registro.DuenoNombre else nil,
		Desde = if registro then registro.Desde else nil,
		EsMia = mia,
		Asedio = if asedio
			then {
				Hermandad = asedio.HermandadNombre,
				Empieza = asedio.Empieza,
				Termina = asedio.Termina,
				EnCurso = CFG.EnCurso(asedio.Empieza, asedio.Termina, ahora),
			}
			else nil,
		Texto = CFG.Texto(comoEstado(registro), if registro then registro.DuenoNombre else nil, ahora),
		PuedoEntrar = CFG.PuedeEntrar(
			comoEstado(registro),
			if player then HermandadManager.HermandadDe(player) else nil,
			ahora
		),
	}
end

local function listar(player: Player): Types.Respuesta
	local lista: { any } = {}
	for _, castillo in CFG.Castillos do
		local registro = cerrarVencido(castillo.Id, leer(castillo.Id))
		pagarRenta(castillo, registro)
		table.insert(lista, resumen(castillo, registro, player))
	end
	return NetworkBridge.Ok({
		Castillos = lista,
		MiHermandad = HermandadManager.HermandadDe(player),
		Costo = CFG.CostoDeclarar,
		MiembrosMinimos = CFG.MiembrosMinimos,
	})
end

-- Cuántos asedios tiene declarados una hermandad ahora mismo.
-- "Un asedio por hermandad a la vez" no se puede validar dentro de la clave de
-- un castillo: ahí no se ven los otros dos. Antes se contaba afuera del
-- UpdateAsync, con la caché de 60 s, y adentro se revalidaba con un 0 fijo, así
-- que dos oficiales de la misma hermandad declarando a la vez (o el mismo en
-- dos servidores) sacaban dos o tres asedios simultáneos y barrían los
-- castillos. Ahora la hermandad tiene su propia clave y la reserva primero: una
-- sola escritura atómica decide quién declara.
type Reserva = { Castillo: string, Hasta: number }

local function claveHermandad(gid: string): string
	return `Declarando_{gid}`
end

-- Devuelve true si la hermandad quedó reservada para este castillo.
local function reservar(gid: string, castilloId: string, hasta: number): boolean
	local reservado = false
	local ok = conReintentos(3, function()
		reservado = false
		obtenerStore():UpdateAsync(claveHermandad(gid), function(actual: Reserva?): Reserva?
			-- Una reserva vencida no frena a nadie; la del mismo castillo se
			-- renueva (un reintento nuestro que sí se escribió).
			if actual and actual.Hasta > os.time() and actual.Castillo ~= castilloId then
				return nil
			end
			reservado = true
			return { Castillo = castilloId, Hasta = hasta }
		end)
		return true
	end)
	return ok and reservado
end

-- Suelta la reserva cuando el asedio no llegó a declararse.
local function liberar(gid: string, castilloId: string)
	conReintentos(3, function()
		obtenerStore():UpdateAsync(claveHermandad(gid), function(actual: Reserva?): Reserva?
			if not actual or actual.Castillo ~= castilloId then
				return nil
			end
			return { Castillo = castilloId, Hasta = 0 }
		end)
		return true
	end)
end

local function asediosDe(hermandad: string): number
	local cuenta = 0
	local ahora = os.time()
	for _, castillo in CFG.Castillos do
		local registro = leer(castillo.Id)
		local asedio = if registro then registro.Asedio else nil
		if asedio and asedio.Hermandad == hermandad and ahora < asedio.Termina then
			cuenta += 1
		end
	end
	return cuenta
end

local function declarar(player: Player, id: string): Types.Respuesta
	local castillo = CFG.Buscar(id)
	if not castillo then
		return NetworkBridge.Fail("INVALID_ARGS")
	end
	local hermandad = HermandadManager.HermandadDe(player)
	if not hermandad then
		avisar(player, "Los asedios los declaran las hermandades.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	if not HermandadManager.PuedeAsync(player, CFG.PermisoDeclarar) then
		avisar(player, "Solo el líder o un oficial pueden declarar un asedio.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local info = HermandadManager.InfoAsync(hermandad)
	local datos = DataManager.GetData(player)
	if not info or not datos then
		return NetworkBridge.Fail("DATA_NOT_LOADED")
	end
	local registro = cerrarVencido(id, leer(id, 0))
	local ahora = os.time()
	local motivo =
		CFG.MotivoNoDeclarar(comoEstado(registro), hermandad, info.Miembros, datos.Oro, asediosDe(hermandad), ahora)
	if motivo then
		avisar(player, motivo)
		return NetworkBridge.Fail("NOT_ALLOWED")
	end

	-- Se cobra y después se escribe; si no entra, se devuelve.
	if not DataManager.SpendGold(player, CFG.CostoDeclarar) then
		avisar(player, `Declarar un asedio cuesta {CFG.CostoDeclarar} de oro.`)
		return NetworkBridge.Fail("INSUFFICIENT_FUNDS")
	end
	local empieza = ahora + CFG.Aviso(RunService:IsStudio())
	local termina = empieza + CFG.Duracion(RunService:IsStudio())
	-- Primero la hermandad, después el castillo: así el tope de un asedio a la
	-- vez lo decide una sola escritura atómica y no la carrera entre servidores.
	if not reservar(hermandad, id, termina) then
		if not DataManager.AddGold(player, CFG.CostoDeclarar) then
			Buzon.EnviarOro(
				player.UserId,
				CFG.CostoDeclarar,
				"Asedio no declarado",
				`asedio:{id}:reserva:{player.UserId}:{ahora}`
			)
		end
		avisar(player, "Tu hermandad ya tiene un asedio en curso. No se te cobró nada.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local ok, escrito = escribir(id, function(actual: Registro?): Registro?
		-- Se vuelve a validar adentro del UpdateAsync: otro servidor pudo
		-- declararlo o tomarlo mientras tanto.
		local estado = comoEstado(actual)
		if CFG.MotivoNoDeclarar(estado, hermandad, info.Miembros, CFG.CostoDeclarar, 0, os.time()) then
			return nil
		end
		local base: Registro = actual or { Id = id }
		base.Asedio = {
			Hermandad = hermandad,
			HermandadNombre = info.Nombre,
			Declaro = os.time(),
			Empieza = empieza,
			Termina = termina,
		}
		return base
	end)
	if not ok then
		-- La escritura pudo entrar y fallar igual (un timeout después del
		-- commit). La prueba de que entró es que el asedio declarado sea el
		-- mío, con la misma hora de inicio: sin esto se devolvían los 25.000 de
		-- un asedio que quedó declarado, o sea gratis.
		local releido = leer(id, 0)
		local declarado = releido and releido.Asedio
		if declarado and declarado.Hermandad == hermandad and declarado.Empieza == empieza then
			escrito = releido
			ok = true
		end
	end
	if not ok then
		-- El asedio no quedó declarado: la reserva de la hermandad se suelta,
		-- si no quedaría bloqueada hasta que venciera la ventana.
		liberar(hermandad, id)
		-- `AddGold` devuelve false si el jugador se fue mientras el UpdateAsync
		-- gastaba sus reintentos, o si el monto pasa el tope de oro: ignorarlo
		-- hacía desaparecer 25.000 de oro en silencio. El id fijo evita que un
		-- reintento pague dos veces.
		if not DataManager.AddGold(player, CFG.CostoDeclarar) then
			Buzon.EnviarOro(
				player.UserId,
				CFG.CostoDeclarar,
				"Asedio no declarado",
				`asedio:{castillo.Id}:rechazado:{player.UserId}:{ahora}`
			)
		end
		avisar(player, "Ese castillo ya tiene un asedio declarado. No se te cobró nada.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local minutos = math.max(1, math.floor((empieza - ahora) / 60))
	print(`[Asedios] {info.Nombre} declaró asedio a {castillo.Nombre} (empieza en {minutos} min)`)
	avisar(
		player,
		`Asedio declarado a {castillo.Nombre}. Empieza en {minutos} min y dura {math.floor(
			CFG.Duracion(RunService:IsStudio()) / 60
		)} min.`,
		"Exito"
	)
	-- Aviso a todo el servidor: un asedio es un evento del mundo, no una nota
	-- privada entre dos hermandades.
	NetworkBridge.Server.FireAll(
		"AnuncioGlobal",
		`{info.Nombre} declaró un asedio a {castillo.Nombre}.`,
		Color3.fromRGB(200, 60, 60)
	)
	return NetworkBridge.Ok({ Castillo = resumen(castillo, escrito, player) })
end

-- Para el resto del sistema: de quién es un castillo ahora.
function AsedioManager.DuenoDe(id: string): string?
	local registro = leer(id)
	return if registro then registro.Dueno else nil
end

-- ¿Hay un asedio en curso en ese castillo, y de quién contra quién?
function AsedioManager.AsedioEnCurso(id: string): { Atacante: string, Defensor: string? }?
	local registro = leer(id)
	local asedio = if registro then registro.Asedio else nil
	if not registro or not asedio or not CFG.EnCurso(asedio.Empieza, asedio.Termina, os.time()) then
		return nil
	end
	return { Atacante = asedio.Hermandad, Defensor = registro.Dueno }
end

function AsedioManager.Init()
	assert(not iniciado, "AsedioManager.Init() se llamó dos veces")
	iniciado = true

	local ok, s = pcall(function()
		return DataStoreService:GetDataStore(NOMBRE_STORE .. (if RunService:IsStudio() then "_Studio" else ""))
	end)
	if not ok then
		warn("[Asedios] DataStore no disponible; los castillos quedan desactivados.")
		return
	end
	store = s
	local opciones = Instance.new("DataStoreGetOptions")
	opciones.UseCache = false
	sinCache = opciones

	-- Este servidor solo construye los castillos de su zona (en pruebas, todos,
	-- para poder verlos).
	local zona = ZoneManager.ZonaActual()
	local mios: { Castillo } = if Pruebas.Activas() or not zona then CFG.Castillos else CFG.DeEstaZona(zona)
	for _, castillo in mios do
		local ok2, err = pcall(construir :: any, castillo)
		if not ok2 then
			warn(`[Asedios] No se pudo construir {castillo.Id}: {err}`)
		end
	end

	-- Si cae el núcleo, el castillo cambia de dueño. Se escucha una sola vez y
	-- se filtra por tag: así no hace falta una conexión por castillo.
	CombatManager.Murio:Connect(function(c: CombatManager.Combatiente)
		local modelo = c.Modelo
		if not modelo or not CollectionService:HasTag(modelo, TAG_NUCLEO) then
			return
		end
		local id = modelo:GetAttribute("Castillo")
		local vivo = if typeof(id) == "string" then vivos[id] else nil
		local atacante = if vivo then vivo.Atacante else nil
		if not vivo or not atacante then
			return
		end
		task.spawn(function()
			capturar(vivo.Castillo, atacante)
			cerrarAsedio(vivo.Castillo, leer(vivo.Castillo.Id, 0))
		end)
	end)

	-- NPC-039 Estratega de Asedio.
	NpcManager.RegistrarAccion("AsedioAbrir", function(player: Player): boolean
		NetworkBridge.Server.FireClient("AsedioPanel", player, true)
		return true
	end)

	NetworkBridge.Server.OnInvoke("AsedioListar", function(player: Player): Types.Respuesta
		if not DataManager.GetData(player) then
			return NetworkBridge.Fail("DATA_NOT_LOADED")
		end
		return listar(player)
	end)

	NetworkBridge.Server.OnInvoke("AsedioDeclarar", function(player: Player, id: unknown): Types.Respuesta
		local castilloId = NetworkBridge.Guard.String(id, 32)
		if not castilloId then
			return NetworkBridge.Fail("INVALID_ARGS")
		end
		if enCurso[player] then
			return NetworkBridge.Fail("RATE_LIMITED")
		end
		enCurso[player] = true
		local respuesta: Types.Respuesta = NetworkBridge.Fail("INTERNAL_ERROR")
		local okLlamada, err = pcall(function(): nil
			respuesta = declarar(player, castilloId)
			return nil
		end)
		enCurso[player] = nil
		if not okLlamada then
			warn(`[Asedios] Declarar falló: {err}`)
			return NetworkBridge.Fail("INTERNAL_ERROR")
		end
		return respuesta
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		enCurso[player] = nil
		ultimoAvisoRecinto[player] = nil
	end)

	-- El recinto: a quien no puede entrar, lo saca para afuera. Se mira dos
	-- veces por segundo, que alcanza para que no se pueda cruzar corriendo, y
	-- solo mira a los jugadores que están cerca de un castillo de esta zona.
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, castillo in mios do
				local registro = cache[castillo.Id] and cache[castillo.Id].registro
				local estado = comoEstado(registro)
				if not estado or not estado.Dueno then
					continue -- sin dueño no hay recinto que cuidar
				end
				local ahora = os.time()
				for _, player in Players:GetPlayers() do
					local personaje = player.Character
					local raiz = personaje and personaje:FindFirstChild("HumanoidRootPart")
					if not raiz or not raiz:IsA("BasePart") then
						continue
					end
					local desde = raiz.Position - castillo.Centro
					local plano = Vector3.new(desde.X, 0, desde.Z)
					if plano.Magnitude > CFG.RadioRecinto then
						continue
					end
					if CFG.PuedeEntrar(estado, HermandadManager.HermandadDe(player), ahora) then
						continue
					end
					-- Se lo deja justo afuera, mirando para donde venía: menos
					-- brusco que un teleport a la ciudad y no se puede abusar.
					local direccion = if plano.Magnitude > 1 then plano.Unit else Vector3.new(0, 0, 1)
					local afuera = castillo.Centro
						+ direccion * (CFG.RadioRecinto + CFG.EmpujeAfuera)
						+ Vector3.new(0, 4, 0)
					-- Por `AntiCheat.Mover`, con una gracia corta: el empujón es
					-- un salto instantáneo de 12 studs, y sin avisar el chequeo
					-- de velocidad lo devolvía **adentro** del recinto (a su
					-- última posición válida) y le anotaba una infracción por
					-- cada medio segundo. La gracia es corta a propósito: cubre
					-- una muestra del anti-cheat (que mira cada segundo) y nada
					-- más, para no abrir una ventana de vuelo al lado de cada
					-- castillo.
					AntiCheat.Mover(player, CFrame.new(afuera, afuera + direccion), 1.5)
					-- El empujón es cada medio segundo, el aviso no: parado en
					-- el borde eran dos remotes por segundo para siempre.
					if ahora - (ultimoAvisoRecinto[player] or 0) >= AVISO_RECINTO then
						ultimoAvisoRecinto[player] = ahora
						avisar(player, `{castillo.Nombre} es de otra hermandad. No podés entrar.`, "Aviso")
					end
				end
			end
		end
	end)

	-- El repaso abre y cierra las ventanas de asedio, paga la renta y refresca
	-- los carteles, sin que nadie tenga que abrir el panel: un castillo rinde
	-- aunque su hermandad no esté jugando, y un asedio empieza a su hora.
	task.spawn(function()
		while true do
			for _, castillo in mios do
				pcall(repasar, castillo)
			end
			task.wait(REFRESCO)
		end
	end)
end

return AsedioManager
