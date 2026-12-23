--!strict
-- ChamanConfig: la decimosexta clase (orden del 22/12, docs/chaman.md).
-- Maestro de maldiciones y oráculo del caos: control, maldiciones, tótems
-- destructibles, debilitamiento y protección indirecta de la Party. No cura,
-- no revive y no da maná a nadie. La única fuente de daño de su catálogo es
-- el daño periódico leve del Tótem del Cataclismo (CHAMAN_017).
--
-- 30 habilidades CHAMAN_001–030, 8/8/8/6, con su calidad del catálogo (la
-- calidad no decide la categoría: 014 y 015 son Épicas de Cat II). Los
-- números están en ChamanBalanceConfig. Todas las resuelve ChamanManager
-- (ResuelveEspecial): el motor valida objetivo, costo, recarga y estado.

local Tipos = require(script.Parent.HabilidadTipos)
local B = require(script.Parent.ChamanBalanceConfig)

local CLASE = "Chaman"

-- Forma de lanzar: a un enemigo elegido, en un punto del suelo, alrededor
-- de uno mismo (o un cono al frente) o un tótem (punto del suelo).
type Forma = "Enemigo" | "Suelo" | "Propio" | "Totem"

type Entrada = {
	Id: string,
	Nombre: string,
	Descripcion: string,
	Calidad: Tipos.Calidad,
	Forma: Forma,
	Especial: string,
	Casteo: number?,
	Rango: number?,
}

