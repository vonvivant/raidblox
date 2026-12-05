-- Recolección: las condiciones que tienen que valer para que apretar E termine
-- en una recompensa. Nacieron de un bug real: los nodos mostraban el cartel y
-- recolectar no daba nada, porque el jugador no podía tener equipadas las tres
-- herramientas a la vez y había un solo slot.
local PROF = cargar("ReplicatedStorage/Configs/ProfesionesConfig")
local ITEMS = cargar("ReplicatedStorage/Configs/ItemCatalog")
local NPCS = cargar("ReplicatedStorage/Configs/NpcArquetiposConfig")

prueba("estaciones: fabricar alcanza desde donde el NPC artesano te atiende", function()
	-- El artesano abre la ventana de recetas a `DistanciaInteraccion`, y el
	-- primer `CraftearIniciar` se valida contra `DistanciaEstacion`: si la
	-- segunda es menor, queda una franja donde el NPC te atiende y fabricar
	-- rebota. Es la misma forma del bug reportado dos veces ("apretás y no pasa
	-- nada"), por eso vive en esta tanda.
	exigir(
		PROF.DistanciaEstacion >= NPCS.DistanciaInteraccion,
		"DistanciaEstacion ("
			.. PROF.DistanciaEstacion
			.. ") es menor que DistanciaInteraccion ("
			.. NPCS.DistanciaInteraccion
			.. "): hay una franja donde el artesano atiende y fabricar rechaza"
	)
end)

prueba("recoleccion: cada nodo pide una herramienta que existe como ítem", function()
	local herramientas: { [string]: boolean } = {}
	for id, def in PROF.Nodos do
		exigir(def.Herramienta ~= nil, id .. " no dice con qué se recolecta")
		exigir(PROF.Profesiones[def.Profesion] ~= nil, id .. " apunta a una profesión que no existe")
		exigir(ITEMS[def.ItemId] ~= nil, id .. " da un ítem que no existe: " .. def.ItemId)
		herramientas[def.Herramienta] = true
	end
	-- Para cada tipo de herramienta que piden los nodos tiene que haber al menos
	-- un ítem en el catálogo que la provea; si no, el nodo es inrecolectable.
	for tipo in herramientas do
		local hay = false
		for _, def in ITEMS do
			if def.Herramienta == tipo then
				hay = true
				break
			end
		end
		exigir(hay, "ningún ítem del catálogo es una herramienta de tipo " .. tipo)
	end
end)

prueba("recoleccion: el kit inicial cubre toda profesión de recolección de nivel 1", function()
	local delKit: { [string]: boolean } = {}
	for _, itemId in PROF.KitInicial do
		local def = ITEMS[itemId]
		exigir(def ~= nil, "el kit inicial entrega un ítem que no existe: " .. itemId)
		if def.Herramienta then
			delKit[def.Herramienta] = true
		end
	end
	for id, def in PROF.Nodos do
		if (def.NivelRequerido or 0) <= 1 then
			exigir(
				delKit[def.Herramienta] == true,
				id
					.. " se puede recolectar desde nivel 1 pero el kit inicial no trae su herramienta ("
					.. def.Herramienta
					.. ")"
			)
		end
	end
end)

prueba("recoleccion: hay un solo slot de herramienta, así que el kit trae una de cada tipo", function()
	-- El servidor equipa sola la herramienta correcta al apretar E. Eso solo
	-- funciona si el jugador tiene la pieza en la mochila: el kit no puede
	-- traer dos picos y ninguna hoz.
	local vistos: { [string]: number } = {}
	for _, itemId in PROF.KitInicial do
		local def = ITEMS[itemId]
		if def and def.Herramienta then
			vistos[def.Herramienta] = (vistos[def.Herramienta] or 0) + 1
		end
	end
	for tipo, cuantas in vistos do
		exigir(cuantas == 1, "el kit inicial trae " .. cuantas .. " herramientas de tipo " .. tipo)
	end
end)

prueba("recoleccion: la zona verde cae entera dentro de la barra", function()
	local mj = PROF.Minijuego
	exigir(mj.InicioZonaMin > 0, "la zona no puede empezar antes de la barra")
	exigir(mj.InicioZonaMin <= mj.InicioZonaMax, "el rango de inicio de la zona está invertido")
	exigir(
		mj.InicioZonaMax + mj.AnchoZona <= mj.DuracionBarra,
		"la zona verde se puede caer del final de la barra: sería imposible acertar"
	)
	-- Si la zona ocupara casi toda la barra el minijuego no sería un minijuego;
	-- si fuera más fina que la latencia tolerada, sería injugable.
	local fraccion = mj.AnchoZona / mj.DuracionBarra
	exigir(fraccion > 0.05 and fraccion < 0.6, "el ancho de la zona verde es poco razonable: " .. fraccion)
	exigir(mj.AnchoZona > mj.ToleranciaLatencia, "la zona verde es más fina que la tolerancia de latencia")
	exigir(mj.LatenciaMaxima < mj.DuracionBarra, "se aceptarían golpes de antes de que empezara la barra")
end)

prueba("guerra: todo recurso que piden las etapas se puede recolectar", function()
	local GUERRA = cargar("ReplicatedStorage/Configs/GuerraConfig")
	for _, etapa in GUERRA.Etapas do
		for recurso, cantidad in etapa.Requisitos do
			local def = GUERRA.Recursos[recurso]
			exigir(def ~= nil, etapa.Id .. " pide " .. recurso .. ", que no es un recurso recolectable")
			exigir(cantidad > 0, etapa.Id .. " pide una cantidad inválida de " .. recurso)
			if def then
				exigir(def.Cantidad > 0, recurso .. " no entrega nada por recolección")
				exigir(def.Respawn > 0, recurso .. " no vuelve a aparecer")
				-- La presión se valida en el servidor con un margen del 20%: una
				-- duración de 0 haría que cualquier toque contara.
				exigir(def.Duracion > 0, recurso .. " se recolectaría con un toque instantáneo")
			end
		end
	end
	-- Un viaje tiene que poder llevar algo útil: si la capacidad fuera menor que
	-- lo que da un solo nodo, recolectar sobraría siempre.
	for recurso, def in GUERRA.Recursos do
		exigir(
			GUERRA.CapacidadCarga >= def.Cantidad,
			"la capacidad de carga es menor que lo que da un nodo de " .. recurso
		)
	end
	exigir(GUERRA.JugadoresMinimosEnStudio >= 1, "en Studio tiene que poder arrancar una partida de prueba")
	exigir(
		GUERRA.JugadoresMinimos >= GUERRA.JugadoresMinimosEnStudio,
		"el mínimo real no puede ser más laxo que el de Studio"
	)
end)

prueba("recoleccion: el nivel pedido por un nodo es alcanzable", function()
	for id, def in PROF.Nodos do
		local nivel = def.NivelRequerido or 0
		exigir(nivel >= 0 and nivel <= PROF.NivelMaximo, id .. " pide un nivel fuera de rango: " .. nivel)
		if nivel > 1 then
			-- Tiene que haber alguna forma de subir esa profesión hasta ahí:
			-- al menos un nodo de la misma profesión pedible desde más abajo.
			local hayEscalon = false
			for otroId, otro in PROF.Nodos do
				if otroId ~= id and otro.Profesion == def.Profesion and (otro.NivelRequerido or 0) < nivel then
					hayEscalon = true
					break
				end
			end
			exigir(hayEscalon, id .. " pide nivel " .. nivel .. " y no hay nodo más bajo para subir " .. def.Profesion)
		end
	end
end)
