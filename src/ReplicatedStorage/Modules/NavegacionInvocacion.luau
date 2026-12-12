--!strict
-- NavegacionInvocacion: cómo camina la entidad del Summoner hacia un
-- destino, sin Roblox (puro: lo prueba tests/summoner-navegacion.spec.luau).
-- El servidor (SummonerManager) mira el mundo (¿hay pared en línea recta?,
-- ¿dónde está?) y pide la ruta a PathfindingService; acá se decide QUÉ hacer
-- en cada paso de la IA:
--
--   · camino libre en línea recta → movimiento directo (sin ruta);
--   · bloqueado → ruta de PathfindingService, pedida solo cuando hace falta:
--     un mínimo entre pedidos por entidad, un presupuesto global por segundo
--     y backoff exponencial si falla;
--   · con ruta → seguir sus waypoints; se recalcula si el destino se movió,
--     si la ruta caducó o si la entidad no avanza;
--   · cualquier cambio de objetivo, orden, entidad, generación o instancia
--     cambia la «clave» y cancela la ruta vieja (una ruta que llega tarde con
--     otra clave se descarta);
--   · reubicar junto al dueño es la EXCEPCIÓN: solo después de varios fallos
--     seguidos y bloqueada de verdad (además de la correa, que decide la IA).
--
-- Nunca hay cálculo por cuadro: la IA corre cada 0,25 s y cada pedido pasa
-- por el mínimo por entidad y el presupuesto global.

export type Modo = "Directo" | "Ruta" | "Esperando"

export type Parametros = {
	-- Mínimo entre pedidos de ruta de una misma entidad (s).
	IntervaloMinimo: number,
	-- Backoff tras fallar: base · 2^(fallos-1), con tope (s).
	BackoffBase: number,
	BackoffMaximo: number,
	-- Una ruta vale este tiempo; después se pide otra si sigue bloqueado (s).
	Caducidad: number,
	-- Si el destino se movió más que esto desde que se pidió la ruta, se
	-- recalcula (studs).
	DesvioDestino: number,
	-- Se da por alcanzado un waypoint a esta distancia (studs).
	LlegadaWaypoint: number,
	-- Sin avanzar esto durante `TiempoBloqueo` con ruta → bloqueada.
	AvanceMinimo: number,
	TiempoBloqueo: number,
	-- Fallos seguidos (rutas imposibles o bloqueos) antes de permitir la
	-- reubicación de recuperación.
	FallosParaRecuperar: number,
}

export type Navegacion = {
	Modo: Modo,
	-- Qué se está persiguiendo: generación|orden|objetivo|instancia. Si cambia,
	-- la ruta vieja no sirve.
	Clave: string,
	Waypoints: { Vector3 },
	Indice: number,
	-- A dónde iba la ruta vigente y cuándo se pidió.
	DestinoRuta: Vector3?,
	PedidaEn: number,
	-- Pedido en vuelo (ComputeAsync cede el hilo): su número, para descartar
	-- una respuesta que llegue después de una cancelación.
	PedidoEnVuelo: number?,
	-- Hay un ComputeAsync corriendo para esta entidad (aunque su respuesta ya
	-- no sirva): no se empieza otro sobre la misma Path hasta que termine.
	Calculando: boolean,
	-- Cuándo se hizo el último pedido (el intervalo mínimo no se reinicia
	-- al cambiar de clave: alternar órdenes no fuerza pedidos).
	UltimoPedido: number,
	Pedidos: number,
	-- Próximo momento en que se puede pedir (intervalo mínimo o backoff).
	ProximoPedido: number,
	Fallos: number,
	-- Avance: última posición buena y desde cuándo no se mueve.
	UltimaPosicion: Vector3?,
	QuietaDesde: number?,
}

export type Presupuesto = { PorSegundo: number, Rafaga: number, Fichas: number, Ultimo: number }

export type Accion = "MoverDirecto" | "PedirRuta" | "SeguirRuta" | "Esperar" | "Recuperar"

local Nav = {}

Nav.Defecto = {
	IntervaloMinimo = 1,
	BackoffBase = 1,
	BackoffMaximo = 8,
	Caducidad = 6,
	DesvioDestino = 6,
	LlegadaWaypoint = 3,
	AvanceMinimo = 0.5,
	TiempoBloqueo = 2,
	FallosParaRecuperar = 3,
} :: Parametros

