--!strict
-- EstadoInvocacion: el estado de la entidad del Summoner que el servidor le
-- manda a SU dueño para el panel (hito K.3). Puro: lo usan el servidor
-- (armar y comparar) y el cliente (aplicar y rechazar lo viejo), y lo prueba
-- tests/summoner-estado.spec.luau.
--
-- Paquetes (remote `EstadoInvocacion`, solo servidor → cliente):
--   Foto    el estado completo de una entidad (al crearla o reemplazarla).
--   Cambio  solo los campos que cambiaron desde lo último enviado.
--   Ciclo   el estado del ciclo de vida sin entidad (invocando, retirando).
--   Fin     la entidad de esa generación ya no está.
-- Cada paquete trae `SummonId` (único por entidad), `Generacion` (la del
-- ciclo, monótona) y `Secuencia` (monótona por jugador). El cliente rechaza
-- todo lo que sea de una generación anterior, de otra entidad o con una
-- secuencia que ya vio: una respuesta tardía de la entidad anterior nunca
-- vuelve a aparecer en el HUD.
--
-- Todo lo que se muestra lo calcula el servidor; el cliente no deriva
-- estadísticas. Los números se redondean antes de comparar para no mandar
-- un cambio por cada décima de vida.

export type Efecto = { Nombre: string, Porcentaje: number?, Hasta: number }

export type Campos = {
	Nombre: string?,
	Arquetipo: string?,
	Skin: string?,
	Vida: number?,
	VidaMax: number?,
	Mana: number?,
	ManaMax: number?,
	Nivel: number?,
	-- Lo que está haciendo la IA ("Siguiendo", "Atacando", "Navegando"...).
	EstadoIA: string?,
	Orden: string?,
	Objetivo: string?,
	DistanciaDuenio: number?,
	-- Estado del ciclo de vida (Active, Replacing...).
	Ciclo: string?,
	Efectos: { Efecto }?,
}

export type Tipo = "Foto" | "Cambio" | "Ciclo" | "Fin"

export type Paquete = {
	Tipo: Tipo,
	SummonId: string,
	Generacion: number,
	Secuencia: number,
	Campos: Campos?,
	-- Cambio: campos que pasaron a vacío (un objetivo que murió). Una tabla no
	-- puede llevar nil, así que se nombran aparte (revisión del hito K, 4).
	Borrados: { string }?,
}

-- Lo que el cliente tiene (o el servidor sabe que el cliente tiene).
export type Vista = {
	SummonId: string?,
	Generacion: number,
	Secuencia: number,
	Campos: Campos,
	-- Sin entidad: lo que dice el ciclo (nil = nada que mostrar).
	Ciclo: string?,
}

local EstadoInvocacion = {}

-- Campos simples (se comparan por valor). `Efectos` se compara aparte.
local SIMPLES = {
	"Nombre",
	"Arquetipo",
	"Skin",
	"Vida",
	"VidaMax",
	"Mana",
	"ManaMax",
	"Nivel",
	"EstadoIA",
	"Orden",
	"Objetivo",
	"DistanciaDuenio",
	"Ciclo",
}
EstadoInvocacion.CamposSimples = SIMPLES

-- Como mucho estos efectos por paquete (los más largos primero).
EstadoInvocacion.MaxEfectos = 6

-- Frecuencia: un Cambio por jugador como mucho cada `IntervaloCambios` s.
-- Foto, Ciclo y Fin salen siempre (son pocos y no se pueden perder).
EstadoInvocacion.IntervaloCambios = 0.5

function EstadoInvocacion.NuevaVista(): Vista
	return { SummonId = nil, Generacion = 0, Secuencia = 0, Campos = {}, Ciclo = nil }
end

