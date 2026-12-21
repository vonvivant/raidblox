--!strict
-- ReglasVentanas: la parte pura del gestor universal de ventanas (20/12).
-- Sin instancias de Roblox: geometría, límites, normalización para guardar,
-- validación de lo guardado, orden visual y el limitador de guardados. La usan
-- VentanaManager (cliente) y DataManager (servidor, para validar), y las
-- pruebas de tests/ventanas-reglas.spec.luau.
--
-- Unidades: la geometría (`Geo`) está en unidades LOCALES de la ScreenGui de
-- la ventana (píxeles de pantalla divididos por el UIScale que la afecte) y
-- con origen en la esquina superior izquierda del área útil de esa ScreenGui
-- (que ya descuenta la barra de Roblox y el área segura según su configuración:
-- acá no se suma ni se resta ningún inset). Lo guardado (`Guardada`) está
-- normalizado contra esa área: el centro y el tamaño como fracciones, así la
-- misma disposición sirve en otra resolución.

local ReglasVentanas = {}

export type Geo = { X: number, Y: number, W: number, H: number }
export type Area = { W: number, H: number }
export type Limites = {
	MinW: number,
	MinH: number,
	MaxW: number?, -- sin valor: el área
	MaxH: number?,
	Proporcion: number?, -- ancho / alto fijo, solo si la ventana lo declara
}
export type Borde = "I" | "D" | "A" | "B" | "AI" | "AD" | "BI" | "BD"
export type Guardada = { X: number, Y: number, W: number, H: number, Max: boolean? }
export type PerfilPantalla = "Escritorio" | "Movil"

local BORDES: { Borde } = { "I", "D", "A", "B", "AI", "AD", "BI", "BD" }
ReglasVentanas.Bordes = BORDES
ReglasVentanas.Perfiles = { Escritorio = true, Movil = true } :: { [string]: boolean }
-- Ventanas guardadas por perfil de pantalla (hay unas 30; holgura para las
-- que vengan). Lo que pase de esto el servidor lo rechaza.
ReglasVentanas.MaxGuardadas = 64
-- Fracción mínima del área para un tamaño guardado (lo menor es basura).
ReglasVentanas.FraccionMinima = 0.02
-- Margen de la ventana maximizada respecto del borde del área.
ReglasVentanas.MargenMaximizada = 8

local function finito(n: any): boolean
	return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end
ReglasVentanas.Finito = finito

-- clamp que no falla si lo > hi (gana lo): las cuentas de límites pueden
-- cruzarse en pantallas más chicas que el mínimo.
local function entre(v: number, lo: number, hi: number): number
	return math.max(lo, math.min(hi, v))
end

-- Tamaños efectivos para un área: el mínimo nunca supera el área (modo
-- compacto: una pantalla más chica que el mínimo habitual achica el mínimo,
-- así la ventana entra entera con su título, su X y sus bordes) y el máximo
-- nunca la supera tampoco.
function ReglasVentanas.Tamanos(lim: Limites, area: Area): (number, number, number, number)
	local aw, ah = math.max(1, area.W), math.max(1, area.H)
	local maxW = math.min(if lim.MaxW and finito(lim.MaxW) then lim.MaxW else aw, aw)
	local maxH = math.min(if lim.MaxH and finito(lim.MaxH) then lim.MaxH else ah, ah)
	local minW = math.min(math.max(1, lim.MinW), aw)
	local minH = math.min(math.max(1, lim.MinH), ah)
	return math.min(minW, maxW), math.min(minH, maxH), maxW, maxH
end

-- Una ventana del tamaño dado, centrada.
function ReglasVentanas.Centrada(w: number, h: number, area: Area): Geo
	return { X = (area.W - w) / 2, Y = (area.H - h) / 2, W = w, H = h }
end

