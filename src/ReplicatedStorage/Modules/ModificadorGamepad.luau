--!strict
-- ModificadorGamepad: la máquina de estados del modificador R1 del mando.
--
-- Pura (sin servicios de Roblox) para poder probarla: CombatClient le pasa
-- cada botón con su fase y ejecuta la acción que devuelve.
--
--   X / Y / B / ↑           usar las posiciones 1–4 de la barra activa
--   R1 + X / Y / B / ↑      elegir la barra I / II / III / IV
--   R1 + ↓ / →              acción de clase 1 / 2 (configurable por clase)
--   R1 solo (soltado sin    abrir o cerrar el mapa
--   combinación)
--   ↓, ←, → sin R1          pasan (mochila y pociones, sin cambios)
--
-- Reglas que evitan activaciones accidentales y disparos dobles:
--   * R1 no hace nada al apretarse; el mapa se abre al SOLTAR, y solo si no
--     se usó ninguna combinación mientras estaba apretado.
--   * Cada botón recuerda qué hizo al apretarse: el soltar corresponde a ese
--     inicio aunque R1 haya cambiado en el medio (un arco que se tensó con X
--     se suelta con X aunque después se apriete R1).
--   * Un segundo inicio del mismo botón sin su fin se ignora.
--   * Bloqueado (chat escribiendo, interfaz navegándose con el mando): los
--     inicios pasan a la interfaz y R1 no se arma; los fines de lo que ya se
--     había empezado se cierran igual (no queda un arco tensado).
--   * Reiniciar (mando desconectado, ventana sin foco): suelta R1 sin abrir el
--     mapa y cancela lo que estaba apretado.
--
-- La barra elegida es solo local: no cambia el equipamiento ni las recargas.
-- Usar una habilidad sigue siendo `UsarHabilidad`, que valida el servidor.

local ModificadorGamepad = {}

export type Boton = "R1" | "X" | "Y" | "B" | "Arriba" | "Abajo" | "Derecha" | "Izquierda"
export type Fase = "Begin" | "End" | "Cancel"

export type Accion =
	{ Tipo: "Pasar" }
	| { Tipo: "Ninguna" }
	| { Tipo: "Usar", Barra: number, Pos: number }
	| { Tipo: "Soltar", Barra: number, Pos: number }
	| { Tipo: "Cancelar", Barra: number, Pos: number }
	| { Tipo: "Barra", Barra: number }
	| { Tipo: "AccionClase", Ranura: number }
	| { Tipo: "AlternarMapa" }

-- Lo que hizo un botón al apretarse.
type Pulsado = { Combo: boolean, Barra: number, Pos: number }

export type Estado = {
	R1: boolean,
	Combinado: boolean,
	Barra: number,
	Pulsados: { [string]: Pulsado },
}

export type Contexto = {
	-- Chat escribiendo o interfaz navegándose con el mando.
	Bloqueado: boolean,
	-- Barras que tiene la clase (1 si no tiene barras).
	Barras: number,
}

-- Posición en la barra de cada botón de cara.
local POSICION: { [string]: number } = { X = 1, Y = 2, B = 3, Arriba = 4 }
-- Acción de clase con R1.
local RANURA_CLASE: { [string]: number } = { Abajo = 1, Derecha = 2 }

local PASAR: Accion = { Tipo = "Pasar" }
local NINGUNA: Accion = { Tipo = "Ninguna" }

function ModificadorGamepad.Nuevo(): Estado
	return { R1 = false, Combinado = false, Barra = 1, Pulsados = {} }
end

-- Deja la barra activa dentro de las que tiene la clase.
function ModificadorGamepad.AjustarBarras(e: Estado, barras: number)
	local n = math.max(1, math.floor(barras))
	if e.Barra > n or e.Barra < 1 then
		e.Barra = 1
	end
end

local function inicio(e: Estado, boton: Boton, ctx: Contexto): Accion
	if e.Pulsados[boton] then
		return NINGUNA -- repetición sin su fin: ya se hizo
	end
	if boton == "R1" then
		if ctx.Bloqueado then
			return PASAR
		end
		e.R1 = true
		e.Combinado = false
		e.Pulsados.R1 = { Combo = false, Barra = 0, Pos = 0 }
		return NINGUNA
	end
	if ctx.Bloqueado then
		return PASAR
	end
	local pos = POSICION[boton]
	if e.R1 then
		e.Combinado = true
		e.Pulsados[boton] = { Combo = true, Barra = 0, Pos = 0 }
		if pos then
			if pos <= math.max(1, ctx.Barras) then
				e.Barra = pos
				return { Tipo = "Barra", Barra = pos }
			end
			return NINGUNA
		end
		local ranura = RANURA_CLASE[boton]
		if ranura then
			return { Tipo = "AccionClase", Ranura = ranura }
		end
		return NINGUNA -- R1 + ←: sin uso (y no toma la poción)
	end
	if pos then
		ModificadorGamepad.AjustarBarras(e, ctx.Barras)
		e.Pulsados[boton] = { Combo = false, Barra = e.Barra, Pos = pos }
		return { Tipo = "Usar", Barra = e.Barra, Pos = pos }
	end
	return PASAR -- ↓, ←, → sin R1: mochila y pociones
end

local function fin(e: Estado, boton: Boton, ctx: Contexto, cancelado: boolean): Accion
	local p = e.Pulsados[boton]
	e.Pulsados[boton] = nil
	if boton == "R1" then
		if not p then
			return PASAR
		end
		local abrir = e.R1 and not e.Combinado and not cancelado and not ctx.Bloqueado
		e.R1 = false
		e.Combinado = false
		return if abrir then { Tipo = "AlternarMapa" } else NINGUNA
	end
	if not p then
		return PASAR
	end
	if p.Combo then
		return NINGUNA
	end
	if cancelado then
		return { Tipo = "Cancelar", Barra = p.Barra, Pos = p.Pos }
	end
	return { Tipo = "Soltar", Barra = p.Barra, Pos = p.Pos }
end

-- Una entrada del mando. Devuelve qué hacer (`Pasar` = que la tome otro).
function ModificadorGamepad.Entrada(e: Estado, boton: Boton, fase: Fase, ctx: Contexto): Accion
	if fase == "Begin" then
		return inicio(e, boton, ctx)
	end
	return fin(e, boton, ctx, fase == "Cancel")
end

-- Mando desconectado o ventana sin foco: R1 se suelta sin abrir el mapa y lo
-- que estaba apretado se cancela (un arco tensado no queda tensado).
function ModificadorGamepad.Reiniciar(e: Estado): { Accion }
	local acciones: { Accion } = {}
	for _, p in e.Pulsados do
		if not p.Combo and p.Pos > 0 then
			table.insert(acciones, { Tipo = "Cancelar", Barra = p.Barra, Pos = p.Pos })
		end
	end
	table.clear(e.Pulsados)
	e.R1 = false
	e.Combinado = false
	return acciones
end

return ModificadorGamepad
