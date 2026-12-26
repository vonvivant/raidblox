--!strict
-- MagoElementalManager: las mecánicas propias del Mago Elemental
-- (docs/mago-elemental.md). Las habilidades con `Handler = "Motor"` las
-- resuelve CombatManager con sus efectos; acá están los manejadores `ME_*`
-- (RegistrarEspecial) y los modificadores de golpe y de cura del elemento.
--
-- Reglas que valen para todos los manejadores:
--   * Nada toca la vida a mano: daño, cura, escudos y estados van por el
--     motor (AplicarEfecto, Curar, DarEscudo, DanioDirecto), con sus
--     inmunidades, escudos, jefes, PvP e instancias.
--   * La autorización por elemento ya la hizo el motor antes de cobrar
--     (ReglasElementales.Autoriza). Lo que sigue actuando después de lanzar
--     (zonas, sombras, el meteorito, la ola, el muro) guarda la GENERACIÓN de
--     la consagración y se corta si cambió: un elemento viejo no hace daño
--     nuevo. Lo ya aplicado por un hechizo completado (un daño en el tiempo)
--     termina solo, como cualquier efecto del motor.
--   * Presupuestos: zonas, sombras y muros por Mago (Balance), objetivos por
--     pulso, saltos de cadena, dosis de veneno. Todo se limpia al morir,
--     salir, cambiar de elemento o de clase.
--   * Aliados: el propio Mago y su Party elegible (ReglasBardo.Receptores, la
--     misma regla pura que los cantos del Bardo): vivos, aliados, de la misma
--     instancia, en radio, a su altura y con visión. Sin afinidad de clase,
--     raza, arma ni rol.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local HabilidadTipos = require(ReplicatedStorage.Configs.HabilidadTipos)
local MagoElementalConfig = require(ReplicatedStorage.Configs.MagoElementalConfig)
local Geometria = require(ReplicatedStorage.Modules.Geometria)
local ReglasBardo = require(ReplicatedStorage.Modules.ReglasBardo)
local ReglasElementales = require(ReplicatedStorage.Modules.ReglasElementales)
local CombatManager = require(script.Parent.CombatManager)
local ZonasCombate = require(script.Parent.ZonasCombate)
local Desplazamiento = require(script.Parent.Desplazamiento)
local DataManager = require(script.Parent.Parent.DataManager)
local GrupoManager = require(script.Parent.Parent.GrupoManager)
local CerradurasManager = require(script.Parent.Parent.Mecanismos.CerradurasManager)

type Combatiente = CombatManager.Combatiente
type Habilidad = HabilidadTipos.Habilidad
type Efecto = HabilidadTipos.Efecto
type Ficha = MagoElementalConfig.Ficha
type ParamZona = MagoElementalConfig.ParamZona

local B = MagoElementalConfig.Balance
local Fichas = MagoElementalConfig.Fichas
local CLASE = MagoElementalConfig.ClaseId
-- Prefijo de las auras de consumibles propios (BuffManager): nunca se purifican.
local PREFIJO_CONSUMIBLE = "Buff_"

local MagoElementalManager = {}

local iniciado = false

-- Estado en sesión (claves débiles: un combatiente que se va no queda vivo acá).
type Marca = { Fuente: Combatiente, Hasta: number, Probabilidad: number }
local marcas: { [Combatiente]: { Marca } } = setmetatable({}, { __mode = "k" }) :: any
local conductivos: { [Combatiente]: { Hasta: number, Bono: number } } = setmetatable({}, { __mode = "k" }) :: any
local lazos: { [Combatiente]: { Hasta: number, Factor: number } } = setmetatable({}, { __mode = "k" }) :: any
local pactos: { [Combatiente]: { Hasta: number, Bono: number } } = setmetatable({}, { __mode = "k" }) :: any
-- Punto apuntado al empezar un casteo (el motor no lo pasa al terminar). Vale
-- solo para ESE casteo: vence con el tiempo de casteo más un margen.
local puntos: { [Combatiente]: { Id: string, Punto: Vector3, Hasta: number } } = setmetatable({}, { __mode = "k" }) :: any
-- Destino de un dash ya validado en `Puede` (mismo frame que `Hacer`).
local destinos: { [Combatiente]: CFrame } = setmetatable({}, { __mode = "k" }) :: any

-- Lo que sigue vivo después de lanzar, por jugador.
type Activo = { Zonas: { ZonasCombate.Zona }, Muros: { BasePart } }
local activos: { [Player]: Activo } = {}

local function activoDe(player: Player): Activo
	local a = activos[player]
	if not a then
		a = { Zonas = {}, Muros = {} }
		activos[player] = a
	end
	return a
end

------------------------------------------------------------------------
-- Utilidades
------------------------------------------------------------------------

local function ahora(): number
	return CombatManager.Ahora()
end

local function fichaDe(hab: Habilidad): Ficha?
	return Fichas[hab.Id]
end

local function colorDe(hab: Habilidad): Color3
	local info = if hab.ElementId then MagoElementalConfig.Elementos[hab.ElementId] else nil
	return if info then info.Color else Color3.fromRGB(200, 200, 220)
end

-- Generación de la consagración vigente del jugador dueño de `c` (nil si no
-- es un Mago Elemental con perfil).
local function generacionDe(c: Combatiente): number?
	local player = c.Player
	local datos = player and DataManager.GetData(player)
	if not datos or datos.Clase ~= CLASE then
		return nil
	end
	return DataManager.EstadoElemental(datos).Generacion
end

-- ¿Lo que `c` lanzó con la generación `gen` puede seguir actuando?
local function vigente(c: Combatiente, gen: number?): boolean
	if gen == nil or not CombatManager.EstaVivo(c) then
		return false
	end
	local player = c.Player
	if not player or player.Parent == nil then
		return false
	end
	return generacionDe(c) == gen
end

local paramsVision = RaycastParams.new()
paramsVision.FilterType = Enum.RaycastFilterType.Exclude
paramsVision.RespectCanCollide = true

-- Primera pieza de mundo (no de un personaje) entre dos puntos.
local function primeraPared(desde: Vector3, hacia: Vector3, excluir: { Instance }): RaycastResult?
	local lista = table.clone(excluir)
	local carpeta = Workspace:FindFirstChild("ZonasCombate")
	if carpeta then
		table.insert(lista, carpeta)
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

