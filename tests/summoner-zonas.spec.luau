--!nocheck
-- Dónde se puede invocar y dónde aparece la entidad (ReglasInvocacion), K.5.

local R = cargar("ReplicatedStorage/Modules/ReglasInvocacion")
local Z = cargar("ReplicatedStorage/Configs/ZoneConfig")

local function ev(pared, suelo, alto)
	return { ParedEnMedio = pared, Suelo = suelo, AlturaDuenio = alto or 0 }
end

prueba("zonas: sin marcas, todo permitido (no se inventan prohibiciones)", function()
	exigir(R.Permitida({ ZonaProhibe = false, AreaProhibe = false }), "sin marcas")
	for id, zona in Z.Zonas do
		exigir(zona.SinInvocaciones == nil, `la zona {id} ya prohíbe invocar: tiene que decidirlo el dueño`)
	end
end)

prueba("zonas: zona o área marcada prohíben con motivo", function()
	local ok1, m1 = R.Permitida({ ZonaProhibe = true, AreaProhibe = false })
	local ok2, m2 = R.Permitida({ ZonaProhibe = false, AreaProhibe = true })
	exigir(not ok1 and m1 ~= nil, "zona")
	exigir(not ok2 and m2 ~= nil, "área")
end)

prueba("zonas: cuatro lugares alrededor del dueño, el costado primero", function()
	local c = R.Candidatos(4)
	exigir(#c == 4 and c[1] == Vector3.new(4, 0, 0), "costado derecho primero")
	for _, v in c do
		exigir(math.abs(v.Magnitude - 4) < 1e-6 and v.Y == 0, "a la misma distancia, en el plano")
	end
	exigir(R.Candidatos(0)[1].Magnitude >= 1, "nunca encima del dueño")
end)

prueba("zonas: junto a una pared aparece del lado libre", function()
	-- Pared a la derecha: el primero tiene pared en medio.
	exigir(R.Elegir({ ev(true, 0), ev(false, 0), ev(false, 0), ev(false, 0) }) == 2, "elige el izquierdo")
end)

prueba("zonas: una puerta cerrada es una pared", function()
	exigir(R.Elegir({ ev(true, 0), ev(true, 0), ev(true, 0), ev(false, 0) }) == 4, "solo adelante")
end)

prueba("zonas: sin suelo o con mucho desnivel no sirve", function()
	exigir(R.Elegir({ ev(false, nil), ev(false, -20), ev(false, 0 / 0), ev(false, 1) }) == 4, "precipicio, pozo, NaN")
	exigir(R.Elegir({ ev(false, 26, 22) }) == 1, "un escalón dentro del margen sirve")
	exigir(R.Elegir({ ev(false, 30, 22) }) == nil, "8 studs de desnivel no")
end)

prueba("zonas: encerrado o en el vacío, la invocación falla", function()
	exigir(R.Elegir({ ev(true, 0), ev(true, 0), ev(true, 0), ev(true, 0) }) == nil, "encerrado")
	exigir(R.Elegir({ ev(false, nil), ev(false, nil), ev(false, nil), ev(false, nil) }) == nil, "sin suelo")
	exigir(R.Elegir({}) == nil, "sin candidatos")
end)
