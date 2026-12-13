--!nocheck
-- Pruebas del catálogo completo siempre disponible.
-- El default histórico de cuatro posiciones por categoría solo establece la
-- distribución visual inicial; jamás limita las habilidades ejecutables.

local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")

prueba("barras: el default de cada clase son habilidades de esa clase", function()
	for id, def in ClassConfig.Clases do
		local lista = ClassConfig.BarrasPorDefecto(id)
		local propias: { [string]: boolean } = {}
		for _, h in def.Habilidades do
			propias[h.Id] = true
		end
		for _, habId in lista do
			exigir(propias[habId], `la clase {id} trae por defecto la habilidad {habId}, que no es suya`)
		end
	end
end)

prueba("barras: una clase con barras trae cuatro por categoría", function()
	for id, def in ClassConfig.Clases do
		-- El Summoner arma sus barras en sesión con la invocación activa: no
		-- tiene lista por defecto (docs/summoner.md H10; su regla la prueba
		-- summoner-catalogo.spec.luau).
		if not def.Barras or def.BarrasDerivadas then
			continue
		end
		-- El Mago Elemental no tiene UNA barra por defecto sino una por
		-- elemento, con 4/3/2/1 (sus categorías traen 4/3/2/1 habilidades):
		-- lo prueba mago-elemental-hud.spec.luau.
		if def.Elemental then
			continue
		end
		local lista = ClassConfig.BarrasPorDefecto(id)
		local porCategoria: { [number]: number } = {}
		for _, habId in lista do
			for _, h in def.Habilidades do
				if h.Id == habId then
					local cat = h.Categoria or 1
					porCategoria[cat] = (porCategoria[cat] or 0) + 1
				end
			end
		end
		for barra = 1, def.Barras do
			exigir(
				porCategoria[barra] == 4,
				`la clase {id} trae {tostring(porCategoria[barra])} habilidades en la barra {barra}, tendrían que ser 4`
			)
		end
		exigir(
			#lista == def.Barras * 4,
			`la clase {id} trae {#lista} habilidades por defecto y tendría que traer {def.Barras * 4}`
		)
	end
end)

