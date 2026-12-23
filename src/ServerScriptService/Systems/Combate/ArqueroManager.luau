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

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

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
local TrampasManager = require(script.Parent.Parent.Mecanismos.TrampasManager)
local ZonasCombate = require(script.Parent.ZonasCombate)
local CerradurasManager = require(script.Parent.Parent.Mecanismos.CerradurasManager)
local GrupoManager = require(script.Parent.Parent.GrupoManager)
local EfectosCombate = require(ReplicatedStorage.Modules.EfectosCombate)
local DataManager = require(script.Parent.Parent.DataManager)
local Buzon = require(script.Parent.Parent.Buzon)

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
-- Ráfaga en curso por jugador (Disparo Multitudinario). `Cancelada` la corta
-- antes de la próxima flecha.
type Rafaga = { Cancelada: boolean, Arma: string, Id: string }
local rafagas: { [Player]: Rafaga } = {}
-- Marcas de la Baliza: una por jefe (la última reemplaza a la anterior).
type Marca = { Duenio: Player, Hasta: number, Bono: number }
local marcas: { [Combatiente]: Marca } = {}
-- El Ojo del Caza-Dioses: hasta cuándo (hora del servidor).
local ojo: { [Player]: number } = {}
-- Dominio de la Distancia: hasta cuándo y con qué radio, por jugador.
type Dominio = { Hasta: number, Radio: number, Proximo: number }
local dominios: { [Player]: Dominio } = {}
-- Legado del Bosque Eterno: la protección armada (un solo uso), por
-- jugador y atada al combatiente que la activó: si el personaje se reemplaza
-- sin morir (reaparición forzada), la del viejo no vale para el nuevo.
type Legado = { C: Combatiente, Hasta: number, Usada: boolean }
local legados: { [Player]: Legado } = {}

local function quitarLegado(player: Player)
	legados[player] = nil
	player:SetAttribute("LegadoBosqueHasta", nil)
end
-- Muros de Estacas vivos por jugador.
local muros: { [Player]: { BasePart } } = {}
-- Concentración Zen (021): hasta cuándo el Arquero está quieto por voluntad.
-- Voltereta y Salto de Péndulo lo rechazan (si no, se salía del Zen
-- conservando la inmunidad al empuje y las recargas a la mitad).
local zenHasta: { [Player]: number } = {}

local function enZen(c: Combatiente): boolean
	local player = c.Player
	return player ~= nil and CombatManager.Ahora() < (zenHasta[player] or 0)
end
local contadorDisparos = 0
local retroceder: (objetivo: Combatiente, direccion: Vector3, distancia: number) -> ()
local cerrarRafaga: (player: Player, libro: Municion.Libro, id: string) -> ()
local encadenar: (c: Combatiente, hab: Habilidad, primero: Combatiente, total: number, radio: number) -> ()
local marcar: (c: Combatiente, objetivo: Combatiente, m: { Duracion: number, Bono: number }) -> ()
local ejecutar: (c: Combatiente, objetivo: Combatiente, rango: string, umbral: number) -> ()
local adquirir: (c: Combatiente, hab: Habilidad, apunte: Vector3) -> Combatiente?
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

local function cancelarRafaga(player: Player)
	local r = rafagas[player]
	if r then
		r.Cancelada = true
	end
end

local function cancelar(player: Player, motivo: string)
	if motivo ~= "Disparo" then
		cancelarRafaga(player)
	end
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
local repeler: (t: number) -> ()

local function vigilar()
	local t = CombatManager.Ahora()
	repeler(t)
	-- Marcas vencidas o de jefes que ya no están (muertos o quitados al
	-- cerrarse una instancia): fuera, aunque nadie les vuelva a pegar.
	for objetivo, m in marcas do
		if t >= m.Hasta or not CombatManager.EstaVivo(objetivo) then
			marcas[objetivo] = nil
		end
	end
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
	if bal.SoloJefes and not (_objetivo and CombatManager.EsJefe(_objetivo)) then
		return "Solo se puede marcar a un jefe."
	end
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

-- Devuelve munición ya marcada como reembolsada en el libro (una sola vez:
-- el libro no la vuelve a entregar). Al inventario; si no hay lugar o el
-- perfil ya se cerró (desconexión), al buzón. El libro garantiza que esto
-- corre una sola vez por devolución; el id del buzón es único en todos los
-- servidores (GUID), y el buzón reintenta con ese mismo id, así que no se
-- duplica. (El contador de disparos es por servidor: usarlo como id chocaba
-- entre servidores y el buzón descartaba la segunda devolución.)
local function devolverMunicion(player: Player, item: string, cantidad: number, idDisparo: string)
	local ok, codigo = DataManager.AddItem(player, item, cantidad)
	if ok then
		return
	end
	warn(`[Arquero] Devolución de {cantidad} {item} a {player.Name} al buzón ({codigo})`)
	Buzon.EnviarItem(
		player.UserId,
		{ ItemId = item, Cantidad = cantidad, Rareza = "Comun" },
		"Devolución de munición",
		`arquero:municion:{idDisparo}:{HttpService:GenerateGUID(false)}`
	)
	avisar(player, `No había lugar: {cantidad} {item} van a tu buzón.`)
end

-- Devuelve todo lo cobrado por un disparo que no llegó a salir.
local function devolver(c: Combatiente, hab: Habilidad, player: Player, idDisparo: string?)
	CombatManager.Reembolsar(c, hab)
	if idDisparo then
		local item, cantidad = Municion.Reembolsar(libroDe(player), idDisparo)
		if item and cantidad > 0 then
			devolverMunicion(player, item, cantidad, idDisparo)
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

-- Explosión de la Flecha de Fuego (009): los efectos de la habilidad van a
-- cada enemigo del radio que el servidor deja impactar (bando, PvP,
-- visibilidad, instancia: CombatManager.PuedeImpactar) y que tiene línea de
-- visión desde el centro (una pared en el medio lo protege). El daño lo
-- calcula el motor con su elemento y resistencias. Sin flecha que toque
-- algo, no hay explosión: el visual sale de acá, después de aplicar.
local paramsVision = RaycastParams.new()
paramsVision.FilterType = Enum.RaycastFilterType.Exclude
paramsVision.RespectCanCollide = true

local function explotar(
	c: Combatiente,
	hab: Habilidad,
	centro: Vector3,
	radio: number,
	potencia: { Critico: boolean, IgnorarArmadura: boolean }?
)
	if not Balistica.Finito(centro) then
		return
	end
	for _, e in CombatManager.EnemigosEnRadio(c, centro, radio) do
		if not CombatManager.PuedeImpactar(c, e) then
			continue
		end
		paramsVision.FilterDescendantsInstances = { c.Modelo, e.Modelo }
		local hacia = e.Raiz.Position - centro
		if hacia.Magnitude > 0.1 and Workspace:Raycast(centro, hacia, paramsVision) then
			continue
		end
		-- La potencia del Ojo (029), si la flecha salió con ella.
		CombatManager.ImpactoBalistico(c, hab, e, 1, potencia)
	end
	CombatManager.EmitirVisual(centro, "Explosion", c.Modelo, hab.Id, { Centro = centro, Radio = radio })
end

