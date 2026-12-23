--!strict
-- PlanoGeometra: el registro AUTORITATIVO de la construcción de un Geómetra
-- (nodos, aristas y figuras). Puro: sin servicios de Roblox ni piezas. Lo
-- usa GeometraManager, que se ocupa del mundo (raycasts, piezas visibles,
-- combate); acá viven las invariantes, probadas fuera del motor
-- (tests/plano-geometra.spec.luau):
--
--   * Un plano es de UN jugador y de UNA instancia. Nada de otro plano se
--     puede conectar, usar ni consumir desde éste.
--   * Límites de nodos, aristas y figuras (con tope duro) en cada alta.
--   * Generación: limpiar sube la generación; una figura o un efecto que
--     guardó otra generación ya no vale.
--   * Una figura (ShapeId) se consume UNA vez. Consumida, expirada o
--     destruida no se usa más. Ocupada (EnUso) no la toma otra técnica.
--   * La construcción rápida es TRANSACCIONAL: todo o nada, sin nodos sueltos.
--   * Los estados cambian solo por transiciones explícitas
--     (ReglasGeometria.TransicionNodo / TransicionFigura).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ReglasGeometria = require(ReplicatedStorage.Modules.ReglasGeometria)

type Modo = ReglasGeometria.Modo
type EstadoNodo = ReglasGeometria.EstadoNodo
type EstadoFigura = ReglasGeometria.EstadoFigura
type Tolerancias = ReglasGeometria.Tolerancias

export type Politica = { Tipo: "Fijo" } | { Tipo: "Seguir", Velocidad: number, Separacion: number }

export type Nodo = {
	NodeId: string,
	OwnerUserId: number,
	SourceSkillId: string,
	RuneMode: Modo,
	Position: Vector3,
	CreatedAt: number,
	ExpiresAt: number,
	NodeType: "Estatico" | "Movil",
	GenerationId: number,
	InstanceId: string,
	State: EstadoNodo,
	Connections: { string }, -- ids de aristas
	MovementPolicy: Politica,
}

export type Arista = {
	Id: string,
	A: string,
	B: string,
	Modo: Modo,
	CreatedAt: number,
	GenerationId: number,
}

export type Figura = {
	ShapeId: string,
	Forma: ReglasGeometria.Forma,
	Nodos: { string }, -- en orden de recorrido
	Aristas: { string },
	Modo: Modo, -- snapshot de la runa al cerrarse
	OwnerUserId: number,
	SourceSkillId: string,
	InstanceId: string,
	GenerationId: number,
	CreatedAt: number,
	Estado: EstadoFigura,
	Clave: string,
	Convexa: boolean,
	OcupadaPor: string?,
}

export type Plano = {
	OwnerUserId: number,
	InstanceId: string,
	Generacion: number,
	Seq: number,
	Nodos: { [string]: Nodo },
	Aristas: { [string]: Arista },
	Figuras: { [string]: Figura },
	Seleccion: string?,
}

export type Limites = { Nodos: number, Aristas: number, Figuras: number }

export type DatosNodo = {
	Posicion: Vector3,
	Modo: Modo,
	Skill: string,
	Duracion: number,
	Politica: Politica?,
}

local PlanoGeometra = {}

function PlanoGeometra.Nuevo(owner: number, instancia: string, generacion: number?): Plano
	return {
		OwnerUserId = owner,
		InstanceId = instancia,
		Generacion = generacion or 1,
		Seq = 0,
		Nodos = {},
		Aristas = {},
		Figuras = {},
		Seleccion = nil,
	}
end

local function nuevoId(p: Plano, prefijo: string): string
	p.Seq += 1
	return `{prefijo}{p.OwnerUserId}-{p.Generacion}-{p.Seq}`
end

