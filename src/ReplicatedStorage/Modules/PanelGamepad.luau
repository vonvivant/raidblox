--!strict
-- PanelGamepad: navegar con el mando los paneles del Summoner (selector de
-- invocaciones y órdenes), sin Roblox (puro: lo prueba
-- tests/summoner-gamepad.spec.luau). SummonerUI le pasa cada botón y hace
-- lo que devuelve.
--
--   R1 + ↓            abre o cierra el selector (lo manda CombatClient por
--                     ControlesGamepad; con el panel abierto lo lee SummonerUI)
--   R1 + →            abre o cierra las órdenes (con el selector abierto,
--                     cambia a órdenes)
--   cruceta / stick   mueve el foco (grilla de `Columnas`)
--   A                 confirma el elemento con foco (UNA vez por pulsación)
--   B                 cierra y vuelve al combate
--
-- Abrir no ejecuta nada: solo muestra el panel y pone el foco. Confirmar es
-- un pedido al servidor, que valida y limita como siempre.
--
-- Mientras hay un panel abierto, el mando es de la interfaz: CombatClient lo
-- ve en InterfazModal y no usa habilidades, barras ni mapa (R1 no abre el
-- mapa al soltarse). Se cierra solo si: se desconecta el mando, la ventana
-- pierde el foco, otra interfaz toma el mando (chat, menú de Roblox, otra
-- ventana navegándose) o el jugador deja de ser Summoner.

-- "Selector" | "Ordenes" (texto: el verificador de tipos pierde los literales
-- entre módulos; los valores se comprueban en tiempo de ejecución).
export type Panel = string
-- "Arriba" | "Abajo" | "Izquierda" | "Derecha" | "A" | "B"
export type Boton = string

export type Estado = {
	Abierto: Panel?,
	Foco: number,
	-- Una confirmación por pulsación de A (sin su fin, no se repite).
	AApretado: boolean,
}

-- Tipo: "Ninguna" | "Abrir" (Panel) | "Cerrar" | "Foco" (Indice) |
-- "Confirmar" (Panel, Indice).
export type Accion = { Tipo: string, Panel: Panel?, Indice: number? }

-- Forma de cada panel: cuántos elementos y en cuántas columnas.
export type Forma = { Elementos: number, Columnas: number }

local PanelGamepad = {}

PanelGamepad.Formas = {
	Selector = { Elementos = 4, Columnas = 4 },
	Ordenes = { Elementos = 8, Columnas = 4 },
} :: { [Panel]: Forma }

local NINGUNA: Accion = { Tipo = "Ninguna" }

function PanelGamepad.Nuevo(): Estado
	return { Abierto = nil, Foco = 1, AApretado = false }
end

-- ¿Se puede abrir ahora? No encima de otra cosa que tenga el mando.
export type Contexto = {
	EsSummoner: boolean,
	-- Chat escribiendo, menú de Roblox, otra ventana navegándose con el mando.
	OtraInterfaz: boolean,
}

local function abrir(e: Estado, panel: Panel): Accion
	e.Abierto = panel
	e.Foco = 1
	e.AApretado = false
	return { Tipo = "Abrir", Panel = panel }
end

local function cerrar(e: Estado): Accion
	if not e.Abierto then
		return NINGUNA
	end
	e.Abierto = nil
	e.Foco = 1
	e.AApretado = false
	return { Tipo = "Cerrar" }
end

-- R1 + ↓ (Selector) o R1 + → (Ordenes): abre, cierra o cambia.
function PanelGamepad.Alternar(e: Estado, panel: Panel, ctx: Contexto): Accion
	if not PanelGamepad.Formas[panel] then
		return NINGUNA -- un panel que no existe
	end
	if e.Abierto == panel then
		return cerrar(e)
	end
	if not ctx.EsSummoner or ctx.OtraInterfaz then
		return if e.Abierto then cerrar(e) else NINGUNA
	end
	return abrir(e, panel)
end

local function mover(e: Estado, dx: number, dy: number): Accion
	local panel = e.Abierto
	if not panel then
		return NINGUNA
	end
	local forma = PanelGamepad.Formas[panel]
	local cols = math.max(1, forma.Columnas)
	local filas = math.ceil(forma.Elementos / cols)
	local fila = (e.Foco - 1) // cols
	local col = (e.Foco - 1) % cols
	col = math.clamp(col + dx, 0, cols - 1)
	fila = math.clamp(fila + dy, 0, filas - 1)
	local nuevo = math.clamp(fila * cols + col + 1, 1, forma.Elementos)
	if nuevo == e.Foco then
		return NINGUNA
	end
	e.Foco = nuevo
	return { Tipo = "Foco", Indice = nuevo }
end

-- Un botón con el panel abierto. `fase`: "Begin" o "End".
function PanelGamepad.Entrada(e: Estado, boton: Boton, fase: string, ctx: Contexto): Accion
	local panel = e.Abierto
	if not panel then
		return NINGUNA
	end
	if not ctx.EsSummoner or ctx.OtraInterfaz then
		return cerrar(e)
	end
	if boton == "A" then
		if fase == "End" then
			e.AApretado = false
			return NINGUNA
		end
		if e.AApretado then
			return NINGUNA -- repetición sin soltar
		end
		e.AApretado = true
		return { Tipo = "Confirmar", Panel = panel, Indice = e.Foco }
	end
	if fase ~= "Begin" then
		return NINGUNA
	end
	if boton == "B" then
		return cerrar(e)
	elseif boton == "Arriba" then
		return mover(e, 0, -1)
	elseif boton == "Abajo" then
		return mover(e, 0, 1)
	elseif boton == "Izquierda" then
		return mover(e, -1, 0)
	elseif boton == "Derecha" then
		return mover(e, 1, 0)
	end
	return NINGUNA
end

-- Mando desconectado, ventana sin foco, cambio de clase, otra interfaz.
function PanelGamepad.Reiniciar(e: Estado): Accion
	return cerrar(e)
end

-- Stick: dirección a partir de los ejes, con zona muerta. nil = centro.
function PanelGamepad.DireccionStick(x: number, y: number, zonaMuerta: number): Boton?
	if x ~= x or y ~= y then
		return nil
	end
	if math.abs(x) < zonaMuerta and math.abs(y) < zonaMuerta then
		return nil
	end
	if math.abs(x) >= math.abs(y) then
		return if x > 0 then "Derecha" else "Izquierda"
	end
	return if y > 0 then "Arriba" else "Abajo"
end

return PanelGamepad
