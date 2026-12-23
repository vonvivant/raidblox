--!nocheck
-- Arquero, hito G: consolidación.
--
-- Puras: el Legado ante fallas controladas de cada paso secundario, el cupo
-- de red de las trayectorias guiadas, los subpasos acotados y cargas
-- simuladas (cuentan operaciones; no miden CPU, memoria ni red de Roblox).

local A = cargar("ReplicatedStorage/Configs/ArqueroConfig")
local B = cargar("ReplicatedStorage/Modules/Balistica")
local E = cargar("ReplicatedStorage/Modules/EfectosCombate")
local G = cargar("ReplicatedStorage/Modules/Geometria")

------------------------------------------------------------- Legado

local function pasos(fallar, registro)
	registro.llamadas = {}
	local function paso(nombre, valor)
		return function(...)
			table.insert(registro.llamadas, nombre)
			if fallar[nombre] then
				error(`falla controlada en {nombre}`)
			end
			return valor
		end
	end
	return {
		Buscar = paso("Buscar", if fallar.SinLugar then nil else "destino"),
		Mover = paso("Mover"),
		Invisibilizar = paso("Invisibilizar"),
		Anunciar = paso("Anunciar"),
		Registrar = function(m)
			table.insert(registro.llamadas, "Registrar")
			if fallar.Registrar then
				error("el registro también falla")
			end
		end,
	}
end

