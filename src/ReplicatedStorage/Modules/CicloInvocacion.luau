--!strict
-- CicloInvocacion: el ciclo de vida de LA invocación de un Summoner, sin
-- Roblox (puro: lo prueban tests/summoner-ciclo.spec.luau).
--
-- Un jugador tiene como mucho UNA entidad. Cada intento de invocar abre una
-- generación nueva (número monótono). Todo lo que llega tarde (el modelo que
-- termina de armarse, la muerte de la anterior, un reembolso) dice de qué
-- generación es; si ya no es la vigente, se descarta. Así nunca revive una
-- generación invalidada ni quedan dos entidades.
--
--   None ──Iniciar──▶ Summoning ──Confirmar──▶ Active
--   Active ──Iniciar (otro arquetipo)──▶ Replacing ──Confirmar──▶ Active
--      (la saliente se destruye AL INICIAR: nunca hay dos; si la nueva
--       falla, el jugador queda sin entidad y se le reembolsa)
--   Summoning/Replacing ──Fallar──▶ None
--   Active ──Retirar──▶ Dismissing ──Terminar──▶ None
--   Active ──Morir────▶ Dead ───────Terminar──▶ None
--   cualquiera ──Cortar──▶ None (muerte del dueño, cambio de clase, zona)
--   cualquiera ──Destruir──▶ Destroyed (el jugador se fue: no se reabre)
--
-- Una operación a la vez: mientras hay una en curso (Summoning, Replacing,
-- Dismissing), otra se rechaza con "OCUPADO" en lugar de apilarse.

export type Estado = "None" | "Summoning" | "Active" | "Replacing" | "Dismissing" | "Dead" | "Destroyed"

export type Ciclo = {
	Estado: Estado,
	-- Generación vigente (0 = nunca invocó). Solo crece.
	Generacion: number,
	-- Arquetipo de la generación vigente (el que está o el que se arma).
	Arquetipo: string?,
	-- Generaciones ya reembolsadas: cada una como mucho una vez.
	Reembolsadas: { [number]: boolean },
	-- Hasta cuándo no se puede invocar otra vez (bloqueo compartido de
	-- reemplazo: alternar arquetipos no burla la recarga).
	BloqueoHasta: number,
}

export type Motivo = "OCUPADO" | "BLOQUEADO" | "DESTRUIDO" | "MISMO" | "SIN_ENTIDAD" | "OBSOLETA"

local CicloInvocacion = {}

local EN_CURSO: { [Estado]: boolean } = { Summoning = true, Replacing = true, Dismissing = true }

function CicloInvocacion.Nuevo(): Ciclo
	return {
		Estado = "None",
		Generacion = 0,
		Arquetipo = nil,
		Reembolsadas = {},
		BloqueoHasta = 0,
	}
end

-- ¿Hay una entidad viva que representa al jugador (para órdenes, barras y
-- habilidades de la entidad)?
function CicloInvocacion.Activa(c: Ciclo): boolean
	return c.Estado == "Active"
end

-- ¿Es esta generación la vigente (y no la de una entidad saliente)?
function CicloInvocacion.Vigente(c: Ciclo, generacion: number): boolean
	return c.Estado ~= "Destroyed" and generacion == c.Generacion
end

-- Lo que diría Iniciar, sin cambiar nada (para rechazar ANTES de cobrar).
function CicloInvocacion.PuedeIniciar(c: Ciclo, arquetipo: string, t: number): Motivo?
	if c.Estado == "Destroyed" then
		return "DESTRUIDO" :: Motivo
	end
	if EN_CURSO[c.Estado] then
		return "OCUPADO" :: Motivo
	end
	if t < c.BloqueoHasta then
		return "BLOQUEADO" :: Motivo
	end
	if c.Estado == "Active" and c.Arquetipo == arquetipo then
		return "MISMO" :: Motivo
	end
	return nil
end

-- Empieza a invocar `arquetipo`. Devuelve la generación nueva y, si había
-- una activa, la saliente (que el que llama destruye YA). O nil y el motivo,
-- sin cambiar nada.
function CicloInvocacion.Iniciar(c: Ciclo, arquetipo: string, t: number, bloqueo: number): (number?, number?, Motivo?)
	local motivo: Motivo? = CicloInvocacion.PuedeIniciar(c, arquetipo, t)
	if motivo then
		return nil, nil, motivo -- "MISMO": ya está esa, invocarla otra vez no hace nada
	end
	local saliente = if c.Estado == "Active" then c.Generacion else nil
	c.Generacion += 1
	c.Arquetipo = arquetipo
	c.Estado = if saliente then "Replacing" else "Summoning"
	c.BloqueoHasta = t + bloqueo
	return c.Generacion, saliente, nil
