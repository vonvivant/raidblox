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

return EfectosCombate
