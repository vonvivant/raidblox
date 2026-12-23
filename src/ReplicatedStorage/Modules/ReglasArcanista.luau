--!strict
-- ReglasArcanista: la aritmética del Arcanista, pura y probada (sin Roblox).
--
-- Maná en CENTÉSIMAS enteras: toda la cuenta nueva (volumen, costo, saldos)
-- se hace con enteros y se redondea UNA vez por resultado, a la centésima,
-- con «mitad hacia arriba» (x.xx5 → x.xx+0.01). El motor sigue guardando el
-- maná como número; ACentesimas/DesdeCentesimas son la única conversión.
--
-- Transferencia (orden del 22/12, decisiones firmes):
--   volumen nominal = nivel × 1 maná × (1 + suma de bonos % de cantidad)
--     (los bonos se SUMAN y se aplican una vez; sin tope global de diseño)
--   entregado       = min(nominal, lo que le falta al receptor)
--   base del costo  = lo entregado; con el receptor LLENO, el nominal íntegro
--   factor de costo = receptor Arcanista → 1,20 SIEMPRE (nada lo baja)
--                     si no, en Sobrecarga → 0,80 (el equipo no lo baja)
--                     si no, 1,20 × (1 − descuento del equipo)
--   sin maná para el costo entero: no se entrega ni se cobra nada.
-- Energía Arcana: 0..100 % en centésimas de punto (0..10000), con estados
-- Inactiva / Cargando / Lista / Sobrecarga y reinicio a 0 en muerte, salida
-- y cambio de clase (eso lo decide el servidor llamando a Reiniciar).

local Reglas = {}

Reglas.CENTESIMAS = 100
-- Energía: 100 % = 10000 centésimas de punto.
Reglas.ENERGIA_MAX = 10000

-- Factores de costo en milésimas (1200 = 120 %), para que la cuenta sea
-- entera en los casos firmes.
Reglas.FACTOR_ARCANISTA = 1200
Reglas.FACTOR_NORMAL = 1200
Reglas.FACTOR_SOBRECARGA = 800

local function finito(x: number): boolean
	return x == x and x > -math.huge and x < math.huge
end
Reglas.Finito = finito

-- Redondeo a entero con mitad hacia arriba (para valores ≥ 0). El épsilon
-- absorbe el error de representación de casos como 1.005 × 100.
function Reglas.Redondear(x: number): number
	if not finito(x) then
		return 0
	end
	if x >= 0 then
		return math.floor(x + 0.5 + 1e-9)
	end
	return -math.floor(-x + 0.5 + 1e-9)
end

function Reglas.ACentesimas(valor: number): number
	return Reglas.Redondear(valor * Reglas.CENTESIMAS)
end

function Reglas.DesdeCentesimas(c: number): number
	return c / Reglas.CENTESIMAS
end

-- Suma de bonos porcentuales (25 = +25 %). Se ignora lo no finito; el
-- resultado nunca deja un factor negativo.
function Reglas.SumaBonos(bonos: { number }?): number
	local suma = 0
	if bonos then
		for _, b in bonos do
			if typeof(b) == "number" and finito(b) then
				suma += b
			end
		end
	end
	return math.max(-100, suma)
end

-- Volumen nominal en centésimas. Nivel entero ≥ 1.
function Reglas.VolumenNominal(nivel: number, bonos: { number }?, puntosPorNivel: number?): number
	local n = if finito(nivel) then math.max(1, math.floor(nivel)) else 1
	local ppn = if puntosPorNivel and finito(puntosPorNivel) and puntosPorNivel > 0 then puntosPorNivel else 1
	local base = n * ppn * Reglas.CENTESIMAS
	local total = Reglas.Redondear(base * (1 + Reglas.SumaBonos(bonos) / 100))
	if not finito(total) or total < 0 then
		return 0
	end
	return total
end

