--!nocheck
-- ReglasGeometria: la matemática del Geómetra (polígonos en XZ, contención,
-- ciclos, paralelas, cruces, runas y estados). Pura: sin Roblox.

local R = cargar("ReplicatedStorage/Modules/ReglasGeometria")
local B = cargar("ReplicatedStorage/Configs/GeometraBalanceConfig")
local TOL = B.Geometria

local function v(x, z, y)
	return Vector3.new(x, y or 0, z)
end

local TRI = { v(0, 0), v(10, 0), v(5, 8) }
local CUAD = { v(0, 0), v(10, 0), v(10, 10), v(0, 10) }
local HEX = R.PoligonoRegular(v(0, 0), 8, 6, 0)

prueba("geometría: triángulo, cuadrilátero y hexágono válidos", function()
	exigir(R.ValidarPoligono(TRI, TOL, false) == nil, R.ValidarPoligono(TRI, TOL, false))
	exigir(R.ValidarPoligono(CUAD, TOL, false) == nil, R.ValidarPoligono(CUAD, TOL, false))
	exigir(R.ValidarPoligono(HEX, TOL, true) == nil, R.ValidarPoligono(HEX, TOL, true))
	exigir(math.abs(R.Area(CUAD) - 100) < 1e-6, "área del cuadrado")
	exigir(math.abs(R.Area(TRI) - 40) < 1e-6, "área del triángulo")
	-- Área de un hexágono regular: 3√3/2 · r²
	exigir(math.abs(R.Area(HEX) - 3 * math.sqrt(3) / 2 * 64) < 1e-3, "área del hexágono")
end)

prueba("geometría: cantidad de vértices", function()
	exigir(R.ValidarPoligono({ v(0, 0), v(10, 0) }, TOL, false) ~= nil, "aceptó 2 vértices")
	exigir(R.ValidarPoligono(R.PoligonoRegular(v(0, 0), 8, 5, 0), TOL, false) ~= nil, "aceptó un pentágono")
end)

prueba("geometría: vértices repetidos, aristas degeneradas y área cero", function()
	exigir(R.ValidarPoligono({ v(0, 0), v(0, 0), v(5, 8) }, TOL, false) ~= nil, "vértices repetidos")
	exigir(R.ValidarPoligono({ v(0, 0), v(1, 0), v(5, 8) }, TOL, false) ~= nil, "arista de 1 stud")
	-- Tres alineados (área cero).
	exigir(R.ValidarPoligono({ v(0, 0), v(10, 0), v(20, 0) }, TOL, false) ~= nil, "área cero")
	-- Cuadrilátero con un vértice sobre la recta de sus vecinos.
	local m = R.ValidarPoligono({ v(0, 0), v(10, 0), v(20, 0), v(10, 10) }, TOL, false)
	exigir(m ~= nil, "tres vértices alineados")
end)

prueba("geometría: área mínima (lados válidos, figura chica)", function()
	-- Lados de 3+ studs y ángulos sanos, pero 4,5 studs² < AreaMin (12).
	local chica = { v(0, 0), v(3, 0), v(1.5, 3) }
	exigir(R.Area(chica) < TOL.AreaMin, "la prueba no está midiendo lo que cree")
	exigir(
		R.ValidarPoligono(chica, TOL, false) == "La figura es demasiado chica.",
		tostring(R.ValidarPoligono(chica, TOL, false))
	)
end)

prueba("geometría: área máxima y aristas demasiado largas", function()
	local grande = { v(0, 0), v(39, 0), v(39, 39), v(0, 39) }
	exigir(R.ValidarPoligono(grande, TOL, false) ~= nil, "aceptó un área de 1521 > máximo")
	local larga = { v(0, 0), v(45, 0), v(20, 10) }
	exigir(R.ValidarPoligono(larga, TOL, false) ~= nil, "aceptó una arista de 45")
end)

prueba("geometría: aristas cruzadas (moño) y figura cóncava", function()
	local mono = { v(0, 0), v(10, 10), v(10, 0), v(0, 10) }
	exigir(R.ValidarPoligono(mono, TOL, false) == "Las aristas se cruzan.", R.ValidarPoligono(mono, TOL, false))
	local concavo = { v(0, 0), v(10, 0), v(5, 3), v(5, 10) }
	exigir(R.ValidarPoligono(concavo, TOL, false) == nil, "rechazó una cóncava permitida")
	exigir(R.ValidarPoligono(concavo, TOL, true) ~= nil, "aceptó una cóncava donde se exige convexa")
	exigir(R.EsConvexo(CUAD, TOL.Epsilon) and not R.EsConvexo(concavo, TOL.Epsilon), "convexidad")
end)

