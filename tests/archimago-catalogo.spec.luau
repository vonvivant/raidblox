--!nocheck
-- Archimago (25/12): el catálogo de 30 contra la orden, la migración de la
-- clase y que nada de las clases vecinas cambie (docs/archimago.md).

local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local A = cargar("ReplicatedStorage/Configs/ArchimagoConfig")
local B = cargar("ReplicatedStorage/Configs/ArchimagoBalanceConfig")
local MagoElementalConfig = cargar("ReplicatedStorage/Configs/MagoElementalConfig")
local ArcanistaConfig = cargar("ReplicatedStorage/Configs/ArcanistaConfig")
local TalentosConfig = cargar("ReplicatedStorage/Configs/TalentosConfig")

local NOMBRES = {
	"Descarga de Fuego",
	"Flecha de Hielo",
	"Orbe de Chispa",
	"Barrera Arcana",
	"Teletransporte Corto",
	"Nova de Escarcha Menor",
	"Misil Arcano Rápido",
	"Meditación de Maná",
	"Meteorito",
	"Ventisca",
	"Cadena de Relámpagos",
	"Escudo de Llamas",
	"Polimorfia",
	"Invisibilidad Arcana",
	"Pozo de Maná",
	"Onda de Choque Mágica",
	"Tormenta de Fuego Cataclísmica",
	"Prisión de Hielo Absoluto",
	"Sobrecarga de Rayo",
	"Cono de Frío Extremo",
	"Invocación de Elemental de Fuego",
	"Singularidad Arcana",
	"Claridad Mental Suprema",
	"Aura de Escudo Espejo",
	"Avatar del Archimago",
	"Apocalipsis Elemental",
	"Dominio Temporal",
	"Cataclismo de Meteoros Múltiples",
	"Barrera de Invulnerabilidad Arcana",
	"El Legado del Primer Hechicero",
}

local function finito(x)
	return type(x) == "number" and x == x and x > -math.huge and x < math.huge
end

