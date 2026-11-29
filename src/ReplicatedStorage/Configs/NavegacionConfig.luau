--!strict
-- NavegacionConfig: las rutas del Navegante (NPC-022).
--
-- Qué lo diferencia del Guardián de Portales, que ya existe: el Guardián te
-- lleva **al instante** y cobra según el nivel de la zona; el Navegante cobra
-- **bastante menos** pero su barco **sale cada tanto**, y hay que estar en el
-- muelle a esa hora. Es el canje clásico de transporte: barato y con horario,
-- o caro y en el momento.
--
-- El horario es el mismo en todos los servidores porque sale del reloj
-- (`os.time()`), no de cuándo arrancó cada servidor: "sale cada 5 minutos"
-- significa lo mismo para todos.
--
-- Son reglas puras: el servidor las usa para validar y cobrar, la ventana para
-- mostrar el horario. Lo que decide siempre es el servidor.

local ZoneConfig = require(script.Parent.ZoneConfig)

export type Ruta = {
	Id: string,
	Nombre: string,
	De: string, -- zona de salida (id de ZoneConfig)
	A: string, -- zona de llegada
	Costo: number,
	Cada: number, -- segundos entre salidas
	Vehiculo: string, -- qué es: "Barco", "Carro", "Dirigible"
}

local Config = {}

-- Cuánto antes de la salida se puede subir. Fuera de esa ventana el pasaje no
-- se vende: si no, se pagaría con diez minutos de anticipación y el jugador se
-- iría a otra parte.
Config.VentanaAbordaje = 60

-- A qué distancia del muelle hay que estar para subir.
Config.DistanciaMuelle = 25

Config.Rutas = {
	{
		Id = "CiudadBosque",
		Nombre = "Ciudad Principal → Bosque Susurrante",
		De = "CiudadPrincipal",
		A = "Bosque",
		Costo = 15,
		Cada = 300,
		Vehiculo = "Carro",
	},
	{
		Id = "BosqueCiudad",
		Nombre = "Bosque Susurrante → Ciudad Principal",
		De = "Bosque",
		A = "CiudadPrincipal",
		Costo = 15,
		Cada = 300,
		Vehiculo = "Carro",
	},
	{
		Id = "CiudadFuego",
		Nombre = "Ciudad Principal → Reino de Fuego",
		De = "CiudadPrincipal",
		A = "ReinoFuego",
		Costo = 60,
		Cada = 600,
		Vehiculo = "Barco",
	},
	{
		-- El pasaje de vuelta sale menos que el de ida porque el Guardián
		-- también cobra menos: cobra por el nivel de la zona de **llegada**, y
		-- volver a la ciudad es barato. Una prueba verifica que cada pasaje sea
		-- más barato que el portal al mismo destino.
		Id = "FuegoCiudad",
		Nombre = "Reino de Fuego → Ciudad Principal",
		De = "ReinoFuego",
		A = "CiudadPrincipal",
		Costo = 18,
		Cada = 600,
		Vehiculo = "Barco",
	},
} :: { Ruta }

function Config.Buscar(id: unknown): Ruta?
	if typeof(id) ~= "string" then
		return nil
	end
	for _, ruta in Config.Rutas do
		if ruta.Id == id then
			return ruta
		end
	end
	return nil
end

-- Rutas que salen de esa zona (las que se pueden tomar desde acá).
function Config.DesdeZona(zona: string): { Ruta }
	local lista: { Ruta } = {}
	for _, ruta in Config.Rutas do
		if ruta.De == zona then
			table.insert(lista, ruta)
		end
	end
	return lista
end

-- Hora de la próxima salida. Sale del reloj, así que es la misma en todos los
-- servidores.
function Config.ProximaSalida(ruta: Ruta, ahora: number): number
	local cada = math.max(1, math.floor(ruta.Cada))
	return (math.floor(ahora / cada) + 1) * cada
end

function Config.FaltaParaSalida(ruta: Ruta, ahora: number): number
	return Config.ProximaSalida(ruta, ahora) - ahora
end

-- ¿Se puede subir ahora? Solo en la ventana antes de la salida.
function Config.Abordando(ruta: Ruta, ahora: number): boolean
	return Config.FaltaParaSalida(ruta, ahora) <= Config.VentanaAbordaje
end

-- Motivo por el que no puede subir (nil = puede). Devuelve el motivo para
-- poder decirle al jugador qué le falta.
function Config.MotivoNoSubir(ruta: Ruta, nivel: number, oro: number, ahora: number): string?
	local destino = ZoneConfig.Zonas[ruta.A]
	if not destino then
		return "Esa ruta no lleva a ninguna parte."
	end
	if nivel < destino.NivelMinimo then
		return `Para viajar a {destino.Nombre} hace falta nivel {destino.NivelMinimo}.`
	end
	if oro < ruta.Costo then
		return `El pasaje cuesta {ruta.Costo} de oro.`
	end
	if not Config.Abordando(ruta, ahora) then
		local minutos = math.max(1, math.floor(Config.FaltaParaSalida(ruta, ahora) / 60))
		return `Todavía no se puede subir. Sale en {minutos} min.`
	end
	return nil
end

-- Lo que cobra el Guardián de Portales por llegar a la misma zona, para poder
-- comparar: el Navegante tiene que ser más barato, o no tendría sentido
-- esperar. Hay una prueba que lo verifica.
function Config.CostoDelGuardian(ruta: Ruta, viajes: { CostoBase: number, CostoPorNivel: number }): number
	local destino = ZoneConfig.Zonas[ruta.A]
	local nivelMinimo = if destino then destino.NivelMinimo else 1
	return math.floor(viajes.CostoBase + viajes.CostoPorNivel * nivelMinimo)
end

-- Texto del horario para la ventana y el cartel del muelle.
function Config.Texto(ruta: Ruta, ahora: number): string
	local falta = Config.FaltaParaSalida(ruta, ahora)
	if Config.Abordando(ruta, ahora) then
		return `¡Embarcando! Sale en {math.max(1, falta)} s`
	end
	if falta >= 120 then
		return `Sale en {math.floor(falta / 60)} min`
	end
	return `Sale en {falta} s`
end

return Config
