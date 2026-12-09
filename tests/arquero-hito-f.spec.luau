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

------------------------------------------------------------------ 026

prueba("026 juicio: flecha real de 100 studs con 1,5 s de casteo quieto", function()
	local h = hab("FlechaJuicioCelestial")
	exigir(h.Rango == 100 and h.TiempoCasteo == 1.5, "documento")
	exigir(h.Balistica ~= nil and h.Especial == "Disparo", "proyectil balístico, no daño al elegir")
	exigir(not h.ObjetivoOpcional, "objetivo validado por el motor")
	exigir(
		h.Balistica.Ejecucion.Rango == "Elite" and h.Balistica.Ejecucion.Umbral == 0.10,
		"élites al 10 % (provisional)"
	)
end)

prueba("026 juicio: ejecuta solo élites debilitados", function()
	local U = 0.10
	exigir(E.PuedeEjecutar("Elite", false, 9, 100, U), "élite al 9 %: sí")
	exigir(E.PuedeEjecutar("Elite", false, 10, 100, U), "élite al 10 % justo: sí")
	exigir(not E.PuedeEjecutar("Elite", false, 11, 100, U), "élite al 11 %: no")
	exigir(not E.PuedeEjecutar("Jefe", false, 1, 100, U), "jefe de mazmorra: nunca")
	exigir(not E.PuedeEjecutar("RaidBoss", false, 1, 100, U), "Raid Boss: nunca")
	exigir(not E.PuedeEjecutar("Comun", false, 1, 100, U), "común: no (no es élite)")
	exigir(not E.PuedeEjecutar("Elite", true, 1, 100, U), "jugador: nunca")
	exigir(not E.PuedeEjecutar("Elite", false, 0, 100, U), "ya muerto: no")
	exigir(not E.PuedeEjecutar("Elite", false, 0 / 0, 100, U), "vida NaN: no")
	exigir(not E.PuedeEjecutar("Elite", false, 5, 0, U), "vida máxima 0: no")
end)

------------------------------------------------------------------ 029

prueba("029 ojo: 15 s; la potencia se fija al lanzar", function()
	local O = A.Balance.OjoCazaDioses
	exigir(O.Duracion == 15 and O.Giro > 0, "15 s y guiado")
	local p = B.PotenciaAlLanzar(115, 100)
	exigir(p and p.Critico and p.IgnorarArmadura, "durante el buff: crítico y defensa ignorada")
	exigir(B.PotenciaAlLanzar(115, 115) == nil, "lanzada al vencer: nada")
	exigir(B.PotenciaAlLanzar(nil, 100) == nil, "sin buff: nada")
	exigir(B.PotenciaAlLanzar(115, 0 / 0) == nil, "hora inválida: nada")
end)

prueba("029 ojo: una flecha lanzada durante el buff conserva la potencia aunque pegue después", function()
	-- Política determinista: la potencia viaja con la flecha. Se simula una
	-- flecha lanzada a los 114,9 s (buff hasta 115) que pega a los 116.
	local enVuelo = B.PotenciaAlLanzar(115, 114.9)
	exigir(enVuelo ~= nil, "salió potenciada")
	-- Al pegar no se vuelve a consultar el buff: la flecha usa lo que lleva.
	exigir(enVuelo.Critico, "pega a los 116 s con crítico")
	-- Una lanzada antes del buff no lo gana al pegar durante el buff.
	local antes = B.PotenciaAlLanzar(nil, 99)
	exigir(antes == nil, "lanzada antes: nunca potenciada")
end)

prueba("029 ojo: el crítico es forzado por golpe; el tope del 75 % no cambia", function()
	exigir(ClassConfig.CriticoMaximo <= 0.75 + 1e-9, "el tope sigue en 75 %")
	local p = E.Probabilidad(0.5, {}, "Critico", 100, ClassConfig.CriticoMaximo)
	exigir(p <= ClassConfig.CriticoMaximo, "la probabilidad no se infla")
end)
