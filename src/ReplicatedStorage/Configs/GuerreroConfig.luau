--!strict
-- GuerreroConfig: el Guerrero completo (orden del 22/12, docs/guerrero.md).
-- Berserker / duelista de filo: daño físico cuerpo a cuerpo, Furia, combos,
-- hemorragias, críticos y penetración. No tanquea (eso es el Protector), no
-- se oculta, no cura, no revive y no da maná.
--
-- 30 habilidades GUERRERO_001–030, 8/8/8/6. Las cuatro de siempre (Tajo,
-- Golpe Brutal, Torbellino, Grito de Guerra) conservan sus números y sus
-- recargas históricas (1,5 / 6 / 10 / 25 s) como excepciones de la Cat I; las
-- tres primeras las sigue resolviendo el motor con sus efectos. El resto lo
-- resuelve GuerreroManager (ResuelveEspecial). Los números, en
-- GuerreroBalanceConfig.

local Tipos = require(script.Parent.HabilidadTipos)
local B = require(script.Parent.GuerreroBalanceConfig)

local CLASE = "Guerrero"

type Forma = "Enemigo" | "Propio" | "Carga"

type Entrada = {
	Id: string,
	Nombre: string,
	Descripcion: string,
	Calidad: Tipos.Calidad,
	Forma: Forma,
	Especial: string?,
	Efectos: { Tipos.Efecto }?, -- las históricas que resuelve el motor
	Objetivo: Tipos.TipoObjetivo?,
	Radio: number?,
	Rango: number?,
	RequiereArma: { string }?,
}

local function danio(base: number, factor: number): Tipos.Efecto
	return { Tipo = "Danio", Escuela = "Fisico", Base = base, Escala = "Ataque", Factor = factor } :: Tipos.Efecto
end