-- Enemigos que `c` puede golpear ahora cerca de `centro` (atacables, vivos,
-- visibles, de la misma instancia).
local function enemigosValidos(c: Combatiente, centro: Vector3, radio: number): { Combatiente }
	local salida: { Combatiente } = {}
	for _, o in CombatManager.EnemigosEnRadio(c, centro, radio) do
		if CombatManager.PuedeImpactar(c, o) then
			table.insert(salida, o)
		end
	end
	return salida
end

-- Aplica una lista de efectos a un enemigo, con la regla de bandos del PvP.
local function golpear(c: Combatiente, o: Combatiente, efectos: { Efecto }, hab: Habilidad, mult: number?)
	if not CombatManager.PuedeImpactar(c, o) then
		return
	end
	CombatManager.AgresionPvP(c, o)
	for _, e in efectos do
		local efecto = e
		local m = mult or 1
		if m ~= 1 and e.Tipo == "Danio" then
			local d: { [string]: any } = table.clone(e :: any)
			d.Base = (d.Base :: number) * m
			d.Factor = (d.Factor :: number) * m
			efecto = d :: any
		end
		CombatManager.AplicarEfecto(c, o, efecto, hab.Id, hab)
	end
end

-- El Mago y su Party elegible alrededor de `centro`. `exigirLanzadorEnRadio`:
-- en una zona, el propio Mago también tiene que estar adentro.
local function partyEn(c: Combatiente, centro: Vector3, radio: number, exigirLanzadorEnRadio: boolean): { Combatiente }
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
		sumar(o)
	end
	local lista = ReglasBardo.Receptores(candidatos, radio, B.AlturaParty) :: { Combatiente }
	if exigirLanzadorEnRadio then
		local salida: { Combatiente } = {}
		for _, o in lista do
			if o ~= c or (c.Raiz.Position - centro).Magnitude <= radio then
				table.insert(salida, o)
			end
		end
		return salida
	end
	return lista
end

local function escudoPara(
	c: Combatiente,
	o: Combatiente,
	e: { Base: number, Factor: number, Max: number, Duracion: number }
)
	local cantidad = ReglasElementales.Escudo(e.Base, e.Factor, c.Stats.Poder, e.Max)
	if cantidad > 0 and CombatManager.EstaVivo(o) then
		CombatManager.DarEscudo(o, cantidad, e.Duracion)
	end
end

-- Centro de una habilidad apuntada: el punto de la mira (o el guardado al
-- empezar ESE casteo), si no el objetivo, si no al frente. El punto viene
-- del cliente: se acota al alcance en el plano, a una altura razonable
-- respecto del Mago y se corta en la primera pared entre los ojos del Mago y
-- el punto (no se lanza una zona del otro lado de una pared ni en otra sala).
local function centroDe(
	c: Combatiente,
	hab: Habilidad,
	objetivo: Combatiente?,
	apunte: Vector3?,
	propio: boolean
): Vector3
	if propio then
		return ZonasCombate.AlSuelo(c.Raiz.Position, { c.Modelo })
	end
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
	local p = ReglasElementales.PuntoAcotado(origen, punto :: Vector3, alcance + B.ToleranciaPunto)
	p = Vector3.new(p.X, math.clamp(p.Y, origen.Y - B.AlturaParty, origen.Y + B.AlturaParty), p.Z)
	local ojos = origen + Vector3.new(0, 1.5, 0)
	local pared = primeraPared(ojos, p, { c.Modelo })
	if pared then
		local dir = p - ojos
		p = pared.Position - (if dir.Magnitude > 1e-3 then dir.Unit else Vector3.zero) * 1.5
	end
	return ZonasCombate.AlSuelo(p, { c.Modelo })
end

-- Pieza visual temporal del servidor (sin colisión ni consultas). Es un
-- placeholder procedural: no es el efecto visual final.
local carpeta: Folder? = nil
local function carpetaEfectos(): Folder
	local f = carpeta
	if f and f.Parent then
		return f
	end
	local nueva = Instance.new("Folder")
	nueva.Name = "EfectosElementales"
	nueva:SetAttribute("Temporal", true)
	nueva.Parent = Workspace
	carpeta = nueva
	return nueva
end

