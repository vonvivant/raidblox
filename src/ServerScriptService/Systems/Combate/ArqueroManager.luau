--!strict
-- ArqueroManager: arma, munición y tensión del Arquero, y la mecánica
-- "Disparo" que comparten sus habilidades balísticas.
--
-- Flujo de un disparo (docs/arquero.md §5):
--   1. (Si la habilidad pide tensión) el cliente manda `AccionClase("Tensar",
--      indice)`; el servidor anota la hora suya (Tension.Tensar).
--   2. El cliente usa la habilidad (`UsarHabilidad`, con el punto de la mira).
--      CombatManager valida clase, barras, arma, recarga, maná y silencio, y
--      llama a `Puede` (acá): arma del perfil, munición, presupuesto,
--      dirección y tensión, sin tocar nada.
--   3. CombatManager cobra maná y recarga y llama a `Hacer` (acá): suelta la
--      cuerda (una sola vez), cobra la munición, lanza el proyectil. Si algo
--      falla después de cobrar, devuelve maná, recarga y munición una vez.
--   4. El proyectil vuela en ProyectilesManager; el impacto lo resuelve
--      CombatManager.ImpactoBalistico.
--
-- Nada de esto confía en el cliente: ni el tiempo de tensión, ni el origen,
-- ni el arma (se lee del equipamiento guardado), ni la munición.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ArqueroConfig = require(ReplicatedStorage.Configs.ArqueroConfig)
local HabilidadTipos = require(ReplicatedStorage.Configs.HabilidadTipos)
local Balistica = require(ReplicatedStorage.Modules.Balistica)
local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local Geometria = require(ReplicatedStorage.Modules.Geometria)
local ItemCatalog = require(ReplicatedStorage.Configs.ItemCatalog)
local Municion = require(ReplicatedStorage.Modules.Municion)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local Tension = require(ReplicatedStorage.Modules.Tension)
local AccionesClase = require(script.Parent.AccionesClase)
local CombatManager = require(script.Parent.CombatManager)
local ProyectilesManager = require(script.Parent.ProyectilesManager)
local Desplazamiento = require(script.Parent.Desplazamiento)
local DataManager = require(script.Parent.Parent.DataManager)

type Combatiente = CombatManager.Combatiente
type Habilidad = ClassConfig.Habilidad

local ArqueroManager = {}

local CLASE = "Arquero"
local BALANCE = ArqueroConfig.Balance
local SOSTEN = BALANCE.Tension.SostenMaximo
local RECUPERACION = BALANCE.Tension.Recuperacion

local tensiones: { [Player]: Tension.Tension } = {}
local posTension: { [Player]: Vector3 } = {}
local ballestaLista: { [Player]: number } = {}
local libros: { [Player]: Municion.Libro } = {}
-- Instinto de Cazador: hasta cuándo (hora del servidor) dura el bono.
local instinto: { [Player]: number } = {}
local contadorDisparos = 0
local retroceder: (objetivo: Combatiente, direccion: Vector3, distancia: number) -> ()
local iniciado = false

local function avisar(player: Player?, texto: string)
	if player then
		NetworkBridge.Server.FireClient("Notificacion", player, texto, "Error")
	end
end

local function tensionDe(player: Player): Tension.Tension
	local t = tensiones[player]
	if not t then
		t = Tension.Nueva()
		tensiones[player] = t
	end
	return t
end

local function libroDe(player: Player): Municion.Libro
	local l = libros[player]
	if not l then
		l = Municion.Libro()
		libros[player] = l
	end
	return l
end

-- Arma principal del perfil y su perfil de disparo (o nil y el motivo).
local function armaDe(player: Player): (string?, ArqueroConfig.PerfilArma?, string?)
	local datos = DataManager.GetData(player)
	local arma = datos and datos.Equipamiento.ArmaPrincipal
	local def = if arma then ItemCatalog[arma.ItemId] else nil
	local tipo = if def then def.TipoArma else nil
	local perfil = if tipo then BALANCE.Perfiles[tipo] else nil
	if not arma or not perfil then
		return nil, nil, "Necesitás un arco o una ballesta en la mano principal."
	end
	return arma.Uid, perfil, nil
