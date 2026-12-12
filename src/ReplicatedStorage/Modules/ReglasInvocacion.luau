--!strict
-- ReglasInvocacion: dónde se puede invocar y dónde aparece la entidad
-- (Summoner, hito K.5). Puro: lo prueba tests/summoner-zonas.spec.luau.
--
-- Auditoría (12/12) de lo que había: el juego ya marca dónde vale el PvP de
-- dos maneras, y este módulo usa las MISMAS dos para las invocaciones:
--   · por zona: un campo opcional en ZoneConfig.Zonas (como `PvP`);
--   · por área: partes con una etiqueta de CollectionService, con la misma
--     forma de «estar dentro» que `ZonaPvP` (BandoManager).
-- Para invocar son `SinInvocaciones = true` en la zona y la etiqueta
-- `SinInvocaciones` en el área. HOY NINGUNA zona ni área está marcada:
-- no se inventan prohibiciones en mapas que no las definieron. Mazmorras,
-- la Guerra de Arquitectos y las zonas PvP no tenían ninguna regla para
-- invocaciones y siguen sin tenerla.
--
-- Qué pasa en una zona o área marcada: no se puede invocar (el servidor
-- rechaza antes de cobrar) y, si el dueño entra con la entidad activa, la
-- entidad se retira.
--
-- Aparición: se prueban lugares alrededor del dueño en orden (costado
-- derecho, izquierdo, atrás, adelante) y se elige el primero que tenga
-- línea libre desde el dueño (no del otro lado de una pared o una puerta
-- cerrada), suelo debajo y un desnivel razonable. Si ninguno sirve, la
-- invocación falla y se reembolsa.

local ReglasInvocacion = {}

ReglasInvocacion.Etiqueta = "SinInvocaciones"
ReglasInvocacion.DesnivelMaximo = 6

export type Contexto = {
	-- La zona (ZoneConfig) prohíbe invocar.
	ZonaProhibe: boolean,
	-- El dueño está dentro de un área con la etiqueta.
	AreaProhibe: boolean,
}

-- ¿Se puede invocar (o tener una entidad) acá? Devuelve el motivo si no.
function ReglasInvocacion.Permitida(ctx: Contexto): (boolean, string?)
	if ctx.ZonaProhibe then
		return false, "En esta zona no se puede invocar."
	end
	if ctx.AreaProhibe then
		return false, "Acá no se puede invocar."
	end
	return true, nil
end

-- Desplazamientos (en el espacio del dueño: X derecha, Z atrás) a probar,
-- en orden.
function ReglasInvocacion.Candidatos(distancia: number): { Vector3 }
	local d = math.max(1, distancia)
	return {
		Vector3.new(d, 0, 0),
		Vector3.new(-d, 0, 0),
		Vector3.new(0, 0, d),
		Vector3.new(0, 0, -d),
	}
end

export type Evaluacion = {
	-- Hay una pared (con colisión) entre el dueño y el punto.
	ParedEnMedio: boolean,
	-- Altura del suelo encontrado debajo (nil = sin suelo: vacío, agua).
	Suelo: number?,
	-- Altura de los pies del dueño.
	AlturaDuenio: number,
}

-- El primer candidato que sirve, o nil.
function ReglasInvocacion.Elegir(evaluaciones: { Evaluacion }): number?
	for i, e in evaluaciones do
		local suelo = e.Suelo
		if
			not e.ParedEnMedio
			and suelo ~= nil
			and suelo == suelo
			and math.abs(suelo - e.AlturaDuenio) <= ReglasInvocacion.DesnivelMaximo
		then
			return i
		end
	end
	return nil
end

return ReglasInvocacion