local function finito(v: Vector3?): boolean
	return v ~= nil and v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e6
end

function Nav.Nueva(): Navegacion
	return {
		Modo = "Directo",
		Clave = "",
		Waypoints = {},
		Indice = 1,
		DestinoRuta = nil,
		PedidaEn = -math.huge,
		PedidoEnVuelo = nil,
		Calculando = false,
		UltimoPedido = -math.huge,
		Pedidos = 0,
		ProximoPedido = 0,
		Fallos = 0,
		UltimaPosicion = nil,
		QuietaDesde = nil,
	}
end

-- La clave de lo que se persigue. Cualquier cambio de estas partes cancela
-- la ruta.
function Nav.Clave(generacion: number, orden: string, objetivo: string?, instancia: string?): string
	return `{generacion}|{orden}|{objetivo or "-"}|{instancia or "-"}`
end

-- Tira la ruta (y deja obsoleto el pedido en vuelo). No toca el backoff.
function Nav.Cancelar(n: Navegacion)
	n.Modo = "Directo"
	n.Waypoints = {}
	n.Indice = 1
	n.DestinoRuta = nil
	n.PedidoEnVuelo = nil
	n.QuietaDesde = nil
end

-- Cambió lo que se persigue: la ruta se cancela. El intervalo mínimo y el
-- backoff NO se reinician (revisión del hito K, hallazgo 1): alternar
-- órdenes cada 0,25 s no fuerza un pedido por paso ni le borra los fallos.
-- Devuelve si cambió.
function Nav.CambiarClave(n: Navegacion, clave: string, p: Parametros?): boolean
	if n.Clave == clave then
		return false
	end
	local params = p or Nav.Defecto
	n.Clave = clave
	Nav.Cancelar(n)
	n.ProximoPedido = math.max(n.ProximoPedido, n.UltimoPedido + params.IntervaloMinimo)
	return true
end

------------------------------------------------------------------------
-- Presupuesto global (todas las entidades del servidor)
------------------------------------------------------------------------

function Nav.NuevoPresupuesto(porSegundo: number, rafaga: number): Presupuesto
	return { PorSegundo = porSegundo, Rafaga = rafaga, Fichas = rafaga, Ultimo = 0 }
end

function Nav.Gastar(p: Presupuesto, t: number): boolean
	local dt = math.max(0, t - p.Ultimo)
	p.Ultimo = t
	p.Fichas = math.min(p.Rafaga, p.Fichas + dt * p.PorSegundo)
	if p.Fichas < 1 then
		return false
	end
	p.Fichas -= 1
	return true
end

------------------------------------------------------------------------
-- Decisión de cada paso
------------------------------------------------------------------------

-- ¿La ruta vigente sigue sirviendo para `destino` en `t`?
function Nav.RutaVigente(n: Navegacion, destino: Vector3, t: number, p: Parametros): boolean
	if n.Modo ~= "Ruta" or #n.Waypoints == 0 or n.Indice > #n.Waypoints then
		return false
	end
	local d = n.DestinoRuta
	if not d or (d - destino).Magnitude > p.DesvioDestino then
		return false
	end
	return t - n.PedidaEn <= p.Caducidad
end

-- Qué hacer este paso. `directoLibre`: el servidor comprobó que no hay pared
-- en línea recta hasta `destino`.
function Nav.Decidir(n: Navegacion, destino: Vector3, directoLibre: boolean, t: number, p: Parametros): Accion
	if not finito(destino) then
		return "Esperar"
	end
	if directoLibre then
		-- Camino libre: directo, y lo que hubiera de ruta se descarta.
		if n.Modo ~= "Directo" then
			Nav.Cancelar(n)
		end
		n.Fallos = 0
		return "MoverDirecto"
	end
	if Nav.RutaVigente(n, destino, t, p) then
		return "SeguirRuta"
	end
	if n.PedidoEnVuelo or n.Calculando then
		return "Esperar" -- ya se pidió (o sigue calculando): no se apilan
	end
	-- El intervalo y el backoff valen también para la recuperación: una que
	-- falló no se reintenta en cada paso (hallazgo 5).
	if t < n.ProximoPedido then
		return "Esperar"
	end
	if n.Fallos >= p.FallosParaRecuperar then
		return "Recuperar"
	end
	return "PedirRuta"
