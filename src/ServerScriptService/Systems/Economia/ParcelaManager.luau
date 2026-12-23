--!strict
-- ParcelaManager: remates, dueños, alquiler (al barrio y entre jugadores),
-- permisos y fusión de las parcelas.
--
-- Una parcela libre **no se compra directo: se remata**. Con 30 parcelas para
-- todo el juego, la que dos jugadores quieren tiene que ir al que más la
-- valora, no al que hizo clic primero. La primera puja (el precio del barrio)
-- abre el remate; las reglas de puja son las mismas de la Casa de Subastas,
-- literalmente: el remate se mira a través de `SubastaConfig`, así que el paso
-- mínimo, los montos válidos y la extensión del cierre no están dos veces.
--
-- Por qué un DataStore y no el perfil: una parcela es de un jugador **en todos
-- los servidores a la vez**. Si viviera en el perfil, dos jugadores en dos
-- servidores podrían comprar la misma. Así que la verdad está en un DataStore
-- global, una clave por parcela, y toda transición pasa por `UpdateAsync`, que
-- es lo único que garantiza "o la gano yo, o la ganó otro".
--
-- El perfil guarda igual la lista de parcelas del jugador (`Parcelas`), pero
-- solo como copia para el límite y la interfaz: ante una diferencia, manda el
-- DataStore.
--
-- Orden de las operaciones que cobran: se **cobra primero** y después se
-- escribe. Si la escritura no entra (otro servidor ganó, o el DataStore falla),
-- se devuelve el oro. Al revés sería peor: una parcela marcada como vendida y
-- sin cobrar quedaría trabada para todos, mientras que un cobro con devolución
-- es un problema de un solo jugador y de un segundo. Si la devolución también
-- falla (el jugador se fue en el medio), queda en el log del servidor.
--
-- Pujar también cobra primero: reservar el oro dejaría pujar por cinco
-- parcelas con el oro de una. La puja superada se anota en el registro de la
-- parcela (no en memoria) y se devuelve por el buzón con un id fijo por puja,
-- así la reintenta cualquier servidor que la toque y nunca paga dos veces.
--
-- El dueño puede alquilarle la parcela a otro jugador por días. Eso es oro
-- entre jugadores, así que se queda una comisión que se quema, y nunca se
-- alquila por más días de los que el dueño tiene pagos al barrio: la parcela
-- podría vencer con el inquilino adentro y la perderían los dos.

