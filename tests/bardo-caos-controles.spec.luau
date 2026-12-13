--!nocheck
-- Hito K.3: inversión de controles del Caos Absoluto (BARDO_028).
-- Pruebas PURAS de ControlCaos (decisión del cliente) con reloj simulado.
-- Lo que necesita Roblox Studio (que el ControlModule invierta de verdad en
-- teclado, mando y táctil) está en docs/bardo-bufon.md §8 y NO se ejecutó.

local C = cargar("ReplicatedStorage/Modules/ControlCaos")
local B = cargar("ReplicatedStorage/Configs/BardoBufonConfig")

-- Simula el cliente: estado "invertido" y la acción de cada cuadro.
local function cliente()
	local s = { Invertido = false, Acciones = {} }
	function s.Cuadro(hasta, t)
		local activo = C.Activo(hasta, t)
		local a = C.Transicion(s.Invertido, activo)
		if a then
			table.insert(s.Acciones, a)
		end
		s.Invertido = activo
		return activo
	end
	return s
end

prueba("caos K.3: inicio — con la marca del servidor vigente se invierte", function()
	local s = cliente()
	exigir(not s.Cuadro(nil, 0), "sin marca, normal")
	exigir(s.Cuadro(1.5, 0), "marca vigente: invertido")
	exigir(s.Acciones[1] == "Activar", "una activación")
end)

prueba("caos K.3: expiración — se restaura en el cuadro en que vence", function()
	local s = cliente()
	s.Cuadro(1.5, 0)
	exigir(s.Cuadro(1.5, 1.49), "sigue")
	exigir(not s.Cuadro(1.5, 1.5), "a la hora exacta, normal")
	exigir(s.Acciones[2] == "Restaurar" and #s.Acciones == 2, "una restauración")
end)

prueba("caos K.3: reaplicación — cada pulso renueva sin activar dos veces", function()
	local s = cliente()
	for pulso = 0, 7 do
		exigir(s.Cuadro(pulso + 1.5, pulso), `pulso {pulso}`)
		exigir(s.Cuadro(pulso + 1.5, pulso + 0.99), "entre pulsos sigue")
	end
	exigir(#s.Acciones == 1, "una sola activación en toda la zona")
	exigir(not s.Cuadro(8.5, 8.5), "termina con el último pulso")
end)

prueba("caos K.3: muerte o cambio de personaje — sin marca, se restaura", function()
	local s = cliente()
	s.Cuadro(1.5, 0)
	exigir(not s.Cuadro(nil, 0.2), "personaje nuevo: sin atributo")
	exigir(s.Acciones[#s.Acciones] == "Restaurar", "restaura")
	exigir(not s.Cuadro(nil, 0.3), "y no vuelve")
end)

prueba("caos K.3: inmunidad — si el servidor no marca, no hay nada que invertir", function()
	local s = cliente()
	for t = 0, 8 do
		exigir(not s.Cuadro(nil, t), "inmune: el servidor no escribe el atributo")
	end
	exigir(#s.Acciones == 0, "nunca se activó")
end)

prueba("caos K.3: latencia — se cuenta con la hora del servidor", function()
	-- El cliente compara la marca con GetServerTimeNow: una marca que llega
	-- tarde dura lo que le queda, no 1,5 s desde que llegó.
	exigir(C.Activo(101.5, 101.2), "llega con 300 ms: quedan 0,3 s")
	exigir(not C.Activo(101.5, 101.6), "llega vencida: nada")
end)

prueba("caos K.3: el cliente no puede prolongarlo ni una marca corrupta lo eterniza", function()
	exigir(not C.Activo(1e9, 0), "una marca lejanísima se ignora")
	exigir(not C.Activo(0 / 0, 0) and not C.Activo(math.huge, 0), "NaN e infinito")
	exigir(not C.Activo("5", 0) and not C.Activo(true, 0) and not C.Activo({}, 0), "tipos falsos")
	exigir(C.MaximoRestante >= B.Balance.Caos.Persistencia, "el tope cubre la persistencia")
	exigir(C.MaximoRestante < 60, "y es corto")
end)

prueba("caos K.3: el vector se invierte en el plano y conserva largo y vertical", function()
	local v = C.InvertirVector(Vector3.new(1, 0.5, -1))
	exigir(v.X == -1 and v.Y == 0.5 and v.Z == 1, "adelante↔atrás, izquierda↔derecha")
	local z = C.InvertirVector(Vector3.new(0, 0, 0))
	exigir(z.X == 0 and z.Z == 0, "quieto sigue quieto (chat, menús)")
end)

prueba("caos K.3: se mantiene lo intacto — 25 studs, 8 s, 1200 s y presupuesto", function()
	local h = B.Habilidades[28]
	exigir(h.Radio == 25 and h.Cooldown == 1200 and h.RecargaExacta, "radio y recarga")
	exigir(B.Fichas.CaosAbsolutoJuglar.Debuff.Duracion == 8, "8 s")
	exigir(B.Balance.Caos.MaxObjetivos == 10, "presupuesto")
end)
