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

type Combatiente = CombatManager.Combatiente
type Habilidad = HabilidadTipos.Habilidad

local B = SummonerConfig.Balance

local SummonerHabilidades = {}

-- Frenesí: factor de velocidad del ataque básico hasta cuándo.
local aceleraciones: { [Combatiente]: { Factor: number, Hasta: number } } = setmetatable({}, { __mode = "k" }) :: any
-- Sobrecarga de Maná: el ataque básico estalla en área hasta cuándo.
local explosiones: { [Combatiente]: number } = setmetatable({}, { __mode = "k" }) :: any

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

function SummonerHabilidades.Registrar()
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
end

return SummonerHabilidades
