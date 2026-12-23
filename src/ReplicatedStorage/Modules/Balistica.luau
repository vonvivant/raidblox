--!strict
-- Balistica: la física de un proyectil con gravedad, sin Roblox.
--
-- Lo usa el servidor (ProyectilesManager) para simular y el cliente para
-- dibujar la misma parábola. Es puro: recibe números y vectores y devuelve
-- números y vectores, así que se prueba sin Studio (tests/balistica.spec).
--
-- Convención: la gravedad es un escalar positivo que tira hacia -Y.

local Balistica = {}

local ABAJO = Vector3.new(0, -1, 0)

-- ¿Es un número de verdad? (ni NaN ni infinito)
function Balistica.NumeroFinito(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

function Balistica.Finito(v: Vector3): boolean
	return Balistica.NumeroFinito(v.X) and Balistica.NumeroFinito(v.Y) and Balistica.NumeroFinito(v.Z)
end

-- Posición y velocidad a los `t` segundos de salir desde `origen` con
-- velocidad `v0` (cinemática exacta, sin error de integración).
function Balistica.Posicion(origen: Vector3, v0: Vector3, gravedad: number, t: number): Vector3
	return origen + v0 * t + ABAJO * (0.5 * gravedad * t * t)
end

function Balistica.Velocidad(v0: Vector3, gravedad: number, t: number): Vector3
	return v0 + ABAJO * (gravedad * t)
end

-- Un paso de simulación de `dt` segundos: (posición nueva, velocidad nueva).
function Balistica.Paso(pos: Vector3, vel: Vector3, gravedad: number, dt: number): (Vector3, Vector3)
	return pos + vel * dt + ABAJO * (0.5 * gravedad * dt * dt), vel + ABAJO * (gravedad * dt)
end

-- Cuántos subpasos hacen falta para que ninguno dure más que `subpaso`.
-- Subpasos de un frame, como mucho `maximo` (16 si no se dice). Con un frame
-- largo (lag) el subpaso crece pero no hay túnel: el barrido contra paredes
-- y personajes cubre el tramo entero de cada subpaso.
function Balistica.Subpasos(dt: number, subpaso: number, maximo: number?): number
	if not Balistica.NumeroFinito(dt) or dt <= 0 or subpaso <= 0 then
		return 0
	end
	return math.clamp(math.ceil(dt / subpaso - 1e-9), 1, math.max(1, maximo or 16))
end

-- Cupo de eventos (cubeta de fichas): `tasa` por segundo, hasta `rafaga`
-- acumuladas. Devuelve true y gasta una ficha si hay. Para limitar el
-- tráfico de red (trayectorias de flechas guiadas) sin depender del reloj
-- del cliente.
export type Cupo = { Fichas: number, Ultimo: number }

function Balistica.Cupo(rafaga: number): Cupo
	return { Fichas = rafaga, Ultimo = 0 }
end

function Balistica.GastarCupo(c: Cupo, ahora: number, tasa: number, rafaga: number): boolean
	local dt = math.max(0, ahora - c.Ultimo)
	c.Ultimo = ahora
	c.Fichas = math.min(rafaga, c.Fichas + dt * tasa)
	if c.Fichas < 1 then
		return false
	end
	c.Fichas -= 1
	return true
end

-- Una dirección pedida por el cliente: finita, no nula y a no más de
-- `desvioMaximo` grados de `mirada` (hacia donde mira el personaje). Devuelve
-- la dirección unitaria o nil con el motivo.
function Balistica.DireccionValida(direccion: Vector3, mirada: Vector3, desvioMaximo: number): (Vector3?, string?)
	if not Balistica.Finito(direccion) or not Balistica.Finito(mirada) then
		return nil, "Dirección inválida."
	end
	local m = direccion.Magnitude
	if m < 1e-3 then
		return nil, "Dirección inválida."
	end
	local unidad = direccion / m
	local planoMirada = Vector3.new(mirada.X, 0, mirada.Z)
	local planoDir = Vector3.new(unidad.X, 0, unidad.Z)
	-- Disparo casi vertical (arriba o abajo): no hay horizontal que comparar.
	if planoMirada.Magnitude < 1e-3 or planoDir.Magnitude < 1e-3 then
		return unidad, nil
	end
	local coseno = math.clamp(planoDir.Unit:Dot(planoMirada.Unit), -1, 1)
	if math.deg(math.acos(coseno)) > desvioMaximo then
		return nil, "No podés disparar hacia ahí."
	end
	return unidad, nil
end

-- Dirección de salida para que un proyectil con `velocidad` y `gravedad`
-- pase por `punto` saliendo de `origen`: el ángulo bajo (el tiro tenso, no la
-- parábola alta). Si el punto está fuera de alcance, el tiro de máximo alcance
-- hacia él (45° sobre la horizontal o la línea, lo que sea más alto).
function Balistica.DireccionHacia(origen: Vector3, punto: Vector3, velocidad: number, gravedad: number): Vector3?
	local delta = punto - origen
	if not Balistica.Finito(delta) or delta.Magnitude < 1e-3 or velocidad <= 0 then
		return nil
	end
	local horizontal = Vector3.new(delta.X, 0, delta.Z)
	local x = horizontal.Magnitude
	if gravedad <= 0 or x < 1e-3 then
		return delta.Unit
	end
	local y = delta.Y
	local v2 = velocidad * velocidad
	local disc = v2 * v2 - gravedad * (gravedad * x * x + 2 * y * v2)
	local angulo: number
	if disc < 0 then
		angulo = math.max(math.rad(45), math.atan2(y, x))
	else
		angulo = math.atan((v2 - math.sqrt(disc)) / (gravedad * x))
	end
	local h = horizontal.Unit
	return (h * math.cos(angulo) + Vector3.new(0, math.sin(angulo), 0)).Unit
end

-- Las `n` direcciones de un abanico de `apertura` grados alrededor del eje
-- vertical, centrado en `direccion`. Con n = 1, la dirección misma.
function Balistica.Abanico(direccion: Vector3, n: number, apertura: number): { Vector3 }
	local salida: { Vector3 } = {}
	if n <= 1 then
		table.insert(salida, direccion)
		return salida
	end
	local paso = math.rad(apertura) / (n - 1)
	local inicio = -math.rad(apertura) / 2
	for i = 0, n - 1 do
		local a = inicio + paso * i
		local c, s = math.cos(a), math.sin(a)
		-- Rotación alrededor de Y.
		table.insert(
			salida,
			Vector3.new(direccion.X * c + direccion.Z * s, direccion.Y, -direccion.X * s + direccion.Z * c)
		)
	end
	return salida
end

-- Distancia mínima entre el segmento a→b (lo que recorrió la flecha en un
-- subpaso) y el segmento c→d (el eje vertical de un personaje). Devuelve la
-- distancia y la fracción (0..1) de a→b donde ocurre: con eso se sabe si el
-- personaje se tocó ANTES que la pared del mismo subpaso.
function Balistica.DistanciaSegmentos(a: Vector3, b: Vector3, c: Vector3, d: Vector3): (number, number)
	local d1 = b - a
	local d2 = d - c
	local r = a - c
	local aa = d1:Dot(d1)
	local ee = d2:Dot(d2)
	local f = d2:Dot(r)
	local s, t
	if aa <= 1e-9 and ee <= 1e-9 then
		return (a - c).Magnitude, 0
	end
	if aa <= 1e-9 then
		s = 0
		t = math.clamp(f / ee, 0, 1)
	else
		local cc = d1:Dot(r)
		if ee <= 1e-9 then
			t = 0
			s = math.clamp(-cc / aa, 0, 1)
		else
			local bb = d1:Dot(d2)
			local den = aa * ee - bb * bb
			s = if den > 1e-9 then math.clamp((bb * f - cc * ee) / den, 0, 1) else 0
			t = (bb * s + f) / ee
			if t < 0 then
				t = 0
				s = math.clamp(-cc / aa, 0, 1)
			elseif t > 1 then
				t = 1
				s = math.clamp((bb - cc) / aa, 0, 1)
			end
		end
	end
	local p1 = a + d1 * s
	local p2 = c + d2 * t
	return (p1 - p2).Magnitude, s
end

-- Perfil del arma (ArqueroConfig.Balance.Perfiles) modificado por la
-- habilidad y la tensión (0..1).
export type Perfil = {
	Velocidad: number,
	Gravedad: number,
	Efectivo: number,
	Maximo: number,
	CaidaMinima: number,
	Tension: boolean,
	TensionMinimaFactor: number,
}
export type Modificadores = { FactorVelocidad: number?, FactorGravedad: number? }
export type Parametros = {
	Velocidad: number,
	Gravedad: number,
	Efectivo: number,
	Maximo: number,
	CaidaMinima: number,
}

function Balistica.Parametros(perfil: Perfil, mods: Modificadores?, tension: number): Parametros
	local t = if Balistica.NumeroFinito(tension) then math.clamp(tension, 0, 1) else 0
	local porTension = if perfil.Tension then perfil.TensionMinimaFactor + (1 - perfil.TensionMinimaFactor) * t else 1
	local fv = if mods and mods.FactorVelocidad then mods.FactorVelocidad else 1
	local fg = if mods and mods.FactorGravedad then mods.FactorGravedad else 1
	return {
		Velocidad = perfil.Velocidad * fv * porTension,
		Gravedad = perfil.Gravedad * fg,
		Efectivo = perfil.Efectivo,
		Maximo = perfil.Maximo,
		CaidaMinima = perfil.CaidaMinima,
	}
end

-- Multiplicador de daño según la distancia recorrida: 1 hasta `efectivo`,
-- baja linealmente hasta `caidaMinima` en `maximo`.
function Balistica.FactorDistancia(d: number, efectivo: number, maximo: number, caidaMinima: number): number
	if not Balistica.NumeroFinito(d) or d <= efectivo then
		return 1
	end
	if d >= maximo then
		return caidaMinima
	end
	local f = (d - efectivo) / (maximo - efectivo)
	return 1 - (1 - caidaMinima) * f
end

-- Resuelve los toques de un subpaso, en orden a lo largo del tramo.
-- `toques`: { Id, S } (S = fracción del tramo, 0..1); `fraccionPared`: dónde
-- está la pared del tramo (> 1 si no hay); `golpeados`: ids ya alcanzados por
-- ESTE proyectil (se marcan acá, aunque el impacto se rechace, para no
-- reintentar); `impactar(id)`: aplica el golpe y dice si valió (el servidor
-- revalida hostilidad, visibilidad, instancia). Termina cuando los impactos
-- válidos superan `penetracion`. Devuelve (impactos totales, fracción donde
-- terminó o nil si siguió de largo).
function Balistica.ResolverToques(
	toques: { { Id: any, S: number } },
	fraccionPared: number,
	golpeados: { [any]: boolean },
	impactosPrevios: number,
	penetracion: number,
	impactar: (any) -> boolean
): (number, number?)
	local impactos = impactosPrevios
	for _, t in toques do
		if t.S > fraccionPared then
			break -- la pared estaba antes
		end
		if golpeados[t.Id] then
			continue
		end
		golpeados[t.Id] = true
		if impactar(t.Id) then
			impactos += 1
			if impactos > penetracion then
				return impactos, t.S
			end
		end
	end
	return impactos, nil
end

-- Factor de alcance de una habilidad por un bono temporal que solo vale para
-- los ataques básicos (Instinto de Cazador: ×1,2 durante 6 s).
function Balistica.FactorAlcanceBasico(esBasico: boolean, hasta: number?, ahora: number, factor: number): number
	if not esBasico or not hasta or ahora >= hasta then
		return 1
	end
	return factor
end

-- Presupuesto de proyectiles: ¿entran `n` más, con `activos` en el servidor
-- y `propios` del tirador? (Todo el grupo o nada: un abanico de tres con
-- lugar para dos no sale.)
function Balistica.HayLugar(
	activos: number,
	propios: number,
	n: number,
	porServidor: number,
	porJugador: number
): boolean
	if n < 1 or n ~= n then
		return false
	end
	return activos + n <= porServidor and propios + n <= porJugador
end

-- Guiado: gira la velocidad `vel` hacia `hacia` como mucho `maxRad`
-- radianes, sin cambiar su módulo (la flecha no acelera ni se teletransporta:
-- solo corrige el rumbo de a poco). Si `hacia` es inválido, no gira.
function Balistica.Girar(vel: Vector3, hacia: Vector3, maxRad: number): Vector3
	local rapidez = vel.Magnitude
	if rapidez < 1e-6 or not Balistica.Finito(hacia) or hacia.Magnitude < 1e-6 then
		return vel
	end
	if not Balistica.NumeroFinito(maxRad) or maxRad <= 0 then
		return vel
	end
	local a = vel / rapidez
	local b = hacia.Unit
	local coseno = math.clamp(a:Dot(b), -1, 1)
	local angulo = math.acos(coseno)
	if angulo <= maxRad then
		return b * rapidez
	end
	-- Interpolación esférica de `a` hacia `b` por `maxRad`.
	local seno = math.sin(angulo)
	if seno < 1e-6 then
		-- Exactamente opuestos: cualquier eje perpendicular sirve.
		local eje = if math.abs(a.Y) < 0.9 then Vector3.new(0, 1, 0) else Vector3.new(1, 0, 0)
		local perp = (eje - a * a:Dot(eje)).Unit
		return (a * math.cos(maxRad) + perp * math.sin(maxRad)) * rapidez
	end
	local t = maxRad / angulo
	local w1 = math.sin((1 - t) * angulo) / seno
	local w2 = math.sin(t * angulo) / seno
	return (a * w1 + b * w2).Unit * rapidez
end

-- Cadena eléctrica: el próximo salto desde `desde`: el candidato más cercano
-- a no más de `radio` que no fue alcanzado y para el que `valido(id)` (el
-- servidor: atacable, visible, misma instancia, línea de visión) dice que sí.
export type Candidato = { Id: any, Pos: Vector3 }
function Balistica.SiguienteSalto(
	desde: Vector3,
	candidatos: { Candidato },
	alcanzados: { [any]: boolean },
	radio: number,
	valido: (any) -> boolean
): any?
	local mejor, mejorD = nil, math.huge
	for _, k in candidatos do
		if alcanzados[k.Id] then
			continue
		end
		local d = (k.Pos - desde).Magnitude
		if d <= radio and d < mejorD and valido(k.Id) then
			mejor, mejorD = k.Id, d
		end
	end
	return mejor
end

-- La cadena completa desde `primero`: como mucho `total` enemigos distintos
-- (contando el primero). `vecinos(id)` da los candidatos alrededor de `id` y
-- su posición; `posicion(id)` la de un alcanzado. Devuelve el orden.
function Balistica.Cadena(
	primero: any,
	total: number,
	radio: number,
	posicion: (any) -> Vector3,
	vecinos: (any) -> { Candidato },
	valido: (desde: any, id: any) -> boolean
): { any }
	local orden = { primero }
	local alcanzados = { [primero] = true }
	local actual = primero
	while #orden < total do
		local siguiente = Balistica.SiguienteSalto(posicion(actual), vecinos(actual), alcanzados, radio, function(id)
			return valido(actual, id)
		end)
		if siguiente == nil then
			break
		end
		alcanzados[siguiente] = true
		table.insert(orden, siguiente)
		actual = siguiente
	end
	return orden
end

-- Pulsos de una zona de `duracion` s con un pulso cada `intervalo` (el
-- primero al instante): 6 s cada 1 s son 6 pulsos (0, 1, ..., 5).
function Balistica.PulsosZona(duracion: number, intervalo: number): number
	if
		not Balistica.NumeroFinito(duracion)
		or not Balistica.NumeroFinito(intervalo)
		or duracion <= 0
		or intervalo <= 0
	then
		return 0
	end
	return math.ceil(duracion / intervalo - 1e-9)
end

-- El Ojo del Caza-Dioses: la potencia de un disparo se fija AL LANZARLO. Si
-- el buff está vigente en ese instante, la flecha lleva crítico garantizado,
-- penetración de armadura total y guiado, aunque pegue después de que el
-- buff venza; una flecha lanzada antes del buff no lo gana nunca. nil = sin
-- potencia.
export type Potencia = { Critico: boolean, IgnorarArmadura: boolean }
function Balistica.PotenciaAlLanzar(hasta: number?, ahora: number): Potencia?
	if not hasta or not Balistica.NumeroFinito(ahora) or ahora >= hasta then
		return nil
	end
	return { Critico = true, IgnorarArmadura = true }
end

-- Presupuesto de una oleada: los `n` candidatos más cercanos a `centro`
-- (los demás no reciben en esta oleada). Sin duplicados: cada id una vez.
function Balistica.MasCercanos(candidatos: { Candidato }, centro: Vector3, n: number?): { any }
	local vistos: { [any]: boolean } = {}
	local unicos: { Candidato } = {}
	for _, k in candidatos do
		if not vistos[k.Id] then
			vistos[k.Id] = true
			table.insert(unicos, k)
		end
	end
	table.sort(unicos, function(a, b)
		return (a.Pos - centro).Magnitude < (b.Pos - centro).Magnitude
	end)
	local salida: { any } = {}
	local tope = if n and n == n and n >= 0 then math.floor(n) else #unicos
	for i = 1, math.min(tope, #unicos) do
		table.insert(salida, unicos[i].Id)
	end
	return salida
end

return Balistica
