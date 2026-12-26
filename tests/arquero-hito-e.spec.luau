--!nocheck
-- Arquero, hito E: las ocho épicas de Categoría III.
--
-- Puras: guiado (giro limitado, objetivo móvil, giro brusco), cadena
-- eléctrica (cinco distintos, sin duplicados, sin saltar lejos), pulsos de
-- la lluvia, perforación del Railgun, recargas de 600 s y la configuración
-- contra el documento. Lo que necesita Roblox (zona en el mundo, barridos,
-- piezas temporales) lo fijan contratos estáticos y queda para Studio.

local A = cargar("ReplicatedStorage/Configs/ArqueroConfig")
local B = cargar("ReplicatedStorage/Modules/Balistica")
local E = cargar("ReplicatedStorage/Modules/EfectosCombate")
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

------------------------------------------------------------------ 017 lluvia

prueba("017 lluvia: 6 s exactos, un pulso por segundo, 6 pulsos", function()
	local h = hab("LluviaFlechas")
	exigir(h.Id == "LluviaFlechas" and h.Numero == 17, "conserva el id viejo")
	exigir(h.Zona.Duracion == 6 and h.Zona.Intervalo == 1, "6 s, cada 1 s")
	exigir(B.PulsosZona(h.Zona.Duracion, h.Zona.Intervalo) == 6, "6 pulsos")
	exigir(h.Zona.MaxImpactos <= B.PulsosZona(h.Zona.Duracion, h.Zona.Intervalo), "golpes por enemigo acotados")
	exigir(B.PulsosZona(0, 1) == 0 and B.PulsosZona(6, 0) == 0 and B.PulsosZona(0 / 0, 1) == 0, "valores inválidos")
end)

prueba("017 lluvia: costo por activación, no por flecha visual; sin proyectiles", function()
	local h = hab("LluviaFlechas")
	exigir(h.Zona.Municion and h.Zona.Municion >= 1, "cobra por activación")
	exigir(h.Balistica == nil, "no es un disparo balístico: no crea proyectiles")
	exigir(h.UsaApunte, "usa la mira para elegir la zona")
end)

------------------------------------------------------------------ 018 railgun

prueba("018 railgun: línea recta, rápida, perfora 9 distintos, atraviesa solo lo marcado", function()
	local h = hab("DisparoPerforanteSupremo")
	exigir(h.Balistica.FactorGravedad == 0, "sin gravedad: recta")
	exigir(h.Balistica.FactorVelocidad > 1, "más rápida")
	exigir(h.Balistica.Atravesar == true, "puede atravesar piezas marcadas")
	exigir(h.TiempoCasteo > 0, "tiempo de preparación (casteo quieto)")
	local golpeados, pegados = {}, 0
	local toques = {}
	for i = 1, 12 do
		table.insert(toques, { Id = `e{i}`, S = i / 13 })
	end
	local n, fin = B.ResolverToques(toques, 2, golpeados, 0, h.Balistica.Penetracion, function()
		pegados += 1
		return true
	end)
	exigir(n == 9 and pegados == 9 and fin ~= nil, `perfora {pegados}`)
end)

------------------------------------------------------------------ 019 cadena

-- Un mundo de mentira: enemigos en una fila cada 8 studs.
local function mundo(n, separacion)
	local pos = {}
	for i = 1, n do
		pos[`e{i}`] = Vector3.new(i * separacion, 0, 0)
	end
	local function vecinos(id)
		local lista = {}
		for k, p in pos do
			if (p - pos[id]).Magnitude <= 30 then
				table.insert(lista, { Id = k, Pos = p })
			end
		end
		return lista
	end
	local function posicion(id)
		return pos[id]
	end
	return posicion, vecinos
end

