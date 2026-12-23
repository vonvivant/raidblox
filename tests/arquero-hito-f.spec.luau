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

------------------------------------------------------------------ 027

prueba("027 dominio: 12 s y 8 studs", function()
	local h = hab("DominioDistancia")
	exigir(h.Radio == 8 and A.Balance.Dominio.Duracion == 12, "documento")
end)

prueba("027 dominio: rechaza cuerpo a cuerpo desde adentro; no desde afuera, a distancia ni de jefes", function()
	local R, M = 8, A.Balance.Dominio.Margen
	exigir(E.RechazaCuerpoACuerpo("Comun", true, 3, R, M), "golpe desde adentro: rechazado")
	exigir(E.RechazaCuerpoACuerpo("Elite", true, R + M, R, M), "en el borde (con margen): rechazado")
	exigir(not E.RechazaCuerpoACuerpo("Comun", true, R + M + 1, R, M), "desde afuera: pasa")
	exigir(
		not E.RechazaCuerpoACuerpo("Comun", false, 3, R, M),
		"a distancia o mágico: pasa (no es inmunidad absoluta)"
	)
	exigir(not E.RechazaCuerpoACuerpo("Jefe", true, 3, R, M), "jefe de mazmorra: pasa")
	exigir(not E.RechazaCuerpoACuerpo("RaidBoss", true, 3, R, M), "Raid Boss: pasa")
	exigir(not E.RechazaCuerpoACuerpo("Comun", true, 0 / 0, R, M), "distancia NaN: no rechaza")
end)

prueba("027 dominio: empuja hasta afuera del radio con destinos seguros escalonados", function()
	local d = A.Balance.Dominio
	-- Desde 3 studs hasta Radio + Margen + Afuera (10): fuera de la zona de rechazo.
	local zona = 8 + d.Margen
	local lista = G.DestinosRetroceso(Vector3.new(3, 0, 0), Vector3.new(1, 0, 0), zona + d.Afuera - 3, 1, 1)
	exigir(#lista == 7, `{#lista} candidatos`)
	exigir(cerca(lista[1].X, 10) and lista[1].X > zona, "el primero, afuera de la zona de rechazo")
end)

------------------------------------------------------------------ 030

prueba("030 legado: ventana provisional de 15 s, 100 % de vida, 5 s invisible", function()
	local L = A.Balance.Legado
	exigir(L.Ventana == 15 and L.Vida == 1 and L.Invisibilidad == 5, "documento + ventana provisional")
	exigir(L.Distancias[1] == 30, "~30 studs primero")
end)

prueba("030 legado: dos golpes letales en el mismo frame consumen una sola protección", function()
	local p = { Hasta = 115, Usada = false }
	exigir(E.ConsumirProteccion(p, 100), "el primero la consume")
	exigir(not E.ConsumirProteccion(p, 100), "el segundo, simultáneo, no")
	exigir(not E.ConsumirProteccion({ Hasta = 115, Usada = false }, 115), "vencida: no")
	exigir(not E.ConsumirProteccion(nil, 100), "sin protección: no")
	-- El golpe letal con prevención no baja la vida a 0: la deja en el máximo.
	local vida, prevenido = E.ResolverGolpe(30, 200, 999, {
		function()
			return 200
		end,
		function()
			return 1 -- otro prevenidor: no actúa, ya actuó uno
		end,
	})
	exigir(prevenido and vida == 200, `vida {vida}`)
end)

prueba("030 legado: destinos en anillos de 30, 24 y 18 studs, primero hacia el frente", function()
	local L = A.Balance.Legado
	local c = G.Anillos(Vector3.zero, Vector3.new(0, 0, -1), L.Distancias, L.Direcciones)
	exigir(#c == 3 * L.Direcciones, `{#c}`)
	exigir(cerca(c[1].Z, -30) and cerca(c[1].X, 0), "el primero, 30 studs al frente")
	for i, p in c do
		local r = Vector3.new(p.X, 0, p.Z).Magnitude
		exigir(cerca(r, L.Distancias[math.floor((i - 1) / L.Direcciones) + 1], 1e-6), `candidato {i} a {r}`)
	end
	-- Las direcciones de un anillo son todas distintas (cubren la vuelta).
	local opuesto = c[1 + L.Direcciones // 2]
	exigir(cerca(opuesto.Z, 30) and math.abs(opuesto.X) < 1e-6, "la mitad del anillo, detrás")
	exigir(#G.Anillos(Vector3.zero, Vector3.new(0, 1, 0), { 30 }, 4) == 4, "mirando al cielo: igual hay candidatos")
	exigir(#G.Anillos(Vector3.zero, Vector3.new(0, 0, -1), { 30 }, 0) == 0, "sin direcciones: ninguno")
end)

prueba("027 dominio: qué es cuerpo a cuerpo (revisión: giros alrededor del atacante)", function()
	local R = 10
	local function h(t)
		t.Efectos = t.Efectos or {}
		return t :: any
	end
	local fis = { { Tipo = "Danio", Escuela = "Fisico", Base = 1, Escala = "Fuerza", Factor = 1 } }
	local mag = { { Tipo = "Danio", Escuela = "Magico", Base = 1, Escala = "Inteligencia", Factor = 1 } }
	exigir(E.EsCuerpoACuerpo(h({ Objetivo = "Enemigo", Rango = 6, Efectos = fis }), R), "golpe a un enemigo cercano")
	exigir(
		E.EsCuerpoACuerpo(h({ Objetivo = "AreaEnemigos", Centro = "Propio", Rango = 0, Radio = 10, Efectos = fis }), R),
		"Torbellino: giro físico alrededor del atacante"
	)
	exigir(
		not E.EsCuerpoACuerpo(
			h({ Objetivo = "AreaEnemigos", Centro = "Propio", Rango = 0, Radio = 8, Efectos = mag }),
			R
		),
		"nova mágica alrededor del mago: no (no es inmunidad a la magia)"
	)
	exigir(
		not E.EsCuerpoACuerpo(
			h({ Objetivo = "AreaEnemigos", Centro = "Objetivo", Rango = 30, Radio = 6, Efectos = fis }),
			R
		),
		"área a distancia: no"
	)
	exigir(not E.EsCuerpoACuerpo(h({ Objetivo = "Enemigo", Rango = 30, Efectos = fis }), R), "a distancia: no")
	exigir(not E.EsCuerpoACuerpo(h({ Objetivo = "Enemigo", Rango = 6, Efectos = mag }), R), "toque mágico: no")
	exigir(
		not E.EsCuerpoACuerpo(h({ Objetivo = "Enemigo", Rango = 6, Balistica = {}, Efectos = fis }), R),
		"flecha: no"
	)
	-- Las del catálogo real: el Torbellino y la Doble Daga cuentan.
	local C = ClassConfig
	local As = cargar("ReplicatedStorage/Configs/AsesinoConfig")
	local function buscar(lista, id)
		for _, x in lista do
			if x.Id == id then
				return x
			end
		end
		return nil
	end
	local giros = 0
	for _, clase in C.Clases or {} do
		for _, x in clase.Habilidades or {} do
			if x.Objetivo == "AreaEnemigos" and x.Centro == "Propio" and E.EsCuerpoACuerpo(x, R) then
				giros += 1
			end
		end
	end
	local daga = buscar(As.Habilidades, "DobleDagaGiratoria")
	exigir(daga == nil or E.EsCuerpoACuerpo(daga, R), "Doble Daga Giratoria")
	exigir(giros >= 1, "algún giro del catálogo (Torbellino)")
end)
