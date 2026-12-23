--!strict
-- BarrasVisuales: hasta seis barras de tarjetas de skills y pociones por clase
-- (hito de barras expandibles, 13/12). Puro: sin servicios ni Instances; lo
-- usan el servidor (BarrasManager, DataManager) y el cliente (CombatClient),
-- y lo prueban tests/barras-visuales.spec.luau.
--
-- Dos cosas distintas que no hay que mezclar:
--   * DISPONIBILIDAD: todas las habilidades del catálogo propio están
--     disponibles automáticamente; el servidor valida sus requisitos.
--     La barra derivada del Summoner conserva su filtro por invocación.
--   * PRESENTACIÓN (`BarrasVisualesPorClase`, este módulo): en qué fila y
--     botón se ve cada tarjeta. Es solo personalización del HUD: una tarjeta
--     no da permiso para nada.
--
-- Fila 1 conserva sus teclas y muestra 16 tarjetas iniciales por categoría.
-- Desde Version 2 todas las casillas se pueden reorganizar libremente;
-- filas 2 a 6 admiten 16 posiciones sin teclas;
-- pueden repetir tarjetas (comparten la recarga, que es por SkillId).
-- Summoner: su fila 1 la arma la invocación (no se guarda ni se edita).
--
-- Se guarda con claves string ("1".."6", "1".."16") para que un hueco no
-- corte un arreglo al serializar. Las tarjetas son SkillIds estables o
-- referencias `item:<ItemId>` (nunca UIDs de inventario ni cantidades).

local ClassConfig = require(script.Parent.Parent.Configs.ClassConfig)
local ItemCatalog = require(script.Parent.Parent.Configs.ItemCatalog)

type Habilidad = ClassConfig.Habilidad

export type Disposicion = {
	Version: number,
	Visibles: number, -- 1..6
	Barras: { [string]: { [string]: string } }, -- fila -> slot -> ID de tarjeta
}

-- Lo que se dibuja: en perfiles nuevos/legados, primeras tarjetas del catálogo;
-- con disposición v2 se respetan los huecos de barra 1 sin rellenarlos.
-- Filas[f][s] = SkillId o referencia a poción (nil = vacío).
export type Vista = {
	Visibles: number,
	Filas: { { [number]: string } },
}

export type Accion = "Agregar" | "Ocultar" | "Asignar" | "AsignarVacia" | "ColocarPrimera" | "Quitar" | "Mover"

export type Pedido = {
	Accion: Accion,
	Fila: number,
	Slot: number,
	SkillId: string?, -- Nombre legado del campo: SkillId o item:<ItemId>
	Esperado: string?, -- Mover: lo que el cliente ve en (Fila, Slot); "" = vacío
	Fila2: number?,
	Slot2: number?,
	Esperado2: string?,
	Visibles: number?, -- Agregar/Ocultar: cuántas filas ve el cliente
}

local BarrasVisuales = {}

BarrasVisuales.Version = 2
BarrasVisuales.MaxFilas = 6
BarrasVisuales.SlotsPorFila = 16
BarrasVisuales.LargoMaxId = 40
-- Referencias estables, no UIDs ni posiciones físicas del inventario.
local PREFIJO_POCION = "item:"

-- Motivos de rechazo, con el texto que ve el jugador.
BarrasVisuales.Motivos = {
	CLASE = "Tu clase no tiene barras de habilidades.",
	VERSION = "Tus barras se guardaron con una versión más nueva: no se tocan.",
	ACCION = "Pedido inválido.",
	FILA = "Esa barra no existe.",
	SLOT = "Esa posición no existe.",
	OCULTA = "Esa barra está oculta: mostrala con + primero.",
	MAXIMO = "Ya tenés las 6 barras visibles.",
	MINIMO = "La barra principal no se oculta.",
	HABILIDAD = "Esa tarjeta no corresponde a una habilidad o poción permitida.",
	POCION = "Esa poción ya no está disponible en tu inventario.",
	DERIVADA = "La barra principal del Summoner la arma la entidad invocada.",
	DESACTUALIZADO = "Tus barras cambiaron: probá de nuevo.",
	VACIA = "Esa casilla está vacía: no hay nada que mover.",
	OCUPADA = "Esa casilla dejó de estar vacía: elegí otra.",
	SIN_ESPACIO = "No hay casillas vacías disponibles en las barras visibles.",
}