-- Descuento del equipo (porcentaje) válido: finito y en [0, 99.9]. Un dato
-- roto (NaN, negativo, ≥ 100 %) no puede dar transferencias gratis ni
-- costos negativos: protección de integridad, no un tope de diseño.
function Reglas.DescuentoValido(descuento: number?): number
	if not descuento or not finito(descuento) or descuento <= 0 then
		return 0
	end
	return math.min(descuento, 99.9)
end

-- Factor de costo en milésimas, con la precedencia firme.
function Reglas.FactorCosto(receptorArcanista: boolean, sobrecarga: boolean, descuentoPct: number?): number
	if receptorArcanista then
		return Reglas.FACTOR_ARCANISTA
	end
	if sobrecarga then
		return Reglas.FACTOR_SOBRECARGA
	end
	local d = Reglas.DescuentoValido(descuentoPct)
	return Reglas.FACTOR_NORMAL * (1 - d / 100)
end

function Reglas.Costo(baseCentesimas: number, factorMilesimas: number): number
	return Reglas.Redondear(baseCentesimas * factorMilesimas / 1000)
end

export type PedidoTransferencia = {
	Nivel: number,
	Bonos: { number }?,
	PuntosPorNivel: number?,
	Descuento: number?, -- % del equipo, solo al 120 % normal hacia no Arcanistas
	ReceptorArcanista: boolean,
	Sobrecarga: boolean,
	Emisor: number, -- maná del emisor, centésimas
	Receptor: number, -- maná del receptor, centésimas
	ReceptorMax: number, -- maná máximo del receptor, centésimas
}

export type ResultadoTransferencia = {
	Resultado: "Entregado" | "Lleno" | "SinMana",
	Nominal: number,
	Entregado: number,
	Base: number,
	Factor: number,
	Costo: number,
	Emisor: number, -- saldos finales (iguales a los iniciales si no se cobró)
	Receptor: number,
}

-- La transferencia entera, en centésimas. «Lleno»: cobra el costo íntegro
-- sobre el nominal sin entregar nada. «SinMana»: nada cambia.
function Reglas.Transferir(p: PedidoTransferencia): ResultadoTransferencia
	local emisor = math.max(0, Reglas.Redondear(p.Emisor))
	local receptor = math.max(0, Reglas.Redondear(p.Receptor))
	local maximo = math.max(0, Reglas.Redondear(p.ReceptorMax))
	receptor = math.min(receptor, maximo)
	local nominal = Reglas.VolumenNominal(p.Nivel, p.Bonos, p.PuntosPorNivel)
	local falta = math.max(0, maximo - receptor)
	local entregado = math.min(nominal, falta)
	local lleno = falta <= 0
	local base = if lleno then nominal else entregado
	local factor = Reglas.FactorCosto(p.ReceptorArcanista, p.Sobrecarga, p.Descuento)
	local costo = Reglas.Costo(base, factor)
	local r: ResultadoTransferencia = {
		Resultado = "SinMana",
		Nominal = nominal,
		Entregado = 0,
		Base = base,
		Factor = factor,
		Costo = costo,
		Emisor = emisor,
		Receptor = receptor,
	}
	if costo > emisor then
		return r
	end
	r.Emisor = emisor - costo
	if lleno then
		r.Resultado = "Lleno"
		return r
	end
	r.Resultado = "Entregado"
	r.Entregado = entregado
	r.Receptor = receptor + entregado
	return r
end

------------------------------------------------------------------------
-- Energía Arcana
------------------------------------------------------------------------

export type EstadoEnergia = "Inactiva" | "Cargando" | "Lista" | "Sobrecarga"

export type Energia = {
	Valor: number, -- 0..ENERGIA_MAX
	Estado: EstadoEnergia,
	Hasta: number, -- fin de la Sobrecarga
	UltimaActividad: number, -- última actividad válida (movimiento o acción)
	Ventana: number, -- inicio de la ventana de acciones (1 s)
	Acciones: number, -- acciones contadas en la ventana
}

