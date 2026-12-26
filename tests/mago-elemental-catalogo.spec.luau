--!nocheck
-- Mago Elemental (13/12): el catálogo de 80 habilidades contra el contrato
-- del diseñador (nombres, SkillIds, categorías 4/3/2/1, recargas, maná
-- propuesto, legendarias) y que cada una tenga una mecánica real declarada.
-- Que el manejador exista en el servidor lo revisa la regla estática 20.

local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local M = cargar("ReplicatedStorage/Configs/MagoElementalConfig")
local VisualConfig = cargar("ReplicatedStorage/Configs/VisualConfig")
local ProfesionesConfig = cargar("ReplicatedStorage/Configs/ProfesionesConfig")

-- Contrato del catálogo: SkillId → { nombre, maná propuesto }.
local CONTRATO = {
	FIRE_001 = { "Chispa Ígnea", 12 },
	FIRE_002 = { "Ascua Persistente", 20 },
	FIRE_003 = { "Abanico de Chispas", 25 },
	FIRE_004 = { "Marca Incandescente", 30 },
	FIRE_005 = { "Explosión Escarlata", 80 },
	FIRE_006 = { "Lanza de Magma", 95 },
	FIRE_007 = { "Corona de Cenizas", 110 },
	FIRE_008 = { "Tormenta de Fuego", 190 },
	FIRE_009 = { "Corazón de la Supernova", 230 },
	FIRE_010 = { "Meteorito Cataclísmico", 400 },
	AIR_001 = { "Ráfaga Cortante", 12 },
	AIR_002 = { "Paso del Céfiro", 20 },
	AIR_003 = { "Empuje de Viento", 25 },
	AIR_004 = { "Silbido Mudo", 30 },
	AIR_005 = { "Vendaval de Repulsión", 80 },
	AIR_006 = { "Corriente Ascendente", 90 },
	AIR_007 = { "Cárcel de Vacío", 105 },
	AIR_008 = { "Cuchillas del Huracán", 185 },
	AIR_009 = { "Ojo del Ciclón", 220 },
	AIR_010 = { "Tornado Incontrolable", 400 },
	EARTH_001 = { "Guijarro Teledirigido", 12 },
	EARTH_002 = { "Piel de Granito", 20 },
	EARTH_003 = { "Grilletes de Roca", 25 },
	EARTH_004 = { "Espina de Basalto", 30 },
	EARTH_005 = { "Muralla Tectónica", 80 },
	EARTH_006 = { "Caparazón de Obsidiana", 95 },
	EARTH_007 = { "Prisma Sísmico", 110 },
	EARTH_008 = { "Bastión Continental", 190 },
	EARTH_009 = { "Sepultura de Piedra", 230 },
	EARTH_010 = { "Terremoto Tectónico", 400 },
	WATER_001 = { "Chorro Presurizado", 12 },
	WATER_002 = { "Bruma Reparadora", 20 },
	WATER_003 = { "Corriente de Arrastre", 25 },
	WATER_004 = { "Escarcha Superficial", 30 },
	WATER_005 = { "Marea Curativa", 80 },
	WATER_006 = { "Oleada Repulsora", 95 },
	WATER_007 = { "Prisión de Agua", 110 },
	WATER_008 = { "Lluvia Restauradora", 190 },
	WATER_009 = { "Abismo de Corrientes", 230 },
	WATER_010 = { "Tsunami Abisal", 400 },
	LIGHTNING_001 = { "Chispa Estática", 12 },
	LIGHTNING_002 = { "Arco Bifásico", 20 },
	LIGHTNING_003 = { "Descarga Paralizante", 25 },
	LIGHTNING_004 = { "Salto de Voltaje", 30 },
	LIGHTNING_005 = { "Relámpago Trifurcado", 80 },
	LIGHTNING_006 = { "Jaula de Iones", 95 },
	LIGHTNING_007 = { "Campo de Conductividad", 110 },
	LIGHTNING_008 = { "Red de Rayos", 190 },
	LIGHTNING_009 = { "Tempestad de Sobrecarga", 230 },
	LIGHTNING_010 = { "Tormenta de Rayos Orbital", 400 },
	LIFE_001 = { "Brote de Sanación", 15 },
	LIFE_002 = { "Savia Regeneradora", 20 },
	LIFE_003 = { "Escudo de Semilla", 25 },
	LIFE_004 = { "Luz Depuradora", 30 },
	LIFE_005 = { "Jardín de Revitalización", 90 },
	LIFE_006 = { "Raíz Protectora", 100 },
	LIFE_007 = { "Purga de Esporas", 115 },
	LIFE_008 = { "Árbol de la Restauración", 200 },
	LIFE_009 = { "Latido Primordial", 240 },
	LIFE_010 = { "Resurgimiento de la Naturaleza", 420 },
	DEATH_001 = { "Drenaje Umbrío", 15 },
	DEATH_002 = { "Sello de Decadencia", 20 },
	DEATH_003 = { "Aguja Necrótica", 25 },
	DEATH_004 = { "Susurro de la Tumba", 30 },
	DEATH_005 = { "Cosecha de Esencias", 85 },
	DEATH_006 = { "Lazo Mortuorio", 100 },
	DEATH_007 = { "Sudario de Ruina", 115 },
	DEATH_008 = { "Noche Necrosante", 200 },
	DEATH_009 = { "Pacto de la Guadaña", 230 },
	DEATH_010 = { "Ejército de Sombras", 420 },
	POISON_001 = { "Dardo Tóxico", 12 },
	POISON_002 = { "Nube de Esporas", 20 },
	POISON_003 = { "Corrosión de Armadura", 25 },
	POISON_004 = { "Aguja Hemotóxica", 30 },
	POISON_005 = { "Charco Venenoso", 85 },
	POISON_006 = { "Toxina de Parálisis", 100 },
	POISON_007 = { "Debilitamiento Sistémico", 115 },
	POISON_008 = { "Reacción Química", 200 },
	POISON_009 = { "Epidemia Encadenada", 240 },
	POISON_010 = { "Plaga Pestilente Global", 420 },
}

