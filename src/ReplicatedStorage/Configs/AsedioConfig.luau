--!strict
-- AsedioConfig: castillos de hermandad y asedios (NPC-039 Estratega de Asedio).
--
-- Un castillo es de **una hermandad a la vez y en todos los servidores**, igual
-- que una parcela es de un jugador: la verdad vive en un DataStore global y la
-- pelea por quedárselo es un asedio con horario.
--
-- Cómo se toma un castillo:
--   1. Un oficial o el líder de una hermandad **declara** el asedio pagando de
--      su propio oro. Queda agendado para unas horas más tarde.
--   2. En la ventana del asedio, los atacantes tienen que romper el **núcleo**
--      del castillo; los defensores, aguantar.
--   3. Si cae el núcleo, el castillo cambia de dueño. Si termina la ventana sin
--      que caiga, lo conserva quien lo tenía.
--
-- Lo que da tener un castillo: **acceso exclusivo** hasta el próximo asedio
-- (solo sus miembros pueden entrar; al resto el castillo los empuja afuera),
-- el estandarte de la hermandad y una **renta diaria al banco**. A propósito
-- **no da poder de combate**: un castillo lo gana la hermandad más organizada,
-- y si además pegara más fuerte, nadie se lo podría sacar nunca.
--
-- El exclusivo se cae solo en la ventana de un asedio: durante esos 30 minutos
-- entran los atacantes, que es de lo que se trata un asedio.
--
-- Son reglas puras: el servidor las usa para validar y cobrar, la ventana para
-- mostrar. Lo que decide siempre es el servidor.

export type Castillo = {
	Id: string,
	Nombre: string,
	Zona: string, -- id de ZoneConfig donde está
	Centro: Vector3, -- centro del castillo dentro de esa zona
	Renta: number, -- oro por día al banco de la hermandad dueña
	VidaNucleo: number, -- cuánto hay que romper para tomarlo
}

local Config = {}

Config.Castillos = {
	{
		Id = "Acero",
		Nombre = "Fortaleza de Acero",
		Zona = "CiudadPrincipal",
		Centro = Vector3.new(-180, 0, 140),
		Renta = 2500,
		VidaNucleo = 60000,
	},
	{
		Id = "Pinar",
		Nombre = "Bastión del Pinar",
		Zona = "Bosque",
		Centro = Vector3.new(210, 0, -160),
		Renta = 1800,
		VidaNucleo = 45000,
	},
	{
		Id = "Risco",
		Nombre = "Atalaya del Risco",
		Zona = "Bosque",
		Centro = Vector3.new(-240, 0, -210),
		Renta = 1200,
		VidaNucleo = 30000,
	},
} :: { Castillo }

-- Declarar un asedio: lo paga de su bolsillo quien lo organiza, no el banco de
-- la hermandad. Es a propósito: el banco es de todos y una guerra la decide
-- quien manda, así que la paga quien la decide.
Config.CostoDeclarar = 25000
Config.PermisoDeclarar = "Rangos" -- el permiso de hermandad que hace falta
Config.MiembrosMinimos = 4 -- una hermandad de dos no puede declarar un asedio

-- Horarios. El asedio se agenda con aviso para que los defensores puedan
-- juntarse: un asedio sorpresa sería solo una forma de robar castillos a las
-- cuatro de la mañana.
Config.AvisoHoras = 12 -- desde que se declara hasta que empieza
Config.AvisoEnStudioMinutos = 3 -- en Studio, para poder probarlo
Config.DuracionMinutos = 30 -- cuánto dura la ventana del asedio
Config.DuracionEnStudioMinutos = 5

-- Esperas, para que un castillo no sea una puerta giratoria.
Config.EsperaTrasAsedioHoras = 24 -- el mismo castillo no se puede volver a asediar
Config.EsperaDelDuenoHoras = 48 -- un castillo recién tomado no se puede declarar
Config.MaxAsediosPorHermandad = 1 -- asedios declarados a la vez

Config.TituloDueno = "Señor del Castillo" -- título para los miembros de la dueña

-- Radio del recinto exclusivo alrededor del centro del castillo. Afuera de la
-- ventana del asedio, solo entran los miembros de la hermandad dueña.
Config.RadioRecinto = 34
-- A dónde se saca a quien no puede entrar: hacia afuera del recinto.
Config.EmpujeAfuera = 12

-- ¿Puede estar dentro del recinto? Un castillo sin dueño es de todos; con
-- dueño, solo de su hermandad; y en la ventana del asedio entra cualquiera,
-- porque para eso se declaró.
function Config.PuedeEntrar(estado: Estado?, hermandad: string?, ahora: number): boolean
	if not estado or not estado.Dueno then
		return true
	end
	local asedio = estado.Asedio
	if asedio and Config.EnCurso(asedio.Empieza, asedio.Termina, ahora) then
		return true
	end
	return hermandad ~= nil and hermandad == estado.Dueno
