--!nocheck
-- Profeta (25/12): las cuentas puras de ReglasProfeta.

local R = cargar("ReplicatedStorage/Modules/ReglasProfeta")
local B = cargar("ReplicatedStorage/Configs/ProfetaBalanceConfig")

local function ap(hasta, comps, overlay, overlayHasta)
	return { Hasta = hasta, Componentes = comps, Overlay = overlay, OverlayHasta = overlayHasta }
end

prueba("profeta reglas: la más fuerte por familia, sin sumar", function()
	-- Fuerza 15, Aura 20, Supremacía 30, Victoria 35 -> 35, no 100.
	local l = {
		ap(100, { Ataque = 15 }),
		ap(100, { Ataque = 20 }),
		ap(100, { Ataque = 30, VelAtaque = 20 }),
		ap(100, { Ataque = 35, Poder = 35 }),
	}
	exigir(R.Familia(l, "Ataque", 10) == 35, "ataque")
	exigir(R.Familia(l, "VelAtaque", 10) == 20, "otra familia convive")
	exigir(R.Familia(l, "Poder", 10) == 35, "poder")
	exigir(R.Familia(l, "Defensa", 10) == 0, "nada de lo que no hay")
	-- Vence la más fuerte: vuelve la inferior con su vencimiento original.
	local m = { ap(50, { Ataque = 35 }), ap(600, { Ataque = 20 }) }
	exigir(R.Familia(m, "Ataque", 49) == 35, "antes")
	exigir(R.Familia(m, "Ataque", 51) == 20, "después vuelve la inferior")
	exigir(R.Familia(m, "Ataque", 601) == 0, "todo vencido")
	-- Tope.
	exigir(R.Familia({ ap(100, { Eficiencia = 80 }) }, "Eficiencia", 1, 50) == 50, "tope")
	-- Basura.
	exigir(R.Familia({ ap(0 / 0, { Ataque = 10 }) }, "Ataque", 1) == 0, "vencimiento NaN")
	exigir(R.Familia({ ap(100, { Ataque = 0 / 0 }) }, "Ataque", 1) == 0, "magnitud NaN")
	exigir(R.Familia({ ap(100, { Ataque = -20 }) }, "Ataque", 1) == 0, "negativa")
end)

prueba("profeta reglas: overlay del Avatar relativo y hasta su fin", function()
	local a = ap(100, { Ataque = 15 }, 1.25, 30)
	exigir(math.abs(R.Magnitud(a, "Ataque", 10) - 18.75) < 1e-9, "+15 % -> +18,75 %")
	exigir(R.Magnitud(a, "Ataque", 31) == 15, "al terminar el Avatar vuelve a la base")
	exigir(R.Magnitud(ap(100, { Ataque = 15 }, 50, 30), "Ataque", 10) == 30, "overlay con tope ×2")
end)

prueba("profeta reglas: Pacto alarga lo que queda, con tope y una vez", function()
	-- 30 s aplicados en 0, en t=10 quedan 20: +10 -> 40 (tope 45).
	exigir(R.ExtenderPacto(30, 10, 0, 30, 0.5, 1.5) == 40, "+50 % de lo restante")
	-- Tope: aplicado en 0 con 45 de base, en t=1 quedan 44: 45 + 22 = 67 > 67,5? no; ok.
	local x = R.ExtenderPacto(45, 1, 0, 45, 0.5, 1.5)
	exigir(x == 67, `sin tope: {x}`)
	-- Ya alargado a 67 en un caso hipotético: tope 67,5.
	exigir(R.ExtenderPacto(67, 2, 0, 45, 0.5, 1.5) == 67.5, "tope 1,5 × base")
	exigir(R.ExtenderPacto(30, 31, 0, 30, 0.5, 1.5) == nil, "vencido no se alarga")
	exigir(R.ExtenderPacto(0 / 0, 1, 0, 30, 0.5, 1.5) == nil, "NaN")
	exigir(R.ExtenderPacto(30, 10, 0, 0, 0.5, 1.5) == nil, "sin duración base")
	exigir(R.ExtenderPacto(30, 10, 0, 30, 5, 1.5) == 45, "la extensión no pasa del 100 % ni del tope")
end)

prueba("profeta reglas: costo con tope, nunca gratis", function()
	exigir(R.FactorCosto(10, 50) == 0.9, "−10 %")
	exigir(R.FactorCosto(30, 50) == 0.7, "−30 %")
	exigir(R.FactorCosto(80, 50) == 0.5, "tope 50 %")
	exigir(R.FactorCosto(0, 50) == 1 and R.FactorCosto(-5, 50) == 1, "nada o negativo")
	exigir(R.FactorCosto(0 / 0, 50) == 1, "NaN")
	exigir(R.FactorCosto(100, 100) > 0, "nunca gratis aunque el tope sea absurdo")
end)

