--!nocheck
-- Pruebas de que las barras por defecto son de la clase y no de otra.
--
-- Por qué existen: la regla de las barras por defecto —las primeras cuatro
-- habilidades de cada categoría— vivía en `ChatarreroConfig`, y tanto el
-- servidor como la interfaz la leían de ahí para **cualquier** clase. Hoy eso
-- no se nota porque el Chatarrero es la única clase con barras. Pero
-- `CombatManager` no deja lanzar una habilidad que no esté en las barras, así
-- que el día que una segunda clase tuviera 30 habilidades, un jugador nuevo de
-- esa clase habría recibido los ids del Chatarrero y **no habría podido lanzar
-- nada propio**: ni un ataque básico.
--
-- Es un bug latente que la clase Asesino iba a activar, no uno que estuviera
-- dando la cara. De ahí que la prueba recorra todas las clases y no una.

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

-- Barras guardadas por clase (07/12). Antes había una sola lista para todas
-- las clases: un jugador que acomodaba sus barras de Chatarrero y se cambiaba
-- a Asesino conservaba esa lista, y como el servidor no deja lanzar lo que no
-- está en las barras, no podía lanzar nada.

local function primeras(clase: string, n: number): { string }
	local lista = {}
	for i = 1, n do
		table.insert(lista, ClassConfig.Clases[clase].Habilidades[i].Id)
	end
	return lista
end

prueba("barras por clase: las del Chatarrero no se le pegan al Asesino", function()
	local delChatarrero = ClassConfig.BarrasPorDefecto("Chatarrero")
	local asesino = ClassConfig.BarrasDe("Asesino", nil, delChatarrero)
	for _, id in asesino do
		local esDelAsesino = false
		for _, h in ClassConfig.Clases.Asesino.Habilidades do
			if h.Id == id then
				esDelAsesino = true
			end
		end
		exigir(esDelAsesino, `al cambiar a Asesino quedó equipada {id}, que es del Chatarrero`)
	end
	exigir(#asesino == 16, `el Asesino tendría que arrancar con sus 16 por defecto, tiene {#asesino}`)
end)

prueba("barras por clase: un perfil viejo del Chatarrero conserva su loadout", function()
	local elegidas = primeras("Chatarrero", 3)
	local leidas = ClassConfig.BarrasDe("Chatarrero", nil, elegidas)
	exigir(#leidas == 3 and leidas[1] == elegidas[1], "la lista vieja del Chatarrero tendría que seguir valiendo")
end)

prueba("barras por clase: guardar las de una clase no toca las de otra", function()
	local porClase = {
		Asesino = { "EstocadaRapida" },
		Chatarrero = primeras("Chatarrero", 2),
	}
	local a = ClassConfig.BarrasDe("Asesino", porClase, nil)
	local c = ClassConfig.BarrasDe("Chatarrero", porClase, nil)
	exigir(#a == 1 and a[1] == "EstocadaRapida", "las del Asesino tendrían que ser las suyas")
	exigir(#c == 2, "las del Chatarrero tendrían que ser las suyas")
end)

prueba("barras por clase: lo guardado gana a la lista vieja, aunque esté vacío", function()
	local vacias = ClassConfig.BarrasDe("Chatarrero", { Chatarrero = {} }, primeras("Chatarrero", 4))
	exigir(#vacias == 0, "si el jugador sacó todo, se respeta: no se le vuelve a llenar")
end)

prueba("barras por clase: una lista vieja mezclada no vale para nadie", function()
	local mezcla = { "EstocadaRapida", ClassConfig.Clases.Chatarrero.Habilidades[1].Id }
	local a = ClassConfig.BarrasDe("Asesino", nil, mezcla)
	exigir(#a == 16, "una lista vieja con habilidades de dos clases tendría que ignorarse")
end)

prueba("barras por clase: se sanea lo inválido, lo repetido y lo que sobra", function()
	local sucias = {
		"EstocadaRapida",
		"EstocadaRapida", -- repetida
		"NoExiste", -- inventada
		42, -- ni siquiera es texto
		"GolpeBajo",
		"PasoSombra",
		"CorteVenenoso",
		"PosturaEvasiva", -- la quinta de la categoría I
	}
	local limpias = ClassConfig.BarrasDe("Asesino", { Asesino = sucias }, nil)
	exigir(#limpias == 4, `tendrían que quedar 4 (una por id, máximo 4 por categoría), quedaron {#limpias}`)
	exigir(table.find(limpias, "NoExiste") == nil, "un id inventado no puede quedar equipado")
	exigir(table.find(limpias, "PosturaEvasiva") == nil, "la quinta de una categoría no entra")
end)

prueba("barras por clase: sin clase o con una que no existe, ninguna", function()
	exigir(#ClassConfig.BarrasDe(nil, nil, nil) == 0, "sin clase, sin barras")
	exigir(#ClassConfig.BarrasDe("SinClase", nil, { "EstocadaRapida" }) == 0, "SinClase no tiene barras")
end)