local entradas: { Entrada } = {
	-- I · Básicas
	{
		Id = "GUERRERO_001",
		Nombre = "Tajo",
		Descripcion = "Ataque básico con el arma.",
		Calidad = "Comun",
		Forma = "Enemigo",
		Efectos = { danio(B.Tajo.Base, B.Tajo.Factor) },
	},
	{
		Id = "GUERRERO_002",
		Nombre = "Golpe Brutal",
		Descripcion = "Un golpe que hace mucho daño.",
		Calidad = "Inusual",
		Forma = "Enemigo",
		Efectos = { danio(B.GolpeBrutal.Base, B.GolpeBrutal.Factor) },
	},
	{
		Id = "GUERRERO_003",
		Nombre = "Torbellino",
		Descripcion = "Gira y golpea a todos los enemigos cercanos.",
		Calidad = "Inusual",
		Forma = "Propio",
		Objetivo = "AreaEnemigos",
		Radio = B.Torbellino.Radio,
		Efectos = { danio(B.Torbellino.Base, B.Torbellino.Factor) },
	},
	{
		Id = "GUERRERO_004",
		Nombre = "Grito de Guerra",
		Descripcion = "+25% de ataque para vos y tu Party cercana durante 8 s.",
		Calidad = "Inusual",
		Forma = "Propio",
		Radio = B.Grito.Radio,
		Especial = "GU_Grito",
	},
	{
		Id = "GUERRERO_005",
		Nombre = "Estocada Encadenada",
		Descripcion = "Estocada leve que suma 1 combo si impacta.",
		Calidad = "Comun",
		Forma = "Enemigo",
		Especial = "GU_Golpe",
	},
	{
		Id = "GUERRERO_006",
		Nombre = "Corte Desgarrante",
		Descripcion = "Corte que deja una dosis de hemorragia (hasta 5).",
		Calidad = "Inusual",
		Forma = "Enemigo",
		Especial = "GU_Golpe",
	},
	{
		Id = "GUERRERO_007",
		Nombre = "Paso Ofensivo",
		Descripcion = "Te acercás de un paso al enemigo, sin atravesar paredes.",
		Calidad = "Comun",
		Forma = "Carga",
		Especial = "GU_Paso",
	},
	{
		Id = "GUERRERO_008",
		Nombre = "Corte Ascendente",
		Descripcion = "Golpe que desequilibra un instante (no a jefes) y suma 1 combo.",
		Calidad = "Inusual",
		Forma = "Enemigo",
		Especial = "GU_Golpe",
	},
	-- II · Avanzadas (120 s)
	{
		Id = "GUERRERO_009",
		Nombre = "Herida Profunda",
		Descripcion = "Golpe pesado con 3 dosis de hemorragia. Cuesta Furia.",
		Calidad = "Rara",
		Forma = "Enemigo",
		Especial = "GU_Golpe",
	},
	{
		Id = "GUERRERO_010",
		Nombre = "Frenesí de Acero",
		Descripcion = "10 s: tus ataques recargan más rápido y ganás más Furia.",
		Calidad = "Rara",
		Forma = "Propio",
		Especial = "GU_Estado",
	},
	{
		Id = "GUERRERO_011",
		Nombre = "Barrido de Media Luna",
		Descripcion = "Barrido en un cono al frente (hasta 6 enemigos).",
		Calidad = "Rara",
		Forma = "Propio",
		Especial = "GU_MediaLuna",
	},
	{
		Id = "GUERRERO_012",
		Nombre = "Rompearmaduras",
		Descripcion = "Golpe que baja un 20 % la defensa del enemigo durante 10 s.",
		Calidad = "Rara",
		Forma = "Enemigo",
		Especial = "GU_Golpe",
	},
	{
		Id = "GUERRERO_013",
		Nombre = "Embestida del Duelista",
		Descripcion = "Cargás contra el enemigo y lo golpeás al llegar.",
		Calidad = "Rara",
		Forma = "Carga",
		Especial = "GU_Embestida",
	},
	{
		Id = "GUERRERO_014",
		Nombre = "Remate Sangriento",
		Descripcion = "Finalizador: gasta tus combos; más daño cuantos más gastes.",
		Calidad = "Rara",
		Forma = "Enemigo",
		Especial = "GU_Remate",
	},
	{
		Id = "GUERRERO_015",
		Nombre = "Cruce de Filos",
		Descripcion = "Dos cortes cruzados. Necesita las Dagas Gemelas.",
		Calidad = "Rara",
		Forma = "Enemigo",
		Especial = "GU_Cruce",
		RequiereArma = { "DagaDoble" },
	},
	{
		Id = "GUERRERO_016",
		Nombre = "Golpe Interruptor",
		Descripcion = "Golpe que corta el casteo del enemigo.",
		Calidad = "Rara",
		Forma = "Enemigo",
		Especial = "GU_Golpe",
	},
	-- III · Épicas (600 s)
	{
		Id = "GUERRERO_017",
		Nombre = "Danza de los Filos",
		Descripcion = "Seis cortes rápidos a tu alrededor.",
		Calidad = "Epica",
		Forma = "Propio",
		Radio = B.Danza.Radio,
		Especial = "GU_Secuencia",
	},
	{
		Id = "GUERRERO_018",
		Nombre = "Furia Desatada",
		Descripcion = "15 s: +20 % de daño físico, ataques más rápidos y más Furia.",
		Calidad = "Epica",
		Forma = "Propio",
		Especial = "GU_Estado",
	},
	{
		Id = "GUERRERO_019",
		Nombre = "Tormenta de Sangre",
		Descripcion = "Giros que cortan y dejan hemorragia a tu alrededor.",
		Calidad = "Epica",
		Forma = "Propio",
		Radio = B.TormentaSangre.Radio,
		Especial = "GU_Secuencia",
	},
	{
		Id = "GUERRERO_020",
		Nombre = "Ejecución Perforante",
		Descripcion = "Gran golpe que atraviesa parte de la armadura (menos contra jefes).",
		Calidad = "Epica",
		Forma = "Enemigo",
		Especial = "GU_Golpe",
	},
	{
		Id = "GUERRERO_021",
		Nombre = "Postura del Duelista Perfecto",
		Descripcion = "12 s: +15 % de crítico y un combo extra por golpe que suma.",
		Calidad = "Epica",
		Forma = "Propio",
		Especial = "GU_Estado",
	},
	{
		Id = "GUERRERO_022",
		Nombre = "Remolino Devastador",
		Descripcion = "Torbellino enorme (14 studs) que empuja a los que no son jefes.",
		Calidad = "Epica",
		Forma = "Propio",
		Radio = B.Remolino.Radio,
		Especial = "GU_Remolino",
	},
	{
		Id = "GUERRERO_023",
		Nombre = "Quebrantahuesos",
		Descripcion = "Golpe brutal que deja al enemigo un 40 % más lento durante 6 s.",
		Calidad = "Epica",
		Forma = "Enemigo",
		Especial = "GU_Golpe",
	},
	{
		Id = "GUERRERO_024",
		Nombre = "Juramento de Acero",
		Descripcion = "12 s: +15 % de daño físico para vos y tu Party cercana.",
		Calidad = "Epica",
		Forma = "Propio",
		Radio = B.Juramento.Radio,
		Especial = "GU_Juramento",
	},
	-- IV · Legendarias (1200 s)
	{
		Id = "GUERRERO_025",
		Nombre = "Avatar del Berserker",
		Descripcion = "20 s: +35 % de daño, ataques más rápidos, el doble de Furia y menos interrupciones.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Especial = "GU_Estado",
	},
	{
		Id = "GUERRERO_026",
		Nombre = "El Corte del Fin",
		Descripcion = "Gasta toda tu Furia (mínimo 50) y tus combos en un golpe final. Con tope contra jefes.",
		Calidad = "Legendaria",
		Forma = "Enemigo",
		Especial = "GU_CorteFin",
	},
	{
		Id = "GUERRERO_027",
		Nombre = "Tormenta de los Mil Filos",
		Descripcion = "Diez barridos seguidos a tu alrededor, con hemorragia.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Radio = B.MilFilos.Radio,
		Especial = "GU_Secuencia",
	},
	{
		Id = "GUERRERO_028",
		Nombre = "Dominio Absoluto del Duelo",
		Descripcion = "Marcás a un enemigo 15 s: contra él, más crítico, penetración y combos.",
		Calidad = "Legendaria",
		Forma = "Enemigo",
		Especial = "GU_Marca",
	},
	{
		Id = "GUERRERO_029",
		Nombre = "Apocalipsis de Hemorragias",
		Descripcion = "Detona tus hemorragias cerca: todo el daño que les quedaba, de golpe.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Radio = B.Apocalipsis.Radio,
		Especial = "GU_Apocalipsis",
	},
	{
		Id = "GUERRERO_030",
		Nombre = "El Legado del Primer Guerrero",
		Descripcion = "20 s: +30 % de daño, +15 % de crítico, combos y hemorragias extra, menos interrupciones.",
		Calidad = "Legendaria",
		Forma = "Propio",
		Especial = "GU_Estado",
	},
}

