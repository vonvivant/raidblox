--!strict
-- TrampasManager: el registro compartido de trampas.
--
-- Dos orígenes:
--   * De mazmorra: ocultas DE VERDAD. No tienen ninguna pieza en el Workspace;
--     existen solo acá, en la memoria del servidor, así un cliente modificado
--     no puede leer dónde están. El servidor mira cada poco si alguien de la
--     instancia las pisó. Quien las detecta con UNTRAP (y su grupo en la misma
--     instancia) recibe sus posiciones por `TrampasDetectadas`; nadie más.
--   * De jugador: la Trampa de Oso del Chatarrero. Ya es visible (tiene pieza)
--     y la dispara su propio manager; acá se registra para que un Asesino
--     enemigo la pueda desarmar. Las de aliados no se tocan.
--   * De jugador, oculta: la Trampa de Red Raíz del Arquero (RegistrarOculta).
--     Sin pieza, como las de mazmorra; la ve su dueño, la detecta un Asesino
--     enemigo con UNTRAP, y la dispara este manager sobre el primer enemigo
--     que la pisa. Si se puso dentro de una mazmorra, es de esa instancia.
--
-- UNTRAP (DesarmeTactico) detecta en 15 studs y abre una ventana de 30 s para
-- desarmar lo detectado con el mismo minijuego de UNLOCK. El desarme se pide
-- con la acción de clase "Desarmar" (sin ids del cliente: el servidor elige la
-- trampa detectada más cercana), y el resultado lo decide el servidor.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Mecanismos = require(ReplicatedStorage.Modules.Mecanismos)
local MecanismosConfig = require(ReplicatedStorage.Configs.MecanismosConfig)
local AsesinoConfig = require(ReplicatedStorage.Configs.AsesinoConfig)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local BandoManager = require(script.Parent.Parent.BandoManager)
local CombatManager = require(script.Parent.Parent.Combate.CombatManager)
local MecanismosComun = require(script.Parent.MecanismosComun)
local DesafiosGanzua = require(script.Parent.DesafiosGanzua)
local Resurrecciones = require(script.Parent.Parent.Combate.Resurrecciones)

type Combatiente = CombatManager.Combatiente

type Entrada = {
	Datos: Mecanismos.Trampa,
	Posicion: Vector3,
	Radio: number,
	Pieza: BasePart?, -- solo las de jugador
	DuenioPlayer: Player?,
	-- Solo las ocultas de jugador: qué hacen al saltar, hasta cuándo duran y
	-- de qué tipo son (para el límite por dueño).
	AlActivar: ((victima: Combatiente) -> ())?,
	Hasta: number?,
	Tipo: string?,
}

local TrampasManager = {}

local entradas: { [string]: Entrada } = {}
local contador = 0
local aleatorio = Random.new()
local iniciado = false

local function ahora(): number
	return Workspace:GetServerTimeNow()
end

local function avisar(player: Player, texto: string, tipo: string?)
	NetworkBridge.Server.FireClient("Notificacion", player, texto, tipo or "Error")
end

local function hostil(player: Player, e: Entrada): boolean
	local duenio = e.DuenioPlayer
	return duenio ~= nil and duenio ~= player and duenio.Parent == Players and BandoManager.SonHostiles(duenio, player)
end

-- ¿Puede este jugador interactuar con esta trampa? Las de mazmorra, si es de
-- la instancia; las de jugador, si está cerca (son del mundo abierto).
local function alAlcance(player: Player, e: Entrada): boolean
	local instancia = e.Datos.Instancia
	return Mecanismos.TrampaAlAlcance(instancia, instancia ~= "mundo" and MecanismosComun.Autorizado(player, instancia))
end

local function quitar(id: string)
	local e = entradas[id]
	entradas[id] = nil
	if e then
		local pieza = e.Pieza
		if pieza and pieza.Parent then
			pieza:Destroy() -- la de jugador: su manager ve que ya no está y termina
		end
	end
end

------------------------------------------------------------------------
-- Lo que ve cada uno
------------------------------------------------------------------------

