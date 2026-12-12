--!strict
-- MedidorRendimiento: contadores para diagnosticar el costo de un sistema,
-- resumidos en UNA línea cada `Ventana` segundos.
--
-- Pensado para el diagnóstico opcional de proyectiles (ProyectilesManager):
-- apagado no hace nada y no escribe registros. Puro y sin reloj propio: quien
-- lo usa pasa la hora, así se prueba. No reemplaza al MicroProfiler de
-- Studio; cuenta cosas (consultas, eventos, segundos de CPU de Luau medidos
-- con os.clock) para comparar antes y después.

local MedidorRendimiento = {}

export type Medidor = {
	Ventana: number,
	Inicio: number?,
	Sumas: { [string]: number },
	Maximos: { [string]: number },
	Frames: number,
}

function MedidorRendimiento.Nuevo(ventana: number): Medidor
	return { Ventana = math.max(0.1, ventana), Inicio = nil, Sumas = {}, Maximos = {}, Frames = 0 }
end

function MedidorRendimiento.Sumar(m: Medidor, clave: string, n: number)
	m.Sumas[clave] = (m.Sumas[clave] or 0) + n
end

function MedidorRendimiento.Maximo(m: Medidor, clave: string, n: number)
	if n > (m.Maximos[clave] or -math.huge) then
		m.Maximos[clave] = n
	end
end

-- Cierra un frame. Si pasó la ventana, devuelve la línea de resumen (con
-- promedios por segundo y máximos) y empieza otra; si no, nil.
function MedidorRendimiento.Frame(m: Medidor, ahora: number): string?
	if not m.Inicio then
		m.Inicio = ahora
	end
	m.Frames += 1
	local transcurrido = ahora - (m.Inicio :: number)
	if transcurrido < m.Ventana then
		return nil
	end
	local partes: { string } = { string.format("%d frames en %.1f s", m.Frames, transcurrido) }
	local claves: { string } = {}
	for k in m.Sumas do
		table.insert(claves, k)
	end
	table.sort(claves)
	for _, k in claves do
		table.insert(partes, string.format("%s %.4g/s", k, m.Sumas[k] / transcurrido))
	end
	claves = {}
	for k in m.Maximos do
		table.insert(claves, k)
	end
	table.sort(claves)
	for _, k in claves do
		table.insert(partes, string.format("%s máx %.4g", k, m.Maximos[k]))
	end
	m.Inicio = ahora
	m.Frames = 0
	table.clear(m.Sumas)
	table.clear(m.Maximos)
	return table.concat(partes, " · ")
end

return MedidorRendimiento
