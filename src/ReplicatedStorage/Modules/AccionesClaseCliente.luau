--!strict
-- AccionesClaseCliente: qué acciones de clase tienen algo que hacer ahora,
-- según la interfaz de cada clase (solo en este cliente).
--
-- La interfaz del Asesino marca "Desarmar" cuando hay una trampa detectada
-- cerca; el mando (R1 + →) solo la manda entonces. Es una comodidad para no
-- mandar acciones vacías: quien decide siempre es el servidor, que valida
-- la acción igual (`AccionesClase`).

local AccionesClaseCliente = {}

local disponibles: { [string]: boolean } = {}

function AccionesClaseCliente.Marcar(accion: string, disponible: boolean)
	if disponible then
		disponibles[accion] = true
	else
		disponibles[accion] = nil
	end
end

function AccionesClaseCliente.Disponible(accion: string): boolean
	return disponibles[accion] == true
end

return AccionesClaseCliente