prueba("archimago: 30 hechizos únicos, en orden, 8/8/8/6", function()
	local h = A.Habilidades
	exigir(#h == 30, `son {#h}`)
	local vistos = {}
	local porCat = { 0, 0, 0, 0 }
	for i, x in h do
		local id = string.format("ARCHIMAGO_%03d", i)
		exigir(x.Id == id, `{i}: {x.Id}`)
		exigir(x.Nombre == NOMBRES[i], `{id}: {x.Nombre}`)
		exigir(not vistos[x.Id], `{x.Id} repetido`)
		vistos[x.Id] = true
		porCat[x.Categoria] += 1
	end
	exigir(porCat[1] == 8 and porCat[2] == 8 and porCat[3] == 8 and porCat[4] == 6, "no es 8/8/8/6")
end)

prueba("archimago: recargas 2–3 / 120 / 600 / 1200, exactas en II–IV", function()
	for _, x in A.Habilidades do
		if x.Categoria == 1 then
			exigir(x.Cooldown >= 2 and x.Cooldown <= 3, `{x.Id}: {x.Cooldown}`)
			exigir(not x.RecargaExacta, `{x.Id}: la I no es exacta`)
		else
			local esperado = ({ 120, 600, 1200 })[x.Categoria - 1]
			exigir(x.Cooldown == esperado, `{x.Id}: {x.Cooldown}`)
			exigir(x.RecargaExacta == true, `{x.Id}: no es exacta`)
			exigir(x.Cooldown >= ClassConfig.CooldownLargo, `{x.Id}: no sobreviviría a morir`)
		end
	end
end)

prueba("archimago: campos finitos, manejador y resolución propia", function()
	for _, x in A.Habilidades do
		exigir(finito(x.CostoMana) and x.CostoMana >= 0, `{x.Id}: costo`)
		exigir(finito(x.TiempoCasteo) and x.TiempoCasteo >= 0, `{x.Id}: casteo`)
		exigir(finito(x.Rango) and x.Rango >= 0, `{x.Id}: rango`)
		exigir(type(x.Especial) == "string" and string.sub(x.Especial, 1, 3) == "AR_", `{x.Id}: sin manejador`)
		exigir(x.ResuelveEspecial == true and x.MismaInstancia == true, `{x.Id}: no la resuelve el Archimago`)
		exigir(x.Radio == nil or (finito(x.Radio) and x.Radio > 0), `{x.Id}: radio`)
		exigir(A.Elementos[x.Id] ~= nil, `{x.Id}: sin elemento`)
	end
end)

prueba("archimago: valores que fija la orden", function()
	local por = {}
	for _, x in A.Habilidades do
		por[x.Id] = x
	end
	exigir(por.ARCHIMAGO_001.TiempoCasteo == 1, "Descarga: 1 s")
	exigir(por.ARCHIMAGO_002 and B.Flecha.Lentitud == 20, "Flecha: 20 %")
	exigir(B.Orbe.Total == 2, "Orbe: 2 en total")
	exigir(B.Blink.Distancia == 8, "Blink: 8 studs")
	exigir(B.Nova.Radio == 5 and B.Nova.Congelar == 1.5 and por.ARCHIMAGO_006.Radio == 5, "Nova: 5 studs y 1,5 s")
	exigir(B.Misil.Cantidad == 3, "Misiles: 3")
	local m = por.ARCHIMAGO_008
	exigir(
		m.TiempoCasteo == 3 and m.CasteoFijo == true and m.Cooldown == 3,
		"Meditación: canal fijo de 3 s y 3 s después"
	)
	exigir(B.Meditacion.Porcentaje == 30, "Meditación: 30 %")
	exigir(por.ARCHIMAGO_009.TiempoCasteo == 2.5, "Meteorito: 2,5 s")
	exigir(B.Ventisca.Duracion == 6, "Ventisca: 6 s")
	exigir(B.Cadena.Total == 5, "Cadena: 5 en total")
	exigir(B.EscudoLlamas.Duracion == 6 and B.Polimorfia.Duracion == 6, "6 s")
	exigir(B.Invisibilidad.Duracion == 5 and B.Pozo.Duracion == 15, "invisibilidad 5 s, pozo 15 s")
	exigir(B.Onda.Radio == 10 and por.ARCHIMAGO_016.Radio == 10, "Onda: 10 studs")
	exigir(B.Tormenta.Duracion == 8 and B.Prision.Duracion == 5, "tormenta 8 s, prisión 5 s")
	exigir(B.Sobrecarga.Duracion == 10 and B.Elemental.Duracion == 25 and B.Singularidad.Duracion == 3, "10 / 25 / 3 s")
	exigir(
		B.Claridad.Duracion == 10 and B.Espejo.Duracion == 8 and B.Espejo.Porcentaje == 40,
		"claridad 10 s, espejo 8 s 40 %"
	)
	local av = B.Avatar
	exigir(
		av.Duracion == 20 and av.FactorMana == 2 and av.FactorCosto == 0.5 and av.FactorDanio == 1.75,
		"Avatar 20 s ×2 ×0,5 ×1,75"
	)
	local d = B.Dominio
	exigir(d.Radio == 35 and d.Duracion == 12 and d.Ataque == 50 and d.Casteo == 50 and d.Movimiento == 30, "Dominio")
	exigir(B.Cataclismo.Cantidad == 5, "Cataclismo: 5")
	exigir(B.Invulnerabilidad.Duracion == 6 and B.Legado.Duracion == 15, "6 s y 15 s")
	local legendarias = 0
	for _, x in A.Habilidades do
		if x.Calidad == "Legendaria" then
			legendarias += 1
			exigir(x.Categoria == 4, `{x.Id}: legendaria fuera de la IV`)
		end
	end
	exigir(legendarias == 6, `legendarias: {legendarias}`)
end)

prueba("archimago: una sola profesión (Mago -> Archimago), mismas estadísticas", function()
	exigir(ClassConfig.Clases.Mago == nil, "el Mago sigue siendo una clase aparte")
	local def = ClassConfig.Clases.Archimago
	exigir(def ~= nil and def.Habilidades == A.Habilidades, "falta la clase")
	exigir(def.Elemental == nil, "el Archimago no se consagra")
	exigir(
		table.find(ClassConfig.Orden, "Archimago") ~= nil and table.find(ClassConfig.Orden, "Mago") == nil,
		"selector"
	)
	local b = def.Base
	exigir(
		b.Vida == 80
			and b.Mana == 150
			and b.RegenMana == 5
			and b.Ataque == 4
			and b.Poder == 18
			and b.Defensa == 4
			and b.Critico == 0.08,
		"cambió la base"
	)
	local n = def.PorNivel
	exigir(
		n.Vida == 8 and n.Mana == 12 and n.RegenMana == 0.3 and n.Poder == 3 and n.Defensa == 0.6,
		"cambió el crecimiento"
	)
	exigir(def.MultiplicadorAmenaza == 1, "amenaza")
end)

prueba("archimago: el alias es exacto (nada de prefijos ni subcadenas)", function()
	exigir(ClassConfig.Canonica("Mago") == "Archimago", "Mago no se traduce")
	exigir(ClassConfig.Canonica("Archimago") == "Archimago", "identidad")
	for _, otro in { "MagoElemental", "Arcanista", "mago", "Mago ", "MagoX", "Healer" } do
		exigir(ClassConfig.Canonica(otro) == otro, `tradujo {otro}`)
	end
	exigir(ClassConfig.Canonica(3) == 3, "un no-texto no se toca")
	exigir(ClassConfig.HabilidadCanonica("Archimago", "Meteoro") == "ARCHIMAGO_009", "SkillId viejo")
	exigir(
		ClassConfig.HabilidadCanonica("Archimago", "Inventado") == "Inventado",
		"un id desconocido no se vuelve otro"
	)
	exigir(ClassConfig.HabilidadCanonica("Tanque", "Meteoro") == "Meteoro", "solo para el Archimago")
	for viejo, nuevo in A.Legado do
		local existe = false
		for _, x in A.Habilidades do
			existe = existe or x.Id == nuevo
		end
		exigir(existe, `{viejo} apunta a {nuevo}, que no existe`)
	end
end)

prueba("archimago: los talentos del Mago siguen (mismos ids) y apuntan a hechizos que existen", function()
	local arbol = TalentosConfig.Arbol.Archimago
	exigir(arbol ~= nil and TalentosConfig.Arbol.Mago == nil, "árbol")
	local ids = {}
	for _, x in A.Habilidades do
		ids[x.Id] = true
	end
	local esperados = { ManoRapida = true, LlamaViva = true, EscarchaExtendida = true, CaidaPrecisa = true }
	for _, t in arbol do
		esperados[t.Id] = nil
		exigir(t.Habilidad == "*" or ids[t.Habilidad], `{t.Id} apunta a {t.Habilidad}`)
	end
	exigir(next(esperados) == nil, "se perdió un talento del Mago")
end)

prueba("archimago: el Mago Elemental y el Arcanista no cambiaron", function()
	local me = ClassConfig.Clases.MagoElemental
	exigir(
		me and me.Elemental == true and #me.Habilidades == 80 and me.Habilidades == MagoElementalConfig.Habilidades,
		"Mago Elemental"
	)
	local ar = ClassConfig.Clases.Arcanista
	exigir(ar and ar.Habilidades == ArcanistaConfig.Habilidades, "Arcanista")
	for _, x in A.Habilidades do
		exigir(x.ElementId == nil, `{x.Id}: no es de un elemento consagrado`)
	end
end)