-- Lleva cualquier geometría a una válida: tamaño entre mínimo y máximo (con
-- la proporción si la hay) y la ventana ENTERA dentro del área. Lo no finito
-- (NaN, infinito) se reemplaza por una ventana mínima centrada.
function ReglasVentanas.Ajustar(geo: Geo, area: Area, lim: Limites): Geo
	local minW, minH, maxW, maxH = ReglasVentanas.Tamanos(lim, area)
	local w = if finito(geo.W) then entre(geo.W, minW, maxW) else minW
	local h = if finito(geo.H) then entre(geo.H, minH, maxH) else minH
	local p = lim.Proporcion
	if p and finito(p) and p > 0 then
		-- Manda el ancho; si el alto resultante no entra, manda el alto.
		h = w / p
		if h > maxH or h < minH then
			h = entre(h, minH, maxH)
			w = entre(h * p, minW, maxW)
		end
	end
	local x = if finito(geo.X) then geo.X else (area.W - w) / 2
	local y = if finito(geo.Y) then geo.Y else (area.H - h) / 2
	return {
		X = entre(x, 0, math.max(0, area.W - w)),
		Y = entre(y, 0, math.max(0, area.H - h)),
		W = w,
		H = h,
	}
end

-- Arrastre por el título: la ventana sigue al puntero conservando el
-- desplazamiento inicial (se trabaja con el delta desde el comienzo, nunca con
-- la posición absoluta del puntero: no hay salto al empezar).
function ReglasVentanas.Mover(inicial: Geo, dx: number, dy: number, area: Area, lim: Limites): Geo
	if not finito(dx) or not finito(dy) then
		return ReglasVentanas.Ajustar(inicial, area, lim)
	end
	return ReglasVentanas.Ajustar({ X = inicial.X + dx, Y = inicial.Y + dy, W = inicial.W, H = inicial.H }, area, lim)
end

-- Redimensionar desde un borde o esquina. El lado opuesto queda fijo: desde
-- la izquierda o arriba se corre la posición para que el borde derecho o de
-- abajo no se mueva. Respeta mínimos, máximos y el área.
function ReglasVentanas.Redimensionar(inicial: Geo, borde: Borde, dx: number, dy: number, area: Area, lim: Limites): Geo
	if not finito(dx) or not finito(dy) then
		return ReglasVentanas.Ajustar(inicial, area, lim)
	end
	local minW, minH, maxW, maxH = ReglasVentanas.Tamanos(lim, area)
	local x, y, w, h = inicial.X, inicial.Y, inicial.W, inicial.H
	local izq = borde == "I" or borde == "AI" or borde == "BI"
	local der = borde == "D" or borde == "AD" or borde == "BD"
	local arr = borde == "A" or borde == "AI" or borde == "AD"
	local aba = borde == "B" or borde == "BI" or borde == "BD"
	if izq then
		local derecha = x + w
		local nx = entre(x + dx, math.max(0, derecha - maxW), derecha - minW)
		x, w = nx, derecha - nx
	elseif der then
		w = entre(w + dx, minW, math.min(maxW, area.W - x))
	end
	if arr then
		local abajo = y + h
		local ny = entre(y + dy, math.max(0, abajo - maxH), abajo - minH)
		y, h = ny, abajo - ny
	elseif aba then
		h = entre(h + dy, minH, math.min(maxH, area.H - y))
	end
	local p = lim.Proporcion
	if p and finito(p) and p > 0 then
		-- Con proporción fija: manda el eje que se arrastró (en una esquina,
		-- el ancho) y el otro se acomoda desde el lado fijo.
		if izq or der then
			local nh = w / p
			if arr then
				y = y + h - nh
			end
			h = nh
		else
			local nw = h * p
			if izq then
				x = x + w - nw
			end
			w = nw
		end
	end
	return ReglasVentanas.Ajustar({ X = x, Y = y, W = w, H = h }, area, lim)
end

