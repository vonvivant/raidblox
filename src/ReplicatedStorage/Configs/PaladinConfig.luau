--!strict
-- PaladinConfig: la clase Paladín («El Protector Absoluto», docs/paladin.md).
--
-- 30 habilidades en orden FIJO: el índice en `Habilidades` es el de
-- `UsarHabilidad` y nunca cambia (PALADIN_001 = 1 … PALADIN_030 = 30).
-- Categorías 8/8/8/6: I = 001–008, II = 009–016, III = 017–024, IV = 025–030.
-- Ninguna hace daño: protegen, mitigan, absorben, redirigen, previenen la
-- muerte, curan, purifican, provocan (amenaza sin golpe) y resucitan.
--
-- Solo los nombres y posiciones de PALADIN_013 (Resurrección Sagrada) y
-- PALADIN_026 (Resurrección Masiva Sagrada) son del diseño original; los otros
-- 28 son la propuesta de reconstrucción del prompt maestro (no se encontró un
-- catálogo anterior en el repo). Los números viven en PaladinBalanceConfig.
--
-- Todas están disponibles sin equipar; el servidor decide si se pueden usar
-- (maná, Fe, recarga, objetivo, escudo físico para la 001, estados).

local HabilidadTipos = require(script.Parent.HabilidadTipos)
local Balance = require(script.Parent.PaladinBalanceConfig)

type Habilidad = HabilidadTipos.Habilidad

export type Entrada = {
	Id: string,
	Nombre: string,
	Calidad: HabilidadTipos.Calidad,
	Tipo: string,
	Descripcion: string,
	Objetivo: HabilidadTipos.TipoObjetivo,
	Handler: string, -- "Motor" o el Especial PA_*
	-- Necesita un aliado de la Party distinto del Paladín (no se autolanza).
	SoloAliado: boolean?,
	-- Zona colocada en un punto (mira u objetivo).
	EnPunto: boolean?,
}

local PaladinConfig = {}

PaladinConfig.ClaseId = "Paladin"

PaladinConfig.Categorias = {
	{ Nombre = "I · Defensas básicas", Recarga = "2-3 s" },
	{ Nombre = "II · Protección avanzada", Recarga = "2 min" },
	{ Nombre = "III · Defensas épicas", Recarga = "10 min" },
	{ Nombre = "IV · Legendarias", Recarga = "20 min" },
}

PaladinConfig.RecargaCategoria = { [2] = 120, [3] = 600, [4] = 1200 } :: { [number]: number }
PaladinConfig.PorCategoria = { 8, 8, 8, 6 }
PaladinConfig.Resurrecciones = { Individual = "PALADIN_013", Masiva = "PALADIN_026" }