end

local function habilidadPorIndice(player: Player, indice: number): Habilidad?
	local datos = DataManager.GetData(player)
	local def = datos and ClassConfig.Clases[datos.Clase]
	return if def then def.Habilidades[indice] else nil
end

-- Origen lógico del disparo (el mismo que usa ProyectilesManager).
local function origenDe(c: Combatiente): Vector3
	return c.Raiz.Position + Vector3.new(0, 1.2, 0)
end

------------------------------------------------------------------------
-- Tensión
------------------------------------------------------------------------

local function cancelar(player: Player, motivo: string)
	local t = tensiones[player]
	if t and Tension.Cancelar(t, CombatManager.Ahora(), motivo, RECUPERACION) then
		posTension[player] = nil
		NetworkBridge.Server.FireClient("Notificacion", player, `Tensión cancelada ({motivo}).`, "Info")
	end
end

-- AccionClase("Tensar", indice): empezar a tensar para esa habilidad.
local function tensar(player: Player, dato: unknown)
	local indice = NetworkBridge.Guard.Integer(dato, 1, 64)
	if not indice then
		return
	end
	local c = CombatManager.DeJugador(player)
	local hab = habilidadPorIndice(player, indice)
	local bal = hab and hab.Balistica
	local requisito = bal and bal.Tension
	if not c or not hab or not bal or not requisito or hab.Deshabilitada then
		return
	end
	if not CombatManager.PuedeActuar(c) or CombatManager.Silenciado(c) then
		return
	end
	local uid, perfil, motivo = armaDe(player)
	if not uid or not perfil then
		avisar(player, motivo or "Sin arma.")
		return
	end
	if not perfil.Tension then
		return -- la ballesta no se tensa
	end
	local ok = Tension.Tensar(tensionDe(player), CombatManager.Ahora(), hab.Id, uid, requisito.Requerida, SOSTEN)
	if ok then
		posTension[player] = c.Raiz.Position
	end
end

-- Cada frame, solo para quien está tensando: muerte, aturdimiento, silencio,
-- arma cambiada o movimiento (si la habilidad no deja moverse) cancelan.
local function vigilar()
	local t = CombatManager.Ahora()
	for player, tension in tensiones do
		local estado = Tension.Actualizar(tension, t, SOSTEN)
		if estado ~= "Drawing" and estado ~= "Charged" then
			continue
		end
		local c = CombatManager.DeJugador(player)
		if not c or not CombatManager.EstaVivo(c) then
			cancelar(player, "Muerte")
			continue
		end
		if not CombatManager.PuedeActuar(c) then
			cancelar(player, "Aturdido")
			continue
		end
		if CombatManager.Silenciado(c) then
			cancelar(player, "Silencio")
			continue
		end
		local uid = armaDe(player)
		if uid ~= tension.Arma then
			cancelar(player, "Arma")
			continue
		end
		local inicio = posTension[player]
		local idHab = tension.Habilidad
		local hab: Habilidad? = nil
		local datos = DataManager.GetData(player)
		local def = datos and ClassConfig.Clases[datos.Clase]
		if def then
			for _, h in def.Habilidades do
				if h.Id == idHab then
					hab = h
				end
			end
		end
		local bal = hab and hab.Balistica
		if not bal then
			cancelar(player, "Clase")
			continue
		end
		if
			not bal.MovilEnTension
			and inicio
			and (c.Raiz.Position - inicio).Magnitude > ClassConfig.MovimientoMaxCasteo
		then
			cancelar(player, "Movimiento")
		end
	end
end

------------------------------------------------------------------------
-- Disparo
------------------------------------------------------------------------