prueba("legado: sin fallas cura al 100 %, mueve, invisibiliza y anuncia", function()
	local reg = {}
	local p = { Hasta = 115, Usada = false }
	local vida, informe = E.ResolverLegado(p, 100, 200, 1, pasos({}, reg))
	exigir(vida == 200 and #informe == 0, `vida {vida}`)
	exigir(table.concat(reg.llamadas, ",") == "Buscar,Mover,Invisibilizar,Anunciar", table.concat(reg.llamadas, ","))
	exigir(p.Usada, "consumida")
end)

prueba("legado: una falla en cada paso secundario no deja morir ni consume dos veces", function()
	for _, nombre in { "Buscar", "Mover", "Invisibilizar", "Anunciar", "Registrar" } do
		local reg = {}
		local fallar = { [nombre] = true }
		if nombre == "Registrar" then
			fallar.Mover = true -- algo que registrar
		end
		local p = { Hasta = 115, Usada = false }
		local vida, informe = E.ResolverLegado(p, 100, 150, 1, pasos(fallar, reg))
		exigir(vida == 150, `{nombre}: la muerte se previene igual (vida {vida})`)
		exigir(p.Usada, `{nombre}: consumida`)
		exigir(nombre == "Registrar" or #informe >= 1, `{nombre}: la falla queda registrada`)
		local otra = E.ResolverLegado(p, 100, 150, 1, pasos({}, {}))
		exigir(otra == nil, `{nombre}: un segundo golpe letal ya no la encuentra`)
	end
end)

prueba("legado: si buscar falla o no hay lugar, no mueve pero cura e invisibiliza", function()
	local reg = {}
	local vida, informe = E.ResolverLegado({ Hasta = 115, Usada = false }, 100, 90, 1, pasos({ Buscar = true }, reg))
	exigir(vida == 90, "cura")
	exigir(not table.find(reg.llamadas, "Mover"), "no mueve")
	exigir(table.find(reg.llamadas, "Invisibilizar"), "invisibiliza")
	exigir(informe[1]:find("buscar"), informe[1])
	reg = {}
	vida, informe = E.ResolverLegado({ Hasta = 115, Usada = false }, 100, 90, 1, pasos({ SinLugar = true }, reg))
	exigir(vida == 90 and not table.find(reg.llamadas, "Mover"), "sin lugar: no mueve")
	exigir(informe[1]:find("sin lugar"), "degradación registrada")
end)

prueba("legado: sin protección, vencida o usada, no hace nada (ni pasos)", function()
	for _, p in { nil, { Hasta = 100, Usada = false }, { Hasta = 115, Usada = true } } do
		local reg = {}
		local vida = E.ResolverLegado(p, 100, 90, 1, pasos({}, reg))
		exigir(vida == nil and #reg.llamadas == 0, "nada")
	end
end)

prueba("legado: vida máxima rara no deja la vida en 0 ni NaN", function()
	local vida = E.ResolverLegado({ Hasta = 115, Usada = false }, 100, 0 / 0, 1, pasos({}, {}))
	exigir(vida == 1, `{vida}`)
end)

prueba("legado: la búsqueda sincrónica está acotada por MaxIntentos", function()
	local L = A.Balance.Legado
	local candidatos = G.Anillos(Vector3.zero, Vector3.new(0, 0, -1), L.Distancias, L.Direcciones)
	exigir(L.MaxIntentos >= 1 and L.MaxIntentos <= #candidatos, "dentro de los candidatos")
	-- Peor caso por activación: MaxIntentos raycasts + MaxIntentos LugarSeguro.
	exigir(L.MaxIntentos <= 48, "tope razonable para una búsqueda sin ceder el hilo")
end)

------------------------------------------------------------- cupos

prueba("cupo: no pasa de la tasa ni de la ráfaga", function()
	local c = B.Cupo(5)
	local salieron = 0
	for _ = 1, 100 do
		if B.GastarCupo(c, 0, 10, 5) then
			salieron += 1
		end
	end
	exigir(salieron == 5, `ráfaga inicial {salieron}`)
	salieron = 0
	for i = 1, 1000 do
		if B.GastarCupo(c, i / 1000, 10, 5) then
			salieron += 1
		end
	end
	exigir(salieron >= 9 and salieron <= 11, `un segundo a 10/s: {salieron}`)
	exigir(not B.GastarCupo(B.Cupo(0), 0, 10, 0), "sin ráfaga, nada")
	-- Un reloj que va para atrás no regala fichas ni se las come.
	local atras = B.Cupo(3)
	exigir(B.GastarCupo(atras, 10, 1, 3), "primera")
	exigir(B.GastarCupo(atras, 5, 1, 3), "reloj para atrás: quedan fichas (no se las come)")
	exigir(atras.Fichas == 1, `fichas {atras.Fichas}`)
end)

prueba("carga: 300 flechas guiadas un segundo respetan el cupo de red", function()
	local P = A.Balance.Proyectiles
	local cupo = B.Cupo(P.RafagaRumbos)
	local ultimo = {}
	local eventos = 0
	local dt = 1 / 60
	for frame = 1, 60 do
		local ahora = frame * dt
		for i = 1, 300 do
			if
				ahora - (ultimo[i] or -1) >= P.IntervaloRumbo
				and B.GastarCupo(cupo, ahora, P.RumbosPorSegundo, P.RafagaRumbos)
			then
				ultimo[i] = ahora
				eventos += 1
			end
		end
	end
	-- Sin cupo serían ~3000 (300 flechas × 10 por segundo).
	exigir(eventos <= P.RumbosPorSegundo + P.RafagaRumbos, `{eventos} eventos`)
	exigir(eventos >= P.RumbosPorSegundo * 0.9, "el cupo se usa entero")
end)

prueba("carga: subpasos acotados ante un frame largo y sin túnel por el barrido", function()
	local P = A.Balance.Proyectiles
	exigir(B.Subpasos(1 / 60, P.Subpaso, P.MaxSubpasos) == 1, "frame normal")
	exigir(B.Subpasos(2, P.Subpaso, P.MaxSubpasos) == P.MaxSubpasos, "lag de 2 s: tope")
	exigir(B.Subpasos(2, P.Subpaso, 4) == 4, "tope configurable")
	exigir(B.Subpasos(2, P.Subpaso) == 16, "por defecto 16")
	-- Peor caso por frame: todas las flechas del servidor con el tope.
	local barridos = P.PorServidor * P.MaxSubpasos
	exigir(barridos <= 300 * 16, `{barridos} barridos por frame como mucho`)
	-- Con subpasos más largos el recorrido total es el mismo (el barrido cubre
	-- cada tramo entero): integrar 1 s en 60 o en 4 pasos llega casi al mismo lugar.
	local function recorrer(n)
		local pos, vel = Vector3.zero, Vector3.new(0, 20, -200)
		for _ = 1, n do
			pos, vel = B.Paso(pos, vel, 30, 1 / n)
		end
		return pos
	end
	exigir((recorrer(60) - recorrer(4)).Magnitude < 1, "mismo destino con menos subpasos")
end)

prueba("carga: Dominio con 40 enemigos empuja como mucho MaxEmpujes por pulso", function()
	local D = A.Balance.Dominio
	exigir(D.MaxEmpujes >= 1, "empuja a alguien")
	local pendientes = 40
	local pulsos = 0
	while pendientes > 0 do
		pendientes -= math.min(D.MaxEmpujes, pendientes)
		pulsos += 1
	end
	exigir(pulsos * D.Intervalo <= D.Duracion, `40 enemigos despejados en {pulsos * D.Intervalo} s`)
end)

prueba("carga: Gran Bombardeo acota golpes por oleada y en total", function()
	local h
	for _, x in A.Habilidades do
		if x.Id == "GranBombardeo" then
			h = x
		end
	end
	local Z = h.Zona
	local oleadas = math.floor(Z.Duracion / Z.Intervalo)
	exigir(oleadas == 10, `{oleadas} oleadas`)
	-- 200 enemigos en la zona: como mucho MaxObjetivos por oleada.
	local golpes = oleadas * math.min(200, Z.MaxObjetivos)
	exigir(golpes == 250, `{golpes} golpes en 20 s como mucho`)
	exigir(Z.MaxImpactos >= oleadas, "un enemigo puede recibir todas las oleadas")
end)

------------------------------------------------------------- diagnóstico

prueba("diagnóstico: una línea por ventana, con promedios y máximos, y se reinicia", function()
	local MR = cargar("ReplicatedStorage/Modules/MedidorRendimiento")
	local m = MR.Nuevo(5)
	local lineas = 0
	local ultima
	for frame = 0, 600 do -- 10 s a 60 fps
		MR.Sumar(m, "consultas", 300)
		MR.Maximo(m, "activos", frame % 50)
		local l = MR.Frame(m, frame / 60)
		if l then
			lineas += 1
			ultima = l
		end
	end
	exigir(lineas == 2, `{lineas} líneas en 10 s (una cada 5 s, no una por frame)`)
	exigir(ultima:find("consultas 1.8") ~= nil, ultima) -- 300 por frame × 60 = 18000/s
	exigir(ultima:find("activos máx 49") ~= nil, ultima)
	exigir(next(m.Sumas) == nil and next(m.Maximos) == nil, "se reinicia")
	exigir(MR.Frame(MR.Nuevo(5), 0) == nil, "sin datos ni ventana cumplida: nada")
end)