end

-- Se va a pedir una ruta (el presupuesto ya alcanzó). Devuelve el número de
-- pedido, que la respuesta tiene que traer de vuelta.
function Nav.Pedir(n: Navegacion, destino: Vector3, t: number, p: Parametros): number
	n.Pedidos += 1
	n.PedidoEnVuelo = n.Pedidos
	n.Calculando = true
	n.UltimoPedido = t
	n.DestinoRuta = destino
	n.ProximoPedido = t + p.IntervaloMinimo
	n.Modo = "Esperando"
	return n.Pedidos
end

-- Terminó el ComputeAsync (sirva o no su respuesta): se puede pedir otro.
function Nav.Termino(n: Navegacion)
	n.Calculando = false
end

-- La recuperación no se pudo hacer (no hay lugar junto al dueño): se
-- espera el backoff máximo antes de volver a intentar.
function Nav.RecuperacionFallida(n: Navegacion, t: number, p: Parametros)
	n.ProximoPedido = t + p.BackoffMaximo
end

-- Llegó la respuesta del pedido `numero`. Si se canceló o hubo otro pedido
-- después, se descarta (false). Si falló, backoff exponencial.
function Nav.Responder(
	n: Navegacion,
	numero: number,
	exito: boolean,
	waypoints: { Vector3 }?,
	t: number,
	p: Parametros
): boolean
	if n.PedidoEnVuelo ~= numero then
		return false -- vieja: la clave cambió o se canceló mientras calculaba
	end
	n.PedidoEnVuelo = nil
	local puntos = waypoints or {}
	if exito and #puntos > 0 then
		n.Modo = "Ruta"
		n.Waypoints = puntos
		n.Indice = 1
		n.PedidaEn = t
		n.QuietaDesde = nil
		return true
	end
	n.Fallos += 1
	n.Modo = "Directo"
	n.Waypoints = {}
	n.DestinoRuta = nil
	local espera = math.min(p.BackoffMaximo, p.BackoffBase * 2 ^ (n.Fallos - 1))
	n.ProximoPedido = t + math.max(espera, p.IntervaloMinimo)
	return true
end

-- El waypoint al que ir ahora, avanzando los que ya se alcanzaron (en planta:
-- la altura no cuenta, la maneja el Humanoid). nil si la ruta terminó.
function Nav.Siguiente(n: Navegacion, posicion: Vector3, p: Parametros): Vector3?
	while n.Indice <= #n.Waypoints do
		local w = n.Waypoints[n.Indice]
		local plano = Vector3.new(w.X - posicion.X, 0, w.Z - posicion.Z)
		if plano.Magnitude > p.LlegadaWaypoint then
			return w
		end
		n.Indice += 1
	end
	return nil
end

-- Avance mientras sigue una ruta: si no se movió lo mínimo durante
-- `TiempoBloqueo`, la ruta está bloqueada (una puerta que se cerró, otro
-- combatiente): se cancela y cuenta como fallo. Devuelve si se bloqueó.
function Nav.Avance(n: Navegacion, posicion: Vector3, t: number, p: Parametros): boolean
	local antes = n.UltimaPosicion
	n.UltimaPosicion = posicion
	if n.Modo ~= "Ruta" then
		n.QuietaDesde = nil
		return false
	end
	if antes and (posicion - antes).Magnitude >= p.AvanceMinimo then
		n.QuietaDesde = nil
		return false
	end
	n.QuietaDesde = n.QuietaDesde or t
	if t - (n.QuietaDesde :: number) >= p.TiempoBloqueo then
		Nav.Cancelar(n)
		n.Fallos += 1
		n.ProximoPedido = t + p.IntervaloMinimo
		return true
	end
	return false
end

-- Después de una recuperación (reubicación) se empieza de cero.
function Nav.Recuperado(n: Navegacion, t: number)
	Nav.Cancelar(n)
	n.Fallos = 0
	n.ProximoPedido = t
	n.UltimaPosicion = nil
end

return Nav
