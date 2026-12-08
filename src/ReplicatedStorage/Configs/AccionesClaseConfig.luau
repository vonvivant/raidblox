--!strict
-- AccionesClaseConfig: las acciones de clase que no están en las barras (el
-- sigilo básico del Asesino, desarmar una trampa detectada...).
--
-- Una sola lista sirve a los tres controles: el teclado (cada acción con su
-- tecla), el móvil (un botón en pantalla) y el gamepad (el menú radial de L3).
-- Para que una clase futura tenga acciones, se agrega acá y se registra su
-- manejador en el servidor con `AccionesClase.Registrar(clase, Id, fn)`: el
-- servidor es quien valida y decide (remote `AccionClase`). Una prueba
-- estática exige que cada acción de esta lista tenga su manejador.

export type Accion = {
	Id: string, -- lo que viaja por `AccionClase` (≤ 24 caracteres)
	Nombre: string,
	Icono: string,
	Tecla: Enum.KeyCode?, -- teclado
	-- Solo se ofrece en el menú radial si el cliente tiene esto disponible
	-- (atributo local, ver `Disponible`). nil = siempre. Es solo para no
	-- mostrar opciones inútiles: el servidor vuelve a validar todo.
	Requiere: string?,
}

local AccionesClaseConfig = {}

AccionesClaseConfig.PorClase = {
	Asesino = {
		{ Id = "Sigilo", Nombre = "Sigilo", Icono = "🌑", Tecla = Enum.KeyCode.B },
		{
			Id = "Desarmar",
			Nombre = "Desarmar trampa",
			Icono = "🪤",
			Tecla = Enum.KeyCode.N,
			Requiere = "TrampasDetectadas",
		},
	},
} :: { [string]: { Accion } }

-- El menú radial de L3 (gamepad).
AccionesClaseConfig.Radial = {
	-- Mantener L3 al menos esto abre el menú; menos es montar/desmontar.
	Umbral = 0.5,
	-- Inclinación mínima del stick derecho para elegir una opción. Por debajo,
	-- soltar L3 cancela sin hacer nada.
	ZonaMuerta = 0.5,
}

return AccionesClaseConfig
