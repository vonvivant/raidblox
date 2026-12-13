--!nocheck
-- Regresiones del hito C del Arquero sobre lo que comparte con las demás
-- clases: barras, talentos, Asesino, Chatarrero y monturas. El hito tocó
-- piezas comunes (alcance con modificadores, AccionClase con dato, recarga
-- exacta, desplazamientos): estas pruebas fijan que las otras clases no
-- cambiaron por eso.

local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local T = cargar("ReplicatedStorage/Configs/TalentosConfig")
local AsesinoConfig = cargar("ReplicatedStorage/Configs/AsesinoConfig")
local ChatarreroConfig = cargar("ReplicatedStorage/Configs/ChatarreroConfig")
local Monet = cargar("ReplicatedStorage/Configs/MonetizacionConfig")

prueba("regresión: toda clase con barras arma cuatro barras de hasta cuatro", function()
	local conBarras = 0
	for id, def in ClassConfig.Clases do
		if def.Barras then
			conBarras += 1
			exigir(def.Barras == 4, `{id}: {def.Barras} barras`)
			exigir(#ClassConfig.Categorias(id) == 4, `{id}: cuatro categorías`)
			local porDefecto = ClassConfig.BarrasPorDefecto(id)
			local cuenta = {}
			for _, hid in porDefecto do
				for _, h in def.Habilidades do
					if h.Id == hid then
						cuenta[h.Categoria] = (cuenta[h.Categoria] or 0) + 1
					end
				end
			end
			for cat = 1, 4 do
				exigir((cuenta[cat] or 0) <= ClassConfig.RanurasPorBarra, `{id}: barra {cat} con {cuenta[cat]}`)
			end
		end
	end
	exigir(conBarras >= 3, "Chatarrero, Asesino y Arquero usan barras")
end)

prueba("regresión: las barras de una clase no aceptan habilidades de otra", function()
	local barras = ClassConfig.BarrasDe("Asesino", { Asesino = { "DisparoRapido", "EstocadaRapida" } }, nil)
	exigir(table.find(barras, "DisparoRapido") == nil, "un id del Arquero no entra en las barras del Asesino")
	exigir(table.find(barras, "EstocadaRapida") ~= nil, "el del Asesino sí")
	exigir(#barras == #ClassConfig.HabilidadesDisponibles("Asesino"), "no deben limitarse a cuatro por categoria")
end)

prueba("regresión: el Asesino y el Chatarrero conservan sus 30 y su configuración", function()
	exigir(#AsesinoConfig.Habilidades == 30, "Asesino: 30")
	exigir(ClassConfig.Clases.Asesino.Habilidades == AsesinoConfig.Habilidades, "Asesino desde su config")
	exigir(ClassConfig.Clases.Chatarrero.Habilidades == ChatarreroConfig.Habilidades, "Chatarrero desde su config")
	for _, h in AsesinoConfig.Habilidades do
		exigir(h.RecargaExacta == nil, `{h.Id}: la recarga exacta es solo del Arquero`)
		exigir(h.Balistica == nil, `{h.Id}: el Asesino no dispara flechas balísticas`)
	end
	for _, h in ChatarreroConfig.Habilidades do
		exigir(h.RecargaExacta == nil, `{h.Id}: la recarga exacta es solo del Arquero`)
	end
end)

prueba("regresión: los talentos de todas las clases siguen apuntando a habilidades propias", function()
	for clase, arbol in T.Arbol do
		local def = ClassConfig.Clases[clase]
		exigir(def ~= nil, `árbol de {clase}`)
		local ids = {}
		for _, h in def.Habilidades do
			ids[h.Id] = true
		end
		for _, t in arbol do
			exigir(t.Habilidad == "*" or ids[t.Habilidad], `{clase}/{t.Id} → {t.Habilidad}`)
		end
	end
end)

prueba("regresión: las monturas no cambiaron", function()
	local esperado = { Caballo = 24, Corcel = 26, Lobo = 28, Dragon = 27.6 }
	for id, v in esperado do
		exigir(Monet.Monturas[id] and Monet.Monturas[id].Velocidad == v, `{id} a {v}`)
	end
end)
