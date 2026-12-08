--!strict
-- EfectosCombate: las cuentas de los efectos del hito 3, sin Roblox.
--
-- CombatManager las usa al aplicar ralentizaciones, bonos de crítico y
-- esquiva, ceguera y venenos acumulables. Están acá, puras, para poder
-- probarlas sin instancias (tests/efectos-combate.spec.luau).

local EfectosCombate = {}

-- Prefijo de los factores de velocidad que son ralentizaciones. Reflejo Veloz
-- quita estos y nada más: ni la inmovilización ("Inmovil") ni el sigilo.
EfectosCombate.PrefijoRalentizar = "Ralentizar:"

-- Una ralentización nunca deja a nadie quieto (eso es inmovilizar): el piso es
-- 10 % de la velocidad.
function EfectosCombate.FactorRalentizar(porcentaje: number): number
	return math.clamp(1 - porcentaje / 100, 0.1, 1)
end

function EfectosCombate.EsRalentizacion(nombreFactor: string): boolean
	local p = EfectosCombate.PrefijoRalentizar
	return string.sub(nombreFactor, 1, #p) == p
end

export type Bono = { Fuente: string, Stat: string, Puntos: number, Hasta: number }

-- Probabilidad efectiva (0..1) de una estadística de probabilidad (Critico,
-- Esquiva): la base más los bonos vigentes en puntos porcentuales, con tope.
-- Los bonos no saltan el tope de la estadística: +30 de Instinto a alguien con
-- 60 % de crítico lo deja en el tope, no en 90 %.
function EfectosCombate.Probabilidad(base: number, bonos: { Bono }, stat: string, ahora: number, tope: number): number
	local extra = 0
	for _, b in bonos do
		if b.Stat == stat and b.Hasta > ahora then
			extra += b.Puntos
		end
	end
	return math.clamp(base + extra / 100, 0, tope)
end

-- Duración real de un control sobre un jefe: la misma reducción que el
-- aturdimiento (`ReduccionAturdir`, 1 normal, 0.5 jefes).
function EfectosCombate.DuracionControl(duracion: number, reduccion: number): number
	return duracion * math.clamp(reduccion, 0, 1)
end

-- Venenos acumulables: una dosis más sube el daño por tick, renueva la
-- duración y nunca pasa del máximo. Cada dosis vale lo que valía al aplicarse
-- la última (el ataque del Asesino puede haber cambiado).
function EfectosCombate.SumarDosis(dosisActuales: number, maximo: number): number
	return math.clamp(dosisActuales + 1, 1, math.max(1, maximo))
end

export type PerfilDeteccion = {
	Jefe: boolean,
	Elite: boolean,
	Alerta: boolean, -- ya está peleando
	TrueSight: boolean,
}

-- Radio y medio ángulo con los que un NPC detecta a un oculto, o nil si no
-- puede verlo. Lo indetectable (Vanish) solo lo ve un TrueSight. `D` es
-- ClassConfig.DeteccionSigilo.
function EfectosCombate.ParametrosDeteccion(D: any, perfil: PerfilDeteccion, indetectable: boolean): (number?, number?)
	if perfil.TrueSight then
		local ts = D.TrueSight
		local radio = math.max(ts.Radio, D.RadioJefe)
		if perfil.Alerta then
			radio *= D.FactorAlerta
		end
		return radio, math.max(ts.MedioAngulo, D.MedioAnguloJefe)
	end
	if indetectable then
		return nil, nil
	end
	local radio = if perfil.Jefe then D.RadioJefe elseif perfil.Elite then D.RadioElite else D.Radio
	if perfil.Alerta then
		radio *= D.FactorAlerta
	end
	return radio, if perfil.Jefe then D.MedioAnguloJefe else D.MedioAngulo
end

------------------------------------------------------------------------
-- Hito 5
------------------------------------------------------------------------

-- Ticks que le quedan a un periódico: los que caen en `siguiente`,
-- `siguiente + intervalo`, ... sin pasar de `hasta`.
function EfectosCombate.TicksRestantes(siguiente: number, hasta: number, intervalo: number): number
	if intervalo <= 0 or siguiente > hasta then
		return 0
	end
	return math.floor((hasta - siguiente) / intervalo) + 1
end

-- Festín: lo que le faltaba hacer a un veneno, multiplicado. Un veneno ya
-- vencido no detona nada.
function EfectosCombate.DanioDetonacion(porTick: number, ticks: number, factor: number): number
	if porTick <= 0 or ticks <= 0 or factor <= 0 then
		return 0
	end
	return porTick * ticks * factor
end

export type PerfilObjetivo = { Jugador: boolean, RaidBoss: boolean, Jefe: boolean, Elite: boolean }

-- La categoría que decide el porcentaje de Eclipse. El orden importa: un Raid
-- Boss también es élite y jefe, y manda lo más protegido.
function EfectosCombate.CategoriaEclipse(p: PerfilObjetivo): string
	if p.Jugador then
		return "Jugador"
	elseif p.RaidBoss then
		return "RaidBoss"
	elseif p.Jefe then
		return "Jefe"
	elseif p.Elite then
		return "Elite"
	end
	return "Comun"
end

-- Daño de Eclipse: una fracción de la vida MÁXIMA según la categoría. Una
-- categoría sin fracción configurada no recibe daño de vida máxima (0): nunca
-- se cae al porcentaje de los comunes por descuido.
function EfectosCombate.DanioEclipse(vidaMaxima: number, fracciones: { [string]: number }, categoria: string): number
	local f = fracciones[categoria]
	if not f or f <= 0 or vidaMaxima <= 0 then
		return 0
	end
	return vidaMaxima * math.min(f, 1)
end

-- Sifón: la cura de un golpe. Solo daño real (> 0), nunca por encima de la
-- vida que falta.
function EfectosCombate.CuraSifon(danioReal: number, fraccion: number, vida: number, vidaMaxima: number): number
	if danioReal <= 0 or fraccion <= 0 then
		return 0
	end
	return math.max(0, math.min(danioReal * fraccion, vidaMaxima - vida))
end

-- Duración real de un control con rendimientos decrecientes: si el objetivo
-- está en su ventana de inmunidad (y no bajo ese mismo control), 0.
function EfectosCombate.DuracionConRendimientos(
	duracion: number,
	ahora: number,
	activoHasta: number,
	inmuneHasta: number
): number
	if ahora < inmuneHasta and ahora >= activoHasta then
		return 0
	end
	return duracion
end

-- Recarga o bloqueo global acelerados (Danza): por el factor, con un piso.
-- El piso es el límite de golpes por segundo: nada baja de ahí.
function EfectosCombate.Acelerado(segundos: number, factor: number, piso: number): number
	return math.max(math.min(segundos, piso), segundos * math.clamp(factor, 0, 1))
end

-- Una protección de un solo uso (el Legado): la consume quien la encuentra
-- vigente y sin usar; el segundo golpe en el mismo instante ya no.
export type Proteccion = { Hasta: number, Usada: boolean }
function EfectosCombate.ConsumirProteccion(p: Proteccion?, ahora: number): boolean
	if not p or p.Usada or p.Hasta <= ahora then
		return false
	end
	p.Usada = true
	return true
end

export type Candidato = { Id: string, Posicion: Vector3, Valido: boolean }

-- Asesinato en Cadena: el recorrido. Empieza en `primero`, salta cada vez al
-- candidato válido más cercano todavía no golpeado, a no más de `alcance` del
-- anterior. Devuelve los ids en orden, sin repetidos, hasta `maximo`.
function EfectosCombate.RecorridoCadena(
	candidatos: { Candidato },
	primero: string,
	maximo: number,
	alcance: number
): { string }
	local porId: { [string]: Candidato } = {}
	for _, c in candidatos do
		porId[c.Id] = c
	end
	local inicio = porId[primero]
	if not inicio or not inicio.Valido then
		return {}
	end
	local camino = { primero }
	local usados = { [primero] = true }
	local actual = inicio
	while #camino < maximo do
		local mejor: Candidato? = nil
		local mejorD = alcance
		for _, c in candidatos do
			if c.Valido and not usados[c.Id] then
				local d = (c.Posicion - actual.Posicion).Magnitude
				if d <= mejorD then
					mejor, mejorD = c, d
				end
			end
		end
		if not mejor then
			break
		end
		local m = mejor :: Candidato
		table.insert(camino, m.Id)
		usados[m.Id] = true
		actual = m
	end
	return camino
end

return EfectosCombate
