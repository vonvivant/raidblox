--!strict
-- Rutas del Navegante (NPC-022). Reglas puras: horarios, ventana de abordaje,
-- precios comparados con el Guardián de Portales y requisitos para subir.
-- El teleport y el muelle hay que probarlos en Studio.

local N = cargar("ReplicatedStorage/Configs/NavegacionConfig")
local ZONAS = cargar("ReplicatedStorage/Configs/ZoneConfig")
local NPC = cargar("ReplicatedStorage/Configs/NpcArquetiposConfig")

local AHORA = 1800000000

prueba("rutas: van entre zonas que existen y no se repiten", function()
	exigir(#N.Rutas >= 2, "con una sola ruta el Navegante no sirve de mucho")
	local ids: { [string]: boolean } = {}
	for _, ruta in N.Rutas do
		exigir(not ids[ruta.Id], "ruta repetida: " .. ruta.Id)
		ids[ruta.Id] = true
		exigir(ZONAS.Zonas[ruta.De] ~= nil, ruta.Id .. " sale de una zona que no existe: " .. ruta.De)
		exigir(ZONAS.Zonas[ruta.A] ~= nil, ruta.Id .. " llega a una zona que no existe: " .. ruta.A)
		exigir(ruta.De ~= ruta.A, ruta.Id .. " sale y llega al mismo lugar")
		exigir(ruta.Costo > 0, ruta.Id .. " sin precio")
		exigir(ruta.Cada > 0, ruta.Id .. " no sale nunca")
		exigir(#ruta.Vehiculo > 0, ruta.Id .. " sin vehículo")
		exigir(N.Buscar(ruta.Id) ~= nil, "Buscar no encuentra " .. ruta.Id)
	end
	exigir(N.Buscar("Inventada") == nil, "una ruta que no existe no se encuentra")
	exigir(N.Buscar(7 :: any) == nil, "un id que no es texto tampoco")

	-- La Guerra de Arquitectos no es un destino: se entra por su propio flujo.
	for _, ruta in N.Rutas do
		exigir(ruta.A ~= "GuerraArquitectos", "no se viaja a la Guerra en carro")
	end
end)

prueba("rutas: son de ida y de vuelta", function()
	-- Una ruta sin vuelta deja al jugador tirado en el destino.
	for _, ruta in N.Rutas do
		local vuelta = false
		for _, otra in N.Rutas do
			vuelta = vuelta or (otra.De == ruta.A and otra.A == ruta.De)
		end
		exigir(vuelta, ruta.Id .. " no tiene vuelta: deja al jugador tirado")
	end
	-- Y desde la ciudad tiene que salir algo, que es donde empiezan todos.
	exigir(#N.DesdeZona("CiudadPrincipal") >= 1, "de la Ciudad Principal no sale ninguna ruta")
	exigir(#N.DesdeZona("Inventada") == 0, "de una zona que no existe no sale nada")
end)

prueba("rutas: el pasaje sale menos que el portal del Guardián", function()
	-- Es la razón de ser del Navegante: más barato, pero con horario. Si
	-- costara lo mismo o más, nadie esperaría la salida.
	local viajes = NPC.Viajes
	for _, ruta in N.Rutas do
		local portal = N.CostoDelGuardian(ruta, viajes)
		exigir(
			ruta.Costo < portal,
			ruta.Id .. ": el pasaje (" .. ruta.Costo .. ") no es más barato que el portal (" .. portal .. ")"
		)
	end
end)

prueba("rutas: el horario sale del reloj y es igual en todos los servidores", function()
	local ruta = N.Rutas[1]
	local salida = N.ProximaSalida(ruta, AHORA)
	exigir(salida > AHORA, "la próxima salida tiene que estar en el futuro")
	exigir(salida - AHORA <= ruta.Cada, "no puede faltar más que el intervalo")
	exigir(salida % ruta.Cada == 0, "las salidas caen en múltiplos del intervalo (reloj compartido)")
	-- Un segundo después de una salida, la próxima es la siguiente.
	exigir(N.ProximaSalida(ruta, salida) == salida + ruta.Cada, "pasada la salida, la próxima es la que viene")
	exigir(N.FaltaParaSalida(ruta, AHORA) == salida - AHORA, "lo que falta es la diferencia")
end)

prueba("rutas: solo se sube en la ventana antes de la salida", function()
	local ruta = N.Rutas[1]
	exigir(N.VentanaAbordaje > 0, "tiene que haber una ventana para subir")
	exigir(N.VentanaAbordaje < ruta.Cada, "la ventana no puede ser todo el intervalo: nunca se cerraría")
	local salida = N.ProximaSalida(ruta, AHORA)
	-- Justo antes de la salida: se puede.
	exigir(N.Abordando(ruta, salida - 1), "un segundo antes se puede subir")
	exigir(N.Abordando(ruta, salida - N.VentanaAbordaje), "al abrirse la ventana, también")
	-- Mucho antes: no.
	exigir(not N.Abordando(ruta, salida - N.VentanaAbordaje - 1), "antes de la ventana no se puede")
end)

prueba("rutas: subir pide nivel, oro y estar en hora", function()
	local ruta
	for _, r in N.Rutas do
		local destino = ZONAS.Zonas[r.A]
		if destino and destino.NivelMinimo > 1 then
			ruta = r
			break
		end
	end
	exigir(ruta ~= nil, "tendría que haber una ruta a una zona con nivel mínimo")
	local destino = ZONAS.Zonas[ruta.A]
	local enHora = N.ProximaSalida(ruta, AHORA) - 1

	exigir(N.MotivoNoSubir(ruta, destino.NivelMinimo, ruta.Costo, enHora) == nil, "con todo en orden se puede subir")
	exigir(
		N.MotivoNoSubir(ruta, destino.NivelMinimo - 1, ruta.Costo, enHora) ~= nil,
		"sin el nivel del destino no se puede"
	)
	exigir(N.MotivoNoSubir(ruta, destino.NivelMinimo, ruta.Costo - 1, enHora) ~= nil, "sin oro no se puede")
	local temprano = N.ProximaSalida(ruta, AHORA) - N.VentanaAbordaje - 10
	local motivo = N.MotivoNoSubir(ruta, destino.NivelMinimo, ruta.Costo, temprano)
	exigir(motivo ~= nil, "fuera de la ventana no se vende el pasaje")
	exigir(string.find(motivo :: string, "min") ~= nil, "el motivo tendría que decir cuánto falta")
end)

prueba("rutas: el texto del cartel dice si se puede subir", function()
	local ruta = N.Rutas[1]
	local salida = N.ProximaSalida(ruta, AHORA)
	exigir(string.find(N.Texto(ruta, salida - 1), "Embarcando") ~= nil, "en la ventana invita a subir")
	-- Recién pasada una salida falta casi todo el intervalo: ahí muestra minutos.
	local reciente = salida - ruta.Cada + 1
	exigir(string.find(N.Texto(ruta, reciente), "min") ~= nil, "lejos de la salida muestra los minutos")
	exigir(N.DistanciaMuelle > 0, "hay que poder estar en el muelle")
end)

prueba("rutas: el NPC-022 atiende y ya no espera nada", function()
	local navegante = NPC.Arquetipos.Navegante
	exigir(navegante.Numero == 22, "el Navegante es el 022")
	exigir(navegante.Estado == "Listo", "el Navegante ya tiene sus rutas")
	local abre = false
	for _, servicio in navegante.Servicios or {} do
		abre = abre or servicio.Accion == "RutasAbrir"
		exigir(servicio.Costo == 0, "mirar los horarios no puede costar oro")
	end
	exigir(abre, "el Navegante tiene que abrir el panel de rutas")

	-- Con esto se cierra la matriz: ningún arquetipo queda esperando un sistema.
	for id, a in NPC.Arquetipos do
		exigir(a.Estado == "Listo", id .. " quedó sin terminar: " .. a.Estado)
	end
end)
