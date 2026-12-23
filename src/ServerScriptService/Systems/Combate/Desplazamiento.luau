--!strict
-- Desplazamiento: mover un combatiente a un lugar seguro, decidido por el
-- servidor. Lo usan los saltos, retrocesos y empujes del Arquero, el dash y las
-- zonas que arrastran del Mago Elemental, la embestida y la Singularidad del
-- Summoner y las Alas de Custodia (018) del Paladín; los candidatos de destino salen de Geometria
-- (puro y probado). Es el único camino para mover a alguien por una habilidad.
--
-- Un destino es seguro si:
--   * el cuerpo no empieza metido en algo colisionable;
--   * una caja del ancho del cuerpo barre el camino de ida y de vuelta sin
--     tocar nada colisionable (paredes, rejas, puertas cerradas, límites de
--     mazmorra: todo es colisionable);
--   * hay suelo debajo, a no más de `CAIDA` studs abajo ni `SUBIDA` arriba
--     (no se sale del mapa ni se cae por un precipicio);
--   * entra el cuerpo (su tamaño real, acotado), a la misma altura sobre el
--     suelo que tenía, sin contar el suelo mismo.
--
-- Mover: a un jugador por AntiCheat.MoverAnclado (gracia anclada al destino:
-- en esa ventana no puede aparecer en otro lado); a un NPC, PivotTo del
-- servidor (su física es del servidor).
-- Los jefes, los anclados, los invulnerables y los inmunes a control no se
-- mueven (CombatManager.Desplazable).

local Workspace = game:GetService("Workspace")

local AntiCheat = require(script.Parent.Parent.AntiCheat)
local CombatManager = require(script.Parent.CombatManager)

type Combatiente = CombatManager.Combatiente

local Desplazamiento = {}

local CAIDA = 6 -- studs que puede bajar el suelo en el destino
local SUBIDA = 3 -- studs que puede subir
local CUERPO_MINIMO = Vector3.new(2, 4.5, 2)
local CUERPO_MAXIMO = Vector3.new(12, 20, 12)
local HOLGURA_PISO = 0.1 -- la caja del destino nunca baja de esto sobre el suelo

local paramsEscena = RaycastParams.new()
paramsEscena.FilterType = Enum.RaycastFilterType.Exclude
paramsEscena.RespectCanCollide = true
local paramsCaja = OverlapParams.new()
paramsCaja.FilterType = Enum.RaycastFilterType.Exclude
paramsCaja.RespectCanCollide = true

-- Tamaño del cuerpo del combatiente (un NPC grande no entra donde entra un
-- jugador), acotado.
local function cuerpoDe(c: Combatiente): Vector3
	local t = c.Modelo:GetExtentsSize()
	return Vector3.new(
		math.clamp(t.X, CUERPO_MINIMO.X, CUERPO_MAXIMO.X),
		math.clamp(t.Y, CUERPO_MINIMO.Y, CUERPO_MAXIMO.Y),
		math.clamp(t.Z, CUERPO_MINIMO.Z, CUERPO_MAXIMO.Z)
	)
end

-- El destino seguro para el combatiente `c` (que está en `desde`) en `punto`,
-- mirando hacia `mirar`. nil si no es seguro.
--
-- Contra atravesar paredes (los rayos no ven la pieza dentro de la que
-- empiezan y se escapan por rendijas):
--   * si el cuerpo ya está metido en algo colisionable en `desde` (un cliente
--     que se arrimó dentro de una pared), no hay desplazamiento;
--   * el camino se barre con una caja del ancho del cuerpo (Blockcast), en
--     ida y en vuelta.
-- `opciones`: cuánto puede subir y bajar el destino respecto de `desde` (por
-- defecto, SUBIDA y CAIDA: lo de un salto o un empujón; el gancho sube más).
-- Ignorar: modelos que no cuentan como obstáculo (el aliado al que se llega:
-- su propio cuerpo no es una pared). Sin esta opción, nada cambia.
export type Opciones = { Subida: number?, Caida: number?, Ignorar: { Instance }? }