local entradas: { Entrada } = {
	-- I · Maldiciones básicas y tótems menores
	{
		Id = "CHAMAN_001",
		Nombre = "Tótem de Ralentización",
		Descripcion = "Planta un tótem que ralentiza un 30 % a los enemigos a 12 studs, con un pulso por segundo.",
		Calidad = "Comun",
		Forma = "Totem",
		Especial = "CH_Totem",
	},
	{
		Id = "CHAMAN_002",
		Nombre = "Maldición de Fragilidad",
		Descripcion = "−20 % de defensa física al enemigo elegido durante 8 s.",
		Calidad = "Inusual",
		Forma = "Enemigo",
		Especial = "CH_Fragilidad",
	},
	{
		Id = "CHAMAN_003",
		Nombre = "Pulso de Torpeza",
		Descripcion = "Enemigos a 12 studs: su próxima recarga es un 30 % más larga (una vez, 10 s).",
		Calidad = "Comun",
		Forma = "Propio",
		Especial = "CH_Torpeza",
	},
	{
		Id = "CHAMAN_004",
		Nombre = "Tótem de Supresión Mágica",
		Descripcion = "Tótem que reduce un 15 % el daño mágico y la regeneración de maná de los enemigos a 12 studs.",
		Calidad = "Inusual",
		Forma = "Totem",
		Especial = "CH_Totem",
	},
	{
		Id = "CHAMAN_005",
		Nombre = "Hex de Desorientación",
		Descripcion = "Confunde a un enemigo 2,5 s: un monstruo ataca al azar; un jugador falla la mitad de sus golpes directos.",
		Calidad = "Inusual",
		Forma = "Enemigo",
		Especial = "CH_Hex",
	},
	{
		Id = "CHAMAN_006",
		Nombre = "Maldición de Debilidad Física",
		Descripcion = "−15 % al daño físico que inflige el enemigo elegido durante 6 s.",
		Calidad = "Comun",
		Forma = "Enemigo",
		Especial = "CH_Debilidad",
	},
	{
		Id = "CHAMAN_007",
		Nombre = "Onda de Desplazamiento",
		Descripcion = "Empuja a los enemigos a 11 studs. Los jefes no se mueven.",
		Calidad = "Inusual",
		Forma = "Propio",
		Especial = "CH_Onda",
	},
	{
		Id = "CHAMAN_008",
		Nombre = "Marca del Cazador de Espíritus",
		Descripcion = "Revela a los enemigos ocultos cerca del punto y les impide volver al sigilo durante 10 s.",
		Calidad = "Inusual",
		Forma = "Suelo",
		Especial = "CH_Marca",
	},
	-- II · Maldiciones avanzadas y control de grupo (120 s)
	{
		Id = "CHAMAN_009",
		Nombre = "Tótem de Silenciamiento",
		Descripcion = "Tótem que silencia a los enemigos a 15 studs mientras sigan cerca y el tótem en pie.",
		Calidad = "Rara",
		Forma = "Totem",
		Especial = "CH_Totem",
	},
	{
		Id = "CHAMAN_010",
		Nombre = "Cadena de Maldiciones",
		Descripcion = "La maldición salta entre hasta 4 enemigos distintos: −30 % de velocidad de ataque durante 8 s.",
		Calidad = "Rara",
		Forma = "Enemigo",
		Especial = "CH_Cadena",
	},
	{
		Id = "CHAMAN_011",
		Nombre = "Prisión de Raíces Espirituales",
		Descripcion = "Inmoviliza 4 s a los enemigos a 10 studs del punto.",
		Calidad = "Rara",
		Forma = "Suelo",
		Especial = "CH_Prision",
	},
	{
		Id = "CHAMAN_012",
		Nombre = "Vórtice de Corrupción",
		Descripcion = "Vórtice de 8 s: −35 % de defensa física y mágica a los enemigos dentro (14 studs).",
		Calidad = "Rara",
		Forma = "Suelo",
		Especial = "CH_Campo",
	},
	{
		Id = "CHAMAN_013",
		Nombre = "Tótem de Desarme",
		Descripcion = "Tótem que desarma 4 s a los enemigos cercanos, una aplicación cada vez que vence la anterior.",
		Calidad = "Rara",
		Forma = "Totem",
		Especial = "CH_Totem",
	},
	{
		Id = "CHAMAN_014",
		Nombre = "Maldición de Fatiga Extrema",
		Descripcion = "Enemigos a 12 studs: −50 % de velocidad de movimiento y de casteo durante 6 s.",
		Calidad = "Epica",
		Forma = "Propio",
		Especial = "CH_Fatiga",
	},
	{
		Id = "CHAMAN_015",
		Nombre = "Inversión de Estadísticas",
		Descripcion = "Neutraliza 5 s las mejoras de defensa de un élite o jefe. Sus buffs no se borran.",
		Calidad = "Epica",
		Forma = "Enemigo",
		Especial = "CH_Inversion",
	},
	{
		Id = "CHAMAN_016",
		Nombre = "Pulso de Conmoción",
		Descripcion = "Cono frontal de 70° y 25 studs: aturde 2 s.",
		Calidad = "Rara",
		Forma = "Propio",
		Especial = "CH_Conmocion",
	},
	-- III · Maldiciones épicas y control de zona (600 s)
	{
		Id = "CHAMAN_017",
		Nombre = "Tótem del Cataclismo Ancestral",
		Descripcion = "Tótem mayor de 10 s a 25 studs: ralentiza, −25 % de defensa física y daño leve cada segundo.",
		Calidad = "Epica",
		Forma = "Totem",
		Especial = "CH_Totem",
	},
	{
		Id = "CHAMAN_018",
		Nombre = "Dominio del Vacío Espiritual",
		Descripcion = "Zona de 12 s: los enemigos dentro no reciben curas de otros y tienen −50 % de defensas.",
		Calidad = "Epica",
		Forma = "Suelo",
		Especial = "CH_Campo",
	},
	{
		Id = "CHAMAN_019",
		Nombre = "Maldición Masiva de las Tinieblas",
		Descripcion = "Ciega 5 s a los enemigos cercanos: los monstruos pierden percepción y los golpes físicos fallan.",
		Calidad = "Epica",
		Forma = "Propio",
		Especial = "CH_Tinieblas",
	},
	{
		Id = "CHAMAN_020",
		Nombre = "Tormenta de Relámpagos Entorpecedores",
		Descripcion = "Canaliza 5 s (necesita un tótem): cada segundo inmoviliza brevemente a los enemigos cerca de tus tótems.",
		Calidad = "Epica",
		Forma = "Propio",
		Especial = "CH_Tormenta",
	},
	{
		Id = "CHAMAN_021",
		Nombre = "Invocación de Tótems Gemelos de Supresión",
		Descripcion = "Dos tótems de 10 s a 30 studs: −60 % de velocidad de ataque. Ocupan las dos plazas.",
		Calidad = "Epica",
		Forma = "Totem",
		Especial = "CH_Totem",
	},
	{
		Id = "CHAMAN_022",
		Nombre = "Rompe-Escudos Absoluto",
		Descripcion = "Rompe los escudos de absorción de los enemigos a 30 studs. Las barreras protegidas de jefe resisten.",
		Calidad = "Epica",
		Forma = "Propio",
		Especial = "CH_RompeEscudos",
	},
	{
		Id = "CHAMAN_023",
		Nombre = "Campo de Éxtasis Negativo",
		Descripcion = "Campo de 6 s a 17 studs: quien intente moverse queda paralizado un instante (con recarga interna).",
		Calidad = "Epica",
		Forma = "Suelo",
		Especial = "CH_Campo",
	},
	{
		Id = "CHAMAN_024",
		Nombre = "Aura de Vulnerabilidad Suprema",
		Descripcion = "Enemigos cercanos: +40 % de daño crítico recibido de tu Party durante 10 s.",
		Calidad = "Epica",
		Forma = "Propio",
		Especial = "CH_Vulnerabilidad",
	},
	-- IV · Legendarias del caos (1200 s)
	{
		Id = "CHAMAN_025",
		Nombre = "Avatar del Chamán del Caos",
		Descripcion = "20 s: hasta 4 tótems, tótems sin recarga y radios de maldición y tótem duplicados.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Especial = "CH_Avatar",
	},
	{
		Id = "CHAMAN_026",
		Nombre = "Apocalipsis de las Plagas Ancestrales",
		Descripcion = "15 s en el encuentro: parálisis y −80 % de defensas a los enemigos de tu instancia cercanos.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Especial = "CH_Apocalipsis",
	},
	{
		Id = "CHAMAN_027",
		Nombre = "Dominio Absoluto del Tiempo y el Espacio",
		Descripcion = "Congela 8 s a los enemigos a 40 studs. Ignora la resistencia común al control, no las fases protegidas.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Especial = "CH_Congelar",
	},
	{
		Id = "CHAMAN_028",
		Nombre = "El Juicio de los Espíritus Ancestrales",
		Descripcion = "Canaliza 6 s sobre un jefe: sus defensas y resistencias efectivas quedan en cero durante 12 s.",
		Calidad = "Legendaria",
		Forma = "Enemigo",
		Especial = "CH_Juicio",
		Casteo = B.Habilidad.CHAMAN_028.Casteo,
		Rango = B.Habilidad.CHAMAN_028.Rango,
	},
	{
		Id = "CHAMAN_029",
		Nombre = "Cúpula de Anulación Universal",
		Descripcion = "Cúpula de 12 s a 35 studs: los enemigos dentro no lanzan habilidades ni hechizos y van al 10 % de velocidad.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Especial = "CH_Cupula",
	},
	{
		Id = "CHAMAN_030",
		Nombre = "El Legado del Primer Chamán",
		Descripcion = "15 s: el daño que tus maldiciones evitan de verdad a tu Party se vuelve escudo para quien lo recibía.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Especial = "CH_Legado",
	},
}

