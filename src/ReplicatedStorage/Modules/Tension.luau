--!strict
-- Tension: la máquina de estados de la cuerda de un arco, con tiempos del
-- servidor. Pura (sin Roblox): el servidor la guarda por jugador
-- (ArqueroManager) y la prueba tests/tension.spec.
--
--   Idle ──Tensar──▶ Drawing ──(Requerida)──▶ Charged
--     ▲                 │  │                    │
--     │             Cancelar Soltar ◀───────────┘
--     │                 ▼  ▼
--     └── Recovering ◀ Cancelled / Releasing ──Confirmar──▶ Recovering
--
-- Reglas que hacen que no se pueda trampear:
--   * los tiempos son SIEMPRE los del servidor (`ahora`); el cliente no manda
--     cuánto tensó;
--   * se suelta una sola vez por tensión: después de Soltar el estado es
--     Releasing y un segundo Soltar se rechaza;
--   * soltar con otra habilidad o con otra arma que la de Tensar se rechaza;
--   * sostener más de `SostenMaximo` la cancela sola (Cancelled).

local Tension = {}

export type Estado = "Idle" | "Drawing" | "Charged" | "Releasing" | "Cancelled" | "Recovering"

export type Tension = {
	Estado: Estado,
	Inicio: number, -- cuándo empezó a tensar
	Habilidad: string?, -- qué habilidad se tensa
	Arma: string?, -- id de la instancia de arma con la que se tensó
	Requerida: number, -- segundos para la carga completa
	Hasta: number, -- fin de Recovering / Cancelled
	Motivo: string?, -- por qué se canceló
}

function Tension.Nueva(): Tension
	return {
		Estado = "Idle",
		Inicio = 0,
		Habilidad = nil,
		Arma = nil,
		Requerida = 0,
		Hasta = 0,
		Motivo = nil,
	}
end

local function finito(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

-- Avanza los estados que dependen del tiempo y devuelve el actual. Una
-- tensión que expira queda Cancelled hasta la próxima lectura (sin
-- recuperación extra: ya esperó de más).
function Tension.Actualizar(t: Tension, ahora: number, sostenMaximo: number): Estado
	if t.Estado == "Drawing" or t.Estado == "Charged" then
		local sostenido = ahora - t.Inicio
		if sostenido > t.Requerida + sostenMaximo then
			t.Estado = "Cancelled"
			t.Motivo = "Expirada"
			t.Hasta = ahora
		elseif sostenido >= t.Requerida then
			t.Estado = "Charged"
		end
	elseif (t.Estado == "Cancelled" or t.Estado == "Recovering") and ahora >= t.Hasta then
		t.Estado = "Idle"
		t.Habilidad = nil
		t.Arma = nil
	end
	return t.Estado
end

-- Empieza a tensar. Solo desde Idle (no se re-tensa encima de otra tensión).
function Tension.Tensar(
	t: Tension,
	ahora: number,
	habilidad: string,
	arma: string,
	requerida: number,
	sostenMaximo: number
): (boolean, string?)
	if not finito(ahora) or not finito(requerida) or requerida < 0 then
		return false, "Tiempo inválido."
	end
	local estado = Tension.Actualizar(t, ahora, sostenMaximo)
	if estado ~= "Idle" then
		return false, if estado == "Recovering" then "Recuperando la cuerda." else "Ya estás tensando."
	end
	t.Estado = "Drawing"
	t.Inicio = ahora
	t.Habilidad = habilidad
	t.Arma = arma
	t.Requerida = requerida
	t.Motivo = nil
	return true, nil
end

-- Cuánto está cargada (0..1) en este instante.
function Tension.Carga(t: Tension, ahora: number): number
	if t.Estado ~= "Drawing" and t.Estado ~= "Charged" then
		return 0
	end
	if t.Requerida <= 0 then
		return 1
	end
	return math.clamp((ahora - t.Inicio) / t.Requerida, 0, 1)
end

-- Suelta la cuerda para disparar `habilidad`. Exige la misma habilidad y la
-- misma arma de Tensar y `minima` segundos sostenidos. Devuelve (ok, carga
-- 0..1, motivo). Si sale bien, el estado queda en Releasing hasta Confirmar;
-- si sale mal por falta de tiempo, la tensión se pierde (Cancelled).
function Tension.Soltar(
	t: Tension,
	ahora: number,
	habilidad: string,
	arma: string,
	minima: number,
	sostenMaximo: number,
	recuperacion: number
): (boolean, number, string?)
	if not finito(ahora) then
		return false, 0, "Tiempo inválido."
	end
	local estado = Tension.Actualizar(t, ahora, sostenMaximo)
	if estado ~= "Drawing" and estado ~= "Charged" then
		return false, 0, if estado == "Releasing" then "Ya soltaste." else "Primero tensá el arco."
	end
	if t.Habilidad ~= habilidad or t.Arma ~= arma then
		Tension.Cancelar(t, ahora, "Cambio", recuperacion)
		return false, 0, "Tensaste para otra cosa."
	end
	local sostenido = ahora - t.Inicio
	if sostenido + 1e-6 < minima then
		Tension.Cancelar(t, ahora, "Corta", recuperacion)
		return false, 0, "Soltaste antes de tiempo."
	end
	local carga = Tension.Carga(t, ahora)
	t.Estado = "Releasing"
	return true, carga, nil
end

-- El disparo de la tensión quedó confirmado (o falló después de soltar): la
-- cuerda entra en recuperación. Releasing no vuelve nunca a Drawing.
function Tension.Confirmar(t: Tension, ahora: number, recuperacion: number)
	if t.Estado == "Releasing" then
		t.Estado = "Recovering"
		t.Hasta = ahora + recuperacion
	end
end

-- Cancela una tensión en curso (muerte, aturdimiento, cambio de arma o de
-- clase, desconexión, movimiento). No hace nada si no había tensión.
function Tension.Cancelar(t: Tension, ahora: number, motivo: string, recuperacion: number): boolean
	if t.Estado ~= "Drawing" and t.Estado ~= "Charged" and t.Estado ~= "Releasing" then
		return false
	end
	t.Estado = "Cancelled"
	t.Motivo = motivo
	t.Hasta = ahora + recuperacion
	return true
end

-- Ballesta: no se tensa. Dispara si pasó su recarga desde el último disparo.
-- `listaEn` es cuándo vuelve a estar cargada; devuelve (ok, listaEn nuevo).
function Tension.SoltarBallesta(listaEn: number, ahora: number, recarga: number): (boolean, number)
	if not finito(ahora) or ahora < listaEn then
		return false, listaEn
	end
	return true, ahora + recarga
end

return Tension
