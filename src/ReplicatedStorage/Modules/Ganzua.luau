--!strict
-- Ganzua: el minijuego de precisión de UNLOCK y UNTRAP, sin Roblox.
--
-- Un indicador barre una barra de 0 a 1 y vuelve (onda triangular). Hay N
-- clavijas, cada una con una ventana; hay que pulsar cuando el indicador está
-- dentro de la ventana de la clavija que toca, en orden.
--
-- El servidor genera el desafío, lo guarda y le manda al cliente lo necesario
-- para dibujarlo. El cliente devuelve SOLO los instantes en que pulsó (en el
-- reloj del servidor, `Workspace:GetServerTimeNow()`). El servidor recalcula
-- dónde estaba el indicador en cada instante y decide. Nunca se acepta un
-- «acerté» del cliente.
--
-- Límite honesto: la posición del indicador es determinista (el cliente la
-- tiene que dibujar), así que un cliente modificado puede calcular instantes
-- perfectos. Lo que no puede es saltarse la espera real (ningún instante puede
-- estar en el futuro del servidor), reusar un desafío, pulsar más rápido que
-- una persona, ni abrir sin la habilidad, su recarga, su maná y su distancia,
-- que siguen siendo del servidor.

local MecanismosConfig = require(script.Parent.Parent.Configs.MecanismosConfig)

export type Clavija = { Centro: number, Ancho: number }

export type Desafio = {
	Id: string,
	Dificultad: string,
	Inicio: number,
	Vence: number,
	Velocidad: number,
	Fase: number,
	Clavijas: { Clavija },
}

local Ganzua = {}

-- Posición del indicador (0..1) en el instante t.
function Ganzua.Posicion(d: Desafio, t: number): number
	local u = ((t - d.Inicio) * d.Velocidad * 2 + d.Fase) % 2
	return if u <= 1 then u else 2 - u
end

-- Genera un desafío. `aleatorio()` devuelve un número en [0, 1): en el juego
-- es un Random del servidor; en las pruebas, uno con semilla.
function Ganzua.Generar(id: string, dificultad: string, inicio: number, aleatorio: () -> number): Desafio?
	local p = (MecanismosConfig.Ganzua :: any)[dificultad] :: MecanismosConfig.ParametrosGanzua?
	if not p then
		return nil
	end
	local clavijas: { Clavija } = {}
	local margen = p.Ancho / 2 + 0.05
	for i = 1, p.Clavijas do
		clavijas[i] = { Centro = margen + aleatorio() * (1 - 2 * margen), Ancho = p.Ancho }
	end
	return {
		Id = id,
		Dificultad = dificultad,
		Inicio = inicio,
		Vence = inicio + p.Tiempo,
		Velocidad = p.Velocidad,
		Fase = aleatorio() * 2,
		Clavijas = clavijas,
	}
end

local function finito(x: unknown): boolean
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

-- Valida los instantes que mandó el cliente. `recibido` es el reloj del
-- servidor cuando llegó la respuesta. Devuelve (acertó, motivo si no).
--
-- `tiempos` viene de la red: puede ser cualquier cosa, y se trata así.
function Ganzua.Validar(d: Desafio, tiempos: unknown, recibido: number): (boolean, string?)
	local cfg = MecanismosConfig.Desafio
	if recibido > d.Vence + cfg.Tolerancia then
		return false, "Se acabó el tiempo."
	end
	if type(tiempos) ~= "table" then
		return false, "Respuesta inválida."
	end
	local lista = tiempos :: { [any]: any }
	local n = #d.Clavijas
	-- Exactamente n instantes, en un arreglo denso: nada de claves de más.
	local cuenta = 0
	for _ in lista do
		cuenta += 1
	end
	if cuenta ~= n or #lista ~= n then
		return false, "Respuesta inválida."
	end
	local anterior = -math.huge
	for i = 1, n do
		local t = lista[i]
		if not finito(t) then
			return false, "Respuesta inválida."
		end
		local tn = t :: number
		if tn < d.Inicio or tn > d.Vence or tn > recibido + cfg.Tolerancia then
			return false, "Respuesta inválida."
		end
		if tn - anterior < cfg.SeparacionMinima then
			return false, "Demasiado rápido."
		end
		anterior = tn
		local c = d.Clavijas[i]
		if math.abs(Ganzua.Posicion(d, tn) - c.Centro) > c.Ancho / 2 then
			return false, `Fallaste la clavija {i}.`
		end
	end
	return true, nil
end

-- Lo que se le manda al cliente para dibujarlo. No hay nada secreto en el
-- desafío: el secreto es que el servidor lo guarda y lo usa una sola vez.
function Ganzua.Publico(d: Desafio): { [string]: any }
	local clavijas = {}
	for i, c in d.Clavijas do
		clavijas[i] = { Centro = c.Centro, Ancho = c.Ancho }
	end
	return {
		Id = d.Id,
		Inicio = d.Inicio,
		Vence = d.Vence,
		Velocidad = d.Velocidad,
		Fase = d.Fase,
		Clavijas = clavijas,
	}
end

return Ganzua