local CATALOGO: { Entrada } = {
	-- I
	{
		Id = "PALADIN_001",
		Nombre = "Guardia Devota",
		Calidad = "Comun",
		Tipo = "Defensa personal",
		Descripcion = "Guardia reforzada: más probabilidad de bloquear golpes físicos con el escudo equipado.",
		Objetivo = "Propio",
		Handler = "PA_Guardia",
	},
	{
		Id = "PALADIN_002",
		Nombre = "Escudo de Fe",
		Calidad = "Comun",
		Tipo = "Escudo individual",
		Descripcion = "Escudo de absorción sobre el Paladín o un aliado. La Fe lo agranda.",
		Objetivo = "Aliado",
		Handler = "PA_Escudo",
	},
	{
		Id = "PALADIN_003",
		Nombre = "Interposición Rápida",
		Calidad = "Inusual",
		Tipo = "Protección de aliado",
		Descripcion = "Durante unos segundos, el Paladín recibe parte del daño de un aliado cercano de su Party.",
		Objetivo = "Aliado",
		Handler = "PA_Redireccion",
		SoloAliado = true,
	},
	{
		Id = "PALADIN_004",
		Nombre = "Bendición de Vitalidad",
		Calidad = "Comun",
		Tipo = "Buff de vida",
		Descripcion = "Aumenta temporalmente la vida máxima de un aliado (conserva el porcentaje de vida).",
		Objetivo = "Aliado",
		Handler = "PA_VidaMax",
	},
	{
		Id = "PALADIN_005",
		Nombre = "Imposición de Manos Menor",
		Calidad = "Comun",
		Tipo = "Curación",
		Descripcion = "Cura a un aliado vivo. La Fe la potencia.",
		Objetivo = "Aliado",
		Handler = "PA_Cura",
	},
	{
		Id = "PALADIN_006",
		Nombre = "Postura del Bastión",
		Calidad = "Inusual",
		Tipo = "Mitigación",
		Descripcion = "Reduce el daño físico y mágico que recibe el Paladín por unos segundos.",
		Objetivo = "Propio",
		Handler = "PA_Mitigacion",
	},
	{
		Id = "PALADIN_007",
		Nombre = "Purificación Sagrada Menor",
		Calidad = "Inusual",
		Tipo = "Cleanse",
		Descripcion = "Quita un debilitamiento menor elegible de un aliado.",
		Objetivo = "Aliado",
		Handler = "PA_Limpiar",
	},
	{
		Id = "PALADIN_008",
		Nombre = "Provocación Protectora",
		Calidad = "Comun",
		Tipo = "Threat / Protección",
		Descripcion = "Atrae la atención de un enemigo hacia el Paladín sin golpearlo.",
		Objetivo = "Enemigo",
		Handler = "Motor",
	},
	-- II
	{
		Id = "PALADIN_009",
		Nombre = "Barrera de los Justos",
		Calidad = "Rara",
		Tipo = "Escudo AoE",
		Descripcion = "Escudos de absorción al Paladín y a su Party cercana.",
		Objetivo = "Propio",
		Handler = "PA_Party",
	},
	{
		Id = "PALADIN_010",
		Nombre = "Manto de Gracia",
		Calidad = "Rara",
		Tipo = "Mitigación grupal",
		Descripcion = "Menos daño físico y mágico para el Paladín y su Party cercana.",
		Objetivo = "Propio",
		Handler = "PA_Party",
	},
	{
		Id = "PALADIN_011",
		Nombre = "Vínculo del Custodio",
		Calidad = "Rara",
		Tipo = "Redirección de daño",
		Descripcion = "Vincula al Paladín con un aliado de su Party y asume parte de su daño, con un tope total.",
		Objetivo = "Aliado",
		Handler = "PA_Redireccion",
		SoloAliado = true,
	},
	{
		Id = "PALADIN_012",
		Nombre = "Consagración Protectora",
		Calidad = "Rara",
		Tipo = "Área defensiva",
		Descripcion = "Zona sagrada que cura de a poco y reduce el daño de la Party que está dentro.",
		Objetivo = "AreaAliados",
		Handler = "PA_Zona",
		EnPunto = true,
	},
	{
		Id = "PALADIN_013",
		Nombre = "Resurrección Sagrada",
		Calidad = "Rara",
		Tipo = "Resurrección individual",
		Descripcion = "Devuelve al combate a un aliado caído de la Party, cerca de donde cayó.",
		Objetivo = "Propio",
		Handler = "PA_Revivir",
	},
	{
		Id = "PALADIN_014",
		Nombre = "Juramento de Guardia",
		Calidad = "Rara",
		Tipo = "Protección individual",
		Descripcion = "Intercepta el siguiente golpe peligroso que reciba un aliado de la Party.",
		Objetivo = "Aliado",
		Handler = "PA_Redireccion",
		SoloAliado = true,
	},
	{
		Id = "PALADIN_015",
		Nombre = "Égida de Luz",
		Calidad = "Epica",
		Tipo = "Escudo mágico",
		Descripcion = "Barrera que solo absorbe daño mágico, con más capacidad.",
		Objetivo = "Aliado",
		Handler = "PA_Escudo",
	},
	{
		Id = "PALADIN_016",
		Nombre = "Expiación Protectora",
		Calidad = "Rara",
		Tipo = "Purificación grupal",
		Descripcion = "Quita los debilitamientos elegibles del Paladín y de su Party cercana.",
		Objetivo = "Propio",
		Handler = "PA_Party",
	},
	-- III
	{
		Id = "PALADIN_017",
		Nombre = "Bastión Inquebrantable",
		Calidad = "Epica",
		Tipo = "Defensa mayor",
		Descripcion = "Gran reducción de daño y resistencia a empujes por unos segundos.",
		Objetivo = "Propio",
		Handler = "PA_Mitigacion",
	},
	{
		Id = "PALADIN_018",
		Nombre = "Alas de Custodia",
		Calidad = "Epica",
		Tipo = "Protección móvil",
		Descripcion = "El Paladín llega junto a un aliado amenazado y lo escuda (sin atravesar paredes).",
		Objetivo = "Aliado",
		Handler = "PA_Alas",
		SoloAliado = true,
	},
	{
		Id = "PALADIN_019",
		Nombre = "Voto de Sacrificio",
		Calidad = "Epica",
		Tipo = "Redirección grupal",
		Descripcion = "El Paladín asume la mitad del daño de su Party cercana, con topes por golpe y total.",
		Objetivo = "Propio",
		Handler = "PA_Redireccion",
	},
	{
		Id = "PALADIN_020",
		Nombre = "Llama de Redención",
		Calidad = "Epica",
		Tipo = "Curación y purificación",
		Descripcion = "Pulso sagrado que cura y purifica a la Party cercana (no es un ataque).",
		Objetivo = "Propio",
		Handler = "PA_Party",
	},
	{
		Id = "PALADIN_021",
		Nombre = "Ciudadela de la Fe",
		Calidad = "Epica",
		Tipo = "Escudos grupales",
		Descripcion = "Fortificación sagrada: escudos y menos daño para la Party que está dentro.",
		Objetivo = "AreaAliados",
		Handler = "PA_Zona",
		EnPunto = true,
	},
	{
		Id = "PALADIN_022",
		Nombre = "Corazón de Mártir",
		Calidad = "Epica",
		Tipo = "Prevención de muerte individual",
		Descripcion = "Un aliado de la Party sobrevive a un golpe letal, una sola vez, mientras dure.",
		Objetivo = "Aliado",
		Handler = "PA_Prevencion",
	},
	{
		Id = "PALADIN_023",
		Nombre = "Guardia de los Caídos",
		Calidad = "Epica",
		Tipo = "Rescate defensivo",
		Descripcion = "Protege a un aliado en peligro: menos daño mientras esté con poca vida y, si cae, más tiempo para resucitarlo.",
		Objetivo = "Aliado",
		Handler = "PA_GuardiaCaidos",
		SoloAliado = true,
	},
	{
		Id = "PALADIN_024",
		Nombre = "Égida Celestial",
		Calidad = "Epica",
		Tipo = "Escudo supremo individual",
		Descripcion = "Escudo de absorción enorme sobre un aliado prioritario. La Fe lo agranda.",
		Objetivo = "Aliado",
		Handler = "PA_Escudo",
	},
	-- IV
	{
		Id = "PALADIN_025",
		Nombre = "Avatar del Protector Absoluto",
		Calidad = "Legendaria",
		Tipo = "Transformación defensiva",
		Descripcion = "Forma sagrada: mucha más defensa, mejor bloqueo, escudos potenciados e inmunidad a control.",
		Objetivo = "Propio",
		Handler = "PA_Avatar",
	},
	{
		Id = "PALADIN_026",
		Nombre = "Resurrección Masiva Sagrada",
		Calidad = "Legendaria",
		Tipo = "Resurrección masiva de Party",
		Descripcion = "Revive a los aliados caídos de la Party cerca de donde cayeron, en esta misma instancia.",
		Objetivo = "Propio",
		Handler = "PA_Revivir",
	},
	{
		Id = "PALADIN_027",
		Nombre = "Cúpula de Salvación",
		Calidad = "Legendaria",
		Tipo = "Protección absoluta temporal",
		Descripcion = "Cúpula sagrada: los aliados de la Party que están dentro sobreviven a un golpe letal (una vez cada uno).",
		Objetivo = "AreaAliados",
		Handler = "PA_Cupula",
		EnPunto = true,
	},
	{
		Id = "PALADIN_028",
		Nombre = "Juramento de Eternidad",
		Calidad = "Legendaria",
		Tipo = "Redirección suprema",
		Descripcion = "Vínculo con toda la Party cercana: el Paladín asume parte de su daño, con topes.",
		Objetivo = "Propio",
		Handler = "PA_Redireccion",
	},
	{
		Id = "PALADIN_029",
		Nombre = "Milagro de la Última Luz",
		Calidad = "Legendaria",
		Tipo = "Curación y purificación masiva",
		Descripcion = "Ola sagrada: gran curación, purificación y un escudo breve a la Party viva. No revive.",
		Objetivo = "Propio",
		Handler = "PA_Party",
	},
	{
		Id = "PALADIN_030",
		Nombre = "El Legado del Primer Paladín",
		Calidad = "Legendaria",
		Tipo = "Protección grupal suprema",
		Descripcion = "Más vida máxima, menos daño y escudos más fuertes para toda la Party cercana.",
		Objetivo = "Propio",
		Handler = "PA_Legado",
	},
}