-- Flecha Eléctrica (019): desde el primer impactado (que ya recibió la flecha)
-- la electricidad salta al enemigo más cercano no alcanzado, a no más de
-- `radio`, con línea de visión desde el anterior, atacable, visible y de la
-- misma instancia; hasta `total` enemigos distintos (Balistica.Cadena, puro).
-- Cada salto aplica los efectos de la habilidad por el motor (daño eléctrico
-- con ResistenciaElectrico, aturdimiento con sus reglas). Nunca sale de la
-- instancia ni busca objetivos globales: solo vecinos de EnemigosEnRadio.
encadenar = function(c: Combatiente, hab: Habilidad, primero: Combatiente, total: number, radio: number)
	local function vecinos(id: any): { Balistica.Candidato }
		local desde = id :: Combatiente
		local lista: { Balistica.Candidato } = {}
		for _, e in CombatManager.EnemigosEnRadio(c, desde.Raiz.Position, radio) do
			table.insert(lista, { Id = e, Pos = e.Raiz.Position })
		end
		return lista
	end
	local function valido(desdeId: any, id: any): boolean
		local desde, e = desdeId :: Combatiente, id :: Combatiente
		if not CombatManager.PuedeImpactar(c, e) then
			return false
		end
		paramsVision.FilterDescendantsInstances = { c.Modelo, desde.Modelo, e.Modelo }
		local a = desde.Raiz.Position
		return Workspace:Raycast(a, e.Raiz.Position - a, paramsVision) == nil
	end
	local orden = Balistica.Cadena(primero, total, radio, function(id: any): Vector3
		return (id :: Combatiente).Raiz.Position
	end, vecinos, valido)
	local anterior = primero
	for i = 2, #orden do
		local e = orden[i] :: Combatiente
		CombatManager.ImpactoBalistico(c, hab, e, 1)
		CombatManager.EmitirVisual(e.Raiz.Position, "Cadena", c.Modelo, hab.Id, {
			Desde = anterior.Raiz.Position,
			Hasta = e.Raiz.Position,
		})
		anterior = e
	end
end

-- Baliza de Marcaje (023): solo si la flecha pegó de verdad en un jefe. Una
-- marca por jefe; una baliza nueva la reemplaza (no se suman: el bono nunca
-- pasa de +15 %). El bono lo aplica el modificador de golpe del motor.
marcar = function(c: Combatiente, objetivo: Combatiente, m: { Duracion: number, Bono: number })
	local player = c.Player
	if not player or not CombatManager.EsJefe(objetivo) then
		return
	end
	marcas[objetivo] = { Duenio = player, Hasta = CombatManager.Ahora() + m.Duracion, Bono = m.Bono }
	CombatManager.Anunciar(objetivo, "Marcado")
end

-- Modificador de golpe de la Baliza: corre antes de calcular cada golpe.
-- Revalida todo en cada golpe: marca vigente, jefe vivo, el que marcó sigue
-- conectado, el atacante es él o de su grupo (ahora) y está en la misma
-- instancia que el jefe. Si la marca dejó de valer, se borra.
local function modificadorMarca(fuente: Combatiente, objetivo: Combatiente, _hab: Habilidad?): (number, boolean)
	local m = marcas[objetivo]
	if not m then
		return 1, false
	end
	local t = CombatManager.Ahora()
	if t >= m.Hasta or not CombatManager.EstaVivo(objetivo) or m.Duenio.Parent ~= Players then
		marcas[objetivo] = nil
		return 1, false
	end
	local atacante = fuente.Player
	local esDelGrupo = atacante ~= nil and (atacante == m.Duenio or GrupoManager.MismoGrupo(atacante, m.Duenio))
	local mult =
		EfectosCombate.MultiplicadorMarca(true, esDelGrupo, CombatManager.MismaInstancia(fuente, objetivo), m.Bono)
	return mult, false
end

-- Flecha del Juicio Celestial (026): después del daño normal del impacto, si
-- el objetivo sigue vivo, es un ÉLITE (nunca jefe, Raid Boss ni jugador) y le
-- queda el umbral de vida o menos, se lo ejecuta con daño directo por la
-- tubería del motor: escudos, invulnerabilidad de fases y prevención de
-- muerte siguen valiendo, y la muerte, las recompensas y el botín los
-- resuelve el motor una sola vez (nada de destruir el modelo). Todo se
-- revisa al impactar.
ejecutar = function(c: Combatiente, objetivo: Combatiente, rango: string, umbral: number)
	if not CombatManager.EstaVivo(objetivo) or not CombatManager.PuedeImpactar(c, objetivo) then
		return
	end
	local h = objetivo.Humanoid
	local esJugador = objetivo.Player ~= nil
	local jerarquia = CombatManager.Jerarquia(objetivo)
	if jerarquia ~= rango or not EfectosCombate.PuedeEjecutar(jerarquia, esJugador, h.Health, h.MaxHealth, umbral) then
		return
	end
	CombatManager.Anunciar(objetivo, "¡Juicio!")
	CombatManager.DanioDirecto(c, objetivo, math.ceil(h.Health) + 1, "Magico", false)
end

-- Objetivo del guiado del Ojo cuando no se eligió ninguno: el enemigo
-- atacable más cercano al punto de la mira, a no más de `Adquirir` studs,
-- al alcance de la habilidad y con línea de visión desde el arco: la mira
-- detrás de una columna no fija a quien el Arquero no ve.
adquirir = function(c: Combatiente, hab: Habilidad, apunte: Vector3): Combatiente?
	local mejor: Combatiente? = nil
	local mejorD = math.huge
	local origen = origenDe(c)
	local alcance = CombatManager.AlcanceDe(c, hab)
	for _, e in CombatManager.EnemigosEnRadio(c, apunte, BALANCE.OjoCazaDioses.Adquirir) do
		local pos = e.Raiz.Position
		if (pos - origen).Magnitude > alcance or not CombatManager.PuedeImpactar(c, e) then
			continue
		end
		paramsVision.FilterDescendantsInstances = { c.Modelo, e.Modelo }
		if not Workspace:Raycast(origen, pos - origen, paramsVision) then
			local d = (e.Raiz.Position - apunte).Magnitude
			if d < mejorD then
				mejor, mejorD = e, d
			end
		end
	end
	return mejor
end