local function pieza(
	nombre: string,
	cf: CFrame,
	tam: Vector3,
	color: Color3,
	forma: Enum.PartType?,
	vida: number,
	padre: Instance?,
	habId: string?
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
	-- Para el cliente (VfxMagoElemental): de qué habilidad es la pieza, así la
	-- viste con el efecto de verdad. Se pone antes de emparentar para que
	-- llegue junto con la pieza.
	if habId then
		p:SetAttribute("Habilidad", habId)
	end
	p.Parent = padre or carpetaEfectos()
	if vida > 0 then
		task.delay(vida, function()
			if p.Parent then
				p:Destroy()
			end
		end)
	end
	return p
end

-- Rayo visual entre dos puntos.
local function rayo(desde: Vector3, hasta: Vector3, color: Color3, ancho: number, vida: number, habId: string?)
	local largo = (hasta - desde).Magnitude
	if largo < 0.1 then
		return
	end
	pieza(
		"Rayo",
		CFrame.lookAt((desde + hasta) / 2, hasta),
		Vector3.new(ancho, ancho, largo),
		color,
		nil,
		vida,
		nil,
		habId
	)
end

------------------------------------------------------------------------
-- Zonas (ME_Zona) y lo que las reutiliza (meteorito, sombras)
------------------------------------------------------------------------

local function registrarZona(c: Combatiente, z: ZonasCombate.Zona)
	local player = c.Player
	if not player then
		return
	end
	local a = activoDe(player)
	-- Fuera las que ya terminaron.
	for i = #a.Zonas, 1, -1 do
		local vieja = a.Zonas[i]
		if ahora() >= vieja.Hasta or vieja.Pieza == nil or vieja.Pieza.Parent == nil then
			table.remove(a.Zonas, i)
		end
	end
	-- Presupuesto: la más vieja termina para dejar lugar.
	while #a.Zonas >= B.MaxZonasPorMago do
		local vieja = table.remove(a.Zonas, 1)
		if vieja then
			vieja.Hasta = 0
		end
	end
	table.insert(a.Zonas, z)
end

local function crearZona(
	c: Combatiente,
	hab: Habilidad,
	zp: ParamZona,
	centro: Vector3,
	gen: number?,
	alPulsoExtra: ((enemigos: { Combatiente }, pulso: number, zona: ZonasCombate.Zona) -> ())?
): ZonasCombate.Zona
	local impactos: { [any]: number } = {}
	local pulso = 0
	local maxObjetivos = zp.MaxObjetivos or B.ObjetivosPorPulso
	local z = ZonasCombate.Crear({
		Duenio = c,
		Centro = centro,
		Radio = zp.Radio,
		Duracion = zp.Duracion,
		Intervalo = zp.Intervalo,
		Nombre = hab.Id,
		Color = colorDe(hab),
		Forma = zp.Forma,
		AlPulso = function(enemigos: { Combatiente }, zona: ZonasCombate.Zona)
			-- Generación: si se consagró a otro elemento (o cambió de clase),
			-- la zona del elemento anterior se corta y no hace nada más.
			if not vigente(c, gen) then
				zona.Hasta = 0
				return
			end
			local p = zona.Parametros
			if zp.Centro == "Propio" then
				p.Centro = ZonasCombate.AlSuelo(c.Raiz.Position, { c.Modelo })
				local pz = zona.Pieza
				if pz then
					pz.CFrame = if pz.Shape == Enum.PartType.Ball
						then CFrame.new(p.Centro)
						else CFrame.new(p.Centro + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
				end
			end
			pulso += 1
			-- Enemigos: los más cercanos al centro, con tope por pulso y por zona.
			local efectos = zp.EfectosEnemigos
			if efectos or zp.Arrastre or zp.AturdirCada or zp.InterrumpirCada then
				local candidatos: { ReglasElementales.Candidato } = {}
				for _, o in enemigos do
					table.insert(candidatos, {
						Clave = o,
						Posicion = o.Raiz.Position,
						Valido = CombatManager.PuedeImpactar(c, o),
					})
				end
				local elegidos =
					ReglasElementales.ObjetivosPulso(p.Centro, candidatos, maxObjetivos, impactos, zp.MaxImpactos)
				for _, cand in elegidos do
					local o = cand.Clave :: Combatiente
					if efectos then
						golpear(c, o, efectos, hab, nil)
					end
					local cada = zp.AturdirCada
					if cada and pulso % cada == 0 then
						golpear(
							c,
							o,
							{ { Tipo = "Aturdir", Duracion = zp.DuracionAturdir or 0.5 } :: Efecto },
							hab,
							nil
						)
					end
					local cadaInt = zp.InterrumpirCada
					if cadaInt and pulso % cadaInt == 0 then
						golpear(c, o, { { Tipo = "Interrumpir" } :: Efecto }, hab, nil)
					end
					-- Arrastre: solo NPC desplazables (nunca jugadores ni jefes),
					-- hacia adentro de la zona y a un lugar seguro.
					local paso = zp.Arrastre
					if paso and not o.Player and CombatManager.Desplazable(o) and CombatManager.EstaVivo(o) then
						local destino = ReglasElementales.Arrastre(o.Raiz.Position, p.Centro, paso, 2)
						if destino then
							local cf = Desplazamiento.LugarSeguro(o, o.Raiz.Position, destino, p.Centro, nil)
							if cf then
								Desplazamiento.Mover(o, cf)
							end
						end
					end
				end
			end
			-- Aliados: el Mago y su Party DENTRO de la zona.
			local cura = zp.EfectosAliados
			local esc = zp.EscudoAliados
			if cura or esc then
				for _, o in partyEn(c, p.Centro, p.Radio, true) do
					if (impactos[o] or 0) >= zp.MaxImpactos then
						continue
					end
					impactos[o] = (impactos[o] or 0) + 1
					if cura then
						for _, e in cura do
							CombatManager.AplicarEfecto(c, o, e, hab.Id, hab)
						end
					end
					if esc then
						escudoPara(c, o, esc)
					end
				end
			end
			if alPulsoExtra then
				alPulsoExtra(enemigos, pulso, zona)
			end
		end,
	})
	-- Estructura visual (el árbol): cuelga de la pieza de la zona, así se va
	-- con ella. Sin colisión: no es un objeto del mapa.
	if zp.Estructura == "Arbol" then
		local pz = z.Pieza
		if pz then
			local tronco = pieza(
				"ArbolTronco",
				CFrame.new(centro + Vector3.new(0, 3, 0)),
				Vector3.new(1.4, 6, 1.4),
				Color3.fromRGB(110, 80, 50),
				nil,
				0,
				pz,
				hab.Id
			)
			tronco.Material = Enum.Material.Wood
			tronco.Transparency = 0
			pieza(
				"ArbolCopa",
				CFrame.new(centro + Vector3.new(0, 7, 0)),
				Vector3.one * 6,
				colorDe(hab),
				Enum.PartType.Ball,
				0,
				pz,
				hab.Id
			)
		end
	end
	registrarZona(c, z)
	return z
end

local function zona(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local f = fichaDe(hab)
	local zp = f and f.Zona
	if not zp then
		return
	end
	local centro = centroDe(c, hab, objetivo, apunte, zp.Centro == "Propio")
	crearZona(c, hab, zp, centro, generacionDe(c), nil)
end

-- Guarda el punto de la mira al empezar un casteo (el motor no lo devuelve
-- al terminar). Solo eso: no impide nada.
local function guardarPunto(c: Combatiente, hab: Habilidad, _objetivo: Combatiente?, apunte: Vector3?): string?
	if apunte then
		puntos[c] = { Id = hab.Id, Punto = apunte, Hasta = ahora() + hab.TiempoCasteo + 1 }
	else
		puntos[c] = nil
	end
	return nil
end

------------------------------------------------------------------------
-- Party, escudos y limpieza
------------------------------------------------------------------------

local function party(c: Combatiente, hab: Habilidad)
	local f = fichaDe(hab)
	local pp = f and f.Party
	if not pp then
		return
	end
	for _, o in partyEn(c, c.Raiz.Position, pp.Radio, false) do
		if not CombatManager.EstaVivo(o) then
			continue -- nadie revive
		end
		if pp.Purificar then
			CombatManager.Purificar(o, PREFIJO_CONSUMIBLE)
		end
		for _, e in pp.Efectos do
			CombatManager.AplicarEfecto(c, o, e, hab.Id, hab)
		end
		local esc = pp.Escudo
		if esc then
			escudoPara(c, o, esc)
		end
	end
end

local function escudo(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	local f = fichaDe(hab)
	local e = f and f.Escudo
	if not e then
		return
	end
	local o = if hab.Objetivo == "Propio" then c else (objetivo or c)
	escudoPara(c, o, e)
end

local function limpiar(c: Combatiente, _hab: Habilidad, objetivo: Combatiente?)
	local o = objetivo or c
	if not CombatManager.PurificarUno(o, PREFIJO_CONSUMIBLE) then
		CombatManager.Anunciar(c, "No había ningún debilitamiento que limpiar.")
	end
end

------------------------------------------------------------------------
-- Cadenas, líneas y contagio
------------------------------------------------------------------------

local function candidatosCerca(c: Combatiente, centro: Vector3, radio: number): { ReglasElementales.Candidato }
	local lista: { ReglasElementales.Candidato } = {}
	for _, o in enemigosValidos(c, centro, radio) do
		table.insert(lista, { Clave = o, Posicion = o.Raiz.Position, Valido = true })
	end
	return lista
end

local function cadena(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	local f = fichaDe(hab)
	local cd = f and f.Cadena
	if not cd or not objetivo then
		return
	end
	local inicio: ReglasElementales.Candidato = { Clave = objetivo, Posicion = objetivo.Raiz.Position, Valido = true }
	local candidatos = candidatosCerca(c, objetivo.Raiz.Position, cd.Radio * cd.Total)
	local lista = ReglasElementales.Cadena(inicio, candidatos, cd.Total, cd.Radio, visible)
	local anterior = c.Raiz.Position
	for i, cand in lista do
		local o = cand.Clave :: Combatiente
		rayo(anterior, o.Raiz.Position, colorDe(hab), 0.35, 0.3, hab.Id)
		anterior = o.Raiz.Position
		golpear(c, o, cd.Efectos, hab, ReglasElementales.CaidaCadena(i, cd.Caida))
	end
end

-- Dirección plana hacia el punto, el objetivo o el frente.
local function direccion(c: Combatiente, objetivo: Combatiente?, apunte: Vector3?): Vector3
	local hacia = apunte or (if objetivo then objetivo.Raiz.Position else nil)
	local v = if hacia then hacia - c.Raiz.Position else c.Raiz.CFrame.LookVector
	local plano = Vector3.new(v.X, 0, v.Z)
	if plano.Magnitude < 1e-3 then
		local f = c.Raiz.CFrame.LookVector
		plano = Vector3.new(f.X, 0, f.Z)
	end
	return if plano.Magnitude < 1e-3 then Vector3.new(0, 0, -1) else plano.Unit
end

local function linea(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local f = fichaDe(hab)
	local ln = f and f.Linea
	if not ln then
		return
	end
	local origen = c.Raiz.Position
	local dir = direccion(c, objetivo, apunte)
	-- Frena en la primera pared.
	local largo = ln.Largo
	local pared = primeraPared(origen, origen + dir * ln.Largo, { c.Modelo })
	if pared then
		largo = (pared.Position - origen).Magnitude
	end
	local impactados: { { o: Combatiente, t: number } } = {}
	for _, o in enemigosValidos(c, origen + dir * (largo / 2), largo / 2 + ln.Ancho) do
		local v = o.Raiz.Position - origen
		local t = v:Dot(dir)
		local lateral = (Vector3.new(v.X, 0, v.Z) - dir * t).Magnitude
		if t >= 0 and t <= largo and lateral <= ln.Ancho then
			table.insert(impactados, { o = o, t = t })
		end
	end
	table.sort(impactados, function(a, b)
		return a.t < b.t
	end)
	for i = 1, math.min(#impactados, ln.Max) do
		golpear(c, impactados[i].o, ln.Efectos, hab, nil)
	end
	rayo(origen, origen + dir * largo, colorDe(hab), ln.Ancho * 0.5, 0.35, hab.Id)
end

local function epidemia(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	local f = fichaDe(hab)
	local ep = f and f.Epidemia
	if not ep or not objetivo then
		return
	end
	local dosis = ReglasElementales.DosisContagio(CombatManager.DosisVeneno(objetivo, c, B.Toxina), ep.DosisMax)
	if dosis <= 0 then
		return
	end
	local toxina: Efecto? = nil
	for _, h in MagoElementalConfig.Habilidades do
		if h.Id == "POISON_001" then
			for _, e in h.Efectos do
				if e.Tipo == "DanioTiempo" then
					toxina = e
				end
			end
		end
	end
	if not toxina then
		return
	end
	local inicio: ReglasElementales.Candidato = { Clave = objetivo, Posicion = objetivo.Raiz.Position, Valido = true }
	local lista = ReglasElementales.Cadena(
		inicio,
		candidatosCerca(c, objetivo.Raiz.Position, ep.Radio * (ep.Saltos + 1)),
		ep.Saltos + 1,
		ep.Radio,
		visible
	)
	local anterior = objetivo.Raiz.Position
	-- El primero es el origen: no se le agrega nada. Lo contagiado no
	-- contagia (no hay recursión: esto no vuelve a correr por un contagio).
	for i = 2, #lista do
		local o = lista[i].Clave :: Combatiente
		rayo(anterior, o.Raiz.Position, colorDe(hab), 0.25, 0.3, hab.Id)
		anterior = o.Raiz.Position
		local copias: { Efecto } = {}
		for _ = 1, dosis do
			table.insert(copias, toxina)
		end
		golpear(c, o, copias, hab, nil)
	end
end

------------------------------------------------------------------------
-- Movilidad y estructuras
------------------------------------------------------------------------

local function destinoDash(c: Combatiente, hab: Habilidad, apunte: Vector3?): (CFrame?, string?)
	local f = fichaDe(hab)
	local dash = f and f.Dash
	if not dash then
		return nil, "No se puede usar ahora."
	end
	if CombatManager.Inmovil(c) then
		return nil, "Estás inmovilizado."
	end
	local dir = direccion(c, nil, apunte)
	if dash.Atras then
		dir = -dir
	end
	local desde = c.Raiz.Position
	local opciones = { Subida = dash.Subida, Caida = dash.Caida }
	for _, factor in { 1, 0.75, 0.5 } do
		local cf = Desplazamiento.LugarSeguro(c, desde, desde + dir * dash.Distancia * factor, nil, opciones)
		if cf then
			return cf, nil
		end
	end
	return nil, "No hay lugar seguro hacia ahí."
end

local function puedeDash(c: Combatiente, hab: Habilidad, _objetivo: Combatiente?, apunte: Vector3?): string?
	local cf, motivo = destinoDash(c, hab, apunte)
	if cf then
		destinos[c] = cf
	end
	return motivo
end

local function dash(c: Combatiente, hab: Habilidad, _objetivo: Combatiente?, apunte: Vector3?)
	local cf: CFrame? = destinos[c]
	destinos[c] = nil
	if not cf then
		cf = destinoDash(c, hab, apunte)
	end
	-- El rayo va de donde estaba a donde llega: el origen se toma antes de
	-- moverlo (después, los dos puntos eran el mismo y no se dibujaba nada).
	local desde = c.Raiz.Position
	if not cf or not Desplazamiento.Mover(c, cf :: CFrame) then
		CombatManager.Reembolsar(c, hab)
		CombatManager.Anunciar(c, "No hay lugar seguro hacia ahí.")
		return
	end
	rayo(desde, (cf :: CFrame).Position, colorDe(hab), 0.6, 0.25, hab.Id)
end

local paramsMuro = OverlapParams.new()
paramsMuro.FilterType = Enum.RaycastFilterType.Exclude
paramsMuro.RespectCanCollide = true
local paramsMuroTodo = OverlapParams.new()
paramsMuroTodo.FilterType = Enum.RaycastFilterType.Exclude
local paramsSuelo = RaycastParams.new()
paramsSuelo.FilterType = Enum.RaycastFilterType.Exclude
paramsSuelo.RespectCanCollide = true

-- Lugar de la muralla delante del Mago, con las mismas reglas que el muro del
-- Arquero: suelo firme, sin nada en el medio, nadie adentro, lejos de puertas
-- y sin sellar un pasillo (al menos un costado queda libre).
local function lugarMuro(c: Combatiente, hab: Habilidad): (CFrame?, string?)
	local f = fichaDe(hab)
	local M = f and f.Muro
	if not M then
		return nil, "No se puede usar ahora."
	end
	local frente = c.Raiz.CFrame.LookVector
	local plano = Vector3.new(frente.X, 0, frente.Z)
	if plano.Magnitude < 1e-3 then
		return nil, "Mirá hacia adelante."
	end
	local punto = c.Raiz.Position + plano.Unit * M.Distancia
	paramsSuelo.FilterDescendantsInstances = { c.Modelo }
	if Workspace:Raycast(c.Raiz.Position, punto - c.Raiz.Position, paramsSuelo) then
		return nil, "Hay algo en el medio."
	end
	local suelo = Workspace:Raycast(punto + Vector3.new(0, 2, 0), Vector3.new(0, -8, 0), paramsSuelo)
	if not suelo then
		return nil, "Necesitás suelo firme delante."
	end
	local centro, fr = Geometria.CajaMuro(suelo.Position, frente, M.Tam)
	if not centro or not fr then
		return nil, "Mirá hacia adelante."
	end
	local cf = CFrame.lookAt(centro, centro + fr)
	paramsMuro.FilterDescendantsInstances = { c.Modelo }
	if
		#Workspace:GetPartBoundsInBox(cf * CFrame.new(0, 0.3, 0), M.Tam - Vector3.new(0.2, 0.6, 0.2), paramsMuro) > 0
	then
		return nil, "No entra ahí."
	end
	paramsMuroTodo.FilterDescendantsInstances = { c.Modelo }
	for _, p in Workspace:GetPartBoundsInBox(cf, M.Tam + Vector3.new(1, 0, 1), paramsMuroTodo) do
		local modelo = p:FindFirstAncestorOfClass("Model")
		if modelo and CombatManager.Obtener(modelo) then
			return nil, "Hay alguien en el medio."
		end
		if p:GetAttribute("SinBarreras") == true then
			return nil, "Acá no se pueden poner barricadas."
		end
	end
	local arriba = cf * CFrame.new(0, M.Tam.Y / 2 + M.Libre / 2, 0)
	if #Workspace:GetPartBoundsInBox(arriba, Vector3.new(M.Tam.X, M.Libre, M.Tam.Z + 2), paramsMuro) > 0 then
		return nil, "Demasiado cerca de una cornisa."
	end
	if CerradurasManager.CercaDePuerta(cf.Position, 8) then
		return nil, "No podés trabar una puerta."
	end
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

local function puedeMuro(c: Combatiente, hab: Habilidad): string?
	if not c.Player then
		return "Solo los jugadores."
	end
	local _, motivo = lugarMuro(c, hab)
	return motivo
end

local function muro(c: Combatiente, hab: Habilidad)
	local player = c.Player
	local f = fichaDe(hab)
	local M = f and f.Muro
	local cf = lugarMuro(c, hab)
	if not player or not cf or not M then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local a = activoDe(player)
	while #a.Muros >= B.MaxMurosPorMago do
		local viejo = table.remove(a.Muros, 1)
		if viejo and viejo.Parent then
			viejo:Destroy()
		end
	end
	local m = Instance.new("Part")
	m.Name = "MurallaTectonica"
	m.Size = M.Tam
	m.CFrame = cf
	m.Anchored = true
	m.CanCollide = true
	m.CanQuery = true
	m.CanTouch = false
	m.Material = Enum.Material.Basalt
	m.Color = colorDe(hab)
	m:SetAttribute("Temporal", true)
	m:SetAttribute("Duenio", player.UserId)
	m:SetAttribute("Habilidad", hab.Id)
	m.Parent = carpetaEfectos()
	CombatManager.RegistrarBarrera(m)
	table.insert(a.Muros, m)
	local gen = generacionDe(c)
	task.delay(M.Duracion, function()
		if m.Parent then
			m:Destroy()
		end
	end)
	-- Generación: si se consagra a otro elemento, el muro se va antes.
	task.spawn(function()
		while m.Parent do
			task.wait(0.5)
			if m.Parent and not vigente(c, gen) then
				m:Destroy()
			end
		end
	end)
end

------------------------------------------------------------------------
-- Marcas y modificadores
------------------------------------------------------------------------

local function marca(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	local f = fichaDe(hab)
	local m = f and f.Marca
	if not m or not objetivo or not CombatManager.EstaVivo(objetivo) then
		return
	end
	local lista = marcas[objetivo] or {}
	marcas[objetivo] = lista
	for i = #lista, 1, -1 do
		if lista[i].Fuente == c or lista[i].Hasta <= ahora() then
			table.remove(lista, i)
		end
	end
	table.insert(lista, { Fuente = c, Hasta = ahora() + m.Duracion, Probabilidad = m.Probabilidad })
	CombatManager.PublicarEfectos(objetivo)
end

local function conductividad(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local f = fichaDe(hab)
	local cd = f and f.Conductividad
	if not cd then
		return
	end
	local centro = centroDe(c, hab, objetivo, apunte, false)
	for _, o in enemigosValidos(c, centro, cd.Radio) do
		conductivos[o] = { Hasta = ahora() + cd.Duracion, Bono = cd.Bono }
		CombatManager.PublicarEfectos(o)
	end
end

local function lazo(_c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	local f = fichaDe(hab)
	local lz = f and f.Lazo
	if not lz or not objetivo or not CombatManager.EstaVivo(objetivo) then
		return
	end
	lazos[objetivo] = { Hasta = ahora() + lz.Duracion, Factor = lz.Factor }
	CombatManager.PublicarEfectos(objetivo)
end

local function puedePacto(c: Combatiente, hab: Habilidad): string?
	local f = fichaDe(hab)
	local pc = f and f.Pacto
	if not pc then
		return "No se puede usar ahora."
	end
	if not ReglasElementales.Sacrificio(c.Humanoid.Health, c.Humanoid.MaxHealth, pc.Costo, pc.VidaMinima) then
		return "No tenés vida suficiente para el pacto."
	end
	return nil
end

local function pacto(c: Combatiente, hab: Habilidad)
	local f = fichaDe(hab)
	local pc = f and f.Pacto
	if not pc then
		return
	end
	local paga = ReglasElementales.Sacrificio(c.Humanoid.Health, c.Humanoid.MaxHealth, pc.Costo, pc.VidaMinima)
	if not paga then
		CombatManager.Reembolsar(c, hab)
		return
	end
	-- Consumo seguro: nunca letal (Sacrificio garantiza quedar por encima del
	-- mínimo). No es daño: no da amenaza ni pasa por escudos.
	c.Humanoid.Health = math.max(1, c.Humanoid.Health - paga)
	pactos[c] = { Hasta = ahora() + pc.Duracion, Bono = pc.Bono }
	CombatManager.PublicarEfectos(c)
end

-- ¿Tiene `o` alguna marca de Fuego de `c`? Devuelve la probabilidad extra.
local function marcaDe(o: Combatiente, c: Combatiente): number
	local lista = marcas[o]
	if not lista then
		return 0
	end
	local t = ahora()
	for _, m in lista do
		if m.Fuente == c and m.Hasta > t then
			return m.Probabilidad
		end
	end
	return 0
end

local function tieneElemento(hab: Habilidad?, elemento: string): boolean
	if not hab then
		return false
	end
	for _, e in hab.Efectos do
		if (e :: any).Elemento == elemento then
			return true
		end
	end
	return false
end

-- Crítico extra acotado: la probabilidad de forzar el crítico se calcula para
-- que la total no pase de ClassConfig.CriticoMaximo.
local function forzarCritico(fuente: Combatiente, extra: number): boolean
	if extra <= 0 then
		return false
	end
	local base = CombatManager.ProbabilidadCritico(fuente, "Magico")
	local margen = math.max(0, math.min(extra, ClassConfig.CriticoMaximo - base))
	if base >= 1 or margen <= 0 then
		return false
	end
	return math.random() < margen / (1 - base)
end

local function modificadorGolpe(fuente: Combatiente, objetivo: Combatiente, hab: Habilidad?): (number, boolean)
	if not hab or not hab.ElementId then
		-- Conductividad también vale para golpes eléctricos de otras clases.
		local cond = conductivos[objetivo]
		if cond and cond.Hasta > ahora() and tieneElemento(hab, "Electrico") then
			return 1 + cond.Bono, false
		end
		return 1, false
	end
	local mult = 1
	local forzar = false
	-- Marca Incandescente: los golpes de fuego de QUIEN marcó.
	if hab.ElementId == "FIRE" then
		forzar = forzarCritico(fuente, marcaDe(objetivo, fuente))
	end
	-- Crítico extra propio de la habilidad (Supernova).
	local f = fichaDe(hab)
	local extra = f and f.CriticoExtra
	if extra and not forzar then
		forzar = forzarCritico(fuente, extra)
	end
	-- Conductividad: +X % a los golpes eléctricos contra el marcado.
	local cond = conductivos[objetivo]
	if cond and cond.Hasta > ahora() and tieneElemento(hab, "Electrico") then
		mult *= 1 + cond.Bono
	end
	-- Pacto de la Guadaña: los golpes de Muerte de quien pactó.
	local pc = pactos[fuente]
	if pc and pc.Hasta > ahora() and hab.ElementId == "DEATH" then
		mult *= 1 + pc.Bono
	end
	return mult, forzar
end

------------------------------------------------------------------------
-- Drenaje, venenos y debilitamiento
------------------------------------------------------------------------

local function drenaje(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	local f = fichaDe(hab)
	local dr = f and f.Drenaje
	if not dr then
		return
	end
	local lista: { Combatiente } = {}
	if dr.Radio then
		local cerca = enemigosValidos(c, c.Raiz.Position, dr.Radio)
		table.sort(cerca, function(a, b)
			return (a.Raiz.Position - c.Raiz.Position).Magnitude < (b.Raiz.Position - c.Raiz.Position).Magnitude
		end)
		for i = 1, math.min(#cerca, dr.MaxObjetivos or 6) do
			table.insert(lista, cerca[i])
		end
	elseif objetivo then
		lista = { objetivo }
	end
	local perdida = 0
	for _, o in lista do
		-- Daño EFECTIVO: la vida que de verdad perdió (escudos, mitigación,
		-- inmunidades y fases protegidas ya descontados por el motor).
		local antes = o.Humanoid.Health
		golpear(c, o, { dr.Efecto }, hab, nil)
		perdida += math.max(0, antes - o.Humanoid.Health)
	end
	local cura = ReglasElementales.RoboVida(perdida, dr.Robo, c.Humanoid.MaxHealth, dr.MaxCuraFraccion)
	if cura >= 1 then
		CombatManager.Curar(c, c, cura)
	end
end

local function tieneToxina(c: Combatiente, objetivo: Combatiente?): string?
	if not objetivo or CombatManager.DosisVeneno(objetivo, c, B.Toxina) <= 0 then
		return "El objetivo no tiene tu Toxina."
	end
	return nil
end

local function detonar(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	local f = fichaDe(hab)
	local dt = f and f.Detonar
	if not dt or not objetivo or not CombatManager.PuedeImpactar(c, objetivo) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	-- Consume SOLO la Toxina de este Mago (la Quemadura y lo de otros quedan).
	local venenos = CombatManager.ConsumirVenenos(objetivo, function(fuente: Combatiente): boolean
		return fuente == c
	end, B.Toxina)
	local dosis, restante = 0, 0
	for _, v in venenos do
		dosis += v.Dosis
		restante += v.Restante
	end
	local danio = ReglasElementales.Detonacion(dosis, restante, dt)
	if danio <= 0 then
		CombatManager.Reembolsar(c, hab)
		return
	end
	CombatManager.AgresionPvP(c, objetivo)
	CombatManager.DanioDirecto(c, objetivo, danio, "Magico", false)
	pieza(
		"Reaccion",
		CFrame.new(objetivo.Raiz.Position),
		Vector3.one * 6,
		colorDe(hab),
		Enum.PartType.Ball,
		0.3,
		nil,
		hab.Id
	)
end

local function debilitar(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	local f = fichaDe(hab)
	local db = f and f.Debilitar
	if not db or not objetivo then
		return
	end
	if not CombatManager.PuedeImpactar(c, objetivo) then
		return
	end
	CombatManager.AgresionPvP(c, objetivo)
	CombatManager.RalentizarAtaques(objetivo, hab.Id, db.Cadencia, db.Duracion)
	CombatManager.AplicarEfecto(
		c,
		objetivo,
		{ Tipo = "Aura", Stat = "Defensa", Porcentaje = -db.Defensa, Duracion = db.Duracion },
		hab.Id,
		hab
	)
end

------------------------------------------------------------------------
-- Legendarias con trayectoria o entidades: meteorito, ola y sombras
------------------------------------------------------------------------

local function meteoro(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local f = fichaDe(hab)
	local mt = f and f.Meteoro
	if not mt then
		return
	end
	local centro = centroDe(c, hab, objetivo, apunte, false)
	local gen = generacionDe(c)
	-- Aviso visible (telegráfico): un disco rojo y la roca que cae.
	local aviso = ZonasCombate.Crear({
		Duenio = c,
		Centro = centro,
		Radio = mt.Radio,
		Duracion = mt.Aviso,
		Intervalo = mt.Aviso,
		Nombre = "AvisoMeteorito",
		Color = Color3.fromRGB(255, 60, 40),
		AlPulso = function() end,
	})
	local roca = pieza(
		"Meteorito",
		CFrame.new(centro + Vector3.new(0, 60, 0)),
		Vector3.one * 7,
		colorDe(hab),
		Enum.PartType.Ball,
		mt.Aviso + 0.2,
		nil,
		hab.Id
	)
	task.spawn(function()
		local pasos = 10
		for i = 1, pasos do
			task.wait(mt.Aviso / pasos)
			if roca.Parent then
				roca.CFrame = CFrame.new(centro + Vector3.new(0, 60 * (1 - i / pasos), 0))
			end
		end
		aviso.Hasta = 0
		-- El impacto lo decide el servidor ahora: dueño vivo, mismo elemento,
		-- misma instancia (PuedeImpactar) y fases protegidas por el motor.
		if not vigente(c, gen) then
			return
		end
		for _, o in enemigosValidos(c, centro, mt.Radio) do
			golpear(c, o, mt.Efectos, hab, nil)
		end
		pieza(
			"Impacto",
			CFrame.new(centro),
			Vector3.one * mt.Radio * 2,
			colorDe(hab),
			Enum.PartType.Ball,
			0.4,
			nil,
			hab.Id
		)
		crearZona(c, hab, mt.Residuo, centro, gen, nil)
	end)
end

local function ola(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local f = fichaDe(hab)
	local ol = f and f.Ola
	if not ol then
		return
	end
	local gen = generacionDe(c)
	local origen = c.Raiz.Position
	local dir = direccion(c, objetivo, apunte)
	local golpeados: { [Combatiente]: boolean } = {}
	local frente = pieza(
		"Ola",
		CFrame.lookAt(origen, origen + dir),
		Vector3.new(ol.Ancho, 6, 2),
		colorDe(hab),
		nil,
		ol.Duracion + 0.5,
		nil,
		hab.Id
	)
	task.spawn(function()
		local anterior = 0
		for k = 1, ol.Pasos do
			task.wait(ol.Duracion / ol.Pasos)
			if not vigente(c, gen) then
				if frente.Parent then
					frente:Destroy()
				end
				return
			end
			local hasta = ol.Largo * k / ol.Pasos
			local pos = origen + dir * hasta
			-- Una pared corta la ola.
			if primeraPared(origen + dir * anterior, pos, { c.Modelo }) then
				break
			end
			if frente.Parent then
				frente.CFrame = CFrame.lookAt(pos, pos + dir)
			end
			for _, o in enemigosValidos(c, origen + dir * ((anterior + hasta) / 2), (hasta - anterior) / 2 + ol.Ancho) do
				if golpeados[o] then
					continue
				end
				local v = o.Raiz.Position - origen
				local t = v:Dot(dir)
				local lateral = (Vector3.new(v.X, 0, v.Z) - dir * t).Magnitude
				if t >= anterior - 1 and t <= hasta + 1 and lateral <= ol.Ancho / 2 then
					golpeados[o] = true
					golpear(c, o, ol.Efectos, hab, nil)
				end
			end
			anterior = hasta
		end
		if frente.Parent then
			frente:Destroy()
		end
	end)
end

local function sombras(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local f = fichaDe(hab)
	local sb = f and f.Sombras
	if not sb then
		return
	end
	local centro = centroDe(c, hab, objetivo, apunte, false)
	local cantidad = math.min(sb.Cantidad, B.MaxSombrasPorMago)
	local espectros: { Part } = {}
	local zp: ParamZona = {
		Duracion = sb.Duracion,
		Intervalo = sb.Intervalo,
		Radio = sb.Radio,
		-- La zona no hace nada por su cuenta: atacan las sombras (abajo).
		MaxImpactos = 0,
		Centro = "Punto",
		Forma = "Cupula",
	}
	crearZona(c, hab, zp, centro, generacionDe(c), function(enemigos, _pulso, z)
		local pz = z.Pieza
		if #espectros == 0 and pz then
			-- Las sombras cuelgan de la pieza de la zona: se van con ella.
			for i = 1, cantidad do
				local ang = (i / cantidad) * math.pi * 2
				local s = pieza(
					"Sombra",
					CFrame.new(centro + Vector3.new(math.cos(ang) * 4, 3, math.sin(ang) * 4)),
					Vector3.new(2, 5, 1),
					Color3.fromRGB(40, 20, 60),
					nil,
					0,
					pz,
					hab.Id
				)
				s.Material = Enum.Material.ForceField
				table.insert(espectros, s)
			end
		end
		-- Cada sombra ataca a un enemigo distinto (el más cercano libre); si
		-- hay menos enemigos que sombras, las que sobran esperan.
		local libres: { Combatiente } = {}
		for _, o in enemigos do
			if CombatManager.PuedeImpactar(c, o) then
				table.insert(libres, o)
			end
		end
		table.sort(libres, function(a, b)
			return (a.Raiz.Position - centro).Magnitude < (b.Raiz.Position - centro).Magnitude
		end)
		for i, s in espectros do
			local o = libres[i]
			if o and s.Parent then
				s.CFrame = CFrame.lookAt(o.Raiz.Position - (o.Raiz.Position - centro).Unit * 2.5, o.Raiz.Position)
				golpear(c, o, { sb.Efecto }, hab, nil)
			end
		end
	end)
	-- Las sombras aparecen en el primer pulso, que es inmediato
	-- (ZonasCombate), haya o no enemigos.
end

------------------------------------------------------------------------
-- Limpieza
------------------------------------------------------------------------

-- Corta todo lo que el Mago dejó actuando (zonas, sombras, muros, pacto). Lo
-- llaman la consagración, el cambio de clase y la salida del jugador.
function MagoElementalManager.Limpiar(player: Player)
	local a = activos[player]
	if a then
		for _, z in a.Zonas do
			z.Hasta = 0
		end
		for _, m in a.Muros do
			if m.Parent then
				m:Destroy()
			end
		end
		activos[player] = nil
	end
	local c = CombatManager.DeJugador(player)
	if c then
		pactos[c] = nil
		puntos[c] = nil
		destinos[c] = nil
	end
end

------------------------------------------------------------------------
-- Init
------------------------------------------------------------------------

function MagoElementalManager.Init()
	assert(not iniciado, "MagoElementalManager.Init() se llamó dos veces")
	iniciado = true

	CombatManager.RegistrarEspecial("ME_Zona", { Puede = guardarPunto, Hacer = zona })
	CombatManager.RegistrarEspecial("ME_Party", {
		Hacer = function(c, hab)
			party(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("ME_Escudo", {
		Hacer = function(c, hab, objetivo)
			escudo(c, hab, objetivo)
		end,
	})
	CombatManager.RegistrarEspecial("ME_Limpiar", {
		Hacer = function(c, hab, objetivo)
			limpiar(c, hab, objetivo)
		end,
	})
	CombatManager.RegistrarEspecial("ME_Cadena", {
		Hacer = function(c, hab, objetivo)
			cadena(c, hab, objetivo)
		end,
	})
	CombatManager.RegistrarEspecial("ME_Linea", { Hacer = linea })
	CombatManager.RegistrarEspecial("ME_Dash", { Puede = puedeDash, Hacer = dash })
	CombatManager.RegistrarEspecial("ME_Muro", {
		Puede = function(c, hab)
			return puedeMuro(c, hab)
		end,
		Hacer = function(c, hab)
			muro(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("ME_Marca", {
		Hacer = function(c, hab, objetivo)
			marca(c, hab, objetivo)
		end,
	})
	CombatManager.RegistrarEspecial("ME_Conductividad", { Puede = guardarPunto, Hacer = conductividad })
	CombatManager.RegistrarEspecial("ME_Lazo", {
		Hacer = function(c, hab, objetivo)
			lazo(c, hab, objetivo)
		end,
	})
	CombatManager.RegistrarEspecial("ME_Pacto", {
		Puede = function(c, hab)
			return puedePacto(c, hab)
		end,
		Hacer = function(c, hab)
			pacto(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("ME_Drenaje", {
		Hacer = function(c, hab, objetivo)
			drenaje(c, hab, objetivo)
		end,
	})
	CombatManager.RegistrarEspecial("ME_Detonar", {
		Puede = function(c, _hab, objetivo)
			return tieneToxina(c, objetivo)
		end,
		Hacer = function(c, hab, objetivo)
			detonar(c, hab, objetivo)
		end,
	})
	CombatManager.RegistrarEspecial("ME_Epidemia", {
		Puede = function(c, _hab, objetivo)
			return tieneToxina(c, objetivo)
		end,
		Hacer = function(c, hab, objetivo)
			epidemia(c, hab, objetivo)
		end,
	})
	CombatManager.RegistrarEspecial("ME_Debilitar", {
		Puede = function(c, _hab, objetivo)
			return tieneToxina(c, objetivo)
		end,
		Hacer = function(c, hab, objetivo)
			debilitar(c, hab, objetivo)
		end,
	})
	CombatManager.RegistrarEspecial("ME_Meteoro", { Puede = guardarPunto, Hacer = meteoro })
	CombatManager.RegistrarEspecial("ME_Ola", { Puede = guardarPunto, Hacer = ola })
	CombatManager.RegistrarEspecial("ME_Sombras", { Puede = guardarPunto, Hacer = sombras })

	CombatManager.RegistrarModificadorGolpe(modificadorGolpe)
	CombatManager.RegistrarModificadores({
		-- Lazo Mortuorio: menos cura recibida mientras dura.
		CuraRecibida = function(c: Combatiente): number
			local lz = lazos[c]
			if lz and lz.Hasta > ahora() then
				return lz.Factor
			end
			return 1
		end,
		-- Lo que se ve en el marco del objetivo (con su cuenta regresiva).
		Efectos = function(c: Combatiente): { { Nombre: string, Hasta: number, Bueno: boolean } }
			local salida = {}
			local t = ahora()
			local lista = marcas[c]
			if lista then
				for _, m in lista do
					if m.Hasta > t then
						table.insert(salida, { Nombre = "Marca Incandescente", Hasta = m.Hasta, Bueno = false })
						break
					end
				end
			end
			local cond = conductivos[c]
			if cond and cond.Hasta > t then
				table.insert(salida, { Nombre = "Conductividad", Hasta = cond.Hasta, Bueno = false })
			end
			local lz = lazos[c]
			if lz and lz.Hasta > t then
				table.insert(salida, { Nombre = "Lazo Mortuorio", Hasta = lz.Hasta, Bueno = false })
			end
			local pc = pactos[c]
			if pc and pc.Hasta > t then
				table.insert(salida, { Nombre = "Pacto de la Guadaña", Hasta = pc.Hasta, Bueno = true })
			end
			return salida
		end,
	})

	-- Cambio de clase: nada de lo que dejó el Mago sigue actuando.
	CombatManager.RegistrarCambioClase(function(player: Player)
		MagoElementalManager.Limpiar(player)
	end)
	-- Muerte del Mago: los muros y el pacto se van (las zonas ya terminan
	-- solas con su dueño muerto).
	CombatManager.Murio:Connect(function(c: Combatiente)
		local player = c.Player
		if player then
			local datos = DataManager.GetData(player)
			if datos and datos.Clase == CLASE then
				MagoElementalManager.Limpiar(player)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		MagoElementalManager.Limpiar(player)
	end)
end

return MagoElementalManager
