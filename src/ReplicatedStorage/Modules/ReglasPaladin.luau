--!strict
-- ReglasPaladin: reglas puras del Paladín (docs/paladin.md). Sin servicios ni
-- Instances: las usa PaladinManager y las prueban tests/paladin-*.spec.luau.
--   * Fe (0..5): ganancia solo con golpes hostiles reales, deduplicada por
--     golpe original, con intervalo mínimo y tope por ventana; consumo
--     atómico (costo fijo + amplificación opcional).
--   * Escudos: instancias con escuela, prioridad, vencimiento, stacking por
--     fuente+habilidad y topes por persona; absorción sin recuperar capacidad.
--   * Mitigación y bloqueo con topes; redirección con reparto exacto y topes;
--     prevención letal de un solo uso.

local Balance = require(script.Parent.Parent.Configs.PaladinBalanceConfig)

local ReglasPaladin = {}

------------------------------------------------------------------------
-- Fe
------------------------------------------------------------------------

export type EstadoFe = {
	Cargas: number,
	Ultima: number, -- última ganancia (tiempo del servidor)
	Ventana: { number }, -- ganancias dentro de la ventana
	Originales: { [number]: boolean }, -- golpes originales que ya dieron Fe
}

-- Lo que se sabe de un golpe resuelto (subconjunto de CombatManager.Impacto
-- más la hostilidad, que la decide el servidor).
export type EventoGolpe = {
	Id: number,
	Original: number?,
	Hostil: boolean,
	AHp: number,
	Bloqueado: number,
	Absorbido: number,
	Parry: boolean,
}

function ReglasPaladin.NuevaFe(): EstadoFe
	return { Cargas = 0, Ultima = -math.huge, Ventana = {}, Originales = {} }
end

local function entero(n: number): number
	if n ~= n then
		return 0
	end
	return math.clamp(math.floor(n), 0, Balance.MaxFe)
end

-- ¿Este golpe da una carga? Si sí, la suma y devuelve true.
function ReglasPaladin.GanarFe(e: EstadoFe, g: EventoGolpe, ahora: number): boolean
	if not g.Hostil then
		return false
	end
	local real = g.AHp > 0 or g.Bloqueado > 0 or g.Parry or (Balance.Fe.PorAbsorcion and g.Absorbido > 0)
	if not real then
		return false
	end
	-- Un golpe y su porción redirigida cuentan una sola vez.
	local clave = g.Original or g.Id
	if e.Originales[clave] then
		return false
	end
	if ahora - e.Ultima < Balance.Fe.IntervaloMinimo then
		return false
	end
	for i = #e.Ventana, 1, -1 do
		if ahora - e.Ventana[i] > Balance.Fe.Ventana then
			table.remove(e.Ventana, i)
		end
	end
	if #e.Ventana >= Balance.Fe.MaxPorVentana then
		return false
	end
	e.Originales[clave] = true
	-- Memoria acotada: solo los últimos golpes importan.
	local n = 0
	for k in e.Originales do
		n += 1
		if n > 64 and k < clave - 256 then
			e.Originales[k] = nil
		end
	end
	if e.Cargas >= Balance.MaxFe then
		e.Cargas = Balance.MaxFe
		return false
	end
	e.Cargas = entero(e.Cargas + 1)
	e.Ultima = ahora
	table.insert(e.Ventana, ahora)
	return true
end

-- Consumo atómico: el costo fijo es obligatorio; además toma hasta `ampMax`
-- cargas extra si las hay (amplificación). Devuelve (ok, extra). Si no
-- alcanza el costo, no toca nada.
function ReglasPaladin.ConsumirFe(e: EstadoFe, costo: number, ampMax: number): (boolean, number)
	local c = entero(costo)
	if e.Cargas < c then
		return false, 0
	end
	local extra = math.clamp(math.min(entero(ampMax), e.Cargas - c), 0, Balance.MaxFe)
	e.Cargas = entero(e.Cargas - c - extra)
	return true, extra
end

-- Muerte, cambio de clase, salida: la Fe vuelve a 0 (no toca recargas).
function ReglasPaladin.ReiniciarFe(e: EstadoFe)
	e.Cargas = 0
	table.clear(e.Ventana)
	table.clear(e.Originales)
end

------------------------------------------------------------------------
-- Escudos
------------------------------------------------------------------------