-- Límites efectivos: base × factor (transformaciones), nunca sobre el tope.
function PlanoGeometra.Limites(base: Limites, factor: number, tope: Limites): Limites
	local f = if factor == factor then math.clamp(factor, 1, 10) else 1
	return {
		Nodos = math.min(tope.Nodos, math.floor(base.Nodos * f)),
		Aristas = math.min(tope.Aristas, math.floor(base.Aristas * f)),
		Figuras = math.min(tope.Figuras, math.floor(base.Figuras * f)),
	}
end

local function nodoVivo(n: Nodo?): boolean
	return n ~= nil and ReglasGeometria.NodoVivo(n.State)
end

local function figuraDisponible(f: Figura): boolean
	return f.Estado == "Valida" or f.Estado == "Suspendida" or f.Estado == "EnUso"
end

function PlanoGeometra.Contar(p: Plano): (number, number, number)
	local n, a, f = 0, 0, 0
	for _, nodo in p.Nodos do
		if nodoVivo(nodo) then
			n += 1
		end
	end
	for _ in p.Aristas do
		a += 1
	end
	for _, fig in p.Figuras do
		if figuraDisponible(fig) then
			f += 1
		end
	end
	return n, a, f
end

local function cambiarNodo(n: Nodo, hacia: EstadoNodo): boolean
	if n.State == hacia then
		return true
	end
	if not ReglasGeometria.TransicionNodo(n.State, hacia) then
		return false
	end
	n.State = hacia
	return true
end

local function cambiarFigura(f: Figura, hacia: EstadoFigura): boolean
	if f.Estado == hacia then
		return true
	end
	if not ReglasGeometria.TransicionFigura(f.Estado, hacia) then
		return false
	end
	f.Estado = hacia
	return true
end

-- Estado de reposo de un nodo vivo: Conectado si tiene aristas, si no Activo
-- (o Movil si su política lo mueve).
local function reposo(n: Nodo)
	if not nodoVivo(n) then
		return
	end
	if #n.Connections > 0 then
		cambiarNodo(n, "Conectado")
	elseif n.MovementPolicy.Tipo ~= "Fijo" then
		cambiarNodo(n, "Movil")
	else
		cambiarNodo(n, "Activo")
	end
end

-- Alta de un nodo ya validado en el mundo. Devuelve el nodo o el motivo.
function PlanoGeometra.AgregarNodo(p: Plano, d: DatosNodo, t: number, lim: Limites): (Nodo?, string?)
	if not ReglasGeometria.PuntoValido(d.Posicion, 1e6) then
		return nil, "Punto inválido."
	end
	local vivos = PlanoGeometra.Contar(p)
	if vivos >= lim.Nodos then
		return nil, `Ya tenés {lim.Nodos} nodos.`
	end
	local politica: Politica = d.Politica or { Tipo = "Fijo" }
	local nodo: Nodo = {
		NodeId = nuevoId(p, "N"),
		OwnerUserId = p.OwnerUserId,
		SourceSkillId = d.Skill,
		RuneMode = d.Modo,
		Position = d.Posicion,
		CreatedAt = t,
		ExpiresAt = t + math.max(1, d.Duracion),
		NodeType = if politica.Tipo == "Fijo" then "Estatico" else "Movil",
		GenerationId = p.Generacion,
		InstanceId = p.InstanceId,
		State = "Colocandose",
		Connections = {},
		MovementPolicy = politica,
	}
	p.Nodos[nodo.NodeId] = nodo
	reposo(nodo)
	return nodo, nil
end

local function conectados(p: Plano, a: string, b: string): boolean
	for _, ar in p.Aristas do
		if (ar.A == a and ar.B == b) or (ar.A == b and ar.B == a) then
			return true
		end
	end
	return false
end

local function adyacencia(p: Plano): { [string]: { string } }
	local ady: { [string]: { string } } = {}
	for _, ar in p.Aristas do
		ady[ar.A] = ady[ar.A] or {}
		ady[ar.B] = ady[ar.B] or {}
		table.insert(ady[ar.A], ar.B)
		table.insert(ady[ar.B], ar.A)
	end
	return ady