-- Lo que todas las habilidades balísticas revisan antes de cobrar. No muta
-- nada: si algo falla, no se cobra maná, recarga ni munición.
local function puedeDisparar(c: Combatiente, hab: Habilidad, _objetivo: Combatiente?, apunte: Vector3?): string?
	local player = c.Player
	local bal = hab.Balistica
	if not player or not bal then
		return "Solo los jugadores disparan así."
	end
	local uid, perfil, motivo = armaDe(player)
	if not uid or not perfil then
		return motivo
	end
	if not apunte or not Balistica.Finito(apunte) then
		return "Apuntá a algún lado."
	end
	local recta = apunte - origenDe(c)
	local dir = Balistica.DireccionValida(recta, c.Raiz.CFrame.LookVector, BALANCE.Proyectiles.DesvioMaximo)
	if not dir then
		return "No podés disparar hacia ahí."
	end
	local costo = Municion.Costo(bal.Municion)
	if not DataManager.HasItem(player, perfil.Municion, costo) then
		local nombre = ItemCatalog[perfil.Municion] and ItemCatalog[perfil.Municion].Nombre or perfil.Municion
		return `Te faltan municiones ({nombre}).`
	end
	if not ProyectilesManager.HayLugar(c, bal.Proyectiles or 1) then
		return "Demasiadas flechas en el aire."
	end
	local ahora = CombatManager.Ahora()
	if not perfil.Tension then
		if ahora < (ballestaLista[player] or 0) then
			return "La ballesta se está recargando."
		end
		return nil
	end
	local requisito = bal.Tension
	if requisito then
		local t = tensionDe(player)
		local estado = Tension.Actualizar(t, ahora, SOSTEN)
		if estado ~= "Drawing" and estado ~= "Charged" then
			return "Primero tensá el arco."
		end
		if t.Habilidad ~= hab.Id or t.Arma ~= uid then
			return "Tensaste para otra cosa."
		end
		if ahora - t.Inicio + 1e-6 < requisito.Minima then
			-- Soltar antes de tiempo pierde la tensión (y no cobra).
			cancelar(player, "Corta")
			return "Soltaste antes de tiempo."
		end
	end
	return nil
end

-- Devuelve todo lo cobrado por un disparo que no llegó a salir.
local function devolver(c: Combatiente, hab: Habilidad, player: Player, idDisparo: string?)
	CombatManager.Reembolsar(c, hab)
	if idDisparo then
		local item, cantidad = Municion.Reembolsar(libroDe(player), idDisparo)
		if item and cantidad > 0 then
			local ok, codigo = DataManager.AddItem(player, item, cantidad)
			if not ok then
				warn(`[Arquero] No se pudo devolver {cantidad} {item} a {player.Name}: {codigo}`)
				avisar(player, "No había lugar para devolverte la munición.")
			end
		end
	end
end

-- Retroceso (006): mueve al enemigo `distancia` studs en la dirección
-- horizontal de la flecha, a un lugar seguro (sin cruzar paredes, con suelo,
-- con lugar para el cuerpo). Si el destino completo no sirve, prueba más
-- corto; si nada sirve, no lo mueve. Jefes, anclados, invulnerables e
-- inmunes a control no se mueven. Es un desplazamiento validado, no el
-- `Empujar.Fuerza` físico.
retroceder = function(objetivo: Combatiente, direccion: Vector3, distancia: number)
	if not CombatManager.Desplazable(objetivo) then
		CombatManager.Anunciar(objetivo, "Inmune")
		return
	end
	local desde = objetivo.Raiz.Position
	local frente = objetivo.Raiz.CFrame.LookVector
	local r = BALANCE.Retroceso
	for _, punto in Geometria.DestinosRetroceso(desde, direccion, distancia, r.Paso, r.Minimo) do
		local destino = Desplazamiento.LugarSeguro(objetivo, desde, punto, punto + frente)
		if destino then
			Desplazamiento.Mover(objetivo, destino)
			return
		end
	end
