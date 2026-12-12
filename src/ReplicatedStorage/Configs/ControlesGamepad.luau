--!strict
-- ControlesGamepad: las acciones de clase del mando (R1 + ↓ y R1 + →).
--
-- Cada clase dice qué acción del servidor va en cada ranura. El nombre es el
-- de `AccionesClase.Registrar(clase, accion, ...)` en el servidor (una prueba
-- estática lo comprueba): no hay acciones nuevas ni otro sistema de sigilo.
-- `RequiereDisponible`: la ranura solo actúa si la interfaz de la clase avisó
-- que hay algo que hacer (UNTRAP: una trampa detectada cerca). Una clase sin
-- entrada, o una ranura vacía, no hace nada.

export type AccionGamepad = {
	Accion: string,
	Nombre: string,
	RequiereDisponible: boolean?,
}

local ControlesGamepad = {}

ControlesGamepad.AccionesClase = {
	Asesino = {
		[1] = { Accion = "Sigilo", Nombre = "Sigilo" },
		[2] = { Accion = "Desarmar", Nombre = "Desarmar trampa", RequiereDisponible = true },
	},
} :: { [string]: { [number]: AccionGamepad } }

-- Lo que se muestra en el HUD para cada posición de la barra activa.
ControlesGamepad.NombresPosiciones = { "X", "Y", "B", "↑" }
ControlesGamepad.NombresBarras = { "I", "II", "III", "IV" }

return ControlesGamepad