local CollectionService = game:GetService("CollectionService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local TextService = game:GetService("TextService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CFG = require(ReplicatedStorage.Configs.ParcelasConfig)
local SubastaConfig = require(ReplicatedStorage.Configs.SubastaConfig)
local Buzon = require(script.Parent.Parent.Buzon)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local Types = require(ReplicatedStorage.Shared.Types)
local DataManager = require(script.Parent.Parent.DataManager)
local NpcManager = require(script.Parent.Parent.NpcManager)
local VaultManager = require(script.Parent.VaultManager)
local ZoneManager = require(script.Parent.Parent.ZoneManager)

type Barrio = CFG.Barrio
type Permiso = CFG.Permiso

-- Una pieza construida, con la posición relativa al centro de la parcela.
export type Puesta = {
	Pieza: string,
	X: number,
	Y: number,
	Z: number,
	Giro: number,
	Cultivo: string?, -- semilla plantada, si es un cantero
	Desde: number?, -- cuándo se plantó
}

-- Una puja superada que hay que devolver. Vive en el registro de la parcela
-- (no en memoria) para que la reintente cualquier servidor que la toque, igual
-- que en la Casa de Subastas.
export type Reembolso = {
	N: number, -- número de puja: da el id fijo del buzón
	Para: number,
	Monto: number,
	Generacion: number?, -- `Desde` del remate que lo generó: completa el id fijo
}

-- Remate abierto sobre una parcela libre.
export type Remate = {
	Base: number, -- precio del barrio: lo que paga la primera puja
	Cierra: number, -- os.time()
	Puja: number,
	PujadorId: number,
	PujadorNombre: string,
	Pujas: number,
	Extensiones: number,
	Abierto: number, -- os.time() en que se abrió: la "generación" de este remate
}

-- Oferta de subalquiler que publica el dueño, y el alquiler en curso.
export type Oferta = {
	PorDia: number,
	MaxDias: number,
	Nivel: Permiso,
}

export type Alquilado = {
	Inquilino: number,
	InquilinoNombre: string,
	Hasta: number, -- os.time()
	Nivel: Permiso,
	PorDia: number,
}

export type Registro = {
	Id: string,
	Dueno: number,
	DuenoNombre: string,
	Desde: number,
	Hasta: number, -- hasta cuándo está paga (os.time())
	Nombre: string?,
	Permisos: { [string]: Permiso }, -- UserId en texto -> nivel
	Fusion: { string }?, -- ids fusionados con esta
	Piezas: { Puesta }?, -- lo construido (ver ConstruccionManager)
	-- Foto de las mascotas del dueño, para que el patio las muestre aunque él
	-- no esté en este servidor.
	Mascotas: { string }?,
	Bando: string?, -- bando del dueño, para el estandarte
	Remate: Remate?, -- si está libre y alguien pujó
	-- Pujas superadas que todavía se deben. Es campo del **registro**, no del
	-- remate: se siguen debiendo cuando el remate termina. Antes vivían adentro
	-- del remate y, al cerrar, se guardaba un `Remate` recortado con solo esta
	-- lista; al drenarla quedaba un `Remate = {}` que al releerse era una tabla
	-- verdadera sin `Base` ni `Cierra`, y eso hacía explotar el panel de
	-- parcelas, las pujas y el `Init()` entero del sistema.
	Reembolsos: { Reembolso }?,
	Oferta: Oferta?, -- el dueño la ofrece en alquiler
	Alquilado: Alquilado?, -- alguien la está alquilando
}

local ParcelaManager = {}

local NOMBRE_STORE = "Parcelas_v1"
-- Parcelas ganadas en un remate cuyo dueño todavía no las tiene anotadas en su
-- perfil (ganó estando desconectado). Se resuelve cuando entra.
local function claveGanadas(userId: number): string
	return `Ganados_{userId}`
end
-- Lo que acepta el remote (Guard.OneOf pide un mapa, no una lista).
local ACCIONES = {
	Pujar = true,
	Ofertar = true,
	Tomar = true,
	Alquiler = true,
	Permiso = true,
	Renombrar = true,
	Fusionar = true,
	Abandonar = true,
}
local NIVELES = { Visita = true, Invitado = true, Socio = true }
local REFRESCO = 45 -- segundos que vale una lectura en caché

local store: DataStore? = nil
local sinCache: DataStoreGetOptions? = nil
local iniciado = false
local enCurso: { [Player]: boolean } = {}
local cache: { [string]: { hora: number, registro: Registro? } } = {}
local carteles: { [string]: TextLabel } = {}

local function avisar(player: Player, texto: string, tipo: string?)
	if player.Parent == Players then
		NetworkBridge.Server.FireClient("Notificacion", player, texto, tipo or "Error")
	end
end

local function clave(id: string): string
	return `P_{(string.gsub(id, ":", "_"))}`
end

local function conReintentos<T>(intentos: number, fn: () -> T): (boolean, T?)
	local espera = 0.5
	for intento = 1, intentos do
		local ok, resultado = pcall(fn)
		if ok then
			return true, resultado
		end
		warn(`[Parcelas] intento {intento}/{intentos}: {resultado}`)
		if intento < intentos then
			task.wait(espera)
			espera *= 2
		end
	end
	return false, nil
end

local function obtenerStore(): DataStore
	assert(store, "ParcelaManager.Init() no se llamó")
	return store
end

------------------------------------------------------------------------
-- Lectura
------------------------------------------------------------------------

-- Pone al día lo que se lee del DataStore. Hace falta por los registros que ya
-- están guardados de antes: hasta ahora los reembolsos pendientes vivían
-- adentro del remate, y al cerrar se guardaba un remate recortado con solo esa
-- lista; cuando se drenaba quedaba un `Remate = {}`. Esa tabla vacía es
-- verdadera al releerse, así que cualquier lugar que mire `remate.Cierra` o
-- `remate.Base` encuentra nil y explota: el panel de parcelas, pujar, y el
-- `Init()` entero del sistema (ningún barrio, ningún cartel, ninguna bóveda).
-- Un remate sin `Cierra` no es un remate: se descarta y la deuda, si había,
-- pasa a su lugar nuevo en el registro.
local function sanear(registro: Registro?)
	if not registro then
		return
	end
	local remate = registro.Remate
	if not remate then
		return
	end
	local crudo = remate :: any
	local legado = crudo.Reembolsos
	if typeof(legado) == "table" then
		local lista: { Reembolso } = registro.Reembolsos or {}
		for _, r in legado :: { Reembolso } do
			table.insert(lista, r)
		end
		registro.Reembolsos = if #lista == 0 then nil else lista
		crudo.Reembolsos = nil
	end
	if typeof(remate.Cierra) ~= "number" or typeof(remate.Base) ~= "number" then
		registro.Remate = nil
	end
end

local function leer(id: string, frescura: number?): Registro?
	local guardado = cache[id]
	local tope = frescura or REFRESCO
	if guardado and os.clock() - guardado.hora < tope then
		return guardado.registro
	end
	local ok, valor = conReintentos(3, function()
		return obtenerStore():GetAsync(clave(id), sinCache)
	end)
	if not ok then
		return if guardado then guardado.registro else nil
	end
	local registro: Registro? = if typeof(valor) == "table" then valor :: any else nil
	sanear(registro)
	cache[id] = { hora = os.clock(), registro = registro }
	return registro
end

-- Estado de una parcela tal como lo ve un jugador.
-- Un remate visto como una publicación de subasta, para no duplicar las
-- reglas: el paso mínimo, los montos válidos y la extensión del cierre son los
-- mismos que en la Casa de Subastas (SubastaConfig).
local function comoSubasta(remate: Remate): SubastaConfig.Publicacion
	return {
		Tipo = "Puja",
		Precio = remate.Base,
		Puja = remate.Puja,
		PujadorId = remate.PujadorId,
		Pujas = remate.Pujas,
		Extensiones = remate.Extensiones,
		Expira = remate.Cierra,
		Estado = "Activa",
	}
end

-- Qué nivel tiene alguien sobre una parcela ya leída: dueño, inquilino con el
-- nivel que le dio el dueño, permiso suelto, o nada. Un solo lugar lo decide,
-- así `Nivel` y `resumen` no pueden contestar distinto.
local function nivelDe(registro: Registro?, userId: number, ahora: number): string?
	if not registro or CFG.Libre(registro.Hasta, ahora) then
		return nil
	end
	if registro.Dueno == userId then
		return "Dueno"
	end
	-- Con el alquiler al barrio vencido, nada de lo que dio el dueño vale.
	if CFG.Vencida(registro.Hasta, ahora) then
		return nil
	end
	-- El inquilino tiene el nivel que le dio el dueño mientras pagó, y pisa
	-- cualquier permiso suelto que tuviera antes.
	local alquilado = registro.Alquilado
	if alquilado and alquilado.Inquilino == userId and CFG.SubalquilerActivo(alquilado.Hasta, ahora) then
		return alquilado.Nivel
	end
	return registro.Permisos[tostring(userId)]
end

local function resumen(id: string, registro: Registro?, player: Player?): { [string]: any }
	local barrio, numero = CFG.Partir(id)
	local ahora = os.time()
	local datos: { [string]: any } = {
		Id = id,
		Barrio = if barrio then barrio.Id else "",
		Numero = numero,
		Precio = if barrio then barrio.Precio else 0,
	}
	if not registro or CFG.Libre(registro.Hasta, ahora) then
		datos.Estado = "Libre"
		local remate = if registro then registro.Remate else nil
		if remate then
			datos.Estado = "Remate"
			datos.Puja = remate.Puja
			datos.Pujador = remate.PujadorNombre
			datos.Cierra = remate.Cierra
			datos.Pujas = remate.Pujas
			datos.Minima = SubastaConfig.MinimaPuja(comoSubasta(remate))
			if player then
				datos.VoyGanando = remate.PujadorId == player.UserId
			end
		else
			-- Sin remate, lo mínimo es el precio del barrio: esa primera puja
			-- es la que abre el remate.
			datos.Minima = datos.Precio
		end
		return datos
	end
	datos.Estado = if CFG.Vencida(registro.Hasta, ahora) then "Vencida" else "Ocupada"
	datos.Dueno = registro.DuenoNombre
	datos.Nombre = registro.Nombre
	datos.Hasta = registro.Hasta
	datos.Fusion = registro.Fusion
	local alquilado = registro.Alquilado
	if alquilado and CFG.SubalquilerActivo(alquilado.Hasta, ahora) then
		datos.Alquilada = { Inquilino = alquilado.InquilinoNombre, Hasta = alquilado.Hasta, Nivel = alquilado.Nivel }
	elseif registro.Oferta then
		datos.Oferta = registro.Oferta
		datos.DiasOfrecibles = CFG.DiasSubalquilables(registro.Hasta, ahora, registro.Oferta.MaxDias)
	end
	if player then
		datos.EsMia = registro.Dueno == player.UserId
		datos.MiPermiso = nivelDe(registro, player.UserId, ahora)
		datos.SoyInquilino = alquilado ~= nil
			and alquilado.Inquilino == player.UserId
			and CFG.SubalquilerActivo(alquilado.Hasta, ahora)
		if datos.EsMia then
			datos.Permisos = registro.Permisos
			datos.DiasQuePuedePagar = CFG.DiasQuePuedePagar(registro.Hasta, ahora)
		end
	end
	return datos
end

-- Nivel de alguien sobre una parcela: "Dueno", un permiso, o nil.
function ParcelaManager.Nivel(player: Player, id: string): string?
	local registro = leer(id)
	if not registro or CFG.Libre(registro.Hasta, os.time()) then
		return nil
	end
	if registro.Dueno == player.UserId then
		return "Dueno"
	end
	-- Con el alquiler al barrio vencido, nada de lo que dio el dueño vale.
	if CFG.Vencida(registro.Hasta, os.time()) then
		return nil
	end
	-- El inquilino tiene el nivel que le dio el dueño mientras pagó, y pisa
	-- cualquier permiso suelto que tuviera antes.
	local alquilado = registro.Alquilado
	if alquilado and alquilado.Inquilino == player.UserId and CFG.SubalquilerActivo(alquilado.Hasta, os.time()) then
		return alquilado.Nivel
	end
	return registro.Permisos[tostring(player.UserId)]
end

-- ¿Puede construir o abrir el cofre de bóveda de esa parcela?
function ParcelaManager.PuedeConstruir(player: Player, id: string): boolean
	local nivel = ParcelaManager.Nivel(player, id)
	return nivel == "Dueno" or CFG.PuedeConstruir(nivel)
end

------------------------------------------------------------------------
-- Escritura
------------------------------------------------------------------------

-- Aplica `cambiar` a la parcela. `cambiar` devuelve el registro nuevo, o nil
-- para no escribir nada (y entonces esta función devuelve false).
-- No cede el hilo adentro de `cambiar`.
local function escribir(id: string, cambiar: (Registro?) -> Registro?): (boolean, Registro?)
	local escrito: Registro? = nil
	local gano = false
	local ok = conReintentos(3, function()
		escrito = nil
		gano = false
		obtenerStore():UpdateAsync(clave(id), function(actual: Registro?): Registro?
			-- También acá: lo que viene del DataStore puede ser un registro
			-- viejo con un remate recortado, y la función de cambio lo mira.
			sanear(actual)
			local nuevo = cambiar(actual)
			if nuevo == nil then
				return nil -- abortar: no escribe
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
	if ok then
		-- La función abortó a propósito: la caché quedó al día igual.
		cache[id] = { hora = os.clock(), registro = cache[id] and cache[id].registro }
	end
	return false, nil
end

local function misParcelas(player: Player): { string }
	local datos = DataManager.GetData(player)
	if not datos then
		return {}
	end
	local lista: { string } = (datos :: any).Parcelas or {}
	return lista
end

local function anotarEnPerfil(player: Player, id: string, tenerla: boolean)
	DataManager.Mutar(player, "Parcelas", function(d)
		local libre: { [string]: any } = d :: any
		local lista: { string } = libre.Parcelas or {}
		local donde = table.find(lista, id)
		if tenerla and not donde then
			table.insert(lista, id)
		elseif not tenerla and donde then
			table.remove(lista, donde)
		end
		libre.Parcelas = lista
	end)
end

-- Para ConstruccionManager: leer y editar el registro sin duplicar la lógica
-- del DataStore. `Editar` no cede el hilo adentro de `cambiar`.
function ParcelaManager.Leer(id: string, frescura: number?): Registro?
	return leer(id, frescura)
end

function ParcelaManager.Editar(id: string, cambiar: (Registro?) -> Registro?): (boolean, Registro?)
	return escribir(id, cambiar)
end

------------------------------------------------------------------------
-- Operaciones
------------------------------------------------------------------------

local function unaPorVez(player: Player): boolean
	if enCurso[player] then
		return false
	end
	enCurso[player] = true
	return true
end

-- Devuelve las pujas superadas que estén anotadas en la parcela. Cada una se
-- borra recién cuando el buzón confirmó la entrega, con un id fijo por puja:
-- un reintento nunca devuelve dos veces.
-- El id fijo del buzón lleva la **generación** del remate (el `os.time()` en
-- que se abrió) además del número de puja. Sin ella, `parcela:{id}:puja:1` era
-- el mismo id en todos los remates de esa parcela: al segundo remate, el primer
-- superado veía su reembolso descartado como repetido y perdía la puja entera
-- en silencio.
local function idReembolso(id: string, r: Reembolso): string
	return if r.Generacion then `parcela:{id}:{r.Generacion}:puja:{r.N}` else `parcela:{id}:puja:{r.N}`
end

-- Saca `id` de la lista de fusiones de `vecina`. Si no se hace, la vecina queda
-- apuntando a una parcela que ya no es de nadie.
local function desfusionar(vecina: string, id: string)
	escribir(vecina, function(actual: Registro?): Registro?
		local lista = if actual then actual.Fusion else nil
		if not actual or not lista then
			return nil
		end
		local quedan: { string } = {}
		for _, otro in lista do
			if otro ~= id then
				table.insert(quedan, otro)
			end
		end
		if #quedan == #lista then
			return nil
		end
		actual.Fusion = if #quedan == 0 then nil else quedan
		return actual
	end)
end

-- Devolución inmediata de oro, sin agujeros. `AddGold` devuelve false si el
-- perfil ya no está activo (el jugador se fue mientras el UpdateAsync gastaba
-- sus reintentos con backoff) o si el monto pasa el tope: ignorar ese false
-- destruía el oro en silencio, sin buzón y sin un warn. El id fijo hace que un
-- reintento no pague dos veces.
local function devolverOro(player: Player, monto: number, idFijo: string, motivo: string)
	if monto <= 0 then
		return
	end
	if DataManager.AddGold(player, monto) then
		return
	end
	if not Buzon.EnviarOroAsync(player.UserId, monto, motivo, idFijo) then
		warn(`[Parcelas] no se pudo devolver {monto} de oro a {player.UserId} ({motivo})`)
	end
end

-- ¿La puja de este jugador quedó registrada en la parcela? Dos formas, y las
-- dos quieren decir que el oro llegó a destino: es la puja más alta, o ya la
-- superaron y el reembolso quedó anotado para que lo pague `drenarReembolsos`.
-- Se usa cuando la escritura falló pero pudo haberse escrito igual.
local function pujaEntro(registro: Registro, userId: number, monto: number): boolean
	local remate = registro.Remate
	if remate and remate.PujadorId == userId and remate.Puja >= monto then
		return true
	end
	local anotados: { Reembolso } = registro.Reembolsos or {}
	for _, r in anotados do
		if r.Para == userId and r.Monto >= monto then
			return true
		end
	end
	return false
end

local function drenarReembolsos(id: string, registro: Registro?)
	local lista: { Reembolso } = if registro then registro.Reembolsos or {} else {}
	for _, r in lista do
		if not Buzon.EnviarOroAsync(r.Para, r.Monto, "Puja superada por una parcela", idReembolso(id, r)) then
			continue
		end
		escribir(id, function(actual: Registro?): Registro?
			local pendientes = if actual then actual.Reembolsos else nil
			if not actual or not pendientes then
				return nil
			end
			local quedan: { Reembolso } = {}
			for _, otro in pendientes do
				if otro.N ~= r.N or otro.Generacion ~= r.Generacion then
					table.insert(quedan, otro)
				end
			end
			if #quedan == #pendientes then
				return nil
			end
			actual.Reembolsos = if #quedan == 0 then nil else quedan
			return actual
		end)
	end
end

-- Anota la parcela en el perfil del ganador. Si está desconectado, queda en
-- `Ganados_<userId>` y se resuelve cuando entra: el dueño de verdad es el
-- DataStore, el perfil es solo la copia para el límite y la interfaz.
local function anotarGanador(id: string, userId: number)
	local ganador = Players:GetPlayerByUserId(userId)
	if ganador and DataManager.GetData(ganador) then
		anotarEnPerfil(ganador, id, true)
		avisar(ganador, `¡Ganaste el remate de la parcela {id}! Ya es tuya.`, "Exito")
		return
	end
	conReintentos(3, function()
		obtenerStore():UpdateAsync(claveGanadas(userId), function(lista: { string }?): { string }?
			local actual = lista or {}
			if table.find(actual, id) then
				return nil
			end
			table.insert(actual, id)
			return actual
		end)
		return true
	end)
end

-- Cierra un remate que ya venció: el que ofreció más se queda con la parcela.
-- Su oro está cobrado desde que pujó, así que no hace falta que esté
-- conectado. Lo llama cualquiera que toque la parcela (el panel, los carteles,
-- otra puja), igual que los vencimientos de la Casa de Subastas.
local function cerrarRemate(id: string, registro: Registro?): Registro?
	local remate = if registro then registro.Remate else nil
	if not registro or not remate or remate.Cierra > os.time() then
		return registro
	end
	local ganadorId = remate.PujadorId
	local monto = remate.Puja
	local nombre = remate.PujadorNombre
	local limite = false
	local fusionadas: { string } = {}
	local ok, cerrado = escribir(id, function(actual: Registro?): Registro?
		local abierto = if actual then actual.Remate else nil
		-- Se vuelve a mirar adentro del UpdateAsync: una puja de último momento
		-- pudo correr el cierre, y entonces el remate sigue abierto.
		if not actual or not abierto or abierto.Cierra > os.time() then
			return nil
		end
		local ahora = os.time()
		-- El ganador pudo llenar su cupo entre que pujó y que cerró: entonces la
		-- parcela vuelve al mercado y su oro se le devuelve.
		local ganador = Players:GetPlayerByUserId(abierto.PujadorId)
		local datos = if ganador then DataManager.GetData(ganador) else nil
		if datos and ganador and #misParcelas(ganador) >= CFG.MaxPorJugador then
			limite = true
			local lista: { Reembolso } = actual.Reembolsos or {}
			table.insert(lista, {
				N = abierto.Pujas,
				Para = abierto.PujadorId,
				Monto = abierto.Puja,
				Generacion = abierto.Abierto,
			})
			actual.Reembolsos = lista
			actual.Remate = nil -- el remate se cierra; la deuda queda en el registro
			return actual
		end
		actual.Dueno = abierto.PujadorId
		actual.DuenoNombre = abierto.PujadorNombre
		actual.Desde = ahora
		actual.Hasta = ahora + CFG.DiasAlCompar * 86400
		actual.Permisos = {}
		actual.Nombre = nil
		-- Lo construido, las fusiones, la oferta de alquiler y la foto de las
		-- mascotas eran del dueño anterior: no se heredan con la parcela.
		fusionadas = actual.Fusion or {}
		actual.Piezas = nil
		actual.Fusion = nil
		actual.Oferta = nil
		actual.Alquilado = nil
		actual.Mascotas = nil
		actual.Bando = nil
		-- Los reembolsos pendientes sobreviven al cierre: se siguen debiendo.
		actual.Remate = nil
		return actual
	end)
	if not ok then
		-- Otro servidor lo cerró (o la puja lo extendió): se relee.
		local releido = leer(id, 0)
		drenarReembolsos(id, releido)
		return releido
	end
	if limite then
		local ganador = Players:GetPlayerByUserId(ganadorId)
		if ganador then
			avisar(
				ganador,
				`Ya tenías {CFG.MaxPorJugador} parcelas: el remate se cayó y te devolvemos los {monto} de oro.`
			)
		end
	else
		anotarGanador(id, ganadorId)
		print(`[Parcelas] {id} rematada a {nombre} ({ganadorId}) por {monto} de oro`)
		-- La parcela cambió de manos: las vecinas que la tenían de compañera
		-- quedarían fusionadas con la parcela de otro jugador.
		for _, vecina in fusionadas do
			desfusionar(vecina, id)
		end
	end
	drenarReembolsos(id, cerrado)
	ParcelaManager.RefrescarCarteles()
	return cerrado
end

-- Pujar por una parcela libre. La primera puja (al precio del barrio) abre el
-- remate. El oro sale ahora y vuelve por el buzón si te superan: reservarlo
-- dejaría pujar por cinco parcelas con el oro de una.
local function pujar(player: Player, id: string, monto: number): Types.Respuesta
	local barrio = CFG.Partir(id)
	if not barrio then
		return NetworkBridge.Fail("INVALID_ARGS")
	end
	if #misParcelas(player) >= CFG.MaxPorJugador then
		avisar(player, `Ya tenés {CFG.MaxPorJugador} parcelas. Soltá una para pujar por otra.`)
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local registro = cerrarRemate(id, leer(id, 0))
	local ahora = os.time()
	if registro and not CFG.Libre(registro.Hasta, ahora) then
		avisar(player, "Esa parcela tiene dueño.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local abierto = if registro then registro.Remate else nil
	if abierto and abierto.PujadorId == player.UserId then
		avisar(player, "Ya tenés la puja más alta.", "Info")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local minima = if abierto then SubastaConfig.MinimaPuja(comoSubasta(abierto)) else barrio.Precio
	if monto ~= math.floor(monto) or monto < minima then
		avisar(player, `Tenés que ofrecer al menos {minima} de oro.`)
		return NetworkBridge.Fail("INVALID_ARGS")
	end

	-- Se cobra y después se escribe; si la puja no entra, se devuelve.
	if not DataManager.SpendGold(player, monto) then
		avisar(player, `Pujar cuesta {monto} de oro.`)
		return NetworkBridge.Fail("INSUFFICIENT_FUNDS")
	end
	local superado: number? = nil
	local extendido = false
	local ok, escrito = escribir(id, function(actual: Registro?): Registro?
		if actual and not CFG.Libre(actual.Hasta, os.time()) then
			return nil -- se la quedó alguien mientras tanto
		end
		local previo = if actual then actual.Remate else nil
		if previo and previo.Cierra <= os.time() then
			return nil -- venció justo: primero hay que cerrarlo
		end
		if
			previo and (previo.PujadorId == player.UserId or not SubastaConfig.MontoValido(comoSubasta(previo), monto))
		then
			return nil -- otro ofreció más primero
		end
		local generacion = if previo then previo.Abierto else os.time()
		local reembolsos: { Reembolso } = if actual then actual.Reembolsos or {} else {}
		local numero = if previo then previo.Pujas else 0
		if previo then
			table.insert(reembolsos, {
				N = numero,
				Para = previo.PujadorId,
				Monto = previo.Puja,
				Generacion = generacion,
			})
			superado = previo.PujadorId
		end
		local cierra = if previo
			then SubastaConfig.NuevoCierre(comoSubasta(previo), os.time())
			else os.time() + CFG.DuracionRemate(RunService:IsStudio())
		extendido = previo ~= nil and cierra > previo.Cierra
		local remate: Remate = {
			Base = barrio.Precio,
			Cierra = cierra,
			Puja = monto,
			PujadorId = player.UserId,
			PujadorNombre = player.DisplayName,
			Pujas = numero + 1,
			Extensiones = (if previo then previo.Extensiones else 0) + (if extendido then 1 else 0),
			Abierto = generacion,
		}
		local base: Registro = actual
			or {
				Id = id,
				Dueno = 0,
				DuenoNombre = "",
				Desde = 0,
				Hasta = 0,
				Permisos = {},
			}
		base.Remate = remate
		base.Reembolsos = if #reembolsos == 0 then nil else reembolsos
		return base
	end)
	if not ok then
		-- `escribir` devuelve false tanto si la escritura no entró como si entró
		-- y la llamada falló igual (un timeout después del commit). Devolver el
		-- oro sin más regalaba la parcela: la puja quedaba registrada y el
		-- jugador recuperaba lo que había pagado. Así que primero se relee y se
		-- busca la prueba de que la puja entró: o es la puja más alta, o ya la
		-- superaron y el reembolso quedó anotado.
		local releido = leer(id, 0)
		if releido and pujaEntro(releido, player.UserId, monto) then
			drenarReembolsos(id, releido)
			avisar(player, `Tu puja de {monto} de oro entró.`, "Exito")
			return NetworkBridge.Ok({ Parcela = resumen(id, releido, player) })
		end
		if not releido then
			warn(`[Parcelas] no se pudo releer {id} tras una puja fallida de {player.UserId}: se devuelve el oro`)
		end
		devolverOro(
			player,
			monto,
			`parcela:{id}:puja-rechazada:{player.UserId}:{monto}:{os.time()}`,
			"Puja no aceptada"
		)
		avisar(player, "Alguien ofreció más primero. No se te cobró nada.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	drenarReembolsos(id, escrito)
	if superado then
		local otro = Players:GetPlayerByUserId(superado)
		if otro then
			avisar(otro, "Te superaron la puja por una parcela: el oro vuelve por el buzón.", "Info")
		end
	end
	local remate = (escrito :: Registro).Remate :: Remate
	local falta = math.max(1, math.floor((remate.Cierra - os.time()) / 60))
	avisar(
		player,
		`Pujaste {monto} de oro por {barrio.Nombre} #{select(2, CFG.Partir(id))}. Cierra en {falta} min.{if extendido
			then " El cierre se corrió unos minutos."
			else ""}`,
		"Oro"
	)
	ParcelaManager.RefrescarCarteles()
	return NetworkBridge.Ok({ Parcela = resumen(id, escrito, player) })
end

local function pagarAlquiler(player: Player, id: string, dias: number): Types.Respuesta
	local registro = leer(id, 0)
	if not registro or registro.Dueno ~= player.UserId then
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local ahora = os.time()
	if CFG.Libre(registro.Hasta, ahora) then
		avisar(player, "Perdiste esa parcela: pasó el plazo de gracia.")
		anotarEnPerfil(player, id, false)
		return NetworkBridge.Fail("NOT_FOUND")
	end
	local tope = CFG.DiasQuePuedePagar(registro.Hasta, ahora)
	if dias < 1 or dias > tope then
		avisar(player, `Podés pagar hasta {tope} días más.`)
		return NetworkBridge.Fail("INVALID_ARGS")
	end
	local costo = CFG.Alquiler(dias)
	if not DataManager.SpendGold(player, costo) then
		return NetworkBridge.Fail("INSUFFICIENT_FUNDS")
	end
	local esperado = 0
	local gano, escrito = escribir(id, function(actual: Registro?): Registro?
		if not actual or actual.Dueno ~= player.UserId then
			return nil
		end
		-- Si estaba vencida pero en gracia, el alquiler corre desde hoy.
		local base = math.max(actual.Hasta, ahora)
		actual.Hasta = base + dias * 86400
		esperado = actual.Hasta
		return actual
	end)
	if not gano then
		-- La escritura pudo entrar y fallar igual (timeout después del commit).
		-- La prueba de que entró es que la fecha pagada llegó hasta donde la
		-- dejó el cambio: sin esto se devolvía el oro de un alquiler ya pagado.
		local releido = leer(id, 0)
		if releido and esperado > 0 and releido.Hasta >= esperado then
			avisar(player, `Alquiler pagado: {dias} día(s) por {costo} de oro.`, "Exito")
			return NetworkBridge.Ok({ Parcela = resumen(id, releido, player) })
		end
		devolverOro(
			player,
			costo,
			`parcela:{id}:alquiler-rechazado:{player.UserId}:{os.time()}`,
			"Alquiler no registrado"
		)
		avisar(player, "No se pudo registrar el pago. No se te cobró nada.")
		return NetworkBridge.Fail("INTERNAL_ERROR")
	end
	avisar(player, `Alquiler pagado: {dias} día(s) por {costo} de oro.`, "Exito")
	return NetworkBridge.Ok({ Parcela = resumen(id, escrito, player) })
end

local function permiso(player: Player, id: string, usuarioId: number, nivel: string?): Types.Respuesta
	local registro = leer(id, 0)
	if not registro or registro.Dueno ~= player.UserId then
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	if usuarioId == player.UserId then
		return NetworkBridge.Fail("INVALID_ARGS")
	end
	if nivel ~= nil and not CFG.PermisoValido(nivel) then
		return NetworkBridge.Fail("INVALID_ARGS")
	end
	local gano, escrito = escribir(id, function(actual: Registro?): Registro?
		if not actual or actual.Dueno ~= player.UserId then
			return nil
		end
		local clave2 = tostring(usuarioId)
		if nivel == nil then
			actual.Permisos[clave2] = nil
			return actual
		end
		local cuantos = 0
		for _ in actual.Permisos do
			cuantos += 1
		end
		if actual.Permisos[clave2] == nil and cuantos >= CFG.MaxInvitados then
			return nil
		end
		actual.Permisos[clave2] = nivel :: Permiso
		return actual
	end)
	if not gano then
		avisar(player, `No se pudo cambiar el permiso (¿más de {CFG.MaxInvitados} invitados?).`)
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	avisar(player, if nivel then `Permiso puesto: {nivel}.` else "Permiso quitado.", "Exito")
	return NetworkBridge.Ok({ Parcela = resumen(id, escrito, player) })
end

local function renombrar(player: Player, id: string, nombre: string): Types.Respuesta
	if not CFG.NombreValido(nombre) then
		return NetworkBridge.Fail("INVALID_ARGS")
	end
	-- El nombre va a un cartel que cualquiera lee a 220 studs, así que pasa por
	-- el filtro de Roblox igual que el de una hermandad o una pestaña de bóveda.
	-- `NombreValido` solo limita el juego de caracteres y el largo. El filtro
	-- cede el hilo, por eso va antes del UpdateAsync.
	local ok, filtrado = pcall(function(): string
		local r = TextService:FilterStringAsync(nombre, player.UserId, Enum.TextFilterContext.PublicChat)
		return r:GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		return NetworkBridge.Fail("INTERNAL_ERROR")
	end
	if filtrado ~= nombre then
		avisar(player, "Ese nombre no está permitido.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local gano, escrito = escribir(id, function(actual: Registro?): Registro?
		if not actual or actual.Dueno ~= player.UserId then
			return nil
		end
		actual.Nombre = nombre
		return actual
	end)
	if not gano then
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	ParcelaManager.RefrescarCarteles()
	return NetworkBridge.Ok({ Parcela = resumen(id, escrito, player) })
end

-- Fusionar dos parcelas vecinas y propias: comparten nombre y cofre, y el área
-- de construcción pasa a ser la suma de las dos.
local function fusionar(player: Player, idA: string, idB: string): Types.Respuesta
	if not CFG.Fusionables(idA, idB) then
		avisar(player, "Solo se fusionan parcelas vecinas del mismo barrio.")
		return NetworkBridge.Fail("INVALID_ARGS")
	end
	local a, b = leer(idA, 0), leer(idB, 0)
	local ahora = os.time()
	if not a or not b or a.Dueno ~= player.UserId or b.Dueno ~= player.UserId then
		avisar(player, "Las dos parcelas tienen que ser tuyas.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	-- Con un inquilino adentro no se fusiona: cambiaría lo que alquiló.
	for _, registro in { a, b } do
		local inquilino = registro.Alquilado
		if inquilino and CFG.SubalquilerActivo(inquilino.Hasta, ahora) then
			avisar(player, "No se puede fusionar una parcela alquilada.")
			return NetworkBridge.Fail("NOT_ALLOWED")
		end
	end
	if CFG.Vencida(a.Hasta, ahora) or CFG.Vencida(b.Hasta, ahora) then
		avisar(player, "Primero poné al día el alquiler de las dos.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end

	local okA = escribir(idA, function(actual: Registro?): Registro?
		if not actual or actual.Dueno ~= player.UserId then
			return nil
		end
		local lista: { string } = actual.Fusion or {}
		if not table.find(lista, idB) then
			table.insert(lista, idB)
		end
		actual.Fusion = lista
		return actual
	end)
	if not okA then
		return NetworkBridge.Fail("INTERNAL_ERROR")
	end
	local okB = escribir(idB, function(actual: Registro?): Registro?
		if not actual or actual.Dueno ~= player.UserId then
			return nil
		end
		local lista: { string } = actual.Fusion or {}
		if not table.find(lista, idA) then
			table.insert(lista, idA)
		end
		actual.Fusion = lista
		return actual
	end)
	if not okB then
		-- Deshacer el lado que sí entró, para que no quede una fusión a medias.
		escribir(idA, function(actual: Registro?): Registro?
			if not actual then
				return nil
			end
			local lista: { string } = actual.Fusion or {}
			local donde = table.find(lista, idB)
			if donde then
				table.remove(lista, donde)
			end
			actual.Fusion = lista
			return actual
		end)
		avisar(player, "No se pudo fusionar. Quedó todo como estaba.")
		return NetworkBridge.Fail("INTERNAL_ERROR")
	end
	avisar(player, "Parcelas fusionadas.", "Exito")
	ParcelaManager.RefrescarCarteles()
	return NetworkBridge.Ok({ Fusion = { idA, idB } })
end

-- El dueño publica (o retira) la oferta de alquiler de su parcela. `oferta`
-- nil la retira. No se puede cambiar mientras hay un inquilino adentro: lo que
-- pactaron vale hasta que se le termine.
local function ofertar(player: Player, id: string, oferta: Oferta?): Types.Respuesta
	local ahora = os.time()
	local gano, escrito = escribir(id, function(actual: Registro?): Registro?
		if not actual or actual.Dueno ~= player.UserId then
			return nil
		end
		if CFG.Vencida(actual.Hasta, os.time()) then
			return nil -- primero ponete al día con el barrio
		end
		local inquilino = actual.Alquilado
		if inquilino and CFG.SubalquilerActivo(inquilino.Hasta, os.time()) then
			return nil
		end
		actual.Oferta = oferta
		actual.Alquilado = nil
		return actual
	end)
	if not gano then
		avisar(player, "No se puede cambiar la oferta ahora (¿alquiler vencido, o hay inquilino?).")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	if oferta then
		local dias = CFG.DiasSubalquilables((escrito :: Registro).Hasta, ahora, oferta.MaxDias)
		avisar(
			player,
			`La ofreciste a {oferta.PorDia} de oro por día, hasta {dias} día(s), como {oferta.Nivel}.`,
			"Exito"
		)
	else
		avisar(player, "Retiraste la oferta de alquiler.", "Info")
	end
	ParcelaManager.RefrescarCarteles()
	return NetworkBridge.Ok({ Parcela = resumen(id, escrito, player) })
end

-- Otro jugador toma la parcela en alquiler por unos días. El oro va al dueño
-- menos la comisión del barrio, que se quema: es oro entre jugadores y conviene
-- que el circuito pierda algo, como el impuesto de las subastas.
local function tomar(player: Player, id: string, dias: number): Types.Respuesta
	local registro = leer(id, 0)
	local ahora = os.time()
	if not registro or CFG.Libre(registro.Hasta, ahora) or CFG.Vencida(registro.Hasta, ahora) then
		avisar(player, "Esa parcela no está en alquiler.")
		return NetworkBridge.Fail("NOT_FOUND")
	end
	if registro.Dueno == player.UserId then
		avisar(player, "Es tu propia parcela.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	local oferta = registro.Oferta
	if not oferta then
		avisar(player, "El dueño no la está ofreciendo.")
		return NetworkBridge.Fail("NOT_FOUND")
	end
	local inquilino = registro.Alquilado
	if inquilino and CFG.SubalquilerActivo(inquilino.Hasta, ahora) then
		avisar(player, "Ya la está alquilando alguien.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	-- Nunca más días de los que el dueño tiene pagos al barrio: si no, la
	-- parcela podría vencer con el inquilino adentro y la pierden los dos.
	local tope = CFG.DiasSubalquilables(registro.Hasta, ahora, oferta.MaxDias)
	if tope <= 0 then
		avisar(player, "Al dueño no le quedan días pagos para alquilar.")
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	if dias < 1 or dias > tope then
		avisar(player, `Podés alquilarla entre 1 y {tope} día(s).`)
		return NetworkBridge.Fail("INVALID_ARGS")
	end
	local costo = CFG.CostoSubalquiler(oferta.PorDia, dias)
	local duenoId = registro.Dueno

	-- Se cobra y después se escribe; si no entra, se devuelve.
	if not DataManager.SpendGold(player, costo) then
		avisar(player, `Alquilarla {dias} día(s) cuesta {costo} de oro.`)
		return NetworkBridge.Fail("INSUFFICIENT_FUNDS")
	end
	local gano, escrito = escribir(id, function(actual: Registro?): Registro?
		if not actual or actual.Dueno ~= duenoId or CFG.Vencida(actual.Hasta, os.time()) then
			return nil
		end
		local vigente = actual.Alquilado
		if vigente and CFG.SubalquilerActivo(vigente.Hasta, os.time()) then
			return nil -- otro la tomó primero
		end
		local actualOferta = actual.Oferta
		-- La oferta tiene que seguir siendo la misma que vio el inquilino.
		if
			not actualOferta
			or actualOferta.PorDia ~= oferta.PorDia
			or actualOferta.Nivel ~= oferta.Nivel
			or CFG.DiasSubalquilables(actual.Hasta, os.time(), actualOferta.MaxDias) < dias
		then
			return nil
		end
		actual.Alquilado = {
			Inquilino = player.UserId,
			InquilinoNombre = player.DisplayName,
			Hasta = os.time() + dias * 86400,
			Nivel = actualOferta.Nivel,
			PorDia = actualOferta.PorDia,
		}
		-- La oferta se retira: una parcela, un inquilino.
		actual.Oferta = nil
		return actual
	end)
	if not gano then
		-- Pudo escribirse y fallar igual. La prueba de que entró es que el
		-- inquilino de la parcela soy yo: sin esto se devolvía el oro de un
		-- alquiler que había quedado registrado, y se entraba gratis (con nivel
		-- Socio, que además construye y abre el cofre de bóveda).
		local releido = leer(id, 0)
		local vigente = releido and releido.Alquilado
		if vigente and vigente.Inquilino == player.UserId and CFG.SubalquilerActivo(vigente.Hasta, os.time()) then
			escrito = releido
		else
			devolverOro(player, costo, `parcela:{id}:toma-rechazada:{player.UserId}:{os.time()}`, "Alquiler no tomado")
			avisar(player, "La oferta cambió o alguien la tomó primero. No se te cobró nada.")
			return NetworkBridge.Fail("NOT_ALLOWED")
		end
	end
	-- Al dueño le llega el neto: directo si está acá, por buzón si no (con id
	-- fijo, así un reintento no paga dos veces).
	local neto = CFG.NetoSubalquiler(costo)
	local dueno = Players:GetPlayerByUserId(duenoId)
	local pagado = false
	if dueno and DataManager.PerfilActivo(dueno) then
		pagado = DataManager.AddGold(dueno, neto)
		if pagado then
			avisar(dueno, `{player.DisplayName} te alquiló {id} por {dias} día(s): +{neto} de oro.`, "Oro")
		end
	end
	if not pagado then
		Buzon.EnviarOro(duenoId, neto, `Alquiler de {id}`, `parcela:{id}:alquiler:{os.time()}:{player.UserId}`)
	end
	avisar(player, `Alquilaste {id} por {dias} día(s) como {oferta.Nivel}. Costó {costo} de oro.`, "Exito")
	ParcelaManager.RefrescarCarteles()
	return NetworkBridge.Ok({ Parcela = resumen(id, escrito, player) })
end

local function abandonar(player: Player, id: string): Types.Respuesta
	local fusionadas: { string } = {}
	local gano = escribir(id, function(actual: Registro?): Registro?
		if not actual or actual.Dueno ~= player.UserId then
			return nil
		end
		-- Con inquilino adentro no se suelta: le cobraste por unos días.
		local inquilino = actual.Alquilado
		if inquilino and CFG.SubalquilerActivo(inquilino.Hasta, os.time()) then
			return nil
		end
		fusionadas = actual.Fusion or {}
		return {
			Id = id,
			Dueno = 0,
			DuenoNombre = "",
			Desde = 0,
			Hasta = 0,
			Permisos = {},
			-- Una puja superada que todavía no se pudo devolver se sigue
			-- debiendo aunque el dueño suelte la parcela.
			Reembolsos = actual.Reembolsos,
		}
	end)
	if not gano then
		return NetworkBridge.Fail("NOT_ALLOWED")
	end
	-- Soltar también las fusiones que la tenían de compañera: si no, la vecina
	-- queda fusionada con una parcela libre.
	for _, vecina in fusionadas do
		desfusionar(vecina, id)
	end
	anotarEnPerfil(player, id, false)
	avisar(player, "Dejaste la parcela. No hay devolución del oro.", "Aviso")
	ParcelaManager.RefrescarCarteles()
	return NetworkBridge.Ok({ Parcela = resumen(id, nil, player) })
end

------------------------------------------------------------------------
-- Mundo: límites, cartel y cofre de bóveda
------------------------------------------------------------------------

local function barriosDeEsteServidor(): { Barrio }
	local zona = ZoneManager.ZonaActual()
	local lista: { Barrio } = {}
	for _, barrio in CFG.Barrios do
		-- En el servidor de pruebas se arman todos, así se pueden ver.
		if zona == "Pruebas" or barrio.Zona == zona then
			table.insert(lista, barrio)
		end
	end
	return lista
end

local function textoCartel(id: string): string
	local registro = leer(id)
	local barrio, numero = CFG.Partir(id)
	local titulo = if barrio then `{barrio.Nombre} #{numero}` else id
	if not registro or CFG.Libre(registro.Hasta, os.time()) then
		local remate = if registro then registro.Remate else nil
		if remate and remate.Cierra > os.time() then
			local falta = math.max(1, math.floor((remate.Cierra - os.time()) / 60))
			return `{titulo}\nEN REMATE · {remate.Puja} de oro\n{remate.PujadorNombre} · cierra en {falta} min`
		end
		local precio = if barrio then barrio.Precio else 0
		return `{titulo}\nEN REMATE · desde {precio} de oro`
	end
	local nombre = registro.Nombre or `Casa de {registro.DuenoNombre}`
	if CFG.Vencida(registro.Hasta, os.time()) then
		return `{titulo}\n{nombre}\nALQUILER VENCIDO`
	end
	local inquilino = registro.Alquilado
	if inquilino and CFG.SubalquilerActivo(inquilino.Hasta, os.time()) then
		local dias = math.max(1, math.ceil((inquilino.Hasta - os.time()) / 86400))
		return `{titulo}\n{nombre}\nalquilada por {inquilino.InquilinoNombre} ({dias} día/s)`
	end
	if registro.Oferta then
		return `{titulo}\n{nombre}\nSE ALQUILA · {registro.Oferta.PorDia} de oro por día`
	end
	return `{titulo}\n{nombre}\nde {registro.DuenoNombre}`
end

-- Un alquiler entre jugadores vencía sin aviso: el inquilino perdía el acceso
-- (y el cofre de bóveda, si era Socio) de un momento a otro sin enterarse. Se
-- avisa cuando queda un día y cuando queda una hora, y en el momento del
-- vencimiento a los dos. Solo a quien esté en este servidor: el aviso es una
-- cortesía, no un derecho, y mandarlo por buzón sería ruido en la bandeja.
local AVISOS_ALQUILER = { 86400, 3600 }
-- Qué avisos ya salieron, por alquiler concreto. La clave incluye `Hasta`, así
-- que renovar el alquiler habilita los avisos de nuevo, y el ciclo de 45 s no
-- repite el mismo tres veces.
local avisadosAlquiler: { [string]: boolean } = {}

local function jugadorPorId(userId: number): Player?
	for _, player in Players:GetPlayers() do
		if player.UserId == userId then
			return player
		end
	end
	return nil
end

local function avisarVencimientos()
	local ahora = os.time()
	local vistos: { [string]: boolean } = {}
	for _, barrio in barriosDeEsteServidor() do
		for numero = 1, CFG.CantidadDe(barrio) do
			local id = CFG.Id(barrio.Id, numero)
			local entrada = cache[id]
			local registro = entrada and entrada.registro
			local alquiler = registro and registro.Alquilado
			if not registro or not alquiler then
				continue
			end
			local restante = alquiler.Hasta - ahora
			local inquilino = jugadorPorId(alquiler.Inquilino)
			local dueno = jugadorPorId(registro.Dueno)
			local nombre = registro.Nombre or id
			if restante <= 0 then
				local marca = `{id}:{alquiler.Hasta}:fin`
				vistos[marca] = true
				if not avisadosAlquiler[marca] then
					avisadosAlquiler[marca] = true
					if inquilino then
						avisar(inquilino, `Se terminó tu alquiler de {nombre}.`, "Info")
					end
					if dueno then
						avisar(dueno, `{nombre} quedó libre: se terminó el alquiler.`, "Info")
					end
				end
				continue
			end
			for _, umbral in AVISOS_ALQUILER do
				if restante > umbral then
					continue
				end
				local marca = `{id}:{alquiler.Hasta}:{umbral}`
				vistos[marca] = true
				if not avisadosAlquiler[marca] and inquilino then
					avisadosAlquiler[marca] = true
					local cuanto = if umbral >= 86400 then "un día" else "una hora"
					avisar(inquilino, `A tu alquiler de {nombre} le queda menos de {cuanto}.`, "Info")
				end
			end
		end
	end
	-- Se olvidan las marcas de alquileres que ya no existen: si no, la tabla
	-- crecería con cada alquiler que pasó por este servidor.
	for marca in avisadosAlquiler do
		if not vistos[marca] then
			avisadosAlquiler[marca] = nil
		end
	end
end

function ParcelaManager.RefrescarCarteles()
	for id, etiqueta in carteles do
		if etiqueta.Parent then
			etiqueta.Text = textoCartel(id)
		else
			carteles[id] = nil
		end
	end
end

local function construirParcela(barrio: Barrio, numero: number, padre: Folder)
	local id = CFG.Id(barrio.Id, numero)
	local centro = CFG.Centro(barrio, numero)
	local carpeta = Instance.new("Folder")
	carpeta.Name = id
	carpeta:SetAttribute("Parcela", id)
	carpeta.Parent = padre

	local piso = Instance.new("Part")
	piso.Name = "Piso"
	piso.Anchored = true
	piso.Size = Vector3.new(barrio.Lado, 1, barrio.Lado)
	piso.Position = centro
	piso.Color = Color3.fromRGB(135, 125, 110)
	piso.Material = Enum.Material.Ground
	piso.TopSurface = Enum.SurfaceType.Smooth
	piso:SetAttribute("Parcela", id)
	piso.Parent = carpeta

	-- Cuatro postes para que se vea el límite sin tapar la vista.
	local mitad = barrio.Lado / 2
	for i, esquina in { Vector2.new(-1, -1), Vector2.new(1, -1), Vector2.new(-1, 1), Vector2.new(1, 1) } do
		local poste = Instance.new("Part")
		poste.Name = `Poste{i}`
		poste.Anchored = true
		poste.Size = Vector3.new(1.4, 7, 1.4)
		poste.Position = centro + Vector3.new(esquina.X * mitad, 4, esquina.Y * mitad)
		poste.Color = Color3.fromRGB(95, 70, 45)
		poste.Material = Enum.Material.Wood
		poste.Parent = carpeta
	end

	-- Cartel con el estado, visible de lejos.
	local mastil = Instance.new("Part")
	mastil.Name = "Cartel"
	mastil.Anchored = true
	mastil.Size = Vector3.new(1, 9, 1)
	mastil.Position = centro + Vector3.new(0, 5, -mitad - 2)
	mastil.Color = Color3.fromRGB(110, 85, 55)
	mastil.Material = Enum.Material.Wood
	mastil.Parent = carpeta

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(240, 90)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 5, 0)
	billboard.MaxDistance = 220
	billboard.AlwaysOnTop = false
	billboard.Parent = mastil

	local etiqueta = Instance.new("TextLabel")
	etiqueta.Size = UDim2.fromScale(1, 1)
	etiqueta.BackgroundTransparency = 0.3
	etiqueta.BackgroundColor3 = Color3.fromRGB(25, 22, 18)
	etiqueta.TextColor3 = Color3.fromRGB(245, 235, 210)
	etiqueta.TextScaled = true
	etiqueta.Font = Enum.Font.GothamMedium
	etiqueta.Text = textoCartel(id)
	etiqueta.Parent = billboard
	carteles[id] = etiqueta

	-- Cofre de bóveda de la parcela: el tag lo usa VaultManager y el atributo
	-- Parcela es lo que le deja preguntar si este jugador tiene permiso.
	local cofre = Instance.new("Part")
	cofre.Name = "CofreVault"
	cofre.Anchored = true
	cofre.Size = Vector3.new(4, 3, 2.5)
	cofre.Position = centro + Vector3.new(mitad - 4, 2, -mitad + 4)
	cofre.Color = Color3.fromRGB(120, 85, 45)
	cofre.Material = Enum.Material.WoodPlanks
	cofre:SetAttribute("Parcela", id)
	cofre.Parent = carpeta
	CollectionService:AddTag(cofre, "CofreVault")
end

local function construirMundo()
	local barrios = barriosDeEsteServidor()
	if #barrios == 0 then
		return
	end
	local padre = Instance.new("Folder")
	padre.Name = "Parcelas"
	padre.Parent = Workspace
	for _, barrio in barrios do
		for numero = 1, CFG.CantidadDe(barrio) do
			construirParcela(barrio, numero, padre)
		end
	end
	if RunService:IsStudio() then
		print(`[Parcelas] {#barrios} barrio(s) armados; la primera está en {CFG.Centro(barrios[1], 1)}`)
	end
end

------------------------------------------------------------------------
-- Init
------------------------------------------------------------------------

local function listar(player: Player, barrioId: string?): Types.Respuesta
	local lista: { any } = {}
	for _, barrio in CFG.Barrios do
		if barrioId and barrio.Id ~= barrioId then
			continue
		end
		for numero = 1, CFG.CantidadDe(barrio) do
			local id = CFG.Id(barrio.Id, numero)
			local registro = leer(id)
			-- Si hay un remate vencido, se cierra acá: el panel es el lugar que
			-- más se mira, así que es donde conviene disparar el cierre.
			if registro and registro.Remate and registro.Remate.Cierra <= os.time() then
				registro = cerrarRemate(id, registro)
			end
			table.insert(lista, resumen(id, registro, player))
		end
	end
	return NetworkBridge.Ok({ Parcelas = lista, Mias = misParcelas(player), Alquiler = CFG.AlquilerDiario })
end

function ParcelaManager.Init()
	if iniciado then
		return
	end
	iniciado = true
	-- Studio escribe en su propio store, igual que los perfiles, las subastas y
	-- los castillos. Sin el sufijo, probar en Studio con "Enable Studio Access
	-- to API Services" prendido tocaba las parcelas **reales**: un remate que
	-- cerraba en Studio le entregaba a la cuenta de prueba la parcela de un
	-- jugador, y `abandonar` liberaba una parcela de verdad.
	store = DataStoreService:GetDataStore(NOMBRE_STORE .. (if RunService:IsStudio() then "_Studio" else ""))
	local opciones = Instance.new("DataStoreGetOptions")
	opciones.UseCache = false
	sinCache = opciones

	construirMundo()

	-- VaultManager pregunta esto cuando el cofre tiene atributo Parcela.
	VaultManager.SetPermisoParcela(function(player: Player, id: string): boolean
		return ParcelaManager.PuedeConstruir(player, id)
	end)

	-- Arquitecto de Viviendas (NPC-033).
	NpcManager.RegistrarAccion("ParcelasAbrir", function(player: Player): boolean
		NetworkBridge.Server.FireClient("ParcelaPanel", player, true)
		return true
	end)

	NetworkBridge.Server.OnInvoke("ParcelaListar", function(player: Player, barrioId: unknown): Types.Respuesta
		local id = if barrioId == nil then nil else NetworkBridge.Guard.String(barrioId, 32)
		if barrioId ~= nil and not id then
			return NetworkBridge.Fail("INVALID_ARGS")
		end
		return listar(player, id)
	end)

	NetworkBridge.Server.OnInvoke(
		"ParcelaAccion",
		function(player: Player, accion: unknown, id: unknown, extra: unknown): Types.Respuesta
			local nombreAccion = NetworkBridge.Guard.OneOf(accion, ACCIONES)
			local parcelaId = NetworkBridge.Guard.String(id, 48)
			if not nombreAccion or not parcelaId or not CFG.Valido(parcelaId) then
				return NetworkBridge.Fail("INVALID_ARGS")
			end
			if not DataManager.GetData(player) then
				return NetworkBridge.Fail("DATA_NOT_LOADED")
			end
			if not unaPorVez(player) then
				return NetworkBridge.Fail("RATE_LIMITED")
			end

			local ok, resultado = pcall(function(): Types.Respuesta
				if nombreAccion == "Pujar" then
					local monto = NetworkBridge.Guard.Integer(extra, 1, 100_000_000)
					if not monto then
						return NetworkBridge.Fail("INVALID_ARGS")
					end
					return pujar(player, parcelaId, monto)
				elseif nombreAccion == "Alquiler" then
					local dias = NetworkBridge.Guard.Integer(extra, 1, CFG.DiasMaximos)
					if not dias then
						return NetworkBridge.Fail("INVALID_ARGS")
					end
					return pagarAlquiler(player, parcelaId, dias)
				elseif nombreAccion == "Permiso" then
					-- extra = { Usuario = <UserId>, Nivel = <"Socio"|...|nil> }
					if typeof(extra) ~= "table" then
						return NetworkBridge.Fail("INVALID_ARGS")
					end
					local tabla: { [string]: unknown } = extra :: any
					local usuario = NetworkBridge.Guard.Integer(tabla.Usuario, 1, 2 ^ 53)
					if not usuario then
						return NetworkBridge.Fail("INVALID_ARGS")
					end
					local nivel = if tabla.Nivel == nil then nil else NetworkBridge.Guard.OneOf(tabla.Nivel, NIVELES)
					if tabla.Nivel ~= nil and not nivel then
						return NetworkBridge.Fail("INVALID_ARGS")
					end
					return permiso(player, parcelaId, usuario, nivel)
				elseif nombreAccion == "Renombrar" then
					local nombre = NetworkBridge.Guard.String(extra, CFG.LargoNombre)
					if not nombre then
						return NetworkBridge.Fail("INVALID_ARGS")
					end
					return renombrar(player, parcelaId, nombre)
				elseif nombreAccion == "Ofertar" then
					-- extra = nil para retirar, o { PorDia, MaxDias, Nivel }
					if extra == nil then
						return ofertar(player, parcelaId, nil)
					end
					if typeof(extra) ~= "table" then
						return NetworkBridge.Fail("INVALID_ARGS")
					end
					local tabla: { [string]: unknown } = extra :: any
					if not CFG.OfertaValida(tabla.PorDia, tabla.MaxDias, tabla.Nivel) then
						return NetworkBridge.Fail("INVALID_ARGS")
					end
					return ofertar(player, parcelaId, {
						PorDia = tabla.PorDia :: number,
						MaxDias = tabla.MaxDias :: number,
						Nivel = tabla.Nivel :: Permiso,
					})
				elseif nombreAccion == "Tomar" then
					local dias = NetworkBridge.Guard.Integer(extra, 1, CFG.Subalquiler.MaxDias)
					if not dias then
						return NetworkBridge.Fail("INVALID_ARGS")
					end
					return tomar(player, parcelaId, dias)
				elseif nombreAccion == "Fusionar" then
					local otra = NetworkBridge.Guard.String(extra, 48)
					if not otra or not CFG.Valido(otra) then
						return NetworkBridge.Fail("INVALID_ARGS")
					end
					return fusionar(player, parcelaId, otra)
				end
				return abandonar(player, parcelaId)
			end)
			enCurso[player] = nil
			if not ok then
				warn(`[Parcelas] {nombreAccion} falló: {resultado}`)
				return NetworkBridge.Fail("INTERNAL_ERROR")
			end
			return resultado
		end
	)

	-- Al entrar: parcelas que ganó en un remate mientras estaba desconectado.
	DataManager.PerfilCargado:Connect(function(player: Player)
		task.spawn(function()
			local ok, lista = conReintentos(2, function()
				return obtenerStore():GetAsync(claveGanadas(player.UserId), sinCache)
			end)
			if not ok or typeof(lista) ~= "table" then
				return
			end
			local ids: { string } = lista :: any
			if #ids == 0 then
				return
			end
			for _, id in ids do
				-- Se confirma contra el DataStore: la fuente de verdad es quién
				-- figura como dueño, no esta lista.
				local registro = leer(id, 0)
				if registro and registro.Dueno == player.UserId then
					anotarEnPerfil(player, id, true)
					avisar(player, `Ganaste el remate de {id} mientras no estabas: ya es tuya.`, "Exito")
				end
			end
			conReintentos(2, function()
				obtenerStore():RemoveAsync(claveGanadas(player.UserId))
				return true
			end)
		end)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		enCurso[player] = nil
	end)

	-- Los carteles se refrescan solos: otro servidor pudo vender o perder una.
	task.spawn(function()
		while true do
			task.wait(REFRESCO)
			-- De paso se cierran los remates vencidos de este barrio, por si
			-- nadie abrió el panel: el ganador ya pagó y merece su parcela.
			pcall(function()
				for _, barrio in barriosDeEsteServidor() do
					for numero = 1, CFG.CantidadDe(barrio) do
						local id = CFG.Id(barrio.Id, numero)
						local registro = cache[id] and cache[id].registro
						if registro and registro.Remate and registro.Remate.Cierra <= os.time() then
							cerrarRemate(id, leer(id, 0))
						end
					end
				end
			end)
			pcall(ParcelaManager.RefrescarCarteles)
			-- Después de refrescar: así los avisos leen la caché recién puesta
			-- al día y no el estado de hace 45 segundos.
			pcall(avisarVencimientos)
		end
	end)
end

return ParcelaManager
