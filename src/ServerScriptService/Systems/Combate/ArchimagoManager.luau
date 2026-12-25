--!strict
-- ArchimagoManager: los 30 hechizos del Archimago (orden del 25/12,
-- docs/archimago.md). Daño mágico a distancia y control arcano.
--
-- Nada paralelo: el motor (CombatManager) valida clase, objetivo, alcance,
-- visión, PvP, instancia, costo, recarga, casteo y estado ANTES de llegar
-- acá, y cobra y pone la recarga. Acá se resuelve a quién afecta cada hechizo
-- y se aplica por el motor: daño, controles, estados y recursos van por
-- AplicarEfecto, DanioDirecto, RestaurarMana, DestruirMana, EntrarSigilo,
-- Desplazamiento y RegistrarInvocacion, con sus inmunidades, jefes, escudos,
-- PvP e instancias. Los estados de clase (barrera, escudo de llamas, espejo,
-- avatar, claridad, legado, invulnerabilidad, sobrecarga, pozo) son
-- modificadores registrados del motor, apagados para cualquiera que no los
-- tenga.
--
-- Lo que sigue actuando después de lanzar (proyectiles en vuelo, meteoritos,
-- zonas, el elemental) guarda la GENERACIÓN de clase del jugador y se corta
-- si cambió, si el dueño murió o se fue: lo viejo no hace daño nuevo.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local HabilidadTipos = require(ReplicatedStorage.Configs.HabilidadTipos)
local ArchimagoConfig = require(ReplicatedStorage.Configs.ArchimagoConfig)
local Geometria = require(ReplicatedStorage.Modules.Geometria)
local ReglasBardo = require(ReplicatedStorage.Modules.ReglasBardo)
local ReglasElementales = require(ReplicatedStorage.Modules.ReglasElementales)
local ReglasArchimago = require(ReplicatedStorage.Modules.ReglasArchimago)
local CombatManager = require(script.Parent.CombatManager)
local ZonasCombate = require(script.Parent.ZonasCombate)
local Desplazamiento = require(script.Parent.Desplazamiento)
local DataManager = require(script.Parent.Parent.DataManager)
local GrupoManager = require(script.Parent.Parent.GrupoManager)

type Combatiente = CombatManager.Combatiente
type Habilidad = HabilidadTipos.Habilidad
type Efecto = HabilidadTipos.Efecto

local B = ArchimagoConfig.Balance
local CLASE = ArchimagoConfig.ClaseId
local ALTURA_PARTY = 8 -- studs de diferencia de altura para contar como cerca
local TOLERANCIA_PUNTO = 4

local ArchimagoManager = {}
local iniciado = false

local function ahora(): number
	return CombatManager.Ahora()
end

local function esHechizo(hab: Habilidad?): boolean
	return hab ~= nil and ArchimagoConfig.Elementos[hab.Id] ~= nil
end

------------------------------------------------------------------------
-- Estado en sesión (claves débiles: un combatiente que se va no queda acá)
------------------------------------------------------------------------

local function debil(): any
	return setmetatable({}, { __mode = "k" })
end

type Barrera = { Hasta: number, Restante: number }
local barreras: { [Combatiente]: Barrera } = debil()
local llamas: { [Combatiente]: number } = debil()
local ultimaQuemadura: { [Combatiente]: { [Combatiente]: number } } = debil()
local espejos: { [Combatiente]: number } = debil()
local avatares: { [Combatiente]: number } = debil()
local claridades: { [Combatiente]: number } = debil()
local legados: { [Combatiente]: number } = debil()
local invulnerables: { [Combatiente]: number } = debil()
type Sobrecarga = { Hasta: number, Usados: number, Recientes: { number } }
local sobrecargas: { [Combatiente]: Sobrecarga } = debil()
type Poli = { Hasta: number, Fuente: Combatiente }
local polimorfias: { [Combatiente]: Poli } = debil()
type Pozo = { Centro: Vector3, Radio: number, Hasta: number, Duenio: Combatiente }
local pozos: { [Combatiente]: Pozo } = debil()
-- Punto apuntado al empezar un casteo (el motor no lo pasa al terminar).
local puntos: { [Combatiente]: { Id: string, Punto: Vector3, Hasta: number } } = debil()
-- Destino de un blink ya validado en `Puede` (mismo paso que `Hacer`).
local destinos: { [Combatiente]: CFrame } = debil()

type Elemental = {
	Duenio: Combatiente,
	Entidad: Combatiente,
	Hasta: number,
	Gen: number,
	ProximoAtaque: number,
}
local elementales: { [Player]: Elemental } = {}

------------------------------------------------------------------------
-- Utilidades
------------------------------------------------------------------------

local function generacion(c: Combatiente): number?
	local p = c.Player
	return if p then CombatManager.GeneracionClase(p) else nil
end

-- ¿Lo que `c` lanzó con la generación `gen` puede seguir actuando?
local function vigente(c: Combatiente, gen: number?): boolean
	if gen == nil or not CombatManager.EstaVivo(c) then
		return false
	end
	local p = c.Player
	if not p or p.Parent == nil then
		return false
	end
	local datos = DataManager.GetData(p)
	return datos ~= nil and datos.Clase == CLASE and CombatManager.GeneracionClase(p) == gen
end

local paramsVision = RaycastParams.new()
paramsVision.FilterType = Enum.RaycastFilterType.Exclude
paramsVision.RespectCanCollide = true

-- Primera pieza de mundo (no de un personaje) entre dos puntos.
local function primeraPared(desde: Vector3, hacia: Vector3, excluir: { Instance }): RaycastResult?
	local lista = table.clone(excluir)
	for _, nombre in { "ZonasCombate", "EfectosElementales", "InvocacionesArchimago" } do
		local carpeta = Workspace:FindFirstChild(nombre)
		if carpeta then
			table.insert(lista, carpeta)
		end
	end
	local dir = hacia - desde
	for _ = 1, 8 do
		paramsVision.FilterDescendantsInstances = lista
		local r = Workspace:Raycast(desde, dir, paramsVision)
		if not r then
			return nil
		end
		local modelo = r.Instance:FindFirstAncestorOfClass("Model")
		if not (modelo and modelo:FindFirstChildOfClass("Humanoid")) then
			return r
		end
		table.insert(lista, modelo)
	end
	return nil
end

local function visible(desde: Vector3, hacia: Vector3): boolean
	return primeraPared(desde, hacia, {}) == nil
end

-- Enemigos que `c` puede golpear ahora cerca de `centro`, que se ven desde el
-- centro (no del otro lado de una pared).
local function enemigosValidos(c: Combatiente, centro: Vector3, radio: number): { Combatiente }
	local salida: { Combatiente } = {}
	local ojo = centro + Vector3.new(0, 1.5, 0)
	for _, o in CombatManager.EnemigosEnRadio(c, centro, radio) do
		if CombatManager.PuedeImpactar(c, o) and visible(ojo, o.Raiz.Position) then
			table.insert(salida, o)
		end
	end
	return salida
end

