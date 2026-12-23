--!nocheck
-- Lugar de regreso de una resurrección (ReglasPosicion). El servidor sondea
-- el mundo; acá se prueban las decisiones con los hechos ya medidos. La
-- geometría real (raycasts, volúmenes) va al guion de Studio.

local RP = cargar("ReplicatedStorage/Modules/ReglasPosicion")
local CFG = cargar("ReplicatedStorage/Configs/ReaparicionConfig")

local function sondeo(t)
	local s = {
		Altura = 10,
		LimiteInferior = -480,
		MismaInstancia = true,
		Suelo = { Material = "Grass", Etiquetado = false, Anclado = true, Velocidad = 0 },
		TechoBajo = false,
		SinEspacio = false,
		ZonaProhibida = false,
		Peligros = {},
		Visible = true,
		Desnivel = 0,
	}
	for k, v in t or {} do
		if k == "Suelo" and v ~= false then
			for k2, v2 in v do
				s.Suelo[k2] = v2
			end
		elseif k == "Suelo" then
			s.Suelo = nil
		else
			s[k] = v
		end
	end
	return s
end

prueba("posición: suelo firme y libre es seguro", function()
	exigir(RP.Motivo(sondeo(), CFG) == nil, "rechazó un lugar seguro")
end)

prueba("posición: los 12 casos de la orden", function()
	local casos = {
		{ "muerte sobre lava", { Suelo = { Material = "CrackedLava" } }, "SueloMortal" },
		{ "muerte en agua", { Suelo = { Material = "Water" } }, "SueloMortal" },
		{ "muerte en el vacío", { Altura = -600 }, "Vacio" },
		{ "sin superficie válida", { Suelo = false }, "SinSuelo" },
		{ "suelo móvil", { Suelo = { Anclado = false } }, "SueloInestable" },
		{ "suelo que se desplaza", { Suelo = { Velocidad = 12 } }, "SueloInestable" },
		{ "techo bajo", { TechoBajo = true }, "TechoBajo" },
		{ "dentro de una pared", { SinEspacio = true }, "SinEspacio" },
		{ "dentro de una trampa armada", { Peligros = { "TrampaArmada" } }, "Peligro:TrampaArmada" },
		{ "zona restringida", { ZonaProhibida = true }, "ZonaProhibida" },
		{ "suelo marcado SinReaparicion", { Suelo = { Etiquetado = true } }, "SueloProhibido" },
		{ "instancia privada ajena", { MismaInstancia = false }, "OtraInstancia" },
		{ "altura NaN", { Altura = 0 / 0 }, "Vacio" },
		{ "alternativo del otro lado de una puerta", { Visible = false }, "SinLineaDeVision" },
		{ "alternativo en el piso de abajo", { Desnivel = 30 }, "Desnivel" },
	}
	for _, c in casos do
		exigir(RP.Motivo(sondeo(c[2]), CFG) == c[3], `{c[1]}: {RP.Motivo(sondeo(c[2]), CFG)}`)
	end
end)

prueba("posición: muerte junto a lava → alternativo cercano seguro", function()
	local origen = Vector3.new(100, 10, 100)
	local cands = RP.Candidatos(origen, CFG)
	exigir(#cands == 1 + #CFG.RadiosAlternativos * CFG.DireccionesAlternativas, "candidatos")
	exigir(cands[1] == origen, "el primero es el de la caída")
	for _, c in cands do
		exigir((c - origen).Magnitude <= CFG.RadiosAlternativos[#CFG.RadiosAlternativos] + 0.01, "candidato lejos")
	end
	-- Lava hasta 6 studs: el primer seguro está en el anillo de 8.
	local elegido, motivo = RP.Elegir(cands, function(p)
		local d = (p - origen).Magnitude
		return sondeo(if d < 6 then { Suelo = { Material = "CrackedLava" } } else nil)
	end, CFG)
	exigir(elegido and (elegido - origen).Magnitude > 6 and motivo == "Alternativo", "no eligió un alternativo seguro")
end)

prueba("posición: sin alternativo seguro → nil (spawn legítimo)", function()
	local elegido, motivo = RP.Elegir(RP.Candidatos(Vector3.new(0, 10, 0), CFG), function()
		return sondeo({ Altura = -999 })
	end, CFG)
	exigir(elegido == nil and motivo == "Vacio", "inventó un lugar")
	local ok, m2 = RP.Elegir(RP.Candidatos(Vector3.new(0, 10, 0), CFG), function()
		return sondeo()
	end, CFG)
	exigir(ok == Vector3.new(0, 10, 0) and m2 == nil, "no volvió al lugar de la caída seguro")
end)
