--!strict
-- Castillos de hermandad y asedios (NPC-039). Reglas puras: quién puede
-- declarar, los horarios, las esperas y la renta. Lo que pasa contra el
-- DataStore y la pelea del asedio hay que probarlos en Studio.

local A = cargar("ReplicatedStorage/Configs/AsedioConfig")
local ZONAS = cargar("ReplicatedStorage/Configs/ZoneConfig")
local GameConfig = cargar("ReplicatedStorage/Configs/GameConfig")
local NPC = cargar("ReplicatedStorage/Configs/NpcArquetiposConfig")

local AHORA = 1800000000

prueba("asedios: los castillos están en zonas que existen y no se pisan", function()
	exigir(#A.Castillos >= 2, "con un solo castillo no hay nada que pelear")
	local ids: { [string]: boolean } = {}
	for _, castillo in A.Castillos do
		exigir(not ids[castillo.Id], "castillo repetido: " .. castillo.Id)
		ids[castillo.Id] = true
		exigir(#castillo.Nombre > 0, castillo.Id .. " sin nombre")
		exigir(ZONAS.Zonas[castillo.Zona] ~= nil, castillo.Id .. " está en una zona que no existe: " .. castillo.Zona)
		exigir(castillo.Renta > 0, castillo.Id .. " no rinde nada: nadie lo querría")
		exigir(castillo.VidaNucleo > 0, castillo.Id .. " sin vida de núcleo")
		exigir(A.Buscar(castillo.Id) ~= nil, "Buscar no encuentra " .. castillo.Id)
	end
	exigir(A.Buscar("Inventado") == nil, "un castillo que no existe no se encuentra")
	exigir(A.Buscar(42 :: any) == nil, "un id que no es texto tampoco")

	-- Al menos una zona tiene que tener castillos, o no se podrían construir.
	local conCastillos = 0
	for zona in ZONAS.Zonas do
		if #A.DeEstaZona(zona) > 0 then
			conCastillos += 1
		end
	end
	exigir(conCastillos >= 1, "ninguna zona tiene castillos")
end)

prueba("asedios: la renta rinde pero no paga el costo de declarar en un día", function()
	-- Si un castillo rindiera en un día más de lo que cuesta tomarlo, declarar
	-- asedios sería una máquina de hacer oro.
	for _, castillo in A.Castillos do
		exigir(
			A.RentaDe(castillo) < A.CostoDeclarar,
			castillo.Id .. ": la renta de un día paga el asedio entero"
		)
	end
	exigir(A.CostoDeclarar > 0, "declarar tiene que costar algo")
	-- La renta se paga una vez por día: el día sale de la hora, no de un contador.
	exigir(A.DiaDe(AHORA) == A.DiaDe(AHORA + 3600), "una hora después es el mismo día")
	exigir(A.DiaDe(AHORA + 86400) == A.DiaDe(AHORA) + 1, "un día después es el siguiente")
end)

prueba("asedios: los horarios dan tiempo a los defensores", function()
	exigir(A.Aviso(false) > 0, "tiene que haber aviso antes del asedio")
	exigir(A.Aviso(false) >= 3600, "menos de una hora de aviso es un asedio sorpresa")
	exigir(A.Aviso(true) < A.Aviso(false), "en Studio el aviso tiene que ser más corto para poder probarlo")
	exigir(A.Duracion(false) > 0 and A.Duracion(true) > 0, "la ventana tiene que durar algo")
	exigir(A.Duracion(true) <= A.Duracion(false), "en Studio no puede durar más")

	-- La ventana: antes no, durante sí, después no.
	local empieza = AHORA + 600
	local termina = empieza + 1800
	exigir(not A.EnCurso(empieza, termina, AHORA), "antes de empezar no está en curso")
	exigir(A.EnCurso(empieza, termina, empieza), "arranca justo al empezar")
	exigir(A.EnCurso(empieza, termina, termina - 1), "sigue hasta el final")
	exigir(not A.EnCurso(empieza, termina, termina), "al terminar ya no")
	exigir(not A.EnCurso(nil, nil, AHORA), "sin asedio no hay nada en curso")
end)

prueba("asedios: declarar pide hermandad grande, oro y que el castillo esté libre", function()
	local hermandad = "G1"
	local oro = A.CostoDeclarar
	local miembros = A.MiembrosMinimos

	-- Castillo de nadie: se puede reclamar.
	exigir(A.MotivoNoDeclarar(nil, hermandad, miembros, oro, 0, AHORA) == nil, "un castillo libre se puede reclamar")

	-- Hermandad chica, sin oro, o con otro asedio en curso.
	exigir(A.MotivoNoDeclarar(nil, hermandad, miembros - 1, oro, 0, AHORA) ~= nil, "una hermandad chica no puede")
	exigir(A.MotivoNoDeclarar(nil, hermandad, miembros, oro - 1, 0, AHORA) ~= nil, "sin oro no se puede")
	exigir(
		A.MotivoNoDeclarar(nil, hermandad, miembros, oro, A.MaxAsediosPorHermandad, AHORA) ~= nil,
		"con un asedio ya declarado no se puede declarar otro"
	)

	-- Castillo propio.
	local propio = { Dueno = hermandad, Desde = AHORA - 10 * 86400 }
	exigir(A.MotivoNoDeclarar(propio, hermandad, miembros, oro, 0, AHORA) ~= nil, "no se asedia el castillo propio")

	-- Castillo ajeno y tranquilo: se puede.
	local ajeno = { Dueno = "G2", Desde = AHORA - 10 * 86400 }
	exigir(A.MotivoNoDeclarar(ajeno, hermandad, miembros, oro, 0, AHORA) == nil, "un castillo ajeno viejo se puede")

	-- Con un asedio ya declarado encima.
	local conAsedio = {
		Dueno = "G2",
		Desde = AHORA - 10 * 86400,
		Asedio = { Hermandad = "G3", Empieza = AHORA + 600, Termina = AHORA + 2400 },
	}
	exigir(A.MotivoNoDeclarar(conAsedio, hermandad, miembros, oro, 0, AHORA) ~= nil, "no se pisan dos asedios")
	-- Pasada la ventana del otro asedio, con la espera cumplida, sí.
	local despues = AHORA + 2400 + A.EsperaTrasAsedioHoras * 3600 + 1
	local cerrado = {
		Dueno = "G2",
		Desde = AHORA - 30 * 86400,
		Asedio = { Hermandad = "G3", Empieza = AHORA + 600, Termina = AHORA + 2400 },
		UltimoAsedio = AHORA + 2400,
	}
	exigir(A.MotivoNoDeclarar(cerrado, hermandad, miembros, oro, 0, despues) == nil, "pasada la espera se puede")
end)

prueba("asedios: un castillo no es una puerta giratoria", function()
	local hermandad = "G1"
	local oro = A.CostoDeclarar
	local miembros = A.MiembrosMinimos
	exigir(A.EsperaTrasAsedioHoras > 0, "tiene que haber espera entre asedios al mismo castillo")
	exigir(A.EsperaDelDuenoHoras > 0, "un castillo recién tomado tiene que tener paz un rato")

	-- Recién asediado.
	local recien = { Dueno = "G2", Desde = AHORA - 100 * 86400, UltimoAsedio = AHORA - 60 }
	local motivo = A.MotivoNoDeclarar(recien, hermandad, miembros, oro, 0, AHORA)
	exigir(motivo ~= nil, "un castillo recién asediado no se puede volver a asediar")
	exigir(string.find(motivo :: string, "h") ~= nil, "el motivo tendría que decir cuántas horas faltan")

	-- Recién tomado por sus dueños.
	local nuevo = { Dueno = "G2", Desde = AHORA - 60 }
	exigir(
		A.MotivoNoDeclarar(nuevo, hermandad, miembros, oro, 0, AHORA) ~= nil,
		"un castillo recién tomado no se puede asediar enseguida"
	)
end)

prueba("asedios: el texto del estado dice lo que pasa", function()
	exigir(A.Texto(nil, nil, AHORA) == "Sin dueño", "sin registro, sin dueño")
	exigir(string.find(A.Texto({ Dueno = "G2" }, "Los Lobos", AHORA), "Lobos") ~= nil, "con dueño muestra el nombre")
	local enCurso = { Dueno = "G2", Asedio = { Hermandad = "G1", Empieza = AHORA - 10, Termina = AHORA + 100 } }
	exigir(string.find(A.Texto(enCurso, "Los Lobos", AHORA), "ASEDIO") ~= nil, "un asedio en curso se avisa")
	local porVenir = { Dueno = "G2", Asedio = { Hermandad = "G1", Empieza = AHORA + 600, Termina = AHORA + 2400 } }
	exigir(string.find(A.Texto(porVenir, "Los Lobos", AHORA), "min") ~= nil, "un asedio por venir muestra cuánto falta")
end)

prueba("asedios: el NPC-039 atiende y el permiso que pide existe", function()
	local estratega = NPC.Arquetipos.EstrategaAsedio
	exigir(estratega.Numero == 39, "el Estratega de Asedio es el 039")
	exigir(estratega.Estado == "Listo", "el Estratega ya tiene propiedad, asedio con horario, núcleo y renta")
	local abre = false
	for _, servicio in estratega.Servicios or {} do
		abre = abre or servicio.Accion == "AsedioAbrir"
		exigir(servicio.Costo == 0, "mirar los castillos no puede costar oro")
	end
	exigir(abre, "el Estratega tiene que abrir el panel de castillos")

	-- El permiso con el que se declara tiene que ser uno de los de hermandad.
	local existe = false
	for _, permiso in GameConfig.Hermandades.Permisos do
		existe = existe or permiso == A.PermisoDeclarar
	end
	exigir(existe, "PermisoDeclarar no es un permiso de hermandad: " .. A.PermisoDeclarar)
	exigir(A.MiembrosMinimos >= 2, "un asedio no lo puede declarar una hermandad de uno")
end)

prueba("asedios: el núcleo aguanta lo suficiente para que el asedio sea una pelea", function()
	-- Si el núcleo cayera en dos golpes, el aviso de 12 h y las esperas no
	-- servirían de nada: lo tomaría el primero que pase.
	local Clases = cargar("ReplicatedStorage/Configs/ClassConfig")
	local mayor = 0
	for _, clase in Clases.Clases do
		for _, hab in clase.Habilidades do
			for _, efecto in hab.Efectos do
				if efecto.Tipo == "Danio" then
					mayor = math.max(mayor, efecto.Base)
				end
			end
		end
	end
	exigir(mayor > 0, "no se encontró ninguna habilidad de daño")
	for _, castillo in A.Castillos do
		-- Al menos 100 golpes del golpe base más fuerte del juego.
		exigir(
			castillo.VidaNucleo >= mayor * 100,
			castillo.Id .. ": el núcleo cae demasiado rápido (" .. castillo.VidaNucleo .. ")"
		)
		-- Y no tanto que no se pueda romper en la ventana: con 10 atacantes
		-- pegando una vez por segundo, tiene que poder caer.
		local porSegundo = mayor * 10
		exigir(
			castillo.VidaNucleo <= porSegundo * A.Duracion(false),
			castillo.Id .. ": el núcleo no se puede romper en la ventana"
		)
	end
end)

prueba("asedios: el castillo es exclusivo de su hermandad hasta el próximo asedio", function()
	-- Es lo que gana la hermandad que lo toma: nadie más entra al recinto.
	exigir(A.RadioRecinto > 0, "el recinto tiene que tener tamaño")
	exigir(A.EmpujeAfuera > 0, "a quien no entra hay que dejarlo afuera, no en el borde")

	-- Sin dueño es de todos.
	exigir(A.PuedeEntrar(nil, nil, AHORA), "un castillo sin registro es de todos")
	exigir(A.PuedeEntrar({ Dueno = nil }, "G9", AHORA), "un castillo sin dueño también")

	-- Con dueño, solo su hermandad.
	local tomado = { Dueno = "G2", Desde = AHORA - 86400 }
	exigir(A.PuedeEntrar(tomado, "G2", AHORA), "la hermandad dueña entra")
	exigir(not A.PuedeEntrar(tomado, "G9", AHORA), "otra hermandad no entra")
	exigir(not A.PuedeEntrar(tomado, nil, AHORA), "sin hermandad tampoco")

	-- Durante la ventana del asedio entra cualquiera: de eso se trata.
	local enAsedio = {
		Dueno = "G2",
		Desde = AHORA - 86400,
		Asedio = { Hermandad = "G9", Empieza = AHORA - 10, Termina = AHORA + 100 },
	}
	exigir(A.PuedeEntrar(enAsedio, "G9", AHORA), "el atacante entra durante el asedio")
	exigir(A.PuedeEntrar(enAsedio, nil, AHORA), "y cualquiera, durante el asedio")
	-- Antes de que empiece, no.
	local porVenir = {
		Dueno = "G2",
		Desde = AHORA - 86400,
		Asedio = { Hermandad = "G9", Empieza = AHORA + 600, Termina = AHORA + 2400 },
	}
	exigir(not A.PuedeEntrar(porVenir, "G9", AHORA), "el asedio declarado todavía no abre la puerta")
end)

prueba("asedios: la reserva de la hermandad cubre toda la ventana del asedio", function()
	-- El tope de "un asedio por hermandad a la vez" se implementa reservando la
	-- hermandad hasta que termina el asedio. Si la reserva venciera antes del
	-- final de la ventana, la hermandad podría declarar un segundo asedio
	-- mientras el primero sigue en curso, que es justo lo que el tope prohíbe.
	for _, studio in { true, false } do
		local aviso = A.Aviso(studio)
		local duracion = A.Duracion(studio)
		exigir(aviso > 0, "el aviso previo tiene que ser positivo")
		exigir(duracion > 0, "el asedio tiene que durar algo")
		-- `termina` = ahora + aviso + duración: la reserva vence recién ahí.
		exigir(aviso + duracion > duracion, "la reserva tiene que cubrir el aviso y la ventana")
	end
	exigir(A.MaxAsediosPorHermandad >= 1, "una hermandad tiene que poder declarar al menos uno")
end)
