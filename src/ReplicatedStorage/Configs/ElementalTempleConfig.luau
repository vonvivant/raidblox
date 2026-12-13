--!strict
-- ElementalTempleConfig: el registro de los ocho templos del Mago Elemental y
-- el contrato de sus altares (docs/mago-elemental.md §4, docs/contratos-visuales.md).
--
-- Ningún templo está en el mundo todavía: no hay ciudades, Places ni altares
-- definidos para ellos (ZoneConfig tiene PlaceId = 0 en todas las zonas y
-- docs/registro-places.md no menciona templos). Por eso los ocho están
-- REGISTRADOS pero `Enabled = false`, sin zona ni PlaceId: no se inventan
-- ciudades, coordenadas ni assets. Cuando el diseñador coloque un altar:
--   1. Pieza (BasePart) con la etiqueta `AltarElemental` y los atributos
--      `TempleId` (una clave de abajo) y `ElementId` (el de ese templo).
--   2. Acá: `ZoneId` = la zona real (clave de ZoneConfig), `PlaceId` = el del
--      place publicado (distinto de 0) y `Enabled = true`.
-- El servidor valida el contrato al descubrir la pieza (ValidarAltar): una
-- etiqueta sola no legitima nada.
--
-- Pruebas: en la zona "Pruebas" (Studio o ModoPruebas) el servidor crea ocho
-- altares TEMPORALES de software para probadores (como los NPC de prueba), en
-- `Pruebas.Origen`. No son templos del mundo y no cuentan como colocados.

local ElementalTempleConfig = {}

export type Estado = "PendingPlacement" | "Enabled"

export type Templo = {
	TempleId: string,
	ElementId: string,
	Nombre: string,
	-- Ciudad/zona REAL donde va (clave de ZoneConfig). nil = sin decidir.
	ZoneId: string?,
	-- PlaceId del place publicado. 0 = sin crear.
	PlaceId: number,
	Enabled: boolean,
	Estado: Estado,
	-- Distancia máxima al altar para activar y confirmar (studs).
	RadioInteraccion: number,
	-- ¿Hace falta ver el altar (sin pared en el medio)?
	RequiereVision: boolean,
	-- ¿Se puede consagrar con el personaje en combate?
	PermiteEnCombate: boolean,
	-- Segundos entre activaciones del mismo jugador.
	Enfriamiento: number,
}

ElementalTempleConfig.Etiqueta = "AltarElemental"

local function templo(id: string, elemento: string, nombre: string): Templo
	return {
		TempleId = id,
		ElementId = elemento,
		Nombre = nombre,
		ZoneId = nil,
		PlaceId = 0,
		Enabled = false,
		Estado = "PendingPlacement",
		RadioInteraccion = 10,
		RequiereVision = true,
		PermiteEnCombate = false,
		Enfriamiento = 2,
	}
end

ElementalTempleConfig.Templos = {
	TEMPLE_FIRE = templo("TEMPLE_FIRE", "FIRE", "Templo del Fuego"),
	TEMPLE_AIR = templo("TEMPLE_AIR", "AIR", "Templo del Aire"),
	TEMPLE_EARTH = templo("TEMPLE_EARTH", "EARTH", "Templo de la Tierra"),
	TEMPLE_WATER = templo("TEMPLE_WATER", "WATER", "Templo del Agua"),
	TEMPLE_LIGHTNING = templo("TEMPLE_LIGHTNING", "LIGHTNING", "Templo del Rayo"),
	TEMPLE_LIFE = templo("TEMPLE_LIFE", "LIFE", "Templo de la Vida"),
	TEMPLE_DEATH = templo("TEMPLE_DEATH", "DEATH", "Templo de la Muerte"),
	TEMPLE_POISON = templo("TEMPLE_POISON", "POISON", "Templo del Veneno"),
} :: { [string]: Templo }

ElementalTempleConfig.Orden = {
	"TEMPLE_FIRE",
	"TEMPLE_AIR",
	"TEMPLE_EARTH",
	"TEMPLE_WATER",
	"TEMPLE_LIGHTNING",
	"TEMPLE_LIFE",
	"TEMPLE_DEATH",
	"TEMPLE_POISON",
}

-- Altares temporales de pruebas (solo zona "Pruebas" y solo probadores).
ElementalTempleConfig.Pruebas = {
	Habilitado = true,
	-- Una fila al sur del Banquero y el Mercader de pruebas (X 68/78, Z −52).
	Origen = Vector3.new(60, 0, -72),
	Separacion = 9,
	Radio = 10,
}

-- ¿Hay algún templo habilitado en el mundo? Sin ninguno, la clase no se
-- puede elegir fuera de las pruebas (no habría dónde consagrarse).
function ElementalTempleConfig.AlgunoHabilitado(): boolean
	for _, t in ElementalTempleConfig.Templos do
		if t.Enabled and t.Estado == "Enabled" and t.PlaceId ~= 0 and t.ZoneId ~= nil then
			return true
		end
	end
	return false
end

-- Templo de un elemento.
function ElementalTempleConfig.DeElemento(elemento: string): Templo?
	for _, id in ElementalTempleConfig.Orden do
		local t = ElementalTempleConfig.Templos[id]
		if t.ElementId == elemento then
			return t
		end
	end
	return nil
end

-- Atributos que trae una pieza etiquetada del mapa (lo que se lee del
-- Workspace, que cualquiera con Studio puede editar: por eso se valida).
export type Contrato = {
	TempleId: unknown,
	ElementId: unknown,
	ZoneId: unknown,
}

-- ¿Este altar del mapa es legítimo en este place? (templo, nil) o (nil, motivo).
-- `zonaActual` = ZoneManager.ZonaActual(); `placeId` = game.PlaceId.
function ElementalTempleConfig.ValidarAltar(c: Contrato, zonaActual: string?, placeId: number): (Templo?, string?)
	if typeof(c.TempleId) ~= "string" then
		return nil, "SIN_TEMPLE_ID"
	end
	local t = ElementalTempleConfig.Templos[c.TempleId :: string]
	if not t then
		return nil, "TEMPLE_ID_DESCONOCIDO"
	end
	if c.ElementId ~= t.ElementId then
		return nil, "ELEMENTO_NO_COINCIDE"
	end
	if not t.Enabled or t.Estado ~= "Enabled" then
		return nil, "TEMPLO_DESHABILITADO"
	end
	if not t.ZoneId or t.PlaceId == 0 then
		return nil, "SIN_PLACE"
	end
	if t.ZoneId ~= zonaActual or t.PlaceId ~= placeId then
		return nil, "OTRO_PLACE"
	end
	if c.ZoneId ~= nil and c.ZoneId ~= t.ZoneId then
		return nil, "ZONA_NO_COINCIDE"
	end
	return t, nil
end

-- Matriz de estado de los ocho (docs): REGISTRADO / ALTAR_COLOCADO /
-- PLACE_CONFIGURADO / PROBADO. Lo único que el código puede afirmar es que
-- está registrado y si tiene Place configurado; colocado y probado son
-- hechos del mundo y de Studio, que se anotan a mano en la documentación.
function ElementalTempleConfig.Matriz(): { { TempleId: string, Registrado: boolean, PlaceConfigurado: boolean } }
	local salida = {}
	for _, id in ElementalTempleConfig.Orden do
		local t = ElementalTempleConfig.Templos[id]
		table.insert(salida, {
			TempleId = id,
			Registrado = true,
			PlaceConfigurado = t.PlaceId ~= 0 and t.ZoneId ~= nil,
		})
	end
	return salida
end

return ElementalTempleConfig