local CLAVES: { string } = {}
for i = 1, BarrasVisuales.SlotsPorFila do
	CLAVES[i] = tostring(i)
end

local ACCIONES: { [string]: Accion } = {
	Agregar = "Agregar",
	Ocultar = "Ocultar",
	Asignar = "Asignar",
	AsignarVacia = "AsignarVacia",
	ColocarPrimera = "ColocarPrimera",
	Quitar = "Quitar",
	Mover = "Mover",
}

local function entero(v: unknown, min: number, max: number): number?
	if typeof(v) ~= "number" then
		return nil
	end
	local n = v :: number
	if n ~= n or n < min or n > max or n ~= math.floor(n) then
		return nil
	end
	return n
end

local function texto(v: unknown, vacioPermitido: boolean): string?
	if typeof(v) ~= "string" then
		return nil
	end
	local s = v :: string
	if #s > BarrasVisuales.LargoMaxId or (#s == 0 and not vacioPermitido) then
		return nil
	end
	return s
end

------------------------------------------------------------------------
-- Catálogo de la clase
------------------------------------------------------------------------

type InfoClase = {
	PorId: { [string]: Habilidad },
	Indice: { [string]: number },
	Fila1: { [string]: boolean }, -- puede ir en la fila 1
	Slots1: number, -- posiciones de la fila 1
	ConBarras: boolean,
	Derivada: boolean,
	Orden: { Habilidad },
}

local cache: { [string]: InfoClase } = {}

