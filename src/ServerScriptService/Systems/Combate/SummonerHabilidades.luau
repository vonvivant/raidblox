--!strict
-- SummonerHabilidades: las mecánicas propias (especiales) de las habilidades
-- de las entidades del Summoner. Las lanza la ENTIDAD (`c` es la invocación,
-- fuente del daño), con la recarga del dueño (CombatManager.titularRecarga).
--
-- Lo que el motor ya resuelve con `Efectos` no está acá: Zarpazo Brutal,
-- Desgarro Profundo, Rugido Intimidante, Cataclismo Telúrico, Descarga
-- Etérea y Nova Elemental pasan por la tubería normal.
--
-- Hito E (Físico y Mágico): Embestida Sísmica, Frenesí de la Bestia, Chispa
-- en Cadena, Lluvia Arcana, Sobrecarga de Maná, Singularidad Astral.
-- Hito F (Buffer y Debuffer): auras dependientes (Pulso de Vigor, Aura de
-- Égida), Onda Revitalizante, Velo Protector, Cántico de Celeridad,
-- Bendición del Nexo, Miasma (lentitud de ataque), Plaga de Corrupción y
-- Dominio del Abismo. Toque de Fragilidad, Grito Silenciador y Vínculo de
-- Torpeza van por la tubería normal.
--
-- «Grupo cercano» = el dueño y los jugadores de SU grupo (GrupoManager) a
-- la distancia de la habilidad desde la entidad. No los demás jugadores
-- del bando: el apoyo no se reparte a desconocidos.
--
-- Estado por entidad (frenesí, sobrecarga): tablas con claves débiles. Se
-- vacían con `Limpiar` al retirar la entidad y vencen solas por tiempo.
--
-- Estado: Implementado sin verificar en Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local SummonerConfig = require(ReplicatedStorage.Configs.SummonerConfig)
local HabilidadTipos = require(ReplicatedStorage.Configs.HabilidadTipos)
local CombatManager = require(script.Parent.CombatManager)
local ZonasCombate = require(script.Parent.ZonasCombate)
local Desplazamiento = require(script.Parent.Desplazamiento)
local GrupoManager = require(script.Parent.Parent.GrupoManager)

type Combatiente = CombatManager.Combatiente
type Habilidad = HabilidadTipos.Habilidad

local B = SummonerConfig.Balance

local SummonerHabilidades = {}

-- Frenesí: factor de velocidad del ataque básico hasta cuándo.
local aceleraciones: { [Combatiente]: { Factor: number, Hasta: number } } = setmetatable({}, { __mode = "k" }) :: any
-- Sobrecarga de Maná: el ataque básico estalla en área hasta cuándo.
local explosiones: { [Combatiente]: number } = setmetatable({}, { __mode = "k" }) :: any
-- Lo que depende de la entidad (auras y escudos del Buffer): se quita cuando
-- ella se va. entidad → receptor → fuentes de aura / hasta del escudo.
type Dependiente = { Auras: { [string]: boolean }, EscudoHasta: number?, EscudoDado: number }
local dependientes: { [Combatiente]: { [Combatiente]: Dependiente } } = setmetatable({}, { __mode = "k" }) :: any

local paramsVision = RaycastParams.new()
paramsVision.FilterType = Enum.RaycastFilterType.Exclude
paramsVision.RespectCanCollide = true

local ALTURA_ZONA = 8

local function ahora(): number
	return Workspace:GetServerTimeNow()
end

local function finito(v: Vector3): boolean
	return v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e6
end

-- ¿Hay una pared entre los dos puntos? (sin contar a los dos modelos)
local function pared(desde: Vector3, hasta: Vector3, excluir: { Instance }): boolean
	paramsVision.FilterDescendantsInstances = excluir
	return Workspace:Raycast(desde, hasta - desde, paramsVision) ~= nil
end

local function aplicarEfectos(c: Combatiente, objetivo: Combatiente, hab: Habilidad, escala: number?)
	-- Mecánica propia sobre un enemigo: la regla del neutral, como en el motor.
	CombatManager.AgresionPvP(c, objetivo)
	for _, efecto in hab.Efectos do
		if escala and efecto.Tipo == "Danio" then
			local e: any = table.clone(efecto :: any)
			e.Base = (e.Base :: number) * escala
			e.Factor = (e.Factor :: number) * escala
			CombatManager.AplicarEfecto(c, objetivo, e, hab.Id)
		else
			CombatManager.AplicarEfecto(c, objetivo, efecto, hab.Id)
		end
	end
