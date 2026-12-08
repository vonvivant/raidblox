--!strict
-- MecanismosConfig: cerraduras, cofres y trampas de las mazmorras.
--
-- Es configuración compartida, no del Asesino: los registros de mecanismos
-- (CerradurasManager, TrampasManager) sirven a cualquier clase, y una mazmorra
-- se tiene que poder completar sin Asesino (ver `Validar` en el módulo
-- Mecanismos). El Asesino es quien puede forzar, desarmar y descifrar.

export type Dificultad = "Comun" | "Inusual" | "Rara" | "Epica" | "Legendaria"

-- El minijuego de precisión (módulo Ganzua) por dificultad:
--   Clavijas  cuántas veces hay que acertar
--   Ancho     ancho de cada ventana de acierto, en fracción de la barra (0..1)
--   Velocidad barridos completos de la barra por segundo
--   Tiempo    segundos para terminar, desde que empieza
export type ParametrosGanzua = { Clavijas: number, Ancho: number, Velocidad: number, Tiempo: number }

local MecanismosConfig = {}

MecanismosConfig.Orden = { "Comun", "Inusual", "Rara", "Epica", "Legendaria" } :: { Dificultad }

MecanismosConfig.Ganzua = {
	Comun = { Clavijas = 2, Ancho = 0.24, Velocidad = 0.7, Tiempo = 8 },
	Inusual = { Clavijas = 3, Ancho = 0.2, Velocidad = 0.85, Tiempo = 9 },
	Rara = { Clavijas = 3, Ancho = 0.16, Velocidad = 1, Tiempo = 9 },
	Epica = { Clavijas = 4, Ancho = 0.13, Velocidad = 1.15, Tiempo = 10 },
	Legendaria = { Clavijas = 5, Ancho = 0.1, Velocidad = 1.3, Tiempo = 11 },
} :: { [Dificultad]: ParametrosGanzua }

-- Qué puede abrir cada método. La ganzúa (UNLOCK) llega hasta épica; lo
-- legendario es solo para Cripto-Análisis, que a su vez es solo para lo épico
-- y lo legendario («mecanismos complejos», documento maestro).
MecanismosConfig.Metodos = {
	Ganzua = { Comun = true, Inusual = true, Rara = true, Epica = true },
	Cripto = { Epica = true, Legendaria = true },
} :: { [string]: { [string]: boolean } }

-- Probabilidad de que UNTRAP detecte una trampa en su radio.
MecanismosConfig.Deteccion = {
	Comun = 1,
	Inusual = 0.95,
	Rara = 0.85,
	Epica = 0.7,
	Legendaria = 0.5,
} :: { [Dificultad]: number }

-- Contra el spam de intentos fallidos (por jugador, en todas las cerraduras y
-- trampas): tras cada fallo, `Espera` segundos; con `Maximo` fallos dentro de
-- `Ventana` segundos, no hay más intentos hasta que el más viejo salga de la
-- ventana.
MecanismosConfig.Fallos = { Espera = 4, Maximo = 5, Ventana = 60 }

-- Validación temporal del minijuego.
MecanismosConfig.Desafio = {
	-- Cuánto puede adelantarse un tiempo reportado al reloj del servidor al
	-- recibir la respuesta (diferencia de relojes). Nunca más que esto.
	Tolerancia = 0.25,
	-- Separación mínima entre dos pulsaciones: menos es un script.
	SeparacionMinima = 0.12,
	-- Margen de la reserva de un mecanismo después de que vence el desafío.
	MargenReserva = 2,
}

-- Distancias del servidor (studs).
MecanismosConfig.Distancias = {
	Reclamar = 10, -- para reclamar un cofre
	Activar = 1, -- se suma al radio de la trampa al pisarla
}

-- Daño de una trampa de mazmorra al activarse, en fracción de la vida máxima
-- de quien la pisa (escala sola con el nivel). Mismo número para todas las
-- clases: es lo que paga un grupo sin Asesino, y no puede matar de un golpe.
MecanismosConfig.DanioTrampa = {
	Comun = 0.08,
	Inusual = 0.1,
	Rara = 0.12,
	Epica = 0.15,
	Legendaria = 0.18,
} :: { [Dificultad]: number }

MecanismosConfig.RadioTrampa = 4

return MecanismosConfig
