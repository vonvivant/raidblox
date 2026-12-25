-- Gemas de Minería, Joyería y equipo de 18 ranuras (pedido del 25/12).
local G = cargar("ReplicatedStorage/Configs/GemasConfig")
local PROF = cargar("ReplicatedStorage/Configs/ProfesionesConfig")
local ITEMS = cargar("ReplicatedStorage/Configs/ItemCatalog")
local R = cargar("ReplicatedStorage/Configs/RanurasEquipo")

prueba("gemas: son 100, en 10 grupos de 10, con ids y nombres únicos", function()
	exigir(G.Total == 100 and #G.Lista == 100, `hay {#G.Lista}`)
	local ids, nombres, porGrupo = {}, {}, {}
	for i, g in G.Lista do
		exigir(not ids[g.Id], "id repetido: " .. g.Id)
		exigir(not nombres[g.Nombre], "nombre repetido: " .. g.Nombre)
		exigir(string.match(g.Id, "^[%a]+$") ~= nil, "id con caracteres raros: " .. g.Id)
		ids[g.Id], nombres[g.Nombre] = true, true
		exigir(g.Puesto == i and g.Nivel == 101 - i, `{g.Id}: puesto {g.Puesto} nivel {g.Nivel}`)
		exigir(g.Grupo == math.ceil(i / 10), `{g.Id}: grupo {g.Grupo}`)
		porGrupo[g.Grupo] = (porGrupo[g.Grupo] or 0) + 1
	end
	for grupo = 1, 10 do
		exigir(porGrupo[grupo] == 10, `grupo {grupo} tiene {porGrupo[grupo]}`)
	end
	exigir(G.Lista[1].Id == "Diamante" and G.Lista[1].Nivel == 100, "el diamante es la más alta")
	exigir(G.Lista[100].Id == "PiedraPomez" and G.Lista[100].Nivel == 1, "la pómez es la más baja")
	-- Los ids que da la documentación para poner vetas a mano.
	for _, veta in { "VetaDiamante", "VetaRubi", "VetaPiedraPomez" } do
		exigir(PROF.Nodos[veta] ~= nil, veta .. " no existe")
	end
end)

prueba("gemas: nivel de Minería = nivel de piedra / 2 (con 50 se extrae todo)", function()
	exigir(G.NivelProfesion(100) == 50 and G.NivelProfesion(80) == 40, "diamante 50, nivel 80 → 40")
	exigir(G.NivelProfesion(1) == 1 and G.NivelProfesion(2) == 1 and G.NivelProfesion(3) == 2, "los primeros")
	exigir(G.NivelPiedraMaximo(50) == 100 and G.NivelPiedraMaximo(40) == 80, "lo que alcanza cada nivel")
	for _, g in G.Lista do
		local n = G.NivelProfesion(g.Nivel)
		exigir(n <= PROF.NivelMaximo, g.Id .. " pide más que el nivel máximo")
		exigir(G.NivelPiedraMaximo(n) >= g.Nivel, g.Id .. ": su nivel requerido no la alcanza")
		exigir(G.NivelPiedraMaximo(n - 1) < g.Nivel, g.Id .. ": un nivel menos ya la alcanzaba")
	end
end)

prueba("gemas: la chance de extracción cae en curva de 100% a 2%", function()
	exigir(G.ProbabilidadExito(1) == 1, "la pómez sale siempre")
	exigir(math.abs(G.ProbabilidadExito(100) - 0.02) < 1e-9, `el diamante sale {G.ProbabilidadExito(100)}`)
	local anterior = 2
	for nivel = 1, 100 do
		local p = G.ProbabilidadExito(nivel)
		exigir(p >= 0.02 and p <= 1, `nivel {nivel}: {p}`)
		exigir(p <= anterior, `nivel {nivel} sube la chance`)
		anterior = p
	end
	-- Curva, no recta: la mitad baja casi segura, la caída fuerte arriba.
	exigir(G.ProbabilidadExito(50) > 0.8, `nivel 50: {G.ProbabilidadExito(50)}`)
	exigir(G.ProbabilidadExito(90) < 0.3, `nivel 90: {G.ProbabilidadExito(90)}`)
end)

prueba("gemas: cada una tiene bruto, tallada, veta y sus 4 piezas", function()
	for _, g in G.Lista do
		local bruto, veta = ITEMS[G.IdBruto(g.Id)], PROF.Nodos[G.IdVeta(g.Id)]
		exigir(bruto ~= nil and bruto.Tipo == "Material" and bruto.Apilable, g.Id .. " sin bruto")
		exigir(ITEMS[g.Id] ~= nil and ITEMS[g.Id].Tipo == "Material", g.Id .. " sin tallada")
		exigir(veta ~= nil, g.Id .. " sin veta")
		exigir(veta.Profesion == "Mineria" and veta.Herramienta == "Pico", g.Id .. ": la veta se pica")
		exigir(veta.ItemId == G.IdBruto(g.Id), g.Id .. ": la veta no da su bruto")
		exigir(veta.NivelRequerido == G.NivelProfesion(g.Nivel), g.Id .. ": nivel de la veta")
		exigir(veta.ProbabilidadExito == G.ProbabilidadExito(g.Nivel), g.Id .. ": chance de la veta")
		exigir(veta.CantidadMin == 1 and veta.CantidadMax == 1, g.Id .. ": sale una piedra")
		exigir(veta.Respawn > 0 and veta.Xp > 0, g.Id .. ": respawn y xp")
		local tallar = PROF.Recetas["Tallar" .. g.Id]
		exigir(tallar and tallar.Profesion == "Joyeria" and tallar.Estacion == "MesaJoyero", g.Id .. ": tallado")
		exigir(tallar.Materiales[G.IdBruto(g.Id)] == 1 and tallar.Resultado.ItemId == g.Id, g.Id .. ": tallado")
		for _, tipo in G.OrdenPiezas do
			local id = G.IdPieza(tipo, g.Id)
			local item, receta = ITEMS[id], PROF.Recetas[id]
			exigir(item and item.Tipo == "Equipo" and not item.Apilable, id .. " no es equipo")
			exigir(R.Categoria(item.SlotEquipo) == "Joyeria", id .. " no va en joyería")
			exigir((item.DefensaMagica or 0) >= 1 and item.DefensaFisica == nil, id .. ": solo defensa mágica")
			exigir(receta and receta.Profesion == "Joyeria" and receta.Resultado.ItemId == id, id .. ": receta")
			exigir(receta.NivelRequerido == G.NivelProfesion(g.Nivel), id .. ": nivel de la receta")
			for material in receta.Materiales do
				exigir(ITEMS[material] ~= nil, id .. " pide un material que no existe: " .. material)
			end
		end
	end
end)

prueba("gemas: las 5 de la Forja siguen siendo las mismas talladas", function()
	for id in G.TalladasExistentes do
		exigir(G.PorId[id] ~= nil, id .. " no está en la lista")
		exigir(ITEMS[id].Descripcion == nil, id .. " fue reemplazada")
	end
	exigir(ITEMS.Rubi.Nombre == "Rubí" and ITEMS.Rubi.PrecioVenta == 40, "el Rubí de antes cambió")
end)

prueba("ranuras: 6 de armadura, 9 de joyería, 2 armas y herramienta", function()
	local cuenta = {}
	for _, s in R.Orden do
		local c = R.Categoria(s)
		exigir(c ~= nil, s .. " sin categoría")
		cuenta[c] = (cuenta[c] or 0) + 1
	end
	exigir(cuenta.Armadura == 6 and cuenta.Joyeria == 9, `armadura {cuenta.Armadura}, joyería {cuenta.Joyeria}`)
	exigir(cuenta.Arma == 2 and cuenta.Herramienta == 1 and #R.Orden == 18, "armas y herramienta")
	exigir(#R.DelGrupo("Anillo1") == 4 and #R.DelGrupo("Aro2") == 2, "anillos y aros")
	exigir(#R.DelGrupo("Brazalete1") == 2 and #R.DelGrupo("Collar") == 1, "brazaletes y collar")
	exigir(not R.Valida("Accesorio1"), "Accesorio1 ya no existe")
	for id, def in ITEMS do
		if def.SlotEquipo then
			exigir(R.Valida(def.SlotEquipo), `{id} va a una ranura que no existe: {def.SlotEquipo}`)
		end
	end
end)

prueba("ranuras: un anillo cae en el primer anillo libre o en el elegido", function()
	local ocupadas = { Anillo1 = true, Anillo2 = true }
	local function ocupada(s)
		return ocupadas[s] == true
	end
	exigir(R.Destino("Anillo1", nil, ocupada) == "Anillo3", "primer libre")
	ocupadas.Anillo3, ocupadas.Anillo4 = true, true
	exigir(R.Destino("Anillo1", nil, ocupada) == "Anillo1", "todos llenos: reemplaza el primero")
	exigir(R.Destino("Anillo1", "Anillo4", ocupada) == "Anillo4", "el elegido")
	exigir(R.Destino("Anillo1", "Aro1", ocupada) == nil, "un anillo no va en un aro")
	exigir(R.Destino("Casco", nil, ocupada) == "Casco", "las únicas van a su ranura")
end)

prueba("joyería: la defensa mágica sube con el nivel y el collar es la pieza fuerte", function()
	local diamante, pomez = G.PorId.Diamante, G.PorId.PiedraPomez
	exigir(G.DefensaMagica(diamante, "Anillo") > G.DefensaMagica(pomez, "Anillo"), "diamante > pómez")
	exigir(G.DefensaMagica(diamante, "Collar") > G.DefensaMagica(diamante, "Anillo"), "collar > anillo")
	local total = 4 * G.DefensaMagica(diamante, "Anillo")
		+ 2 * G.DefensaMagica(diamante, "Aro")
		+ 2 * G.DefensaMagica(diamante, "Brazalete")
		+ G.DefensaMagica(diamante, "Collar")
	exigir(total >= 90 and total <= 110, `juego completo de diamante: {total}`)
end)