-- Opciones de una flecha (comunes a disparos, abanicos y ráfagas).
local function opcionesFlecha(
	c: Combatiente,
	hab: Habilidad,
	perfil: ArqueroConfig.PerfilArma,
	bal: HabilidadTipos.Balistica,
	params: Balistica.Parametros,
	dir: Vector3,
	objetivo: Combatiente?,
	potencia: Balistica.Potencia?
): ProyectilesManager.Opciones
	-- Alcance: el de la habilidad (con talentos) es el efectivo; la flecha
	-- sigue hasta el doble perdiendo daño, como dice el perfil del arma.
	local efectivo = CombatManager.AlcanceDe(c, hab)
	local maximo = efectivo * (params.Maximo / math.max(params.Efectivo, 1))
	local empuje = bal.Empuje
	local explosion = bal.Explosion
	local cadena = bal.Cadena
	local guiado = bal.Guiado
	local ejecucion = bal.Ejecucion
	local O = BALANCE.OjoCazaDioses
	-- Guiado: el de la habilidad, o el del Ojo si la flecha sale potenciada.
	local guia: { Objetivo: Combatiente, Giro: number, Adquisicion: number? }? = nil
	if guiado and objetivo then
		guia = { Objetivo = objetivo, Giro = guiado.Giro, Adquisicion = guiado.Adquisicion }
	elseif potencia and objetivo and not bal.Atravesar then
		-- El Railgun (atraviesa) sigue en línea recta: el Ojo no lo curva.
		guia = { Objetivo = objetivo, Giro = O.Giro, Adquisicion = O.Adquisicion }
	end
	return {
		Fuente = c,
		Habilidad = hab,
		Direccion = dir,
		Velocidad = params.Velocidad,
		Gravedad = params.Gravedad,
		Efectivo = efectivo,
		Maximo = maximo,
		CaidaMinima = params.CaidaMinima,
		Penetracion = bal.Penetracion,
		Estilo = if perfil.Tension then "Flecha" else "Virote",
		-- La explosiva no aplica nada al tocar: solo se detiene, y explota.
		SoloDetener = explosion ~= nil,
		Atravesar = bal.Atravesar,
		-- Guiada: sigue al objetivo elegido (validado por el motor al lanzar).
		Guiado = guia,
		Potencia = potencia,
		AlImpactar = if empuje
			then function(p: ProyectilesManager.Proyectil, alcanzado: Combatiente)
				retroceder(alcanzado, p.Vel, empuje)
			end
			elseif cadena then function(_p: ProyectilesManager.Proyectil, alcanzado: Combatiente)
				encadenar(c, hab, alcanzado, cadena.Total, cadena.Radio)
			end
			elseif bal.Marca then function(_p: ProyectilesManager.Proyectil, alcanzado: Combatiente)
				marcar(c, alcanzado, bal.Marca :: { Duracion: number, Bono: number })
			end
			elseif ejecucion then function(_p: ProyectilesManager.Proyectil, alcanzado: Combatiente)
				ejecutar(c, alcanzado, ejecucion.Rango, ejecucion.Umbral)
			end
			else nil,
		AlTerminar = if explosion
			then function(p: ProyectilesManager.Proyectil, motivo: string)
				if motivo == "Pared" or motivo == "Objetivo" then
					-- Un poco hacia atrás: el centro no queda dentro de la pared.
					local atras = if p.Vel.Magnitude > 1e-3 then p.Vel.Unit * 0.5 else Vector3.zero
					explotar(c, hab, p.Pos - atras, explosion.Radio, p.Potencia)
				end
			end
			else nil,
	}
end

-- Una flecha de la ráfaga hacia la posición actual del objetivo.
local function flechaHacia(
	c: Combatiente,
	hab: Habilidad,
	perfil: ArqueroConfig.PerfilArma,
	bal: HabilidadTipos.Balistica,
	objetivo: Combatiente
): boolean
	local params = Balistica.Parametros(perfil, bal, 1)
	local base = Balistica.DireccionHacia(origenDe(c), objetivo.Raiz.Position, params.Velocidad, params.Gravedad)
	local dir = if base
		then Balistica.DireccionValida(base, c.Raiz.CFrame.LookVector, BALANCE.Proyectiles.DesvioMaximo)
		else nil
	if not dir then
		return false
	end
	local player = c.Player
	local potencia = if player then Balistica.PotenciaAlLanzar(ojo[player], CombatManager.Ahora()) else nil
	return ProyectilesManager.Lanzar(opcionesFlecha(c, hab, perfil, bal, params, dir, objetivo, potencia)) ~= nil
end

-- ¿Sigue valiendo la ráfaga para la próxima flecha? Revalida todo: tirador
-- vivo y pudiendo actuar, sin silencio, misma clase y misma arma, ráfaga no
-- cancelada, objetivo atacable, visible, en la instancia y al alcance.
local function rafagaSigue(c: Combatiente, hab: Habilidad, player: Player, r: Rafaga, objetivo: Combatiente): boolean
	if r.Cancelada or player.Parent ~= Players then
		return false
	end
	if not CombatManager.EstaVivo(c) or not CombatManager.PuedeActuar(c) or CombatManager.Silenciado(c) then
		return false
	end
	if CombatManager.Desarmado(c) then
		return false -- desarmado a mitad de ráfaga: no salen más flechas
	end
	local datos = DataManager.GetData(player)
	if not datos or datos.Clase ~= CLASE or armaDe(player) ~= r.Arma then
		return false
	end
	if CombatManager.DeJugador(player) ~= c then
		return false -- reapareció: es otro combatiente
	end
	if not CombatManager.PuedeImpactar(c, objetivo) then
		return false
	end
	return (objetivo.Raiz.Position - c.Raiz.Position).Magnitude <= CombatManager.AlcanceDe(c, hab) * 1.5
end

-- Devuelve las flechas no disparadas de una ráfaga, una sola vez.
cerrarRafaga = function(player: Player, libro: Municion.Libro, id: string)
	local item, sobran = Municion.Cerrar(libro, id)
	if item and sobran > 0 then
		devolverMunicion(player, item, sobran, id)
	end
end

-- Disparo Multitudinario (012): cinco flechas, una cada `Intervalo`, al mismo
-- objetivo. Transacción: se cobran las cinco al empezar (una sola quita); cada
-- flecha que sale se anota como usada; al terminar (completa o cortada por
-- muerte, desconexión, cambio de arma o de clase, cancelación, objetivo
-- perdido) se devuelven las no disparadas una sola vez (Municion.Cerrar). Maná
-- y recarga son de la activación: solo se devuelven si no salió ni la primera.
local function rafaga(
	c: Combatiente,
	hab: Habilidad,
	player: Player,
	perfil: ArqueroConfig.PerfilArma,
	bal: HabilidadTipos.Balistica,
	objetivo: Combatiente?,
	ahora: number,
	estado: EstadoDisparo
)
	local def = bal.Rafaga
	local uid = armaDe(player)
	if not def or not objetivo or not uid then
		estado.Devuelto = true
		CombatManager.Reembolsar(c, hab)
		return
	end
	local cantidad = Municion.Costo(def.Cantidad)
	if not DataManager.RemoveItem(player, perfil.Municion, cantidad) then
		avisar(player, "Te quedaste sin munición.")
		estado.Devuelto = true
		CombatManager.Reembolsar(c, hab)
		return
	end
	contadorDisparos += 1
	local idDisparo = `{player.UserId}:{contadorDisparos}`
	local libro = libroDe(player)
	Municion.Anotar(libro, idDisparo, perfil.Municion, cantidad, ahora)
	estado.Id = idDisparo
	if not flechaHacia(c, hab, perfil, bal, objetivo) then
		avisar(player, "No se pudo disparar.")
		estado.Devuelto = true
		devolver(c, hab, player, idDisparo)
		return
	end
	Municion.Usar(libro, idDisparo, 1)
	cancelarRafaga(player) -- una ráfaga anterior (no debería haber) se corta
	local r: Rafaga = { Cancelada = false, Arma = uid, Id = idDisparo }
	rafagas[player] = r
	task.spawn(function()
		local ok, err = pcall(function(): nil
			for _ = 2, cantidad do
				task.wait(math.max(0.05, def.Intervalo))
				if not rafagaSigue(c, hab, player, r, objetivo) then
					break
				end
				if not flechaHacia(c, hab, perfil, bal, objetivo) then
					break
				end
				Municion.Usar(libro, idDisparo, 1)
			end
			return nil
		end)
		if not ok then
			warn(`[Arquero] Ráfaga de {player.Name}: {err}`)
		end
		if rafagas[player] == r then
			rafagas[player] = nil
		end
		-- Las no disparadas vuelven, una sola vez (si se desconectó, ya las
		-- devolvió PlayerRemoving y esto no devuelve nada).
		cerrarRafaga(player, libro, idDisparo)
	end)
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
	estado: EstadoDisparo,
	objetivo: Combatiente?
)
	if bal.Rafaga then
		rafaga(c, hab, player, perfil, bal, objetivo, ahora, estado)
		if listaBallesta and estado.Id and not estado.Devuelto then
			ballestaLista[player] = listaBallesta
		end
		return
	end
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
	-- Todas las flechas del disparo (una, o tres en abanico) salen juntas o
	-- no sale ninguna: LanzarGrupo valida el grupo entero y el presupuesto
	-- antes de crear la primera. Cada flecha tiene su propio registro de
	-- golpeados: en el abanico, dos flechas pueden pegarle al mismo enemigo.
	-- Ojo del Caza-Dioses: la potencia se fija ahora, al lanzar. Sin objetivo
	-- elegido, la flecha se guía al enemigo atacable más cercano a la mira.
	local potencia = Balistica.PotenciaAlLanzar(ojo[player], ahora)
	local guiarA = objetivo
	if potencia and not guiarA and not bal.Atravesar then
		guiarA = adquirir(c, hab, apunte)
	end
	local opciones: { ProyectilesManager.Opciones } = {}
	for _, d in Balistica.Abanico(dir, bal.Proyectiles or 1, bal.Abanico or 0) do
		table.insert(opciones, opcionesFlecha(c, hab, perfil, bal, params, d, guiarA, potencia))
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

