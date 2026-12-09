--!nocheck
-- Gracia anclada del anti-cheat (Modules/Ancla): durante la ventana de un
-- desplazamiento decidido por el servidor, el jugador solo puede estar a lo
-- que se camina desde el destino. La usan la Voltereta y el Retroceso del
-- Arquero y el Paso Sombra y la Cadena del Asesino.

local A = cargar("ReplicatedStorage/Modules/Ancla")
local G = cargar("ReplicatedStorage/Configs/GameConfig").AntiCheat

local TOL, MULT, VEL = G.ToleranciaFijaStuds, G.MultiplicadorTolerancia, 16
local DESTINO = Vector3.new(100, 5, 100)

prueba("ancla: quedarse en el destino o caminar desde ahí está bien", function()
	local a = A.Nueva(DESTINO, 10, 1)
	exigir(A.Revisar(a, DESTINO, 10, VEL, TOL, MULT) == "Dentro", "en el destino")
	exigir(A.Revisar(a, DESTINO + Vector3.new(5, 0, 0), 10.1, VEL, TOL, MULT) == "Dentro", "unos pasos")
	exigir(A.Revisar(a, DESTINO + Vector3.new(15, 0, 0), 10.5, VEL, TOL, MULT) == "Dentro", "medio segundo caminando")
end)

prueba("ancla: durante la gracia no se puede aparecer en otro punto del mapa", function()
	local a = A.Nueva(DESTINO, 10, 1)
	exigir(A.Revisar(a, Vector3.new(0, 5, 0), 10.2, VEL, TOL, MULT) == "Fuera", "a 140 studs en 0,2 s")
	exigir(
		A.Revisar(a, DESTINO + Vector3.new(0, 0, 30), 10.1, VEL, TOL, MULT) == "Fuera",
		"30 studs detrás de una pared"
	)
	exigir(A.Revisar(a, Vector3.new(0 / 0, 0, 0), 10.1, VEL, TOL, MULT) == "Fuera", "posición NaN")
	exigir(A.Revisar(a, Vector3.new(math.huge, 0, 0), 10.1, VEL, TOL, MULT) == "Fuera", "posición infinita")
end)

prueba("ancla: al vencer deja de aplicar (vuelven los chequeos comunes)", function()
	local a = A.Nueva(DESTINO, 10, 1)
	exigir(A.Revisar(a, Vector3.new(0, 0, 0), 11, VEL, TOL, MULT) == "Vencida", "a 1 s exacto")
	exigir(A.Revisar(nil, Vector3.new(0, 0, 0), 11, VEL, TOL, MULT) == "Vencida", "sin ancla")
end)

prueba("ancla: desplazamientos seguidos reemplazan el ancla anterior", function()
	local primera = A.Nueva(DESTINO, 10, 1)
	local segunda = A.Nueva(DESTINO + Vector3.new(12, 0, 0), 10.4, 1) -- segundo salto de la cadena
	exigir(A.Revisar(segunda, DESTINO + Vector3.new(12, 0, 0), 10.4, VEL, TOL, MULT) == "Dentro", "en el nuevo destino")
	exigir(A.Revisar(primera, DESTINO + Vector3.new(12, 0, 0), 10.4, VEL, TOL, MULT) == "Dentro", "y cerca del viejo")
	exigir(
		A.Revisar(segunda, DESTINO - Vector3.new(30, 0, 0), 10.5, VEL, TOL, MULT) == "Fuera",
		"pero no lejos del nuevo"
	)
end)

prueba("ancla: lo permitido crece con el tiempo y con la velocidad (montura)", function()
	local a = A.Nueva(DESTINO, 0, 2)
	exigir(A.Permitido(a, 0, VEL, TOL, MULT) == TOL, "al instante, la tolerancia fija")
	exigir(A.Permitido(a, 1, 28, TOL, MULT) > A.Permitido(a, 1, VEL, TOL, MULT), "montado camina más")
	exigir(A.Permitido(a, -5, VEL, TOL, MULT) == TOL, "tiempo hacia atrás no da margen negativo")
	exigir(A.Permitido(a, 1, -50, TOL, MULT) == TOL, "velocidad negativa no da margen")
end)

prueba("ancla: montar o desmontar ancla en el lugar (no abre una ventana de teletransporte)", function()
	-- AntiCheat.GraciaEnSitio: sin ancla vigente, ancla donde está el jugador.
	local aqui = Vector3.new(20, 3, -40)
	local a = A.Nueva(aqui, 5, 1)
	exigir(A.Revisar(a, aqui + Vector3.new(0, 2, 0), 5.1, 24, TOL, MULT) == "Dentro", "la altura de la montura entra")
	exigir(
		A.Revisar(a, aqui + Vector3.new(0, 0, 60), 5.2, 24, TOL, MULT) == "Fuera",
		"aparecer 60 studs más allá, no"
	)
end)