export type Escudo = {
	Id: number,
	Fuente: any, -- quién lo puso
	Skill: string,
	Escuela: string?, -- nil = universal
	Capacidad: number,
	Restante: number,
	Hasta: number,
	Prioridad: number,
}

-- Capacidad de un escudo nuevo: (Base + Factor × poder) × (1 + amp) acotada.
function ReglasPaladin.CapacidadEscudo(base: number, factor: number, poder: number, maximo: number, amp: number): number
	local p = if poder == poder then math.max(0, poder) else 0
	local a = if amp == amp then math.clamp(amp, 0, 2) else 0
	return math.clamp(math.floor((base + factor * p) * (1 + a)), 0, maximo)
end

local function vigentes(lista: { Escudo }, ahora: number)
	for i = #lista, 1, -1 do
		local s = lista[i]
		if s.Hasta <= ahora or s.Restante <= 0 then
			table.remove(lista, i)
		end
	end
end

-- Suma un escudo con las reglas de stacking: la misma fuente con la misma
-- habilidad no apila (queda la mayor capacidad restante y se renueva el
-- vencimiento); como mucho MaxPorPersonaje instancias (sale la que menos
-- tiene); y la capacidad restante total no pasa de TopeVidaMax × vidaMax.
-- Devuelve la capacidad efectiva que quedó del escudo nuevo.
function ReglasPaladin.AgregarEscudo(lista: { Escudo }, nuevo: Escudo, vidaMax: number, ahora: number): number
	vigentes(lista, ahora)
	local tope = math.max(0, vidaMax) * Balance.Escudos.TopeVidaMax
	for _, s in lista do
		if s.Fuente == nuevo.Fuente and s.Skill == nuevo.Skill then
			-- Renovar tampoco pasa el tope total (los demás escudos cuentan).
			local otros = 0
			for _, x in lista do
				if x ~= s then
					otros += x.Restante
				end
			end
			s.Capacidad = math.max(s.Capacidad, nuevo.Capacidad)
			s.Restante = math.clamp(math.max(s.Restante, nuevo.Restante), 0, math.max(0, tope - otros))
			s.Hasta = math.max(s.Hasta, nuevo.Hasta)
			return s.Restante
		end
	end
	while #lista >= Balance.Escudos.MaxPorPersonaje do
		local menor, idx = math.huge, 1
		for i, s in lista do
			if s.Restante < menor then
				menor, idx = s.Restante, i
			end
		end
		table.remove(lista, idx)
	end
	local total = 0
	for _, s in lista do
		total += s.Restante
	end
	nuevo.Restante = math.clamp(math.min(nuevo.Restante, tope - total), 0, nuevo.Capacidad)
	if nuevo.Restante <= 0 then
		return 0
	end
	table.insert(lista, nuevo)
	return nuevo.Restante
end

-- Absorbe hasta `cantidad` de un golpe de `escuela`: primero los de mayor
-- prioridad y, a igual prioridad, los que vencen antes. Los escudos de otra
-- escuela no participan. Nunca recuperan capacidad. Devuelve lo absorbido.
function ReglasPaladin.Absorber(lista: { Escudo }, escuela: string, cantidad: number, ahora: number): number
	if cantidad ~= cantidad or cantidad <= 0 then
		return 0
	end
	vigentes(lista, ahora)
	table.sort(lista, function(a, b)
		if a.Prioridad ~= b.Prioridad then
			return a.Prioridad > b.Prioridad
		end
		return a.Hasta < b.Hasta
	end)
	local resta = cantidad
	for _, s in lista do
		if resta <= 0 then
			break
		end
		if s.Escuela == nil or s.Escuela == escuela then
			local a = math.min(s.Restante, resta)
			s.Restante -= a
			resta -= a
		end
	end
	vigentes(lista, ahora)
	return cantidad - resta
end

function ReglasPaladin.TotalEscudos(lista: { Escudo }, ahora: number): number
	local t = 0
	for _, s in lista do
		if s.Hasta > ahora then
			t += s.Restante
		end
	end
	return t
end

------------------------------------------------------------------------
-- Mitigación y bloqueo
------------------------------------------------------------------------

export type Reduccion = { Skill: string, Valor: number, Hasta: number }