-- Los `n` más cercanos a `centro`.
local function masCercanos(lista: { Combatiente }, centro: Vector3, n: number): { Combatiente }
	table.sort(lista, function(a, b)
		return (a.Raiz.Position - centro).Magnitude < (b.Raiz.Position - centro).Magnitude
	end)
	local salida: { Combatiente } = {}
	for i = 1, math.min(#lista, n) do
		salida[i] = lista[i]
	end
	return salida
end

local function danio(base: number, factor: number, elemento: HabilidadTipos.Elemento?, mult: number?): Efecto
	local m = mult or 1
	return {
		Tipo = "Danio",
		Escuela = "Magico",
		Base = base * m,
		Escala = "Poder",
		Factor = factor * m,
		Elemento = elemento,
	} :: Efecto
end

local function quemadura(q: { Base: number, Factor: number, Duracion: number, Intervalo: number }): Efecto
	return {
		Tipo = "DanioTiempo",
		Escuela = "Magico",
		Base = q.Base,
		Escala = "Poder",
		Factor = q.Factor,
		Duracion = q.Duracion,
		Intervalo = q.Intervalo,
		-- Con nombre y una sola dosis: el mismo fuego no se apila en sí mismo.
		Veneno = "QuemaduraArchimago",
		MaxStacks = 1,
		Elemento = "Fuego",
	} :: Efecto
end

-- Aplica efectos a un enemigo por el motor, con la regla de bandos del PvP.
local function golpear(c: Combatiente, o: Combatiente, efectos: { Efecto }, hab: Habilidad)
	if not CombatManager.PuedeImpactar(c, o) then
		return
	end
	CombatManager.AgresionPvP(c, o)
	for _, e in efectos do
		CombatManager.AplicarEfecto(c, o, e, hab.Id, hab)
	end
end

-- El emisor y su Party elegible alrededor de `centro` (la misma regla pura
-- de receptores que los cantos del Bardo y los soportes del Mago Elemental).
local function partyEn(c: Combatiente, centro: Vector3, radio: number): { Combatiente }
	local p = c.Player
	if not p then
		return {}
	end
	local miembros: { [Player]: boolean } = { [p] = true }
	for _, m in GrupoManager.MiembrosDe(p) do
		miembros[m] = true
	end
	local candidatos: { ReglasBardo.CandidatoBuff } = {}
	local function sumar(o: Combatiente)
		local po = o.Player
		local miembro = po ~= nil and miembros[po] == true
		table.insert(candidatos, {
			Clave = o,
			EsLanzador = o == c,
			Miembro = miembro,
			Vivo = CombatManager.EstaVivo(o),
			MismaInstancia = CombatManager.MismaInstancia(c, o),
			Aliado = true,
			Distancia = (o.Raiz.Position - centro).Magnitude,
			DeltaAltura = o.Raiz.Position.Y - centro.Y,
			Visible = o == c or (miembro and visible(centro, o.Raiz.Position)),
		})
	end
	sumar(c)
	for _, o in CombatManager.AliadosEnRadio(c, centro, radio) do
		if o ~= c and not o.EsInvocacion then
			sumar(o)
		end
	end
	return ReglasBardo.Receptores(candidatos, radio, ALTURA_PARTY) :: { Combatiente }
end

local function esArchimago(o: Combatiente): boolean
	local p = o.Player
	local datos = p and DataManager.GetData(p)
	return datos ~= nil and datos.Clase == CLASE
end

-- Guarda el punto de la mira al empezar ESTE casteo (vale solo para él).
local function guardarPunto(c: Combatiente, hab: Habilidad, apunte: Vector3?)
	if apunte then
		puntos[c] = { Id = hab.Id, Punto = apunte, Hasta = ahora() + hab.TiempoCasteo + 1.5 }
	end
end

-- Centro de un hechizo en el suelo: la mira (o el punto guardado al empezar
-- ESE casteo), acotada al alcance y a una altura razonable, cortada en la
-- primera pared entre los ojos del Archimago y el punto, y apoyada en el suelo.
local function centroDe(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?): Vector3
	local guardado = puntos[c]
	puntos[c] = nil
	local punto = apunte
	if not punto and guardado and guardado.Id == hab.Id and ahora() <= guardado.Hasta then
		punto = guardado.Punto
	end
	if not punto and objetivo and objetivo ~= c then
		punto = objetivo.Raiz.Position
	end
	local origen = c.Raiz.Position
	local alcance = math.max(CombatManager.AlcanceDe(c, hab), 1)
	if not punto then
		punto = origen + c.Raiz.CFrame.LookVector * math.min(alcance, 15)
	end
	local p = ReglasElementales.PuntoAcotado(origen, punto :: Vector3, alcance + TOLERANCIA_PUNTO)
	p = Vector3.new(p.X, math.clamp(p.Y, origen.Y - ALTURA_PARTY, origen.Y + ALTURA_PARTY), p.Z)
	local ojos = origen + Vector3.new(0, 1.5, 0)
	local pared = primeraPared(ojos, p, { c.Modelo })
	if pared then
		local dir = p - ojos
		p = pared.Position - (if dir.Magnitude > 1e-3 then dir.Unit else Vector3.zero) * 1.5
	end
	return ZonasCombate.AlSuelo(p, { c.Modelo })
end

-- Piezas temporales del servidor para los efectos (sin colisión ni consultas).
-- El cliente (VfxMagoElemental) las oculta y las viste por nombre y por el
-- atributo `Habilidad`: Rayo, Meteorito, Impacto.
local carpeta: Folder? = nil
local function carpetaEfectos(): Folder
	local f = carpeta
	if f and f.Parent then
		return f
	end
	local existente = Workspace:FindFirstChild("EfectosElementales")
	if existente and existente:IsA("Folder") then
		carpeta = existente
		return existente
	end
	local nueva = Instance.new("Folder")
	nueva.Name = "EfectosElementales"
	nueva:SetAttribute("Temporal", true)
	nueva.Parent = Workspace
	carpeta = nueva
	return nueva
end

local COLORES: { [string]: Color3 } = {
	Fuego = Color3.fromRGB(255, 120, 40),
	Hielo = Color3.fromRGB(150, 210, 255),
	Electrico = Color3.fromRGB(170, 140, 255),
	Arcano = Color3.fromRGB(200, 120, 255),
}
local function colorDe(hab: Habilidad): Color3
	return COLORES[ArchimagoConfig.Elementos[hab.Id] or "Arcano"] or COLORES.Arcano
end

local function pieza(
	nombre: string,
	cf: CFrame,
	tam: Vector3,
	color: Color3,
	forma: Enum.PartType?,
	vida: number,
	habId: string
): Part
	local p = Instance.new("Part")
	p.Name = nombre
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 0.35
	p.Shape = forma or Enum.PartType.Block
	p.Size = tam
	p.CFrame = cf
	p:SetAttribute("Temporal", true)
	p:SetAttribute("Habilidad", habId)
	p.Parent = carpetaEfectos()
	task.delay(vida, function()
		if p.Parent then
			p:Destroy()
		end
	end)
	return p
end

local function rayo(desde: Vector3, hasta: Vector3, hab: Habilidad, ancho: number)
	local largo = (hasta - desde).Magnitude
	if largo < 0.1 then
		return
	end
	pieza(
		"Rayo",
		CFrame.lookAt((desde + hasta) / 2, hasta),
		Vector3.new(ancho, ancho, largo),
		colorDe(hab),
		nil,
		0.25,
		hab.Id
	)
end

local function visual(c: Combatiente, tipo: string, valor: any, extra: any?)
	CombatManager.EmitirVisual(c.Raiz.Position, tipo, c.Modelo, valor, extra)
end

------------------------------------------------------------------------
-- Proyectiles simulados (001, 002, 007)
------------------------------------------------------------------------
-- No son física: el servidor calcula el vuelo (distancia / velocidad, con
-- vida máxima) y al llegar revalida TODO: dueño vigente, objetivo vivo y
-- golpeable, misma instancia, alcance y que no haya una pared entre el
-- origen del disparo y donde está ahora el objetivo. Un disparo que no llega
-- no se reembolsa (ya salió). Cada proyectil impacta una sola vez.

local function disparar(c: Combatiente, hab: Habilidad, objetivo: Combatiente, efectos: { Efecto }, demora: number?)
	local gen = generacion(c)
	local velocidad = B.Proyectil.Velocidad[hab.Id] or 70
	local alcance = CombatManager.AlcanceDe(c, hab) + 6
	task.delay(demora or 0, function()
		if not vigente(c, gen) or not CombatManager.PuedeImpactar(c, objetivo) then
			return
		end
		local origen = c.Raiz.Position + Vector3.new(0, 1.5, 0)
		local vuelo = math.min((objetivo.Raiz.Position - origen).Magnitude / velocidad, B.Proyectil.VidaMaxima)
		task.delay(vuelo, function()
			if not vigente(c, gen) or not CombatManager.PuedeImpactar(c, objetivo) then
				return
			end
			local destino = objetivo.Raiz.Position
			if (destino - origen).Magnitude > alcance or not visible(origen, destino) then
				return -- se fue de alcance o quedó detrás de algo: el disparo se pierde
			end
			golpear(c, objetivo, efectos, hab)
		end)
	end)
end

local function proyectil(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	if not objetivo then
		return
	end
	if hab.Id == "ARCHIMAGO_001" then
		local d = B.Descarga
		disparar(c, hab, objetivo, { danio(d.Base, d.Factor, "Fuego"), quemadura(d.Quemadura) })
	else
		local f = B.Flecha
		disparar(c, hab, objetivo, {
			danio(f.Base, f.Factor, "Hielo"),
			{ Tipo = "Ralentizar", Porcentaje = f.Lentitud, Duracion = f.DuracionLentitud } :: Efecto,
		})
	end
end

local function misiles(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	if not objetivo then
		return
	end
	local m = B.Misil
	for i = 1, m.Cantidad do
		disparar(c, hab, objetivo, { danio(m.Base, m.Factor, nil) }, (i - 1) * m.Separacion)
	end
end

------------------------------------------------------------------------
-- Cadenas (003, 011)
------------------------------------------------------------------------

local function cadena(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	if not objetivo then
		return
	end
	local cd = if hab.Id == "ARCHIMAGO_003" then B.Orbe else B.Cadena
	local inicio: ReglasElementales.Candidato = { Clave = objetivo, Posicion = objetivo.Raiz.Position, Valido = true }
	local candidatos: { ReglasElementales.Candidato } = {}
	for _, o in enemigosValidos(c, objetivo.Raiz.Position, cd.Radio * cd.Total) do
		table.insert(candidatos, { Clave = o, Posicion = o.Raiz.Position, Valido = true })
	end
	local lista = ReglasElementales.Cadena(inicio, candidatos, cd.Total, cd.Radio, visible)
	local anterior = c.Raiz.Position + Vector3.new(0, 1.5, 0)
	for i, cand in lista do
		local o = cand.Clave :: Combatiente
		rayo(anterior, o.Raiz.Position, hab, 0.35)
		anterior = o.Raiz.Position
		golpear(c, o, { danio(cd.Base, cd.Factor, "Electrico", ReglasElementales.CaidaCadena(i, cd.Caida)) }, hab)
	end
end

------------------------------------------------------------------------
-- Barrera Arcana (004): absorbe pagando maná por punto absorbido
------------------------------------------------------------------------

local function barrera(c: Combatiente, _hab: Habilidad)
	local b = B.Barrera
	-- Reusar reemplaza (nunca suma presupuesto).
	barreras[c] = {
		Hasta = ahora() + b.Duracion,
		Restante = ReglasArchimago.CapacidadBarrera(b.CapacidadBase, b.CapacidadFactor, CombatManager.PoderEfectivo(c)),
	}
	CombatManager.Anunciar(c, "Barrera Arcana")
	CombatManager.PublicarEfectos(c)
end

local function absorberBarrera(o: Combatiente, _escuela: string, cantidad: number): number
	local b = barreras[o]
	if not b then
		return 0
	end
	if b.Hasta <= ahora() or b.Restante <= 0 then
		barreras[o] = nil
		return 0
	end
	local cfg = B.Barrera
	local absorbe = ReglasArchimago.AbsorcionBarrera(cantidad, cfg.Porcentaje, b.Restante, o.Mana, cfg.ManaPorPunto)
	if absorbe <= 0 then
		return 0
	end
	-- Se cobra lo absorbido en el mismo paso (nunca más de lo pagado).
	CombatManager.DestruirMana(o, absorbe * cfg.ManaPorPunto)
	b.Restante -= absorbe
	if b.Restante <= 0 then
		barreras[o] = nil
		CombatManager.PublicarEfectos(o)
	end
	return absorbe
end

------------------------------------------------------------------------
-- Teletransporte Corto (005)
------------------------------------------------------------------------

local function direccionPlana(c: Combatiente, apunte: Vector3?): Vector3
	local origen = c.Raiz.Position
	if apunte then
		local d = Vector3.new(apunte.X - origen.X, 0, apunte.Z - origen.Z)
		if d.Magnitude > 0.1 then
			return d.Unit
		end
	end
	local f = c.Raiz.CFrame.LookVector
	local plano = Vector3.new(f.X, 0, f.Z)
	return if plano.Magnitude > 0.01 then plano.Unit else Vector3.new(0, 0, -1)
end

local function destinoBlink(c: Combatiente, apunte: Vector3?): (CFrame?, string?)
	if CombatManager.Inmovil(c) then
		return nil, "Estás inmovilizado."
	end
	local b = B.Blink
	local dir = direccionPlana(c, apunte)
	local desde = c.Raiz.Position
	-- Ante un obstáculo se acorta a la última posición segura.
	for _, factor in { 1, 0.75, 0.5, 0.3 } do
		local punto = desde + dir * b.Distancia * factor
		if primeraPared(desde, punto, { c.Modelo }) == nil then
			local cf = Desplazamiento.LugarSeguro(c, desde, punto, nil, { Subida = b.Subida, Caida = b.Caida })
			if cf then
				return cf, nil
			end
		end
	end
	return nil, "No hay lugar seguro hacia ahí."
end

local function blink(c: Combatiente, hab: Habilidad, apunte: Vector3?)
	local cf: CFrame? = destinos[c]
	destinos[c] = nil
	if not cf then
		cf = destinoBlink(c, apunte)
	end
	local desde = c.Raiz.Position
	if not cf or not Desplazamiento.Mover(c, cf :: CFrame) then
		CombatManager.Reembolsar(c, hab)
		CombatManager.Anunciar(c, "No hay lugar seguro hacia ahí.")
		return
	end
	rayo(desde, (cf :: CFrame).Position, hab, 0.6)
end

------------------------------------------------------------------------
-- Controles de área y frente (006, 016, 020, 022)
------------------------------------------------------------------------

local function nova(c: Combatiente, hab: Habilidad)
	local radio = math.max(CombatManager.RadioDe(c, hab), 1)
	for _, o in enemigosValidos(c, c.Raiz.Position, radio) do
		golpear(c, o, { { Tipo = "Aturdir", Duracion = B.Nova.Congelar, Elemento = "Hielo" } :: Efecto }, hab)
	end
end

-- Empuja a `o` lejos de `desde`, por el camino validado (nunca a través de
-- una pared ni fuera del mapa). Los jefes no se mueven (ResultadoControl).
local function empujar(c: Combatiente, o: Combatiente, desde: Vector3, distancia: number)
	if not CombatManager.Desplazable(o) or CombatManager.ResultadoControl(o, "Empujar") ~= "Aplicable" then
		return
	end
	local pos = o.Raiz.Position
	local d = Vector3.new(pos.X - desde.X, 0, pos.Z - desde.Z)
	if d.Magnitude < 0.1 then
		d = c.Raiz.CFrame.LookVector * Vector3.new(1, 0, 1)
	end
	local dist = distancia * CombatManager.FactorEmpuje(o)
	if dist <= 0.5 or d.Magnitude < 0.01 then
		return
	end
	for _, factor in { 1, 0.6, 0.3 } do
		local punto = pos + d.Unit * dist * factor
		if primeraPared(pos, punto, { o.Modelo }) == nil then
			local cf = Desplazamiento.LugarSeguro(o, pos, punto, desde, nil)
			if cf then
				Desplazamiento.Mover(o, cf)
				return
			end
		end
	end
end

local function onda(c: Combatiente, hab: Habilidad)
	local centro = c.Raiz.Position
	local radio = math.max(CombatManager.RadioDe(c, hab), 1)
	for _, o in enemigosValidos(c, centro, radio) do
		CombatManager.AgresionPvP(c, o)
		empujar(c, o, centro, B.Onda.Distancia)
	end
end

local function cono(c: Combatiente, hab: Habilidad, apunte: Vector3?)
	local cfg = B.Cono
	local origen = c.Raiz.Position
	local frente = direccionPlana(c, apunte)
	local lista: { Combatiente } = {}
	for _, o in enemigosValidos(c, origen, cfg.Alcance) do
		if Geometria.EnCono(origen, frente, o.Raiz.Position, cfg.MedioAngulo, 2) then
			table.insert(lista, o)
		end
	end
	for _, o in masCercanos(lista, origen, cfg.MaxObjetivos) do
		golpear(c, o, {
			danio(cfg.Base, cfg.Factor, "Hielo"),
			{ Tipo = "Aturdir", Duracion = cfg.Congelar, Elemento = "Hielo" } :: Efecto,
		}, hab)
	end
	visual(c, "ConoArchimago", hab.Id, { Frente = frente, Alcance = cfg.Alcance, Angulo = cfg.MedioAngulo })
end

------------------------------------------------------------------------
-- Meditación (008) y Pozo de Maná (015)
------------------------------------------------------------------------

local function meditacion(c: Combatiente, _hab: Habilidad)
	-- El canal ya se completó (el motor cancela si te movés, morís o te
	-- controlan). Una sola vez, sobre el máximo vigente, sin pasarlo.
	local recuperado = CombatManager.RestaurarMana(c, c.Stats.ManaMax * B.Meditacion.Porcentaje / 100)
	if recuperado > 0 then
		CombatManager.EmitirVisual(c.Raiz.Position, "Estado", c.Modelo, `+{math.floor(recuperado)} maná`)
	end
end

local function pozo(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local cfg = B.Pozo
	local centro = centroDe(c, hab, objetivo, apunte)
	local radio = math.max(CombatManager.RadioDe(c, hab), 1)
	local gen = generacion(c)
	-- Uno por Archimago: el nuevo reemplaza al anterior.
	local anterior = pozos[c]
	if anterior then
		anterior.Hasta = 0
	end
	local registro: Pozo = { Centro = centro, Radio = radio, Hasta = ahora() + cfg.Duracion, Duenio = c }
	pozos[c] = registro
	ZonasCombate.Crear({
		Duenio = c,
		Centro = centro,
		Radio = radio,
		Duracion = cfg.Duracion,
		Intervalo = 1,
		Nombre = hab.Id,
		Color = colorDe(hab),
		AlPulso = function(_enemigos, zona)
			if not vigente(c, gen) or registro.Hasta <= ahora() then
				zona.Hasta = 0
				if pozos[c] == registro then
					pozos[c] = nil
				end
				return
			end
			-- Solo el maná PROPIO, y solo dentro de la runa.
			if (c.Raiz.Position - centro).Magnitude <= radio then
				CombatManager.RestaurarMana(c, c.Stats.ManaMax * cfg.PorcentajePorSegundo / 100)
			end
		end,
	})
end

-- ¿`o` está dentro del pozo de un Archimago de su Party (o del propio)?
local function enPozo(o: Combatiente): boolean
	local po = o.Player
	if not po then
		return false
	end
	local t = ahora()
	for duenio, p in pozos do
		if p.Hasta > t and CombatManager.EstaVivo(duenio) and (o.Raiz.Position - p.Centro).Magnitude <= p.Radio then
			if duenio == o then
				return true
			end
			local dp = duenio.Player
			if dp and CombatManager.MismaInstancia(duenio, o) then
				for _, m in GrupoManager.MiembrosDe(dp) do
					if m == po then
						return true
					end
				end
			end
		end
	end
	return false
end

------------------------------------------------------------------------
-- Zonas (010, 017, 022) y meteoritos (009, 028)
------------------------------------------------------------------------

local function zonaArchimago(
	c: Combatiente,
	hab: Habilidad,
	centro: Vector3,
	radio: number,
	duracion: number,
	intervalo: number,
	maxObjetivos: number,
	alObjetivo: (o: Combatiente, pulso: number) -> ()
)
	local gen = generacion(c)
	local impactos: { [any]: number } = {}
	local pulso = 0
	ZonasCombate.Crear({
		Duenio = c,
		Centro = centro,
		Radio = radio,
		Duracion = duracion,
		Intervalo = intervalo,
		Nombre = hab.Id,
		Color = colorDe(hab),
		AlPulso = function(enemigos: { Combatiente }, zona)
			if not vigente(c, gen) then
				zona.Hasta = 0
				return
			end
			pulso += 1
			local candidatos: { ReglasElementales.Candidato } = {}
			local ojo = centro + Vector3.new(0, 1.5, 0)
			for _, o in enemigos do
				table.insert(candidatos, {
					Clave = o,
					Posicion = o.Raiz.Position,
					Valido = CombatManager.PuedeImpactar(c, o) and visible(ojo, o.Raiz.Position),
				})
			end
			-- Tope por pulso; ningún objetivo recibe más pulsos de los que dura.
			local maxPulsos = math.ceil(duracion / intervalo) + 1
			for _, cand in ReglasElementales.ObjetivosPulso(centro, candidatos, maxObjetivos, impactos, maxPulsos) do
				alObjetivo(cand.Clave :: Combatiente, pulso)
			end
		end,
	})
end

local function ventisca(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local v = B.Ventisca
	local centro = centroDe(c, hab, objetivo, apunte)
	local frio: { [Combatiente]: number } = {}
	local congelados: { [Combatiente]: boolean } = {}
	zonaArchimago(
		c,
		hab,
		centro,
		math.max(CombatManager.RadioDe(c, hab), 1),
		v.Duracion,
		v.Intervalo,
		v.MaxObjetivos,
		function(o)
			golpear(c, o, {
				danio(v.Base, v.Factor, "Hielo"),
				{ Tipo = "Ralentizar", Porcentaje = v.Lentitud, Duracion = v.Intervalo + 0.5 } :: Efecto,
			}, hab)
			-- Frío acumulado: congela UNA vez por objetivo y por ventisca.
			local nivel, congela = ReglasArchimago.SumarFrio(frio[o] or 0, v.Umbral, congelados[o] == true)
			frio[o] = nivel
			if congela then
				congelados[o] = true
				golpear(c, o, { { Tipo = "Aturdir", Duracion = v.Congelar, Elemento = "Hielo" } :: Efecto }, hab)
			end
		end
	)
end

local function tormenta(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local t = B.Tormenta
	local centro = centroDe(c, hab, objetivo, apunte)
	zonaArchimago(
		c,
		hab,
		centro,
		math.max(CombatManager.RadioDe(c, hab), 1),
		t.Duracion,
		t.Intervalo,
		t.MaxObjetivos,
		function(o)
			golpear(c, o, { danio(t.Base, t.Factor, "Fuego"), quemadura(t.Quemadura) }, hab)
		end
	)
end

local function singularidad(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local s = B.Singularidad
	local centro = centroDe(c, hab, objetivo, apunte)
	zonaArchimago(c, hab, centro, math.max(CombatManager.RadioDe(c, hab), 1), s.Duracion, s.Intervalo, 12, function(o)
		CombatManager.AgresionPvP(c, o)
		-- Atrae (nunca a través de paredes; los jefes no se mueven).
		if not CombatManager.Desplazable(o) or CombatManager.ResultadoControl(o, "Empujar") ~= "Aplicable" then
			return
		end
		local destino = ReglasElementales.Arrastre(o.Raiz.Position, centro, s.Paso, 2)
		if destino and primeraPared(o.Raiz.Position, destino, { o.Modelo }) == nil then
			local cf = Desplazamiento.LugarSeguro(o, o.Raiz.Position, destino, centro, nil)
			if cf then
				Desplazamiento.Mover(o, cf)
			end
		end
	end)
end

-- Un meteorito: aviso en el suelo, caída y explosión decidida por el
-- servidor al llegar (dueño vigente, enemigos golpeables y visibles).
local function meteorito(
	c: Combatiente,
	hab: Habilidad,
	centro: Vector3,
	radio: number,
	aviso: number,
	efectos: { Efecto },
	gen: number?
)
	local zonaAviso = ZonasCombate.Crear({
		Duenio = c,
		Centro = centro,
		Radio = radio,
		Duracion = aviso,
		Intervalo = aviso,
		Nombre = "AvisoMeteorito",
		Color = Color3.fromRGB(255, 60, 40),
		AlPulso = function() end,
	})
	local roca = pieza(
		"Meteorito",
		CFrame.new(centro + Vector3.new(0, 60, 0)),
		Vector3.one * math.clamp(radio * 0.7, 3, 8),
		colorDe(hab),
		Enum.PartType.Ball,
		aviso + 0.2,
		hab.Id
	)
	task.spawn(function()
		local pasos = 10
		for i = 1, pasos do
			task.wait(aviso / pasos)
			if roca.Parent then
				roca.CFrame = CFrame.new(centro + Vector3.new(0, 60 * (1 - i / pasos), 0))
			end
		end
		zonaAviso.Hasta = 0
		if not vigente(c, gen) then
			return
		end
		for _, o in enemigosValidos(c, centro, radio) do
			golpear(c, o, efectos, hab)
		end
		pieza("Impacto", CFrame.new(centro), Vector3.one * radio * 2, colorDe(hab), Enum.PartType.Ball, 0.4, hab.Id)
	end)
end

local function meteoritoSimple(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local m = B.Meteorito
	local centro = centroDe(c, hab, objetivo, apunte)
	meteorito(
		c,
		hab,
		centro,
		math.max(CombatManager.RadioDe(c, hab), 1),
		m.Aviso,
		{ danio(m.Base, m.Factor, "Fuego") },
		generacion(c)
	)
end

local function cataclismo(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local k = B.Cataclismo
	local centro = centroDe(c, hab, objetivo, apunte)
	local gen = generacion(c)
	local area = math.max(CombatManager.RadioDe(c, hab), 1)
	-- Exactamente `Cantidad` posiciones, elegidas por el servidor dentro del área.
	local posiciones = ReglasArchimago.PosicionesCataclismo(centro, area, k.Cantidad, math.random() * math.pi * 2)
	for i, pos in posiciones do
		task.delay((i - 1) * k.Intervalo, function()
			if not vigente(c, gen) then
				return
			end
			local suelo = ZonasCombate.AlSuelo(pos, { c.Modelo })
			if primeraPared(centro + Vector3.new(0, 2, 0), suelo + Vector3.new(0, 2, 0), { c.Modelo }) then
				return -- esa posición quedó detrás de una pared: no cae ahí
			end
			meteorito(c, hab, suelo, k.Radio, k.Aviso, { danio(k.Base, k.Factor, "Fuego") }, gen)
		end)
	end
end

------------------------------------------------------------------------
-- Controles a un objetivo (013, 018)
------------------------------------------------------------------------

local function polimorfia(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	if not objetivo then
		return
	end
	local d = B.Polimorfia.Duracion
	golpear(c, objetivo, { { Tipo = "Aturdir", Duracion = d } :: Efecto }, hab)
	-- Solo si el control entró (inmunes, fases y resistencias del motor).
	local t = ahora()
	if objetivo.AturdidoHasta <= t + 0.05 then
		return
	end
	local hasta = objetivo.AturdidoHasta
	local registro: Poli = { Hasta = hasta, Fuente = c }
	polimorfias[objetivo] = registro
	objetivo.Modelo:SetAttribute("Polimorfia", hasta)
	CombatManager.PublicarEfectos(objetivo)
	task.delay(hasta - t + 0.05, function()
		if polimorfias[objetivo] == registro then
			polimorfias[objetivo] = nil
			if objetivo.Modelo.Parent then
				objetivo.Modelo:SetAttribute("Polimorfia", nil)
			end
		end
	end)
end

-- Se rompe con daño REAL (vida perdida > 0): una absorción o una inmunidad no
-- la rompen. Limpieza idempotente.
local function romperPolimorfia(o: Combatiente)
	local p = polimorfias[o]
	if not p then
		return
	end
	polimorfias[o] = nil
	if o.Modelo.Parent then
		o.Modelo:SetAttribute("Polimorfia", nil)
	end
	CombatManager.QuitarAturdimiento(o)
	CombatManager.EmitirVisual(o.Raiz.Position, "Estado", o.Modelo, "Polimorfia rota")
end

local function prision(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	if not objetivo then
		return
	end
	golpear(c, objetivo, { { Tipo = "Aturdir", Duracion = B.Prision.Duracion, Elemento = "Hielo" } :: Efecto }, hab)
	local t = ahora()
	if objetivo.AturdidoHasta > t + 0.05 then
		local hasta = objetivo.AturdidoHasta
		objetivo.Modelo:SetAttribute("PrisionHielo", hasta)
		task.delay(hasta - t + 0.05, function()
			if objetivo.Modelo.Parent and objetivo.Modelo:GetAttribute("PrisionHielo") == hasta then
				objetivo.Modelo:SetAttribute("PrisionHielo", nil)
			end
		end)
	end
end

------------------------------------------------------------------------
-- Estados propios (012, 014, 019, 023, 024, 025, 029)
------------------------------------------------------------------------

local function estado(tabla: { [Combatiente]: number }, c: Combatiente, duracion: number, nombre: string)
	-- Renovar no suma: vale el vencimiento más tarde.
	tabla[c] = math.max(tabla[c] or 0, ahora() + duracion)
	CombatManager.Anunciar(c, nombre)
	CombatManager.PublicarEfectos(c)
end

local function activo(tabla: { [Combatiente]: number }, c: Combatiente): boolean
	local h = tabla[c]
	return h ~= nil and h > ahora()
end

local function avatar(c: Combatiente, _hab: Habilidad)
	local a = B.Avatar
	local hasta = ahora() + a.Duracion
	avatares[c] = hasta
	local player = c.Player
	-- Maná máximo ×2 sin rellenar: el motor conserva el maná absoluto al
	-- cambiar el factor (modificador ManaMaxima).
	if player then
		CombatManager.RecalcularJugador(player)
	end
	CombatManager.Anunciar(c, "Avatar del Archimago")
	CombatManager.PublicarEfectos(c)
	task.delay(a.Duracion + 0.05, function()
		if avatares[c] == hasta then
			avatares[c] = nil
			if player and player.Parent and CombatManager.DeJugador(player) == c then
				CombatManager.RecalcularJugador(player)
			end
			CombatManager.PublicarEfectos(c)
		end
	end)
end

local function sobrecarga(c: Combatiente, _hab: Habilidad)
	sobrecargas[c] = { Hasta = ahora() + B.Sobrecarga.Duracion, Usados = 0, Recientes = {} }
	CombatManager.Anunciar(c, "Sobrecarga de Rayo")
	CombatManager.PublicarEfectos(c)
end

local function invisibilidad(c: Combatiente, _hab: Habilidad)
	local i = B.Invisibilidad
	CombatManager.EntrarSigilo(c, i.Duracion, { Modo = "Arcana", AmenazaJefe = i.AmenazaJefe })
end

local function invulnerabilidad(c: Combatiente, _hab: Habilidad)
	local d = B.Invulnerabilidad.Duracion
	invulnerables[c] = ahora() + d
	-- Control: la inmunidad común del motor (sin acortar una más larga).
	if c.InmuneControlHasta < ahora() + d then
		CombatManager.OtorgarEstado(c, "InmuneControl", d)
	end
	CombatManager.Anunciar(c, "Barrera de Invulnerabilidad")
	CombatManager.PublicarEfectos(c)
end

------------------------------------------------------------------------
-- Buffs de grupo (027, 030)
------------------------------------------------------------------------

local function dominio(c: Combatiente, hab: Habilidad)
	local d = B.Dominio
	local radio = math.max(CombatManager.RadioDe(c, hab), 1)
	local factorAtaque = 1 / (1 + d.Ataque / 100) -- +50 % de velocidad = tiempos / 1,5
	local t = ahora()
	for _, o in partyEn(c, c.Raiz.Position, radio) do
		-- Sin multiplicar con otra aceleración más fuerte que ya tenga.
		local acel = o.AceleracionAtaque
		if not (acel and acel.Hasta > t and acel.Factor <= factorAtaque) then
			CombatManager.AcelerarAtaques(o, factorAtaque, d.Duracion)
		end
		CombatManager.AcelerarCasteo(o, "DominioTemporal", d.Casteo, d.Duracion)
		CombatManager.AplicarFactorVelocidad(o, "DominioTemporal", 1 + d.Movimiento / 100, d.Duracion)
		CombatManager.EmitirVisual(o.Raiz.Position, "Estado", o.Modelo, "Dominio Temporal")
	end
end

local function legado(c: Combatiente, hab: Habilidad)
	local l = B.Legado
	local radio = math.max(CombatManager.RadioDe(c, hab), 1)
	local hasta = ahora() + l.Duracion
	for _, o in partyEn(c, c.Raiz.Position, radio) do
		-- Solo Archimagos (el emisor siempre lo es): nunca otra profesión.
		if esArchimago(o) then
			legados[o] = math.max(legados[o] or 0, hasta)
			CombatManager.Anunciar(o, "El Legado del Primer Hechicero")
			CombatManager.PublicarEfectos(o)
		end
	end
end

------------------------------------------------------------------------
-- Apocalipsis (026)
------------------------------------------------------------------------

local function apocalipsis(c: Combatiente, hab: Habilidad)
	local a = B.Apocalipsis
	local centro = c.Raiz.Position
	local radio = math.max(CombatManager.RadioDe(c, hab), 1)
	-- UN presupuesto (Base + Factor·Poder) repartido entre los tres
	-- elementos; cada parte se mitiga con su propia resistencia.
	local efectos: { Efecto } = {}
	for _, parte in ReglasArchimago.RepartoApocalipsis(a.Reparto) do
		table.insert(efectos, danio(a.Base * parte.Fraccion, a.Factor * parte.Fraccion, parte.Elemento :: any))
	end
	for _, o in masCercanos(enemigosValidos(c, centro, radio), centro, a.MaxObjetivos) do
		golpear(c, o, efectos, hab)
	end
end

------------------------------------------------------------------------
-- Elemental de Fuego (021)
------------------------------------------------------------------------

local carpetaInv: Folder? = nil
local function carpetaInvocaciones(): Folder
	local f = carpetaInv
	if f and f.Parent then
		return f
	end
	local nueva = Instance.new("Folder")
	nueva.Name = "InvocacionesArchimago"
	nueva:SetAttribute("Temporal", true)
	nueva.Parent = Workspace
	carpetaInv = nueva
	return nueva
end

local function modeloElemental(cf: CFrame): Model
	local m = Instance.new("Model")
	m.Name = "Elemental de Fuego"
	local nucleo = Instance.new("Part")
	nucleo.Name = "HumanoidRootPart"
	nucleo.Size = Vector3.new(2, 4, 2)
	nucleo.Transparency = 1
	nucleo.Anchored = true
	nucleo.CanCollide = false
	nucleo.CFrame = cf
	nucleo.Parent = m
	local cuerpo = Instance.new("Part")
	cuerpo.Name = "Torso"
	cuerpo.Shape = Enum.PartType.Ball
	cuerpo.Size = Vector3.one * 2.6
	cuerpo.Color = Color3.fromRGB(255, 110, 30)
	cuerpo.Material = Enum.Material.Neon
	cuerpo.Anchored = true
	cuerpo.CanCollide = false
	cuerpo.CFrame = cf
	cuerpo.Parent = m
	local cabeza = Instance.new("Part")
	cabeza.Name = "Head"
	cabeza.Shape = Enum.PartType.Ball
	cabeza.Size = Vector3.one * 1.4
	cabeza.Color = Color3.fromRGB(255, 200, 80)
	cabeza.Material = Enum.Material.Neon
	cabeza.Anchored = true
	cabeza.CanCollide = false
	cabeza.CFrame = cf * CFrame.new(0, 1.9, 0)
	cabeza.Parent = m
	local h = Instance.new("Humanoid")
	h.RequiresNeck = false
	h.BreakJointsOnDeath = false
	h.Parent = m
	m.PrimaryPart = nucleo
	m:SetAttribute("ElementalArchimago", true)
	m:SetAttribute("Habilidad", "ARCHIMAGO_021")
	return m
end

local function quitarElemental(player: Player)
	local e = elementales[player]
	if not e then
		return
	end
	elementales[player] = nil
	CombatManager.QuitarInvocacion(e.Entidad)
end

local function posicionElemental(duenio: Combatiente): CFrame
	local r = duenio.Raiz.CFrame
	return r * CFrame.new(B.Elemental.Distancia, 1, 1.5)
end

local function elemental(c: Combatiente, _hab: Habilidad)
	local player = c.Player
	local gen = generacion(c)
	if not player or not gen then
		return
	end
	quitarElemental(player) -- uno a la vez: el nuevo reemplaza al anterior
	local cfg = B.Elemental
	local modelo = modeloElemental(posicionElemental(c))
	modelo.Parent = carpetaInvocaciones()
	local stats = table.clone(c.Stats)
	stats.VidaMax = math.max(1, math.floor(c.Humanoid.MaxHealth * cfg.Vida))
	stats.ManaMax = 0
	stats.RoboVida = 0
	local entidad = CombatManager.RegistrarInvocacion(c, modelo, "Elemental de Fuego", stats)
	if not entidad then
		modelo:Destroy()
		return
	end
	elementales[player] = {
		Duenio = c,
		Entidad = entidad,
		Hasta = ahora() + cfg.Duracion,
		Gen = gen,
		ProximoAtaque = ahora() + 0.5,
	}
end

-- Un paso de todos los elementales: siguen al dueño y atacan al enemigo más
-- cercano a su alcance (validado por el motor en cada ataque).
local function pasoElementales()
	local t = ahora()
	for player, e in elementales do
		if t >= e.Hasta or not vigente(e.Duenio, e.Gen) or not CombatManager.EstaVivo(e.Entidad) then
			quitarElemental(player)
			continue
		end
		local cf = posicionElemental(e.Duenio)
		e.Entidad.Raiz.CFrame = cf
		for _, nombre in { "Torso", "Head" } do
			local p = e.Entidad.Modelo:FindFirstChild(nombre)
			if p and p:IsA("BasePart") then
				p.CFrame = if nombre == "Head" then cf * CFrame.new(0, 1.9, 0) else cf
			end
		end
		if t >= e.ProximoAtaque then
			local cfg = B.Elemental
			local lista = enemigosValidos(e.Duenio, cf.Position, cfg.Alcance)
			local objetivo = masCercanos(lista, cf.Position, 1)[1]
			if objetivo then
				e.ProximoAtaque = t + cfg.Intervalo
				if
					CombatManager.AutoataqueInvocacion(
						e.Entidad,
						objetivo,
						"Magico",
						cfg.Base,
						"Poder",
						cfg.Factor,
						cfg.Alcance
					)
				then
					CombatManager.EmitirVisual(
						cf.Position,
						"Accion",
						e.Entidad.Modelo,
						"ARCHIMAGO_021_Ataque",
						{ Objetivo = objetivo.Modelo }
					)
				end
			else
				e.ProximoAtaque = t + 0.4
			end
		end
	end
end

------------------------------------------------------------------------
-- Reacciones a golpes (012, 013, 019, 024)
------------------------------------------------------------------------

local function alImpacto(imp: CombatManager.Impacto)
	local o = imp.Objetivo
	local f = imp.Fuente
	-- Polimorfia: se rompe con vida perdida de verdad (también un tick).
	if imp.AHp > 0 and polimorfias[o] then
		romperPolimorfia(o)
	end
	if not f or f == o or imp.Periodico or imp.Reflejo then
		return
	end
	local t = ahora()
	-- Espejo: 40 % de la vida que de verdad sacó un golpe directo, al atacante.
	if imp.AHp > 0 and activo(espejos, o) and CombatManager.EstaVivo(o) and CombatManager.PuedeImpactar(o, f) then
		local devuelto = ReglasArchimago.Reflejo(imp.AHp, B.Espejo.Porcentaje)
		if devuelto >= 1 then
			CombatManager.DanioDirecto(o, f, devuelto, imp.Escuela, false, { Reflejo = true })
		end
	end
	-- Escudo de Llamas: quema a quien te pega cuerpo a cuerpo (con ritmo).
	if activo(llamas, o) and CombatManager.EstaVivo(o) and CombatManager.EstaVivo(f) then
		local cfg = B.EscudoLlamas
		local cerca = (f.Raiz.Position - o.Raiz.Position).Magnitude <= cfg.AlcanceCuerpoACuerpo
		local porAtacante = ultimaQuemadura[o]
		if not porAtacante then
			porAtacante = debil()
			ultimaQuemadura[o] = porAtacante
		end
		local listaQ = porAtacante :: { [Combatiente]: number }
		if cerca and t >= (listaQ[f] or 0) + cfg.Intervalo and CombatManager.PuedeImpactar(o, f) then
			listaQ[f] = t
			CombatManager.AplicarEfecto(o, f, quemadura(cfg.Quemadura), "ARCHIMAGO_012")
		end
	end
end

local HAB_SOBRECARGA: Habilidad? = nil
local function alGolpe(
	fuente: Combatiente,
	objetivo: Combatiente,
	hab: Habilidad?,
	resultado: CombatManager.ResultadoGolpe
)
	local s = sobrecargas[fuente]
	if not s or s.Hasta <= ahora() or not hab or not resultado.Impacto or resultado.Danio <= 0 then
		return
	end
	-- El rayo secundario no vuelve a disparar la sobrecarga.
	if hab.Id == "ARCHIMAGO_019" or not ReglasArchimago.EsElectrico(hab) then
		return
	end
	local cfg = B.Sobrecarga
	local t = ahora()
	if not ReglasArchimago.ProcPermitido(s.Recientes, s.Usados, t, cfg.PorSegundo, cfg.PorCast) then
		return
	end
	local candidatos: { Combatiente } = {}
	for _, o in enemigosValidos(fuente, objetivo.Raiz.Position, cfg.Radio) do
		if o ~= objetivo then
			table.insert(candidatos, o)
		end
	end
	local otro = masCercanos(candidatos, objetivo.Raiz.Position, 1)[1]
	local h = HAB_SOBRECARGA
	if not otro or not h then
		return
	end
	s.Usados += 1
	table.insert(s.Recientes, t)
	rayo(objetivo.Raiz.Position, otro.Raiz.Position, h, 0.3)
	golpear(fuente, otro, { danio(cfg.Base, cfg.Factor, "Electrico") }, h)
end

------------------------------------------------------------------------
-- Limpieza
------------------------------------------------------------------------

function ArchimagoManager.Limpiar(player: Player)
	quitarElemental(player)
	local c = CombatManager.DeJugador(player)
	if not c then
		return
	end
	local teniaAvatar = avatares[c] ~= nil
	for _, tabla in
		{ barreras, llamas, espejos, avatares, claridades, legados, invulnerables, sobrecargas, puntos, destinos } :: { any }
	do
		tabla[c] = nil
	end
	local p = pozos[c]
	if p then
		p.Hasta = 0
		pozos[c] = nil
	end
	if teniaAvatar and player.Parent then
		CombatManager.RecalcularJugador(player)
	end
end

------------------------------------------------------------------------
-- Init
------------------------------------------------------------------------

local function sinObjetivo(fn: (Combatiente, Habilidad) -> ()): CombatManager.Especial
	return {
		Hacer = function(c, hab)
			fn(c, hab)
		end,
	}
end

local function conObjetivo(fn: (Combatiente, Habilidad, Combatiente?) -> ()): CombatManager.Especial
	return {
		Hacer = function(c, hab, objetivo)
			fn(c, hab, objetivo)
		end,
	}
end

local function enSuelo(fn: (Combatiente, Habilidad, Combatiente?, Vector3?) -> ()): CombatManager.Especial
	return {
		Puede = function(c, hab, _objetivo, apunte)
			guardarPunto(c, hab, apunte)
			return nil
		end,
		Hacer = fn,
	}
end

function ArchimagoManager.Init()
	assert(not iniciado, "ArchimagoManager.Init() se llamó dos veces")
	iniciado = true

	for _, h in ArchimagoConfig.Habilidades do
		if h.Id == "ARCHIMAGO_019" then
			HAB_SOBRECARGA = h
		end
	end

	CombatManager.RegistrarEspecial("AR_Proyectil", conObjetivo(proyectil))
	CombatManager.RegistrarEspecial("AR_Cadena", conObjetivo(cadena))
	CombatManager.RegistrarEspecial("AR_Barrera", sinObjetivo(barrera))
	CombatManager.RegistrarEspecial("AR_Blink", {
		Puede = function(c, _hab, _objetivo, apunte)
			local cf, motivo = destinoBlink(c, apunte)
			if cf then
				destinos[c] = cf
			end
			return motivo
		end,
		Hacer = function(c, hab, _objetivo, apunte)
			blink(c, hab, apunte)
		end,
	})
	CombatManager.RegistrarEspecial("AR_Nova", sinObjetivo(nova))
	CombatManager.RegistrarEspecial("AR_Misiles", conObjetivo(misiles))
	CombatManager.RegistrarEspecial("AR_Meditacion", sinObjetivo(meditacion))
	CombatManager.RegistrarEspecial("AR_Meteorito", enSuelo(meteoritoSimple))
	CombatManager.RegistrarEspecial("AR_Ventisca", enSuelo(ventisca))
	CombatManager.RegistrarEspecial(
		"AR_EscudoLlamas",
		sinObjetivo(function(c)
			estado(llamas, c, B.EscudoLlamas.Duracion, "Escudo de Llamas")
		end)
	)
	CombatManager.RegistrarEspecial("AR_Polimorfia", {
		Puede = function(_c, _hab, objetivo)
			if objetivo and CombatManager.EsJefe(objetivo) then
				return "Los jefes son inmunes a la Polimorfia."
			end
			return nil
		end,
		Hacer = function(c, hab, objetivo)
			polimorfia(c, hab, objetivo)
		end,
	})
	CombatManager.RegistrarEspecial("AR_Invisibilidad", sinObjetivo(invisibilidad))
	CombatManager.RegistrarEspecial("AR_Pozo", enSuelo(pozo))
	CombatManager.RegistrarEspecial("AR_Onda", sinObjetivo(onda))
	CombatManager.RegistrarEspecial("AR_Tormenta", enSuelo(tormenta))
	CombatManager.RegistrarEspecial("AR_Prision", conObjetivo(prision))
	CombatManager.RegistrarEspecial("AR_Sobrecarga", sinObjetivo(sobrecarga))
	CombatManager.RegistrarEspecial("AR_Cono", {
		Hacer = function(c, hab, _objetivo, apunte)
			cono(c, hab, apunte)
		end,
	})
	CombatManager.RegistrarEspecial("AR_Elemental", sinObjetivo(elemental))
	CombatManager.RegistrarEspecial("AR_Singularidad", enSuelo(singularidad))
	CombatManager.RegistrarEspecial(
		"AR_Claridad",
		sinObjetivo(function(c)
			estado(claridades, c, B.Claridad.Duracion, "Claridad Mental Suprema")
		end)
	)
	CombatManager.RegistrarEspecial(
		"AR_Espejo",
		sinObjetivo(function(c)
			estado(espejos, c, B.Espejo.Duracion, "Aura de Escudo Espejo")
		end)
	)
	CombatManager.RegistrarEspecial("AR_Avatar", sinObjetivo(avatar))
	CombatManager.RegistrarEspecial("AR_Apocalipsis", sinObjetivo(apocalipsis))
	CombatManager.RegistrarEspecial("AR_Dominio", sinObjetivo(dominio))
	CombatManager.RegistrarEspecial("AR_Cataclismo", enSuelo(cataclismo))
	CombatManager.RegistrarEspecial("AR_Invulnerabilidad", {
		Puede = function(c)
			if activo(invulnerables, c) then
				return "Ya estás protegido."
			end
			return nil
		end,
		Hacer = function(c, hab)
			invulnerabilidad(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("AR_Legado", sinObjetivo(legado))

	-- Avatar: +75 % a los golpes de fuego, hielo y electricidad del Archimago,
	-- una vez por golpe (no toca el arcano ni los de otras clases).
	CombatManager.RegistrarModificadorGolpe(function(fuente, _objetivo, hab)
		if activo(avatares, fuente) and ReglasArchimago.EsElemental(hab) then
			return B.Avatar.FactorDanio, false
		end
		return 1, false
	end)

	CombatManager.RegistrarModificadores({
		Absorber = function(o: Combatiente, escuela: any, cantidad: number): number
			return absorberBarrera(o, escuela, cantidad)
		end,
		Recibido = function(o: Combatiente, escuela: any): number
			if escuela == "Magico" and activo(llamas, o) then
				return 1 - B.EscudoLlamas.ReduccionMagica / 100
			end
			return 1
		end,
		Invulnerable = function(o: Combatiente): boolean
			return activo(invulnerables, o)
		end,
		ManaMaxima = function(c: Combatiente): number
			return if activo(avatares, c) then B.Avatar.FactorMana else 1
		end,
		Costo = function(c: Combatiente, hab: Habilidad): number
			return if activo(avatares, c) and esHechizo(hab) then B.Avatar.FactorCosto else 1
		end,
		CostoCero = function(c: Combatiente, hab: Habilidad): boolean
			return activo(legados, c) and esHechizo(hab)
		end,
		Instantaneo = function(c: Combatiente, hab: Habilidad): boolean
			return (activo(claridades, c) or activo(legados, c)) and esHechizo(hab)
		end,
		Recarga = function(c: Combatiente, hab: Habilidad): number
			-- Pozo: −10 % a la recarga de los hechizos básicos (no exactos), con
			-- piso; no la meditación. Se decide al empezar la recarga.
			if hab.RecargaExacta or (hab.Categoria or 1) ~= 1 or hab.Id == "ARCHIMAGO_008" then
				return 1
			end
			if next(pozos) == nil or not enPozo(c) then
				return 1
			end
			local p = B.Pozo
			return ReglasArchimago.FactorRecargaPozo(hab.Cooldown, p.ReduccionRecarga, p.PisoRecarga)
		end,
		Efectos = function(c: Combatiente): { { Nombre: string, Hasta: number, Bueno: boolean } }
			local salida = {}
			local t = ahora()
			local function sumar(tabla: { [Combatiente]: number }, nombre: string)
				local h = tabla[c]
				if h and h > t then
					table.insert(salida, { Nombre = nombre, Hasta = h, Bueno = true })
				end
			end
			local b = barreras[c]
			if b and b.Hasta > t then
				table.insert(salida, { Nombre = "Barrera Arcana", Hasta = b.Hasta, Bueno = true })
			end
			sumar(llamas, "Escudo de Llamas")
			sumar(espejos, "Escudo Espejo")
			sumar(avatares, "Avatar del Archimago")
			sumar(claridades, "Claridad Mental")
			sumar(legados, "Legado del Hechicero")
			sumar(invulnerables, "Invulnerable")
			local s = sobrecargas[c]
			if s and s.Hasta > t then
				table.insert(salida, { Nombre = "Sobrecarga de Rayo", Hasta = s.Hasta, Bueno = true })
			end
			local p = polimorfias[c]
			if p and p.Hasta > t then
				table.insert(salida, { Nombre = "Polimorfia", Hasta = p.Hasta, Bueno = false })
			end
			return salida
		end,
	})

	CombatManager.ImpactoResuelto:Connect(alImpacto)
	CombatManager.GolpeResuelto:Connect(alGolpe)

	local acumulado = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acumulado += dt
		if acumulado < 0.1 then
			return
		end
		acumulado = 0
		if next(elementales) ~= nil then
			xpcall(pasoElementales, function(err: any)
				warn(`[Archimago] elementales: {err}`)
			end)
		end
	end)

	CombatManager.RegistrarCambioClase(function(player: Player)
		ArchimagoManager.Limpiar(player)
	end)
	CombatManager.Murio:Connect(function(c: Combatiente)
		local player = c.Player
		if player then
			ArchimagoManager.Limpiar(player)
		end
		-- Si murió un elemental, se da de baja su registro.
		for p, e in elementales do
			if e.Entidad == c then
				quitarElemental(p)
			end
		end
		polimorfias[c] = nil
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		ArchimagoManager.Limpiar(player)
	end)
end

return ArchimagoManager