end

-- El modelo de `generacion` quedó armado y registrado. Si la generación ya
-- no es la vigente (la cortaron mientras se armaba), false: el que llamó
-- destruye lo que armó.
function CicloInvocacion.Confirmar(c: Ciclo, generacion: number): boolean
	if not CicloInvocacion.Vigente(c, generacion) then
		return false
	end
	if c.Estado ~= "Summoning" and c.Estado ~= "Replacing" then
		return false
	end
	c.Estado = "Active"
	return true
end

-- No se pudo armar la generación (sin lugar, sin personaje, error). Queda
-- sin entidad. Devuelve si corresponde reembolsar (una vez por generación).
function CicloInvocacion.Fallar(c: Ciclo, generacion: number): boolean
	if not CicloInvocacion.Vigente(c, generacion) then
		return false
	end
	if c.Estado ~= "Summoning" and c.Estado ~= "Replacing" then
		return false
	end
	c.Estado = "None"
	c.Arquetipo = nil
	c.BloqueoHasta = 0 -- un fallo no castiga con el bloqueo de reemplazo
	return CicloInvocacion.Reembolsar(c, generacion)
end

-- Marca el reembolso de una generación. true solo la primera vez.
function CicloInvocacion.Reembolsar(c: Ciclo, generacion: number): boolean
	if generacion <= 0 or c.Reembolsadas[generacion] then
		return false
	end
	c.Reembolsadas[generacion] = true
	return true
end

-- El jugador la retira (o la sistema: zona prohibida, cambio de clase).
function CicloInvocacion.Retirar(c: Ciclo): (number?, Motivo?)
	if c.Estado == "Destroyed" then
		return nil, "DESTRUIDO"
	end
	if EN_CURSO[c.Estado] then
		return nil, "OCUPADO"
	end
	if c.Estado ~= "Active" then
		return nil, "SIN_ENTIDAD"
	end
	c.Estado = "Dismissing"
	return c.Generacion, nil
end

-- Murió la entidad de `generacion`. Solo cuenta si es la vigente y está
-- activa: la muerte de una saliente durante un reemplazo no toca nada.
function CicloInvocacion.Morir(c: Ciclo, generacion: number): boolean
	if not CicloInvocacion.Vigente(c, generacion) or c.Estado ~= "Active" then
		return false
	end
	c.Estado = "Dead"
	return true
end

-- Terminó de limpiar una retirada o una muerte.
function CicloInvocacion.Terminar(c: Ciclo, generacion: number): boolean
	if not CicloInvocacion.Vigente(c, generacion) then
		return false
	end
	if c.Estado ~= "Dismissing" and c.Estado ~= "Dead" then
		return false
	end
	c.Estado = "None"
	c.Arquetipo = nil
	return true
end

-- El jugador se va o la sesión cierra: invalida todo. Devuelve las
-- generaciones a destruir.
function CicloInvocacion.Destruir(c: Ciclo): { number }
	local lista: { number } = {}
	if c.Estado ~= "Destroyed" then
		if c.Estado ~= "None" and c.Generacion > 0 then
			table.insert(lista, c.Generacion)
		end
	end
	c.Estado = "Destroyed"
	c.Arquetipo = nil
	return lista
end

-- Cortar la entidad sin destruir el ciclo (muerte del dueño, cambio de
-- clase, entrar a una zona sin invocaciones). Devuelve las generaciones a
-- destruir y deja el ciclo en None con un número nuevo, para que lo que esté
-- en vuelo quede obsoleto.
function CicloInvocacion.Cortar(c: Ciclo): { number }
	if c.Estado == "Destroyed" then
		return {}
	end
	local lista: { number } = {}
	if c.Estado ~= "None" and c.Generacion > 0 then
		table.insert(lista, c.Generacion)
	end
	if c.Estado ~= "None" then
		c.Generacion += 1 -- lo que llegue tarde de las anteriores, obsoleto
	end
	c.Estado = "None"
	c.Arquetipo = nil
	return lista
end

return CicloInvocacion