end

-- Cobra la munición y lanza. Anota en `estado` el id del disparo apenas lo
-- cobra y si ya devolvió: así, si algo falla a mitad de camino, quien llama
-- sabe qué devolver sin devolver dos veces. Si nada sale, devuelve todo.
type EstadoDisparo = { Id: string?, Devuelto: boolean }
local function cobrarYLanzar(
	c: Combatiente,
	hab: Habilidad,
	player: Player,
	perfil: ArqueroConfig.PerfilArma,
	bal: HabilidadTipos.Balistica,
	carga: number,
	apunte: Vector3,
	ahora: number,
	listaBallesta: number?,
	estado: EstadoDisparo
)
	-- 2. Cobrar la munición (quita sincrónica: nadie gasta la misma flecha).
	local costo = Municion.Costo(bal.Municion)
	if not DataManager.RemoveItem(player, perfil.Municion, costo) then
		avisar(player, "Te quedaste sin munición.")
		estado.Devuelto = true
		CombatManager.Reembolsar(c, hab)
		return
	end
	contadorDisparos += 1
	local idDisparo = `{player.UserId}:{contadorDisparos}`
	Municion.Anotar(libroDe(player), idDisparo, perfil.Municion, costo, ahora)
	estado.Id = idDisparo

	-- 3. Lanzar.
	local params = Balistica.Parametros(perfil, bal, carga)
	local origen = origenDe(c)
	local base = Balistica.DireccionHacia(origen, apunte, params.Velocidad, params.Gravedad)
	local dir = if base
		then Balistica.DireccionValida(base, c.Raiz.CFrame.LookVector, BALANCE.Proyectiles.DesvioMaximo)
		else nil
	if not dir then
		avisar(player, "No podés disparar hacia ahí.")
		estado.Devuelto = true
		devolver(c, hab, player, idDisparo)
		return
	end
	-- Alcance: el de la habilidad (con talentos) es el efectivo; la flecha
	-- sigue hasta el doble perdiendo daño, como dice el perfil del arma.
	local efectivo = CombatManager.AlcanceDe(c, hab)
	local maximo = efectivo * (params.Maximo / math.max(params.Efectivo, 1))
	-- Todas las flechas del disparo (una, o tres en abanico) salen juntas o
	-- no sale ninguna: LanzarGrupo valida el grupo entero y el presupuesto
	-- antes de crear la primera. Cada flecha tiene su propio registro de
	-- golpeados: en el abanico, dos flechas pueden pegarle al mismo enemigo.
	local empuje = bal.Empuje
	local opciones: { ProyectilesManager.Opciones } = {}
	for _, d in Balistica.Abanico(dir, bal.Proyectiles or 1, bal.Abanico or 0) do
		table.insert(opciones, {
			Fuente = c,
			Habilidad = hab,
			Direccion = d,
			Velocidad = params.Velocidad,
			Gravedad = params.Gravedad,
			Efectivo = efectivo,
			Maximo = maximo,
			CaidaMinima = params.CaidaMinima,
			Penetracion = bal.Penetracion,
			Estilo = if perfil.Tension then "Flecha" else "Virote",
			AlImpactar = if empuje
				then function(p: ProyectilesManager.Proyectil, objetivo: Combatiente)
					retroceder(objetivo, p.Vel, empuje)
				end
				else nil,
		})
	end
	local ids = ProyectilesManager.LanzarGrupo(opciones)
	if not ids then
		avisar(player, "No se pudo disparar.")
		estado.Devuelto = true
		devolver(c, hab, player, idDisparo)
	elseif listaBallesta then
		ballestaLista[player] = listaBallesta
	end
end