end

-- Centro de un área apuntada: el objetivo o el punto de la mira, al alcance
-- de la entidad, del lado de acá de una pared y sobre el suelo.
local function centroApuntado(
	c: Combatiente,
	hab: Habilidad,
	objetivo: Combatiente?,
	apunte: Vector3?
): (Vector3?, string?)
	local punto = if objetivo then objetivo.Raiz.Position else apunte
	if not punto or not finito(punto) then
		return nil, "Elegí dónde."
	end
	local desde = c.Raiz.Position
	if (punto - desde).Magnitude > CombatManager.AlcanceDe(c, hab) + 1 then
		return nil, "Fuera de alcance."
	end
	paramsVision.FilterDescendantsInstances = { c.Modelo }
	local choque = Workspace:Raycast(desde, punto - desde, paramsVision)
	if choque then
		punto = choque.Position - (punto - desde).Unit
	end
	local suelo = ZonasCombate.AlSuelo(punto, { c.Modelo })
	if math.abs(suelo.Y - punto.Y) > ALTURA_ZONA then
		return nil, "No hay suelo ahí."
	end
	return suelo, nil
end

------------------------------------------------------------------------
-- Consultas para la IA (SummonerManager)
------------------------------------------------------------------------

-- Factor de velocidad del ataque básico ahora (1 = normal).
function SummonerHabilidades.Aceleracion(c: Combatiente, t: number): number
	local a = aceleraciones[c]
	if a and a.Hasta > t then
		return a.Factor
	end
	return 1
end

-- Después de un ataque básico que pegó: si la Sobrecarga de Maná está
-- activa, estalla alrededor del objetivo. No encadena (la explosión no es
-- un ataque básico) y tiene tope de objetivos.
function SummonerHabilidades.AlAtacar(c: Combatiente, objetivo: Combatiente, t: number)
	if (explosiones[c] or 0) <= t then
		return
	end
	local auto = SummonerConfig.Arquetipos["MAGICAL" :: any].IA.Autoataque
	if not auto then
		return
	end
	local e = B.Sobrecarga
	local n = 0
	for _, otro in CombatManager.EnemigosEnRadio(c, objetivo.Raiz.Position, e.Radio) do
		if n >= e.MaxObjetivos then
			break
		end
		if otro ~= objetivo and CombatManager.PuedeImpactar(c, otro) then
			CombatManager.AgresionPvP(c, otro)
			CombatManager.AplicarEfecto(
				c,
				otro,
				{
					Tipo = "Danio",
					Escuela = auto.Escuela,
					Base = auto.Base * e.Fraccion,
					Escala = auto.Escala,
					Factor = auto.Factor * e.Fraccion,
				} :: any,
				"SobrecargaMana"
			)
			n += 1
		end
	end
	CombatManager.EmitirVisual(objetivo.Raiz.Position, "Area", objetivo.Modelo, e.Radio)
end

-- La entidad se fue: nada de lo suyo sigue (las zonas que dejó, tampoco).
function SummonerHabilidades.Limpiar(c: Combatiente)
	aceleraciones[c] = nil
	explosiones[c] = nil
	ZonasCombate.TerminarDe(c)
	local deps = dependientes[c]
	dependientes[c] = nil
	if deps then
		for receptor, d in deps do
			for fuente in d.Auras do
				CombatManager.QuitarAuras(receptor, fuente)
			end
			-- Solo lo que dio ella, y si sigue vigente ese mismo escudo.
			if d.EscudoHasta and receptor.EscudoHasta == d.EscudoHasta then
				CombatManager.ReducirEscudo(receptor, d.EscudoDado)
			end
		end
	end
end

local function dependiente(c: Combatiente, receptor: Combatiente): Dependiente
	local deps = dependientes[c]
	if not deps then
		deps = setmetatable({}, { __mode = "k" }) :: any
		dependientes[c] = deps
	end
	local d = (deps :: any)[receptor]
	if not d then
		d = { Auras = {}, EscudoHasta = nil, EscudoDado = 0 }
		(deps :: any)[receptor] = d
	end
	return d
end

-- Fuente única por Summoner: dos Summoners no se pisan ni se borran las auras.
local function fuenteDe(c: Combatiente, hab: Habilidad): string
	local duenio = c.Duenio
	local p = duenio and duenio.Player
	return `{hab.Id}#{if p then p.UserId else 0}`
end