prueba("profeta reglas: perfiles del Legado, uno por receptor", function()
	local u, mn = B.Legado.UmbralHibrido, B.Legado.MinimoHibrido
	local function solo(p, nombre)
		local n = 0
		for _ in p do
			n += 1
		end
		return n == 1 and p[nombre] == 1
	end
	exigir(
		solo(R.PerfilLegado({ Ataque = 16, Poder = 3, Rol = "Daño cuerpo a cuerpo" }, u, mn), "Fisico"),
		"Guerrero físico"
	)
	exigir(
		solo(R.PerfilLegado({ Ataque = 4, Poder = 18, Rol = "Daño mágico" }, u, mn), "Magico"),
		"Archimago mágico"
	)
	exigir(solo(R.PerfilLegado({ Ataque = 10, Poder = 2, Rol = "Defensor" }, u, mn), "Defensivo"), "Tanque defensivo")
	exigir(solo(R.PerfilLegado({ Ataque = 10, Poder = 2, Rol = "x", Amenaza = 2 }, u, mn), "Defensivo"), "amenaza alta")
	exigir(solo(R.PerfilLegado({ Ataque = 5, Poder = 15, Rol = "Sanador" }, u, mn), "Soporte"), "Sanador")
	exigir(solo(R.PerfilLegado({ Ataque = 8, Poder = 12, Rol = "Apoyo" }, u, mn), "Soporte"), "Profeta")
	local h = R.PerfilLegado({ Ataque = 10, Poder = 10, Rol = "Híbrido" }, u, mn)
	exigir(h.Fisico == 0.5 and h.Magico == 0.5 and h.Defensivo == nil and h.Soporte == nil, "híbrido 50/50")
	exigir(solo(R.PerfilLegado({ Ataque = 0, Poder = 0 }, u, mn), "Defensivo"), "sin datos: uno seguro")
	exigir(solo(R.PerfilLegado({ Ataque = 0 / 0, Poder = 5 }, u, mn), "Magico"), "NaN")
	-- Mezcla: nunca dos paquetes completos.
	local mez = R.Mezclar(h, B.Legado.Paquetes)
	exigir(mez.Ataque == 15 and mez.Poder == 15 and mez.VelAtaque == 10 and mez.VelCasteo == 10, "mitad de cada uno")
	exigir(mez.DefensaFisica == nil and mez.CuraHecha == nil, "sin paquetes ajenos")
	local f = R.Mezclar({ Fisico = 1 }, B.Legado.Paquetes)
	exigir(f.Ataque == 30 and f.VelAtaque == 20 and f.CritFisico == 0.10 and f.Poder == nil, "físico completo")
end)

prueba("profeta reglas: targeting reproducible", function()
	local c = {
		{ Clave = "a", Id = 3, Falta = false, Puntaje = 0.9, Restante = 5, Distancia = 2 },
		{ Clave = "b", Id = 2, Falta = true, Puntaje = 0.2, Restante = 0, Distancia = 10 },
		{ Clave = "c", Id = 1, Falta = true, Puntaje = 0.8, Restante = 0, Distancia = 30 },
		{ Clave = "d", Id = 4, Falta = true, Puntaje = 0.8, Restante = 0, Distancia = 30 },
	}
	local o = R.Ordenar(c)
	exigir(o[1].Clave == "c" and o[2].Clave == "d" and o[3].Clave == "b" and o[4].Clave == "a", "orden")
	-- El mismo resultado con otro orden de entrada.
	local inv = { c[4], c[3], c[2], c[1] }
	local o2 = R.Ordenar(inv)
	for i = 1, 4 do
		exigir(o[i].Clave == o2[i].Clave, "depende del orden de la tabla")
	end
	exigir(R.Necesidad("PROFETA_002", { Ataque = 16, Poder = 4, FraccionVida = 1 }) > 0.7, "Fuerza al físico")
	exigir(R.Necesidad("PROFETA_003", { Ataque = 4, Poder = 16, FraccionVida = 1 }) > 0.7, "Sabiduría al mágico")
	exigir(
		R.Necesidad("PROFETA_004", { Ataque = 1, Poder = 1, FraccionVida = 0.3 })
			> R.Necesidad("PROFETA_004", { Ataque = 1, Poder = 1, FraccionVida = 0.9 }),
		"Fortaleza al herido"
	)
	exigir(R.Necesidad("PROFETA_008", { Ataque = 1, Poder = 1, FraccionVida = 1, Defensor = true }) == 0.5, "defensor")
end)
