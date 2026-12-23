--!strict
-- ControlCaos: decisiones PURAS de la inversión de controles del Caos
-- Absoluto del Juglar (BARDO_028, hito K.3). La usa BardoBufonUI; la prueban
-- tests/bardo-caos-controles.spec.luau.
--
-- Quién está afectado y hasta cuándo lo decide el SERVIDOR (atributo
-- `CaosBardoHasta` del personaje, en hora del servidor). El cliente solo
-- invierte su propio vector de movimiento mientras ese estado siga vigente.
-- El servidor no puede verificar qué tecla apretó el jugador: un cliente
-- modificado podría no invertir; por eso las penalizaciones de combate
-- (lentitud, defensa, daño) siguen siendo del servidor.

local ControlCaos = {}

-- Tope defensivo: una marca más lejana que esto se ignora (un atributo
-- corrupto no puede dejar los controles invertidos para siempre). Cada pulso
-- del Caos renueva 1,5 s; 10 s cubre la zona de 8 s con margen.
ControlCaos.MaximoRestante = 10

-- ¿Está vigente la inversión? Solo con un número finito, en el futuro y no
-- más lejos que el tope.
function ControlCaos.Activo(hasta: unknown, ahora: number): boolean
	if typeof(hasta) ~= "number" then
		return false
	end
	if hasta ~= hasta or hasta == math.huge or ahora ~= ahora then
		return false
	end
	return hasta > ahora and hasta - ahora <= ControlCaos.MaximoRestante
end

-- Qué hacer al pasar de un estado al otro: "Activar", "Restaurar" o nil.
function ControlCaos.Transicion(antes: boolean, ahora: boolean): string?
	if ahora and not antes then
		return "Activar"
	elseif antes and not ahora then
		return "Restaurar"
	end
	return nil
end

-- El vector de movimiento invertido: adelante ↔ atrás e izquierda ↔ derecha
-- (relativo a la cámara, como lo entrega el ControlModule). La componente
-- vertical no se toca (nadar, escaleras) y el largo se conserva.
function ControlCaos.InvertirVector(v: Vector3): Vector3
	return Vector3.new(-v.X, v.Y, -v.Z)
end

return ControlCaos