local function disparar(c: Combatiente, hab: Habilidad, _objetivo: Combatiente?, apunte: Vector3?)
	local player = c.Player
	local bal = hab.Balistica
	if not player or not bal or not apunte then
		return
	end
	local ahora = CombatManager.Ahora()
	local uid, perfil = armaDe(player)
	if not uid or not perfil then
		CombatManager.Reembolsar(c, hab)
		return
	end
	-- 1. Soltar (una sola vez por tensión) o recargar la ballesta.
	local carga = 1
	local tension = tensionDe(player)
	if perfil.Tension then
		local requisito = bal.Tension
		if requisito then
			local ok, c01, motivo = Tension.Soltar(tension, ahora, hab.Id, uid, requisito.Minima, SOSTEN, RECUPERACION)
			if not ok then
				avisar(player, motivo or "No se pudo soltar.")
				CombatManager.Reembolsar(c, hab)
				return
			end
			carga = c01
			posTension[player] = nil
		else
			-- Un disparo sin tensión usa la cuerda: corta cualquier tensión.
			cancelar(player, "Disparo")
		end
	end
	local listaBallesta: number? = nil
	if not perfil.Tension then
		local ok, lista = Tension.SoltarBallesta(ballestaLista[player] or 0, ahora, perfil.Recarga)
		if not ok then
			CombatManager.Reembolsar(c, hab)
			return
		end
		listaBallesta = lista -- se confirma solo si sale al menos una flecha
	end

	-- Desde acá la cuerda ya se soltó: cualquier error devuelve lo cobrado y
	-- saca al arco de Releasing (si no, quedaría trabado hasta reaparecer).
	local estado: EstadoDisparo = { Id = nil, Devuelto = false }
	local ok, err = pcall(function(): nil
		cobrarYLanzar(c, hab, player, perfil, bal, carga, apunte, ahora, listaBallesta, estado)
		return nil
	end)
	Tension.Confirmar(tension, ahora, RECUPERACION)
	if not ok then
		warn(`[Arquero] Error disparando {hab.Id}: {err}`)
		if not estado.Devuelto then
			estado.Devuelto = true
			devolver(c, hab, player, estado.Id)
		end
	end
end

------------------------------------------------------------------------
-- Voltereta Evasiva (002) e Instinto de Cazador (008)
------------------------------------------------------------------------

-- Exactamente `Distancia` studs hacia atrás, mirando hacia el mismo lado. Si
-- ese punto no es seguro, no hay voltereta (ni cobro: lo dice `Puede`).
local function destinoVoltereta(c: Combatiente): CFrame?
	local desde = c.Raiz.Position
	local frente = c.Raiz.CFrame.LookVector
	local punto = Geometria.DestinoVoltereta(desde, frente, BALANCE.Voltereta.Distancia)
	if not punto then
		return nil
	end
	return Desplazamiento.LugarSeguro(c, desde, punto, punto + frente)
end

local function puedeVoltereta(c: Combatiente): string?
	if not c.Player then
		return "Solo los jugadores."
	end
	if CombatManager.Inmovil(c) then
		return "Estás inmovilizado."
	end
	if not destinoVoltereta(c) then
		return "No hay espacio seguro detrás."
	end
	return nil
end

local function voltereta(c: Combatiente)
	local destino = destinoVoltereta(c)
	if destino then
		Desplazamiento.Mover(c, destino)
	end
end

-- Instinto: el servidor guarda hasta cuándo; el modificador de alcance lo
-- lee y solo estira los ataques básicos. El atributo es para el cliente
-- (cámara e indicador): el servidor no lo lee nunca.
local function instintoCazador(c: Combatiente)
	local player = c.Player
	if not player then
		return
	end
	local hasta = CombatManager.Ahora() + BALANCE.Instinto.Duracion
	instinto[player] = hasta
	player:SetAttribute("InstintoCazadorHasta", hasta)
	CombatManager.Anunciar(c, "Instinto de Cazador")
end

local function factorInstinto(c: Combatiente, hab: Habilidad): number
	local player = c.Player
	if not player then
		return 1
	end
	return Balistica.FactorAlcanceBasico(
		hab.AtaqueBasico == true,
		instinto[player],
		CombatManager.Ahora(),
		BALANCE.Instinto.Factor
	)