function Desplazamiento.LugarSeguro(
	c: Combatiente,
	desde: Vector3,
	punto: Vector3,
	mirar: Vector3?,
	opciones: Opciones?
): CFrame?
	local subidaMax = if opciones and opciones.Subida then opciones.Subida else SUBIDA
	local caidaMax = if opciones and opciones.Caida then opciones.Caida else CAIDA
	local excluir: { Instance } = { c.Modelo }
	if opciones and opciones.Ignorar then
		for _, m in opciones.Ignorar do
			table.insert(excluir, m)
		end
	end
	paramsEscena.FilterDescendantsInstances = excluir
	paramsCaja.FilterDescendantsInstances = excluir
	local cuerpo = cuerpoDe(c)
	-- Caja de barrido algo más chica que el cuerpo: rozar el suelo o una
	-- pared al lado no cuenta como chocar.
	local seccion = Vector3.new(cuerpo.X * 0.8, cuerpo.Y * 0.6, cuerpo.Z * 0.8)
	if #Workspace:GetPartBoundsInBox(CFrame.new(desde), seccion, paramsCaja) > 0 then
		return nil
	end
	-- Altura de la raíz sobre el suelo, la de ahora (un NPC grande no queda
	-- medio enterrado).
	local sueloAhora = Workspace:Raycast(desde, Vector3.new(0, -(cuerpo.Y + caidaMax), 0), paramsEscena)
	local altura = if sueloAhora then math.clamp(desde.Y - sueloAhora.Position.Y, 1, cuerpo.Y) else 3
	-- El suelo se busca desde un poco arriba del punto (como mucho, la subida
	-- de un salto común): sobre una pared alta no se «encuentra» su techo.
	local sondeo = math.min(subidaMax, SUBIDA) + 1
	local suelo = Workspace:Raycast(
		punto + Vector3.new(0, sondeo, 0),
		Vector3.new(0, -(sondeo + caidaMax + altura + 2), 0),
		paramsEscena
	)
	if not suelo then
		return nil
	end
	local centro = suelo.Position + Vector3.new(0, altura, 0)
	if centro.Y - desde.Y > subidaMax + 0.5 or desde.Y - centro.Y > caidaMax + 0.5 then
		return nil
	end
	local camino = centro - desde
	if camino.Magnitude > 1e-3 then
		local subida = Vector3.new(0, 0.5, 0)
		if Workspace:Blockcast(CFrame.new(desde + subida), seccion, camino, paramsEscena) then
			return nil
		end
		if Workspace:Blockcast(CFrame.new(centro + subida), seccion, -camino, paramsEscena) then
			return nil
		end
	end
	-- El cuerpo tiene que entrar: la caja va centrada en la raíz, como
	-- siempre, pero nunca baja del suelo del destino. La raíz de un R15 está a
	-- 3 studs del piso, así que un cuerpo de 6 o más de alto (un báculo en la
	-- mano lo alcanza) rozaba el piso y se rechazaba un destino llano: lo
	-- encontró la QA del Geómetra (20/12). Recortar solo la parte de abajo
	-- nunca rechaza un destino que antes se aceptaba.
	local abajo = math.max(centro.Y - cuerpo.Y / 2, suelo.Position.Y + HOLGURA_PISO)
	local arriba = centro.Y + cuerpo.Y / 2
	local apoyado = Vector3.new(centro.X, (abajo + arriba) / 2, centro.Z)
	local caja = Vector3.new(cuerpo.X, math.max(0.1, arriba - abajo), cuerpo.Z)
	if #Workspace:GetPartBoundsInBox(CFrame.new(apoyado), caja, paramsCaja) > 0 then
		return nil
	end
	local hacia = mirar or (centro + camino)
	local plano = Vector3.new(hacia.X, centro.Y, hacia.Z)
	if (plano - centro).Magnitude < 1e-3 then
		return CFrame.new(centro)
	end
	return CFrame.lookAt(centro, plano)
end

-- Mueve al combatiente con la integración que le corresponde.
function Desplazamiento.Mover(c: Combatiente, destino: CFrame): boolean
	local player = c.Player
	if player then
		-- Anclado: durante la gracia el cliente no puede aparecer en otro lado.
		return AntiCheat.MoverAnclado(player, destino, 1)
	end
	if c.Raiz.Anchored then
		return false
	end
	c.Raiz.AssemblyLinearVelocity = Vector3.zero
	-- El destino es para la raíz; el pivote del modelo puede estar en otro
	-- lado (sin PrimaryPart), así que se conserva el desfase.
	local desfase = c.Raiz.CFrame:ToObjectSpace(c.Modelo:GetPivot())
	c.Modelo:PivotTo(destino * desfase)
	return true
end

return Desplazamiento