local categorias = {
	{ Nombre = "I · Maldiciones y tótems menores", Recarga = "2,5-3 s" },
	{ Nombre = "II · Maldiciones avanzadas", Recarga = "2 min" },
	{ Nombre = "III · Control de zona", Recarga = "10 min" },
	{ Nombre = "IV · Legendarias del caos", Recarga = "20 min" },
}

local RECARGAS = { 0, 120, 600, 1200 }
-- Tótems: las seis invocaciones (CHAMAN_021 pone dos entidades).
local TOTEMS: { [string]: boolean } = {}

local habilidades: { Tipos.Habilidad } = {}
for i, e in entradas do
	local cat = if i <= 8 then 1 elseif i <= 16 then 2 elseif i <= 24 then 3 else 4
	local recarga = if cat == 1 then B.RecargaCatI[e.Id] else RECARGAS[cat]
	local forma = e.Forma
	if forma == "Totem" then
		TOTEMS[e.Id] = true
	end
	habilidades[i] = {
		Id = e.Id,
		Ref = e.Id,
		Numero = i,
		Nombre = e.Nombre,
		Descripcion = e.Descripcion,
		Calidad = e.Calidad,
		Categoria = cat,
		CostoMana = B.Costo[e.Id],
		Cooldown = recarga,
		RecargaExacta = cat > 1,
		Rango = if forma == "Enemigo"
			then (e.Rango or B.Rango)
			elseif forma == "Suelo" or forma == "Totem" then B.Colocacion
			else 0,
		TiempoCasteo = e.Casteo or 0,
		Objetivo = if forma == "Enemigo" then "Enemigo" else "Propio",
		Efectos = {},
		UsaApunte = if forma == "Suelo" or forma == "Totem" then true else nil,
		Especial = e.Especial,
		ResuelveEspecial = true,
		MismaInstancia = true,
	}
end

return {
	ClaseId = CLASE,
	Categorias = categorias,
	Habilidades = habilidades,
	Totems = TOTEMS,
	Balance = B,
}