-- Recargas de Cat I del catálogo (2,5 o 3 s, exactas por habilidad).
local CAT1_TRES = {
	FIRE_002 = true,
	FIRE_004 = true,
	AIR_002 = true,
	AIR_004 = true,
	EARTH_002 = true,
	EARTH_003 = true,
	WATER_002 = true,
	WATER_004 = true,
	LIGHTNING_002 = true,
	LIGHTNING_003 = true,
	LIFE_002 = true,
	LIFE_003 = true,
	DEATH_002 = true,
	DEATH_004 = true,
	POISON_002 = true,
	POISON_004 = true,
}

local CALIDAD_POR_NUMERO = {
	"Comun",
	"Comun",
	"Inusual",
	"Inusual",
	"Rara",
	"Rara",
	"Rara",
	"Epica",
	"Epica",
	"Legendaria",
}

local HANDLERS = {
	Motor = true,
	ME_Zona = "Zona",
	ME_Party = "Party",
	ME_Escudo = "Escudo",
	ME_Limpiar = "Limpiar",
	ME_Cadena = "Cadena",
	ME_Linea = "Linea",
	ME_Dash = "Dash",
	ME_Muro = "Muro",
	ME_Marca = "Marca",
	ME_Conductividad = "Conductividad",
	ME_Lazo = "Lazo",
	ME_Pacto = "Pacto",
	ME_Drenaje = "Drenaje",
	ME_Detonar = "Detonar",
	ME_Epidemia = "Epidemia",
	ME_Debilitar = "Debilitar",
	ME_Meteoro = "Meteoro",
	ME_Ola = "Ola",
	ME_Sombras = "Sombras",
}

