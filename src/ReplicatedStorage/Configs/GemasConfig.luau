--!strict
-- GemasConfig: las 100 piedras de Minería y las piezas de Joyería que se hacen
-- con ellas (pedido del 25/12, docs/gemas-joyeria.md).
--
-- * La lista va en orden de valor de mercado: puesto 1 = Diamante, puesto 100 =
--   Piedra pómez. El NIVEL de la piedra es al revés (101 - puesto): la pómez es
--   nivel 1 y el diamante nivel 100.
-- * Con Minería nivel N se pueden extraer piedras hasta el nivel N×2 (nivel 50:
--   todas; nivel 40: hasta la 80). Lo mismo rige para tallarlas y engarzarlas en
--   Joyería.
-- * Extraer no es seguro: cuanto más alto el nivel, más chance de que falle. La
--   curva va de 100% (pómez) a 2% (diamante, el piso). Si falla, la veta se
--   agota igual.
-- * Cada piedra existe en bruto (sale de la veta) y tallada (la hace Joyería).
--   Rubí, Amatista, Zafiro, Esmeralda y Diamante ya existían como gemas de la
--   Forja: su versión tallada es ese mismo ítem.
--
-- Los números de defensa mágica de la joyería son PROVISIONALES: el diseñador
-- va a definir los stats después. Están acá juntos para cambiarlos de una vez.

export type Gema = {
	Id: string, -- ítem tallado; el bruto es Id .. "Bruto" y la veta "Veta" .. Id
	Nombre: string,
	Puesto: number, -- 1..100, por valor de mercado
	Nivel: number, -- 1..100 (101 - Puesto)
	Grupo: number, -- 1..10 (Grupo 1 = alta joyería)
	Color: Color3,
}

export type TipoPieza = "Anillo" | "Aro" | "Collar" | "Brazalete"

export type Pieza = {
	Nombre: string,
	Ranura: string, -- primera ranura del grupo (Anillo1, Aro1, Collar, Brazalete1)
	Gemas: number, -- gemas talladas que lleva
	Metal: number, -- lingotes que lleva
	PesoDefensa: number, -- multiplicador de la defensa mágica provisional
}