function Reglas.NuevaEnergia(t: number): Energia
	return { Valor = 0, Estado = "Inactiva", Hasta = 0, UltimaActividad = t, Ventana = t, Acciones = 0 }
end

local function reestado(e: Energia)
	if e.Estado == "Sobrecarga" then
		return
	end
	-- El acumulado no se redondea (cada muestra suma fracciones); la tolerancia
	-- absorbe el error de punto flotante de sumar 360 cuartos de segundo.
	if e.Valor >= Reglas.ENERGIA_MAX - 1e-6 then
		e.Valor = Reglas.ENERGIA_MAX
		e.Estado = "Lista"
	elseif e.Valor > 0 then
		e.Estado = "Cargando"
	else
		e.Valor = 0
		e.Estado = "Inactiva"
	end
end

-- Suma energía (centésimas de punto). Bloqueada en Sobrecarga y en Lista.
-- Devuelve lo sumado de verdad.
function Reglas.Sumar(e: Energia, cantidad: number): number
	if e.Estado == "Sobrecarga" or e.Estado == "Lista" or not finito(cantidad) or cantidad <= 0 then
		return 0
	end
	local antes = e.Valor
	e.Valor = math.min(Reglas.ENERGIA_MAX, e.Valor + cantidad)
	reestado(e)
	return e.Valor - antes
end

export type BalanceEnergia = {
	SegundosCaminando: number, -- 0 → 100 % solo a pie
	PorAccion: number, -- % por acción de apoyo efectiva
	MaxAccionesPorSegundo: number,
	GraciaInactividad: number, -- s sin actividad antes de decaer (fuera de combate)
	DecaimientoPorSegundo: number, -- % por segundo
	VelocidadMinima: number, -- studs/s para contar como desplazamiento
	FactorVelocidadMax: number, -- × WalkSpeed: por encima no cuenta (teleport)
	SaltoMaximo: number, -- studs por muestra: más es un teletransporte
}

-- Segundos de movimiento válido en una muestra. `distancia`: horizontal
-- recorrida en `dt` (servidor). No cuenta: sentado (montura, vehículo),
-- estados que no son caminar/correr/saltar/nadar, demasiado lento (quieto,
-- empujes mínimos) ni más rápido que lo permitido (teleport, exploits).
function Reglas.SegundosMovimiento(
	b: BalanceEnergia,
	distancia: number,
	dt: number,
	velocidadPermitida: number,
	estadoHumanoide: string,
	sentado: boolean
): number
	if sentado or not finito(distancia) or not finito(dt) or dt <= 0 or dt > 2 then
		return 0
	end
	if
		estadoHumanoide ~= "Running"
		and estadoHumanoide ~= "RunningNoPhysics"
		and estadoHumanoide ~= "Jumping"
		and estadoHumanoide ~= "Freefall"
		and estadoHumanoide ~= "Landed"
		and estadoHumanoide ~= "Swimming"
		and estadoHumanoide ~= "Climbing"
	then
		return 0
	end
	if distancia > b.SaltoMaximo then
		return 0
	end
	local v = distancia / dt
	if v < b.VelocidadMinima then
		return 0
	end
	local permitida = if finito(velocidadPermitida) and velocidadPermitida > 0 then velocidadPermitida else 16
	if v > permitida * b.FactorVelocidadMax then
		return 0
	end
	return dt
end

-- Carga por movimiento: SegundosCaminando de movimiento sostenido llenan
-- el 100 %. Marca actividad (cuando hubo movimiento).
function Reglas.PorMovimiento(e: Energia, b: BalanceEnergia, segundos: number, t: number): number
	if segundos <= 0 then
		return 0
	end
	e.UltimaActividad = t
	return Reglas.Sumar(e, Reglas.ENERGIA_MAX * segundos / b.SegundosCaminando)
end