prueba("019 cadena: cinco enemigos distintos en total, sin duplicados", function()
	local h = hab("FlechaElectricaCadena")
	exigir(h.Balistica.Cadena.Total == 5, "cinco en total")
	local posicion, vecinos = mundo(10, 8)
	local orden = B.Cadena("e1", 5, 12, posicion, vecinos, function()
		return true
	end)
	exigir(#orden == 5, `{#orden} saltos`)
	local vistos = {}
	for _, id in orden do
		exigir(not vistos[id], `{id} repetido`)
		vistos[id] = true
	end
end)

prueba("019 cadena: no salta más lejos que el radio ni a inválidos (otra instancia, aliado, pared)", function()
	local posicion, vecinos = mundo(5, 20) -- 20 studs entre uno y otro
	local orden = B.Cadena("e1", 5, 12, posicion, vecinos, function()
		return true
	end)
	exigir(#orden == 1, "radio 12 con enemigos a 20: no salta")
	local p2, v2 = mundo(5, 8)
	local orden2 = B.Cadena("e1", 5, 12, p2, v2, function(_, id)
		return id ~= "e2" -- e2: otra instancia o detrás de una pared
	end)
	exigir(#orden2 == 1, "si el siguiente es inválido y el otro está fuera de radio, corta")
end)

prueba("019 cadena: elige al más cercano y no vuelve atrás", function()
	local candidatos = {
		{ Id = "lejos", Pos = Vector3.new(10, 0, 0) },
		{ Id = "cerca", Pos = Vector3.new(3, 0, 0) },
		{ Id = "ya", Pos = Vector3.new(1, 0, 0) },
	}
	local id = B.SiguienteSalto(Vector3.zero, candidatos, { ya = true }, 12, function()
		return true
	end)
	exigir(id == "cerca", `eligió {id}`)
end)

------------------------------------------------------------------ 022 guiado

prueba("022 guiado: gira como mucho lo permitido y no cambia la rapidez", function()
	local v = Vector3.new(100, 0, 0)
	local g = B.Girar(v, Vector3.new(0, 0, 1), math.rad(10))
	exigir(cerca(g.Magnitude, 100, 1e-6), "misma rapidez: no acelera")
	local ang = math.deg(math.acos(math.clamp(g.Unit:Dot(v.Unit), -1, 1)))
	exigir(cerca(ang, 10, 1e-3), `giró {ang}°`)
	local recto = B.Girar(v, Vector3.new(1, 0.001, 0), math.rad(10))
	exigir(cerca(recto.Unit:Dot(Vector3.new(1, 0.001, 0).Unit), 1, 1e-9), "si ya casi apunta, apunta")
	local opuesto = B.Girar(v, Vector3.new(-1, 0, 0), math.rad(10))
	exigir(cerca(opuesto.Magnitude, 100, 1e-6), "objetivo detrás: gira igual, sin NaN")
	exigir(B.Girar(v, Vector3.new(0 / 0, 0, 0), 1) == v, "dirección NaN: no gira")
	exigir(B.Girar(v, Vector3.new(0, 0, 1), 0) == v, "giro 0: no gira")
end)

-- Simula una flecha guiada contra un objetivo móvil con la misma física que
-- ProyectilesManager (subpasos de 1/60, gravedad, giro limitado).
local function simular(objetivoEn, giro, gravedad, vida)
	local pos = Vector3.zero
	local vel = Vector3.new(0, 0, -150)
	local t = 0
	local h = 1 / 60
	while t < vida do
		local obj = objetivoEn(t)
		vel = B.Girar(vel, obj - pos, math.rad(giro) * h)
		local nueva, nv = B.Paso(pos, vel, gravedad, h)
		local d = B.DistanciaSegmentos(pos, nueva, obj - Vector3.new(0, 2.6, 0), obj + Vector3.new(0, 2.2, 0))
		if d <= 1.9 then
			return true, t
		end
		pos, vel, t = nueva, nv, t + h
	end
	return false, t
end

prueba("022 guiado: alcanza a un objetivo que cruza corriendo", function()
	local g = hab("FlechaSombraPerseguidora").Balistica.Guiado
	local ok = simular(function(t)
		return Vector3.new(-25 + 20 * t, 0, -60)
	end, g.Giro, A.Balance.Perfiles.Arco.Gravedad, 4)
	exigir(ok, "tendría que alcanzarlo")
end)

prueba("022 guiado: un cambio brusco de dirección no lo vuelve instantáneo", function()
	-- El objetivo da media vuelta: la flecha tiene que girar de a poco (no
	-- llega antes de lo que permite su giro).
	local ok, t = simular(function(tt)
		if tt < 0.1 then
			return Vector3.new(0, 0, -90)
		end
		return Vector3.new(25, 0, -90)
	end, 240, 0, 4)
	exigir(ok and t > 0.1, `alcanzado en {t} s`)
	-- Con giro muy chico, el mismo cambio lo deja escapar: no hay corrección
	-- instantánea.
	local lento = simular(function(tt)
		if tt < 0.1 then
			return Vector3.new(0, 0, -90)
		end
		return Vector3.new(25, 0, -90)
	end, 5, 0, 1)
	exigir(not lento, "con 5°/s no alcanza a corregir")
	-- Sin guiado (giro 0) no lo alcanza: el guiado es lo que corrige.
	local sin = simular(function()
		return Vector3.new(30, 0, -60)
	end, 0, 0, 2)
	exigir(not sin, "sin guiado, recto: no lo toca")
end)

prueba("022 guiado: necesita un objetivo elegido", function()
	local h = hab("FlechaSombraPerseguidora")
	exigir(not h.ObjetivoOpcional and h.Objetivo == "Enemigo", "objetivo obligatorio (lo valida el motor)")
	exigir(h.Balistica.Guiado.Giro > 0, "giro configurado")
end)

------------------------------------------------------------------ recargas

prueba("Cat III: 600 s exactos, persistidos y sin talentos de recarga", function()
	for _, h in A.Habilidades do
		if h.Categoria == 3 then
			exigir(h.Cooldown == 600 and h.RecargaExacta, `{h.Id}: 600 exactos`)
			exigir(h.Cooldown >= ClassConfig.CooldownLargo, `{h.Id}: persistida`)
			exigir(E.Recarga(h.Cooldown, 0.7, 0.9, h.RecargaExacta) == 600, `{h.Id}: ni talentos ni prisa`)
		end
	end
end)

------------------------------------------------------------------ E.2

local G = cargar("ReplicatedStorage/Modules/Geometria")
local AsesinoConfig = cargar("ReplicatedStorage/Configs/AsesinoConfig")
local ChatarreroConfig = cargar("ReplicatedStorage/Configs/ChatarreroConfig")

prueba("020 muro: barricada temporal, una por Arquero, de frente al camino", function()
	local M = A.Balance.Muro
	exigir(M.Duracion > 0 and M.Duracion < 600, "temporal (vence mucho antes de la recarga)")
	exigir(M.Max == 1, "una por Arquero")
	exigir(M.LejosDePuertas > 0 and M.Libre > 0, "lejos de puertas y sin cornisa encima")
	local centro, f = G.CajaMuro(Vector3.new(0, 0, 0), Vector3.new(0, 0.3, -2), M.Tam)
	exigir(centro and cerca(centro.Y, M.Tam.Y / 2), "apoyado en el suelo")
	exigir(f and cerca(f.Z, -1) and cerca(f.Y, 0), "de frente a donde se mira, en el plano (atraviesa el camino)")
	exigir(G.CajaMuro(Vector3.zero, Vector3.new(0, 1, 0), M.Tam) == nil, "mirando al cielo no hay muro")
end)

prueba("021 zen: 4 s, recargas de ataque a la mitad con el piso del motor", function()
	local Z = A.Balance.Zen
	exigir(Z.Duracion == 4 and Z.FactorRecarga == 0.5, "4 s, velocidad de disparo ×2")
	exigir(
		cerca(E.Acelerado(2, Z.FactorRecarga, ClassConfig.GCDMinimo), math.max(1, ClassConfig.GCDMinimo)),
		"2 s → 1 s (o el piso)"
	)
	exigir(
		E.Acelerado(0.4, Z.FactorRecarga, ClassConfig.GCDMinimo) >= ClassConfig.GCDMinimo - 1e-9,
		"nunca por debajo del piso"
	)
	exigir(not E.EsRalentizacion("ConcentracionZen"), "la inmovilidad del Zen no es una ralentización purificable")
end)

prueba("023 baliza: solo jefes, 12 s, +15 % al grupo, nunca acumulable", function()
	local h = hab("BalizaMarcaje")
	exigir(h.Balistica.SoloJefes and h.Balistica.Marca.Duracion == 12 and h.Balistica.Marca.Bono == 0.15, "documento")
	exigir(cerca(E.MultiplicadorMarca(true, true, true, 0.15), 1.15), "del grupo, en la instancia: +15 %")
	exigir(E.MultiplicadorMarca(true, false, true, 0.15) == 1, "ajeno al grupo: nada")
	exigir(E.MultiplicadorMarca(true, true, false, 0.15) == 1, "otra instancia: nada")
	exigir(E.MultiplicadorMarca(false, true, true, 0.15) == 1, "marca vencida: nada")
	exigir(E.MultiplicadorMarca(true, true, true, 50) == 2, "un bono absurdo se acota")
	exigir(E.MultiplicadorMarca(true, true, true, 0 / 0) == 1, "bono NaN: nada")
end)

prueba("024 desarme: 3 s al impactar; bloquea acciones de arma, no hechizos", function()
	local h = hab("DisparoDesarme")
	local d
	for _, e in h.Efectos do
		if e.Tipo == "Desarmar" then
			d = e
		end
	end
	exigir(d and d.Duracion == 3, "Desarmar 3 s")
	exigir(E.EsHostil("Desarmar"), "es hostil (la invulnerabilidad lo frena)")
	exigir(
		E.InmunePorRango("Jefe", "Desarmar") and not E.InmunePorRango("Normal", "Desarmar"),
		"los jefes no se desarman"
	)
	exigir(E.BloqueadaPorDesarme({ RequiereArma = { "Daga" } }), "una habilidad con arma: bloqueada")
	exigir(E.BloqueadaPorDesarme({ AtaqueBasico = true }), "un ataque básico: bloqueado")
	exigir(not E.BloqueadaPorDesarme({}), "un hechizo sin arma: sigue")
end)

prueba("024 desarme: compatible con otras clases (solo frena lo que usa arma)", function()
	local def = ClassConfig.Clases
	local bloqueadas, libres = 0, 0
	for _, h in def.Archimago.Habilidades do
		if E.BloqueadaPorDesarme(h) then
			bloqueadas += 1
		else
			libres += 1
		end
	end
	exigir(libres > 0, "el Archimago conserva sus hechizos")
	local conArma = 0
	for _, h in AsesinoConfig.Habilidades do
		if h.RequiereArma then
			conArma += 1
			exigir(E.BloqueadaPorDesarme(h), `{h.Id}: usa dagas, el desarme la frena`)
		end
	end
	exigir(conArma > 0, "el Asesino tiene habilidades de dagas")
	exigir(#ChatarreroConfig.Habilidades == 30, "el Chatarrero no cambió")
	exigir(bloqueadas >= 0, "sin errores")
end)
