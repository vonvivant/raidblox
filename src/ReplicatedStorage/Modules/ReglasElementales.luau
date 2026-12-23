--!strict
-- ReglasElementales: las reglas puras del Mago Elemental (docs/mago-elemental.md).
-- Sin servicios ni Instances: las usan el servidor (CombatManager,
-- MagoElementalManager, TemplosElementales) y el cliente, y las prueban
-- tests/mago-elemental-*.spec.luau.
--
--   * Autoriza: ¿puede lanzar ESTA habilidad con el elemento consagrado? Es
--     la regla que el motor aplica antes de cobrar y otra vez al terminar el
--     casteo. Falla cerrada: sin elemento, con una habilidad sin elemento o
--     de otro elemento, no.
--   * Sanear: el dato del perfil (`MagoElemental`), venga como venga.
--   * Consagración: la máquina de estados del cambio de elemento en un altar
--     (Idle → Validating → Consecrating → Committing → Completed, o
--     Cancelled / Failed), con desafío de un solo uso y vencimiento.
--   * Matemática de las mecánicas: cadenas, contagio sin recursión,
--     detonación de venenos, robo de vida sobre el daño efectivo, sacrificio
--     no letal, capacidad de escudos y reparto de objetivos por pulso.

local MagoElementalConfig = require(script.Parent.Parent.Configs.MagoElementalConfig)

local ReglasElementales = {}

export type Estado = {
	Elemento: string?,
	-- Crece con cada consagración (y nunca baja): lo que se empezó con una
	-- generación vieja no se completa (casteos, zonas, sombras).
	Generacion: number,
}

-- Lo que una habilidad necesita para la regla (subconjunto de Habilidad).
export type HabilidadElemental = { Id: string, ElementId: string? }

local GENERACION_MAXIMA = 2 ^ 40

local function nombreElemento(id: string?): string
	local info = if id then MagoElementalConfig.Elementos[id] else nil
	return if info then info.Nombre else "ninguno"
end

ReglasElementales.NombreElemento = nombreElemento

-- Dato del perfil saneado. Cualquier cosa rara (tipo, elemento desconocido,
-- NaN, negativo, enorme) vuelve a «sin consagración» y generación 0, o se
-- acota. Nunca inventa un elemento.
function ReglasElementales.Sanear(crudo: unknown): Estado
	local salida: Estado = { Elemento = nil, Generacion = 0 }
	if typeof(crudo) ~= "table" then
		return salida
	end
	local t = crudo :: { [any]: any }
	local e = t.Elemento
	if MagoElementalConfig.EsElemento(e) then
		salida.Elemento = e :: string
	end
	local g = t.Generacion
	if typeof(g) == "number" and g == g and g >= 0 then
		salida.Generacion = math.min(math.floor(g), GENERACION_MAXIMA)
	end
	return salida
end

-- ¿Puede lanzar la habilidad? nil = sí; si no, el texto para el jugador.
-- `elemental` dice si la clase es elemental (ClassConfig.Clases[x].Elemental):
-- las demás clases no tienen esta restricción.
function ReglasElementales.Autoriza(elemental: boolean?, estado: Estado?, hab: HabilidadElemental): string?
	if not elemental then
		return nil
	end
	local elementoHab = hab.ElementId
	if not elementoHab or not MagoElementalConfig.EsElemento(elementoHab) then
		return "Esa habilidad no pertenece a ningún elemento."
	end
	local activo = if estado then estado.Elemento else nil
	if not activo then
		return "Todavía no te consagraste a ningún elemento: visitá el altar de un templo."
	end
	if activo ~= elementoHab then
		return `Esa habilidad es de {nombreElemento(elementoHab)} y estás consagrado a {nombreElemento(activo)}.`
	end
	return nil
end

-- ¿Sigue vigente algo que empezó con la generación `inicio`?
function ReglasElementales.Vigente(inicio: number?, estado: Estado?): boolean
	if typeof(inicio) ~= "number" or not estado then
		return false
	end
	return inicio == estado.Generacion
end

-- El estado después de consagrarse a `elemento`: generación +1. El cambio no
-- toca nada más (ni maná, ni vida, ni recargas, ni ítems).
function ReglasElementales.Consagrado(estado: Estado, elemento: string): Estado?
	if not MagoElementalConfig.EsElemento(elemento) then
		return nil
	end
	return {
		Elemento = elemento,
		Generacion = math.min(estado.Generacion + 1, GENERACION_MAXIMA),
	}
end

------------------------------------------------------------------------
-- Consagración (máquina de estados)
------------------------------------------------------------------------

export type FaseConsagracion =
	"Idle"
	| "Validating"
	| "Consecrating"
	| "Committing"
	| "Completed"
	| "Cancelled"
	| "Failed"

