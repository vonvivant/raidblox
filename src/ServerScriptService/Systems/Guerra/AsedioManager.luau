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
-- Esta parte cubre la propiedad, la declaración, el horario y la renta. La pelea
-- del asedio (el núcleo con vida, la ventana de PvP y la captura) va aparte.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CFG = require(ReplicatedStorage.Configs.AsedioConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local Types = require(ReplicatedStorage.Shared.Types)
local DataManager = require(script.Parent.Parent.DataManager)
local NpcManager = require(script.Parent.Parent.NpcManager)
local HermandadManager = require(script.Parent.Parent.HermandadManager)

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
		DataManager.AddGold(player, CFG.CostoDeclarar)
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
	end)

	-- Los asedios vencidos se cierran y la renta se paga sin que nadie tenga
	-- que abrir el panel: un castillo rinde aunque su hermandad no esté jugando.
	task.spawn(function()
		while true do
			task.wait(REFRESCO)
			for _, castillo in CFG.Castillos do
				pcall(function()
					local registro = cerrarVencido(castillo.Id, leer(castillo.Id, 0))
					pagarRenta(castillo, registro)
				end)
			end
		end
	end)
end

return AsedioManager