prueba("geometría: vértices a distintas alturas no forman figura", function()
	local torcido = { v(0, 0, 0), v(10, 0, 0), v(5, 8, 9) }
	exigir(R.ValidarPoligono(torcido, TOL, false) == "Los vértices no están en el mismo plano.", "desnivel")
	local leve = { v(0, 0, 0), v(10, 0, 2), v(5, 8, 1) }
	exigir(R.ValidarPoligono(leve, TOL, false) == nil, "un desnivel chico tendría que pasar")
end)

prueba("geometría: entrada hostil (NaN, infinitos, enormes)", function()
	local nan = 0 / 0
	exigir(not R.PuntoValido(Vector3.new(nan, 0, 0), 1e4), "NaN")
	exigir(not R.PuntoValido(Vector3.new(math.huge, 0, 0), 1e4), "infinito")
	exigir(not R.PuntoValido(Vector3.new(0, 0, 5e4), 1e4), "enorme")
	exigir(not R.PuntoValido("hola", 1e4), "no es un vector")
	exigir(R.PuntoValido(Vector3.new(10, 5, -3), 1e4), "uno común")
	exigir(R.ValidarPoligono({ v(0, 0), v(10, 0), Vector3.new(nan, 0, 5) }, TOL, false) ~= nil, "vértice NaN")
	exigir(not R.Contiene(CUAD, Vector3.new(nan, 0, nan), 8), "contener NaN")
end)

prueba("geometría: contención real en el polígono (no una caja)", function()
	exigir(R.Contiene(CUAD, v(5, 5), 8), "centro del cuadrado")
	exigir(not R.Contiene(CUAD, v(15, 5), 8), "afuera")
	-- Dentro de la caja del triángulo pero fuera del triángulo.
	exigir(not R.Contiene(TRI, v(1, 7), 8), "esquina de la caja")
	exigir(R.Contiene(TRI, v(5, 3), 8), "adentro del triángulo")
	-- Cóncavo: la muesca no está adentro.
	local concavo = { v(0, 0), v(10, 0), v(5, 3), v(5, 10) }
	exigir(not R.Contiene(concavo, v(8, 4), 8), "la muesca de una cóncava")
	-- Altura: muy arriba no está «dentro».
	exigir(not R.Contiene(CUAD, v(5, 5, 20), 8), "20 studs arriba")
end)

