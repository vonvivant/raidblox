--!strict
-- IAInvocacion: qué hace la entidad del Summoner en cada paso, sin Roblox
-- (puro: lo prueba tests/summoner-ia.spec.luau). El servidor arma una
-- «vista» con lo que ve (distancias, objetivo, controles) y aplica la acción.
--
-- Órdenes (no son habilidades: no cuentan entre las 30 ni tienen recarga de
-- habilidad):
--   Seguir          sigue al dueño; no busca pelea.
--   Atacar          ataca al objetivo indicado (lo valida el servidor).
--   DefenderDuenio  ataca a quien le pega al dueño. La de por defecto.
--   DefenderAliado  ataca a quien le pega a un aliado del grupo.
--   Mantener        no se mueve; ataca lo que tenga al alcance.
--   Pasivo          sigue al dueño y no ataca nunca.
--   Volver          corre junto al dueño, suelta el objetivo; al llegar, Seguir.
--   Retirar         la saca del mundo (no pasa por Decidir).
--
-- Correa: más lejos que `Correa` del dueño, la entidad se reubica junto a él
-- (misma instancia; lo valida el servidor) y suelta el objetivo.

export type Orden =
	"Seguir"
	| "Atacar"
	| "DefenderDuenio"
	| "DefenderAliado"
	| "Mantener"
	| "Pasivo"
	| "Volver"
	| "Retirar"

export type Vista = {
	Orden: Orden,
	DistDuenio: number,
	-- Objetivo vigente (ya validado por el servidor: vivo, atacable, misma
	-- instancia). nil si no hay.
	DistObjetivo: number?,
	-- Alcance del ataque básico; nil si el arquetipo no ataca solo (Buffer y
	-- Debuffer: lo suyo son las habilidades).
	RangoAtaque: number?,
	-- A qué distancia del objetivo se queda (cuerpo a cuerpo o a distancia).
	DistanciaCombate: number,
	Controlado: boolean,
	-- La cadencia del ataque básico ya permite otro golpe.
	AtaqueListo: boolean,
}

export type Parametros = {
	DistanciaSeguir: number,
	DistanciaEnganche: number,
	DistanciaCorrea: number,
}

export type TipoAccion = "Nada" | "Seguir" | "Acercarse" | "Atacar" | "Volver" | "Reubicar" | "SoltarObjetivo"

local IAInvocacion = {}

IAInvocacion.Ordenes = {
	"Seguir",
	"Atacar",
	"DefenderDuenio",
	"DefenderAliado",
	"Mantener",
	"Pasivo",
	"Volver",
	"Retirar",
} :: { Orden }

IAInvocacion.OrdenInicial = "DefenderDuenio" :: Orden

local VALIDAS: { [string]: boolean } = {}
for _, o in IAInvocacion.Ordenes do
	VALIDAS[o] = true
end

-- La orden que llegó del cliente, si es una de las ocho; si no, nil.
function IAInvocacion.ValidarOrden(valor: unknown): Orden?
	if type(valor) == "string" and VALIDAS[valor] then
		return valor :: Orden
	end
	return nil
end

-- ¿La orden necesita un objetivo que mande el cliente?
function IAInvocacion.PideObjetivo(orden: Orden): boolean
	return orden == "Atacar" or orden == "DefenderAliado"
end

-- ¿Con esta orden la entidad puede buscar o mantener un objetivo?
function IAInvocacion.Pelea(orden: Orden): boolean
	return orden ~= "Pasivo" and orden ~= "Volver" and orden ~= "Seguir" and orden ~= "Retirar"
end

local function finito(n: number?): boolean
	return n ~= nil and n == n and n > -math.huge and n < math.huge
end

-- La acción de este paso.
function IAInvocacion.Decidir(v: Vista, p: Parametros): TipoAccion
	if v.Orden == "Retirar" then
		return "Nada" -- la retira el servidor, no la IA
	end
	if not finito(v.DistDuenio) then
		return "Reubicar" -- sin una distancia sana, junto al dueño
	end
	if v.DistDuenio > p.DistanciaCorrea then
		return "Reubicar"
	end
	if v.Controlado then
		return "Nada"
	end
	if v.Orden == "Volver" then
		return if v.DistDuenio > p.DistanciaSeguir then "Volver" else "Nada"
	end
	local dist = v.DistObjetivo
	local tieneObjetivo = finito(dist)
	-- Con una orden que no pelea, un objetivo que quedó se suelta.
	if tieneObjetivo and not IAInvocacion.Pelea(v.Orden) then
		return "SoltarObjetivo"
	end
	if tieneObjetivo and dist then
		local rango = v.RangoAtaque
		if rango and dist <= rango then
			return if v.AtaqueListo then "Atacar" else "Nada"
		end
		if v.Orden == "Mantener" then
			return "Nada" -- no se mueve: espera que entre al alcance
		end
		-- Sin ataque básico (Buffer/Debuffer): se pone a su distancia y espera
		-- las habilidades que lance el jugador.
		if not rango and dist <= v.DistanciaCombate then
			return "Nada"
		end
		-- No se aleja del dueño más que el enganche persiguiendo.
		if v.DistDuenio > p.DistanciaEnganche then
			return "SoltarObjetivo"
		end
		return "Acercarse"
	end
	if v.Orden == "Mantener" then
		return "Nada"
	end
	return if v.DistDuenio > p.DistanciaSeguir then "Seguir" else "Nada"
end

-- Cadencia del ataque básico: ¿pasó suficiente desde el último?
-- `aceleracion` > 1 ataca más rápido (Frenesí), < 1 más lento (Miasma).
function IAInvocacion.AtaqueListo(ultimo: number, t: number, cadencia: number, aceleracion: number): boolean
	local a = if finito(aceleracion) and aceleracion > 0 then aceleracion else 1
	return t - ultimo >= cadencia / a
end

-- Espera mínima entre órdenes del mismo jugador (anti-spam), en segundos.
IAInvocacion.EsperaOrden = 0.25

return IAInvocacion