-- Redondeos para que un decimal no dispare un paquete.
function EstadoInvocacion.Normalizar(c: Campos): Campos
	local n = table.clone(c)
	for _, k in { "Vida", "VidaMax", "Mana", "ManaMax", "DistanciaDuenio" } do
		local v = (n :: any)[k]
		if type(v) == "number" then
			(n :: any)[k] = if v == v then math.floor(v + 0.5) else 0
		end
	end
	local efectos = n.Efectos
	if efectos then
		local lista = table.clone(efectos)
		table.sort(lista, function(a: Efecto, b: Efecto)
			if a.Hasta ~= b.Hasta then
				return a.Hasta > b.Hasta
			end
			return a.Nombre < b.Nombre
		end)
		local recorte: { Efecto } = {}
		for i = 1, math.min(#lista, EstadoInvocacion.MaxEfectos) do
			local e = lista[i]
			table.insert(
				recorte,
				{ Nombre = e.Nombre, Porcentaje = e.Porcentaje, Hasta = math.floor(e.Hasta * 10) / 10 }
			)
		end
		n.Efectos = recorte
	end
	return n
end

local function mismosEfectos(a: { Efecto }?, b: { Efecto }?): boolean
	local la: { Efecto } = a or {}
	local lb: { Efecto } = b or {}
	if #la ~= #lb then
		return false
	end
	for i, x in la do
		local y = lb[i]
		if x.Nombre ~= y.Nombre or x.Porcentaje ~= y.Porcentaje or x.Hasta ~= y.Hasta then
			return false
		end
	end
	return true
end

-- Qué cambió entre lo enviado y lo actual (ya normalizados): los campos
-- con valor nuevo y los que pasaron a vacío. nil si nada.
function EstadoInvocacion.Diferencia(antes: Campos, ahora: Campos): (Campos?, { string }?)
	local d: Campos = {}
	local borrados: { string } = {}
	local hay = false
	for _, k in SIMPLES do
		local va, vb = (antes :: any)[k], (ahora :: any)[k]
		if va ~= vb then
			if vb == nil then
				table.insert(borrados, k)
			else
				(d :: any)[k] = vb
			end
			hay = true
		end
	end
	if not mismosEfectos(antes.Efectos, ahora.Efectos) then
		d.Efectos = ahora.Efectos or {}
		hay = true
	end
	if not hay then
		return nil, nil
	end
	return d, if #borrados > 0 then borrados else nil
end

------------------------------------------------------------------------
-- Cliente: aplicar un paquete
------------------------------------------------------------------------

local function esNumero(x: unknown): boolean
	return type(x) == "number" and x == x and x > -math.huge and x < math.huge
end

-- ¿El paquete tiene la forma esperada? (el remote es del servidor, pero el
-- cliente no se rompe con algo inesperado).
function EstadoInvocacion.Valido(p: unknown): boolean
	if type(p) ~= "table" then
		return false
	end
	local t = p :: { [string]: unknown }
	local tipo = t.Tipo
	return (tipo == "Foto" or tipo == "Cambio" or tipo == "Ciclo" or tipo == "Fin")
		and type(t.SummonId) == "string"
		and esNumero(t.Generacion)
		and esNumero(t.Secuencia)
		and (t.Campos == nil or type(t.Campos) == "table")
		and (t.Borrados == nil or type(t.Borrados) == "table")
end

-- Aplica el paquete a la vista. Devuelve si se aceptó. Rechaza:
--   · lo que no tiene forma de paquete;
--   · una secuencia ya vista (duplicado o desordenado);
--   · una generación anterior a la que se muestra;
--   · un Cambio de otra entidad o sin Foto previa;
--   · un Fin de una entidad que no es la que se muestra.
function EstadoInvocacion.Aplicar(v: Vista, p: unknown): boolean
	if not EstadoInvocacion.Valido(p) then
		return false
	end
	local paquete = p :: Paquete
	if paquete.Secuencia <= v.Secuencia then
		return false
	end
	if paquete.Generacion < v.Generacion then
		return false
	end
	if paquete.Tipo == "Foto" then
		v.SummonId = paquete.SummonId
		v.Generacion = paquete.Generacion
		v.Campos = table.clone(paquete.Campos or {})
		v.Ciclo = nil
	elseif paquete.Tipo == "Cambio" then
		if v.SummonId ~= paquete.SummonId or paquete.Generacion ~= v.Generacion then
			return false
		end
		for k, valor in (paquete.Campos or {}) :: { [string]: any } do
			(v.Campos :: any)[k] = valor
		end
		local borrados: { string } = paquete.Borrados or {}
		for _, k in borrados do
			if type(k) == "string" then
				(v.Campos :: any)[k] = nil
			end
		end
	elseif paquete.Tipo == "Fin" then
		if v.SummonId ~= nil and v.SummonId ~= paquete.SummonId then
			return false
		end
		v.SummonId = nil
		v.Generacion = paquete.Generacion
		v.Campos = {}
		v.Ciclo = nil
	else -- Ciclo
		v.Generacion = paquete.Generacion
		local ciclo = paquete.Campos and paquete.Campos.Ciclo
		v.Ciclo = if type(ciclo) == "string" then ciclo else nil
		if v.SummonId ~= paquete.SummonId then
			-- Invocando otra (reemplazo): lo de la anterior ya no vale.
			v.SummonId = nil
			v.Campos = {}
		end
	end
	v.Secuencia = paquete.Secuencia
	return true
end

------------------------------------------------------------------------
-- Servidor: decidir qué mandar
------------------------------------------------------------------------

export type Emisor = {
	Secuencia: number,
	SummonId: string?,
	Generacion: number,
	Enviado: Campos,
	UltimoCambio: number,
	Pendiente: boolean,
}

function EstadoInvocacion.NuevoEmisor(): Emisor
	return { Secuencia = 0, SummonId = nil, Generacion = 0, Enviado = {}, UltimoCambio = -math.huge, Pendiente = false }
end

local function paquete(e: Emisor, tipo: Tipo, id: string, gen: number, campos: Campos?): Paquete
	e.Secuencia += 1
	return { Tipo = tipo, SummonId = id, Generacion = gen, Secuencia = e.Secuencia, Campos = campos }
end

-- Foto de una entidad nueva (o la primera para un cliente).
function EstadoInvocacion.Foto(e: Emisor, id: string, gen: number, campos: Campos, t: number): Paquete
	local n = EstadoInvocacion.Normalizar(campos)
	e.SummonId = id
	e.Generacion = gen
	e.Enviado = n
	e.UltimoCambio = t
	e.Pendiente = false
	return paquete(e, "Foto", id, gen, n)
end

-- El cambio de este paso, si corresponde (hay diferencia y pasó el
-- intervalo). Si hay diferencia pero no pasó el intervalo, queda pendiente
-- y sale en el próximo paso permitido (se juntan los cambios).
function EstadoInvocacion.Cambio(e: Emisor, id: string, gen: number, campos: Campos, t: number): Paquete?
	if e.SummonId ~= id or e.Generacion ~= gen then
		return EstadoInvocacion.Foto(e, id, gen, campos, t)
	end
	local n = EstadoInvocacion.Normalizar(campos)
	local d, borrados = EstadoInvocacion.Diferencia(e.Enviado, n)
	if not d then
		e.Pendiente = false
		return nil
	end
	if t - e.UltimoCambio < EstadoInvocacion.IntervaloCambios then
		e.Pendiente = true
		return nil
	end
	e.Enviado = n
	e.UltimoCambio = t
	e.Pendiente = false
	local p = paquete(e, "Cambio", id, gen, d)
	p.Borrados = borrados
	return p
end

function EstadoInvocacion.Ciclo(e: Emisor, id: string, gen: number, ciclo: string): Paquete
	e.SummonId = nil
	e.Generacion = gen
	e.Enviado = {}
	return paquete(e, "Ciclo", id, gen, { Ciclo = ciclo })
end

function EstadoInvocacion.Fin(e: Emisor, id: string, gen: number): Paquete
	e.SummonId = nil
	e.Generacion = gen
	e.Enviado = {}
	e.Pendiente = false
	return paquete(e, "Fin", id, gen, nil)
end

return EstadoInvocacion
