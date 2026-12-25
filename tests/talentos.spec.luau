--!strict
-- Talentos (NPC-028 Entrenador de Clase y NPC-004 Borrador de Recuerdos).
-- Reglas puras: puntos por nivel, costos por profundidad, requisitos,
-- modificadores y precio del reseteo. Lo que pasa contra el perfil y el combate
-- hay que probarlo en Studio.

local T = cargar("ReplicatedStorage/Configs/TalentosConfig")
local Clases = cargar("ReplicatedStorage/Configs/ClassConfig")
local Chatarrero = cargar("ReplicatedStorage/Configs/ChatarreroConfig")
local GameConfig = cargar("ReplicatedStorage/Configs/GameConfig")
local NPC = cargar("ReplicatedStorage/Configs/NpcArquetiposConfig")

prueba("talentos: todas las clases tienen árbol y apunta a habilidades reales", function()
	local clases = 0
	for clase in Clases.Clases do
		clases += 1
		local arbol = T.Arbol[clase]
		exigir(arbol ~= nil and #arbol > 0, clase .. " no tiene árbol de talentos")
	end
	exigir(clases >= 8, "tendrían que haber al menos 8 clases")

	for clase, arbol in T.Arbol do
		local definicion = Clases.Clases[clase]
		exigir(definicion ~= nil, "el árbol " .. clase .. " no corresponde a ninguna clase")
		-- Qué habilidades existen en esa clase.
		local habilidades: { [string]: boolean } = {}
		for _, hab in definicion.Habilidades do
			habilidades[hab.Id] = true
		end
		if clase == "Chatarrero" then
			for _, hab in Chatarrero.Habilidades do
				habilidades[hab.Id] = true
			end
		end
		local vistos: { [string]: boolean } = {}
		for _, talento in arbol do
			exigir(not vistos[talento.Id], clase .. " repite el talento " .. talento.Id)
			vistos[talento.Id] = true
			exigir(#talento.Nombre > 0, clase .. ": talento sin nombre")
			exigir(
				talento.Habilidad == "*" or habilidades[talento.Habilidad] ~= nil,
				clase .. ": " .. talento.Id .. " modifica una habilidad que no existe: " .. talento.Habilidad
			)
			exigir(talento.Nivel >= 1 and talento.Nivel <= #T.CostoPorNivel, clase .. ": profundidad inválida")
			exigir(next(talento.Por) ~= nil, clase .. ": " .. talento.Id .. " no modifica nada")
			-- Un talento no puede dar un modificador absurdo por punto.
			for clave, porPunto in talento.Por do
				exigir(
					T.Modificadores(clase, { [talento.Id] = 1 }, "x")[clave] ~= nil,
					clase .. ": " .. talento.Id .. " usa un modificador desconocido: " .. clave
				)
				exigir(math.abs(porPunto) <= 0.1, clase .. ": " .. talento.Id .. " cambia demasiado por punto")
			end
		end
	end
end)

prueba("talentos: los puntos arrancan en el nivel 10 y uno por nivel", function()
	exigir(T.PuntosTotales(1) == 0, "al nivel 1 no hay puntos")
	exigir(T.PuntosTotales(T.NivelInicial - 1) == 0, "un nivel antes, tampoco")
	exigir(T.PuntosTotales(T.NivelInicial) == 1, "en el nivel inicial, el primero")
	exigir(T.PuntosTotales(T.NivelInicial + 5) == 6, "uno por nivel")
	local maximo = GameConfig.Progresion.NivelMaximo
	exigir(T.PuntosTotales(maximo) == maximo - T.NivelInicial + 1, "al máximo: " .. T.PuntosTotales(maximo))
	exigir(T.PuntosTotales(maximo + 50) == T.PuntosTotales(maximo), "pasado el máximo no suma más")
	exigir(T.PuntosTotales("x" :: any) == 0, "un nivel que no es número no da puntos")
end)

prueba("talentos: el árbol no se puede llenar al nivel máximo", function()
	-- Es la razón de ser del sistema: si entran todos los puntos, no hay nada
	-- que elegir y el Borrador de Recuerdos no tendría sentido.
	local disponibles = T.PuntosTotales(GameConfig.Progresion.NivelMaximo)
	for clase, arbol in T.Arbol do
		local capacidad = 0
		for _, talento in arbol do
			capacidad += T.CostoRango(talento) * T.MaximoPorTalento
		end
		exigir(
			capacidad > disponibles,
			clase .. ": el árbol entra entero (" .. capacidad .. " <= " .. disponibles .. " puntos)"
		)
	end
	-- Y al revés: tiene que alcanzar para abrir la última profundidad.
	local requisitoFinal = T.RequisitoPorNivel[#T.RequisitoPorNivel] or 0
	exigir(disponibles > requisitoFinal, "con los puntos del nivel máximo no se abre la última rama")
	exigir(T.RequisitoPorNivel[1] == 0, "la primera rama tiene que estar abierta desde el principio")
end)

prueba("talentos: subir valida clase, tope, profundidad y puntos", function()
	local arbol = T.Arbol.Tanque
	local tier1, tier3
	for _, talento in arbol do
		if talento.Nivel == 1 and not tier1 then
			tier1 = talento
		elseif talento.Nivel == 3 and not tier3 then
			tier3 = talento
		end
	end
	exigir(tier1 ~= nil and tier3 ~= nil, "el árbol del Tanque tendría que tener profundidad 1 y 3")

	exigir(T.MotivoNoSubir("Tanque", 30, {}, tier1.Id) == nil, "con puntos de sobra, el primero se puede subir")
	exigir(T.MotivoNoSubir("Tanque", 1, {}, tier1.Id) ~= nil, "al nivel 1 no se puede subir nada")
	exigir(T.MotivoNoSubir("Tanque", 30, {}, "Inventado") ~= nil, "un talento que no existe se rechaza")
	exigir(T.MotivoNoSubir("Archimago", 30, {}, tier1.Id) ~= nil, "un talento de otra clase se rechaza")
	exigir(T.MotivoNoSubir("Tanque", 30, {}, 42 :: any) ~= nil, "un id que no es texto se rechaza")

	-- Tope de rangos.
	local lleno = { [tier1.Id] = T.MaximoPorTalento }
	exigir(T.MotivoNoSubir("Tanque", 60, lleno, tier1.Id) ~= nil, "no se pasa del máximo de rangos")

	-- Profundidad: el tercer nivel pide puntos ya gastados.
	exigir(T.MotivoNoSubir("Tanque", 60, {}, tier3.Id) ~= nil, "sin gastar nada, la rama profunda está cerrada")
	local gastado: { [string]: number } = {}
	for _, talento in arbol do
		if talento.Nivel == 1 then
			gastado[talento.Id] = T.MaximoPorTalento
		end
	end
	local puntos = T.Gastados("Tanque", gastado)
	if puntos >= (T.RequisitoPorNivel[3] or 0) then
		exigir(T.MotivoNoSubir("Tanque", 60, gastado, tier3.Id) == nil, "con el requisito cumplido se abre")
	end

	-- Puntos justos: con el nivel inicial solo alcanza para un rango barato.
	exigir(T.Disponibles("Tanque", T.NivelInicial, {}) == 1, "al nivel 10 hay un punto")
	exigir(T.CostoRango(tier3) > T.CostoRango(tier1), "lo profundo cuesta más por rango")
end)

prueba("talentos: los modificadores multiplican y nunca llegan a cero", function()
	local arbol = T.Arbol.Archimago
	local conRecarga
	for _, talento in arbol do
		if talento.Por.Recarga and talento.Habilidad ~= "*" then
			conRecarga = talento
			break
		end
	end
	exigir(conRecarga ~= nil, "el Archimago tendría que tener un talento de recarga")

	local sin = T.Modificadores("Archimago", {}, conRecarga.Habilidad)
	exigir(sin.Recarga == 1 and sin.Costo == 1 and sin.Danio == 1, "sin talentos, todo en 1")

	local con = T.Modificadores("Archimago", { [conRecarga.Id] = 2 }, conRecarga.Habilidad)
	exigir(con.Recarga == 1 + conRecarga.Por.Recarga * 2, "dos rangos, dos veces el efecto")
	exigir(con.Recarga < 1, "menos recarga tiene que bajar el multiplicador")

	-- Otra habilidad no se entera.
	local otra = T.Modificadores("Archimago", { [conRecarga.Id] = 2 }, "OtraHabilidad")
	exigir(otra.Recarga == 1, "un talento solo toca su habilidad")

	-- Los talentos de "*" tocan cualquiera.
	for _, talento in arbol do
		if talento.Habilidad == "*" then
			local todas = T.Modificadores("Archimago", { [talento.Id] = 1 }, "CualquierCosa")
			local alguno = false
			for clave in talento.Por do
				alguno = alguno or todas[clave] ~= 1
			end
			exigir(alguno, "un talento de todas las habilidades tiene que aplicar siempre")
		end
	end

	-- Piso: ni con rangos imposibles se llega a cero.
	local roto: { [string]: number } = {}
	for _, talento in arbol do
		roto[talento.Id] = 999
	end
	local extremo = T.Modificadores("Archimago", roto, conRecarga.Habilidad)
	exigir(extremo.Recarga >= 0.25 and extremo.Costo >= 0.25, "los multiplicadores tienen piso")
	exigir(T.Modificadores("Inventada", {}, "x").Recarga == 1, "una clase que no existe no modifica nada")
end)

prueba("talentos: el reseteo es gratis una vez y después se duplica", function()
	exigir(T.CostoReset(0) == 0, "el primero es gratis")
	exigir(T.CostoReset(1) == T.ResetBase, "el segundo cuesta la base")
	exigir(T.CostoReset(2) == T.ResetBase * 2, "el tercero, el doble")
	exigir(T.CostoReset(3) == T.ResetBase * 4, "y así")
	exigir(T.CostoReset(50) == T.ResetTope, "con tope")
	exigir(T.CostoReset(-5) == 0, "un contador negativo no cobra")
	exigir(T.TextoReset(0) == "gratis", "texto del primero")
	exigir(string.find(T.TextoReset(1), tostring(T.ResetBase)) ~= nil, "el texto trae el precio")
end)

prueba("talentos: el texto de un talento sale del mismo lugar que el efecto", function()
	local talento = T.Arbol.Tanque[1]
	local uno = T.TextoTalento(talento, 1)
	local dos = T.TextoTalento(talento, 2)
	exigir(#uno > 0 and uno ~= dos, "el texto tiene que cambiar con los rangos")
	for clave, porPunto in talento.Por do
		local esperado = math.floor(math.abs(porPunto * 2) * 100 + 0.5)
		exigir(string.find(dos, tostring(esperado)) ~= nil, "el texto no coincide con el efecto de " .. clave)
	end
	exigir(T.TextoTalento(talento, 99) == T.TextoTalento(talento, T.MaximoPorTalento), "el texto respeta el tope")
end)

prueba("talentos: los dos NPC que los atienden están completos", function()
	local entrenador = NPC.Arquetipos.EntrenadorClase
	local borrador = NPC.Arquetipos.BorradorRecuerdos
	exigir(entrenador.Numero == 28 and borrador.Numero == 4, "números de los NPC")
	exigir(entrenador.Estado == "Listo", "el Entrenador de Clase ya tiene sistema")
	exigir(borrador.Estado == "Listo", "el Borrador de Recuerdos ya tiene sistema")
	local abre, olvida = false, false
	for _, servicio in entrenador.Servicios or {} do
		abre = abre or servicio.Accion == "TalentosAbrir"
		exigir(servicio.Costo == 0, "ver tus talentos no puede costar oro")
	end
	for _, servicio in borrador.Servicios or {} do
		olvida = olvida or servicio.Accion == "TalentosOlvidar"
		-- El costo real lo cotiza el servidor (se duplica cada vez).
		exigir(servicio.Costo == 0 and servicio.Cotiza == true, "el reseteo tiene que cotizarse en el momento")
	end
	exigir(abre, "el Entrenador tiene que abrir el árbol")
	exigir(olvida, "el Borrador tiene que poder olvidar los talentos")
end)