-- Le manda a un jugador las trampas que ve hoy. Solo las suyas: la lista se
-- arma con `LaVe`, nunca con todas.
local function enviarA(player: Player)
	local t = ahora()
	local uid = player.UserId
	local lista = {}
	for id, e in entradas do
		local d = e.Datos
		if (d.Estado == "Armada" or d.Estado == "Desarmandose") and Mecanismos.LaVe(d, uid, t) then
			table.insert(lista, { Id = id, Posicion = e.Posicion, Radio = e.Radio, Hasta = d.Detectada[uid] })
		end
	end
	NetworkBridge.Server.FireClient("TrampasDetectadas", player, lista)
end

-- Lo que detectó `player` también lo ve su grupo en la misma instancia.
local function compartir(player: Player, d: Mecanismos.Trampa, hasta: number)
	if d.Instancia == "mundo" then
		return
	end
	for _, otro in MecanismosComun.Receptores(player, d.Instancia) do
		if otro ~= player then
			Mecanismos.MarcarDetectada(d, otro.UserId, hasta)
		end
	end
end

local function reenviar(d: Mecanismos.Trampa)
	for uid in d.Detectada do
		local p = Players:GetPlayerByUserId(uid)
		if p then
			enviarA(p)
		end
	end
end

------------------------------------------------------------------------
-- Activar
------------------------------------------------------------------------

local function activar(e: Entrada, victima: Combatiente)
	local d = e.Datos
	local propia = e.AlActivar
	if propia then
		propia(victima)
		reenviar(d)
		return
	end
	local fraccion = (MecanismosConfig.DanioTrampa :: any)[d.Dificultad] or 0.1
	CombatManager.DanioEntorno(victima, victima.Humanoid.MaxHealth * fraccion, "Fisico")
	CombatManager.Anunciar(victima, "¡Trampa!")
	reenviar(d)
end

------------------------------------------------------------------------
-- UNTRAP
------------------------------------------------------------------------

-- Detecta las trampas a su alcance. Devuelve cuántas ve ahora.
function TrampasManager.Detectar(c: Combatiente): number
	local player = c.Player
	if not player then
		return 0
	end
	local B = AsesinoConfig.Balance.Desarme
	local t = ahora()
	local hasta = t + B.VentanaDesarme
	local uid = player.UserId
	local vistas = 0
	for _, e in entradas do
		local d = e.Datos
		if d.Estado ~= "Armada" or not alAlcance(player, e) then
			continue
		end
		if d.Origen == "Jugador" and not hostil(player, e) then
			continue -- las de aliados ni se muestran: no hay nada que hacer con ellas
		end
		if (c.Raiz.Position - e.Posicion).Magnitude > B.Radio then
			continue
		end
		-- La ya vista se renueva; la nueva, con su chance.
		if Mecanismos.LaVe(d, uid, t) or aleatorio:NextNumber() < Mecanismos.ChanceDeteccion(d.Dificultad) then
			Mecanismos.MarcarDetectada(d, uid, hasta)
			compartir(player, d, hasta)
			vistas += 1
		end
	end
	if vistas > 0 then
		local instancia = MecanismosComun.InstanciaDe(player)
		local receptores: { Player } = if instancia then MecanismosComun.Receptores(player, instancia) else { player }
		for _, p in receptores do
			enviarA(p)
		end
		avisar(player, `Detectaste {vistas} trampa(s). Acercate y desarmalas.`, "Info")
	else
		avisar(player, "No ves ninguna trampa cerca.", "Info")
	end
	return vistas
end