local function disparar(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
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
		cobrarYLanzar(c, hab, player, perfil, bal, carga, apunte, ahora, listaBallesta, estado, objetivo)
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
	if enZen(c) then
		return "Estás en Concentración Zen."
	end
	if not destinoVoltereta(c) then
		return "No hay espacio seguro detrás."
	end
	return nil
end

local function voltereta(c: Combatiente, hab: Habilidad)
	local destino = destinoVoltereta(c)
	if destino then
		Desplazamiento.Mover(c, destino)
	else
		-- `Puede` acaba de encontrar lugar en el mismo frame; si igual no hay,
		-- no se cobra una voltereta que no ocurrió.
		CombatManager.Reembolsar(c, hab)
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
-- Trampa de Red Raíz (010) y Salto de Péndulo (014)
------------------------------------------------------------------------

local TIPO_TRAMPA = "RedRaiz"
local paramsSuelo = RaycastParams.new()
paramsSuelo.FilterType = Enum.RaycastFilterType.Exclude
paramsSuelo.RespectCanCollide = true

-- El lugar de la trampa: el suelo bajo los pies del Arquero. Lo decide el
-- servidor; el cliente no manda coordenadas, así que no se puede «poner» una
-- trampa lejos, dentro de una pared o en otra sala.
local function lugarTrampa(c: Combatiente): Vector3?
	paramsSuelo.FilterDescendantsInstances = { c.Modelo }
	local r = Workspace:Raycast(c.Raiz.Position, Vector3.new(0, -8, 0), paramsSuelo)
	return if r then r.Position else nil
end

local function puedeTrampa(c: Combatiente): string?
	local player = c.Player
	if not player then
		return "Solo los jugadores."
	end
	if TrampasManager.ActivasDe(player, TIPO_TRAMPA) >= BALANCE.Trampa.Max then
		return `Ya tenés {BALANCE.Trampa.Max} trampas armadas.`
	end
	if not lugarTrampa(c) then
		return "Necesitás pisar suelo firme."
	end
	return nil
end

local function ponerTrampa(c: Combatiente, hab: Habilidad)
	local player = c.Player
	local lugar = lugarTrampa(c)
	if not player or not lugar then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local T = BALANCE.Trampa
	local id = TrampasManager.RegistrarOculta(c, lugar, {
		Tipo = TIPO_TRAMPA,
		Radio = T.Radio,
		Duracion = T.Duracion,
		-- Inmovilizar del motor: misma regla de jefes y de inmunidad que
		-- cualquier raíz. La fuente es el Arquero de ahora (pudo reaparecer).
		AlActivar = function(victima: Combatiente)
			local fuente = CombatManager.DeJugador(player) or c
			CombatManager.AplicarEfecto(fuente, victima, { Tipo = "Inmovilizar", Duracion = T.Inmovilizar }, hab.Id)
			CombatManager.Anunciar(victima, "¡Red de raíces!")
		end,
	})
	if not id then
		CombatManager.Reembolsar(c, hab)
		return
	end
	avisar(player, "Trampa armada.")
end

local paramsGancho = RaycastParams.new()
paramsGancho.FilterType = Enum.RaycastFilterType.Exclude
paramsGancho.RespectCanCollide = true

-- Destino del gancho: la primera superficie colisionable en la dirección de
-- la mira, dentro del alcance; pared o suelo (nunca techo ni un personaje);
-- y un lugar seguro para caer (Desplazamiento, con la subida del gancho).
-- Devuelve el destino o nil y el motivo.
local function destinoGancho(c: Combatiente, hab: Habilidad, apunte: Vector3?): (CFrame?, string?)
	if not apunte or not Balistica.Finito(apunte) then
		return nil, "Apuntá a una superficie."
	end
	local origen = origenDe(c)
	local hacia = apunte - origen
	if hacia.Magnitude < 1 then
		return nil, "Apuntá a una superficie."
	end
	local alcance = CombatManager.AlcanceDe(c, hab)
	paramsGancho.FilterDescendantsInstances = { c.Modelo }
	local r = Workspace:Raycast(origen, hacia.Unit * alcance, paramsGancho)
	if not r then
		return nil, "No hay dónde engancharse."
	end
	local modelo = r.Instance:FindFirstAncestorOfClass("Model")
	if modelo and CombatManager.Obtener(modelo) then
		return nil, "No te podés enganchar a alguien."
	end
	local G = BALANCE.Gancho
	local punto, motivo = Geometria.DestinoGancho(r.Position, r.Normal, G.Separacion)
	if not punto then
		return nil, motivo
	end
	local desde = c.Raiz.Position
	local destino = Desplazamiento.LugarSeguro(
		c,
		desde,
		punto,
		punto + c.Raiz.CFrame.LookVector,
		{ Subida = G.Subida, Caida = G.Caida }
	)
	if not destino then
		return nil, "No hay un lugar seguro donde caer."
	end
	if (destino.Position - desde).Magnitude > alcance + 3 then
		return nil, "Demasiado lejos."
	end
	return destino, nil
end

local function puedeGancho(c: Combatiente, hab: Habilidad, apunte: Vector3?): string?
	if not c.Player then
		return "Solo los jugadores."
	end
	if CombatManager.Inmovil(c) then
		return "Estás inmovilizado."
	end
	if enZen(c) then
		return "Estás en Concentración Zen."
	end
	local _, motivo = destinoGancho(c, hab, apunte)
	return motivo
end

local function gancho(c: Combatiente, hab: Habilidad, apunte: Vector3?)
	local destino = destinoGancho(c, hab, apunte)
	if destino then
		Desplazamiento.Mover(c, destino)
	else
		CombatManager.Reembolsar(c, hab)
	end
end

------------------------------------------------------------------------
-- Lluvia de Flechas (017)
------------------------------------------------------------------------

-- Cuánto puede separarse en altura un enemigo (o el suelo) del centro de la
-- lluvia: la zona no alcanza al piso de abajo ni a una pasarela de arriba.
local ALTURA_ZONA = 8

-- Centro de la lluvia: el objetivo elegido o el punto de la mira, dentro del
-- alcance (con talentos: Arco alto), apoyado en el suelo. nil y motivo si no.
local function centroLluvia(
	c: Combatiente,
	hab: Habilidad,
	objetivo: Combatiente?,
	apunte: Vector3?
): (Vector3?, string?)
	local punto = if objetivo then objetivo.Raiz.Position else apunte
	if not punto or not Balistica.Finito(punto) then
		return nil, "Elegí dónde."
	end
	if (punto - c.Raiz.Position).Magnitude > CombatManager.AlcanceDe(c, hab) + 1 then
		return nil, "Fuera de alcance."
	end
	-- Con línea de visión desde el Arquero: apuntar detrás de una pared deja
	-- la zona del lado de acá (donde pega la mira), no en la otra sala.
	local vista = origenDe(c)
	paramsVision.FilterDescendantsInstances = { c.Modelo }
	local choque = Workspace:Raycast(vista, punto - vista, paramsVision)
	if choque then
		local atras = (punto - vista).Unit
		punto = choque.Position - atras * 1
	end
	local suelo = ZonasCombate.AlSuelo(punto, { c.Modelo })
	-- Sin suelo cerca del punto (un precipicio, el piso de abajo): no.
	if math.abs(suelo.Y - punto.Y) > ALTURA_ZONA then
		return nil, "No hay suelo ahí."
	end
	return suelo, nil
end

local function puedeLluvia(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?): string?
	local player = c.Player
	local zona = hab.Zona
	if not player or not zona then
		return "Solo los jugadores."
	end
	local _, perfil, motivoArma = armaDe(player)
	if not perfil then
		return motivoArma
	end
	local _, motivo = centroLluvia(c, hab, objetivo, apunte)
	if motivo then
		return motivo
	end
	if not DataManager.HasItem(player, perfil.Municion, Municion.Costo(zona.Municion)) then
		return "Te faltan municiones."
	end
	return nil
end

-- La zona: un pulso por segundo durante 6 s. En cada pulso, a cada enemigo de
-- la zona que el motor deja impactar (vivo, atacable, visible, instancia; la
-- invulnerabilidad y los escudos los resuelve el daño), los efectos de la
-- habilidad, como mucho `MaxImpactos` veces por enemigo. Ningún proyectil
-- físico: las flechas que caen las dibuja el cliente con un evento por pulso.
local function lluvia(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local player = c.Player
	local zona = hab.Zona
	local centro = centroLluvia(c, hab, objetivo, apunte)
	local _, perfil = if player then armaDe(player) else nil, nil
	if not player or not zona or not centro or not perfil then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local costo = Municion.Costo(zona.Municion)
	if not DataManager.RemoveItem(player, perfil.Municion, costo) then
		CombatManager.Reembolsar(c, hab)
		avisar(player, "Te faltan municiones.")
		return
	end
	local radio = CombatManager.RadioDe(c, hab)
	local golpes: { [Combatiente]: number } = {}
	local ok, err = pcall(function(): nil
		ZonasCombate.Crear({
			Duenio = c,
			Centro = centro,
			Radio = radio,
			Duracion = zona.Duracion,
			Intervalo = zona.Intervalo,
			Nombre = hab.Id,
			Color = Color3.fromRGB(230, 230, 210),
			AlPulso = function(enemigos: { Combatiente })
				local alto = centro + Vector3.new(0, 1.5, 0)
				-- Primero los elegibles (golpes restantes, atacable, misma franja
				-- de altura, sin pared entre el centro y él); después el
				-- presupuesto por oleada (Gran Bombardeo: los 25 más cercanos de
				-- esos). Al revés, un invisible o uno detrás de una columna
				-- gastaban un lugar.
				local elegibles: { Combatiente } = {}
				for _, e in enemigos do
					if (golpes[e] or 0) >= zona.MaxImpactos or not CombatManager.PuedeImpactar(c, e) then
						continue
					end
					local pos = e.Raiz.Position
					if math.abs(pos.Y - centro.Y) > ALTURA_ZONA then
						continue
					end
					paramsVision.FilterDescendantsInstances = { c.Modelo, e.Modelo }
					if Workspace:Raycast(alto, pos - alto, paramsVision) then
						continue
					end
					table.insert(elegibles, e)
				end
				local lista = elegibles
				if zona.MaxObjetivos then
					local candidatos: { Balistica.Candidato } = {}
					for _, e in elegibles do
						table.insert(candidatos, { Id = e, Pos = e.Raiz.Position })
					end
					lista = {}
					for _, id in Balistica.MasCercanos(candidatos, centro, zona.MaxObjetivos) do
						table.insert(lista, id :: Combatiente)
					end
				end
				for _, e in lista do
					if CombatManager.ImpactoBalistico(c, hab, e, 1) then
						golpes[e] = (golpes[e] or 0) + 1
					end
				end
				CombatManager.EmitirVisual(centro, "LluviaPulso", c.Modelo, hab.Id, { Centro = centro, Radio = radio })
			end,
		})
		return nil
	end)
	if not ok then
		warn(`[Arquero] {hab.Id} de {player.Name}: {err}`)
		CombatManager.Reembolsar(c, hab)
		contadorDisparos += 1
		devolverMunicion(player, perfil.Municion, costo, `zona:{player.UserId}:{contadorDisparos}`)
	end
end

------------------------------------------------------------------------
-- Ráfaga de Mil Soles (028)
------------------------------------------------------------------------

-- Cono frontal de 25 studs y 50° a cada lado (convención del motor). Elige el
-- servidor: enemigos que el motor deja impactar, dentro del cono, en la
-- misma franja de altura y con línea de visión desde el pecho del Arquero.
-- Cada uno una sola vez (el conjunto `alcanzados`): ni el cono ni el visual
-- pueden repetir. Los efectos son los de la habilidad: tres daños
-- elementales y sus controles, cada uno con su propia resistencia.
local function milSoles(c: Combatiente, hab: Habilidad)
	local radio = CombatManager.RadioDe(c, hab)
	local medio = hab.Cono or 50
	local origen = origenDe(c)
	local frente = c.Raiz.CFrame.LookVector
	local alcanzados: { [Combatiente]: boolean } = {}
	for _, e in CombatManager.EnemigosEnRadio(c, c.Raiz.Position, radio) do
		if alcanzados[e] or not CombatManager.PuedeImpactar(c, e) then
			continue
		end
		local pos = e.Raiz.Position
		if math.abs(pos.Y - c.Raiz.Position.Y) > ALTURA_ZONA then
			continue
		end
		if not Geometria.EnCono(c.Raiz.Position, frente, pos, medio, 2.5) then
			continue
		end
		paramsVision.FilterDescendantsInstances = { c.Modelo, e.Modelo }
		if Workspace:Raycast(origen, pos - origen, paramsVision) then
			continue
		end
		alcanzados[e] = true
		CombatManager.ImpactoBalistico(c, hab, e, 1)
	end
	CombatManager.EmitirVisual(origen, "MilSoles", c.Modelo, hab.Id, {
		Origen = origen,
		Frente = Vector3.new(frente.X, 0, frente.Z),
		Radio = radio,
		Medio = medio,
	})
end

------------------------------------------------------------------------
-- El Ojo del Caza-Dioses (029)
------------------------------------------------------------------------

-- 15 s en los que cada flecha que se LANZA sale con crítico garantizado
-- (forzado en ese golpe: no toca la probabilidad ni su tope del 75 %),
-- defensa ignorada (solo la mitigación por defensa: escudos, reducciones,
-- inmunidades e invulnerabilidad siguen) y guiado. Política al vencer: la
-- potencia viaja con la flecha (Balistica.PotenciaAlLanzar); las flechas
-- lanzadas después de vencer, nada. Munición y recargas: las de siempre.
local function ojoCazaDioses(c: Combatiente)
	local player = c.Player
	if not player then
		return
	end
	local hasta = CombatManager.Ahora() + BALANCE.OjoCazaDioses.Duracion
	ojo[player] = hasta
	player:SetAttribute("OjoCazaDiosesHasta", hasta)
	CombatManager.Anunciar(c, "El Ojo del Caza-Dioses")
end

local function terminarOjo(player: Player)
	ojo[player] = nil
	player:SetAttribute("OjoCazaDiosesHasta", nil)
end

------------------------------------------------------------------------
-- Dominio de la Distancia (027) y Legado del Bosque Eterno (030)
------------------------------------------------------------------------

local function terminarDominio(player: Player)
	dominios[player] = nil
	player:SetAttribute("DominioHasta", nil)
end

local function dominio(c: Combatiente, hab: Habilidad)
	local player = c.Player
	if not player then
		return
	end
	local hasta = CombatManager.Ahora() + BALANCE.Dominio.Duracion
	dominios[player] = { Hasta = hasta, Radio = CombatManager.RadioDe(c, hab), Proximo = 0 }
	player:SetAttribute("DominioHasta", hasta)
	CombatManager.Anunciar(c, "Dominio de la Distancia")
end

-- Campo vigente de un combatiente (nil si no tiene o venció).
local function dominioDe(c: Combatiente): Dominio?
	local player = c.Player
	local d = if player then dominios[player] else nil
	if not d or not player then
		return nil
	end
	if CombatManager.Ahora() >= d.Hasta or CombatManager.DeJugador(player) ~= c then
		terminarDominio(player)
		return nil
	end
	return d
end

-- El motor pregunta esto antes de cada golpe cuerpo a cuerpo.
local function rechazoDominio(atacante: Combatiente, objetivo: Combatiente): boolean
	local d = dominioDe(objetivo)
	if not d then
		return false
	end
	local distancia = (atacante.Raiz.Position - objetivo.Raiz.Position).Magnitude
	return EfectosCombate.RechazaCuerpoACuerpo(
		CombatManager.Jerarquia(atacante) :: any,
		true,
		distancia,
		d.Radio,
		BALANCE.Dominio.Margen
	)
end

-- Cada `Intervalo`: a los enemigos desplazables dentro del radio (nunca
-- jefes ni Raid Bosses, nunca inmunes al empuje; las reglas de PvP las dice
-- PuedeImpactar), un empujón validado hacia afuera, a un lugar seguro (sin
-- cruzar paredes ni caer por precipicios; más corto si no hay lugar).
repeler = function(t: number)
	for player, d in dominios do
		if t < d.Proximo then
			continue
		end
		d.Proximo = t + BALANCE.Dominio.Intervalo
		local c = CombatManager.DeJugador(player)
		if not c or not dominioDe(c) then
			continue
		end
		local centro = c.Raiz.Position
		local zona = d.Radio + BALANCE.Dominio.Margen
		local empujados = 0
		for _, e in CombatManager.EnemigosEnRadio(c, centro, zona) do
			if empujados >= BALANCE.Dominio.MaxEmpujes then
				break -- el resto, en el próximo pulso
			end
			if EfectosCombate.EsJefe(CombatManager.Jerarquia(e) :: any) then
				continue
			end
			if not CombatManager.PuedeImpactar(c, e) or not CombatManager.Desplazable(e) then
				continue
			end
			local desde = e.Raiz.Position
			local hacia = Vector3.new(desde.X - centro.X, 0, desde.Z - centro.Z)
			if hacia.Magnitude < 0.1 then
				hacia = c.Raiz.CFrame.LookVector
			end
			local falta = zona + BALANCE.Dominio.Afuera - hacia.Magnitude
			if falta <= 0.5 then
				continue
			end
			-- Cuenta el intento, no el éxito: un enemigo contra una pared
			-- (sin destino) también cuesta la búsqueda entera.
			empujados += 1
			local frente = e.Raiz.CFrame.LookVector
			for _, punto in Geometria.DestinosRetroceso(desde, hacia, falta, 1, 1) do
				local destino = Desplazamiento.LugarSeguro(e, desde, punto, punto + frente)
				if destino then
					Desplazamiento.Mover(e, destino)
					break
				end
			end
		end
	end
end

local function legado(c: Combatiente)
	local player = c.Player
	if not player then
		return
	end
	local hasta = CombatManager.Ahora() + BALANCE.Legado.Ventana
	legados[player] = { C = c, Hasta = hasta, Usada = false }
	player:SetAttribute("LegadoBosqueHasta", hasta)
	CombatManager.Anunciar(c, "Legado del Bosque Eterno")
end

-- Destino del Legado: el primer lugar seguro de los anillos (~30 studs y
-- más cerca), en la misma sala (línea de visión desde donde está: no salta
-- paredes a la sala de al lado). Todo sincrónico: corre dentro del golpe.
local function destinoLegado(c: Combatiente): CFrame?
	local L = BALANCE.Legado
	local desde = c.Raiz.Position
	local frente = c.Raiz.CFrame.LookVector
	paramsVision.FilterDescendantsInstances = { c.Modelo }
	for i, punto in Geometria.Anillos(desde, frente, L.Distancias, L.Direcciones) do
		if i > L.MaxIntentos then
			break
		end
		local alto = Vector3.new(0, 1.5, 0)
		if Workspace:Raycast(desde + alto, (punto - desde), paramsVision) then
			continue
		end
		local destino = Desplazamiento.LugarSeguro(c, desde, punto, punto + frente)
		if destino then
			return destino
		end
	end
	return nil
end

-- Prevención de muerte (la llama el motor dentro del golpe letal, antes de
-- tocar la vida): consume la protección UNA vez (dos golpes letales en el
-- mismo frame: el segundo ya la encuentra usada), mueve a un lugar seguro
-- si lo hay (si no, no se mueve: degradación registrada), deja invisible
-- 5 s y devuelve la vida nueva (100 %). No revive a nadie: el Humanoid
-- nunca llegó a 0.
local function prevenirMuerte(objetivo: Combatiente, _fuente: Combatiente?, _danio: number): number?
	-- Un Humanoid ya muerto no se cura (no hay revivir).
	if objetivo.Humanoid.Health <= 0 then
		return nil
	end
	local player = objetivo.Player
	if not player then
		return nil
	end
	local p = legados[player]
	if not p or p.C ~= objetivo or CombatManager.DeJugador(player) ~= objetivo then
		return nil
	end
	local L = BALANCE.Legado
	local vida = EfectosCombate.ResolverLegado(p, CombatManager.Ahora(), objetivo.Humanoid.MaxHealth, L.Vida, {
		Buscar = function(): any
			return destinoLegado(objetivo)
		end,
		Mover = function(destino: any)
			if not Desplazamiento.Mover(objetivo, destino :: CFrame) then
				error("no se pudo mover (sin personaje o sin raíz)")
			end
		end,
		Invisibilizar = function()
			CombatManager.EntrarSigilo(objetivo, L.Invisibilidad, { Modo = "Legado", Indetectable = true })
		end,
		Anunciar = function()
			CombatManager.Anunciar(objetivo, "¡El Bosque te protege!")
		end,
		Registrar = function(mensaje: string)
			warn(`[Arquero] Legado de {objetivo.Modelo.Name}: {mensaje}`)
		end,
	})
	if vida then
		quitarLegado(player)
	end
	return vida
end

------------------------------------------------------------------------
-- Muro de Estacas (020) y Concentración Zen (021)
------------------------------------------------------------------------

local paramsMuro = OverlapParams.new()
paramsMuro.FilterType = Enum.RaycastFilterType.Exclude
paramsMuro.RespectCanCollide = true
local paramsMuroTodo = OverlapParams.new()
paramsMuroTodo.FilterType = Enum.RaycastFilterType.Exclude
paramsMuroTodo.RespectCanCollide = false

local carpetaBarreras: Folder? = nil
local function carpetaMuros(): Folder
	local f = carpetaBarreras
	if f and f.Parent then
		return f
	end
	local nueva = Instance.new("Folder")
	nueva.Name = "BarrerasTemporales"
	nueva:SetAttribute("Temporal", true) -- creada por el software, no es del mapa
	nueva.Parent = Workspace
	carpetaBarreras = nueva
	return nueva
end

local function murosVivos(player: Player): { BasePart }
	local lista = muros[player] or {}
	for i = #lista, 1, -1 do
		if not lista[i].Parent then
			table.remove(lista, i)
		end
	end
	muros[player] = lista
	return lista
end

local function quitarMuros(player: Player)
	local lista = muros[player]
	if lista then
		for _, m in lista do
			m:Destroy()
		end
	end
	muros[player] = nil
end

-- Dónde va el muro (lo decide el servidor: delante del Arquero, apoyado en el
-- suelo). Se rechaza si no hay suelo, si se mete en algo colisionable (no se
-- usa para atravesar ni encerrar paredes), si atrapa a alguien (jugador o
-- NPC), si queda en una puerta registrada o en una zona marcada
-- `SinBarreras`, o si sobre él hay algo a lo que se podría subir.
local function lugarMuro(c: Combatiente): (CFrame?, string?)
	local M = BALANCE.Muro
	local frente = c.Raiz.CFrame.LookVector
	local plano = Vector3.new(frente.X, 0, frente.Z)
	if plano.Magnitude < 1e-3 then
		return nil, "Mirá hacia adelante."
	end
	local punto = c.Raiz.Position + plano.Unit * M.Distancia
	paramsSuelo.FilterDescendantsInstances = { c.Modelo }
	-- Ni el camino hasta el muro cruza una pared.
	if Workspace:Raycast(c.Raiz.Position, punto - c.Raiz.Position, paramsSuelo) then
		return nil, "Hay algo en el medio."
	end
	local suelo = Workspace:Raycast(punto + Vector3.new(0, 2, 0), Vector3.new(0, -8, 0), paramsSuelo)
	if not suelo then
		return nil, "Necesitás suelo firme delante."
	end
	local centro, f = Geometria.CajaMuro(suelo.Position, frente, M.Tam)
	if not centro or not f then
		return nil, "Mirá hacia adelante."
	end
	local cf = CFrame.lookAt(centro, centro + f)
	local cuerpo = cf * CFrame.new(0, 0.3, 0) -- un poco arriba: rozar el suelo no cuenta
	paramsMuro.FilterDescendantsInstances = { c.Modelo }
	if #Workspace:GetPartBoundsInBox(cuerpo, M.Tam - Vector3.new(0.2, 0.6, 0.2), paramsMuro) > 0 then
		return nil, "No entra ahí."
	end
	-- Nadie adentro (las piezas de los personajes no colisionan: se miran todas).
	paramsMuroTodo.FilterDescendantsInstances = { c.Modelo }
	for _, pieza in Workspace:GetPartBoundsInBox(cf, M.Tam + Vector3.new(1, 0, 1), paramsMuroTodo) do
		local modelo = pieza:FindFirstAncestorOfClass("Model")
		if modelo and CombatManager.Obtener(modelo) then
			return nil, "Hay alguien en el medio."
		end
		if pieza:GetAttribute("SinBarreras") == true then
			return nil, "Acá no se pueden poner barricadas."
		end
	end
	local arriba = cf * CFrame.new(0, M.Tam.Y / 2 + M.Libre / 2, 0)
	if #Workspace:GetPartBoundsInBox(arriba, Vector3.new(M.Tam.X, M.Libre, M.Tam.Z + 2), paramsMuro) > 0 then
		return nil, "Demasiado cerca de una cornisa."
	end
	if CerradurasManager.CercaDePuerta(cf.Position, M.LejosDePuertas) then
		return nil, "No podés trabar una puerta."
	end
	-- No puede sellar un pasillo: al menos a un costado tiene que quedar paso
	-- (`Paso` studs libres a la altura del cuerpo).
	local derecha = cf.RightVector
	local libre = false
	for _, lado in { 1, -1 } do
		local borde = cf.Position + derecha * lado * (M.Tam.X / 2 + 0.1)
		if not Workspace:Raycast(borde, derecha * lado * M.Paso, paramsSuelo) then
			libre = true
		end
	end
	if not libre then
		return nil, "Cerraría el paso."
	end
	return cf, nil
end

local function puedeMuro(c: Combatiente): string?
	local player = c.Player
	if not player then
		return "Solo los jugadores."
	end
	if #murosVivos(player) >= BALANCE.Muro.Max then
		return "Ya tenés un muro levantado."
	end
	local _, motivo = lugarMuro(c)
	return motivo
end

local function levantarMuro(c: Combatiente, hab: Habilidad)
	local player = c.Player
	local cf = lugarMuro(c)
	if not player or not cf then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local M = BALANCE.Muro
	-- Recurso visual temporal (sin modelo definitivo): una pieza de madera.
	local muro = Instance.new("Part")
	muro.Name = "MuroEstacas"
	muro.Size = M.Tam
	muro.CFrame = cf
	muro.Anchored = true
	muro.CanCollide = true
	muro.CanQuery = true
	muro.CanTouch = false
	muro.Material = Enum.Material.WoodPlanks
	muro.Color = Color3.fromRGB(120, 85, 50)
	muro:SetAttribute("Temporal", true)
	muro:SetAttribute("Duenio", player.UserId)
	muro.Parent = carpetaMuros()
	CombatManager.RegistrarBarrera(muro)
	table.insert(murosVivos(player), muro)
	task.delay(M.Duracion, function()
		if muro.Parent then
			muro:Destroy()
		end
	end)
end

-- Zen: inmovilidad voluntaria (un factor de velocidad propio, que no es una
-- ralentización: las purificaciones no lo sacan, y no es el Inmovilizar
-- hostil), inmunidad al empuje y recargas de los ataques a la mitad (la
-- aceleración de ataques del motor: solo los ataques, con su piso).
local FACTOR_ZEN = "ConcentracionZen"

local function terminarZen(c: Combatiente)
	if c.Player then
		zenHasta[c.Player] = nil
	end
	CombatManager.QuitarFactorVelocidad(c, FACTOR_ZEN)
	CombatManager.InmuneEmpuje(c, 0)
	CombatManager.AcelerarAtaques(c, 1, 0)
end

local function zen(c: Combatiente)
	local Z = BALANCE.Zen
	if c.Player then
		zenHasta[c.Player] = CombatManager.Ahora() + Z.Duracion
	end
	CombatManager.AplicarFactorVelocidad(c, FACTOR_ZEN, 0, Z.Duracion)
	CombatManager.InmuneEmpuje(c, Z.Duracion)
	CombatManager.AcelerarAtaques(c, Z.FactorRecarga, Z.Duracion)
	CombatManager.Anunciar(c, "Concentración Zen")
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
		Hacer = function(c: Combatiente, hab: Habilidad)
			voltereta(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("InstintoCazador", {
		Hacer = function(c: Combatiente)
			instintoCazador(c)
		end,
	})
	CombatManager.RegistrarModificadorAlcance(factorInstinto)
	CombatManager.RegistrarEspecial("LluviaFlechas", { Puede = puedeLluvia, Hacer = lluvia })
	-- El Gran Bombardeo es la misma zona lógica, más grande y más larga.
	CombatManager.RegistrarEspecial("GranBombardeo", { Puede = puedeLluvia, Hacer = lluvia })
	CombatManager.RegistrarEspecial("DominioDistancia", {
		Hacer = function(c: Combatiente, hab: Habilidad)
			dominio(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("LegadoBosque", {
		Hacer = function(c: Combatiente)
			legado(c)
		end,
	})
	CombatManager.RegistrarRechazoCuerpoACuerpo(rechazoDominio)
	CombatManager.RegistrarPrevencionMuerte(prevenirMuerte)
	CombatManager.RegistrarEspecial("OjoCazaDioses", {
		Hacer = function(c: Combatiente)
			ojoCazaDioses(c)
		end,
	})
	CombatManager.RegistrarEspecial("RafagaMilSoles", {
		Hacer = function(c: Combatiente, hab: Habilidad)
			milSoles(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("MuroEstacas", {
		Puede = function(c: Combatiente): string?
			return puedeMuro(c)
		end,
		Hacer = function(c: Combatiente, hab: Habilidad)
			levantarMuro(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("ConcentracionZen", {
		Hacer = function(c: Combatiente)
			zen(c)
		end,
	})
	CombatManager.RegistrarModificadorGolpe(modificadorMarca)
	CombatManager.RegistrarEspecial("TrampaRedRaiz", {
		Puede = function(c: Combatiente): string?
			return puedeTrampa(c)
		end,
		Hacer = function(c: Combatiente, hab: Habilidad)
			ponerTrampa(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("SaltoPendulo", {
		Puede = function(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?): string?
			return puedeGancho(c, hab, apunte)
		end,
		Hacer = function(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?)
			gancho(c, hab, apunte)
		end,
	})
	AccionesClase.Registrar(CLASE, "Tensar", tensar, 0.1)
	AccionesClase.Registrar(CLASE, "Cancelar", function(player: Player)
		cancelar(player, "Voluntad")
	end, 0.1)

	CombatManager.JugadorListo:Connect(function(player: Player)
		cancelar(player, "Reaparición")
		-- Personaje nuevo (también sin morir: reaparición forzada): ni campo
		-- ni protección del anterior.
		terminarDominio(player)
		quitarLegado(player)
		zenHasta[player] = nil
		darKit(player)
	end)
	CombatManager.Murio:Connect(function(muerto: Combatiente)
		marcas[muerto] = nil
		local player = muerto.Player
		if player then
			cancelar(player, "Muerte")
			terminarOjo(player)
			terminarDominio(player)
			quitarLegado(player)
			instinto[player] = nil
			player:SetAttribute("InstintoCazadorHasta", nil)
		end
	end)
	DataManager.DatosCambiados:Connect(function(player: Player, seccion: string)
		if seccion == "Clase" then
			cancelar(player, "Clase")
			cancelarRafaga(player)
			terminarOjo(player)
			terminarDominio(player)
			-- Lo del Arquero no sigue en otra clase: sus trampas y el Ojo de
			-- Halcón se van (el bono es temporal y nunca tocó las stats base).
			TrampasManager.QuitarDe(player)
			local c = CombatManager.DeJugador(player)
			if c then
				CombatManager.QuitarBonos(c, "OjoHalcon")
				ZonasCombate.TerminarDe(c)
				terminarZen(c)
				ProyectilesManager.TerminarDe(c)
			end
			quitarLegado(player)
			quitarMuros(player)
			-- El Instinto estira el ataque básico de cualquier clase: se va.
			instinto[player] = nil
			player:SetAttribute("InstintoCazadorHasta", nil)
			zenHasta[player] = nil
			for objetivo, m in marcas do
				if m.Duenio == player then
					marcas[objetivo] = nil
				end
			end
			darKit(player)
		elseif seccion == "Equipamiento" then
			local t = tensiones[player]
			if t and (t.Estado == "Drawing" or t.Estado == "Charged") and armaDe(player) ~= t.Arma then
				cancelar(player, "Arma")
			end
			local r = rafagas[player]
			if r and armaDe(player) ~= r.Arma then
				cancelarRafaga(player)
			end
		end
	end)
	RunService.Heartbeat:Connect(vigilar)
	-- Antes de que DataManager suelte el perfil: la ráfaga en curso devuelve
	-- sus flechas al inventario (después ya no hay perfil y van al buzón).
	DataManager.AntesDeLiberar:Connect(function(player: Player)
		local r = rafagas[player]
		local libro = libros[player]
		if r and libro then
			r.Cancelada = true
			cerrarRafaga(player, libro, r.Id)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		tensiones[player] = nil
		posTension[player] = nil
		ballestaLista[player] = nil
		-- La ráfaga en curso devuelve sus flechas ahora, sincrónicamente,
		-- mientras el perfil sigue cargado (el hilo de la ráfaga ya no lo
		-- encontraría).
		local r = rafagas[player]
		local libro = libros[player]
		if r and libro then
			r.Cancelada = true
			cerrarRafaga(player, libro, r.Id)
		end
		rafagas[player] = nil
		libros[player] = nil
		ojo[player] = nil
		dominios[player] = nil
		legados[player] = nil
		zenHasta[player] = nil
		-- Sin `DeJugador`: CombatManager ya quitó al combatiente en su propio
		-- PlayerRemoving (conectado antes). Las zonas las cierra ZonasCombate
		-- y las flechas ProyectilesManager, cada uno por jugador; el estado
		-- del Zen se fue con el combatiente.
		quitarMuros(player)
		for objetivo, m in marcas do
			if m.Duenio == player then
				marcas[objetivo] = nil
			end
		end
		instinto[player] = nil
	end)
end

return ArqueroManager