local function categoriaDe(n: number): number
	if n <= 8 then
		return 1
	elseif n <= 16 then
		return 2
	elseif n <= 24 then
		return 3
	end
	return 4
end

local Habilidades: { Habilidad } = {}
local Entradas: { [string]: Entrada } = {}

for i, e in CATALOGO do
	local ficha = Balance.Fichas[e.Id]
	assert(ficha, `falta el balance de {e.Id}`)
	local cat = categoriaDe(i)
	local efectos: { HabilidadTipos.Efecto } = {}
	if e.Handler == "Motor" and ficha.Provocar then
		-- Provocación Protectora: amenaza por la regla común, sin golpe.
		table.insert(efectos, { Tipo = "Provocar", Duracion = ficha.Provocar })
	end
	local h: Habilidad = {
		Id = e.Id,
		Ref = e.Id,
		Numero = i,
		Nombre = e.Nombre,
		-- El costo de Fe se ve en la descripción (sale del mismo balance).
		Descripcion = e.Descripcion .. (if ficha.Fe > 0 then ` Fe: {ficha.Fe}.` else "") .. (if ficha.FeAmp > 0
			then ` Hasta {ficha.FeAmp} Fe más la potencia.`
			else ""),
		Calidad = e.Calidad,
		Categoria = cat,
		CostoMana = ficha.Mana,
		Cooldown = ficha.Cooldown,
		Rango = ficha.Rango,
		TiempoCasteo = ficha.Casteo,
		Objetivo = e.Objetivo,
		Centro = if e.EnPunto then "Objetivo" else nil,
		Radio = ficha.Radio,
		Efectos = efectos,
		ObjetivoOpcional = if e.EnPunto then true else nil,
		UsaApunte = if e.EnPunto or e.Handler == "PA_Revivir" then true else nil,
		Especial = if e.Handler ~= "Motor" then e.Handler else nil,
		ResuelveEspecial = if e.Handler ~= "Motor" then true else nil,
		RecargaExacta = if cat >= 2 then true else nil,
		MismaInstancia = true,
		-- Ninguna habilidad del Paladín es ofensiva: no rompe el sigilo propio.
		RompeSigilo = if e.Objetivo == "Enemigo" then nil else false,
	}
	table.insert(Habilidades, h)
	Entradas[e.Id] = e
end

PaladinConfig.Habilidades = Habilidades
PaladinConfig.Entradas = Entradas
PaladinConfig.Balance = Balance

function PaladinConfig.Indice(id: string): number?
	for i, h in Habilidades do
		if h.Id == id then
			return i
		end
	end
	return nil
end

return PaladinConfig