-- Desarmar la trampa detectada más cercana (acción de clase "Desarmar").
function TrampasManager.Desarmar(player: Player)
	local c = CombatManager.DeJugador(player)
	if not c or not CombatManager.EstaVivo(c) then
		return
	end
	if not CombatManager.PuedeActuar(c) then
		avisar(player, "No podés desarmar ahora.")
		return
	end
	local B = AsesinoConfig.Balance.Desarme
	local t = ahora()
	local uid = player.UserId
	local elegida: Entrada? = nil
	local mejorD = math.huge
	local motivoCercana: string? = nil
	for _, e in entradas do
		local d = e.Datos
		if not alAlcance(player, e) or not Mecanismos.LaVe(d, uid, t) then
			continue
		end
		Mecanismos.VencerTrampa(d, t)
		local dist = (c.Raiz.Position - e.Posicion).Magnitude
		if dist > B.DistanciaDesarme then
			continue
		end
		local motivo = Mecanismos.PuedeDesarmar(d, uid, t, hostil(player, e), MecanismosComun.Fallos)
		if not motivo and dist < mejorD then
			elegida, mejorD = e, dist
		elseif motivo then
			motivoCercana = motivo
		end
	end
	if not elegida then
		avisar(player, motivoCercana or "No hay ninguna trampa detectada a tu alcance.")
		return
	end
	local e = elegida :: Entrada
	local d = e.Datos
	local p = (MecanismosConfig.Ganzua :: any)[d.Dificultad] :: MecanismosConfig.ParametrosGanzua
	local hasta = t + 0.5 + p.Tiempo + MecanismosConfig.Desafio.Tolerancia + MecanismosConfig.Desafio.MargenReserva
	if not Mecanismos.ReservarTrampa(d, uid, t, hasta) then
		avisar(player, "Otro jugador la está desarmando.")
		return
	end
	local emitido = DesafiosGanzua.Emitir(player, d.Dificultad, "Desarmando trampa", function(resultado, motivoFallo)
		local vivo = CombatManager.DeJugador(player)
		local cerca = vivo ~= nil and (vivo.Raiz.Position - e.Posicion).Magnitude <= B.DistanciaDesarme + 2
		if resultado == "Acierto" and vivo and cerca and alAlcance(player, e) then
			if Mecanismos.ConfirmarDesarme(d, uid, ahora()) then
				avisar(player, "Trampa desarmada.", "Oro")
				reenviar(d)
				quitar(d.Id)
			else
				avisar(player, "La trampa ya no está.")
			end
			return
		end
		if resultado == "Cancelado" or (resultado == "Acierto" and not cerca) then
			Mecanismos.VencerTrampa(d, math.huge) -- libera la reserva
			if resultado == "Acierto" then
				avisar(player, "Te alejaste de la trampa.")
			end
			return
		end
		Mecanismos.RegistrarFallo(MecanismosComun.Fallos, uid, ahora())
		if Mecanismos.FallarDesarme(d, uid) and vivo then
			avisar(player, motivoFallo or "¡La trampa saltó!")
			activar(e, vivo)
		else
			avisar(player, motivoFallo or "No pudiste desarmarla; sigue armada.")
		end
	end)
	if not emitido then
		Mecanismos.VencerTrampa(d, math.huge)
	end
end

------------------------------------------------------------------------
-- Registro
------------------------------------------------------------------------

-- Una trampa de mazmorra, oculta: sin pieza en el Workspace.
function TrampasManager.RegistrarMazmorra(
	id: string,
	instancia: string,
	dificultad: string,
	posicion: Vector3,
	alFallar: "Armada" | "Activar"
): (boolean, string?)
	if entradas[id] then
		return false, `{id}: ya registrada`
	end
	local datos, motivo = Mecanismos.NuevaTrampa({
		Id = id,
		Instancia = instancia,
		Dificultad = dificultad,
		Origen = "Mazmorra",
		AlFallar = alFallar,
	})
	if not datos then
		return false, motivo
	end
	entradas[id] = { Datos = datos, Posicion = posicion, Radio = MecanismosConfig.RadioTrampa, Pieza = nil }
	return true, nil
end