prueba("barras: una clase sin barras no trae más de las que tiene", function()
	for id, def in ClassConfig.Clases do
		if def.Barras then
			continue
		end
		local lista = ClassConfig.BarrasPorDefecto(id)
		exigir(#lista <= #def.Habilidades, `la clase {id} trae {#lista} habilidades y solo tiene {#def.Habilidades}`)
	end
end)

prueba("barras: una clase que no existe no rompe nada", function()
	-- El perfil puede traer "SinClase" o una clase que se quitó del juego.
	exigir(#ClassConfig.BarrasPorDefecto("SinClase") == 0, "SinClase no tendría que traer habilidades")
	exigir(#ClassConfig.BarrasPorDefecto("ClaseBorrada") == 0, "una clase inexistente tendría que dar lista vacía")
	exigir(#ClassConfig.BarrasPorDefecto(nil) == 0, "sin clase tendría que dar lista vacía")
end)

prueba("barras: las categorías son de la clase y acompañan a sus barras", function()
	for id, def in ClassConfig.Clases do
		local cats = ClassConfig.Categorias(id)
		if def.Barras then
			exigir(
				#cats == def.Barras,
				`la clase {id} tiene {def.Barras} barras y {#cats} categorías: la interfaz quedaría sin nombre`
			)
			for i, c in cats do
				exigir(c.Nombre ~= nil and c.Nombre ~= "", `la barra {i} de {id} no tiene nombre`)
				exigir(c.Recarga ~= nil and c.Recarga ~= "", `la barra {i} de {id} no dice su recarga`)
			end
		else
			exigir(#cats == 0, `la clase {id} no usa barras pero declara categorías`)
		end
	end
	exigir(#ClassConfig.Categorias("ClaseBorrada") == 0, "una clase inexistente tendría que dar cero categorías")
end)

prueba("calidades: están en el vocabulario común y las cinco tienen color", function()
	local HabilidadTipos = cargar("ReplicatedStorage/Configs/HabilidadTipos")
	local esperadas = { "Comun", "Inusual", "Rara", "Epica", "Legendaria" }
	for _, nombre in esperadas do
		local c = HabilidadTipos.Calidades[nombre]
		exigir(c ~= nil, `falta la calidad {nombre}`)
		exigir(c.Nombre ~= nil and c.Nombre ~= "", `la calidad {nombre} no tiene texto`)
		-- El arnés simula Color3 como una tabla con R, G y B, así que se
		-- comprueba la forma y no el tipo del motor.
		exigir(c.Color ~= nil and c.Color.R ~= nil, `la calidad {nombre} no tiene color`)
	end
	-- Toda habilidad que declara calidad tiene que usar una de las cinco.
	for id, def in ClassConfig.Clases do
		for _, h in def.Habilidades do
			if h.Calidad then
				exigir(
					HabilidadTipos.Calidades[h.Calidad] ~= nil,
					`{id}/{h.Id} declara la calidad {h.Calidad}, que no existe`
				)
			end
		end
	end
end)

-- La disponibilidad ya no depende de qué tenía equipado el perfil antes.
-- Las barras por defecto de 16 casillas son solo una presentación inicial.
-- El catálogo entero de la clase se puede usar sin límite por categoría.

prueba("habilidades disponibles: todas las propias, sin limite de cuatro por categoria", function()
	for id, def in ClassConfig.Clases do
		local disponibles = ClassConfig.HabilidadesDisponibles(id)
		if def.BarrasDerivadas then
			exigir(#disponibles == 0, `{id}: la entidad activa decide sus habilidades`)
		elseif def.Elemental then
			-- Mago Elemental: sin elemento, ninguna; con su elemento, sus diez
			-- (y ninguna de otro), siempre sin equipamiento manual.
			exigir(#disponibles == 0, `{id}: sin consagración no tiene habilidades disponibles`)
			local porElemento: { [string]: number } = {}
			for _, h in def.Habilidades do
				local elemento = h.ElementId :: string
				porElemento[elemento] = (porElemento[elemento] or 0) + 1
				local vista = ClassConfig.ClaveVista(id, elemento)
				exigir(
					table.find(ClassConfig.HabilidadesDisponibles(vista), h.Id) ~= nil,
					`{id}/{h.Id}: no está disponible con su elemento consagrado`
				)
			end
			for elemento, n in porElemento do
				local lista = ClassConfig.HabilidadesDisponibles(ClassConfig.ClaveVista(id, elemento))
				exigir(#lista == n, `{id}/{elemento}: {#lista} disponibles, se esperaban {n}`)
			end
		else
			local esperadas = 0
			for _, h in def.Habilidades do
				if not h.Selector then
					esperadas += 1
					exigir(table.find(disponibles, h.Id) ~= nil, `{id}/{h.Id}: habilidad bloqueada por equipamiento`)
				end
			end
			exigir(#disponibles == esperadas, `{id}: {#disponibles} disponibles, se esperaban {esperadas}`)
			exigir(#ClassConfig.BarrasDe(id, nil, nil) == esperadas, `{id}: API legado limita habilidades`)
			if def.Barras then
				exigir(
					esperadas > #ClassConfig.BarrasPorDefecto(id),
					`{id}: falta probar habilidades fuera de las 16 visuales`
				)
			end
		end
	end
end)

prueba("habilidades disponibles: quinta o sexta de una categoria funciona", function()
	for _, clase in { "Asesino", "Chatarrero", "Arquero" } do
		local def = ClassConfig.Clases[clase]
		local disponibles = ClassConfig.BarrasDe(clase, {}, {})
		local porCategoria = {}
		for _, h in def.Habilidades do
			local cat = h.Categoria or 1
			porCategoria[cat] = (porCategoria[cat] or 0) + 1
			if porCategoria[cat] > 4 and not h.Selector then
				exigir(
					table.find(disponibles, h.Id) ~= nil,
					`{clase}: la habilidad {h.Id} de categoria {cat} no quedó disponible`
				)
			end
		end
	end
end)

prueba("habilidades disponibles: perfiles antiguos no restringen ni contaminan clases", function()
	local legacy = { "EstocadaRapida", "NoExiste", "DisparoRapido" }
	local antiguas = {
		Asesino = { "EstocadaRapida" },
		Chatarrero = {},
	}
	for _, clase in { "Asesino", "Chatarrero", "Arquero" } do
		local catalogo = ClassConfig.HabilidadesDisponibles(clase)
		local leidas = ClassConfig.BarrasDe(clase, antiguas, legacy)
		exigir(#leidas == #catalogo, `{clase}: el perfil viejo limitó el catálogo`)
		for i, id in catalogo do
			exigir(leidas[i] == id, `{clase}: la habilidad {id} no coincide con el catálogo`)
		end
	end
	exigir(
		table.find(ClassConfig.BarrasDe("Asesino", antiguas, legacy), "DisparoRapido") == nil,
		"una habilidad de otra clase no puede habilitarse"
	)
end)

prueba("habilidades disponibles: Summoner, sin clase y clases borradas", function()
	exigir(#ClassConfig.HabilidadesDisponibles("Summoner") == 0, "Summoner no usa catalogo personal equipable")
	exigir(
		#ClassConfig.BarrasDe("Summoner", { Summoner = { "Invalida" } }, {}) == 0,
		"Summoner ignora equipamiento guardado"
	)
	exigir(#ClassConfig.BarrasDe(nil, nil, nil) == 0, "sin clase no hay habilidades")
	exigir(#ClassConfig.BarrasDe("SinClase", nil, {}) == 0, "SinClase no existe")
	exigir(#ClassConfig.HabilidadesDisponibles("ClaseBorrada") == 0, "clase borrada no habilita nada")
end)