-- El dueño y los de su grupo, vivos, a `radio` de la entidad.
local function grupoCercano(c: Combatiente, radio: number): { Combatiente }
	local duenio = c.Duenio
	local p = duenio and duenio.Player
	local lista: { Combatiente } = {}
	if not duenio or not p then
		return lista
	end
	for _, o in CombatManager.AliadosEnRadio(c, c.Raiz.Position, radio) do
		local po = o.Player
		if po and (po == p or GrupoManager.MismoGrupo(p, po)) and CombatManager.MismaInstancia(c, o) then
			table.insert(lista, o)
		end
	end
	return lista
end

------------------------------------------------------------------------
-- Físico
------------------------------------------------------------------------

-- Embestida Sísmica: carga hasta el objetivo por un camino libre (sin
-- atravesar paredes ni caer) y lo derriba. Si no hay camino, no se cobra.
local function destinoEmbestida(c: Combatiente, objetivo: Combatiente): CFrame?
	local desde = c.Raiz.Position
	local hacia = objetivo.Raiz.Position - desde
	local plano = Vector3.new(hacia.X, 0, hacia.Z)
	if plano.Magnitude < 0.5 then
		return c.Raiz.CFrame -- ya está encima
	end
	local punto = objetivo.Raiz.Position - plano.Unit * 3
	return Desplazamiento.LugarSeguro(c, desde, punto, objetivo.Raiz.Position)
end

local function puedeEmbestir(c: Combatiente, _hab: Habilidad, objetivo: Combatiente?): string?
	if not objetivo or not CombatManager.PuedeImpactar(c, objetivo) then
		return "Necesitás un enemigo."
	end
	if not CombatManager.Desplazable(c) then
		return "Tu entidad no se puede mover ahora."
	end
	if pared(c.Raiz.Position, objetivo.Raiz.Position, { c.Modelo, objetivo.Modelo }) then
		return "Hay una pared en el medio."
	end
	if not destinoEmbestida(c, objetivo) then
		return "No hay camino para la carga."
	end
	return nil
end