prueba("geometría: polígono regular de la construcción rápida", function()
	for _, n in { 3, 4, 6 } do
		local pts = R.PoligonoRegular(v(100, 50), 7, n, 30)
		exigir(#pts == n, "cantidad")
		for _, p in pts do
			exigir(math.abs(R.Largo(p, v(100, 50)) - 7) < 1e-6, "radio")
		end
		exigir(R.ValidarPoligono(pts, TOL, true) == nil, `regular de {n}`)
	end
end)

prueba("geometría: ciclos al conectar (3, 4 y 6) y sin falsos ciclos", function()
	-- a-b, b-c: conectar c-a cierra un triángulo.
	local ady = { a = { "b" }, b = { "a", "c" }, c = { "b" } }
	local ciclo = R.BuscarCiclo(ady, "c", "a", { 3, 4, 6 })
	exigir(ciclo and #ciclo == 3, "triángulo")
	-- Cadena de 4: a-b-c-d, conectar d-a.
	local ady4 = { a = { "b" }, b = { "a", "c" }, c = { "b", "d" }, d = { "c" } }
	local c4 = R.BuscarCiclo(ady4, "d", "a", { 3, 4, 6 })
	exigir(c4 and #c4 == 4, "cuadrilátero")
	-- Cadena de 5: no forma 3, 4 ni 6.
	local ady5 = { a = { "b" }, b = { "a", "c" }, c = { "b", "d" }, d = { "c", "e" }, e = { "d" } }
	exigir(R.BuscarCiclo(ady5, "e", "a", { 3, 4, 6 }) == nil, "un pentágono no es figura")
	-- Hexágono.
	local ady6 = {
		a = { "b" },
		b = { "a", "c" },
		c = { "b", "d" },
		d = { "c", "e" },
		e = { "d", "f" },
		f = { "e" },
	}
	local c6 = R.BuscarCiclo(ady6, "f", "a", { 3, 4, 6 })
	exigir(c6 and #c6 == 6, "hexágono")
	-- El orden es de recorrido: cada par consecutivo está conectado.
	exigir(c6[1] == "f" and c6[2] == "a", "orden")
	-- Sin camino: nada.
	exigir(R.BuscarCiclo({ a = {}, b = {} }, "a", "b", { 3, 4, 6 }) == nil, "sin camino")
	exigir(R.ClaveCiclo({ "c", "a", "b" }) == R.ClaveCiclo({ "b", "c", "a" }), "clave")
end)

prueba("geometría: paralelas con tolerancia", function()
	local quad = R.Paralelas(v(0, 0), v(12, 0), v(0, 8), v(12, 8), 8, 4, 20, 4)
	exigir(quad and #quad == 4, "paralelas exactas")
	exigir(R.ValidarPoligono(quad, TOL, true) == nil, "el campo es un cuadrilátero válido")
	-- Invertidas (b va al revés): también.
	exigir(R.Paralelas(v(0, 0), v(12, 0), v(12, 8), v(0, 8), 8, 4, 20, 4) ~= nil, "orientación opuesta")
	-- 5° de diferencia: pasa; 20°: no.
	local z = 12 * math.tan(math.rad(5))
	exigir(R.Paralelas(v(0, 0), v(12, 0), v(0, 8), v(12, 8 + z), 8, 4, 20, 4) ~= nil, "5°")
	local z2 = 12 * math.tan(math.rad(20))
	local _, m = R.Paralelas(v(0, 0), v(12, 0), v(0, 8), v(12, 8 + z2), 8, 4, 20, 4)
	exigir(m == "Las aristas no son paralelas.", "20°")
	local _, m2 = R.Paralelas(v(0, 0), v(12, 0), v(0, 2), v(12, 2), 8, 4, 20, 4)
	exigir(m2 == "Las paralelas están demasiado juntas.", "separación")
	local _, m3 = R.Paralelas(v(0, 0), v(12, 0), v(30, 8), v(42, 8), 8, 4, 20, 4)
	exigir(m3 == "Las paralelas no se enfrentan.", "solape")
end)

prueba("geometría: cruce propio de dos segmentos", function()
	local p = R.Interseccion(v(0, 0), v(10, 10), v(0, 10), v(10, 0), 1e-6)
	exigir(p and math.abs(p.X - 5) < 1e-6 and math.abs(p.Z - 5) < 1e-6, "cruce en (5,5)")
	exigir(R.Interseccion(v(0, 0), v(10, 0), v(0, 5), v(10, 5), 1e-6) == nil, "paralelos")
	exigir(R.Interseccion(v(0, 0), v(10, 0), v(10, 0), v(10, 10), 1e-6) == nil, "extremo compartido")
	exigir(R.Interseccion(v(0, 0), v(4, 4), v(6, 0), v(10, -4), 1e-6) == nil, "no se tocan")
end)

prueba("runas: el modo sale del arma (y no de cualquier cosa)", function()
	exigir(R.ModoDeArma(false, nil, false) == "PHYSICAL", "sin arma")
	exigir(R.ModoDeArma(true, "Espada", false) == "PHYSICAL", "espada")
	exigir(R.ModoDeArma(true, "Daga", false) == "PHYSICAL", "daga")
	exigir(R.ModoDeArma(true, "Baculo", false) == "MAGICAL", "báculo")
	exigir(R.ModoDeArma(true, "Arco", false) == nil, "arco no sirve")
	exigir(R.ModoDeArma(true, "Escudo", false) == nil, "escudo en la mano principal")
	exigir(R.ModoDeArma(true, "Baculo", true) == nil, "báculo roto")
	exigir(R.ModoDeArma(true, nil, false) == nil, "un ítem que no es arma")
	exigir(R.Escala("PHYSICAL") == "Ataque" and R.Escala("MAGICAL") == "Poder", "escala")
	exigir(R.Escuela("PHYSICAL") == "Fisico" and R.Escuela("MAGICAL") == "Magico", "escuela")
end)

prueba("estados: transiciones explícitas de nodos y figuras", function()
	exigir(R.TransicionNodo("Colocandose", "Activo"), "colocar")
	exigir(R.TransicionNodo("Activo", "Conectado"), "conectar")
	exigir(R.TransicionNodo("Conectado", "Consumido"), "consumir")
	exigir(not R.TransicionNodo("Consumido", "Activo"), "un consumido no revive")
	exigir(not R.TransicionNodo("Expirado", "Conectado"), "un expirado no se conecta")
	exigir(not R.TransicionNodo("Destruido", "Activo"), "un destruido no vuelve")
	exigir(R.TransicionFigura("Valida", "EnUso") and R.TransicionFigura("EnUso", "Consumida"), "usar y consumir")
	exigir(
		R.TransicionFigura("Valida", "Suspendida") and R.TransicionFigura("Suspendida", "Valida"),
		"deformar y restaurar"
	)
	exigir(not R.TransicionFigura("Consumida", "Valida"), "una consumida no vuelve")
	exigir(not R.TransicionFigura("Suspendida", "Consumida"), "una deformada no se consume")
end)

prueba("nodos móviles: el paso respeta la velocidad máxima", function()
	local p = R.PasoMovil(v(0, 0), v(100, 0), 16, 0.2)
	exigir(math.abs(R.Largo(p, v(0, 0)) - 3.2) < 1e-6, "3.2 studs en 0.2 s a 16/s")
	exigir(R.PasoMovil(v(0, 0), v(1, 0), 16, 0.2) == v(1, 0), "llega si está cerca")
	exigir(R.PasoMovil(v(0, 0), v(100, 0), 16, -1) == v(0, 0), "dt negativo no mueve")
end)
