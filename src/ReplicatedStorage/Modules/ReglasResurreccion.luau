--!strict
-- ReglasResurreccion: las reglas puras de las caídas y las resurrecciones
-- (Systems/Combate/Resurrecciones, docs/paladin.md §7). Las usan el Paladín
-- (PALADIN_013, PALADIN_026) y el desfibrilador del Chatarrero.
--
-- Una caída tiene un DeathId único (lo genera el servidor al morir) y pasa por
-- Caido → Reservado → Reviviendo → Consumida, o Invalida (reapareció solo,
-- salió, volvió a morir, venció). Solo una reserva vigente por caída, con
-- token y vencimiento: dos reanimadores nunca reviven la misma muerte.

local ReglasResurreccion = {}

export type EstadoCaida = "Caido" | "Reservado" | "Reviviendo" | "Consumida" | "Invalida"

export type Caida = {
	DeathId: string,
	Jugador: any,
	Posicion: Vector3,
	Hora: number,
	Instancia: string?,
	Estado: EstadoCaida,
	Token: string?,
	ReservaHasta: number,
	-- Cuándo se tomó la reserva vigente: solo una reserva tomada con la
	-- ventana abierta puede terminar durante la espera acotada posterior
	-- (ReglasVida.LimiteReserva).
	ReservadaEn: number,
	Ejecutor: any?,
	-- Segundos extra de ventana (Guardia de los Caídos).
	VentanaExtra: number,
	-- Reservas tomadas sobre esta muerte (tope: nadie la retiene para siempre
	-- empezando y cortando casteos).
	Reservas: number,
	-- La vida que murió: su generación y su personaje (una operación de otra
	-- vida no puede tocar esta muerte).
	Generacion: number,
	Personaje: any,
}

-- Lo que el servidor sabe del caído y del reanimador en este momento.
export type Contexto = {
	Conectado: boolean,
	Vivo: boolean, -- el caído ya tiene un personaje vivo
	MismaInstancia: boolean,
	Distancia: number, -- del reanimador (o del centro) a donde cayó
	Radio: number,
	Permitido: boolean, -- Party, bando/PvP, reglas del encuentro
}

function ReglasResurreccion.Nueva(
	deathId: string,
	jugador: any,
	posicion: Vector3,
	hora: number,
	instancia: string?
): Caida
	return {
		DeathId = deathId,
		Jugador = jugador,
		Posicion = posicion,
		Hora = hora,
		Instancia = instancia,
		Estado = "Caido",
		Token = nil,
		ReservaHasta = 0,
		ReservadaEn = 0,
		Ejecutor = nil,
		VentanaExtra = 0,
		Reservas = 0,
		Generacion = 0,
		Personaje = nil,
	}
end

local function reservaVigente(c: Caida, ahora: number): boolean
	return (c.Estado == "Reservado" and c.ReservaHasta > ahora) or c.Estado == "Reviviendo"
end

-- nil = se puede resucitar; si no, el motivo para el jugador.
function ReglasResurreccion.Elegible(c: Caida, ahora: number, ventana: number, ctx: Contexto): string?
	if c.Estado == "Consumida" or c.Estado == "Invalida" then
		return "Ya no hay nadie caído ahí."
	end
	if reservaVigente(c, ahora) then
		return "Otro ya lo está resucitando."
	end
	if not ctx.Conectado then
		return "Se desconectó."
	end
	if ctx.Vivo then
		return "Ya está vivo."
	end
	if ahora - c.Hora > ventana + math.max(0, c.VentanaExtra) then
		return "Pasó demasiado tiempo desde que cayó."
	end
	if not ctx.MismaInstancia then
		return "Cayó en otra instancia."
	end
	if ctx.Distancia ~= ctx.Distancia or ctx.Distancia > ctx.Radio then
		return "Está demasiado lejos."
	end
	if not ctx.Permitido then
		return "No lo podés resucitar."
	end
	return nil
end

-- Reserva la caída para un reanimador. Una reserva vencida se puede pisar.
-- `maximo`: cuántas reservas admite una muerte (nil = sin tope).
function ReglasResurreccion.Reservar(
	c: Caida,
	token: string,
	ejecutor: any,
	ahora: number,
	ttl: number,
	maximo: number?
): boolean
	if #token < 8 then
		return false
	end
	if maximo and c.Reservas >= maximo then
		return false
	end
	if c.Estado == "Reservado" and c.ReservaHasta <= ahora then
		c.Estado = "Caido"
	end
	if c.Estado ~= "Caido" then
		return false
	end
	c.Estado = "Reservado"
	c.Reservas += 1
	c.Token = token
	c.Ejecutor = ejecutor
	c.ReservaHasta = ahora + math.max(0.5, ttl)
	c.ReservadaEn = ahora
	return true
end

-- Suelta una reserva (cancelación): solo con su token.
function ReglasResurreccion.Liberar(c: Caida, token: string?)
	if c.Estado == "Reservado" and token ~= nil and c.Token == token then
		c.Estado = "Caido"
		c.Token = nil
		c.Ejecutor = nil
		c.ReservaHasta = 0
		c.ReservadaEn = 0
	end
end

-- Cancela la reserva vigente sin token (lo decide el servidor: mazmorra
-- derrotada, reanimador que ya no puede terminar). La caída sigue siendo la
-- misma (mismo DeathId) y vuelve a Caido. Devuelve el token y el ejecutor
-- que tenía, para avisarle; nil si no había reserva (una caída Reviviendo,
-- Consumida o Invalida no se toca).
function ReglasResurreccion.Cancelar(c: Caida): (string?, any?)
	if c.Estado ~= "Reservado" then
		return nil, nil
	end
	local token, ejecutor = c.Token, c.Ejecutor
	c.Estado = "Caido"
	c.Token = nil
	c.Ejecutor = nil
	c.ReservaHasta = 0
	c.ReservadaEn = 0
	return token, ejecutor
end

-- Pasa a Reviviendo: solo quien tiene la reserva vigente. Una vez.
function ReglasResurreccion.Iniciar(c: Caida, token: string, ahora: number): boolean
	if c.Estado ~= "Reservado" or c.Token ~= token or c.ReservaHasta <= ahora then
		return false
	end
	c.Estado = "Reviviendo"
	return true
end

-- Consumida e Invalida son terminales: nada las saca de ahí (una caída
-- resucitada jamás vuelve a estar disponible ni cambia de resultado).
function ReglasResurreccion.Consumir(c: Caida)
	if c.Estado == "Invalida" or c.Estado == "Consumida" then
		return
	end
	c.Estado = "Consumida"
	c.Token = nil
end

function ReglasResurreccion.Invalidar(c: Caida)
	if c.Estado == "Consumida" then
		return
	end
	c.Estado = "Invalida"
	c.Token = nil
end

-- Fracción de vida con que vuelve: base + por carga de Fe, con tope.
function ReglasResurreccion.VidaAlVolver(base: number, porFe: number, fe: number, maximo: number): number
	local f = if fe == fe then math.max(0, math.floor(fe)) else 0
	return math.clamp(base + porFe * f, 0.05, math.clamp(maximo, 0.05, 1))
end

return ReglasResurreccion