local categorias = {
	{ Nombre = "I · Básicas", Recarga = "1,5-25 s" },
	{ Nombre = "II · Avanzadas", Recarga = "2 min" },
	{ Nombre = "III · Épicas", Recarga = "10 min" },
	{ Nombre = "IV · Legendarias", Recarga = "20 min" },
}

local RECARGAS = { 0, 120, 600, 1200 }

local habilidades: { Tipos.Habilidad } = {}
for i, e in entradas do
	local cat = if i <= 8 then 1 elseif i <= 16 then 2 elseif i <= 24 then 3 else 4
	local recarga = if cat == 1 then B.RecargaCatI[e.Id] else RECARGAS[cat]
	local forma = e.Forma
	local motor = e.Efectos ~= nil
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
		Rango = if forma == "Enemigo" then (e.Rango or B.Rango) elseif forma == "Carga" then B.RangoCarga else 0,
		TiempoCasteo = 0,
		Objetivo = e.Objetivo or (if forma == "Propio" then "Propio" else "Enemigo"),
		Centro = if e.Objetivo == "AreaEnemigos" then "Propio" else nil,
		Radio = e.Radio,
		Efectos = e.Efectos or {},
		Especial = e.Especial,
		ResuelveEspecial = if motor then nil else true,
		MismaInstancia = true,
		RequiereArma = e.RequiereArma,
		UsaApunte = if e.Id == "GUERRERO_011" then true else nil,
		AtaqueBasico = if e.Id == "GUERRERO_001" then true else nil,
		RompeSigilo = if forma == "Propio"
				and e.Id ~= "GUERRERO_003"
				and e.Id ~= "GUERRERO_011"
				and e.Id ~= "GUERRERO_017"
				and e.Id ~= "GUERRERO_019"
				and e.Id ~= "GUERRERO_022"
				and e.Id ~= "GUERRERO_027"
				and e.Id ~= "GUERRERO_029"
			then false
			else true,
	}
end

-- Ids viejos -> canónicos (las cuatro de siempre, mismos números).
local LEGADO: { [string]: string } = {
	Tajo = "GUERRERO_001",
	GolpeBrutal = "GUERRERO_002",
	Torbellino = "GUERRERO_003",
	GritoGuerra = "GUERRERO_004",
}

return {
	ClaseId = CLASE,
	Categorias = categorias,
	Habilidades = habilidades,
	Legado = LEGADO,
	Balance = B,
}