-- Factor de daño recibido (1 = sin cambio): suma de reducciones vigentes de
-- habilidades DISTINTAS (la misma no apila), con tope MaxReduccion.
function ReglasPaladin.FactorRecibido(lista: { Reduccion }, ahora: number): number
	local porSkill: { [string]: number } = {}
	for _, r in lista do
		if r.Hasta > ahora and r.Valor == r.Valor then
			porSkill[r.Skill] = math.max(porSkill[r.Skill] or 0, math.clamp(r.Valor, 0, 1))
		end
	end
	local total = 0
	for _, v in porSkill do
		total += v
	end
	return 1 - math.min(total, Balance.MaxReduccion)
end

-- Cuánto para un bloqueo: con probabilidad `prob` (tope), para `eficiencia`
-- (tope) del golpe. `tirada` en [0, 1) la da el servidor.
function ReglasPaladin.Bloquear(prob: number, eficiencia: number, tirada: number, cantidad: number): number
	if cantidad ~= cantidad or cantidad <= 0 or prob ~= prob or eficiencia ~= eficiencia then
		return 0
	end
	local p = math.clamp(prob, 0, Balance.Bloqueo.MaxProbabilidad)
	if tirada >= p then
		return 0
	end
	return cantidad * math.clamp(eficiencia, 0, Balance.Bloqueo.MaxEficiencia)
end

------------------------------------------------------------------------
-- Redirección
------------------------------------------------------------------------

export type Vinculo = {
	Guardian: any,
	Protegido: any,
	Skill: string,
	Porcentaje: number,
	Hasta: number,
	Restante: number, -- presupuesto que todavía puede llevarse
	MaxPorEvento: number?,
	Unica: boolean?,
	Umbral: number?, -- vida (absoluta) mínima del golpe para el Juramento
}

-- Reparto de un golpe: la porción del guardián (antes de las mitigaciones de
-- cada uno) y la del protegido. 100 con 40 % → 40 / 60. Nunca crea daño.
function ReglasPaladin.Repartir(cantidad: number, v: Vinculo): (number, number)
	if cantidad ~= cantidad or cantidad <= 0 then
		return 0, 0
	end
	local parte = cantidad * math.clamp(v.Porcentaje, 0, 1)
	local tope = v.MaxPorEvento
	if tope then
		parte = math.min(parte, tope)
	end
	parte = math.clamp(math.min(parte, v.Restante), 0, cantidad)
	return parte, cantidad - parte
end

-- El vínculo que actúa sobre un golpe al protegido: vigente, con presupuesto,
-- y el de mayor porcentaje (uno solo: no se suman). `apto(v)` lo decide el
-- servidor (guardián vivo, misma instancia, alcance, que no sea el agresor).
function ReglasPaladin.Elegir(
	vinculos: { Vinculo },
	cantidad: number,
	ahora: number,
	apto: (Vinculo) -> boolean
): Vinculo?
	local mejor: Vinculo? = nil
	for _, v in vinculos do
		if v.Hasta > ahora and v.Restante > 0 and (not v.Umbral or cantidad >= v.Umbral) and apto(v) then
			if not mejor or v.Porcentaje > mejor.Porcentaje then
				mejor = v
			end
		end
	end
	return mejor
end

-- Descuenta lo transferido; un vínculo de un uso se agota.
function ReglasPaladin.Gastar(v: Vinculo, parte: number)
	v.Restante = math.max(0, v.Restante - math.max(0, parte))
	if v.Unica then
		v.Restante = 0
	end
end

------------------------------------------------------------------------
-- Prevención letal
------------------------------------------------------------------------

export type Proteccion = { Skill: string, Fuente: any, Hasta: number, VidaPost: number, Usada: boolean }

-- Ante un golpe letal: la primera protección vigente sin usar (orden estable:
-- la que vence antes) se consume y devuelve la vida con la que queda. Con
-- daño inevitable, ninguna.
function ReglasPaladin.Prevenir(lista: { Proteccion }, vidaMax: number, inevitable: boolean, ahora: number): number?
	if inevitable then
		return nil
	end
	local elegida: Proteccion? = nil
	for _, p in lista do
		if not p.Usada and p.Hasta > ahora and (not elegida or p.Hasta < elegida.Hasta) then
			elegida = p
		end
	end
	if not elegida then
		return nil
	end
	elegida.Usada = true
	return math.max(1, math.floor(vidaMax * math.clamp(elegida.VidaPost, 0, 1)))
end

return ReglasPaladin