prueba("mago elemental: 8 elementos, 80 SkillIds únicos, 10 por elemento, en orden fijo", function()
	exigir(#M.Orden == 8, `{#M.Orden} elementos`)
	local esperados = { "FIRE", "AIR", "EARTH", "WATER", "LIGHTNING", "LIFE", "DEATH", "POISON" }
	for i, e in esperados do
		exigir(M.Orden[i] == e, `elemento {i}: {M.Orden[i]}`)
		exigir(M.Elementos[e] ~= nil and M.Elementos[e].Id == e, `falta la info de {e}`)
		exigir(#M.De(e) == 10, `{e} tiene {#M.De(e)} habilidades`)
	end
	exigir(#M.Habilidades == 80, `{#M.Habilidades} habilidades`)
	local vistos = {}
	for i, h in M.Habilidades do
		exigir(not vistos[h.Id], `SkillId repetido {h.Id}`)
		vistos[h.Id] = true
		local e = M.Orden[(i - 1) // 10 + 1]
		local n = (i - 1) % 10 + 1
		local id = string.format("%s_%03d", e, n)
		exigir(h.Id == id, `posición {i}: {h.Id}, se esperaba {id} (el índice de UsarHabilidad no cambia)`)
		exigir(h.Ref == id and h.ElementId == e and h.Numero == i, `{id}: Ref/ElementId/Numero inconsistentes`)
		exigir(M.IndiceDe(id) == i, `{id}: IndiceDe`)
	end
	exigir(M.IndiceDe("FIRE_011") == nil and M.IndiceDe("ELEMENTAL_MAGE") == nil, "IndiceDe inventó un índice")
end)

prueba("mago elemental: nombres y maná del contrato del catálogo, sin habilidades de más", function()
	local cuenta = 0
	for _ in CONTRATO do
		cuenta += 1
	end
	exigir(cuenta == 80, "el contrato de la prueba no tiene 80")
	for _, h in M.Habilidades do
		local c = CONTRATO[h.Id]
		exigir(c ~= nil, `{h.Id} no está en el catálogo del diseñador`)
		exigir(h.Nombre == c[1], `{h.Id}: «{h.Nombre}», el catálogo dice «{c[1]}»`)
		exigir(h.CostoMana == c[2], `{h.Id}: maná {h.CostoMana}, el catálogo propone {c[2]}`)
		exigir(#h.Descripcion > 10, `{h.Id}: sin descripción`)
	end
end)

prueba("mago elemental: categorías 4/3/2/1 (32/24/16/8), recargas 2-3/120/600/1200 y calidades", function()
	local totales = { 0, 0, 0, 0 }
	for _, e in M.Orden do
		local porCat = { 0, 0, 0, 0 }
		for _, h in M.Habilidades do
			if h.ElementId == e then
				porCat[h.Categoria] += 1
				totales[h.Categoria] += 1
			end
		end
		exigir(
			porCat[1] == 4 and porCat[2] == 3 and porCat[3] == 2 and porCat[4] == 1,
			`{e}: reparto {table.concat(porCat, "/")}`
		)
	end
	exigir(totales[1] == 32 and totales[2] == 24 and totales[3] == 16 and totales[4] == 8, "totales por categoría")
	for _, h in M.Habilidades do
		local n = tonumber(string.sub(h.Id, -3))
		exigir(h.Calidad == CALIDAD_POR_NUMERO[n], `{h.Id}: calidad {h.Calidad}`)
		if h.Categoria == 1 then
			local esperada = if CAT1_TRES[h.Id] then 3 else 2.5
			exigir(h.Cooldown == esperada, `{h.Id}: recarga {h.Cooldown}, el catálogo dice {esperada}`)
			exigir(not h.RecargaExacta, `{h.Id}: Cat I no se marca exacta`)
		else
			exigir(h.Cooldown == M.RecargaCategoria[h.Categoria], `{h.Id}: recarga {h.Cooldown}`)
			exigir(h.RecargaExacta == true, `{h.Id}: Cat II-IV con recarga exacta`)
			exigir(
				h.Cooldown >= ClassConfig.CooldownLargo,
				`{h.Id}: tiene que sobrevivir muerte y reconexión (CooldownsLargos)`
			)
		end
	end
end)

prueba("mago elemental: las ocho legendarias, una por elemento", function()
	local esperadas = {
		FIRE = "Meteorito Cataclísmico",
		AIR = "Tornado Incontrolable",
		EARTH = "Terremoto Tectónico",
		WATER = "Tsunami Abisal",
		LIGHTNING = "Tormenta de Rayos Orbital",
		LIFE = "Resurgimiento de la Naturaleza",
		DEATH = "Ejército de Sombras",
		POISON = "Plaga Pestilente Global",
	}
	for e, nombre in esperadas do
		local id = M.Legendaria(e)
		exigir(id == e .. "_010", `{e}: legendaria {id}`)
		local h = M.Habilidades[M.IndiceDe(id)]
		exigir(h.Nombre == nombre and h.Calidad == "Legendaria" and h.Cooldown == 1200, `{id} no es la legendaria`)
		local f = M.Fichas[id]
		exigir(f.Handler ~= "Motor", `{id}: la legendaria tiene que tener ejecución propia (no un placeholder)`)
	end
end)

prueba("mago elemental: cada habilidad tiene una mecánica real con sus parámetros", function()
	for _, h in M.Habilidades do
		local f = M.Fichas[h.Id]
		exigir(f ~= nil, `{h.Id} sin ficha`)
		exigir(#f.Tipo > 0 and #f.Mecanica > 0, `{h.Id}: ficha sin tipo o mecánica`)
		local param = HANDLERS[f.Handler]
		exigir(param ~= nil, `{h.Id}: manejador desconocido {f.Handler}`)
		if f.Handler == "Motor" then
			exigir(h.Especial == nil, `{h.Id}: del motor pero con Especial`)
			exigir(#h.Efectos > 0, `{h.Id}: del motor sin efectos (no haría nada)`)
		else
			exigir(h.Especial == f.Handler, `{h.Id}: Especial {h.Especial} ≠ {f.Handler}`)
			exigir(f[param] ~= nil, `{h.Id}: a {f.Handler} le faltan sus parámetros ({param})`)
		end
		exigir(h.MismaInstancia == true, `{h.Id}: sus áreas no pueden cruzar instancias`)
		exigir(h.Deshabilitada == nil, `{h.Id}: deshabilitada`)
	end
end)

-- Todos los efectos que hace una habilidad, de donde vengan.
local function efectosDe(h)
	local f = M.Fichas[h.Id]
	local lista = {}
	local function sumar(t)
		if t then
			for _, e in t do
				table.insert(lista, e)
			end
		end
	end
	sumar(h.Efectos)
	sumar(h.EfectosPropios)
	if f.Zona then
		sumar(f.Zona.EfectosEnemigos)
		sumar(f.Zona.EfectosAliados)
	end
	if f.Party then
		sumar(f.Party.Efectos)
	end
	if f.Cadena then
		sumar(f.Cadena.Efectos)
	end
	if f.Linea then
		sumar(f.Linea.Efectos)
	end
	if f.Meteoro then
		sumar(f.Meteoro.Efectos)
		sumar(f.Meteoro.Residuo.EfectosEnemigos)
	end
	if f.Ola then
		sumar(f.Ola.Efectos)
	end
	if f.Drenaje then
		sumar({ f.Drenaje.Efecto })
	end
	if f.Sombras then
		sumar({ f.Sombras.Efecto })
	end
	return lista
end

prueba("mago elemental: el daño lleva el elemento de su escuela (resistencias en un solo lugar)", function()
	for _, h in M.Habilidades do
		local esperado = M.Elementos[h.ElementId].ElementoDanio
		for _, e in efectosDe(h) do
			if e.Tipo == "Danio" or e.Tipo == "DanioTiempo" then
				-- La Toxina, la Quemadura y la necrosis son de su elemento.
				exigir(e.Elemento == esperado, `{h.Id}: daño con elemento {e.Elemento}, se esperaba {esperado}`)
				exigir(e.Escala == "Poder", `{h.Id}: el daño escala con Poder (M.Atk)`)
			end
		end
	end
end)

prueba("mago elemental: Vida no revive ni transfiere maná; nada da recurso", function()
	for _, h in M.Habilidades do
		for _, e in efectosDe(h) do
			exigir(e.Tipo ~= "Recurso", `{h.Id}: transfiere recurso`)
			exigir(e.Tipo ~= "Revivir" and e.Tipo ~= "Resucitar", `{h.Id}: revive`)
		end
	end
	for _, id in M.De("LIFE") do
		local h = M.Habilidades[M.IndiceDe(id)]
		for _, e in efectosDe(h) do
			exigir(e.Tipo ~= "Danio" and e.Tipo ~= "DanioTiempo", `{id}: Vida no daña`)
		end
	end
end)

prueba("mago elemental: venenos y quemaduras con tope de dosis; el veneno usa su toxina", function()
	for _, h in M.Habilidades do
		for _, e in efectosDe(h) do
			if e.Tipo == "DanioTiempo" and e.Veneno then
				exigir(e.MaxStacks ~= nil and e.MaxStacks <= 6, `{h.Id}: veneno sin tope`)
				if h.ElementId == "POISON" then
					exigir(e.Veneno == M.Balance.Toxina, `{h.Id}: veneno ajeno a la toxina`)
				end
			end
		end
	end
	local f = M.Fichas.POISON_008.Detonar
	exigir(f.Maximo > 0 and f.Maximo <= 2000, "la detonación tiene tope")
	exigir(M.Fichas.POISON_009.Epidemia.DosisMax <= 3, "contagio con tope de dosis")
end)

prueba("mago elemental: presupuestos (cadenas, zonas, sombras, plaga no global)", function()
	for _, h in M.Habilidades do
		local f = M.Fichas[h.Id]
		if f.Cadena then
			exigir(f.Cadena.Total <= M.Balance.MaxCadena, `{h.Id}: cadena de {f.Cadena.Total}`)
		end
		local z = f.Zona or (f.Meteoro and f.Meteoro.Residuo)
		if z then
			exigir(z.Duracion <= 15 and z.Intervalo >= 0.5, `{h.Id}: zona sin límites razonables`)
			exigir(z.MaxImpactos >= 1 and z.MaxImpactos <= 20, `{h.Id}: impactos por enemigo sin tope`)
			exigir(z.Radio <= 25, `{h.Id}: radio {z.Radio}: no es una zona del encuentro`)
		end
		if f.Sombras then
			exigir(
				f.Sombras.Cantidad <= M.Balance.MaxSombrasPorMago and f.Sombras.Duracion <= 20,
				`{h.Id}: sombras sin límite`
			)
		end
	end
	exigir(M.Fichas.POISON_010.Zona.Radio <= 25, "la plaga es una zona del encuentro, no del servidor")
	exigir(M.Fichas.LIGHTNING_010.Zona.MaxObjetivos ~= nil, "la tormenta orbital no hace descargas ilimitadas")
end)

prueba("mago elemental: clase propia, distinta del Mago, en el selector y fuera de profesiones", function()
	local def = ClassConfig.Clases.MagoElemental
	exigir(def ~= nil and def.Elemental == true, "falta la clase")
	exigir(
		ClassConfig.Clases.Archimago ~= nil and ClassConfig.Clases.Archimago.Elemental == nil,
		"el Archimago (antes Mago) cambió"
	)
	exigir(def.Habilidades == M.Habilidades and #def.Habilidades == 80, "el catálogo de la clase no es el de 80")
	exigir(def.Recurso == "Maná" and def.Barras == 4, "recurso y barras")
	exigir(table.find(ClassConfig.Orden, "MagoElemental") ~= nil, "no está en el selector")
	exigir(ClassConfig.Clases[M.AliasDiseno] == nil, "el alias de diseño no puede ser otra clase jugable")
	for clave in ProfesionesConfig do
		exigir(clave ~= "MagoElemental", "el Mago Elemental no es una profesión")
	end
	for _, h in ClassConfig.Clases.Archimago.Habilidades do
		exigir(h.ElementId == nil, "el Archimago no tiene habilidades por elemento")
	end
end)

prueba("mago elemental: las 80 tienen su visual (placeholder procedural)", function()
	for _, h in M.Habilidades do
		exigir(VisualConfig[h.Id] ~= nil, `{h.Id} sin visual`)
	end
end)
