--!nocheck
-- Geómetra (20/12): catálogo de 30 contra el contrato del prompt maestro.
-- Ids, orden, categorías 8/8/8/6, recargas exactas y persistentes, una sola
-- recarga por SkillId, fichas, talentos y la integración con la clase.

local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local G = cargar("ReplicatedStorage/Configs/GeometraConfig")
local B = cargar("ReplicatedStorage/Configs/GeometraBalanceConfig")
local TalentosConfig = cargar("ReplicatedStorage/Configs/TalentosConfig")

local NOMBRES = {
	"Punto de Anclaje",
	"Vector Cortante",
	"Desplazamiento Vectorial",
	"Conexión de Vértices",
	"Corte Tangencial",
	"Runa de Estabilidad",
	"Impulso de Coordenadas",
	"Lectura del Plano",
	"Triángulo de Convergencia",
	"Muralla de Vectores",
	"Cuadrilátero de Protección",
	"Prisma de Contención",
	"Intersección de Filos",
	"Runa de Descomposición",
	"Nodo de Traslación",
	"Campo de Paralelismo",
	"Hexágono de Dominio",
	"Ruptura del Plano",
	"Estasis Poligonal",
	"Fortaleza Euclidiana",
	"Refracción de Trayectorias",
	"Gravedad de los Seis Vértices",
	"Simetría de Protección",
	"Aceleración del Continuo",
	"Arquitecto del Infinito",
	"Colapso de las Dimensiones",
	"Círculo de Ascensión Geométrica",
	"Dominio Absoluto de las Coordenadas",
}

prueba("geómetra: 30 SkillIds únicos GEOMETER_001..030 en orden estable", function()
	exigir(#G.Habilidades == 30, `{#G.Habilidades} habilidades`)
	local vistos = {}
	for i, h in G.Habilidades do
		local id = string.format("GEOMETER_%03d", i)
		exigir(h.Id == id and h.Numero == i and h.Ref == id, `posición {i}: {h.Id}`)
		exigir(not vistos[h.Id], "repetido " .. h.Id)
		vistos[h.Id] = true
		exigir(G.Indice(id) == i, id .. ": índice")
		if NOMBRES[i] then
			exigir(h.Nombre == NOMBRES[i], `{id}: «{h.Nombre}» ≠ «{NOMBRES[i]}»`)
		end
		exigir(type(h.Descripcion) == "string" and #h.Descripcion > 20, id .. ": descripción")
	end
end)

prueba("geómetra: categorías 8/8/8/6 y recargas exactas", function()
	local por = { 0, 0, 0, 0 }
	for i, h in G.Habilidades do
		por[h.Categoria] += 1
		if i <= 8 then
			exigir(h.Categoria == 1 and h.Cooldown >= 2 and h.Cooldown <= 3, `{h.Id}: I con {h.Cooldown} s`)
			exigir(h.RecargaExacta == nil, h.Id .. ": la I no es exacta")
		else
			local esperado = G.RecargaCategoria[h.Categoria]
			exigir(h.Cooldown == esperado, `{h.Id}: {h.Cooldown} s, el contrato dice {esperado}`)
			exigir(h.RecargaExacta == true, h.Id .. ": recarga sin talentos ni reducciones")
		end
	end
	exigir(por[1] == 8 and por[2] == 8 and por[3] == 8 and por[4] == 6, `{por[1]}/{por[2]}/{por[3]}/{por[4]}`)
	exigir(G.PorCategoria[4] == 6, "PorCategoria")
	exigir(G.RecargaCategoria[2] == 120 and G.RecargaCategoria[3] == 600 and G.RecargaCategoria[4] == 1200, "tabla")
end)

prueba("geómetra: una ficha por habilidad y cada habilidad con su manejador", function()
	local n = 0
	for id in B.Fichas do
		n += 1
		exigir(G.Indice(id) ~= nil, "ficha huérfana " .. id)
	end
	exigir(n == 30, `{n} fichas`)
	for _, h in G.Habilidades do
		local f = B.Fichas[h.Id]
		exigir(h.CostoMana == f.Mana and h.CostoMana > 0, h.Id .. ": maná")
		exigir(h.TiempoCasteo == f.Casteo, h.Id .. ": casteo")
		exigir(string.sub(h.Especial, 1, 3) == "GE_" and h.ResuelveEspecial == true, h.Id .. ": manejador")
		exigir(h.UsaApunte == true and h.MismaInstancia == true, h.Id .. ": apunte/instancia")
		exigir(#h.Efectos == 0, h.Id .. ": efectos fuera de la tubería del Geómetra")
	end
end)

prueba("geómetra: la única resurrección es la 027 y castea", function()
	exigir(G.Resurreccion == "GEOMETER_027", "id")
	local h = G.Habilidades[27]
	exigir(h.Especial == "GE_Ascension" and h.TiempoCasteo > 0, "027")
	for _, x in G.Habilidades do
		if x.Id ~= "GEOMETER_027" then
			exigir(x.Especial ~= "GE_Ascension", x.Id .. " revive")
		end
	end
	local f = B.Fichas.GEOMETER_027
	exigir(f.Figura.Forma == "Hexagono" and f.Figura.Convexa and f.Figura.Consume, "figura")
end)

prueba("geómetra: las técnicas de figura piden la forma correcta", function()
	local formas = {
		GEOMETER_009 = "Triangulo",
		GEOMETER_011 = "Cuadrilatero",
		GEOMETER_017 = "Hexagono",
		GEOMETER_027 = "Hexagono",
	}
	for id, forma in formas do
		local fig = B.Fichas[id].Figura
		exigir(fig and fig.Forma == forma, id)
	end
	exigir(B.Fichas.GEOMETER_026.Figura and B.Fichas.GEOMETER_026.Figura.Forma == nil, "026 acepta cualquiera")
end)

prueba("geómetra: límites, tolerancias y topes son coherentes", function()
	local L = B.Limites
	exigir(L.Nodos == 12 and L.Figuras == 2 and L.Aristas == 18, "límites base")
	exigir(L.Tope.Nodos >= L.Nodos and L.Tope.Figuras >= L.Figuras and L.Tope.Aristas >= L.Aristas, "topes")
	local T = B.Geometria
	exigir(T.LadoMin < T.LadoMax and T.AreaMin < T.AreaMax and T.LadoMax <= B.Colocacion.LargoArista, "tolerancias")
	exigir(B.Rapida.RadioMin <= B.Rapida.RadioMax, "radio rápido")
	for _, r in B.Rapida.Radio do
		exigir(r >= B.Rapida.RadioMin and r <= B.Rapida.RadioMax, "radio fuera de rango")
	end
	exigir(B.Topes.FactorLimites * L.Nodos >= L.Tope.Nodos, "el tope se alcanza")
end)

prueba("geómetra: clase registrada con 4 barras, maná y talentos de costo/rango", function()
	local c = ClassConfig.Clases.Geometra
	exigir(c ~= nil, "sin clase")
	exigir(c.Barras == 4 and c.Recurso == "Maná", "barras/recurso")
	exigir(table.find(ClassConfig.Orden, "Geometra") ~= nil, "orden")
	local t = TalentosConfig.Arbol.Geometra
	exigir(t ~= nil and #t >= 6, "sin talentos")
	for _, x in t do
		for k in x.Por do
			exigir(k == "Costo" or k == "Rango", `{x.Id} toca {k}: los talentos del Geómetra son solo costo y alcance`)
		end
		exigir(x.Habilidad == "*" or G.Indice(x.Habilidad) ~= nil, x.Id .. ": habilidad")
	end
end)
