--!nocheck
-- El botón L3 del gamepad (RadialL3) y la lista de acciones de clase
-- (AccionesClaseConfig): montura con pulsación corta, menú con pulsación
-- larga, cancelar sin ejecutar, y que nada termine en montura por accidente.

local R = cargar("ReplicatedStorage/Modules/RadialL3")
local A = cargar("ReplicatedStorage/Configs/AccionesClaseConfig")
local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")

local U = A.Radial.Umbral

prueba("L3: la pulsación corta monta o desmonta", function()
	local e = R.Nuevo()
	R.Presionar(e, 10)
	exigir(not R.Tick(e, 10.2, U), "a los 0,2 s no abre el menú")
	exigir(R.Soltar(e, 10.3, U, nil) == "Montura", "soltar antes del umbral: montura")
	exigir(R.Soltar(e, 10.4, U, nil) == "Nada", "un segundo soltar no hace nada")
end)

prueba("L3: mantener abre el menú una sola vez; soltar con una opción la ejecuta", function()
	local e = R.Nuevo()
	R.Presionar(e, 0)
	exigir(not R.Tick(e, U - 0.01, U), "justo antes del umbral, no")
	exigir(R.Tick(e, U, U), "en el umbral, se abre")
	exigir(not R.Tick(e, U + 0.5, U), "no se vuelve a abrir en la misma pulsación")
	exigir(R.Soltar(e, U + 1, U, 2) == "Accion", "soltar con la opción 2 elegida: acción")
end)

prueba("L3: soltar con el stick al centro cancela, y no monta", function()
	local e = R.Nuevo()
	R.Presionar(e, 0)
	R.Tick(e, 1, U)
	exigir(R.Soltar(e, 1.2, U, nil) == "Cancelar", "menú abierto sin elección: cancelar")
end)

prueba("regresión de la montura: una pulsación larga nunca monta", function()
	local e = R.Nuevo()
	R.Presionar(e, 0)
	for t = 0, 2, 0.1 do
		R.Tick(e, t, U) -- el radial puede estar vacío
	end
	exigir(R.Soltar(e, 2, U, nil) == "Cancelar", "radial vacío: cancelar, no montura")
	R.Presionar(e, 5)
	R.Tick(e, 5 + U, U)
	exigir(R.Soltar(e, 6, U, 1) ~= "Montura", "con menú: nunca montura")
end)

prueba("L3: soltar exactamente en el umbral antes del cuadro de apertura no monta", function()
	local e = R.Nuevo()
	R.Presionar(e, 0.12)
	R.Presionar(e, 0.5) -- un Begin repetido no reinicia la pulsación
	exigir(R.Soltar(e, 0.12 + U, U, nil) == "Cancelar", "una pulsación larga no se degrada a toque")
end)

prueba("L3: escribir en el chat o cambiar de clase interrumpe sin ejecutar", function()
	local e = R.Nuevo()
	R.Presionar(e, 0)
	R.Tick(e, 1, U)
	R.Cancelar(e)
	exigir(R.Soltar(e, 1.1, U, 1) == "Nada", "después de cancelar, soltar no hace nada")
	exigir(not R.Tick(e, 2, U), "ni reabre")
end)

prueba("L3: el stick elige por sectores, 1 arriba y en sentido horario", function()
	exigir(R.Sector(2, 0, 1, 0.5) == 1 and R.Sector(2, 0, -1, 0.5) == 2, "dos opciones: arriba y abajo")
	exigir(R.Sector(4, 1, 0, 0.5) == 2 and R.Sector(4, -1, 0, 0.5) == 4, "cuatro: derecha 2, izquierda 4")
	exigir(
		R.Sector(4, -0.5, 0.866, 0.5) == 1 and R.Sector(4, 0.5, 0.866, 0.5) == 1,
		"cada sector está centrado en su opción"
	)
	exigir(
		R.Sector(2, -0.9, 0.3, 0.5) == 1 and R.Sector(2, -0.9, -0.3, 0.5) == 2,
		"dos opciones: la mitad de arriba y la de abajo"
	)
	exigir(R.Sector(2, 0.2, 0.2, 0.5) == nil, "zona muerta: nada")
	exigir(R.Sector(0, 0, 1, 0.5) == nil, "sin opciones: nada")
	exigir(R.Sector(2, 0 / 0, 1, 0.5) == nil, "NaN: nada")
	exigir(R.Sector(1, -1, 0, 0.5) == 1, "una sola opción: cualquier dirección")
end)

prueba("L3: el menú ofrece solo lo disponible", function()
	local lista = A.PorClase.Asesino
	local desarmeDisponible = false
	R.RegistrarRequisito("DesarmeDisponible", function()
		return desarmeDisponible
	end)
	local req = function(a)
		return a.Requiere
	end
	local sin = R.Disponibles(lista, req)
	exigir(#sin == 1 and sin[1].Id == "Sigilo", "sin trampas detectadas: solo Sigilo")
	desarmeDisponible = true
	local con = R.Disponibles(lista, req)
	exigir(#con == 2 and con[2].Id == "Desarmar", "con trampas: Sigilo y Desarmar")
	desarmeDisponible = false
	exigir(not R.Cumple(req(con[2])), "al vencer, se cancela la acción del menú abierto")
	exigir(not R.Cumple("RequisitoNoRegistrado"), "otra clase debe registrar su propio contexto")
end)

prueba("acciones de clase: compatibles con el remote y entre clases", function()
	exigir(A.Radial.Umbral == 0.5, "umbral de 0,5 s")
	exigir(A.Radial.ZonaMuerta > 0 and A.Radial.ZonaMuerta < 1, "zona muerta razonable")
	-- Teclas que ya usa el juego: ninguna acción de clase las puede pisar.
	local ocupadas = {
		[Enum.KeyCode.G] = "montura",
		[Enum.KeyCode.F] = "parry",
		[Enum.KeyCode.Q] = "mira",
		[Enum.KeyCode.K] = "barras",
		[Enum.KeyCode.I] = "mochila",
		[Enum.KeyCode.M] = "mapa",
		[Enum.KeyCode.E] = "prompts",
		[Enum.KeyCode.T] = "comercio",
		[Enum.KeyCode.R] = "construcción",
		[Enum.KeyCode.Z] = "barra II",
		[Enum.KeyCode.X] = "barra II",
		[Enum.KeyCode.C] = "barra II",
		[Enum.KeyCode.V] = "barra II",
		[Enum.KeyCode.Y] = "barra IV",
		[Enum.KeyCode.U] = "barra IV",
		[Enum.KeyCode.H] = "barra IV",
		[Enum.KeyCode.J] = "barra IV",
	}
	for clase, lista in A.PorClase do
		exigir(ClassConfig.Clases[clase] ~= nil, `{clase}: clase inexistente`)
		local ids, teclas = {}, {}
		for _, a in lista do
			exigir(#a.Id > 0 and #a.Id <= 24, `{clase}/{a.Id}: el remote AccionClase acepta hasta 24 caracteres`)
			exigir(not ids[a.Id], `{clase}/{a.Id}: repetida`)
			ids[a.Id] = true
			if a.Tecla then
				exigir(not ocupadas[a.Tecla], `{clase}/{a.Id}: su tecla es la de {ocupadas[a.Tecla]}`)
				exigir(not teclas[a.Tecla], `{clase}/{a.Id}: tecla repetida`)
				teclas[a.Tecla] = true
			end
		end
	end
	exigir(A.PorClase.Asesino[1].Tecla == Enum.KeyCode.B and A.PorClase.Asesino[2].Tecla == Enum.KeyCode.N, "B y N")
end)