end

function Config.Buscar(id: unknown): Castillo?
	if typeof(id) ~= "string" then
		return nil
	end
	for _, castillo in Config.Castillos do
		if castillo.Id == id then
			return castillo
		end
	end
	return nil
end

function Config.DeEstaZona(zona: string): { Castillo }
	local lista: { Castillo } = {}
	for _, castillo in Config.Castillos do
		if castillo.Zona == zona then
			table.insert(lista, castillo)
		end
	end
	return lista
end

-- Segundos entre declarar y que empiece, y cuánto dura la ventana.
function Config.Aviso(enStudio: boolean): number
	return if enStudio then Config.AvisoEnStudioMinutos * 60 else Config.AvisoHoras * 3600
end

function Config.Duracion(enStudio: boolean): number
	return if enStudio then Config.DuracionEnStudioMinutos * 60 else Config.DuracionMinutos * 60
end

-- ¿La ventana del asedio está abierta ahora?
function Config.EnCurso(empieza: number?, termina: number?, ahora: number): boolean
	if typeof(empieza) ~= "number" or typeof(termina) ~= "number" then
		return false
	end
	return ahora >= empieza and ahora < termina
end

-- Motivo por el que no se puede declarar (nil = se puede). Devuelve el motivo
-- para poder decirle al jugador qué le falta.
-- `registro` es lo que está guardado del castillo (nil = de nadie todavía).
export type Estado = {
	Dueno: string?, -- id de la hermandad dueña
	Desde: number?, -- cuándo lo tomó
	Asedio: { Hermandad: string, Empieza: number, Termina: number }?,
	UltimoAsedio: number?,
}

function Config.MotivoNoDeclarar(
	estado: Estado?,
	hermandad: string,
	miembros: number,
	oro: number,
	asediosActivos: number,
	ahora: number
): string?
	if miembros < Config.MiembrosMinimos then
		return `Hacen falta {Config.MiembrosMinimos} miembros en la hermandad para declarar un asedio.`
	end
	if oro < Config.CostoDeclarar then
		return `Declarar un asedio cuesta {Config.CostoDeclarar} de oro.`
	end
	if asediosActivos >= Config.MaxAsediosPorHermandad then
		return "Tu hermandad ya tiene un asedio declarado."
	end
	if not estado then
		return nil -- castillo de nadie: se puede reclamar
	end
	if estado.Dueno == hermandad then
		return "Ese castillo ya es de tu hermandad."
	end
	local asedio = estado.Asedio
	if asedio and ahora < asedio.Termina then
		return "Ese castillo ya tiene un asedio declarado."
	end
	if estado.UltimoAsedio and ahora - estado.UltimoAsedio < Config.EsperaTrasAsedioHoras * 3600 then
		local horas = math.ceil((Config.EsperaTrasAsedioHoras * 3600 - (ahora - estado.UltimoAsedio)) / 3600)
		return `Ese castillo acaba de ser asediado. Se puede volver a declarar en {horas} h.`
	end
	if estado.Dueno and estado.Desde and ahora - estado.Desde < Config.EsperaDelDuenoHoras * 3600 then
		local horas = math.ceil((Config.EsperaDelDuenoHoras * 3600 - (ahora - estado.Desde)) / 3600)
		return `Sus dueños lo tomaron hace poco. Se puede declarar en {horas} h.`
	end
	return nil
end

-- Renta de un día. Se paga una vez por día y por castillo: el id de la
-- operación lleva el día, así un reintento no paga dos veces.
function Config.RentaDe(castillo: Castillo): number
	return math.max(0, math.floor(castillo.Renta))
end

-- Número de día (UTC) para el id de la renta.
function Config.DiaDe(ahora: number): number
	return math.floor(ahora / 86400)
end

-- Texto corto del estado de un castillo, para la ventana y el cartel.
function Config.Texto(estado: Estado?, nombreDueno: string?, ahora: number): string
	local asedio = if estado then estado.Asedio else nil
	if asedio and Config.EnCurso(asedio.Empieza, asedio.Termina, ahora) then
		return "¡ASEDIO EN CURSO!"
	end
	if asedio and ahora < asedio.Empieza then
		local minutos = math.max(1, math.floor((asedio.Empieza - ahora) / 60))
		return `Asedio en {minutos} min`
	end
	if estado and estado.Dueno then
		return `De {nombreDueno or estado.Dueno}`
	end
	return "Sin dueño"
end

return Config