local function info(claseId: string?): InfoClase?
	if typeof(claseId) ~= "string" then
		return nil
	end
	local id = claseId :: string
	local hecho = cache[id]
	if hecho then
		return hecho
	end
	-- Clave de vista ("MagoElemental/FIRE"): el catálogo de esa vista. Una
	-- clase elemental sin elemento no tiene tarjetas de habilidad (solo
	-- pociones). El índice sigue siendo el global de la clase.
	local claseBase = ClassConfig.LeerVista(id)
	local def = if claseBase then ClassConfig.Clases[claseBase] else nil
	if not def then
		return nil
	end
	local habilidades = ClassConfig.HabilidadesVista(id)
	local conBarras = def.Barras ~= nil
	local slots1 = if conBarras
		then math.min((def.Barras or 4) * ClassConfig.RanurasPorBarra, BarrasVisuales.SlotsPorFila)
		else math.min(4, #def.Habilidades)
	local i: InfoClase = {
		PorId = {},
		Indice = {},
		Fila1 = {},
		Slots1 = slots1,
		ConBarras = conBarras,
		Derivada = def.BarrasDerivadas == true,
		Orden = habilidades,
	}
	local global: { [string]: number } = {}
	for indice, h in def.Habilidades do
		global[h.Id] = indice
	end
	for orden, h in habilidades do
		local indice = global[h.Id] or orden
		i.PorId[h.Id] = h
		i.Indice[h.Id] = indice
		local cat = h.Categoria or 1
		if (conBarras and cat >= 1 and cat * 4 <= slots1) or (not conBarras and indice <= slots1) then
			i.Fila1[h.Id] = true
		end
	end
	cache[id] = i
	return i
end

-- Posiciones de la fila 1 de una clase (16 con barras, 4 sin barras, 0 si no existe).
function BarrasVisuales.SlotsFila1(claseId: string?): number
	local i = info(claseId)
	return if i then i.Slots1 else 0
end

-- Rango de posiciones de la fila 1 donde puede ir una habilidad.
local function rango1(i: InfoClase, h: Habilidad): (number, number)
	if i.ConBarras then
		local cat = h.Categoria or 1
		return (cat - 1) * 4 + 1, cat * 4
	end
	return 1, i.Slots1
end

-- Bloque (categoría) de una posición de la fila 1; nil = clase sin barras.
function BarrasVisuales.BloqueFila1(claseId: string?, slot: number): number?
	local i = info(claseId)
	if not i or not i.ConBarras then
		return nil
	end
	return (slot - 1) // 4 + 1
end

local function vaEnFila1(i: InfoClase, slot: number, id: string): boolean
	local h = i.PorId[id]
	if not h or not i.Fila1[id] then
		return false
	end
	local desde, hasta = rango1(i, h)
	return slot >= desde and slot <= hasta
end

-- Habilidad que puede ir en una tarjeta de las filas 2-6: de la clase y no
-- del selector (las invocaciones del Summoner viven en su selector).
function BarrasVisuales.Tarjeta(claseId: string?, id: unknown): Habilidad?
	local i = info(claseId)
	local s = texto(id, false)
	if not i or not s then
		return nil
	end
	local h = i.PorId[s]
	if not h or h.Selector then
		return nil
	end
	return h
end

-- Referencias de acceso rápido a pociones, limitadas al catálogo real.
-- El prefijo diferencia ítems de las skills y nunca incorpora una Uid.
function BarrasVisuales.PocionDeTarjeta(referencia: unknown): string?
	local id = texto(referencia, false)
	if not id or string.sub(id, 1, #PREFIJO_POCION) ~= PREFIJO_POCION then
		return nil
	end
	local itemId = string.sub(id, #PREFIJO_POCION + 1)
	local def = ItemCatalog[itemId]
	return if def and def.Tipo == "Consumible" and string.sub(itemId, 1, 6) == "Pocion" then itemId else nil
end

function BarrasVisuales.ReferenciaPocion(itemId: unknown): string?
	if typeof(itemId) ~= "string" then
		return nil
	end
	local referencia = PREFIJO_POCION .. (itemId :: string)
	if #referencia > BarrasVisuales.LargoMaxId then
		return nil
	end
	return if BarrasVisuales.PocionDeTarjeta(referencia) then referencia else nil
end

function BarrasVisuales.TarjetaValida(claseId: string?, referencia: unknown): boolean
	if not info(claseId) then
		return false
	end
	return BarrasVisuales.Tarjeta(claseId, referencia) ~= nil or BarrasVisuales.PocionDeTarjeta(referencia) ~= nil
end

-- Índice de la habilidad en la clase (lo que pide `UsarHabilidad`); 0 si no es.
function BarrasVisuales.Indice(claseId: string?, id: string?): number
	local i = info(claseId)
	if not i or not id then
		return 0
	end
	return i.Indice[id] or 0
end

local function conjunto(lista: { string }): { [string]: boolean }
	local s: { [string]: boolean } = {}
	for _, id in lista do
		s[id] = true
	end
	return s
end

-- ¿La tarjeta se puede usar? Solo una comodidad del cliente: el servidor
-- vuelve a validar todo en `UsarHabilidad` (recarga, maná, estados...).
-- `equipadas` es un argumento de compatibilidad; solamente para el Summoner
-- representa las habilidades de la invocación activa.
function BarrasVisuales.Ejecutable(claseId: string?, id: string?, fila: number, equipadas: { string }): boolean
	local i = info(claseId)
	if not i or not id then
		return false
	end
	local h = i.PorId[id]
	if not h then
		return false
	end
	if fila > 1 and h.Selector then
		return false
	end
	-- El equipamiento manual se eliminó: una tarjeta de la clase siempre
	-- puede intentar usarse, tenga o no una copia en las barras. El servidor
	-- sigue comprobando maná, recarga, estado y restricciones propias.
	-- Summoner es especial: su entidad invocada determina el arquetipo
	-- disponible, y el selector solo se muestra en la barra derivada.
	if i.Derivada then
		return table.find(equipadas, id) ~= nil or (fila == 1 and h.Selector == true)
	end
	return not h.Selector
end

------------------------------------------------------------------------
-- Guardado: saneo de lo que venga del perfil
------------------------------------------------------------------------

-- Disposición guardada de UNA clase, saneada. nil sin datos; con motivo
-- "VERSION" si es de una versión que este código no conoce (no se pisa) o
-- "CLASE" si la clase no existe. Solo lee claves conocidas: claves de más,
-- NaN, números fraccionarios, tablas gigantes o Instances no pasan.
function BarrasVisuales.Sanear(claseId: string?, crudo: unknown): (Disposicion?, string?)
	local i = info(claseId)
	if not i then
		return nil, "CLASE"
	end
	if typeof(crudo) ~= "table" then
		return nil, nil
	end
	local t = crudo :: { [any]: any }
	if t.Version ~= 1 and t.Version ~= BarrasVisuales.Version then
		return nil, "VERSION"
	end
	local d: Disposicion = {
		Version = t.Version,
		Visibles = entero(t.Visibles, 1, BarrasVisuales.MaxFilas) or 1,
		Barras = {},
	}
	local crudas = t.Barras
	if typeof(crudas) ~= "table" then
		return d, nil
	end
	for f = 1, BarrasVisuales.MaxFilas do
		if f == 1 and i.Derivada then
			continue
		end
		local fila = (crudas :: { [any]: any })[CLAVES[f]]
		if typeof(fila) ~= "table" then
			continue
		end
		local salida: { [string]: string } = {}
		local vistos: { [string]: boolean } = {}
		local hay = false
		local max = if f == 1 then i.Slots1 else BarrasVisuales.SlotsPorFila
		for s = 1, max do
			local id = texto((fila :: { [any]: any })[CLAVES[s]], false)
			if not id then
				continue
			end
			local ok = if f == 1
				then BarrasVisuales.TarjetaValida(claseId, id)
					and (t.Version == 2 or (vaEnFila1(i, s, id) and not vistos[id]))
				else BarrasVisuales.TarjetaValida(claseId, id)
			if ok then
				salida[CLAVES[s]] = id
				vistos[id] = true
				hay = true
			end
		end
		if hay then
			d.Barras[CLAVES[f]] = salida
		end
	end
	return d, nil
end

-- Lo que se manda al cliente para la clase actual: la disposición saneada o
-- false (sin datos, versión desconocida o clase inválida).
function BarrasVisuales.ParaCliente(claseId: string?, porClase: unknown): Disposicion | false
	if typeof(porClase) ~= "table" or typeof(claseId) ~= "string" then
		return false
	end
	local d = BarrasVisuales.Sanear(claseId, (porClase :: { [any]: any })[claseId])
	return d or false
end

------------------------------------------------------------------------
-- Vista: guardado + equipado
------------------------------------------------------------------------

local function filasVacias(): { { [number]: string } }
	local filas: { { [number]: string } } = {}
	for f = 1, BarrasVisuales.MaxFilas do
		filas[f] = {}
	end
	return filas
end

-- Perfil sin disposición: una barra visible con las primeras cuatro tarjetas
-- por categoría. El resto del catálogo está disponible desde K y el servidor.
-- Perfil con disposición v2: se respetan todos los huecos explícitos.
function BarrasVisuales.Vista(claseId: string?, d: Disposicion?, equipadas: { string }): Vista
	local i = info(claseId)
	local filas = filasVacias()
	local v: Vista = { Visibles = if d then d.Visibles else 1, Filas = filas }
	if not i then
		v.Visibles = 1
		return v
	end
	if d then
		for f = 1, BarrasVisuales.MaxFilas do
			if f == 1 and i.Derivada then
				continue
			end
			local fila = d.Barras[CLAVES[f]]
			if fila then
				for s = 1, BarrasVisuales.SlotsPorFila do
					local id = fila[CLAVES[s]]
					if id then
						filas[f][s] = id
					end
				end
			end
		end
	end
	if d and d.Version >= 2 and not i.Derivada then
		return v -- huecos explícitos, sin autocompletar al mover
	end
	local eq = conjunto(equipadas)
	local fila1 = filas[1]
	local presentes: { [string]: boolean } = {}
	for _, id in fila1 do
		presentes[id] = true
	end
	for _, h in i.Orden do
		if not eq[h.Id] or presentes[h.Id] or not i.Fila1[h.Id] then
			continue
		end
		local desde, hasta = rango1(i, h)
		local lugar: number? = nil
		for s = desde, hasta do
			if fila1[s] == nil then
				lugar = s
				break
			end
		end
		if not lugar then
			for s = desde, hasta do
				local actual = fila1[s]
				if actual and not eq[actual] then
					lugar = s
					break
				end
			end
		end
		if lugar then
			local viejo = fila1[lugar]
			if viejo then
				presentes[viejo] = nil
			end
			fila1[lugar] = h.Id
			presentes[h.Id] = true
		end
	end
	return v
end

-- Primera casilla disponible, de la barra principal hacia las adicionales,
-- solo entre las barras visibles y sin tocar la barra derivada del Summoner.
-- Única regla compartida por el cliente y la asignación autoritativa.
function BarrasVisuales.PrimerHueco(claseId: string?, d: Disposicion?, disponibles: { string }): (number?, number?)
	local i = info(claseId)
	if not i then
		return nil, nil
	end
	local v = BarrasVisuales.Vista(claseId, d, disponibles)
	for fila = 1, v.Visibles do
		if fila == 1 and i.Derivada then
			continue
		end
		local ultimo = if fila == 1 then i.Slots1 else BarrasVisuales.SlotsPorFila
		for slot = 1, ultimo do
			if v.Filas[fila][slot] == nil then
				return fila, slot
			end
		end
	end
	return nil, nil
end

local function aDisposicion(i: InfoClase, v: Vista): Disposicion
	local d: Disposicion = { Version = BarrasVisuales.Version, Visibles = v.Visibles, Barras = {} }
	for f = 1, BarrasVisuales.MaxFilas do
		if f == 1 and i.Derivada then
			continue
		end
		local salida: { [string]: string } = {}
		local hay = false
		for s = 1, BarrasVisuales.SlotsPorFila do
			local id = v.Filas[f][s]
			if id then
				salida[CLAVES[s]] = id
				hay = true
			end
		end
		if hay then
			d.Barras[CLAVES[f]] = salida
		end
	end
	return d
end

------------------------------------------------------------------------
-- Pedidos del cliente
------------------------------------------------------------------------

-- Arma un pedido con los argumentos del remote; nil si algo no es válido.
--   Agregar / Ocultar: (accion, visiblesQueVeElCliente)
--   Asignar:           (accion, fila, slot, skillId) (reemplazo explícito)
--   AsignarVacia:      (accion, fila, slot, skillId) (nunca reemplaza)
--   ColocarPrimera:    (accion, skillId) (primer hueco visible autoritativo)
--   Quitar:            (accion, fila, slot, skillIdEsperado?)
--   Mover:             (accion, fila, slot, esperado, fila2, slot2, esperado2)
function BarrasVisuales.LeerPedido(
	accion: unknown,
	a: unknown,
	b: unknown,
	c: unknown,
	d: unknown,
	e: unknown,
	f: unknown
): Pedido?
	local nombre = if typeof(accion) == "string" then ACCIONES[accion :: string] else nil
	if not nombre then
		return nil
	end
	local MAXF, MAXS = BarrasVisuales.MaxFilas, BarrasVisuales.SlotsPorFila
	if nombre == "Agregar" or nombre == "Ocultar" then
		local vis = entero(a, 1, MAXF)
		return if vis then { Accion = nombre, Fila = 1, Slot = 1, Visibles = vis } else nil
	end
	if nombre == "ColocarPrimera" then
		local id = texto(a, false)
		return if id then { Accion = nombre, Fila = 1, Slot = 1, SkillId = id } else nil
	end
	local fila, slot = entero(a, 1, MAXF), entero(b, 1, MAXS)
	if not fila or not slot then
		return nil
	end
	if nombre == "Asignar" or nombre == "AsignarVacia" then
		local id = texto(c, false)
		return if id then { Accion = nombre, Fila = fila, Slot = slot, SkillId = id } else nil
	elseif nombre == "Quitar" then
		-- Compatibilidad con pedidos antiguos sin esperado; los nuevos
		-- incluyen SkillId para no quitar otra tarjeta por una carrera.
		local esperado = if c == nil then nil else texto(c, false)
		if c ~= nil and not esperado then
			return nil
		end
		return { Accion = nombre, Fila = fila, Slot = slot, Esperado = esperado }
	end
	local esperado, fila2, slot2, esperado2 = texto(c, true), entero(d, 1, MAXF), entero(e, 1, MAXS), texto(f, true)
	if esperado == nil or not fila2 or not slot2 or esperado2 == nil then
		return nil
	end
	local mover: Pedido = {
		Accion = "Mover",
		Fila = fila,
		Slot = slot,
		Esperado = esperado,
		Fila2 = fila2,
		Slot2 = slot2,
		Esperado2 = esperado2,
	}
	return mover
end

-- Aplica un pedido a la disposición guardada de una clase. Devuelve la nueva
-- disposición (para guardar tal cual) o nil y el motivo. Todo en una sola
-- operación: un intercambio nunca deja una tarjeta perdida a mitad de camino.
-- Pedidos repetidos son seguros: Agregar/Ocultar llevan cuántas filas ve el
-- cliente y Mover lo que ve en cada posición; si no coincide, DESACTUALIZADO.
function BarrasVisuales.Aplicar(
	claseId: string?,
	crudo: unknown,
	equipadas: { string },
	p: Pedido
): (Disposicion?, string?)
	local i = info(claseId)
	if not i then
		return nil, "CLASE"
	end
	local d, motivo = BarrasVisuales.Sanear(claseId, crudo)
	if motivo then
		return nil, motivo
	end
	local v = BarrasVisuales.Vista(claseId, d, equipadas)
	local MAXF, MAXS = BarrasVisuales.MaxFilas, BarrasVisuales.SlotsPorFila

	if p.Accion == "Agregar" or p.Accion == "Ocultar" then
		if p.Visibles ~= v.Visibles then
			return nil, "DESACTUALIZADO"
		end
		if p.Accion == "Agregar" then
			if v.Visibles >= MAXF then
				return nil, "MAXIMO"
			end
			v.Visibles += 1
		else
			if v.Visibles <= 1 then
				return nil, "MINIMO"
			end
			v.Visibles -= 1 -- las tarjetas de la fila que se oculta quedan guardadas
		end
		return aDisposicion(i, v), nil
	end

	local function posicionValida(f: number, s: number): string?
		if f < 1 or f > MAXF then
			return "FILA"
		end
		if s < 1 or s > (if f == 1 then i.Slots1 else MAXS) then
			return "SLOT"
		end
		if f > v.Visibles then
			return "OCULTA"
		end
		if f == 1 and i.Derivada then
			return "DERIVADA"
		end
		return nil
	end

	if p.Accion == "ColocarPrimera" then
		if not BarrasVisuales.TarjetaValida(claseId, p.SkillId) then
			return nil, "HABILIDAD"
		end
		local fila, slot = BarrasVisuales.PrimerHueco(claseId, d, equipadas)
		if not fila or not slot then
			return nil, "SIN_ESPACIO"
		end
		v.Filas[fila][slot] = p.SkillId :: string
		return aDisposicion(i, v), nil
	end

	local error1 = posicionValida(p.Fila, p.Slot)
	if error1 then
		return nil, error1
	end

	if p.Accion == "Asignar" or p.Accion == "AsignarVacia" then
		if p.Accion == "AsignarVacia" and v.Filas[p.Fila][p.Slot] ~= nil then
			return nil, "OCUPADA"
		end
		if not BarrasVisuales.TarjetaValida(claseId, p.SkillId) then
			return nil, "HABILIDAD"
		end
		v.Filas[p.Fila][p.Slot] = p.SkillId :: string
		return aDisposicion(i, v), nil
	elseif p.Accion == "Quitar" then
		local id = v.Filas[p.Fila][p.Slot]
		if p.Esperado ~= nil and id ~= p.Esperado then
			return nil, "DESACTUALIZADO"
		end
		if not id then
			return nil, "VACIA"
		end
		v.Filas[p.Fila][p.Slot] = nil
		return aDisposicion(i, v), nil
	elseif p.Accion == "Mover" then
		local f2, s2 = p.Fila2, p.Slot2
		if not f2 or not s2 then
			return nil, "ACCION"
		end
		local error2 = posicionValida(f2, s2)
		if error2 then
			return nil, error2
		end
		local a, b = v.Filas[p.Fila][p.Slot], v.Filas[f2][s2]
		if (a or "") ~= p.Esperado or (b or "") ~= p.Esperado2 then
			return nil, "DESACTUALIZADO"
		end
		v.Filas[p.Fila][p.Slot], v.Filas[f2][s2] = b, a
		return aDisposicion(i, v), nil
	end
	return nil, "ACCION"
end

------------------------------------------------------------------------
-- Arrastrar y soltar (editor ✎)
------------------------------------------------------------------------

-- Qué se arrastra: una tarjeta de una casilla, o una habilidad del catálogo.
export type Origen = {
	Tipo: "Tarjeta" | "Catalogo",
	Fila: number?, -- Tarjeta
	Slot: number?, -- Tarjeta
	SkillId: string?, -- Catalogo
}

export type ResultadoArrastre = "Pedir" | "Nada" | "Invalido"

-- Qué pasa al soltar `origen` en (fila, slot): "Nada" (misma casilla o la
-- misma habilidad), "Invalido" con el motivo, o "Pedir" con los argumentos
-- exactos de `BarraVisualEditar` (Mover con lo que se ve en cada casilla, o
-- Asignar). La validez la decide `Aplicar`, la MISMA función que corre el
-- servidor: lo que acá se ve válido el servidor lo acepta, y al revés (el
-- servidor igual vuelve a validar todo).
function BarrasVisuales.Arrastre(
	claseId: string?,
	d: Disposicion?,
	equipadas: { string },
	origen: Origen,
	fila: number,
	slot: number
): (ResultadoArrastre, { any }?, string?)
	if not info(claseId) then
		return "Invalido", nil, "CLASE"
	end
	local v = BarrasVisuales.Vista(claseId, d, equipadas)
	local destino = if v.Filas[fila] then v.Filas[fila][slot] else nil
	local args: { any }
	if origen.Tipo == "Tarjeta" then
		local f0, s0 = origen.Fila, origen.Slot
		if not f0 or not s0 or not v.Filas[f0] then
			return "Invalido", nil, "ACCION"
		end
		if f0 == fila and s0 == slot then
			return "Nada", nil, nil
		end
		local id = v.Filas[f0][s0]
		if not id then
			return "Invalido", nil, "VACIA"
		end
		args = { "Mover", f0, s0, id, fila, slot, destino or "" }
	else
		local id = origen.SkillId
		if not id then
			return "Invalido", nil, "ACCION"
		end
		if destino == id then
			return "Nada", nil, nil
		end
		args = { "Asignar", fila, slot, id }
	end
	local pedido = BarrasVisuales.LeerPedido(table.unpack(args, 1, 7))
	if not pedido then
		return "Invalido", nil, "ACCION"
	end
	local _, motivo = BarrasVisuales.Aplicar(claseId, d, equipadas, pedido)
	if motivo then
		return "Invalido", nil, motivo
	end
	return "Pedir", args, nil
end

-- Quitar una tarjeta del HUD. Este pedido no desequipa la habilidad real.
-- Usado por clic derecho y por soltar una tarjeta fuera de las barras.
-- La identidad esperada impide borrar una distinta tras un DataSync tardío.
function BarrasVisuales.VaciarTarjeta(
	claseId: string?,
	d: Disposicion?,
	equipadas: { string },
	fila: number,
	slot: number,
	esperado: string
): (ResultadoArrastre, { any }?, string?)
	if not info(claseId) then
		return "Invalido", nil, "CLASE"
	end
	local pedido = BarrasVisuales.LeerPedido("Quitar", fila, slot, esperado)
	if not pedido then
		return "Invalido", nil, "ACCION"
	end
	local vista = BarrasVisuales.Vista(claseId, d, equipadas)
	local actual = if vista.Filas[fila] then vista.Filas[fila][slot] else nil
	if not actual then
		return "Invalido", nil, "VACIA"
	end
	if actual ~= esperado then
		return "Invalido", nil, "DESACTUALIZADO"
	end
	local _, motivo = BarrasVisuales.Aplicar(claseId, d, equipadas, pedido)
	if motivo then
		return "Invalido", nil, motivo
	end
	local args: { any } = { "Quitar", fila, slot, esperado }
	return "Pedir", args, nil
end

return BarrasVisuales