-- Maximizada: toda el área útil menos un margen (respetando el máximo
-- declarado y la proporción, centrada).
function ReglasVentanas.Maximizada(area: Area, lim: Limites): Geo
	local m = ReglasVentanas.MargenMaximizada
	local _, _, maxW, maxH = ReglasVentanas.Tamanos(lim, area)
	local w = math.min(maxW, math.max(1, area.W - 2 * m))
	local h = math.min(maxH, math.max(1, area.H - 2 * m))
	return ReglasVentanas.Ajustar(ReglasVentanas.Centrada(w, h, area), area, lim)
end

local function redondear(n: number): number
	return math.round(n * 10000) / 10000
end

-- Para guardar: centro y tamaño como fracción del área (4 decimales).
function ReglasVentanas.Normalizar(geo: Geo, area: Area, maximizada: boolean?): Guardada
	local aw, ah = math.max(1, area.W), math.max(1, area.H)
	return {
		X = redondear(entre((geo.X + geo.W / 2) / aw, 0, 1)),
		Y = redondear(entre((geo.Y + geo.H / 2) / ah, 0, 1)),
		W = redondear(entre(geo.W / aw, ReglasVentanas.FraccionMinima, 1)),
		H = redondear(entre(geo.H / ah, ReglasVentanas.FraccionMinima, 1)),
		Max = if maximizada then true else nil,
	}
end

-- De lo guardado a una geometría válida en el área de AHORA: si no entra
-- (otra resolución, otro dispositivo, datos viejos), se ajusta; nunca queda
-- una ventana inaccesible.
function ReglasVentanas.Desnormalizar(g: Guardada, area: Area, lim: Limites): Geo
	local w, h = g.W * area.W, g.H * area.H
	return ReglasVentanas.Ajustar({ X = g.X * area.W - w / 2, Y = g.Y * area.H - h / 2, W = w, H = h }, area, lim)
end

-- Valida lo que llega del cliente (servidor) o lo que viene del perfil
-- (cliente). Devuelve una copia limpia o nil.
function ReglasVentanas.ValidarGuardada(v: any): Guardada?
	if typeof(v) ~= "table" then
		return nil
	end
	local x, y, w, h, max = v.X, v.Y, v.W, v.H, v.Max
	if not (finito(x) and finito(y) and finito(w) and finito(h)) then
		return nil
	end
	if x < 0 or x > 1 or y < 0 or y > 1 then
		return nil
	end
	if w < ReglasVentanas.FraccionMinima or w > 1 or h < ReglasVentanas.FraccionMinima or h > 1 then
		return nil
	end
	if max ~= nil and typeof(max) ~= "boolean" then
		return nil
	end
	-- Solo las claves conocidas: nada más entra al perfil.
	for k in v do
		if k ~= "X" and k ~= "Y" and k ~= "W" and k ~= "H" and k ~= "Max" then
			return nil
		end
	end
	return {
		X = redondear(x),
		Y = redondear(y),
		W = redondear(w),
		H = redondear(h),
		Max = if max == true then true else nil,
	}
end