-- { Id, Nombre, color hex }. Puesto = posición en esta lista.
local LISTA: { { string } } = {
	-- Grupo 1: alta joyería y ultra-lujo
	{ "Diamante", "Diamante", "E8F4FF" },
	{ "Rubi", "Rubí", "C4122F" },
	{ "Jadeita", "Jadeíta", "2E9E5B" },
	{ "Esmeralda", "Esmeralda", "1C8C4E" },
	{ "Zafiro", "Zafiro", "1F3FA8" },
	{ "Alejandrita", "Alejandrita", "4A7A6A" },
	{ "Opalo", "Ópalo", "8FA8C8" },
	{ "Espinela", "Espinela", "D4306A" },
	{ "Tanzanita", "Tanzanita", "4B3FA8" },
	{ "Crisoberilo", "Crisoberilo", "C8B040" },
	-- Grupo 2: gemas finas de gama alta
	{ "Aguamarina", "Aguamarina", "6EC6E0" },
	{ "Morganita", "Morganita", "F0B0B8" },
	{ "Turmalina", "Turmalina", "C84878" },
	{ "Kunzita", "Kunzita", "E8A8D8" },
	{ "Perla", "Perla", "F4EEE4" },
	{ "Heliodoro", "Heliodoro", "F0D040" },
	{ "Topacio", "Topacio", "E89A40" },
	{ "Circon", "Circón", "48A8D8" },
	{ "Granate", "Granate", "8C1A24" },
	{ "Peridoto", "Peridoto", "9CC838" },
	-- Grupo 3: semipreciosas muy valoradas y orgánicas finas
	{ "Coral", "Coral", "E85A48" },
	{ "Larimar", "Larimar", "7CC8E0" },
	{ "Sugilita", "Sugilita", "7A3A9A" },
	{ "Charoita", "Charoita", "8A58B0" },
	{ "Turquesa", "Turquesa", "40C0B8" },
	{ "Nefrita", "Nefrita", "4A8A58" },
	{ "Ambar", "Ámbar", "E09020" },
	{ "Lapislazuli", "Lapislázuli", "2A3A9A" },
	{ "PiedraLuna", "Piedra luna", "D8E4F0" },
	{ "Moldavita", "Moldavita", "5A8A30" },
	-- Grupo 4: semipreciosas clásicas
	{ "Amatista", "Amatista", "8A48B8" },
	{ "Citrino", "Citrino", "E8B830" },
	{ "Amatrino", "Amatrino", "B080A0" },
	{ "Crisoprasa", "Crisoprasa", "78C890" },
	{ "Malaquita", "Malaquita", "1E8A5A" },
	{ "Azurita", "Azurita", "1E4AA8" },
	{ "Rodocrosita", "Rodocrosita", "E07890" },
	{ "Labradorita", "Labradorita", "4A6A7A" },
	{ "PiedraSol", "Piedra sol", "E08848" },
	{ "Apatito", "Apatito", "30C8D8" },
	-- Grupo 5: minerales de colección y gemas decorativas medias
	{ "Cavansita", "Cavansita", "2A78D0" },
	{ "Fulgurita", "Fulgurita", "B8A888" },
	{ "Cianita", "Cianita", "4870C0" },
	{ "KyanitaNegra", "Kyanita negra", "2A2A30" },
	{ "Andalucita", "Andalucita", "8A6A40" },
	{ "Tectita", "Tectita", "3A3A28" },
	{ "Crisocola", "Crisocola", "30A8A0" },
	{ "Rodonita", "Rodonita", "D06878" },
	{ "OjoHalcon", "Ojo de halcón", "3A5A70" },
	{ "OjoTigre", "Ojo de tigre", "B07828" },
	-- Grupo 6: cuarzos, ágatas raras y minerales populares
	{ "CuarzoRutilado", "Cuarzo rutilado", "E0D0A0" },
	{ "AgataFuego", "Ágata fuego", "B85828" },
	{ "AgataBotsuana", "Ágata botsuana", "A89088" },
	{ "AgataAzul", "Ágata azul", "98B8D8" },
	{ "AgataMusgo", "Ágata musgo", "88A878" },
	{ "Sardonice", "Sardónice", "8A4A30" },
	{ "Heliotropo", "Heliotropo", "2A5A3A" },
	{ "Cornalina", "Cornalina", "D05A28" },
	{ "Onix", "Ónix", "1A1A1E" },
	{ "Azabache", "Azabache", "101012" },
	-- Grupo 7: cuarzos comunes, calcedonias y coleccionismo accesible
	{ "Amazonita", "Amazonita", "58C0A8" },
	{ "Sodalita", "Sodalita", "2A48A0" },
	{ "Shungita", "Shungita", "28282A" },
	{ "Fluorita", "Fluorita", "8A68C8" },
	{ "Celestina", "Celestina", "A8C8E8" },
	{ "CalcitaOptica", "Calcita óptica", "F0F0E8" },
	{ "Nacar", "Nácar", "E8E0D8" },
	{ "CuarzoAhumado", "Cuarzo ahumado", "6A5A48" },
	{ "Aventurina", "Cuarzo aventurina", "4AA868" },
	{ "CuarzoRosa", "Cuarzo rosa", "F0B8C8" },
	-- Grupo 8: rocas y minerales ornamentales accesibles
	{ "CuarzoCristal", "Cuarzo cristal", "E8F0F4" },
	{ "Calcedonia", "Calcedonia", "B8C0D0" },
	{ "Agata", "Ágata", "A87858" },
	{ "Jaspe", "Jaspe", "A86848" },
	{ "JaspeRojo", "Jaspe rojo", "A83828" },
	{ "JaspePaisaje", "Jaspe paisaje", "B89870" },
	{ "Selenita", "Selenita", "F0EEE8" },
	{ "RosaDesierto", "Rosa del desierto", "D0A878" },
	{ "Pirita", "Pirita", "C8B060" },
	{ "Hematita", "Hematita", "4A4448" },
	-- Grupo 9: minerales industriales y vidrios volcánicos
	{ "Magnetita", "Magnetita", "38383C" },
	{ "Galena", "Galena", "7A7C84" },
	{ "Baritina", "Baritina", "D8D0C0" },
	{ "Obsidiana", "Obsidiana", "18161C" },
	{ "ObsidianaCopoNieve", "Obsidiana copo de nieve", "3A383C" },
	{ "ObsidianaCaoba", "Obsidiana caoba", "5A2A20" },
	{ "Serpentina", "Serpentina", "6A8A50" },
	{ "Esteatita", "Esteatita", "A8A898" },
	{ "Marmol", "Mármol", "ECEAE4" },
	{ "Travertino", "Travertino", "D8C8A8" },
	-- Grupo 10: rocas de construcción y uso masivo
	{ "Granito", "Granito", "8A8480" },
	{ "Cuarcita", "Cuarcita", "D0CCC4" },
	{ "Pizarra", "Pizarra", "4A5058" },
	{ "Gneis", "Gneis", "7A7470" },
	{ "Basalto", "Basalto", "3A3A3C" },
	{ "Arenisca", "Arenisca", "C8A070" },
	{ "Caliza", "Caliza", "D8D0B8" },
	{ "Brecha", "Brecha", "8A6A58" },
	{ "Conglomerado", "Conglomerado", "8A7A68" },
	{ "PiedraPomez", "Piedra pómez", "C8C4BC" },
}