end

function PlanoGeometra.Posiciones(p: Plano, ids: { string }): { Vector3 }?
	local out: { Vector3 } = {}
	for _, id in ids do
		local n = p.Nodos[id]
		if not nodoVivo(n) then
			return nil
		end
		table.insert(out, (n :: Nodo).Position)
	end
	return out
end

local function aristaEntre(p: Plano, a: string, b: string): string?
	for id, ar in p.Aristas do
		if (ar.A == a and ar.B == b) or (ar.A == b and ar.B == a) then
			return id
		end
	end
	return nil
end

-- Registra una figura sobre un ciclo ya cerrado, si es válida y entra en el
-- límite. Devuelve la figura o el motivo (la arista queda igual).
local function registrarFigura(
	p: Plano,
	ciclo: { string },
	modo: Modo,
	t: number,
	lim: Limites,
	tol: Tolerancias,
	skill: string
): (Figura?, string?)
	local clave = ReglasGeometria.ClaveCiclo(ciclo)
	for _, f in p.Figuras do
		if f.Clave == clave and figuraDisponible(f) then
			return nil, "Esa figura ya existe."
		end
	end
	local _, _, figuras = PlanoGeometra.Contar(p)
	if figuras >= lim.Figuras then
		return nil, `Ya tenés {lim.Figuras} figuras.`
	end
	local pts = PlanoGeometra.Posiciones(p, ciclo)
	if not pts then
		return nil, "Un vértice ya no existe."
	end
	local motivo = ReglasGeometria.ValidarPoligono(pts, tol, false)
	if motivo then
		return nil, motivo
	end
	local aristas: { string } = {}
	for i = 1, #ciclo do
		local id = aristaEntre(p, ciclo[i], ciclo[i % #ciclo + 1])
		if not id then
			return nil, "Falta una arista."
		end
		table.insert(aristas, id)
	end
	local fig: Figura = {
		ShapeId = nuevoId(p, "F"),
		Forma = ReglasGeometria.FormaDe[#ciclo],
		Nodos = table.clone(ciclo),
		Aristas = aristas,
		Modo = modo,
		OwnerUserId = p.OwnerUserId,
		SourceSkillId = skill,
		InstanceId = p.InstanceId,
		GenerationId = p.Generacion,
		CreatedAt = t,
		Estado = "Valida",
		Clave = clave,
		Convexa = ReglasGeometria.EsConvexo(pts, tol.Epsilon),
		OcupadaPor = nil,
	}
	p.Figuras[fig.ShapeId] = fig
	return fig, nil
end

-- Conecta dos nodos PROPIOS y vivos. Si la arista cierra un ciclo de 3, 4 o 6
-- vértices válido, registra la figura. Devuelve la arista, la figura (si se
-- cerró) y un aviso (motivo del rechazo, o por qué el ciclo no es figura).
function PlanoGeometra.Conectar(
	p: Plano,
	idA: string,
	idB: string,
	modo: Modo,
	t: number,
	lim: Limites,
	tol: Tolerancias,
	largoMax: number
): (Arista?, Figura?, string?)
	local a, b = p.Nodos[idA], p.Nodos[idB]
	if not a or not b then
		return nil, nil, "Ese nodo no es tuyo."
	end
	if idA == idB then
		return nil, nil, "Elegí dos nodos distintos."
	end
	if not nodoVivo(a) or not nodoVivo(b) then
		return nil, nil, "Ese nodo ya no existe."
	end
	if a.OwnerUserId ~= p.OwnerUserId or b.OwnerUserId ~= p.OwnerUserId then
		return nil, nil, "Ese nodo no es tuyo."
	end
	if a.InstanceId ~= p.InstanceId or b.InstanceId ~= p.InstanceId then
		return nil, nil, "Ese nodo está en otro lugar."
	end
	if a.GenerationId ~= p.Generacion or b.GenerationId ~= p.Generacion then
		return nil, nil, "Ese nodo ya no vale."
	end
	if conectados(p, idA, idB) then
		return nil, nil, "Ya están conectados."
	end
	local largo = ReglasGeometria.Largo(a.Position, b.Position)
	if largo > largoMax then
		return nil, nil, "Están demasiado lejos para conectarlos."
	end
	if largo < 0.5 then
		return nil, nil, "Están demasiado cerca."
	end
	local _, aristas = PlanoGeometra.Contar(p)
	if aristas >= lim.Aristas then
		return nil, nil, `Ya tenés {lim.Aristas} conexiones.`
	end
	-- El ciclo se busca ANTES de agregar la arista nueva.
	local ciclo = ReglasGeometria.BuscarCiclo(adyacencia(p), idA, idB, { 3, 4, 6 })
	local ar: Arista = {
		Id = nuevoId(p, "A"),
		A = idA,
		B = idB,
		Modo = modo,
		CreatedAt = t,
		GenerationId = p.Generacion,
	}
	p.Aristas[ar.Id] = ar
	table.insert(a.Connections, ar.Id)
	table.insert(b.Connections, ar.Id)
	reposo(a)
	reposo(b)
	if not ciclo then
		return ar, nil, nil
	end
	local fig, motivo = registrarFigura(p, ciclo, modo, t, lim, tol, "GEOMETER_004")
	return ar, fig, motivo
end

-- ¿Se puede construir esta figura rápida? Mira todo (límites y geometría)
-- sin tocar el plano. nil = sí; si no, el motivo. El servidor lo llama ANTES
-- de cobrar, y ConstruirRapida lo vuelve a mirar antes de escribir.
function PlanoGeometra.PuedeConstruirRapida(
	p: Plano,
	puntos: { Vector3 },
	lim: Limites,
	tol: Tolerancias,
	largoMax: number,
	requiereConvexo: boolean
): string?
	local n = #puntos
	if not ReglasGeometria.FormaDe[n] then
		return "Forma desconocida."
	end
	local nodos, aristas, figuras = PlanoGeometra.Contar(p)
	if nodos + n > lim.Nodos then
		return `No te alcanzan los nodos ({nodos}/{lim.Nodos}).`
	end
	if aristas + n > lim.Aristas then
		return `No te alcanzan las conexiones ({aristas}/{lim.Aristas}).`
	end
	if figuras + 1 > lim.Figuras then
		return `Ya tenés {lim.Figuras} figuras.`
	end
	local motivo = ReglasGeometria.ValidarPoligono(puntos, tol, requiereConvexo)
	if motivo then
		return motivo
	end
	for i = 1, n do
		if ReglasGeometria.Largo(puntos[i], puntos[i % n + 1]) > largoMax then
			return "Una arista es demasiado larga."
		end
	end
	return nil
end

-- Construcción rápida: N nodos, N aristas y UNA figura, o nada. Los puntos ya
-- vienen validados en el mundo, en orden de recorrido. Primero se comprueba
-- todo (límites y geometría) sin tocar el plano; recién después se escribe.
function PlanoGeometra.ConstruirRapida(
	p: Plano,
	puntos: { Vector3 },
	modo: Modo,
	duracion: number,
	t: number,
	lim: Limites,
	tol: Tolerancias,
	largoMax: number,
	requiereConvexo: boolean
): (Figura?, string?)
	local n = #puntos
	local motivo = PlanoGeometra.PuedeConstruirRapida(p, puntos, lim, tol, largoMax, requiereConvexo)
	if motivo then
		return nil, motivo
	end
	-- Escritura (no puede fallar a partir de acá: todo se comprobó arriba).
	local ids: { string } = {}
	for _, pos in puntos do
		local nodo = PlanoGeometra.AgregarNodo(p, {
			Posicion = pos,
			Modo = modo,
			Skill = "GEOMETER_001",
			Duracion = duracion,
		}, t, { Nodos = math.huge, Aristas = math.huge, Figuras = math.huge })
		table.insert(ids, (nodo :: Nodo).NodeId)
	end
	local infinito = { Nodos = math.huge, Aristas = math.huge, Figuras = math.huge }
	for i = 1, n - 1 do
		PlanoGeometra.Conectar(p, ids[i], ids[i + 1], modo, t, infinito, tol, math.huge)
	end
	local _, fig = PlanoGeometra.Conectar(p, ids[n], ids[1], modo, t, infinito, tol, math.huge)
	if not fig then
		-- No debería pasar (la geometría se validó); si pasa, no queda nada.
		for _, id in ids do
			PlanoGeometra.DestruirNodo(p, id, "Destruido")
		end
		return nil, "La figura no se pudo cerrar."
	end
	fig.SourceSkillId = "Rapida"
	return fig, nil
end

-- Saca una arista y degrada las figuras que la usaban.
local function quitarArista(p: Plano, id: string)
	local ar = p.Aristas[id]
	if not ar then
		return
	end
	p.Aristas[id] = nil
	for _, nid in { ar.A, ar.B } do
		local n = p.Nodos[nid]
		if n then
			local i = table.find(n.Connections, id)
			if i then
				table.remove(n.Connections, i)
			end
			reposo(n)
		end
	end
	for _, f in p.Figuras do
		if figuraDisponible(f) and table.find(f.Aristas, id) then
			cambiarFigura(f, "Destruida")
		end
	end
end

-- Destruye (o expira, o consume) un nodo, con sus aristas y figuras.
function PlanoGeometra.DestruirNodo(p: Plano, id: string, como: EstadoNodo)
	local n = p.Nodos[id]
	if not n or not nodoVivo(n) then
		return
	end
	-- Primero las figuras, con el motivo real (vencida o destruida); después
	-- las aristas (que, si no, las marcarían a todas como destruidas).
	for _, f in p.Figuras do
		if figuraDisponible(f) and table.find(f.Nodos, id) then
			f.OcupadaPor = nil
			cambiarFigura(f, if como == "Expirado" then "Expirada" else "Destruida")
		end
	end
	for _, aid in table.clone(n.Connections) do
		quitarArista(p, aid)
	end
	cambiarNodo(n, como)
	if p.Seleccion == id then
		p.Seleccion = nil
	end
	-- Los nodos muertos se olvidan: no ocupan límite ni memoria.
	p.Nodos[id] = nil
end

-- Vence lo que tenga que vencer. Devuelve los ids de los nodos que se fueron.
function PlanoGeometra.Expirar(p: Plano, t: number): { string }
	local idos: { string } = {}
	for id, n in p.Nodos do
		if n.ExpiresAt <= t then
			table.insert(idos, id)
		end
	end
	for _, id in idos do
		PlanoGeometra.DestruirNodo(p, id, "Expirado")
	end
	-- Las figuras terminadas se olvidan (el ShapeId no se reutiliza: el
	-- contador `Seq` solo sube).
	for id, f in p.Figuras do
		if not figuraDisponible(f) then
			p.Figuras[id] = nil
		end
	end
	return idos
end

export type Filtro = { Forma: string?, Convexa: boolean, Cerca: Vector3? }

-- Una figura propia DISPONIBLE (Valida) para una técnica: misma instancia y
-- generación, todos sus vértices vivos, la forma y la convexidad pedidas. Si
-- hay varias, la más cercana a `Cerca` (o la más grande si `Cerca` es nil).
function PlanoGeometra.Elegir(p: Plano, filtro: Filtro, instancia: string): (Figura?, string?)
	if instancia ~= p.InstanceId then
		return nil, "Tus figuras están en otro lugar."
	end
	local mejor: Figura? = nil
	local puntaje = math.huge
	local motivo: string? = nil
	for _, f in p.Figuras do
		if f.GenerationId ~= p.Generacion or f.InstanceId ~= instancia then
			continue
		end
		if filtro.Forma and f.Forma ~= filtro.Forma then
			motivo = motivo or `Necesitás un {string.lower(filtro.Forma)}.`
			continue
		end
		if f.Estado == "EnUso" then
			motivo = "Esa figura ya está en uso."
			continue
		elseif f.Estado == "Suspendida" then
			motivo = "Tu figura está deformada: no sirve hasta que vuelva a ser válida."
			continue
		elseif f.Estado ~= "Valida" then
			continue
		end
		if filtro.Convexa and not f.Convexa then
			motivo = "Esta técnica necesita una figura convexa."
			continue
		end
		local pts = PlanoGeometra.Posiciones(p, f.Nodos)
		if not pts then
			continue
		end
		local s: number
		local cerca = filtro.Cerca
		if cerca then
			local c = ReglasGeometria.Centroide(pts)
			s = Vector3.new(c.X - cerca.X, 0, c.Z - cerca.Z).Magnitude
		else
			s = -(#f.Nodos * 1e6 + ReglasGeometria.Area(pts))
		end
		if s < puntaje then
			mejor, puntaje = f, s
		end
	end
	if mejor then
		return mejor, nil
	end
	return nil,
		motivo or (if filtro.Forma
			then `Necesitás un {string.lower(filtro.Forma)}.`
			else "Necesitás una figura cerrada.")
end

-- ¿La figura sigue siendo usable por la técnica que la tomó (misma
-- generación, no consumida, vértices vivos)? Se mira al terminar un casteo y
-- en cada pulso de un campo.
function PlanoGeometra.Vigente(p: Plano, shapeId: string, generacion: number): boolean
	local f = p.Figuras[shapeId]
	return f ~= nil
		and f.GenerationId == generacion
		and p.Generacion == generacion
		and (f.Estado == "Valida" or f.Estado == "EnUso")
		and PlanoGeometra.Posiciones(p, f.Nodos) ~= nil
end

-- La consume UNA vez: sus nodos (y aristas) se gastan.
function PlanoGeometra.Consumir(p: Plano, shapeId: string, generacion: number): boolean
	if not PlanoGeometra.Vigente(p, shapeId, generacion) then
		return false
	end
	local f = p.Figuras[shapeId] :: Figura
	if not cambiarFigura(f, "Consumida") then
		return false
	end
	for _, id in f.Nodos do
		PlanoGeometra.DestruirNodo(p, id, "Consumido")
	end
	return true
end

function PlanoGeometra.Ocupar(p: Plano, shapeId: string, generacion: number, quien: string): boolean
	local f = p.Figuras[shapeId]
	if not f or not PlanoGeometra.Vigente(p, shapeId, generacion) or f.Estado ~= "Valida" then
		return false
	end
	if not cambiarFigura(f, "EnUso") then
		return false
	end
	f.OcupadaPor = quien
	return true
end

function PlanoGeometra.Liberar(p: Plano, shapeId: string, quien: string)
	local f = p.Figuras[shapeId]
	if f and f.Estado == "EnUso" and f.OcupadaPor == quien then
		f.OcupadaPor = nil
		cambiarFigura(f, "Valida")
	end
end

-- Mueve un nodo (móvil) y revalida lo que lo toca: aristas que quedan más
-- largas que `largoMax` se rompen; las figuras que lo usan pasan a
-- Suspendida si la forma deja de ser válida y vuelven a Valida si se
-- recupera (política de restauración). Devuelve los ShapeId que cambiaron.
function PlanoGeometra.MoverNodo(p: Plano, id: string, pos: Vector3, tol: Tolerancias, largoMax: number): { string }
	local cambios: { string } = {}
	local n = p.Nodos[id]
	if not nodoVivo(n) or not ReglasGeometria.PuntoValido(pos, 1e6) then
		return cambios
	end
	local nodo = n :: Nodo
	nodo.Position = pos
	for _, aid in table.clone(nodo.Connections) do
		local ar = p.Aristas[aid]
		if ar then
			local otro = p.Nodos[if ar.A == id then ar.B else ar.A]
			if otro and ReglasGeometria.Largo(pos, otro.Position) > largoMax then
				quitarArista(p, aid)
			end
		end
	end
	for sid, f in p.Figuras do
		if not table.find(f.Nodos, id) then
			continue
		end
		if f.Estado == "Destruida" then
			table.insert(cambios, sid)
			continue
		end
		local pts = PlanoGeometra.Posiciones(p, f.Nodos)
		local valida = pts ~= nil and ReglasGeometria.ValidarPoligono(pts :: { Vector3 }, tol, false) == nil
		if valida and f.Estado == "Suspendida" then
			cambiarFigura(f, "Valida")
			table.insert(cambios, sid)
		elseif not valida and (f.Estado == "Valida" or f.Estado == "EnUso") then
			f.OcupadaPor = nil
			cambiarFigura(f, "Suspendida")
			table.insert(cambios, sid)
		end
		if pts and f.Estado ~= "Suspendida" then
			f.Convexa = ReglasGeometria.EsConvexo(pts, tol.Epsilon)
		end
	end
	return cambios
end

-- Borra todo y sube la generación (muerte, cambio de clase, salida, cambio
-- de instancia). Devuelve la generación nueva.
function PlanoGeometra.Limpiar(p: Plano, instancia: string?): number
	for id in table.clone(p.Nodos) do
		PlanoGeometra.DestruirNodo(p, id, "Destruido")
	end
	table.clear(p.Aristas)
	table.clear(p.Figuras)
	p.Seleccion = nil
	p.Generacion += 1
	if instancia then
		p.InstanceId = instancia
	end
	return p.Generacion
end

-- Nodos vivos con su id, para el mundo.
function PlanoGeometra.NodosVivos(p: Plano): { Nodo }
	local out: { Nodo } = {}
	for _, n in p.Nodos do
		if nodoVivo(n) then
			table.insert(out, n)
		end
	end
	table.sort(out, function(a, b)
		return a.CreatedAt < b.CreatedAt or (a.CreatedAt == b.CreatedAt and a.NodeId < b.NodeId)
	end)
	return out
end

-- El nodo vivo propio más cercano a un punto (XZ), dentro de `radio`.
function PlanoGeometra.NodoCerca(p: Plano, punto: Vector3, radio: number, excepto: string?): Nodo?
	local mejor: Nodo? = nil
	local d = radio
	for id, n in p.Nodos do
		if id ~= excepto and nodoVivo(n) then
			local x = ReglasGeometria.Largo(n.Position, punto)
			if x <= d then
				mejor, d = n, x
			end
		end
	end
	return mejor
end

-- Ciclos posibles (Lectura del Plano): pares de nodos sin arista cuya unión
-- cerraría una figura de 3, 4 o 6 con lo que ya hay. Como mucho `max`.
function PlanoGeometra.CierresPosibles(p: Plano, max: number): { { string } }
	local out: { { string } } = {}
	local ady = adyacencia(p)
	local vivos = PlanoGeometra.NodosVivos(p)
	for i = 1, #vivos do
		for j = i + 1, #vivos do
			if #out >= max then
				return out
			end
			local a, b = vivos[i].NodeId, vivos[j].NodeId
			if not conectados(p, a, b) then
				local ciclo = ReglasGeometria.BuscarCiclo(ady, a, b, { 3, 4, 6 })
				if ciclo then
					table.insert(out, { a, b })
				end
			end
		end
	end
	return out
end

return PlanoGeometra