-- Escribe (o borra, con `valor = nil`) la ventana `id` del perfil de
-- pantalla `perfil` en la tabla de Ajustes.Ventanas. Valida todo y respeta el
-- tope. Devuelve (ok, tabla nueva o nil si quedó vacía); si no es ok, la tabla
-- de entrada no se tocó. La usa DataManager.SetVentana.
function ReglasVentanas.Escribir(todas: any, perfil: any, id: any, valor: any): (boolean, any)
	if not ReglasVentanas.Perfiles[perfil] or not ReglasVentanas.IdValido(id) then
		return false, todas
	end
	local limpia: Guardada? = nil
	if valor ~= nil then
		limpia = ReglasVentanas.ValidarGuardada(valor)
		if not limpia then
			return false, todas
		end
	end
	local nuevas: { [string]: { [string]: Guardada } } = {}
	if typeof(todas) == "table" then
		for p, mapa in todas do
			-- Solo lo que valida sobrevive (un perfil viejo con basura se limpia).
			if ReglasVentanas.Perfiles[p] and typeof(mapa) == "table" then
				local copia: { [string]: Guardada } = {}
				for k, g in mapa do
					local valida: Guardada? = if ReglasVentanas.IdValido(k)
						then ReglasVentanas.ValidarGuardada(g)
						else nil
					if valida then
						copia[k] = valida
					end
				end
				nuevas[p] = copia
			end
		end
	end
	local delPerfil: { [string]: Guardada } = nuevas[perfil] or {}
	if limpia and delPerfil[id] == nil then
		local n = 0
		for _, _g in pairs(delPerfil) do
			n += 1
		end
		if n >= ReglasVentanas.MaxGuardadas then
			return false, todas
		end
	end
	if limpia then
		delPerfil[id] = limpia
	else
		delPerfil[id] = nil
	end
	if next(delPerfil) ~= nil then
		nuevas[perfil] = delPerfil
	else
		nuevas[perfil] = nil
	end
	return true, if next(nuevas) then nuevas else nil
end

-- Identificador estable de una ventana: letras, números y _ (1 a 32).
function ReglasVentanas.IdValido(id: any): boolean
	return typeof(id) == "string" and #id >= 1 and #id <= 32 and string.match(id, "^[%w_]+$") ~= nil
end

-- Id a partir de un título («🛡 Administración» → "Administracion"). Solo
-- para ventanas que no declaran el suyo: el título está escrito en el código,
-- así que es estable entre sesiones.
function ReglasVentanas.IdDeTitulo(titulo: string): string
	local limpio = titulo
	local acentos: { [string]: string } = {
		["á"] = "a",
		["é"] = "e",
		["í"] = "i",
		["ó"] = "o",
		["ú"] = "u",
		["ñ"] = "n",
		["Á"] = "A",
		["É"] = "E",
		["Í"] = "I",
		["Ó"] = "O",
		["Ú"] = "U",
		["Ñ"] = "N",
	}
	for desde, hacia in acentos do
		limpio = string.gsub(limpio, desde, hacia)
	end
	limpio = string.gsub(limpio, "[^%w]", "")
	if limpio == "" then
		limpio = "Ventana"
	end
	return string.sub(limpio, 1, 32)
end

-- Disposición por tipo de pantalla: una táctil sin teclado guarda aparte, así
-- un móvil no pisa la del monitor grande (ni al revés).
function ReglasVentanas.PerfilPantalla(tactilSinTeclado: boolean): PerfilPantalla
	return if tactilSinTeclado then "Movil" else "Escritorio"
end

-- Grosor de las zonas de borde para redimensionar (unidades locales).
function ReglasVentanas.GrosorBorde(tactil: boolean): number
	return if tactil then 22 else 10
end

------------------------------------------------------------------------
-- Orden visual (traer al frente)
------------------------------------------------------------------------
-- Una pila de grupos (las ScreenGui con ventanas). Enfocar sube uno al tope
-- de una banda de DisplayOrder [Base, Tope]; si la banda se llena, se vuelve a
-- numerar compacta. Lo que vive por encima de la banda (muerte, arrastre de
-- tarjetas, confirmaciones críticas) nunca queda tapado.

export type Pila = { Base: number, Tope: number, Orden: { string } }

function ReglasVentanas.NuevaPila(base: number, tope: number): Pila
	return { Base = base, Tope = tope, Orden = {} }
end