local GemasConfig = {}

GemasConfig.Total = #LISTA

-- Gemas talladas que ya existían como ítems (Forja, cajas, tiendas): se usan
-- tal cual, con su nombre y su precio.
GemasConfig.TalladasExistentes = { Rubi = true, Amatista = true, Zafiro = true, Esmeralda = true, Diamante = true }

-- Chance de que una extracción salga bien: 100% en el nivel 1, cae en curva y
-- llega al piso del 2% en el nivel 100. El exponente decide la forma: con 2.4
-- los grupos bajos son casi seguros y la caída fuerte queda en los altos
-- (granito ~100%, amatista ~59%, esmeralda ~10%, diamante 2%).
GemasConfig.Extraccion = {
	ExitoMinimo = 0.02,
	Exponente = 2.4,
	-- Experiencia de Minería por extracción: la completa si sale, esta parte si falla.
	XpSiFalla = 0.5,
}

-- Segundos hasta que la veta reaparece, por grupo (1 = el más raro).
GemasConfig.RespawnPorGrupo = { 600, 480, 360, 240, 180, 120, 90, 60, 45, 30 }

-- Base de metal de las piezas: hierro hasta el nivel 50, plata del 51 en adelante.
GemasConfig.MetalBajo = "Hierro" -- Lingote de Hierro
GemasConfig.MetalAlto = "LingotePlata"
GemasConfig.NivelMetalAlto = 51

GemasConfig.Piezas = {
	Anillo = { Nombre = "Anillo", Ranura = "Anillo1", Gemas = 1, Metal = 1, PesoDefensa = 1 },
	Aro = { Nombre = "Aro", Ranura = "Aro1", Gemas = 1, Metal = 1, PesoDefensa = 1 },
	Brazalete = { Nombre = "Brazalete", Ranura = "Brazalete1", Gemas = 2, Metal = 2, PesoDefensa = 1.5 },
	Collar = { Nombre = "Collar", Ranura = "Collar", Gemas = 3, Metal = 3, PesoDefensa = 2.5 },
} :: { [string]: Pieza }
local ORDEN_PIEZAS: { string } = { "Anillo", "Aro", "Brazalete", "Collar" }
GemasConfig.OrdenPiezas = ORDEN_PIEZAS