end

------------------------------------------------------------------------
-- Kit inicial
------------------------------------------------------------------------

-- Una sola vez por personaje (recibo persistido): reconectar o volver a
-- elegir la clase no repite la entrega. Si el inventario no tiene lugar, no
-- se marca el recibo y se reintenta la próxima vez.
local function darKit(player: Player)
	local datos = DataManager.GetData(player)
	if not datos or datos.Clase ~= CLASE then
		return
	end
	local kit = BALANCE.KitInicial
	if DataManager.ReciboYaProcesado(player, kit.Recibo) then
		return
	end
	local okArma = DataManager.AddItem(player, kit.Arma, 1)
	if not okArma then
		avisar(player, "No tenés lugar en el inventario para tu arco inicial.")
		return
	end
	local okFlechas = DataManager.AddItem(player, kit.Municion.ItemId, kit.Municion.Cantidad)
	if not okFlechas then
		DataManager.RemoveItem(player, kit.Arma, 1)
		avisar(player, "No tenés lugar en el inventario para tus flechas iniciales.")
		return
	end
	DataManager.MarcarRecibo(player, kit.Recibo)
	-- Si no tiene arma en la mano, se le equipa el arco recién dado.
	if not datos.Equipamiento.ArmaPrincipal then
		for _, item in datos.Inventario.Slots do
			if item.ItemId == kit.Arma then
				DataManager.EquiparItem(player, item.Uid)
				break
			end
		end
	end
	NetworkBridge.Server.FireClient(
		"Notificacion",
		player,
		`Recibiste un {ItemCatalog[kit.Arma].Nombre} y {kit.Municion.Cantidad} flechas.`,
		"Exito"
	)
end

function ArqueroManager.Init()
	assert(not iniciado, "ArqueroManager.Init() se llamó dos veces")
	iniciado = true

	ProyectilesManager.Configurar(BALANCE.Proyectiles)
	CombatManager.RegistrarEspecial("Disparo", { Puede = puedeDisparar, Hacer = disparar })
	CombatManager.RegistrarEspecial("Voltereta", {
		Puede = function(c: Combatiente): string?
			return puedeVoltereta(c)
		end,
		Hacer = function(c: Combatiente)
			voltereta(c)
		end,
	})
	CombatManager.RegistrarEspecial("InstintoCazador", {
		Hacer = function(c: Combatiente)
			instintoCazador(c)
		end,
	})
	CombatManager.RegistrarModificadorAlcance(factorInstinto)
	AccionesClase.Registrar(CLASE, "Tensar", tensar, 0.1)
	AccionesClase.Registrar(CLASE, "Cancelar", function(player: Player)
		cancelar(player, "Voluntad")
	end, 0.1)

	CombatManager.JugadorListo:Connect(function(player: Player)
		cancelar(player, "Reaparición")
		darKit(player)
	end)
	CombatManager.Murio:Connect(function(muerto: Combatiente)
		local player = muerto.Player
		if player then
			cancelar(player, "Muerte")
			instinto[player] = nil
			player:SetAttribute("InstintoCazadorHasta", nil)
		end
	end)
	DataManager.DatosCambiados:Connect(function(player: Player, seccion: string)
		if seccion == "Clase" then
			cancelar(player, "Clase")
			darKit(player)
		elseif seccion == "Equipamiento" then
			local t = tensiones[player]
			if t and (t.Estado == "Drawing" or t.Estado == "Charged") and armaDe(player) ~= t.Arma then
				cancelar(player, "Arma")
			end
		end
	end)
	RunService.Heartbeat:Connect(vigilar)
	Players.PlayerRemoving:Connect(function(player: Player)
		tensiones[player] = nil
		posTension[player] = nil
		ballestaLista[player] = nil
		libros[player] = nil
		instinto[player] = nil
	end)
end

return ArqueroManager