export type Proceso = {
	Fase: FaseConsagracion,
	Token: string,
	TempleId: string,
	Elemento: string,
	-- Generación del perfil cuando se ofreció: si cambió (otra consagración,
	-- otro servidor), la oferta vieja no vale.
	Generacion: number,
	Hasta: number,
	Motivo: string?,
}

ReglasElementales.DuracionOferta = 20 -- segundos para confirmar

-- Transiciones permitidas.
local SIGUIENTE: { [string]: { [string]: boolean } } = {
	Idle = { Validating = true },
	Validating = { Consecrating = true, Cancelled = true, Failed = true },
	Consecrating = { Committing = true, Cancelled = true, Failed = true },
	Committing = { Completed = true, Failed = true },
	Completed = {},
	Cancelled = {},
	Failed = {},
}

function ReglasElementales.PuedePasar(desde: FaseConsagracion, hacia: FaseConsagracion): boolean
	local s = SIGUIENTE[desde]
	return s ~= nil and s[hacia] == true
end

-- ¿Hay un proceso en curso que bloquee otro (exclusión por jugador)?
function ReglasElementales.Ocupado(p: Proceso?, ahora: number): boolean
	if not p then
		return false
	end
	if p.Fase == "Completed" or p.Fase == "Cancelled" or p.Fase == "Failed" then
		return false
	end
	-- Una oferta vencida ya no bloquea (Committing nunca vence: es atómico).
	return p.Fase == "Committing" or ahora <= p.Hasta
end

-- Abre una oferta en un altar ya validado. (proceso, nil) o (nil, motivo).
function ReglasElementales.Ofrecer(
	actual: Proceso?,
	estado: Estado,
	templeId: string,
	elemento: string,
	token: string,
	ahora: number
): (Proceso?, string?)
	if ReglasElementales.Ocupado(actual, ahora) then
		return nil, "Ya tenés una consagración en curso."
	end
	if not MagoElementalConfig.EsElemento(elemento) then
		return nil, "Ese altar no tiene un elemento válido."
	end
	if estado.Elemento == elemento then
		return nil, `Ya estás consagrado a {nombreElemento(elemento)}.`
	end
	if #token < 8 then
		return nil, "No se pudo abrir la consagración."
	end
	return {
		Fase = "Consecrating",
		Token = token,
		TempleId = templeId,
		Elemento = elemento,
		Generacion = estado.Generacion,
		Hasta = ahora + ReglasElementales.DuracionOferta,
	},
		nil
end

-- Valida una confirmación del cliente contra la oferta. Si vale, la oferta
-- pasa a Committing (y deja de servir para otra confirmación: un solo uso).
-- nil = sigue; si no, el motivo (y la oferta queda Cancelled o Failed).
function ReglasElementales.Confirmar(p: Proceso?, token: unknown, estado: Estado, ahora: number): string?
	if not p or p.Fase ~= "Consecrating" then
		return "No hay ninguna consagración para confirmar."
	end
	if typeof(token) ~= "string" or token ~= p.Token then
		return "Esa confirmación no corresponde."
	end
	if ahora > p.Hasta then
		p.Fase = "Cancelled"
		p.Motivo = "Venció"
		return "La consagración venció: volvé a usar el altar."
	end
	if estado.Generacion ~= p.Generacion then
		p.Fase = "Failed"
		p.Motivo = "Generacion"
		return "Tu consagración cambió mientras tanto: volvé a usar el altar."
	end
	p.Fase = "Committing"
	return nil
end

------------------------------------------------------------------------
-- Mecánicas (matemática pura)
------------------------------------------------------------------------

export type Candidato = {
	Clave: any,
	Posicion: Vector3,
	-- Atacable, viva, misma instancia, no invisible (lo decide el servidor).
	Valido: boolean,
}

-- Cadena de rayos o contagio: desde `inicio` (ya alcanzado) salta al
-- candidato válido más cercano no visitado, a no más de `radio` del último y
-- con visión (`visible(desde, hacia)`), hasta `total` claves en total. Nunca
-- repite (conjunto de visitados) y nunca pasa del tope global de cadena.
function ReglasElementales.Cadena(
	inicio: Candidato,
	candidatos: { Candidato },
	total: number,
	radio: number,
	visible: (Vector3, Vector3) -> boolean
): { Candidato }
	local maximo = math.clamp(math.floor(total), 1, MagoElementalConfig.Balance.MaxCadena)
	local salida: { Candidato } = { inicio }
	local visitados: { [any]: boolean } = { [inicio.Clave] = true }
	local ultimo = inicio
	while #salida < maximo do
		local mejor: Candidato? = nil
		local mejorD = math.huge
		for _, c in candidatos do
			if c.Valido and not visitados[c.Clave] then
				local d = (c.Posicion - ultimo.Posicion).Magnitude
				if d <= radio and d < mejorD and visible(ultimo.Posicion, c.Posicion) then
					mejor, mejorD = c, d
				end
			end
		end
		if not mejor then
			break
		end
		visitados[mejor.Clave] = true
		table.insert(salida, mejor)
		ultimo = mejor
	end
	return salida