-- Una trampa de jugador (Chatarrero). La dispara su propio manager; acá se
-- registra para poder detectarla y desarmarla. Se borra sola cuando su pieza
-- desaparece. Devuelve el id.
function TrampasManager.RegistrarJugador(duenio: Combatiente, pieza: BasePart, radio: number): string?
	local player = duenio.Player
	if not player then
		return nil
	end
	contador += 1
	local id = `jugador:{player.UserId}:{contador}`
	local datos = Mecanismos.NuevaTrampa({
		Id = id,
		Instancia = "mundo",
		Dificultad = "Comun",
		Origen = "Jugador",
		Duenio = player.UserId,
		AlFallar = "Armada",
	})
	if not datos then
		return nil
	end
	entradas[id] = { Datos = datos, Posicion = pieza.Position, Radio = radio, Pieza = pieza, DuenioPlayer = player }
	pieza:SetAttribute("Trampa", id)
	pieza.AncestryChanged:Connect(function()
		if not pieza:IsDescendantOf(Workspace) then
			entradas[id] = nil
		end
	end)
	return id
end

-- Una trampa oculta de jugador (Trampa de Red Raíz). El servidor elige la
-- posición (quien llama la saca del personaje, nunca del cliente) y la
-- instancia (la del dueño). Sin pieza en el Workspace. Su dueño la ve; un
-- Asesino enemigo la puede detectar y desarmar. Dispara una sola vez sobre el
-- primer enemigo elegible y vence a los `Duracion` s. Devuelve el id.
export type OpcionesOculta = {
	Tipo: string,
	Radio: number,
	Duracion: number,
	AlActivar: (victima: Combatiente) -> (),
}

function TrampasManager.RegistrarOculta(duenio: Combatiente, posicion: Vector3, o: OpcionesOculta): string?
	local player = duenio.Player
	if not player or o.Duracion <= 0 or o.Radio <= 0 then
		return nil
	end
	contador += 1
	local id = `oculta:{player.UserId}:{contador}`
	local datos = Mecanismos.NuevaTrampa({
		Id = id,
		Instancia = Mecanismos.InstanciaDeTrampa(MecanismosComun.InstanciaDe(player)),
		Dificultad = "Comun",
		Origen = "Jugador",
		Duenio = player.UserId,
		AlFallar = "Armada",
	})
	if not datos then
		return nil
	end
	local hasta = ahora() + o.Duracion
	entradas[id] = {
		Datos = datos,
		Posicion = posicion,
		Radio = o.Radio,
		Pieza = nil,
		DuenioPlayer = player,
		AlActivar = o.AlActivar,
		Hasta = hasta,
		Tipo = o.Tipo,
	}
	-- Su dueño la ve (y solo él: ni su grupo, para no filtrar posiciones).
	Mecanismos.MarcarDetectada(datos, player.UserId, hasta)
	enviarA(player)
	return id
end

-- Cuántas trampas ocultas de `tipo` tiene armadas un jugador.
function TrampasManager.ActivasDe(player: Player, tipo: string): number
	local n = 0
	for _, e in entradas do
		if
			e.DuenioPlayer == player
			and e.Tipo == tipo
			and e.Datos.Estado ~= "Activada"
			and e.Datos.Estado ~= "Desarmada"
		then
			n += 1
		end
	end
	return n
end

-- Saca las trampas ocultas de un jugador (se fue, cambió de clase).
function TrampasManager.QuitarDe(player: Player)
	for id, e in table.clone(entradas) do
		if e.DuenioPlayer == player and e.AlActivar then
			quitar(id)
			reenviar(e.Datos)
		end
	end
end

