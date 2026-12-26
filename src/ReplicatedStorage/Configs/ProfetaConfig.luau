--!strict
-- ProfetaConfig: el Profeta (antes Buffer), orden del 25/12 (docs/profeta.md).
-- Maestro de Auras / Oráculo: bendiciones individuales y de Party, auras
-- largas, targeting inteligente y seis legendarias. No transfiere maná, no
-- revive, no usa Fe ni tótems.
--
-- 30 habilidades PROFETA_001–030, 8/8/8/6. Golpe Rúnico (001) lo resuelve el
-- motor con su daño histórico; el resto, ProfetaManager. Los números, en
-- ProfetaBalanceConfig.

local Tipos = require(script.Parent.HabilidadTipos)
local B = require(script.Parent.ProfetaBalanceConfig)

local CLASE = "Profeta"

type Forma = "Enemigo" | "Bendicion" | "Grupo" | "Propio" | "Diez"

type Entrada = {
	Id: string,
	Nombre: string,
	Descripcion: string,
	Calidad: Tipos.Calidad,
	Forma: Forma,
	Especial: string?,
}

local entradas: { Entrada } = {
	-- I · Básicas
	{
		Id = "PROFETA_001",
		Nombre = "Golpe Rúnico",
		Descripcion = "Descarga rúnica: daño mágico 9 + 0,7 × Poder. 30 studs.",
		Calidad = "Comun",
		Forma = "Enemigo",
	},
	{
		Id = "PROFETA_002",
		Nombre = "Bendición de Fuerza",
		Descripcion = "+15 % de ataque físico durante 30 s a vos, a un aliado de tu Party o al que más lo aproveche.",
		Calidad = "Comun",
		Forma = "Bendicion",
	},
	{
		Id = "PROFETA_003",
		Nombre = "Bendición de Sabiduría",
		Descripcion = "+15 % de poder mágico durante 30 s.",
		Calidad = "Comun",
		Forma = "Bendicion",
	},
	{
		Id = "PROFETA_004",
		Nombre = "Bendición de Fortaleza",
		Descripcion = "+15 % de defensa física durante 45 s.",
		Calidad = "Comun",
		Forma = "Bendicion",
	},
	{
		Id = "PROFETA_005",
		Nombre = "Bendición de Resistencia Mágica",
		Descripcion = "+15 % de resistencia mágica durante 45 s.",
		Calidad = "Inusual",
		Forma = "Bendicion",
	},
	{
		Id = "PROFETA_006",
		Nombre = "Bendición de Agilidad",
		Descripcion = "+10 % de velocidad de movimiento y +5 pp de evasión durante 30 s.",
		Calidad = "Inusual",
		Forma = "Bendicion",
	},
	{
		Id = "PROFETA_007",
		Nombre = "Bendición de Precisión",
		Descripcion = "+10 pp de probabilidad de impacto durante 30 s.",
		Calidad = "Inusual",
		Forma = "Bendicion",
	},
	{
		Id = "PROFETA_008",
		Nombre = "Bendición de Vitalidad",
		Descripcion = "+10 % de vida máxima y +15 % de regeneración natural de vida durante 45 s. No cura.",
		Calidad = "Inusual",
		Forma = "Bendicion",
	},
	-- II · Avanzadas
	{
		Id = "PROFETA_009",
		Nombre = "Aura de Fuerza",
		Descripcion = "+20 % de ataque físico a vos y tu Party (25 studs) durante 10 min.",
		Calidad = "Rara",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_010",
		Nombre = "Aura de Protección",
		Descripcion = "+25 % de defensa física a vos y tu Party (25 studs) durante 10 min.",
		Calidad = "Rara",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_011",
		Nombre = "Inspiración",
		Descripcion = "+30 % de poder durante 45 s y una cura de 10 + 0,5 × Poder, una vez por aliado (25 studs).",
		Calidad = "Rara",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_012",
		Nombre = "Aura de Celeridad",
		Descripcion = "+15 % de velocidad de ataque y de casteo (30 studs) durante 10 min.",
		Calidad = "Rara",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_013",
		Nombre = "Aura de Concentración",
		Descripcion = "−10 % al costo de lanzamientos de la Party y +20 % de regeneración de maná solo para vos, 10 min.",
		Calidad = "Rara",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_014",
		Nombre = "Aura de Resistencia Elemental",
		Descripcion = "+20 % de resistencia elemental (30 studs) durante 10 min. Nunca da inmunidad.",
		Calidad = "Rara",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_015",
		Nombre = "Bendición del Guerrero",
		Descripcion = "+20 % de ataque, +15 % de velocidad de ataque y +5 pp de crítico físico (35 studs), 45 s.",
		Calidad = "Rara",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_016",
		Nombre = "Bendición del Hechicero",
		Descripcion = "+20 % de poder, +15 % de velocidad de casteo y +5 pp de crítico mágico (35 studs), 45 s.",
		Calidad = "Rara",
		Forma = "Grupo",
	},
	-- III · Épicas
	{
		Id = "PROFETA_017",
		Nombre = "Aura de Supremacía Física",
		Descripcion = "+30 % de ataque, +20 % de velocidad de ataque y +10 pp de crítico físico (40 studs), 15 min.",
		Calidad = "Epica",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_018",
		Nombre = "Aura de Supremacía Arcana",
		Descripcion = "+30 % de poder, +20 % de velocidad de casteo y +10 pp de crítico mágico (40 studs), 15 min.",
		Calidad = "Epica",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_019",
		Nombre = "Aura de la Fortaleza Eterna",
		Descripcion = "+30 % de defensa física y mágica y +15 % de vida máxima (40 studs), 15 min.",
		Calidad = "Epica",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_020",
		Nombre = "Aura de Renovación Espiritual",
		Descripcion = "+25 % de regeneración de vida a la Party y +30 % de maná solo para vos (40 studs), 15 min.",
		Calidad = "Epica",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_021",
		Nombre = "Purificación Colectiva",
		Descripcion = "Quita hasta 3 debuffs disipables a cada aliado (35 studs) y acorta un 25 % los nuevos durante 30 s.",
		Calidad = "Epica",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_022",
		Nombre = "Consagración de Batalla",
		Descripcion = "+15 % de daño final físico y mágico y +10 pp de precisión (40 studs), 45 s.",
		Calidad = "Epica",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_023",
		Nombre = "Profecía de Supervivencia",
		Descripcion = "−15 % de daño recibido, −15 % de duración de controles y +20 % de regeneración de vida (40 studs), 45 s.",
		Calidad = "Epica",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_024",
		Nombre = "Revelación del Destino",
		Descripcion = "+15 pp de precisión, +10 pp de evasión y +10 pp de crítico (40 studs), 30 s.",
		Calidad = "Epica",
		Forma = "Grupo",
	},
	-- IV · Legendarias
	{
		Id = "PROFETA_025",
		Nombre = "Avatar del Profeta",
		Descripcion = "30 s: tus bendiciones nuevas valen ×1,25, llegan ×1,5 más lejos y tu soporte cuesta la mitad.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Especial = "PR_Avatar",
	},
	{
		Id = "PROFETA_026",
		Nombre = "Profecía de la Victoria",
		Descripcion = "+35 % de ataque y poder, +20 % de velocidad de ataque y casteo, +10 pp de crítico (50 studs), 45 s.",
		Calidad = "Legendaria",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_027",
		Nombre = "Bendición de los Inmortales",
		Descripcion = "+25 % de vida máxima, +35 % de defensa física y mágica, −15 % de daño recibido (50 studs), 45 s.",
		Calidad = "Legendaria",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_028",
		Nombre = "Comunión Divina",
		Descripcion = "−30 % al costo de lanzamientos, +30 % de regeneración de vida, +20 % de casteo y +50 % de maná solo para vos, 45 s.",
		Calidad = "Legendaria",
		Forma = "Grupo",
	},
	{
		Id = "PROFETA_029",
		Nombre = "Pacto de la Eternidad",
		Descripcion = "Alarga un 50 % lo que les queda a las bendiciones de tu Party (una vez cada una) y las protege 30 s.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Especial = "PR_Pacto",
	},
	{
		Id = "PROFETA_030",
		Nombre = "El Legado del Primer Profeta",
		Descripcion = "A cada aliado (60 studs), el paquete que más le sirve: físico, mágico, defensivo o de soporte, 45 s.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Especial = "PR_Legado",
	},
	-- V · Bendiciones de 10 minutos (pedido del 25/12)
	{
		Id = "PROFETA_031",
		Nombre = "Might",
		Descripcion = "+15 % de ataque físico. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_032",
		Nombre = "Shield",
		Descripcion = "+15 % de defensa física. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_033",
		Nombre = "Wind Walk",
		Descripcion = "+20 % de velocidad de movimiento. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_034",
		Nombre = "Concentration",
		Descripcion = "30 % de probabilidad de que un golpe no te corte el casteo. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_035",
		Nombre = "Focus",
		Descripcion = "+5 pp de crítico físico. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_036",
		Nombre = "Mental Shield",
		Descripcion = "40 % de resistir sueño, miedo e inmovilización. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_037",
		Nombre = "Kiss of Eva",
		Descripcion = "Aguantás el doble de tiempo la respiración bajo el agua. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_038",
		Nombre = "Regeneration",
		Descripcion = "+20 % de regeneración natural de vida. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_039",
		Nombre = "Resist Aqua",
		Descripcion = "+15 % de resistencia al agua. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_040",
		Nombre = "Acumen",
		Descripcion = "+20 % de velocidad de casteo. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_041",
		Nombre = "Haste",
		Descripcion = "+20 % de velocidad de ataque. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_042",
		Nombre = "Death Whisper",
		Descripcion = "+30 % de daño crítico. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_043",
		Nombre = "Guidance",
		Descripcion = "+8 pp de precisión. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_044",
		Nombre = "Bless the Body",
		Descripcion = "+15 % de vida máxima (no cura). 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_045",
		Nombre = "Bless the Soul",
		Descripcion = "+15 % de maná máximo (no da maná). 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_046",
		Nombre = "Berserker Spirit",
		Descripcion = "+8 % ataque, +16 % poder, +8 % velocidad de ataque, casteo y movimiento; −10 % defensa y −4 pp evasión. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_047",
		Nombre = "Magic Barrier",
		Descripcion = "+20 % de defensa mágica. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_048",
		Nombre = "Agility",
		Descripcion = "+4 pp de evasión. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_049",
		Nombre = "Invigor",
		Descripcion = "−30 % de daño de sangrado. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_050",
		Nombre = "Vitalize",
		Descripcion = "Cura 30 + Poder y quita veneno y sangrado.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Vitalizar",
	},
	{
		Id = "PROFETA_051",
		Nombre = "Return",
		Descripcion = "Vuelve a la ciudad más cercana (5 s, fuera de combate). Sin selección, con tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Retorno",
	},
	{
		Id = "PROFETA_052",
		Nombre = "Resist Fire",
		Descripcion = "+15 % de resistencia al fuego. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_053",
		Nombre = "Resist Wind",
		Descripcion = "+15 % de resistencia al viento. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_054",
		Nombre = "Resist Poison",
		Descripcion = "+15 % de resistencia al veneno. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_055",
		Nombre = "Resist Shock",
		Descripcion = "−30 % de duración de aturdimientos. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_056",
		Nombre = "Holy Weapon",
		Descripcion = "Los golpes físicos son de elemento Sagrado. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_057",
		Nombre = "Greater Might",
		Descripcion = "+25 % de ataque físico. Excluye a Greater Shield. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_058",
		Nombre = "Greater Shield",
		Descripcion = "+25 % de defensa física. Excluye a Greater Might. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_059",
		Nombre = "Elemental Protection",
		Descripcion = "+10 % de resistencia a fuego, agua, viento y tierra. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_060",
		Nombre = "Arcane Protection",
		Descripcion = "−20 % de duración de debuffs y la mitad de probabilidad de que te cancelen un buff. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_061",
		Nombre = "Divine Protection",
		Descripcion = "+15 % de resistencia a Sagrado y Oscuridad. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
	{
		Id = "PROFETA_062",
		Nombre = "Counter Critical",
		Descripcion = "−30 % de daño crítico recibido; un golpe fuerte duplica tu daño crítico 8 s. 10 min. Sin selección, a vos y tu Party.",
		Calidad = "Inusual",
		Forma = "Diez",
		Especial = "PR_Diez",
	},
}

local categorias = {
	{ Nombre = "I · Básicas", Recarga = "2-3 s" },
	{ Nombre = "II · Avanzadas", Recarga = "2 min" },
	{ Nombre = "III · Épicas", Recarga = "10 min" },
	{ Nombre = "IV · Legendarias", Recarga = "20 min" },
}

-- Categorías aparte de las cuatro barras (no traen barra ni teclas: se ponen
-- en las barras 2 a 6). Las muestra la ventana de Habilidades.
local categoriasExtra = {
	[5] = { Nombre = "V · Bendiciones de 10 min", Recarga = "4 s" },
}

local RECARGAS = { 0, 120, 600, 1200 }

local function radioDe(id: string): number?
	local n = tonumber(string.sub(id, -3))
	if n and n >= 31 then
		return B.RadioDiez
	end
	if id == "PROFETA_029" then
		return B.Pacto.Radio
	elseif id == "PROFETA_030" then
		return B.Legado.Radio
	end
	local f = B.Fichas[id]
	return if f then f.Radio else nil
end

local function costoDiez(id: string): number
	if id == "PROFETA_050" then
		return B.Vitalizar.Costo
	elseif id == "PROFETA_051" then
		return B.Retorno.Costo
	end
	return B.Diez[id].Costo
end

local function recargaDiez(id: string): number
	if id == "PROFETA_050" then
		return B.Vitalizar.Recarga
	elseif id == "PROFETA_051" then
		return B.Retorno.Recarga
	end
	return B.RecargaDiez
end

local habilidades: { Tipos.Habilidad } = {}
for i, e in entradas do
	local forma = e.Forma
	local cat = if forma == "Diez" then 5 elseif i <= 8 then 1 elseif i <= 16 then 2 elseif i <= 24 then 3 else 4
	local golpe = forma == "Enemigo"
	habilidades[i] = {
		Id = e.Id,
		Ref = e.Id,
		Numero = i,
		Nombre = e.Nombre,
		Descripcion = e.Descripcion,
		Calidad = e.Calidad,
		Categoria = cat,
		CostoMana = if forma == "Diez" then costoDiez(e.Id) else B.Costo[e.Id],
		Cooldown = if forma == "Diez" then recargaDiez(e.Id) elseif cat == 1 then B.RecargaCatI[e.Id] else RECARGAS[cat],
		RecargaExacta = cat > 1 and cat < 5,
		Rango = if golpe
			then B.GolpeRunico.Rango
			elseif forma == "Bendicion" then B.AlcanceBendicion
			elseif forma == "Diez" then B.AlcanceDiez
			else 0,
		TiempoCasteo = if e.Id == "PROFETA_051" then B.Retorno.Casteo else 0,
		Objetivo = if golpe then "Enemigo" else "Propio",
		Radio = radioDe(e.Id),
		Efectos = if golpe
			then {
				{
					Tipo = "Danio",
					Escuela = "Magico",
					Base = B.GolpeRunico.Base,
					Escala = "Poder",
					Factor = B.GolpeRunico.Factor,
				} :: Tipos.Efecto,
			}
			else {},
		Especial = if golpe
			then nil
			elseif e.Especial then e.Especial
			elseif forma == "Bendicion" then "PR_Bendicion"
			else "PR_Grupo",
		ResuelveEspecial = if golpe then nil else true,
		-- Las bendiciones individuales validan su objetivo en el Profeta:
		-- sin selección eligen solas; una selección inválida se rechaza.
		ObjetivoLibre = if forma == "Bendicion" or forma == "Diez" then true else nil,
		MismaInstancia = true,
		AtaqueBasico = if golpe then true else nil,
		RompeSigilo = golpe,
	}
end

-- Ids viejos del Buffer -> canónicos (las cuatro de siempre).
local LEGADO: { [string]: string } = {
	GolpeRunico = "PROFETA_001",
	AuraFuerza = "PROFETA_009",
	AuraProteccion = "PROFETA_010",
	Inspiracion = "PROFETA_011",
}

return {
	ClaseId = CLASE,
	Categorias = categorias,
	CategoriasExtra = categoriasExtra,
	Habilidades = habilidades,
	Legado = LEGADO,
	Balance = B,
}
