--!nocheck
-- Guerrero (25/12): el catálogo de 30 contra la orden, las cuatro históricas
-- con sus números de siempre, los talentos y la migración de ids
-- (docs/guerrero.md).

local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local G = cargar("ReplicatedStorage/Configs/GuerreroConfig")
local B = cargar("ReplicatedStorage/Configs/GuerreroBalanceConfig")
local TalentosConfig = cargar("ReplicatedStorage/Configs/TalentosConfig")
local AsesinoConfig = cargar("ReplicatedStorage/Configs/AsesinoConfig")
local M = cargar("ServerScriptService/Systems/MigracionesDatos")
local GameConfig = cargar("ReplicatedStorage/Configs/GameConfig")

local NOMBRES = {
	"Tajo",
	"Golpe Brutal",
	"Torbellino",
	"Grito de Guerra",
	"Estocada Encadenada",
	"Corte Desgarrante",
	"Paso Ofensivo",
	"Corte Ascendente",
	"Herida Profunda",
	"Frenesí de Acero",
	"Barrido de Media Luna",
	"Rompearmaduras",
	"Embestida del Duelista",
	"Remate Sangriento",
	"Cruce de Filos",
	"Golpe Interruptor",
	"Danza de los Filos",
	"Furia Desatada",
	"Tormenta de Sangre",
	"Ejecución Perforante",
	"Postura del Duelista Perfecto",
	"Remolino Devastador",
	"Quebrantahuesos",
	"Juramento de Acero",
	"Avatar del Berserker",
	"El Corte del Fin",
	"Tormenta de los Mil Filos",
	"Dominio Absoluto del Duelo",
	"Apocalipsis de Hemorragias",
	"El Legado del Primer Guerrero",
}

local function finito(x)
	return type(x) == "number" and x == x and x > -math.huge and x < math.huge
end

local function porId()
	local t = {}
	for _, x in G.Habilidades do
		t[x.Id] = x
	end
	return t
end