-- Ocultas de jugador: vencer, o disparar sobre el primer enemigo elegible
-- (el más cercano, de la misma instancia, vivo y atacable por el dueño).
local function revisarOcultas(t: number)
	for id, e in table.clone(entradas) do
		local alActivar = e.AlActivar
		local duenio = e.DuenioPlayer
		if not alActivar or not duenio then
			continue
		end
		local d = e.Datos
		Mecanismos.VencerTrampa(d, t)
		if (e.Hasta or 0) <= t or d.Estado == "Activada" or d.Estado == "Desarmada" then
			quitar(id)
			reenviar(d)
			continue
		end
		local c = CombatManager.DeJugador(duenio)
		-- Si el dueño ya no está en la instancia de la trampa, la trampa se va.
		local instanciaDuenio = Mecanismos.InstanciaDeTrampa(MecanismosComun.InstanciaDe(duenio))
		if duenio.Parent ~= Players or instanciaDuenio ~= d.Instancia then
			quitar(id)
			reenviar(d)
			continue
		end
		if not c then
			continue
		end
		local mejor: Combatiente? = nil
		local mejorD = math.huge
		for _, v in CombatManager.EnemigosEnRadio(c, e.Posicion, e.Radio + MecanismosConfig.Distancias.Activar) do
			if CombatManager.EstaVivo(v) and CombatManager.PuedeImpactar(c, v) then
				local dist = (v.Raiz.Position - e.Posicion).Magnitude
				if dist < mejorD then
					mejor, mejorD = v, dist
				end
			end
		end
		if mejor and Mecanismos.Disparar(d) then
			local r = d.Reserva
			local desarmador = if r then Players:GetPlayerByUserId(r.Usuario) else nil
			if desarmador then
				DesafiosGanzua.Cancelar(desarmador, "La trampa saltó.")
			end
			local victima = mejor
			local ok, err = pcall(function(): nil
				alActivar(victima)
				return nil
			end)
			if not ok then
				warn(`[Trampas] {id}: {err}`)
			end
			quitar(id)
			reenviar(d)
		end
	end
end

-- ¿Hay una trampa armada que alcanzaría a alguien parado acá? La consulta
-- Resurrecciones antes de devolver a un revivido (no se aparece encima de una
-- trampa activa). nil = no.
function TrampasManager.PeligroEn(posicion: Vector3): string?
	for _, e in entradas do
		local d = e.Datos
		if
			(d.Estado == "Armada" or d.Estado == "Desarmandose")
			and (posicion - e.Posicion).Magnitude <= e.Radio + MecanismosConfig.Distancias.Activar + 2
		then
			return "TrampaArmada"
		end
	end
	return nil
end

function TrampasManager.Estado(id: string): Mecanismos.EstadoTrampa?
	local e = entradas[id]
	return if e then e.Datos.Estado else nil
end

function TrampasManager.Init()
	-- Peligro autoritativo para el lugar de regreso de las resurrecciones.
	Resurrecciones.RegistrarPeligro(function(posicion: Vector3): string?
		return TrampasManager.PeligroEn(posicion)
	end)
	assert(not iniciado, "TrampasManager.Init() se llamó dos veces")
	iniciado = true

	Players.PlayerRemoving:Connect(function(player: Player)
		TrampasManager.QuitarDe(player)
	end)

	MecanismosComun.InstanciaCerrada:Connect(function(clave: string)
		for id, e in entradas do
			if e.Datos.Instancia == clave then
				entradas[id] = nil
			end
		end
	end)

	-- Pisar una trampa de mazmorra. Cinco veces por segundo alcanza: la trampa
	-- mide 4 studs de radio y nadie la cruza en menos de 0,2 s.
	local acumulado = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acumulado += dt
		if acumulado < 0.2 then
			return
		end
		acumulado = 0
		local t = ahora()
		revisarOcultas(t)
		for _, e in table.clone(entradas) do
			local d = e.Datos
			if d.Origen ~= "Mazmorra" then
				continue
			end
			Mecanismos.VencerTrampa(d, t)
			if d.Estado ~= "Armada" and d.Estado ~= "Desarmandose" then
				continue
			end
			for _, player in MecanismosComun.Miembros(d.Instancia) do
				local c = CombatManager.DeJugador(player)
				if c and CombatManager.EstaVivo(c) then
					local dist = (c.Raiz.Position - e.Posicion).Magnitude
					local r = d.Reserva
					if dist <= e.Radio + MecanismosConfig.Distancias.Activar and Mecanismos.Disparar(d) then
						-- Si alguien la estaba desarmando, su minijuego ya no sirve.
						local desarmador = if r then Players:GetPlayerByUserId(r.Usuario) else nil
						if desarmador then
							DesafiosGanzua.Cancelar(desarmador, "La trampa saltó.")
						end
						activar(e, c)
						break
					end
				end
			end
		end
	end)
end

return TrampasManager