-- PROVISIONAL: defensa mágica por punto de nivel de la gema y de peso de la
-- pieza. Con 9 piezas de diamante (4 anillos, 2 aros, 2 brazaletes, 1 collar)
-- suma ~100 de defensa mágica.
GemasConfig.DefensaMagicaPorNivel = 0.087

local function hex(h: string): Color3
	return Color3.fromRGB(
		tonumber(string.sub(h, 1, 2), 16) or 0,
		tonumber(string.sub(h, 3, 4), 16) or 0,
		tonumber(string.sub(h, 5, 6), 16) or 0
	)
end

local lista: { Gema } = {}
local porId: { [string]: Gema } = {}
for puesto, fila in LISTA do
	local g: Gema = {
		Id = fila[1],
		Nombre = fila[2],
		Puesto = puesto,
		Nivel = GemasConfig.Total + 1 - puesto,
		Grupo = math.ceil(puesto / 10),
		Color = hex(fila[3]),
	}
	table.insert(lista, g)
	porId[g.Id] = g
end

-- Las 100 gemas en orden de valor (la primera es el Diamante).
GemasConfig.Lista = lista
GemasConfig.PorId = porId

function GemasConfig.IdBruto(id: string): string
	return id .. "Bruto"
end

function GemasConfig.IdVeta(id: string): string
	return "Veta" .. id
end

function GemasConfig.IdPieza(tipo: string, id: string): string
	return tipo .. id
end

-- Nivel de profesión (Minería o Joyería) que pide una piedra de ese nivel.
function GemasConfig.NivelProfesion(nivelPiedra: number): number
	return math.max(1, math.ceil(nivelPiedra / 2))
end

-- Nivel de piedra más alto que alcanza un nivel de profesión.
function GemasConfig.NivelPiedraMaximo(nivelProfesion: number): number
	return math.clamp(math.floor(nivelProfesion) * 2, 0, GemasConfig.Total)
end

-- 0..1: chance de que la extracción salga bien.
function GemasConfig.ProbabilidadExito(nivelPiedra: number): number
	local e = GemasConfig.Extraccion
	local x = math.clamp((nivelPiedra - 1) / (GemasConfig.Total - 1), 0, 1)
	return math.clamp(e.ExitoMinimo + (1 - e.ExitoMinimo) * (1 - x ^ e.Exponente), e.ExitoMinimo, 1)
end

function GemasConfig.Respawn(g: Gema): number
	return GemasConfig.RespawnPorGrupo[g.Grupo]
end

function GemasConfig.XpExtraccion(g: Gema): number
	return 6 + g.Nivel * 2
end

function GemasConfig.XpTallado(g: Gema): number
	return 4 + g.Nivel
end

function GemasConfig.XpPieza(g: Gema, tipo: string): number
	return math.floor((8 + g.Nivel * 1.5) * GemasConfig.Piezas[tipo].PesoDefensa)
end

function GemasConfig.Metal(g: Gema): string
	return if g.Nivel >= GemasConfig.NivelMetalAlto then GemasConfig.MetalAlto else GemasConfig.MetalBajo
end

-- Precios de venta al NPC (provisionales). La tallada vale el doble que la
-- bruta; las piezas, la suma de lo que llevan más la hechura.
function GemasConfig.PrecioTallada(g: Gema): number
	return math.max(2, math.floor(2 * 1.04 ^ g.Nivel + 0.5))
end

function GemasConfig.PrecioBruto(g: Gema): number
	return math.max(1, math.floor(GemasConfig.PrecioTallada(g) / 2))
end

function GemasConfig.PrecioPieza(g: Gema, tipo: string): number
	local p = GemasConfig.Piezas[tipo]
	return GemasConfig.PrecioTallada(g) * p.Gemas + p.Metal * 5 + 5
end

-- PROVISIONAL (ver arriba).
function GemasConfig.DefensaMagica(g: Gema, tipo: string): number
	return math.max(
		1,
		math.floor(GemasConfig.Piezas[tipo].PesoDefensa * g.Nivel * GemasConfig.DefensaMagicaPorNivel + 0.5)
	)
end

return GemasConfig