prueba("guerrero: 30 habilidades únicas, en orden, 8/8/8/6", function()
	local h = G.Habilidades
	exigir(#h == 30, `son {#h}`)
	local porCat = { 0, 0, 0, 0 }
	local vistos = {}
	for i, x in h do
		local id = string.format("GUERRERO_%03d", i)
		exigir(x.Id == id, `{i}: {x.Id}`)
		exigir(x.Nombre == NOMBRES[i], `{id}: {x.Nombre}`)
		exigir(not vistos[x.Id], `{x.Id} repetido`)
		vistos[x.Id] = true
		porCat[x.Categoria] += 1
	end
	exigir(porCat[1] == 8 and porCat[2] == 8 and porCat[3] == 8 and porCat[4] == 6, "no es 8/8/8/6")
	local leg = 0
	for _, x in h do
		if x.Calidad == "Legendaria" then
			leg += 1
			exigir(x.Categoria == 4, `{x.Id}: legendaria fuera de la IV`)
		end
	end
	exigir(leg == 6, `legendarias: {leg}`)
end)

prueba("guerrero: las cuatro históricas conservan números y recargas", function()
	local p = porId()
	local function danio(x)
		return x.Efectos[1]
	end
	local t = p.GUERRERO_001
	exigir(t.Cooldown == 1.5 and t.CostoMana == 0 and t.AtaqueBasico == true, "Tajo")
	exigir(danio(t).Base == 12 and danio(t).Factor == 1.0 and t.Especial == nil, "Tajo: daño o motor")
	local gb = p.GUERRERO_002
	exigir(gb.Cooldown == 6 and gb.CostoMana == 15 and danio(gb).Base == 25 and danio(gb).Factor == 1.6, "Golpe Brutal")
	local tb = p.GUERRERO_003
	exigir(tb.Cooldown == 10 and tb.CostoMana == 20 and danio(tb).Base == 15 and danio(tb).Factor == 0.9, "Torbellino")
	exigir(tb.Objetivo == "AreaEnemigos" and tb.Centro == "Propio" and tb.Radio == 10, "Torbellino: área")
	local gr = p.GUERRERO_004
	exigir(gr.Cooldown == 25 and gr.CostoMana == 20 and gr.Especial == "GU_Grito", "Grito")
	exigir(B.Grito.Porcentaje == 25 and B.Grito.Duracion == 8 and B.Grito.Radio == 20, "Grito: +25 % 8 s")
end)

prueba("guerrero: recargas 120 / 600 / 1200 exactas en II–IV y campos finitos", function()
	for _, x in G.Habilidades do
		if x.Categoria > 1 then
			local esperado = ({ 120, 600, 1200 })[x.Categoria - 1]
			exigir(x.Cooldown == esperado and x.RecargaExacta == true, `{x.Id}: {x.Cooldown}`)
			exigir(x.Cooldown >= ClassConfig.CooldownLargo, `{x.Id}: no sobreviviría a morir`)
		else
			exigir(finito(x.Cooldown) and x.Cooldown > 0, `{x.Id}: recarga`)
		end
		exigir(finito(x.CostoMana) and x.CostoMana >= 0, `{x.Id}: costo`)
		exigir(finito(x.Rango) and x.Rango >= 0, `{x.Id}: rango`)
		exigir(x.TiempoCasteo == 0, `{x.Id}: el Guerrero no castea`)
		exigir(x.Radio == nil or (finito(x.Radio) and x.Radio > 0), `{x.Id}: radio`)
		exigir(x.MismaInstancia == true, `{x.Id}: instancia`)
		if x.Especial then
			exigir(string.sub(x.Especial, 1, 3) == "GU_", `{x.Id}: manejador {x.Especial}`)
		end
		if x.ResuelveEspecial then
			exigir(x.Especial ~= nil, `{x.Id}: resuelve sin manejador`)
		end
	end
	for id, costo in B.CostoFuria do
		exigir(finito(costo) and costo > 0 and costo <= B.Furia.Maximo, `{id}: Furia`)
	end
end)

prueba("guerrero: lo que la orden prohíbe no está", function()
	for _, x in G.Habilidades do
		for _, e in x.Efectos do
			exigir(e.Tipo ~= "Provocar" and e.Tipo ~= "Revivir" and e.Tipo ~= "Curar", `{x.Id}: {e.Tipo}`)
			exigir(e.Tipo ~= "Sigilo" and e.Tipo ~= "Mana", `{x.Id}: {e.Tipo}`)
		end
	end
	-- Dagas Gemelas: la única forma de doble arma; el resto es a una mano.
	local p = porId()
	local rq = p.GUERRERO_015.RequiereArma
	exigir(rq and #rq == 1 and rq[1] == "DagaDoble", "Cruce de Filos pide las Dagas Gemelas")
	exigir(B.DobleArma.FactorAtaque > 0 and B.DobleArma.FactorAtaque < 1, "doble arma acelera")
	exigir(B.Hemorragia.MaxDosis == 5 and B.Hemorragia.Nombre == "HemorragiaGuerrero", "hemorragia")
	exigir(B.Combo.Maximo == 5, "combos")
	exigir(B.CorteFin.FuriaMinima == 50 and B.CorteFin.TopeJefe <= 0.1, "Corte del Fin")
	exigir(B.Apocalipsis.TopeJefe <= 0.1, "Apocalipsis contra jefes")
	exigir(B.Perforante.PenetracionJefe < B.Perforante.Penetracion, "jefes penetran menos")
end)

prueba("guerrero: la clase, sus estadísticas y la amenaza no cambiaron", function()
	local def = ClassConfig.Clases.Guerrero
	exigir(def and def.Habilidades == G.Habilidades, "clase")
	local b = def.Base
	exigir(
		b.Vida == 130 and b.Mana == 50 and b.RegenMana == 2 and b.Ataque == 16 and b.Defensa == 12 and b.Critico == 0.1,
		"base"
	)
	exigir(def.PorNivel.Vida == 14 and def.PorNivel.Ataque == 2.5, "crecimiento")
	exigir(def.MultiplicadorAmenaza == 1, "el Guerrero no tanquea")
	exigir(AsesinoConfig.Habilidades ~= G.Habilidades, "combos del Asesino aparte")
end)

prueba("guerrero: talentos con los mismos ids y ids viejos traducidos", function()
	local p = porId()
	for _, t in TalentosConfig.Arbol.Guerrero do
		exigir(t.Habilidad == "*" or p[t.Habilidad], `{t.Id} apunta a {t.Habilidad}`)
	end
	for viejo, nuevo in G.Legado do
		exigir(p[nuevo], `{viejo} → {nuevo} no existe`)
		exigir(ClassConfig.HabilidadCanonica("Guerrero", viejo) == nuevo, `{viejo} no se traduce`)
	end
	exigir(ClassConfig.HabilidadCanonica("Guerrero", "Inventado") == "Inventado", "id desconocido")
	exigir(ClassConfig.HabilidadCanonica("Tanque", "Tajo") == "Tajo", "solo el Guerrero")
end)

prueba("guerrero: migración v7 → v8 de barras y recargas, idempotente", function()
	local d = {
		Version = 7,
		Clase = "Guerrero",
		Nivel = 10,
		BarrasPorClase = { Guerrero = { "Tajo", "GritoGuerra", "PocionVida" }, Tanque = { "GolpeDefensivo" } },
		BarrasVisualesPorClase = {
			Guerrero = {
				Version = 1,
				Visibles = 1,
				Barras = { ["1"] = { ["1"] = "Torbellino", ["2"] = "GolpeBrutal" } },
			},
		},
		CooldownsLargos = { GritoGuerra = 100 },
	}
	M.Migrar(d, GameConfig.Datos.VersionEsquema)
	local b = d.BarrasPorClase.Guerrero
	exigir(b[1] == "GUERRERO_001" and b[2] == "GUERRERO_004" and b[3] == "PocionVida", "barras")
	exigir(d.BarrasPorClase.Tanque[1] == "GolpeDefensivo", "tocó otra clase")
	local f = d.BarrasVisualesPorClase.Guerrero.Barras["1"]
	exigir(f["1"] == "GUERRERO_003" and f["2"] == "GUERRERO_002", "barras visuales")
	exigir(d.Clase == "Guerrero" and d.Nivel == 10, "tocó la clase o el nivel")
	local una = d
	local antes = {}
	for i, v in b do
		antes[i] = v
	end
	d.Version = 7
	M.Migrar(d, GameConfig.Datos.VersionEsquema)
	for i, v in una.BarrasPorClase.Guerrero do
		exigir(antes[i] == v, "dos pasadas no dan lo mismo")
	end
end)
