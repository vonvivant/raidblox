--!nocheck
-- Hito K.5: regresiones del motor compartido con el Bardo activo, contra
-- TODAS las clases de ClassConfig. Pruebas PURAS (configs y reglas); la
-- regresión en partida real necesita Studio (docs/bardo-bufon.md §8).

local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local SummonerConfig = cargar("ReplicatedStorage/Configs/SummonerConfig")
local G = cargar("ReplicatedStorage/Configs/ControlesGamepad")
local B = cargar("ReplicatedStorage/Configs/BardoBufonConfig")
local E = cargar("ReplicatedStorage/Modules/EstadosBardo")
local R = cargar("ReplicatedStorage/Modules/ReglasBardo")
local EC = cargar("ReplicatedStorage/Modules/EfectosCombate")

local CLASES = {
	"Tanque",
	"Guerrero",
	"Archimago",
	"Healer",
	"Druida",
	"Profeta",
	"Chatarrero",
	"Arquero",
	"Asesino",
	"Summoner",
	"BardoBufon",
}

-- Todos los buffs del Bardo a la vez, de dos Bardos: el peor caso.
local function todo()
	local e = E.Nuevo()
	for id, f in B.Fichas do
		if f.Ejes then
			E.AplicarBuff(e, id, "1", 0, B.Balance.DuracionBuff)
			E.AplicarBuff(e, id, "2", 0, B.Balance.DuracionBuff)
		end
	end
	return e
end

prueba("regresión K: las 11 clases existen y ninguna necesita afinidad para recibir buffs", function()
	for _, c in CLASES do
		exigir(ClassConfig.Clases[c] ~= nil, `{c} falta`)
	end
	exigir(
		B.AfinidadClase == nil and B.AfinidadArma == nil and B.AfinidadDe == nil,
		"no deben existir afinidades de recepción por clase o arma"
	)
end)

prueba("regresión K: sin estado del Bardo, ninguna habilidad de ninguna clase cambia", function()
	for clase, def in ClassConfig.Clases do
		for _, h in def.Habilidades do
			exigir(
				R.Costo(nil, 1, h) == 1 and R.Recarga(nil, 1, h) == 1 and R.Cadencia(nil, 1, h) == 1,
				`{clase}.{h.Id}`
			)
			exigir(R.Restriccion(nil, 1, h) == nil, `{clase}.{h.Id}: sin restricción`)
			exigir(EC.CostoEfectivo(h.CostoMana, 1) == h.CostoMana, `{clase}.{h.Id}: costo`)
		end
	end
end)

prueba("regresión K: con TODOS los buffs del Bardo, ninguna recarga exacta de ninguna clase baja", function()
	local e = todo()
	local n = 0
	for clase, def in ClassConfig.Clases do
		for _, h in def.Habilidades do
			if h.RecargaExacta then
				n += 1
				exigir(R.Recarga(e, 1, h, "Magico") == 1, `{clase}.{h.Id}`)
			end
			-- El descuento nunca pasa de la mitad, ni el costo queda negativo.
			local f = R.Costo(e, 1, h, "Magico")
			exigir(f >= 0.5 and f <= 1, `{clase}.{h.Id}: factor de costo {f}`)
			exigir(R.Cadencia(e, 1, h, "Fisico") <= 2, `{clase}.{h.Id}: cadencia`)
		end
	end
	exigir(n > 0, "hay recargas exactas (Arquero, Summoner, Bardo…)")
end)

prueba("regresión K: Summoner — MayorPorEfecto solo para Pulso de Vigor y Aura de Égida", function()
	exigir(ClassConfig.PoliticaAurasRepetidas == "MayorPorEfecto", "política")
	local n = 0
	for id in SummonerConfig.AurasNoAcumulables do
		n += 1
		exigir(id == "PulsoVigor" or id == "AuraEgida", id)
	end
	exigir(n == 2, "exactamente dos")
end)

prueba("regresión K: Arquero — Cat II–IV con recarga exacta y balísticas intactas", function()
	local balisticas = 0
	for _, h in ClassConfig.Clases.Arquero.Habilidades do
		if (h.Categoria or 1) >= 2 then
			exigir(h.RecargaExacta == true, h.Id)
		end
		if h.Balistica then
			balisticas += 1
		end
	end
	exigir(balisticas > 0, "sigue habiendo disparos balísticos")
end)

prueba("regresión K: Asesino y Summoner conservan sus acciones de mando; el Bardo no las pisa", function()
	exigir(G.AccionesClase.Asesino[1].Accion == "Sigilo", "Sigilo")
	exigir(
		G.AccionesClase.Summoner[1].Interfaz == "Selector" and G.AccionesClase.Summoner[2].Interfaz == "Ordenes",
		"Summoner"
	)
	exigir(
		G.AccionesClase.BardoBufon[1] == nil and G.AccionesClase.BardoBufon[2].Accion == "CancelarCanal",
		"Bardo (hito L)"
	)
end)

prueba("regresión K: Bardo — 7/7/8/8, orientacion del efecto y 14 buffs de 120 s", function()
	local pil = {}
	local af = { Canto = { MAGICAL = 0, PHYSICAL = 0 }, Baile = { MAGICAL = 0, PHYSICAL = 0 } }
	for _, h in B.Habilidades do
		local f = B.Fichas[h.Id]
		pil[f.Pilar] = (pil[f.Pilar] or 0) + 1
		if f.Orientacion then
			af[f.Pilar][f.Orientacion] += 1
		end
		exigir(h.Deshabilitada == nil, `{h.Id} sigue habilitada`)
	end
	exigir(pil.Canto == 7 and pil.Baile == 7 and pil.Bufon == 8 and pil.Danio == 8, "pilares")
	exigir(
		af.Canto.MAGICAL == 4 and af.Canto.PHYSICAL == 3 and af.Baile.MAGICAL == 3 and af.Baile.PHYSICAL == 4,
		"orientacion de los efectos"
	)
	exigir(B.Balance.DuracionBuff == 120, "120 s")
end)

prueba("regresión K: varias fuentes, distintas suman, idénticas no, escudos por escuela", function()
	local e = todo()
	exigir(R.Defensa(e, 1, "Magico") == 50 and R.Defensa(e, 1, "Fisico") == 55, "defensas (dos Bardos: igual)")
	exigir(R.Stat(e, 1, "Ataque") == 45 and R.Stat(e, 1, "Poder") == 45, "ataques")
	exigir(R.Infligido(e, 1, "Fisico") == 1.5, "daño físico una vez")
end)

prueba("regresión K: control sobre jefes — la clasificación sigue las inmunidades del motor", function()
	exigir(EC.InmunePorRango("Jefe", "Desarmar") and EC.InmunePorRango("RaidBoss", "Desarmar"), "jefes no se desarman")
	exigir(not EC.InmunePorRango("Jefe", "Ralentizar"), "pero sí se ralentizan")
	exigir(R.ClasificarDebuff("ZancadillaGrotesca", "Inmune") == "Resistido", "inmune resiste")
	exigir(
		B.Balance.Banquete.RaidBoss.Desarme == false and B.Balance.Banquete.Jefe.Desarme == false,
		"matriz coherente"
	)
end)