local function embestir(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	if not objetivo or not CombatManager.PuedeImpactar(c, objetivo) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local destino = destinoEmbestida(c, objetivo)
	if not destino or not Desplazamiento.Mover(c, destino) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	aplicarEfectos(c, objetivo, hab, nil)
	CombatManager.EmitirVisual(objetivo.Raiz.Position, "Impacto", objetivo.Modelo, hab.Id)
end

-- Frenesí de la Bestia: el doble de velocidad del ataque básico, 10 s.
local function frenesi(c: Combatiente, _hab: Habilidad)
	aceleraciones[c] = { Factor = B.Frenesi.Factor, Hasta = ahora() + B.Frenesi.Duracion }
	CombatManager.Anunciar(c, "¡Frenesí!")
end

------------------------------------------------------------------------
-- Mágico
------------------------------------------------------------------------

-- Chispa en Cadena: el objetivo y hasta `Saltos` más, cada uno cerca del
-- anterior, sin repetir y con línea de visión entre saltos.
local function chispa(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	if not objetivo or not CombatManager.PuedeImpactar(c, objetivo) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local golpeados: { [Combatiente]: boolean } = {}
	local actual = objetivo
	for salto = 0, B.Cadena.Saltos do
		golpeados[actual] = true
		aplicarEfectos(c, actual, hab, if salto == 0 then nil else B.Cadena.FactorSalto)
		CombatManager.EmitirVisual(actual.Raiz.Position, "Impacto", actual.Modelo, hab.Id)
		if salto == B.Cadena.Saltos then
			break
		end
		local siguiente: Combatiente? = nil
		local mejor = math.huge
		for _, otro in CombatManager.EnemigosEnRadio(c, actual.Raiz.Position, B.Cadena.Radio) do
			local d = (otro.Raiz.Position - actual.Raiz.Position).Magnitude
			if
				not golpeados[otro]
				and d < mejor
				and CombatManager.PuedeImpactar(c, otro)
				and not pared(actual.Raiz.Position, otro.Raiz.Position, { actual.Modelo, otro.Modelo, c.Modelo })
			then
				siguiente, mejor = otro, d
			end
		end
		if not siguiente then
			break
		end
		actual = siguiente
	end
end

-- Lluvia Arcana: una zona de 5 s; en cada pulso, los efectos a cada enemigo
-- de la zona que se pueda impactar, como mucho `MaxImpactos` veces a cada
-- uno y `MaxObjetivos` por pulso (los más cercanos al centro).
local function puedeLluvia(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?): string?
	local _, motivo = centroApuntado(c, hab, objetivo, apunte)
	return motivo
end

local function lluvia(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local zona = hab.Zona
	local centro = centroApuntado(c, hab, objetivo, apunte)
	if not zona or not centro then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local radio = CombatManager.RadioDe(c, hab)
	local golpes: { [Combatiente]: number } = {}
	ZonasCombate.Crear({
		Duenio = c,
		Centro = centro,
		Radio = radio,
		Duracion = zona.Duracion,
		Intervalo = zona.Intervalo,
		Nombre = hab.Id,
		Color = Color3.fromRGB(120, 140, 255),
		AlPulso = function(enemigos: { Combatiente })
			local elegibles: { Combatiente } = {}
			for _, e in enemigos do
				if (golpes[e] or 0) < zona.MaxImpactos and CombatManager.PuedeImpactar(c, e) then
					table.insert(elegibles, e)
				end
			end
			table.sort(elegibles, function(a, b)
				return (a.Raiz.Position - centro).Magnitude < (b.Raiz.Position - centro).Magnitude
			end)
			local tope = zona.MaxObjetivos or #elegibles
			for i = 1, math.min(tope, #elegibles) do
				local e = elegibles[i]
				golpes[e] = (golpes[e] or 0) + 1
				aplicarEfectos(c, e, hab, nil)
			end
		end,
	})
end

-- Sobrecarga de Maná: 10 s de ataques básicos que estallan.
local function sobrecargaMana(c: Combatiente, _hab: Habilidad)
	explosiones[c] = ahora() + B.Sobrecarga.Duracion
	CombatManager.Anunciar(c, "¡Sobrecarga!")
end

-- Singularidad Astral: daño a los enemigos del área y los atrae hacia el
-- centro por un camino libre. Los jefes (y lo que no se deja desplazar) no se
-- mueven; un jugador se mueve con la gracia anclada del anti-cheat.
local function puedeSingularidad(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?): string?
	local _, motivo = centroApuntado(c, hab, objetivo, apunte)
	return motivo
end

local function singularidad(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local centro = centroApuntado(c, hab, objetivo, apunte)
	if not centro then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local radio = CombatManager.RadioDe(c, hab)
	CombatManager.EmitirVisual(centro, "Area", c.Modelo, radio)
	local alto = centro + Vector3.new(0, 1.5, 0)
	for _, e in CombatManager.EnemigosEnRadio(c, centro, radio) do
		if not CombatManager.PuedeImpactar(c, e) or pared(alto, e.Raiz.Position, { c.Modelo, e.Modelo }) then
			continue
		end
		aplicarEfectos(c, e, hab, nil)
		if CombatManager.Desplazable(e) then
			local desde = e.Raiz.Position
			local hacia = Vector3.new(centro.X, desde.Y, centro.Z)
			local punto = desde + (hacia - desde) * B.Singularidad.Atraccion
			local destino = Desplazamiento.LugarSeguro(e, desde, punto, centro)
			if destino then
				Desplazamiento.Mover(e, destino)
			end
		end
	end
end

-- Empuje de una invocación (Nova) a un jugador en PvP: lo que a un NPC le
-- da velocidad, a un jugador lo corre `EmpujeJugador` studs (escalado por la
-- fuerza del efecto) lejos de la entidad, por un lugar seguro y con la gracia
-- anclada del anti-cheat. Sin lugar seguro, no se mueve (el daño ya pasó).
function SummonerHabilidades.EmpujeJugador(fuente: Combatiente, objetivo: Combatiente, fuerza: number): CFrame?
	local desde = objetivo.Raiz.Position
	local d = desde - fuente.Raiz.Position
	local plano = Vector3.new(d.X, 0, d.Z)
	if plano.Magnitude < 0.1 then
		plano = fuente.Raiz.CFrame.LookVector
		plano = Vector3.new(plano.X, 0, plano.Z)
	end
	if plano.Magnitude < 0.1 then
		return nil
	end
	local studs = B.Nova.EmpujeJugador * math.clamp(fuerza / B.Nova.FuerzaReferencia, 0, 1.5)
	if studs < 0.5 then
		return nil
	end
	local punto = desde + plano.Unit * studs
	return Desplazamiento.LugarSeguro(objetivo, desde, punto, nil)
end

local function empujarJugador(fuente: Combatiente, objetivo: Combatiente, fuerza: number)
	local destino = SummonerHabilidades.EmpujeJugador(fuente, objetivo, fuerza)
	if destino then
		Desplazamiento.Mover(objetivo, destino)
	end
end

------------------------------------------------------------------------
-- Buffer
------------------------------------------------------------------------

-- Pulso de Vigor y Aura de Égida: auras al grupo cercano, que dependen de
-- la entidad (Limpiar las quita si se retira o muere).
local function auraBuffer(c: Combatiente, hab: Habilidad)
	local fuente = fuenteDe(c, hab)
	for _, o in grupoCercano(c, CombatManager.RadioDe(c, hab)) do
		for _, efecto in hab.Efectos do
			if efecto.Tipo == "Aura" then
				CombatManager.AplicarEfecto(c, o, efecto, fuente)
			end
		end
		dependiente(c, o).Auras[fuente] = true
		CombatManager.PublicarEfectos(o)
	end
end

-- Onda Revitalizante: cura una fracción de la vida máxima y devuelve maná.
local function onda(c: Combatiente, hab: Habilidad)
	local b = B.Onda
	for _, o in grupoCercano(c, CombatManager.RadioDe(c, hab)) do
		CombatManager.Curar(c, o, o.Humanoid.MaxHealth * b.FraccionVida)
		CombatManager.AplicarEfecto(
			c,
			o,
			{ Tipo = "Recurso", Cantidad = math.floor(o.Stats.ManaMax * b.FraccionMana) } :: any,
			hab.Id
		)
	end
end

-- Velo Protector: escudo al dueño y al aliado del grupo con menos vida (otro
-- que el dueño). Sin duplicar: si el más herido es el dueño, solo él.
local function velo(c: Combatiente, _hab: Habilidad)
	local duenio = c.Duenio
	if not duenio then
		return
	end
	local b = B.Velo
	local receptores: { Combatiente } = { duenio }
	local peor: Combatiente? = nil
	local fraccion = math.huge
	for _, o in grupoCercano(c, b.Radio) do
		local f = o.Humanoid.Health / math.max(1, o.Humanoid.MaxHealth)
		if o ~= duenio and f < fraccion then
			peor, fraccion = o, f
		end
	end
	if peor then
		table.insert(receptores, peor)
	end
	for _, o in receptores do
		local antes = if o.EscudoHasta > ahora() then o.Escudo else 0
		CombatManager.DarEscudo(o, o.Humanoid.MaxHealth * b.FraccionVida, b.Duracion)
		local d = dependiente(c, o)
		d.EscudoHasta = o.EscudoHasta
		-- Lo que de verdad agregó (DarEscudo se queda con el mayor).
		d.EscudoDado = math.max(0, o.Escudo - antes)
	end
end

-- Cántico de Celeridad: velocidad de movimiento y de casteo al grupo.
local function cantico(c: Combatiente, hab: Habilidad)
	local b = B.Cantico
	local fuente = fuenteDe(c, hab)
	for _, o in grupoCercano(c, CombatManager.RadioDe(c, hab)) do
		CombatManager.AplicarFactorVelocidad(o, fuente, 1 + b.Porcentaje / 100, b.Duracion)
		CombatManager.AcelerarCasteo(o, fuente, b.Porcentaje, b.Duracion)
		CombatManager.Anunciar(o, `+{b.Porcentaje}% velocidad`)
	end
end

-- Bendición del Nexo: inmunidad a control y regeneración. No es
-- invulnerabilidad al daño.
local function bendicion(c: Combatiente, hab: Habilidad)
	local b = B.Bendicion
	for _, o in grupoCercano(c, CombatManager.RadioDe(c, hab)) do
		CombatManager.OtorgarEstado(o, "InmuneControl", b.Duracion)
		CombatManager.AplicarEfecto(
			c,
			o,
			{
				Tipo = "CuraTiempo",
				Base = b.CuraBase,
				Factor = b.CuraFactor,
				Duracion = b.Duracion,
				Intervalo = 1,
			} :: any,
			hab.Id
		)
	end
end

------------------------------------------------------------------------
-- Debuffer
------------------------------------------------------------------------

-- Miasma: además del ralentizado (Efectos), −30 % de velocidad de ataque.
local function miasma(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	if objetivo and CombatManager.PuedeImpactar(c, objetivo) then
		CombatManager.RalentizarAtaques(objetivo, fuenteDe(c, hab), B.Miasma.Porcentaje, B.Miasma.Duracion)
	end
end

-- Plaga de Corrupción: copia a los enemigos cercanos al objetivo sus
-- debilitamientos transferibles, una sola vez (las copias no se copian).
local function plaga(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	if not objetivo or not CombatManager.PuedeImpactar(c, objetivo) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local topes = B.Topes
	local n = 0
	for _, e in CombatManager.EnemigosEnRadio(c, objetivo.Raiz.Position, topes.RadioPlaga) do
		if n >= topes.ObjetivosPlaga then
			break
		end
		if e ~= objetivo and CombatManager.PuedeImpactar(c, e) then
			if CombatManager.CopiarDebuffs(objetivo, e, "Plaga:", B.Dominio.FactorJefes) > 0 then
				CombatManager.AgresionPvP(c, e)
				n += 1
				CombatManager.EmitirVisual(e.Raiz.Position, "Impacto", e.Modelo, hab.Id)
			end
		end
	end
end

-- Dominio del Abismo: zona de 10 s; cada pulso renueva −70 % de defensa
-- (la mitad a los jefes) a los enemigos que están adentro. El tope global
-- de reducción de defensa (ClassConfig.ReduccionDefensaMaxima) se respeta.
local function puedeDominio(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?): string?
	local _, motivo = centroApuntado(c, hab, objetivo, apunte)
	return motivo
end

local function dominio(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local centro = centroApuntado(c, hab, objetivo, apunte)
	if not centro then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local b = B.Dominio
	local fuente = fuenteDe(c, hab)
	ZonasCombate.Crear({
		Duenio = c,
		Centro = centro,
		Radio = CombatManager.RadioDe(c, hab),
		Duracion = b.Duracion,
		Intervalo = 1,
		Nombre = hab.Id,
		Color = Color3.fromRGB(90, 30, 110),
		AlPulso = function(enemigos: { Combatiente })
			for _, e in enemigos do
				if CombatManager.PuedeImpactar(c, e) then
					CombatManager.AgresionPvP(c, e)
					local pct = if CombatManager.EsJefe(e) then b.Porcentaje * b.FactorJefes else b.Porcentaje
					CombatManager.AplicarEfecto(
						c,
						e,
						{ Tipo = "Aura", Stat = "Defensa", Porcentaje = -pct, Duracion = 1.5 } :: any,
						fuente
					)
				end
			end
		end,
	})
end

function SummonerHabilidades.Registrar()
	CombatManager.RegistrarEspecial("AuraBuffer", {
		Hacer = function(c: Combatiente, hab: Habilidad)
			auraBuffer(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("OndaRevitalizante", {
		Hacer = function(c: Combatiente, hab: Habilidad)
			onda(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("VeloProtector", {
		Hacer = function(c: Combatiente, hab: Habilidad)
			velo(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("CanticoCeleridad", {
		Hacer = function(c: Combatiente, hab: Habilidad)
			cantico(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("BendicionNexo", {
		Hacer = function(c: Combatiente, hab: Habilidad)
			bendicion(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("MiasmaRalentizador", {
		Hacer = function(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
			miasma(c, hab, objetivo)
		end,
	})
	CombatManager.RegistrarEspecial("PlagaCorrupcion", {
		Hacer = function(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
			plaga(c, hab, objetivo)
		end,
	})
	CombatManager.RegistrarEspecial("DominioAbismo", { Puede = puedeDominio, Hacer = dominio })
	CombatManager.RegistrarEspecial("EmbestidaSismica", {
		Puede = function(c: Combatiente, hab: Habilidad, objetivo: Combatiente?): string?
			return puedeEmbestir(c, hab, objetivo)
		end,
		Hacer = function(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
			embestir(c, hab, objetivo)
		end,
	})
	CombatManager.RegistrarEspecial("FrenesiBestia", {
		Hacer = function(c: Combatiente, hab: Habilidad)
			frenesi(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("ChispaCadena", {
		Hacer = function(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
			chispa(c, hab, objetivo)
		end,
	})
	CombatManager.RegistrarEspecial("LluviaArcana", { Puede = puedeLluvia, Hacer = lluvia })
	CombatManager.RegistrarEspecial("SobrecargaMana", {
		Hacer = function(c: Combatiente, hab: Habilidad)
			sobrecargaMana(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("SingularidadAstral", { Puede = puedeSingularidad, Hacer = singularidad })
	CombatManager.SetEmpujeJugador(empujarJugador)
end

return SummonerHabilidades