-- Devuelve el DisplayOrder de cada grupo después de enfocar `id`.
function ReglasVentanas.Enfocar(p: Pila, id: string): { [string]: number }
	local i = table.find(p.Orden, id)
	if i then
		table.remove(p.Orden, i)
	end
	table.insert(p.Orden, id)
	-- Más grupos que lugares en la banda: los más viejos comparten la base.
	local lugares = p.Tope - p.Base + 1
	local desde = math.max(0, #p.Orden - lugares)
	local salida: { [string]: number } = {}
	for k, g in p.Orden do
		salida[g] = p.Base + math.max(0, k - 1 - desde)
	end
	return salida
end

function ReglasVentanas.Quitar(p: Pila, id: string)
	local i = table.find(p.Orden, id)
	if i then
		table.remove(p.Orden, i)
	end
end

------------------------------------------------------------------------
-- Operación de puntero (una a la vez)
------------------------------------------------------------------------

export type Operacion = {
	Ventana: string,
	Tipo: "Mover" | Borde,
	Puntero: any, -- el InputObject del toque, o "Mouse"
	InicioX: number,
	InicioY: number,
	Geo0: Geo,
}

-- Calcula la geometría para la posición actual del puntero (en píxeles de
-- pantalla; `escala` es el UIScale efectivo para pasar a unidades locales).
function ReglasVentanas.Aplicar(op: Operacion, x: number, y: number, escala: number, area: Area, lim: Limites): Geo
	local e = if finito(escala) and escala > 0 then escala else 1
	local dx, dy = (x - op.InicioX) / e, (y - op.InicioY) / e
	if op.Tipo == "Mover" then
		return ReglasVentanas.Mover(op.Geo0, dx, dy, area, lim)
	end
	return ReglasVentanas.Redimensionar(op.Geo0, op.Tipo :: Borde, dx, dy, area, lim)
end

------------------------------------------------------------------------
-- Limitador de guardados
------------------------------------------------------------------------
-- Nunca se guarda por píxel: una ventana se marca al TERMINAR un arrastre o
-- un cambio de tamaño, y se envía como mucho una vez por intervalo (lo último
-- marcado gana). Si el envío falla, la disposición en pantalla no cambia.

export type Guardador = {
	Intervalo: number,
	Pendientes: { [string]: { Valor: Guardada?, Desde: number } },
	Ultimo: { [string]: number },
}

function ReglasVentanas.NuevoGuardador(intervalo: number): Guardador
	return { Intervalo = intervalo, Pendientes = {}, Ultimo = {} }
end

-- `valor = nil` pide borrar lo guardado (restaurar a lo predeterminado).
function ReglasVentanas.Marcar(g: Guardador, clave: string, valor: Guardada?, ahora: number)
	g.Pendientes[clave] = { Valor = valor, Desde = ahora }
end

-- Lo que toca mandar ahora (y lo saca de pendientes).
function ReglasVentanas.ParaEnviar(g: Guardador, ahora: number): { { Clave: string, Valor: Guardada? } }
	local salida = {}
	for clave, p in g.Pendientes do
		if ahora - (g.Ultimo[clave] or -math.huge) >= g.Intervalo then
			table.insert(salida, { Clave = clave, Valor = p.Valor })
		end
	end
	table.sort(salida, function(a, b)
		return a.Clave < b.Clave
	end)
	for _, s in salida do
		g.Pendientes[s.Clave] = nil
		g.Ultimo[s.Clave] = ahora
	end
	return salida
end

------------------------------------------------------------------------
-- Organización rápida (21/12): presets, clase de pantalla, ayudas
------------------------------------------------------------------------
-- Los presets devuelven una Geo común y corriente: el gestor la guarda con
-- Normalizar igual que un arrastre. No hay un segundo sistema de geometría.

export type Preset = "Izquierda" | "Centro" | "Derecha" | "Original" | "Compacto" | "Mediano" | "Completa"
export type ClasePantalla = "Escritorio" | "Tablet" | "Telefono"
export type Dispositivo = "Teclado" | "Mando" | "Tactil"

ReglasVentanas.Presets = {
	Posicion = { "Izquierda", "Centro", "Derecha", "Original" } :: { Preset },
	Tamano = { "Compacto", "Mediano", "Completa" } :: { Preset },
}
ReglasVentanas.NombrePreset = {
	Izquierda = "Izquierda",
	Centro = "Centro",
	Derecha = "Derecha",
	Original = "Original",
	Compacto = "Compacto",
	Mediano = "Mediano",
	Completa = "Pantalla completa",
} :: { [string]: string }
-- Margen entre ventanas y contra el borde en los presets.
ReglasVentanas.MargenPreset = 8
-- Ancho debajo del cual una media pantalla deja de leerse (unidades locales).
ReglasVentanas.AnchoLegible = 360
-- Lado corto (unidades locales) desde el que una pantalla táctil es tablet.
ReglasVentanas.LadoTablet = 520
-- Fracciones del área para Mediano.
ReglasVentanas.Mediano = { W = 0.62, H = 0.72 }

-- Qué tipo de pantalla es, para elegir qué presets ofrecer. Sin táctil:
-- escritorio (también consola: se guarda en el perfil Escritorio).
function ReglasVentanas.ClasePantalla(area: Area, tactil: boolean): ClasePantalla
	if not tactil then
		return "Escritorio"
	end
	local corto = math.min(area.W, area.H)
	return if finito(corto) and corto >= ReglasVentanas.LadoTablet then "Tablet" else "Telefono"
end

-- ¿Entran dos ventanas lado a lado, cada una legible y sobre su mínimo?
function ReglasVentanas.PuedeDividir(area: Area, lim: Limites): boolean
	local m = ReglasVentanas.MargenPreset
	local mitad = (area.W - 3 * m) / 2
	local minW = ReglasVentanas.Tamanos(lim, area)
	return finito(mitad) and mitad >= math.max(lim.MinW, ReglasVentanas.AnchoLegible) and mitad >= minW
end

-- Los presets que se ofrecen en esta pantalla. En el teléfono nada de mitades
-- ni de ventanas chicas: grandes y pantalla completa.
function ReglasVentanas.PresetsDisponibles(clase: ClasePantalla, area: Area, lim: Limites): ({ Preset }, { Preset })
	local pos: { Preset } = {}
	local tam: { Preset } = {}
	local dividir = clase ~= "Telefono" and ReglasVentanas.PuedeDividir(area, lim)
	for _, p in ReglasVentanas.Presets.Posicion do
		if (p ~= "Izquierda" and p ~= "Derecha") or dividir then
			table.insert(pos, p)
		end
	end
	for _, p in ReglasVentanas.Presets.Tamano do
		if p ~= "Compacto" or clase ~= "Telefono" then
			table.insert(tam, p)
		end
	end
	return pos, tam
end

-- La geometría de un preset. `actual`: la de ahora (su centro y tamaño se
-- conservan donde corresponde); `inicial`: la original de la ventana.
-- Devuelve la Geo ya ajustada y si queda maximizada.
function ReglasVentanas.Preset(nombre: string, actual: Geo, inicial: Geo, area: Area, lim: Limites): (Geo, boolean)
	local m = ReglasVentanas.MargenPreset
	local minW, minH, maxW, maxH = ReglasVentanas.Tamanos(lim, area)
	local base = ReglasVentanas.Ajustar(actual, area, lim)
	local cx, cy = base.X + base.W / 2, base.Y + base.H / 2
	local function centradaEn(w: number, h: number): Geo
		return ReglasVentanas.Ajustar({ X = cx - w / 2, Y = cy - h / 2, W = w, H = h }, area, lim)
	end
	if nombre == "Completa" then
		return ReglasVentanas.Maximizada(area, lim), true
	elseif nombre == "Original" then
		return ReglasVentanas.Ajustar(inicial, area, lim), false
	elseif nombre == "Centro" then
		return ReglasVentanas.Ajustar(ReglasVentanas.Centrada(base.W, base.H, area), area, lim), false
	elseif nombre == "Compacto" then
		return centradaEn(minW, minH), false
	elseif nombre == "Mediano" then
		return centradaEn(
			entre(area.W * ReglasVentanas.Mediano.W, minW, maxW),
			entre(area.H * ReglasVentanas.Mediano.H, minH, maxH)
		),
			false
	elseif nombre == "Izquierda" or nombre == "Derecha" then
		if not ReglasVentanas.PuedeDividir(area, lim) then
			-- Sin lugar para dos: va contra ese costado con su tamaño.
			local x = if nombre == "Izquierda" then m else area.W - m - base.W
			return ReglasVentanas.Ajustar({ X = x, Y = base.Y, W = base.W, H = base.H }, area, lim), false
		end
		local w = entre((area.W - 3 * m) / 2, minW, maxW)
		local h = entre(area.H - 2 * m, minH, maxH)
		local x = if nombre == "Izquierda" then m else area.W - m - w
		return ReglasVentanas.Ajustar({ X = x, Y = (area.H - h) / 2, W = w, H = h }, area, lim), false
	end
	return base, false
end

-- El dispositivo de la última entrada (para las ayudas en pantalla).
function ReglasVentanas.Dispositivo(ultimaEntrada: string): Dispositivo
	if string.sub(ultimaEntrada, 1, 7) == "Gamepad" then
		return "Mando"
	elseif ultimaEntrada == "Touch" then
		return "Tactil"
	end
	return "Teclado"
end

-- Ayuda del modo ajuste: solo los controles del dispositivo que se usa.
function ReglasVentanas.TextoAjuste(modo: string, dispositivo: Dispositivo): string
	local que = if modo == "Mover" then "MOVER" else "TAMAÑO"
	if dispositivo == "Mando" then
		return `{que} · stick o cruceta · Y: {if modo == "Mover" then "tamaño" else "mover"} · LT/RT: posiciones · LB/RB: otra ventana · A: listo · B: cancelar · X: original`
	elseif dispositivo == "Tactil" then
		return `{que} · arrastrá el título o la esquina ◢ · tocá ••• para posiciones`
	end
	return `{que} · flechas o WASD · Tab: {if modo == "Mover" then "tamaño" else "mover"} · Z/C: posiciones · Q/E: otra ventana · Enter: listo · Esc: cancelar · R: original`
end

-- La etiqueta de la entrada «ajustar» del menú, según el dispositivo (nil: no
-- se ofrece, en táctil se arrastra directo).
function ReglasVentanas.EtiquetaAjuste(dispositivo: Dispositivo): string?
	if dispositivo == "Mando" then
		return "Mover y ajustar con el mando"
	elseif dispositivo == "Teclado" then
		return "Mover y ajustar con el teclado"
	end
	return nil
end

-- El siguiente (o anterior) de una lista, dando la vuelta. nil si la lista
-- está vacía; el primero si `actual` no está.
function ReglasVentanas.Siguiente<T>(lista: { T }, actual: T, paso: number): T?
	local n = #lista
	if n == 0 then
		return nil
	end
	local i = table.find(lista, actual)
	if not i then
		return lista[1]
	end
	return lista[((i - 1 + paso) % n) + 1]
end

-- ¿Dos clics (o toques) seguidos sobre el título cuentan como doble clic?
-- MinSegundos: dos avisos del MISMO clic (dos receptores bajo el puntero, o
-- el mismo aviso repetido) llegan en el mismo cuadro; eso no es un doble clic.
ReglasVentanas.DobleClic = { Segundos = 0.35, Distancia = 6, MinSegundos = 0.05 }
function ReglasVentanas.EsDobleClic(t0: number?, x0: number?, y0: number?, t1: number, x1: number, y1: number): boolean
	if not t0 or not x0 or not y0 then
		return false
	end
	local dt = t1 - t0
	return dt >= ReglasVentanas.DobleClic.MinSegundos
		and dt <= ReglasVentanas.DobleClic.Segundos
		and math.abs(x1 - x0) <= ReglasVentanas.DobleClic.Distancia
		and math.abs(y1 - y0) <= ReglasVentanas.DobleClic.Distancia
end

return ReglasVentanas