end

-- Multiplicador del salto `i` (1 = el primero, sin caída).
function ReglasElementales.CaidaCadena(i: number, caida: number): number
	return math.clamp(caida, 0, 1) ^ math.max(0, i - 1)
end

-- Daño de una detonación: dosis × PorDosis + FactorRestante × lo que le
-- faltaba hacer a los venenos consumidos, con tope.
function ReglasElementales.Detonacion(
	dosis: number,
	restante: number,
	cfg: { PorDosis: number, FactorRestante: number, Maximo: number }
): number
	if dosis ~= dosis or restante ~= restante or dosis <= 0 then
		return 0
	end
	local d = math.max(0, dosis) * cfg.PorDosis + math.max(0, restante) * cfg.FactorRestante
	return math.clamp(math.floor(d), 0, cfg.Maximo)
end

-- Vida que roba un drenaje: sobre la vida que el objetivo PERDIÓ (no el daño
-- declarado), con tope por fracción de la vida máxima del Mago.
function ReglasElementales.RoboVida(perdida: number, robo: number, vidaMaxima: number, maxFraccion: number): number
	if perdida ~= perdida or perdida <= 0 or vidaMaxima ~= vidaMaxima then
		return 0
	end
	local cura = perdida * math.clamp(robo, 0, 1)
	return math.max(0, math.min(cura, vidaMaxima * math.clamp(maxFraccion, 0, 1)))
end

-- Vida que cuesta un sacrificio, o nil si no se puede pagar sin bajar del
-- mínimo (nunca letal).
function ReglasElementales.Sacrificio(vida: number, vidaMaxima: number, costo: number, minimo: number): number?
	if vida ~= vida or vidaMaxima ~= vidaMaxima or vida <= 0 or vidaMaxima <= 0 then
		return nil
	end
	local paga = math.floor(vida * math.clamp(costo, 0, 0.9))
	local piso = math.max(1, vidaMaxima * math.clamp(minimo, 0, 0.9))
	if paga < 1 or vida - paga < piso then
		return nil
	end
	return paga
end

-- Capacidad de un escudo: base + factor × poder, acotada [0, max].
function ReglasElementales.Escudo(base: number, factor: number, poder: number, maximo: number): number
	local p = if poder == poder then math.max(0, poder) else 0
	return math.clamp(math.floor(base + factor * p), 0, maximo)
end

-- Objetivos de un pulso: los más cercanos al centro, sin pasar de
-- `maxObjetivos`, y sin los que ya recibieron `maxImpactos` de esta zona.
-- `impactos[clave]` se actualiza (cuenta los elegidos).
function ReglasElementales.ObjetivosPulso(
	centro: Vector3,
	candidatos: { Candidato },
	maxObjetivos: number,
	impactos: { [any]: number },
	maxImpactos: number
): { Candidato }
	local lista: { Candidato } = {}
	for _, c in candidatos do
		if c.Valido and (impactos[c.Clave] or 0) < maxImpactos then
			table.insert(lista, c)
		end
	end
	table.sort(lista, function(a, b)
		return (a.Posicion - centro).Magnitude < (b.Posicion - centro).Magnitude
	end)
	local salida: { Candidato } = {}
	for i = 1, math.min(#lista, math.max(0, math.floor(maxObjetivos))) do
		local c = lista[i]
		impactos[c.Clave] = (impactos[c.Clave] or 0) + 1
		table.insert(salida, c)
	end
	return salida
end

-- Un paso de arrastre hacia el centro (plano): como mucho `paso` studs y sin
-- pasarse del centro (queda a `cerca` de él).
function ReglasElementales.Arrastre(pos: Vector3, centro: Vector3, paso: number, cerca: number): Vector3?
	local v = Vector3.new(centro.X - pos.X, 0, centro.Z - pos.Z)
	local d = v.Magnitude
	if d <= cerca or paso <= 0 then
		return nil
	end
	local mover = math.min(paso, d - cerca)
	return pos + v.Unit * mover
end

-- Punto de una habilidad apuntada, acotado al alcance (nunca más lejos que
-- `alcance` del lanzador, en el plano).
function ReglasElementales.PuntoAcotado(desde: Vector3, punto: Vector3, alcance: number): Vector3
	local v = punto - desde
	local plano = Vector3.new(v.X, 0, v.Z)
	if plano.Magnitude <= alcance then
		return punto
	end
	local p = desde + plano.Unit * alcance
	return Vector3.new(p.X, punto.Y, p.Z)
end

-- Dosis a contagiar: las del origen, con tope.
function ReglasElementales.DosisContagio(dosisOrigen: number, maximo: number): number
	if dosisOrigen ~= dosisOrigen then
		return 0
	end
	return math.clamp(math.floor(dosisOrigen), 0, math.max(0, math.floor(maximo)))
end

return ReglasElementales
