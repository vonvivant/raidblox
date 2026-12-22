--!strict
-- ControlesGamepad: las acciones de clase del mando (R1 + ↓ y R1 + →).
--
-- Cada clase dice qué acción del servidor va en cada ranura. El nombre es el
-- de `AccionesClase.Registrar(clase, accion, ...)` en el servidor (una prueba
-- estática lo comprueba): no hay acciones nuevas ni otro sistema de sigilo.
-- `RequiereDisponible`: la ranura solo actúa si la interfaz de la clase avisó
-- que hay algo que hacer (UNTRAP: una trampa detectada cerca). Una clase sin
-- entrada, o una ranura vacía, no hace nada.
--
-- Una ranura con `Interfaz` en vez de `Accion` no manda nada al servidor:
-- abre o cierra un panel de la interfaz de esa clase (EventosCliente
-- .AlternarInterfazClase). Así el Summoner abre su selector y sus órdenes
-- (hito K.2): abrir no ejecuta nada; lo que se confirma en el panel es un
-- pedido normal que el servidor valida.

export type AccionGamepad = {
	Accion: string?,
	Interfaz: string?,
	Nombre: string,
	RequiereDisponible: boolean?,
}

local ControlesGamepad = {}

ControlesGamepad.AccionesClase = {
	Asesino = {
		[1] = { Accion = "Sigilo", Nombre = "Sigilo" },
		[2] = { Accion = "Desarmar", Nombre = "Desarmar trampa", RequiereDisponible = true },
	},
	Summoner = {
		[1] = { Interfaz = "Selector", Nombre = "Selector de invocaciones" },
		[2] = { Interfaz = "Ordenes", Nombre = "Órdenes" },
	},
	-- Bardo y Bufón: R1 + → corta la Danza de la Muerte. R1 + ↓ quedó SIN
	-- acción desde el hito L (ya no hay posturas que elegir); no asignarle
	-- nada sin autorización del dueño.
	BardoBufon = {
		[2] = { Accion = "CancelarCanal", Nombre = "Cancelar Danza" },
	},
	-- Geómetra (20/12): R1 + ↓ abre la vista previa de la construcción rápida
	-- (GeometraUI); R1 + → suelta el nodo seleccionado.
	Healer = {
		[1] = { Interfaz = "MarcosGrupo", Nombre = "Elegir compañero" },
	},
	-- Arcanista (22/12): R1 + ↓ pide activar la Sobrecarga Arcana (la misma
	-- habilidad ARC_008 por el remote normal; ArcanistaUI). R1 + → libre.
	Arcanista = {
		[1] = { Interfaz = "SobrecargaArcana", Nombre = "Sobrecarga Arcana" },
	},
	Geometra = {
		[1] = { Interfaz = "Construccion", Nombre = "Construcción rápida" },
		[2] = { Accion = "GeoCancelar", Nombre = "Soltar selección" },
	},
} :: { [string]: { [number]: AccionGamepad } }

-- Lo que se muestra en el HUD para cada posición de la barra activa.
ControlesGamepad.NombresPosiciones = { "X", "Y", "B", "↑" }
ControlesGamepad.NombresBarras = { "I", "II", "III", "IV" }

return ControlesGamepad
