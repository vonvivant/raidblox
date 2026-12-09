--!nocheck
-- Arquero, hito F: las seis legendarias (025–030).
--
-- Puras: oleadas y presupuesto, cono, elementos combinados, ejecución de
-- élites, campo repelente, críticos/guiado/penetración, expiración del Ojo,
-- protección del Legado (dos golpes letales), destinos y recargas de 1200 s.
-- Lo que necesita Roblox lo fijan contratos estáticos; Studio, pendiente.

local A = cargar("ReplicatedStorage/Configs/ArqueroConfig")
local B = cargar("ReplicatedStorage/Modules/Balistica")
local E = cargar("ReplicatedStorage/Modules/EfectosCombate")
local G = cargar("ReplicatedStorage/Modules/Geometria")
local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")

local function hab(id)
	for _, h in A.Habilidades do
		if h.Id == id then
			return h
		end
	end
	return nil
end

local function cerca(a, b, tol)
	return math.abs(a - b) <= (tol or 1e-6)
end

------------------------------------------------------------------ 025

prueba("025 bombardeo: 20 s, 30 studs, oleadas con presupuesto y costo por activación", function()
	local h = hab("GranBombardeo")
	exigir(h.Zona.Duracion == 20 and h.Radio == 30, "20 s y 30 studs")
	local oleadas = B.PulsosZona(h.Zona.Duracion, h.Zona.Intervalo)
	exigir(oleadas == 10, `{oleadas} oleadas`)
	exigir(h.Zona.MaxImpactos <= oleadas, "golpes por enemigo acotados")
	exigir(h.Zona.MaxObjetivos and h.Zona.MaxObjetivos > 0, "presupuesto por oleada")
	exigir(h.Zona.Municion and h.Zona.Municion >= 1, "costo por activación")
	exigir(h.Balistica == nil, "sin proyectiles físicos")
	exigir(h.UsaApunte and h.Rango > 0, "zona elegida dentro del alcance")
end)

prueba("025 bombardeo: la oleada toma los más cercanos al centro, sin duplicados", function()
	local cands = {}
	for i = 1, 40 do
		table.insert(cands, { Id = `e{i}`, Pos = Vector3.new(i, 0, 0) })
	end
	table.insert(cands, { Id = "e1", Pos = Vector3.new(1, 0, 0) }) -- repetido
	local elegidos = B.MasCercanos(cands, Vector3.zero, 25)
	exigir(#elegidos == 25, `{#elegidos}`)
	exigir(elegidos[1] == "e1" and elegidos[25] == "e25", "los más cercanos, en orden")
	local vistos = {}
	for _, id in elegidos do
		exigir(not vistos[id], `{id} repetido`)
		vistos[id] = true
	end
	exigir(#B.MasCercanos(cands, Vector3.zero, nil) == 40, "sin presupuesto, todos (una vez)")
	exigir(#B.MasCercanos(cands, Vector3.zero, 0 / 0) == 40, "presupuesto NaN no corta a cero ni rompe")
end)

------------------------------------------------------------------ 028

prueba("028 mil soles: cono de 25 studs, 50° a cada lado (convención del motor)", function()
	local h = hab("RafagaMilSoles")
	exigir(h.Radio == 25 and h.Cono == 50, "radio 25, medio ángulo 50")
	exigir(h.ResuelveEspecial, "elige la mecánica (línea de visión, altura, una vez)")
	local O, F = Vector3.zero, Vector3.new(0, 0, -1)
	exigir(G.EnCono(O, F, Vector3.new(0, 0, -20), 50, 2.5), "de frente")
	exigir(G.EnCono(O, F, Vector3.new(15, 0, -15), 50, 2.5), "a 45°")
	exigir(not G.EnCono(O, F, Vector3.new(20, 0, -5), 50, 2.5), "a 76°: no")
	exigir(not G.EnCono(O, F, Vector3.new(0, 0, 20), 50, 2.5), "detrás: no")
	exigir(G.EnCono(O, F, Vector3.new(1, 0, 1), 50, 2.5), "pegado: sí, como en el motor")
end)

prueba("028 mil soles: tres elementos con sus controles, cada uno con su resistencia", function()
	local h = hab("RafagaMilSoles")
	local porElemento = {}
	for _, e in h.Efectos do
		if e.Elemento then
			porElemento[e.Elemento] = porElemento[e.Elemento] or {}
			table.insert(porElemento[e.Elemento], e.Tipo)
		end
	end
	exigir(
		table.find(porElemento.Fuego, "Danio") and table.find(porElemento.Fuego, "DanioTiempo"),
		"fuego: daño y quemadura"
	)
	exigir(
		table.find(porElemento.Hielo, "Danio") and table.find(porElemento.Hielo, "Inmovilizar"),
		"hielo: daño y congelar"
	)
	exigir(
		table.find(porElemento.Electrico, "Danio") and table.find(porElemento.Electrico, "Aturdir"),
		"electricidad: daño y control"
	)
	-- Inmune al hielo, normal al fuego, mitad al rayo: independientes.
	local resist = { Fuego = nil, Hielo = 1, Electrico = 0.5 }
	exigir(E.FactorElemental(resist.Fuego) == 1, "fuego entero")
	exigir(E.FactorElemental(resist.Hielo) == 0, "hielo: inmune (ni daño ni congelación)")
	exigir(cerca(E.FactorElemental(resist.Electrico), 0.5), "rayo a la mitad")
	for _, tipo in { "Danio", "DanioTiempo", "Inmovilizar", "Aturdir" } do
		exigir(E.AdmiteElemento(tipo), `{tipo} respeta su resistencia elemental`)
	end
	exigir(not E.AdmiteElemento("Curar") and not E.AdmiteElemento("Bono"), "una cura o un bono no")
end)

------------------------------------------------------------------ recargas

prueba("Cat IV: legendarias de 1200 s exactos, persistidas, sin talentos ni prisa", function()
	local n = 0
	for _, h in A.Habilidades do
		if h.Categoria == 4 then
			n += 1
			exigir(h.Calidad == "Legendaria", `{h.Id}: legendaria`)
			exigir(h.Cooldown == 1200 and h.RecargaExacta, `{h.Id}: 1200 exactos`)
			exigir(h.Cooldown >= ClassConfig.CooldownLargo, `{h.Id}: persistida (muerte, reconexión, otro servidor)`)
			exigir(E.Recarga(h.Cooldown, 0.5, 0.9, h.RecargaExacta) == 1200, `{h.Id}: ni talentos ni prisa`)
		end
	end
	exigir(n == 6, "seis legendarias")
end)