-- Carga por una acción de apoyo EFECTIVA (control logrado, limpieza real,
-- mitigación puesta): `PorAccion` %, como mucho MaxAccionesPorSegundo por
-- ventana de 1 s. Supuesto implementativo provisional (criterio A).
function Reglas.PorAccion(e: Energia, b: BalanceEnergia, t: number): number
	if t - e.Ventana >= 1 then
		e.Ventana = t
		e.Acciones = 0
	end
	if e.Acciones >= b.MaxAccionesPorSegundo then
		return 0
	end
	e.Acciones += 1
	e.UltimaActividad = t
	return Reglas.Sumar(e, b.PorAccion * 100)
end

-- Decaimiento: solo fuera de combate, solo cargando (nunca Lista ni en
-- Sobrecarga) y solo pasada la gracia sin actividad.
function Reglas.Decaer(e: Energia, b: BalanceEnergia, dt: number, t: number, enCombate: boolean): number
	if enCombate or e.Estado ~= "Cargando" or not finito(dt) or dt <= 0 then
		return 0
	end
	if t - e.UltimaActividad < b.GraciaInactividad then
		return 0
	end
	local antes = e.Valor
	e.Valor = math.max(0, e.Valor - b.DecaimientoPorSegundo * 100 * dt)
	reestado(e)
	return antes - e.Valor
end

-- Activación manual: solo Lista. Duración ya calculada por el servidor.
function Reglas.Activar(e: Energia, t: number, duracion: number): (boolean, string?)
	if e.Estado == "Sobrecarga" then
		return false, "La Sobrecarga Arcana ya está activa."
	end
	if e.Estado ~= "Lista" then
		return false, "La Energía Arcana no llegó al 100 %."
	end
	if not finito(duracion) or duracion <= 0 then
		return false, "Duración inválida."
	end
	e.Estado = "Sobrecarga"
	e.Hasta = t + duracion
	return true, nil
end

function Reglas.EnSobrecarga(e: Energia?, t: number): boolean
	return e ~= nil and e.Estado == "Sobrecarga" and t < e.Hasta
end

-- Avanza el tiempo: al vencer la Sobrecarga, la energía queda en 0. El
-- temporizador no se pausa por nada. Devuelve true si terminó acá.
function Reglas.Avanzar(e: Energia, t: number): boolean
	if e.Estado == "Sobrecarga" and t >= e.Hasta then
		Reglas.Reiniciar(e, t)
		return true
	end
	return false
end

-- Muerte, salida, cambio de clase o fin de Sobrecarga: 0 % e Inactiva.
function Reglas.Reiniciar(e: Energia, t: number)
	e.Valor = 0
	e.Estado = "Inactiva"
	e.Hasta = 0
	e.UltimaActividad = t
	e.Ventana = t
	e.Acciones = 0
end

-- Porcentaje con dos decimales (para publicar): redondeo a la centésima.
function Reglas.Porcentaje(e: Energia): number
	return Reglas.Redondear(e.Valor) / 100
end

------------------------------------------------------------------------
-- Curación
------------------------------------------------------------------------

-- Los dos pulsos del HoT (t = 2 s y t = 6 s), cada uno la mitad del total;
-- el total es `fraccion` de la cura directa propia. Enteros: el primer
-- pulso redondea hacia abajo y el segundo lleva el resto, así la suma es
-- exactamente el total.
function Reglas.PulsosHoT(curaDirecta: number, fraccion: number): (number, number)
	if not finito(curaDirecta) or curaDirecta <= 0 or not finito(fraccion) or fraccion <= 0 then
		return 0, 0
	end
	local total = Reglas.Redondear(curaDirecta * fraccion)
	local primero = math.floor(total / 2)
	return primero, total - primero
end

-- Duración final de la Sobrecarga con bonos % del equipo (suma; nunca
-- negativa ni nula).
function Reglas.DuracionSobrecarga(base: number, bonos: { number }?): number
	local f = 1 + Reglas.SumaBonos(bonos) / 100
	if not finito(f) or f <= 0 then
		return base
	end
	return base * f
end

return Reglas
