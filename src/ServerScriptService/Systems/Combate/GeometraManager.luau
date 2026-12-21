--!strict
-- GeometraManager: las mecánicas del Geómetra (docs/geometra.md).
--
-- Reparto:
--   * PlanoGeometra (puro): el registro autoritativo de nodos, aristas y
--     figuras, sus límites, generaciones y consumo único.
--   * ReglasGeometria (puro, compartido con el cliente): la matemática.
--   * Acá: el mundo (dónde se puede anclar, muros, piezas visibles), la runa
--     de cada uso, los campos poligonales y las 30 habilidades.
--
-- Todo el daño, los controles y las curas pasan por CombatManager
-- (AplicarEfecto, DarEscudo, Desplazamiento): el Geómetra no toca la vida de
-- nadie. Resucitar es Resurrecciones (reserva, Revivir, AlTerminar): acá no
-- hay ninguna carga de personajes.
--
-- Enganches con el motor (uno de cada uno):
--   * Recibido  → reducciones por escuela del Geómetra (con tope).
--   * Defensa   → Runa de Descomposición y debilitamientos de campo (tope).
--   * Absorber  → reserva compartida de la Simetría de Protección (023).
--   * Infligido → potencia de las transformaciones (025, 030), con tope.
--   * Efectos   → marco del objetivo.
--   * ProyectilesManager.RegistrarDesvio → Refracción de Trayectorias (021).
--   * AccionClase: GeoRapida (construcción rápida), GeoSeleccionar, GeoCancelar.
--
-- Nada de esto se guarda: nodos, aristas, figuras, muros y campos son
-- temporales y se limpian al morir, cambiar de clase, salir o cambiar de
-- instancia (sube la generación: un efecto en vuelo de antes no hace nada).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HabilidadTipos = require(ReplicatedStorage.Configs.HabilidadTipos)
local ItemCatalog = require(ReplicatedStorage.Configs.ItemCatalog)
local ForjaConfig = require(ReplicatedStorage.Configs.ForjaConfig)
local GeometraConfig = require(ReplicatedStorage.Configs.GeometraConfig)
local GeometraBalanceConfig = require(ReplicatedStorage.Configs.GeometraBalanceConfig)
local ReglasGeometria = require(ReplicatedStorage.Modules.ReglasGeometria)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local CombatManager = require(script.Parent.CombatManager)
local Desplazamiento = require(script.Parent.Desplazamiento)
local Resurrecciones = require(script.Parent.Resurrecciones)
local ProyectilesManager = require(script.Parent.ProyectilesManager)
local AccionesClase = require(script.Parent.AccionesClase)
local PlanoGeometra = require(script.Parent.PlanoGeometra)
local DataManager = require(script.Parent.Parent.DataManager)
local GrupoManager = require(script.Parent.Parent.GrupoManager)
local BandoManager = require(script.Parent.Parent.BandoManager)
local CerradurasManager = require(script.Parent.Parent.Mecanismos.CerradurasManager)

type Combatiente = CombatManager.Combatiente
type Habilidad = HabilidadTipos.Habilidad
type Efecto = HabilidadTipos.Efecto
type Ficha = GeometraBalanceConfig.Ficha
type Variante = GeometraBalanceConfig.Variante
type Modo = ReglasGeometria.Modo
type Plano = PlanoGeometra.Plano
type Figura = PlanoGeometra.Figura

local B = GeometraBalanceConfig
local CLASE = GeometraConfig.ClaseId
local TOL: ReglasGeometria.Tolerancias = B.Geometria :: any

local GeometraManager = {}
local iniciado = false

------------------------------------------------------------------------
-- Estado
------------------------------------------------------------------------

local planos: { [Player]: Plano } = {}

local function debil<T>(): { [Combatiente]: T }
	return setmetatable({}, { __mode = "k" }) :: any
end

-- Reducción del daño recibido, por escuela: [objetivo][clave] = {...}.
type Red = { Escuela: string, Porcentaje: number, Hasta: number }
local reducciones = debil() :: { [Combatiente]: { [string]: Red } }
-- Defensa quitada por escuela (Descomposición, dominio mágico).
local debilitados = debil() :: { [Combatiente]: { [string]: Red } }

-- Simetría de Protección: una reserva compartida por dos combatientes.
type Reserva = { A: Combatiente, B: Combatiente, Restante: number, Ambas: boolean, Hasta: number, Max: number }
local simetrias = debil() :: { [Combatiente]: Reserva }

-- Refracción de Trayectorias (sigue al Geómetra).
type Refraccion = { Fuente: Combatiente, Radio: number, Restantes: number, Hasta: number, Modo: Modo }
local refracciones: { Refraccion } = {}

-- Transformaciones (025, 030) y Lectura del Plano (008), por jugador.
type Transformacion = {
	Hasta: number,
	FactorLimites: number,
	RangoExtra: number,
	Potencia: { [string]: number },
	DuracionNodos: number,
}
local transformaciones: { [Player]: { [string]: Transformacion } } = {}
local lecturas: { [Player]: { Hasta: number, Usos: number } } = {}

-- Reservas de la resurrección geométrica (027) durante el casteo.
type ReservaRevive = {
	ShapeId: string,
	Generacion: number,
	Hasta: number,
	Lista: { { Caida: any, Token: string } },
}
local reservasRevive: { [Player]: ReservaRevive } = {}

-- Solicitudes de construcción rápida ya procesadas (no se repiten).
local solicitudes: { [Player]: { [string]: number } } = {}

-- Campos (zonas poligonales o circulares que pulsan).
type Campo = {
	Id: string,
	Duenio: Combatiente,
	Player: Player,
	Skill: string,
	Modo: Modo,
	Variante: Variante,
	Ficha: Ficha,
	Generacion: number,
	-- Polígono actual (nil = el campo está suspendido este pulso) o, si es
	-- circular, centro y radio.
	Poligono: (() -> { Vector3 }?)?,
	Centro: Vector3?,
	Radio: number?,
	ShapeId: string?,
	Hasta: number,
	Siguiente: number,
	Pulsos: { [Combatiente]: number },
	Control: { [Combatiente]: number },
	Escudados: { [Combatiente]: boolean },
	Atraido: { [Combatiente]: number },
	Primero: boolean,
	Pieza: BasePart?,
}
local campos: { Campo } = {}

-- Muros (Muralla de Vectores).
type Muro = { Pieza: BasePart, Player: Player, Arista: string, Generacion: number, Hasta: number }
local muros: { Muro } = {}

-- Piezas visibles por jugador.
type Piezas = { Nodos: { [string]: BasePart }, Aristas: { [string]: BasePart } }
local piezas: { [Player]: Piezas } = {}

local contador = 0

------------------------------------------------------------------------
-- Utilidades
------------------------------------------------------------------------

local function ahora(): number
	return CombatManager.Ahora()
end

local function fichaDe(hab: Habilidad): Ficha
	return B.Fichas[hab.Id]
end

local function avisar(player: Player?, texto: string, tipo: string?)
	if player then
		NetworkBridge.Server.FireClient("Notificacion", player, texto, tipo or "Error")
	end
end

local function esGeometra(c: Combatiente?): boolean
	local p = c and c.Player
	local datos = p and DataManager.GetData(p)
	return datos ~= nil and datos.Clase == CLASE
end

local function instanciaDe(c: Combatiente): string
	return CombatManager.InstanciaDe(c) or "Mundo"
end

local function planoDe(c: Combatiente): Plano?
	local p = c.Player
	if not p then
		return nil
	end
	local plano = planos[p]
	local inst = instanciaDe(c)
	if not plano then
		plano = PlanoGeometra.Nuevo(p.UserId, inst)
		planos[p] = plano
	end
	return plano
end

local function enParty(c: Combatiente, o: Combatiente): boolean
	if o == c then
		return true
	end
	local p, po = c.Player, o.Player
	if not p or not po then
		return false
	end
	return table.find(GrupoManager.MiembrosDe(p), po) ~= nil and not BandoManager.SonRivales(p, po)
end

-- Runa del momento: del arma del PERFIL (nunca de una Tool ni del cliente).
local function modoDe(c: Combatiente): Modo?
	local p = c.Player
	if not p then
		return nil
	end
	local datos = DataManager.GetData(p)
	if not datos or datos.Clase ~= CLASE then
		return nil
	end
	local arma = datos.Equipamiento.ArmaPrincipal
	if not arma then
		return ReglasGeometria.ModoDeArma(false, nil, false)
	end
	local def = ItemCatalog[arma.ItemId]
	return ReglasGeometria.ModoDeArma(true, if def then def.TipoArma else nil, ForjaConfig.Roto(arma))
end

local function extraDe(f: Ficha): { [string]: any }
	return f.Extra or ({} :: { [string]: any })
end

local function varianteDe(f: Ficha, modo: Modo): Variante
	local v = if modo == "MAGICAL" then f.Magico else f.Fisico
	return v or {}
end

local function publicarModo(player: Player)
	local c = CombatManager.DeJugador(player)
	local m = if c then modoDe(c) else nil
	player:SetAttribute("GeoModo", m or "")
end

local function transformDe(player: Player): (number, number, number)
	local t = ahora()
	local factor, rango, durNodos = 1, 0, 1
	local lista = transformaciones[player]
	if lista then
		for _, tr in lista do
			if tr.Hasta > t then
				factor = math.max(factor, tr.FactorLimites)
				rango = math.max(rango, tr.RangoExtra)
				durNodos = math.max(durNodos, tr.DuracionNodos)
			end
		end
	end
	return math.min(factor, B.Topes.FactorLimites), rango, durNodos
end

local function limitesDe(player: Player): PlanoGeometra.Limites
	local factor = transformDe(player)
	return PlanoGeometra.Limites(
		{ Nodos = B.Limites.Nodos, Aristas = B.Limites.Aristas, Figuras = B.Limites.Figuras },
		factor,
		B.Limites.Tope
	)
end

-- Extras de construcción: (rango de anclaje, largo de arista, ¿usa Lectura?)
local function extrasConstruccion(player: Player): (number, number, boolean)
	local _, rangoT = transformDe(player)
	local l = lecturas[player]
	local leyendo = l ~= nil and l.Hasta > ahora() and l.Usos > 0
	local rango = B.Colocacion.Rango + rangoT + (if leyendo then B.Lectura.RangoExtra else 0)
	local largo = B.Colocacion.LargoArista + (if leyendo then B.Lectura.LargoExtra else 0)
	return rango, largo, leyendo
end

local function gastarLectura(player: Player)
	local l = lecturas[player]
	if l and l.Hasta > ahora() and l.Usos > 0 then
		l.Usos -= 1
	end
end

local function statDe(c: Combatiente, modo: Modo): number
	local s = c.Stats :: any
	return (if modo == "MAGICAL" then s.Poder else s.Ataque) or 0
end

------------------------------------------------------------------------
-- Mundo: dónde se puede construir
------------------------------------------------------------------------

local carpeta: Folder? = nil
local function carpetaConstrucciones(): Folder
	local c = carpeta
	if c and c.Parent then
		return c
	end
	local nueva = Workspace:FindFirstChild("GeometraConstrucciones")
	if not (nueva and nueva:IsA("Folder")) then
		nueva = Instance.new("Folder")
		local f = nueva :: Folder
		f.Name = "GeometraConstrucciones"
		f:SetAttribute("Temporal", true) -- creada por el software, no es del mapa
		f.Parent = Workspace
	end
	carpeta = nueva :: Folder
	return nueva :: Folder
end

local paramsRayo = RaycastParams.new()
paramsRayo.FilterType = Enum.RaycastFilterType.Exclude
paramsRayo.RespectCanCollide = true
local paramsCaja = OverlapParams.new()
paramsCaja.FilterType = Enum.RaycastFilterType.Exclude
paramsCaja.RespectCanCollide = true

-- Lo que nunca cuenta como pared: las construcciones del Geómetra y los
-- personajes de los jugadores.
local function excluidos(c: Combatiente?): { Instance }
	local lista: { Instance } = { carpetaConstrucciones() }
	if c then
		table.insert(lista, c.Modelo)
	end
	for _, p in Players:GetPlayers() do
		local ch = p.Character
		if ch then
			table.insert(lista, ch)
		end
	end
	return lista
end

local function esPersonaje(inst: Instance): boolean
	local m = inst:FindFirstAncestorOfClass("Model")
	return m ~= nil and m:FindFirstChildOfClass("Humanoid") ~= nil
end

-- ¿Hay una pared (no un personaje) entre dos puntos?
local function pared(desde: Vector3, hasta: Vector3, c: Combatiente?): boolean
	local lista = excluidos(c)
	for _ = 1, 6 do
		paramsRayo.FilterDescendantsInstances = lista
		local r = Workspace:Raycast(desde, hasta - desde, paramsRayo)
		if not r then
			return false
		end
		if not esPersonaje(r.Instance) then
			return (r.Position - hasta).Magnitude > 1
		end
		local m = r.Instance:FindFirstAncestorOfClass("Model")
		table.insert(lista, m :: Instance)
	end
	return false
end

local function prohibido(inst: Instance): boolean
	local x: Instance? = inst
	while x and x ~= Workspace do
		if x:GetAttribute("SinConstruccion") == true or x:GetAttribute("SinBarreras") == true then
			return true
		end
		x = x.Parent
	end
	return false
end

-- Lugar de un nodo en el punto apuntado (o el motivo). `rango`: alcance
-- desde el Geómetra.
local function lugarNodo(c: Combatiente, punto: Vector3?, rango: number): (Vector3?, string?)
	if not punto or not ReglasGeometria.PuntoValido(punto, B.Colocacion.LimiteMapa) then
		return nil, "Apuntá a un lugar válido."
	end
	local p = punto :: Vector3
	local desde = c.Raiz.Position
	if ReglasGeometria.Largo(desde, p) > rango + 2 then
		return nil, "Está demasiado lejos."
	end
	paramsRayo.FilterDescendantsInstances = excluidos(c)
	local caida = B.Colocacion.SueloMax
	local suelo = Workspace:Raycast(p + Vector3.new(0, 3, 0), Vector3.new(0, -(caida + 3), 0), paramsRayo)
	if not suelo then
		return nil, "No hay suelo ahí."
	end
	if suelo.Instance:IsA("Terrain") and suelo.Material == Enum.Material.Water then
		return nil, "No se puede anclar sobre el agua."
	end
	if prohibido(suelo.Instance) then
		return nil, "Acá no se puede construir."
	end
	local pos = suelo.Position + Vector3.new(0, B.Colocacion.NodoSobreSuelo, 0)
	if math.abs(pos.Y - desde.Y) > 20 then
		return nil, "Demasiado alto o demasiado bajo."
	end
	paramsCaja.FilterDescendantsInstances = excluidos(c)
	-- Caja de 0,8: una de 1 tocaba el borde de un escalón de 1 stud al lado
	-- (QA en Studio 20/12: anclar junto al SpawnLocation daba «dentro de
	-- algo»). Tocar no es estar adentro.
	if #Workspace:GetPartBoundsInBox(CFrame.new(pos), Vector3.new(0.8, 0.8, 0.8), paramsCaja) > 0 then
		return nil, "Ese punto está dentro de algo."
	end
	if pared(desde + Vector3.new(0, 1.5, 0), pos, c) then
		return nil, "Hay algo en el medio."
	end
	if CerradurasManager.CercaDePuerta(pos, B.Colocacion.Puerta) then
		return nil, "No se puede anclar junto a una puerta."
	end
	return pos, nil
end

------------------------------------------------------------------------
-- Piezas visibles (reflejo del plano; nunca la fuente de verdad)
------------------------------------------------------------------------

local COLOR_FISICO = Color3.fromRGB(190, 195, 205)
local COLOR_MAGICO = Color3.fromRGB(90, 220, 255)
local COLOR_FIGURA = Color3.fromRGB(255, 200, 70)
local COLOR_SUSPENDIDA = Color3.fromRGB(150, 150, 150)

local function pieza(nombre: string, modo: Modo): Part
	local p = Instance.new("Part")
	p.Name = nombre
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = if modo == "MAGICAL" then Enum.Material.Neon else Enum.Material.Metal
	p.Color = if modo == "MAGICAL" then COLOR_MAGICO else COLOR_FISICO
	p:SetAttribute("Temporal", true)
	return p
end

local function sincronizar(player: Player)
	local plano = planos[player]
	local pz = piezas[player]
	if not pz then
		pz = { Nodos = {}, Aristas = {} }
		piezas[player] = pz
	end
	local folder = carpetaConstrucciones()
	-- Nodos.
	local vivos: { [string]: boolean } = {}
	if plano then
		for _, n in PlanoGeometra.NodosVivos(plano) do
			vivos[n.NodeId] = true
			local p = pz.Nodos[n.NodeId]
			if not p then
				local nueva = pieza("Nodo", n.RuneMode)
				nueva.Shape = Enum.PartType.Ball
				nueva.Size = Vector3.one * 1.4
				nueva:SetAttribute("Duenio", player.UserId)
				nueva:SetAttribute("NodeId", n.NodeId)
				nueva:SetAttribute("Modo", n.RuneMode)
				nueva.Parent = folder
				pz.Nodos[n.NodeId] = nueva
				p = nueva
			end
			local q = p :: BasePart
			q.CFrame = CFrame.new(n.Position)
			q:SetAttribute("Estado", n.State)
			q:SetAttribute("Seleccionado", plano.Seleccion == n.NodeId)
			q:SetAttribute("Movil", n.NodeType == "Movil")
		end
	end
	for id, p in pz.Nodos do
		if not vivos[id] then
			p:Destroy()
			pz.Nodos[id] = nil
		end
	end
	-- Aristas (doradas si forman parte de una figura válida).
	local enFigura: { [string]: string } = {}
	if plano then
		for _, f in plano.Figuras do
			for _, aid in f.Aristas do
				if f.Estado == "Valida" or f.Estado == "EnUso" then
					enFigura[aid] = "Valida"
				elseif f.Estado == "Suspendida" and not enFigura[aid] then
					enFigura[aid] = "Suspendida"
				end
			end
		end
	end
	local aristasVivas: { [string]: boolean } = {}
	if plano then
		for id, ar in plano.Aristas do
			local a, b = plano.Nodos[ar.A], plano.Nodos[ar.B]
			if not a or not b then
				continue
			end
			aristasVivas[id] = true
			local p = pz.Aristas[id]
			if not p then
				local nueva = pieza("Arista", ar.Modo)
				nueva:SetAttribute("Duenio", player.UserId)
				nueva:SetAttribute("AristaId", id)
				nueva.Parent = folder
				pz.Aristas[id] = nueva
				p = nueva
			end
			local q = p :: BasePart
			local largo = (b.Position - a.Position).Magnitude
			q.Size = Vector3.new(0.3, 0.3, math.max(0.1, largo))
			q.CFrame = CFrame.lookAt((a.Position + b.Position) / 2, b.Position)
			local estado = enFigura[id]
			q.Color = if estado == "Valida"
				then COLOR_FIGURA
				elseif estado == "Suspendida" then COLOR_SUSPENDIDA
				elseif ar.Modo == "MAGICAL" then COLOR_MAGICO
				else COLOR_FISICO
		end
	end
	for id, p in pz.Aristas do
		if not aristasVivas[id] then
			p:Destroy()
			pz.Aristas[id] = nil
		end
	end
	-- Atributos para la interfaz (el cliente solo muestra).
	if plano and player.Parent then
		local lim = limitesDe(player)
		local n, a, f = PlanoGeometra.Contar(plano)
		player:SetAttribute("GeoConteo", `{n}/{lim.Nodos}|{a}/{lim.Aristas}|{f}/{lim.Figuras}`)
		local partes: { string } = {}
		for _, fig in plano.Figuras do
			if fig.Estado == "Valida" or fig.Estado == "EnUso" or fig.Estado == "Suspendida" then
				local vence = math.huge
				for _, id in fig.Nodos do
					local nodo = plano.Nodos[id]
					if nodo then
						vence = math.min(vence, nodo.ExpiresAt)
					end
				end
				-- Hora del servidor (GetServerTimeNow) en que vence su primer
				-- nodo: el cliente calcula los segundos que quedan.
				local hasta = if vence == math.huge then 0 else math.floor(vence)
				table.insert(partes, `{fig.ShapeId}|{fig.Forma}|{fig.Estado}|{fig.Modo}|{hasta}|{fig.Convexa}`)
			end
		end
		player:SetAttribute("GeoFiguras", table.concat(partes, ";"))
		player:SetAttribute("GeoSeleccion", plano.Seleccion or "")
	end
end

local function limpiarPiezas(player: Player)
	local pz = piezas[player]
	if pz then
		for _, p in pz.Nodos do
			p:Destroy()
		end
		for _, p in pz.Aristas do
			p:Destroy()
		end
	end
	piezas[player] = nil
end

------------------------------------------------------------------------
-- Efectos por la tubería común
------------------------------------------------------------------------

local function aplicar(c: Combatiente, o: Combatiente, efecto: Efecto, hab: Habilidad)
	if CombatManager.EstaVivo(o) then
		CombatManager.AplicarEfecto(c, o, efecto, hab.Id, hab)
	end
end

local function darReduccion(o: Combatiente, clave: string, escuela: string, porcentaje: number, duracion: number)
	local lista = reducciones[o] or {}
	reducciones[o] = lista
	lista[clave] = { Escuela = escuela, Porcentaje = porcentaje, Hasta = ahora() + duracion }
	CombatManager.PublicarEfectos(o)
end

-- Debilitar: por escuela vale el MAYOR vigente (no se acumulan entre
-- Geómetras ni consigo mismo; la misma clave renueva).
local function debilitar(o: Combatiente, clave: string, escuela: string, porcentaje: number, duracion: number)
	local lista = debilitados[o] or {}
	debilitados[o] = lista
	lista[clave] = { Escuela = escuela, Porcentaje = porcentaje, Hasta = ahora() + duracion }
	CombatManager.PublicarEfectos(o)
end

-- Un golpe de la runa: daño (fórmula del motor con Ataque o Poder) y los
-- efectos secundarios de la variante. `mult` escala el daño (bono de nodo,
-- tamaño de figura); nunca los controles.
local function golpear(
	c: Combatiente,
	o: Combatiente,
	hab: Habilidad,
	modo: Modo,
	v: Variante,
	mult: number,
	controles: boolean
)
	if not CombatManager.PuedeImpactar(c, o) then
		return
	end
	local escuela: "Fisico" | "Magico" = ReglasGeometria.Escuela(modo)
	local escala: "Ataque" | "Poder" = ReglasGeometria.Escala(modo)
	local d = v.Danio
	if d then
		aplicar(
			c,
			o,
			{ Tipo = "Danio", Escuela = escuela, Base = d.Base * mult, Escala = escala, Factor = d.Factor * mult },
			hab
		)
	end
	local s = v.Sangrado
	if s then
		aplicar(c, o, {
			Tipo = "DanioTiempo",
			Escuela = "Fisico",
			Base = s.Base,
			Escala = "Ataque",
			Factor = s.Factor,
			Duracion = s.Duracion,
			Intervalo = s.Intervalo,
			Veneno = "SangradoVectorial",
			MaxStacks = 1,
		}, hab)
	end
	if not controles then
		return
	end
	local r = v.Ralentizar
	if r then
		aplicar(c, o, { Tipo = "Ralentizar", Porcentaje = r.Porcentaje, Duracion = r.Duracion }, hab)
	end
	if v.Inmovilizar then
		aplicar(c, o, { Tipo = "Inmovilizar", Duracion = v.Inmovilizar }, hab)
	end
	if v.Aturdir then
		aplicar(c, o, { Tipo = "Aturdir", Duracion = v.Aturdir }, hab)
	end
	if v.Silenciar then
		aplicar(c, o, { Tipo = "Silenciar", Duracion = v.Silenciar, ReduccionJefes = true, Rendimientos = true }, hab)
	end
	if v.Interrumpir then
		aplicar(c, o, { Tipo = "Interrumpir" }, hab)
	end
	local db = v.Debilitar
	if db then
		debilitar(o, hab.Id, escuela, db.Porcentaje, db.Duracion)
	end
end

-- Enemigos atacables en un radio (los que el motor considera enemigos y,
-- además, a los que este golpe les puede pegar: PvP, instancia, sigilo).
local function enemigosEn(c: Combatiente, centro: Vector3, radio: number): { Combatiente }
	local out: { Combatiente } = {}
	for _, o in CombatManager.EnemigosEnRadio(c, centro, radio) do
		if CombatManager.PuedeImpactar(c, o) then
			table.insert(out, o)
		end
	end
	return out
end

-- La Party del Geómetra (él incluido) viva, en la instancia, en radio.
local function partyEn(c: Combatiente, centro: Vector3, radio: number, max: number): { Combatiente }
	local out: { Combatiente } = {}
	if CombatManager.EstaVivo(c) and (c.Raiz.Position - centro).Magnitude <= radio then
		table.insert(out, c)
	end
	for _, o in CombatManager.AliadosEnRadio(c, centro, radio) do
		if #out >= max then
			break
		end
		if
			o ~= c
			and o.Player
			and enParty(c, o)
			and CombatManager.MismaInstancia(c, o)
			and CombatManager.EstaVivo(o)
		then
			table.insert(out, o)
		end
	end
	return out
end

local function dentro(pts: { Vector3 }, o: Combatiente): boolean
	return ReglasGeometria.Contiene(pts, o.Raiz.Position, B.Colocacion.AlturaContencion)
end

------------------------------------------------------------------------
-- Comprobaciones comunes
------------------------------------------------------------------------

local function puedeBase(c: Combatiente): (Modo?, string?)
	if not c.Player then
		return nil, "Solo los jugadores."
	end
	local m: Modo? = modoDe(c)
	if not m then
		return nil, "Tu arma no sirve para las runas: espada, daga o báculo (o ninguna)."
	end
	return m, nil
end

local function figuraPara(c: Combatiente, hab: Habilidad, apunte: Vector3?): (Figura?, string?)
	local plano = planoDe(c)
	if not plano then
		return nil, "No tenés figuras."
	end
	local f = fichaDe(hab)
	local fig = f.Figura
	if not fig then
		return nil, "Esta técnica no usa figuras."
	end
	local elegida, motivo = PlanoGeometra.Elegir(plano, {
		Forma = fig.Forma,
		Convexa = fig.Convexa,
		Cerca = if hab.Id == "GEOMETER_026" then nil else apunte,
	}, instanciaDe(c))
	if not elegida then
		return nil, motivo
	end
	local pts = PlanoGeometra.Posiciones(plano, elegida.Nodos)
	if not pts then
		return nil, "Tu figura ya no existe."
	end
	local centro = ReglasGeometria.Centroide(pts)
	if ReglasGeometria.Largo(centro, c.Raiz.Position) > f.Rango + 4 then
		return nil, "Tu figura está demasiado lejos."
	end
	return elegida, nil
end

------------------------------------------------------------------------
-- I · Vectores y anclajes
------------------------------------------------------------------------

local function puedeAnclaje(c: Combatiente, _hab: Habilidad, _o: Combatiente?, apunte: Vector3?): string?
	local _, motivo = puedeBase(c)
	if motivo then
		return motivo
	end
	local player = c.Player :: Player
	local plano = planoDe(c) :: Plano
	local lim = limitesDe(player)
	local n = PlanoGeometra.Contar(plano)
	if n >= lim.Nodos then
		return `Ya tenés {lim.Nodos} nodos.`
	end
	local rango = extrasConstruccion(player)
	local _, m = lugarNodo(c, apunte, rango)
	return m
end

local function anclaje(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?)
	local player = c.Player :: Player
	local modo: Modo? = modoDe(c)
	local plano = planoDe(c)
	local rango, _, leyendo = extrasConstruccion(player)
	local pos = lugarNodo(c, apunte, rango)
	if not modo or not plano or not pos then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local _, _, durNodos = transformDe(player)
	local nodo, motivo = PlanoGeometra.AgregarNodo(plano, {
		Posicion = pos,
		Modo = modo,
		Skill = hab.Id,
		Duracion = B.Colocacion.DuracionNodo * durNodos,
	}, ahora(), limitesDe(player))
	if not nodo then
		avisar(player, motivo or "No se pudo anclar.")
		CombatManager.Reembolsar(c, hab)
		return
	end
	plano.Seleccion = nodo.NodeId
	if leyendo and ReglasGeometria.Largo(c.Raiz.Position, pos) > B.Colocacion.Rango then
		gastarLectura(player)
	end
	sincronizar(player)
end

local function destinoConexion(c: Combatiente, apunte: Vector3?): (string?, string?, string?)
	local player = c.Player :: Player
	local plano = planoDe(c) :: Plano
	local sel = plano.Seleccion
	if not sel or not plano.Nodos[sel] then
		return nil, nil, "Primero seleccioná un nodo (anclá uno o elegilo)."
	end
	if not apunte or not ReglasGeometria.PuntoValido(apunte, B.Colocacion.LimiteMapa) then
		return nil, nil, "Apuntá a otro nodo tuyo."
	end
	local destino = PlanoGeometra.NodoCerca(plano, apunte :: Vector3, 6, sel)
	if not destino then
		return nil, nil, "Apuntá a otro nodo tuyo."
	end
	local _, largo = extrasConstruccion(player)
	local a = plano.Nodos[sel]
	if ReglasGeometria.Largo(a.Position, destino.Position) > largo then
		return nil, nil, "Están demasiado lejos para conectarlos."
	end
	if pared(a.Position, destino.Position, c) then
		return nil, nil, "Hay algo entre los dos nodos."
	end
	return sel, destino.NodeId, nil
end

local function puedeConectar(c: Combatiente, _hab: Habilidad, _o: Combatiente?, apunte: Vector3?): string?
	local _, motivo = puedeBase(c)
	if motivo then
		return motivo
	end
	local player = c.Player :: Player
	local plano = planoDe(c) :: Plano
	local _, a = PlanoGeometra.Contar(plano)
	local lim = limitesDe(player)
	if a >= lim.Aristas then
		return `Ya tenés {lim.Aristas} conexiones.`
	end
	local _, _, m = destinoConexion(c, apunte)
	return m
end

local function conectar(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?)
	local player = c.Player :: Player
	local modo: Modo? = modoDe(c)
	local plano = planoDe(c)
	local a, b, m = destinoConexion(c, apunte)
	if not modo or not plano or not a or not b then
		avisar(player, m or "No se pudo conectar.")
		CombatManager.Reembolsar(c, hab)
		return
	end
	local _, largo, leyendo = extrasConstruccion(player)
	local ar, fig, aviso = PlanoGeometra.Conectar(plano, a, b, modo, ahora(), limitesDe(player), TOL, largo)
	if not ar then
		avisar(player, aviso or "No se pudo conectar.")
		CombatManager.Reembolsar(c, hab)
		return
	end
	plano.Seleccion = b
	if
		leyendo
		and ReglasGeometria.Largo(plano.Nodos[a].Position, plano.Nodos[b].Position) > B.Colocacion.LargoArista
	then
		gastarLectura(player)
	end
	if fig then
		local nombres = { Triangulo = "Triángulo", Cuadrilatero = "Cuadrilátero", Hexagono = "Hexágono" }
		avisar(player, `{nombres[fig.Forma] or fig.Forma} listo.`, "Info")
	elseif aviso then
		avisar(player, `El ciclo no forma figura: {aviso}`)
	end
	sincronizar(player)
end

-- 002: la línea hasta el enemigo o hasta un nodo propio.
local function extremoVector(
	c: Combatiente,
	hab: Habilidad,
	o: Combatiente?,
	apunte: Vector3?
): (Vector3?, boolean, string?)
	if o then
		return o.Raiz.Position, false, nil
	end
	local plano = planoDe(c)
	if plano and apunte and ReglasGeometria.PuntoValido(apunte, B.Colocacion.LimiteMapa) then
		local n = PlanoGeometra.NodoCerca(plano, apunte, 6, nil)
		if n and ReglasGeometria.Largo(n.Position, c.Raiz.Position) <= fichaDe(hab).Rango + 2 then
			return n.Position, true, nil
		end
	end
	return nil, false, "Apuntá a un enemigo o a un nodo tuyo."
end

local function puedeVector(c: Combatiente, hab: Habilidad, o: Combatiente?, apunte: Vector3?): string?
	local _, motivo = puedeBase(c)
	if motivo then
		return motivo
	end
	local _, _, m = extremoVector(c, hab, o, apunte)
	return m
end

local function vector(c: Combatiente, hab: Habilidad, o: Combatiente?, apunte: Vector3?)
	local modo: Modo? = modoDe(c)
	local fin, enNodo = extremoVector(c, hab, o, apunte)
	if not modo or not fin then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local extra = extraDe(f)
	local desde = c.Raiz.Position
	local hasta = fin :: Vector3
	-- La línea se corta en la primera pared.
	paramsRayo.FilterDescendantsInstances = excluidos(c)
	local corte = Workspace:Raycast(desde + Vector3.new(0, 1.5, 0), hasta - desde, paramsRayo)
	if corte and not esPersonaje(corte.Instance) then
		hasta = corte.Position
		enNodo = false
	end
	local largo = ReglasGeometria.Largo(desde, hasta)
	local candidatos: { { O: Combatiente, T: number } } = {}
	for _, e in enemigosEn(c, (desde + hasta) / 2, largo / 2 + 4) do
		local d, t = ReglasGeometria.DistanciaSegmento(e.Raiz.Position, desde, hasta)
		if d <= (extra.AnchoLinea or 2.5) then
			table.insert(candidatos, { O = e, T = t })
		end
	end
	table.sort(candidatos, function(x, y)
		return x.T < y.T
	end)
	local mult = if enNodo then 1 + (extra.BonoNodo or 0) else 1
	local v = varianteDe(f, modo)
	for i = 1, math.min(#candidatos, f.MaxObjetivos or 3) do
		golpear(c, candidatos[i].O, hab, modo, v, mult, true)
	end
end

local function puedeDesplazar(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?): string?
	local modo: Modo?, motivo: string? = puedeBase(c)
	if motivo or not modo then
		return motivo
	end
	if CombatManager.Inmovil(c) then
		return "No te podés mover."
	end
	local v = varianteDe(fichaDe(hab), modo)
	local desde = c.Raiz.Position
	local hacia = if apunte then Vector3.new(apunte.X - desde.X, 0, apunte.Z - desde.Z) else Vector3.zero
	if hacia.Magnitude < 0.5 then
		hacia = Vector3.new(c.Raiz.CFrame.LookVector.X, 0, c.Raiz.CFrame.LookVector.Z)
	end
	if hacia.Magnitude < 1e-3 then
		return "Mirá hacia adelante."
	end
	local destino = desde + hacia.Unit * (v.Distancia or 12)
	if not Desplazamiento.LugarSeguro(c, desde, destino, destino + hacia.Unit) then
		return "No hay un camino libre."
	end
	return nil
end

local function desplazar(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?)
	local modo: Modo? = modoDe(c)
	if not modo then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local v = varianteDe(fichaDe(hab), modo)
	local desde = c.Raiz.Position
	local hacia = if apunte then Vector3.new(apunte.X - desde.X, 0, apunte.Z - desde.Z) else Vector3.zero
	if hacia.Magnitude < 0.5 then
		hacia = Vector3.new(c.Raiz.CFrame.LookVector.X, 0, c.Raiz.CFrame.LookVector.Z)
	end
	local destino = if hacia.Magnitude > 1e-3 then desde + hacia.Unit * (v.Distancia or 12) else desde
	local cf = Desplazamiento.LugarSeguro(c, desde, destino, destino + hacia)
	if not cf or not Desplazamiento.Mover(c, cf) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local r = v.Reduccion
	if r then
		darReduccion(c, hab.Id, ReglasGeometria.Escuela(modo), r.Porcentaje, r.Duracion)
	end
end

local function puedeObjetivo(c: Combatiente, _hab: Habilidad, o: Combatiente?): string?
	local _, motivo = puedeBase(c)
	if motivo then
		return motivo
	end
	if not o or not CombatManager.PuedeImpactar(c, o) then
		return "Necesitás un enemigo al que se le pueda pegar."
	end
	return nil
end

local function golpe(c: Combatiente, hab: Habilidad, o: Combatiente?)
	local modo: Modo? = modoDe(c)
	if not modo or not o then
		CombatManager.Reembolsar(c, hab)
		return
	end
	golpear(c, o, hab, modo, varianteDe(fichaDe(hab), modo), 1, true)
end

local function puedePropia(c: Combatiente): string?
	local _, motivo = puedeBase(c)
	return motivo
end

local function estabilidad(c: Combatiente, hab: Habilidad)
	local modo: Modo? = modoDe(c)
	if not modo then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local v = varianteDe(fichaDe(hab), modo)
	local r = v.Reduccion
	if r then
		darReduccion(c, hab.Id, ReglasGeometria.Escuela(modo), r.Porcentaje, r.Duracion)
	end
	local e = v.Escudo
	if e then
		CombatManager.DarEscudo(c, e.Base + e.Factor * statDe(c, modo), e.Duracion)
	end
end

-- 007: el destino del objetivo (o el motivo).
local function destinoImpulso(c: Combatiente, hab: Habilidad, o: Combatiente, modo: Modo): (CFrame?, string?)
	if CombatManager.EsJefe(o) or not CombatManager.Desplazable(o) then
		return nil, "No se lo puede mover."
	end
	local v = varianteDe(fichaDe(hab), modo)
	local dist = (v.Distancia or 8) * CombatManager.FactorEmpuje(o)
	if dist < 0.5 then
		return nil, "Resiste el impulso."
	end
	local pos = o.Raiz.Position
	local dir: Vector3
	if modo == "MAGICAL" then
		-- Hacia el nodo propio más cercano (o hacia el Geómetra), sin pasarse.
		local plano = planoDe(c)
		local n = if plano then PlanoGeometra.NodoCerca(plano, pos, 40, nil) else nil
		local hacia = if n then n.Position else c.Raiz.Position
		local d = Vector3.new(hacia.X - pos.X, 0, hacia.Z - pos.Z)
		if d.Magnitude < 2.5 then
			return nil, "Ya está ahí."
		end
		dist = math.min(dist, d.Magnitude - 2)
		dir = d.Unit
	else
		local d = Vector3.new(pos.X - c.Raiz.Position.X, 0, pos.Z - c.Raiz.Position.Z)
		dir = if d.Magnitude > 1e-3
			then d.Unit
			else Vector3.new(c.Raiz.CFrame.LookVector.X, 0, c.Raiz.CFrame.LookVector.Z).Unit
	end
	local cf = Desplazamiento.LugarSeguro(o, pos, pos + dir * dist, nil)
	if not cf then
		return nil, "No hay lugar para moverlo."
	end
	return cf, nil
end

local function puedeImpulso(c: Combatiente, hab: Habilidad, o: Combatiente?): string?
	local m = puedeObjetivo(c, hab, o)
	if m then
		return m
	end
	local modo: Modo = modoDe(c) :: any
	local _, motivo = destinoImpulso(c, hab, o :: Combatiente, modo)
	return motivo
end

local function impulso(c: Combatiente, hab: Habilidad, o: Combatiente?)
	local modo: Modo? = modoDe(c)
	if not modo or not o or not CombatManager.PuedeImpactar(c, o) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local cf = destinoImpulso(c, hab, o, modo)
	if not cf or not Desplazamiento.Mover(o, cf) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	CombatManager.AgresionPvP(c, o)
end

local function lectura(c: Combatiente, hab: Habilidad)
	local player = c.Player :: Player
	local plano = planoDe(c)
	if not plano then
		CombatManager.Reembolsar(c, hab)
		return
	end
	lecturas[player] = { Hasta = ahora() + B.Lectura.Duracion, Usos = B.Lectura.Usos }
	local cierres = PlanoGeometra.CierresPosibles(plano, 6)
	local partes: { string } = {}
	for _, par in cierres do
		table.insert(partes, `{par[1]},{par[2]}`)
	end
	player:SetAttribute("GeoCierres", table.concat(partes, ";"))
	player:SetAttribute("GeoLecturaHasta", ahora() + B.Lectura.Duracion)
	local n, a, f = PlanoGeometra.Contar(plano)
	avisar(player, `Plano: {n} nodos, {a} conexiones, {f} figuras, {#cierres} cierres posibles.`, "Info")
	sincronizar(player)
end

------------------------------------------------------------------------
-- Campos
------------------------------------------------------------------------

local function nuevoId(prefijo: string): string
	contador += 1
	return `{prefijo}{contador}`
end

local function terminarCampo(i: number)
	local cp = campos[i]
	table.remove(campos, i)
	if cp.ShapeId then
		local plano = planos[cp.Player]
		if plano then
			PlanoGeometra.Liberar(plano, cp.ShapeId, cp.Id)
			sincronizar(cp.Player)
		end
	end
	local p = cp.Pieza
	if p then
		p:Destroy()
	end
end

local function camposDe(player: Player): number
	local n = 0
	for _, cp in campos do
		if cp.Player == player then
			n += 1
		end
	end
	return n
end

local function crearCampo(cp: Campo)
	-- Presupuesto: el más viejo del mismo Geómetra deja lugar.
	while camposDe(cp.Player) >= B.Limites.Campos do
		for i, otro in campos do
			if otro.Player == cp.Player then
				terminarCampo(i)
				break
			end
		end
	end
	if cp.Centro and cp.Radio then
		local p = Instance.new("Part")
		p.Name = cp.Skill
		p.Shape = Enum.PartType.Cylinder
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.ForceField
		p.Color = if cp.Modo == "MAGICAL" then COLOR_MAGICO else COLOR_FISICO
		p.Size = Vector3.new(0.3, cp.Radio * 2, cp.Radio * 2)
		p.CFrame = CFrame.new(cp.Centro + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
		p:SetAttribute("Temporal", true)
		p.Parent = carpetaConstrucciones()
		cp.Pieza = p
	end
	table.insert(campos, cp)
end

-- Un pulso de un campo. Los objetivos y la contención se miran en el pulso
-- (posición real de ahora), con presupuesto por pulso y por objetivo.
local function pulsoCampo(cp: Campo, t: number)
	local c = cp.Duenio
	local pts: { Vector3 }? = nil
	if cp.Poligono then
		pts = (cp.Poligono :: () -> { Vector3 }?)()
		if not pts then
			return -- figura deformada o rota: el campo no actúa este pulso
		end
	end
	local function contiene(o: Combatiente): boolean
		if pts then
			return dentro(pts, o)
		end
		local centro = cp.Centro :: Vector3
		return (o.Raiz.Position - centro).Magnitude <= (cp.Radio or 0)
	end
	local centro: Vector3, radio: number
	if pts then
		centro = ReglasGeometria.Centroide(pts)
		radio = ReglasGeometria.RadioCircunscrito(pts, centro) + 1
	else
		centro, radio = cp.Centro :: Vector3, cp.Radio or 0
	end
	local hab = GeometraConfig.Habilidades[GeometraConfig.Indice(cp.Skill) :: number]
	local v = cp.Variante
	local campo = cp.Ficha.Campo
	local max = if campo then campo.MaxObjetivos else 8
	local maxPulsos = if campo then campo.MaxPulsosPorObjetivo else 10
	local esProteccion = cp.Skill == "GEOMETER_011" or cp.Skill == "GEOMETER_016"
	local escuela = ReglasGeometria.Escuela(cp.Modo)
	if esProteccion then
		local n = 0
		for _, a in partyEn(c, centro, radio, max) do
			if contiene(a) then
				n += 1
				local r = v.Reduccion
				if r then
					darReduccion(a, cp.Id, escuela, r.Porcentaje, r.Duracion)
				end
				local e = v.Escudo
				if e and not cp.Escudados[a] then
					cp.Escudados[a] = true
					CombatManager.DarEscudo(a, e.Base + e.Factor * statDe(c, cp.Modo), e.Duracion)
				end
			end
		end
		-- El Campo de Paralelismo mágico además frena a los enemigos de adentro.
		if cp.Skill == "GEOMETER_016" and v.Ralentizar then
			for _, o in enemigosEn(c, centro, radio) do
				if contiene(o) then
					local r = v.Ralentizar :: { Porcentaje: number, Duracion: number }
					aplicar(c, o, { Tipo = "Ralentizar", Porcentaje = r.Porcentaje, Duracion = r.Duracion }, hab)
				end
			end
		end
		return
	end
	local n = 0
	for _, o in enemigosEn(c, centro, radio) do
		if n >= max then
			break
		end
		if not contiene(o) then
			continue
		end
		local pulsos = cp.Pulsos[o] or 0
		if pulsos >= maxPulsos then
			continue
		end
		cp.Pulsos[o] = pulsos + 1
		n += 1
		if cp.Skill == "GEOMETER_019" then
			-- Estasis: control por pulso con tope total por objetivo.
			local tope = (extraDe(cp.Ficha).TopeControl or 4) :: number
			local usado = cp.Control[o] or 0
			if v.Inmovilizar and usado + v.Inmovilizar <= tope then
				cp.Control[o] = usado + v.Inmovilizar
				aplicar(c, o, { Tipo = "Inmovilizar", Duracion = v.Inmovilizar }, hab)
			end
			if v.Ralentizar then
				aplicar(
					c,
					o,
					{ Tipo = "Ralentizar", Porcentaje = v.Ralentizar.Porcentaje, Duracion = v.Ralentizar.Duracion },
					hab
				)
			end
			if v.Interrumpir and pulsos == 0 then
				aplicar(c, o, { Tipo = "Interrumpir" }, hab)
			end
		elseif cp.Skill == "GEOMETER_022" then
			-- Gravedad: atracción limitada hacia el centro (nunca jefes).
			if v.Atraccion and not CombatManager.EsJefe(o) and CombatManager.Desplazable(o) then
				local total = (extraDe(cp.Ficha).AtraccionTotal or 12) :: number
				local ya = cp.Atraido[o] or 0
				local pos = o.Raiz.Position
				local d = Vector3.new(centro.X - pos.X, 0, centro.Z - pos.Z)
				local paso = math.min(v.Atraccion, total - ya, math.max(0, d.Magnitude - 2))
				if paso > 0.5 then
					local cf = Desplazamiento.LugarSeguro(o, pos, pos + d.Unit * paso, nil)
					if cf and Desplazamiento.Mover(o, cf) then
						cp.Atraido[o] = ya + paso
					end
				end
			end
			if v.Inmovilizar and pulsos == 0 then
				aplicar(c, o, { Tipo = "Inmovilizar", Duracion = v.Inmovilizar }, hab)
			end
			if v.Ralentizar then
				aplicar(
					c,
					o,
					{ Tipo = "Ralentizar", Porcentaje = v.Ralentizar.Porcentaje, Duracion = v.Ralentizar.Duracion },
					hab
				)
			end
		elseif cp.Skill == "GEOMETER_028" then
			-- Dominio Absoluto: daño por pulso; el control fuerte solo al entrar.
			golpear(c, o, hab, cp.Modo, { Danio = v.Danio }, 1, false)
			if pulsos == 0 then
				if v.Inmovilizar then
					aplicar(c, o, { Tipo = "Inmovilizar", Duracion = v.Inmovilizar }, hab)
				end
				if v.Aturdir then
					aplicar(c, o, { Tipo = "Aturdir", Duracion = v.Aturdir }, hab)
				end
			end
			if v.Ralentizar then
				aplicar(
					c,
					o,
					{ Tipo = "Ralentizar", Porcentaje = v.Ralentizar.Porcentaje, Duracion = v.Ralentizar.Duracion },
					hab
				)
			end
		else
			-- Hexágono de Dominio (017): daño, y en mágica lentitud y debilidad.
			golpear(c, o, hab, cp.Modo, v, 1, true)
		end
	end
	local _ = t
end

local function tickCampos(t: number)
	for i = #campos, 1, -1 do
		local cp = campos[i]
		local p = cp.Player
		local plano = planos[p]
		local vigente = CombatManager.EstaVivo(cp.Duenio)
			and p.Parent ~= nil
			and plano ~= nil
			and plano.Generacion == cp.Generacion
			and t < cp.Hasta
		if vigente and cp.ShapeId then
			local f = (plano :: Plano).Figuras[cp.ShapeId]
			vigente = f ~= nil and (f.Estado == "EnUso" or f.Estado == "Valida" or f.Estado == "Suspendida")
		end
		if not vigente then
			terminarCampo(i)
		elseif t >= cp.Siguiente then
			local cf = cp.Ficha.Campo
			cp.Siguiente = t + (if cf then cf.Intervalo else 1)
			local ok, err = pcall(function(): nil
				pulsoCampo(cp, t)
				return nil
			end)
			if not ok then
				warn(`[Geometra] pulso de {cp.Skill}: {err}`)
			end
			cp.Primero = false
		end
	end
end

-- Un campo sobre una figura propia (la ocupa mientras dura).
local function campoFigura(c: Combatiente, hab: Habilidad, apunte: Vector3?)
	local player = c.Player :: Player
	local plano = planoDe(c)
	local fig = figuraPara(c, hab, apunte)
	if not plano or not fig then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local id = nuevoId("C")
	local gen = plano.Generacion
	if not PlanoGeometra.Ocupar(plano, fig.ShapeId, gen, id) then
		avisar(player, "Esa figura ya está en uso.")
		CombatManager.Reembolsar(c, hab)
		return
	end
	local shapeId = fig.ShapeId
	local campo = f.Campo :: GeometraBalanceConfig.Campo
	crearCampo({
		Id = id,
		Duenio = c,
		Player = player,
		Skill = hab.Id,
		Modo = fig.Modo,
		Variante = varianteDe(f, fig.Modo),
		Ficha = f,
		Generacion = gen,
		Poligono = function(): { Vector3 }?
			local fx = plano.Figuras[shapeId]
			if not fx or fx.Estado ~= "EnUso" then
				return nil
			end
			return PlanoGeometra.Posiciones(plano, fx.Nodos)
		end,
		ShapeId = shapeId,
		Hasta = ahora() + campo.Duracion,
		Siguiente = ahora(),
		Pulsos = {},
		Control = {},
		Escudados = {},
		Atraido = {},
		Primero = true,
	})
	sincronizar(player)
end

local function puedeCampoFigura(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?): string?
	local _, motivo = puedeBase(c)
	if motivo then
		return motivo
	end
	local _, m = figuraPara(c, hab, apunte)
	return m
end

------------------------------------------------------------------------
-- II · Figuras
------------------------------------------------------------------------

-- Daño sobre los enemigos DENTRO de una figura (y la consume si corresponde).
local function golpeFigura(c: Combatiente, hab: Habilidad, apunte: Vector3?)
	local player = c.Player :: Player
	local plano = planoDe(c)
	local fig = figuraPara(c, hab, apunte)
	if not plano or not fig then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local pts = PlanoGeometra.Posiciones(plano, fig.Nodos) :: { Vector3 }
	local f = fichaDe(hab)
	local gen = plano.Generacion
	local shapeId = fig.ShapeId
	local consume = f.Figura ~= nil and (f.Figura :: GeometraBalanceConfig.Figura).Consume
	-- Primero se consume (una sola vez): si otra operación la tomó en el
	-- medio, no se aplica nada.
	if consume and not PlanoGeometra.Consumir(plano, shapeId, gen) then
		avisar(player, "Esa figura ya no está disponible.")
		CombatManager.Reembolsar(c, hab)
		return
	end
	local mult = 1
	local extra = extraDe(f)
	if extra.Multiplicador then
		mult = (extra.Multiplicador :: any)[fig.Forma] or 1
	end
	local centro = ReglasGeometria.Centroide(pts)
	local radio = ReglasGeometria.RadioCircunscrito(pts, centro) + 1
	local v = varianteDe(f, fig.Modo)
	local n = 0
	for _, o in enemigosEn(c, centro, radio) do
		if n >= (f.MaxObjetivos or 8) then
			break
		end
		if dentro(pts, o) then
			n += 1
			golpear(c, o, hab, fig.Modo, v, mult, true)
		end
	end
	sincronizar(player)
end

local function puedeGolpeFigura(c: Combatiente, hab: Habilidad, o: Combatiente?, apunte: Vector3?): string?
	return puedeCampoFigura(c, hab, o, apunte)
end

-- 010: la arista propia más cercana al punto apuntado y el lugar del muro.
local function lugarMuralla(c: Combatiente, hab: Habilidad, apunte: Vector3?): (CFrame?, Vector3?, string?, string?)
	local plano = planoDe(c)
	if not plano or not apunte or not ReglasGeometria.PuntoValido(apunte, B.Colocacion.LimiteMapa) then
		return nil, nil, nil, "Apuntá a una conexión tuya."
	end
	local mejor: string? = nil
	local dist = 6
	for id, ar in plano.Aristas do
		local a, b = plano.Nodos[ar.A], plano.Nodos[ar.B]
		if a and b then
			local d = ReglasGeometria.DistanciaSegmento(apunte :: Vector3, a.Position, b.Position)
			if d <= dist then
				mejor, dist = id, d
			end
		end
	end
	if not mejor then
		return nil, nil, nil, "Apuntá a una conexión tuya."
	end
	local ar = plano.Aristas[mejor :: string]
	local a, b = plano.Nodos[ar.A].Position, plano.Nodos[ar.B].Position
	local f = fichaDe(hab)
	local extra = extraDe(f)
	local largo = ReglasGeometria.Largo(a, b)
	if largo > (extra.LargoMax or 24) then
		return nil, nil, nil, "Esa conexión es demasiado larga para un muro."
	end
	if ReglasGeometria.Largo((a + b) / 2, c.Raiz.Position) > f.Rango + 4 then
		return nil, nil, nil, "Esa conexión está demasiado lejos."
	end
	local alto = extra.Alto or 7
	local base = math.min(a.Y, b.Y) - B.Colocacion.NodoSobreSuelo
	local medio = Vector3.new((a.X + b.X) / 2, base + alto / 2, (a.Z + b.Z) / 2)
	local fin = Vector3.new(b.X, medio.Y, b.Z)
	local cf = CFrame.lookAt(medio, fin)
	local tam = Vector3.new(extra.Grosor or 1.5, alto, largo)
	-- Nadie adentro, nada prohibido, ninguna puerta, y sin sellar el paso.
	paramsCaja.FilterDescendantsInstances = { carpetaConstrucciones() }
	for _, p in Workspace:GetPartBoundsInBox(cf, tam + Vector3.new(1, 0, 1), paramsCaja) do
		local m = p:FindFirstAncestorOfClass("Model")
		if m and CombatManager.Obtener(m) then
			return nil, nil, nil, "Hay alguien en el medio."
		end
		if prohibido(p) then
			return nil, nil, nil, "Acá no se pueden poner barreras."
		end
	end
	if CerradurasManager.CercaDePuerta(medio, 8) then
		return nil, nil, nil, "No podés trabar una puerta."
	end
	local dir = cf.LookVector
	local libre = false
	for _, lado in { 1, -1 } do
		local borde = medio + dir * lado * (largo / 2 + 0.2)
		if not pared(borde, borde + dir * lado * 6, c) then
			libre = true
		end
	end
	if not libre then
		return nil, nil, nil, "Cerraría el paso."
	end
	return cf, tam, mejor, nil
end

local function puedeMuralla(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?): string?
	local _, motivo = puedeBase(c)
	if motivo then
		return motivo
	end
	local _, _, _, m = lugarMuralla(c, hab, apunte)
	return m
end

local function muralla(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?)
	local player = c.Player :: Player
	local modo: Modo? = modoDe(c)
	local plano = planoDe(c)
	local cf, tam, arista = lugarMuralla(c, hab, apunte)
	if not modo or not plano or not cf or not tam or not arista then
		CombatManager.Reembolsar(c, hab)
		return
	end
	-- Presupuesto: el muro más viejo del mismo Geómetra deja lugar.
	local propios = 0
	for _, m in muros do
		if m.Player == player then
			propios += 1
		end
	end
	while propios >= B.Limites.Estructuras do
		for i, m in muros do
			if m.Player == player then
				m.Pieza:Destroy()
				table.remove(muros, i)
				propios -= 1
				break
			end
		end
	end
	local extra = extraDe(fichaDe(hab))
	local p = Instance.new("Part")
	p.Name = "MurallaDeVectores"
	p.Size = tam
	p.CFrame = cf
	p.Anchored = true
	-- Física: muro metálico (frena el paso). Mágica: barrera de energía que
	-- no frena cuerpos pero sí la visión y los ataques a distancia.
	p.CanCollide = modo == "PHYSICAL"
	p.CanQuery = true
	p.CanTouch = false
	p.Material = if modo == "MAGICAL" then Enum.Material.ForceField else Enum.Material.Metal
	p.Color = if modo == "MAGICAL" then COLOR_MAGICO else COLOR_FISICO
	p.Transparency = if modo == "MAGICAL" then 0.3 else 0
	p:SetAttribute("Temporal", true)
	p:SetAttribute("Duenio", player.UserId)
	p.Parent = carpetaConstrucciones()
	CombatManager.RegistrarBarrera(p)
	local dur = (if modo == "MAGICAL" then extra.DuracionMagico else extra.DuracionFisico) or 10
	local muro: Muro = {
		Pieza = p,
		Player = player,
		Arista = arista,
		Generacion = plano.Generacion,
		Hasta = ahora() + (dur :: number),
	}
	table.insert(muros, muro)
end

local function prisma(c: Combatiente, hab: Habilidad, o: Combatiente?)
	local modo: Modo? = modoDe(c)
	if not modo or not o then
		CombatManager.Reembolsar(c, hab)
		return
	end
	golpear(c, o, hab, modo, varianteDe(fichaDe(hab), modo), 1, true)
end

-- 013: los cruces entre aristas propias (sin vértice común), los más cercanos
-- al punto apuntado.
local function cruces(c: Combatiente, hab: Habilidad, apunte: Vector3?): { Vector3 }
	local plano = planoDe(c)
	local out: { Vector3 } = {}
	if not plano then
		return out
	end
	local lista: { { A: Vector3, B: Vector3, IA: string, IB: string } } = {}
	for _, ar in plano.Aristas do
		local a, b = plano.Nodos[ar.A], plano.Nodos[ar.B]
		if a and b then
			table.insert(lista, { A = a.Position, B = b.Position, IA = ar.A, IB = ar.B })
		end
	end
	local f = fichaDe(hab)
	for i = 1, #lista do
		for j = i + 1, #lista do
			local x, y = lista[i], lista[j]
			if x.IA == y.IA or x.IA == y.IB or x.IB == y.IA or x.IB == y.IB then
				continue
			end
			local p = ReglasGeometria.Interseccion(x.A, x.B, y.A, y.B, TOL.Epsilon)
			if p and ReglasGeometria.Largo(p, c.Raiz.Position) <= f.Rango + 2 then
				table.insert(out, p)
			end
		end
	end
	local ref = apunte or c.Raiz.Position
	table.sort(out, function(p, q)
		return ReglasGeometria.Largo(p, ref) < ReglasGeometria.Largo(q, ref)
	end)
	local max = (extraDe(f).MaxIntersecciones or 2) :: number
	while #out > max do
		table.remove(out)
	end
	return out
end

local function puedeInterseccion(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?): string?
	local _, motivo = puedeBase(c)
	if motivo then
		return motivo
	end
	if #cruces(c, hab, apunte) == 0 then
		return "Necesitás dos conexiones tuyas que se crucen."
	end
	return nil
end

local function interseccion(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?)
	local modo: Modo? = modoDe(c)
	local puntos = cruces(c, hab, apunte)
	if not modo or #puntos == 0 then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local v = varianteDe(f, modo)
	local golpeados: { [Combatiente]: boolean } = {}
	local n = 0
	for _, p in puntos do
		for _, o in enemigosEn(c, p, f.Radio or 6) do
			-- Cada enemigo, UNA vez por activación (sin daño infinito por cruces).
			if n >= (f.MaxObjetivos or 5) then
				break
			end
			if not golpeados[o] then
				golpeados[o] = true
				n += 1
				golpear(c, o, hab, modo, v, 1, true)
			end
		end
	end
end

local function descomposicion(c: Combatiente, hab: Habilidad, o: Combatiente?)
	local modo: Modo? = modoDe(c)
	if not modo or not o then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local v = varianteDe(fichaDe(hab), modo)
	local db = v.Debilitar
	if db then
		debilitar(o, hab.Id, ReglasGeometria.Escuela(modo), db.Porcentaje, db.Duracion)
	end
	CombatManager.AgresionPvP(c, o)
end

-- 015: ¿traslado a un nodo propio, o nodo móvil nuevo?
local function planTraslacion(c: Combatiente, hab: Habilidad, apunte: Vector3?): (string, CFrame?, Vector3?, string?)
	local player = c.Player :: Player
	local plano = planoDe(c) :: Plano
	local modo: Modo = modoDe(c) :: any
	local v = varianteDe(fichaDe(hab), modo)
	local rango = fichaDe(hab).Rango + (v.RangoExtra or 0)
	if apunte and ReglasGeometria.PuntoValido(apunte, B.Colocacion.LimiteMapa) then
		local n = PlanoGeometra.NodoCerca(plano, apunte, 6, nil)
		if n then
			if n.InstanceId ~= instanciaDe(c) then
				return "Traslado", nil, nil, "Ese nodo está en otro lugar."
			end
			if ReglasGeometria.Largo(n.Position, c.Raiz.Position) > rango + 2 then
				return "Traslado", nil, nil, "Ese nodo está demasiado lejos."
			end
			if CombatManager.Inmovil(c) then
				return "Traslado", nil, nil, "No te podés mover."
			end
			local desde = c.Raiz.Position
			local hacia = Vector3.new(n.Position.X - desde.X, 0, n.Position.Z - desde.Z)
			local acerca = (extraDe(fichaDe(hab)).Acercamiento or 4) :: number
			local punto = if hacia.Magnitude > acerca then n.Position - hacia.Unit * acerca else desde
			-- Sin atravesar paredes ni salir del mapa: la misma regla que
			-- cualquier desplazamiento (camino barrido con el cuerpo).
			local cf = Desplazamiento.LugarSeguro(c, desde, punto, n.Position, { Subida = 6, Caida = 12 })
			if not cf then
				return "Traslado", nil, nil, "No hay un camino libre hasta ese nodo."
			end
			return "Traslado", cf, nil, nil
		end
	end
	local lim = limitesDe(player)
	if PlanoGeometra.Contar(plano) >= lim.Nodos then
		return "Movil", nil, nil, `Ya tenés {lim.Nodos} nodos.`
	end
	local rangoN = extrasConstruccion(player)
	local pos, m = lugarNodo(c, apunte, rangoN)
	return "Movil", nil, pos, m
end

local function puedeTraslacion(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?): string?
	local _, motivo = puedeBase(c)
	if motivo then
		return motivo
	end
	local _, _, _, m = planTraslacion(c, hab, apunte)
	return m
end

local function traslacion(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?)
	local player = c.Player :: Player
	local modo: Modo? = modoDe(c)
	local plano = planoDe(c)
	if not modo or not plano then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local tipo, cf, pos = planTraslacion(c, hab, apunte)
	local v = varianteDe(fichaDe(hab), modo)
	if tipo == "Traslado" then
		if not cf or not Desplazamiento.Mover(c, cf) then
			CombatManager.Reembolsar(c, hab)
			return
		end
		local r = v.Reduccion
		if r then
			darReduccion(c, hab.Id, ReglasGeometria.Escuela(modo), r.Porcentaje, r.Duracion)
		end
		return
	end
	if not pos then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local nodo, m = PlanoGeometra.AgregarNodo(plano, {
		Posicion = pos,
		Modo = modo,
		Skill = hab.Id,
		Duracion = B.Movil.Duracion,
		Politica = { Tipo = "Seguir", Velocidad = B.Movil.Velocidad, Separacion = B.Movil.Separacion },
	}, ahora(), limitesDe(player))
	if not nodo then
		avisar(player, m or "No se pudo crear el nodo.")
		CombatManager.Reembolsar(c, hab)
		return
	end
	plano.Seleccion = nodo.NodeId
	sincronizar(player)
end

-- 016: el par de aristas paralelas propio más cercano al punto apuntado.
local function parParalelo(c: Combatiente, hab: Habilidad, apunte: Vector3?): ({ string }?, string?)
	local plano = planoDe(c)
	if not plano then
		return nil, "No tenés conexiones."
	end
	local extra = extraDe(fichaDe(hab))
	local ids: { string } = {}
	for id in plano.Aristas do
		table.insert(ids, id)
	end
	table.sort(ids)
	local mejor: { string }? = nil
	local dist = math.huge
	local motivo: string? = nil
	local ref = apunte or c.Raiz.Position
	for i = 1, #ids do
		for j = i + 1, #ids do
			local x, y = plano.Aristas[ids[i]], plano.Aristas[ids[j]]
			local a1, a2 = plano.Nodos[x.A], plano.Nodos[x.B]
			local b1, b2 = plano.Nodos[y.A], plano.Nodos[y.B]
			if not (a1 and a2 and b1 and b2) then
				continue
			end
			local quad, m = ReglasGeometria.Paralelas(
				a1.Position,
				a2.Position,
				b1.Position,
				b2.Position,
				extra.Angulo or 8,
				extra.SepMin or 4,
				extra.SepMax or 20,
				extra.SolapeMin or 4
			)
			if quad then
				local d = ReglasGeometria.Largo(ReglasGeometria.Centroide(quad), ref)
				if d < dist then
					mejor, dist = { ids[i], ids[j] }, d
				end
			else
				motivo = motivo or m
			end
		end
	end
	if not mejor then
		return nil, motivo or "Necesitás dos conexiones tuyas paralelas."
	end
	if dist > fichaDe(hab).Rango + 4 then
		return nil, "Tus paralelas están demasiado lejos."
	end
	return mejor, nil
end

local function puedeParalelismo(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?): string?
	local _, motivo = puedeBase(c)
	if motivo then
		return motivo
	end
	local _, m = parParalelo(c, hab, apunte)
	return m
end

local function paralelismo(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?)
	local player = c.Player :: Player
	local modo: Modo? = modoDe(c)
	local plano = planoDe(c)
	local par = parParalelo(c, hab, apunte)
	if not modo or not plano or not par then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local extra = extraDe(f)
	local campo = f.Campo :: GeometraBalanceConfig.Campo
	local ida, idb = par[1], par[2]
	crearCampo({
		Id = nuevoId("C"),
		Duenio = c,
		Player = player,
		Skill = hab.Id,
		Modo = modo,
		Variante = varianteDe(f, modo),
		Ficha = f,
		Generacion = plano.Generacion,
		-- El campo se recalcula en cada pulso con las posiciones de AHORA: si
		-- un nodo móvil rompe el paralelismo, ese pulso no actúa.
		Poligono = function(): { Vector3 }?
			local x, y = plano.Aristas[ida], plano.Aristas[idb]
			if not x or not y then
				return nil
			end
			local a1, a2, b1, b2 = plano.Nodos[x.A], plano.Nodos[x.B], plano.Nodos[y.A], plano.Nodos[y.B]
			if not (a1 and a2 and b1 and b2) then
				return nil
			end
			local quad = ReglasGeometria.Paralelas(
				a1.Position,
				a2.Position,
				b1.Position,
				b2.Position,
				extra.Angulo or 8,
				extra.SepMin or 4,
				extra.SepMax or 20,
				extra.SolapeMin or 4
			)
			return quad
		end,
		Hasta = ahora() + campo.Duracion,
		Siguiente = ahora(),
		Pulsos = {},
		Control = {},
		Escudados = {},
		Atraido = {},
		Primero = true,
	})
end

------------------------------------------------------------------------
-- III · Dominios
------------------------------------------------------------------------

local function puedeRuptura(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?): string?
	local _, motivo = puedeBase(c)
	if motivo then
		return motivo
	end
	if not apunte or not ReglasGeometria.PuntoValido(apunte, B.Colocacion.LimiteMapa) then
		return "Apuntá a un lugar."
	end
	if ReglasGeometria.Largo(apunte, c.Raiz.Position) > fichaDe(hab).Rango + 2 then
		return "Está demasiado lejos."
	end
	return nil
end

local function ruptura(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?)
	local modo: Modo? = modoDe(c)
	if not modo or not apunte then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local v = varianteDe(f, modo)
	local n = 0
	for _, o in enemigosEn(c, apunte, f.Radio or 10) do
		if n >= (f.MaxObjetivos or 10) then
			break
		end
		-- La fractura no atraviesa paredes.
		if not pared(apunte + Vector3.new(0, 2, 0), o.Raiz.Position, c) then
			n += 1
			golpear(c, o, hab, modo, v, 1, true)
		end
	end
	CombatManager.EmitirVisual(apunte, "Estado", c.Modelo, "Ruptura del Plano")
end

local function fortaleza(c: Combatiente, hab: Habilidad)
	local modo: Modo? = modoDe(c)
	local plano = planoDe(c)
	if not modo or not plano then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local centro = c.Raiz.Position
	local radio = f.Radio or 14
	-- Si hay una figura válida cerca, la fortaleza se levanta sobre ella.
	local fig = PlanoGeometra.Elegir(plano, { Convexa = false, Cerca = centro }, instanciaDe(c))
	if fig then
		local pts = PlanoGeometra.Posiciones(plano, fig.Nodos)
		if pts then
			local cen = ReglasGeometria.Centroide(pts)
			if ReglasGeometria.Largo(cen, centro) <= radio then
				centro = cen
				radio = math.max(radio, ReglasGeometria.RadioCircunscrito(pts, cen) + 2)
			end
		end
	end
	local v = varianteDe(f, modo)
	for _, a in partyEn(c, centro, radio, f.MaxObjetivos or 5) do
		local r = v.Reduccion
		if r then
			darReduccion(a, hab.Id, ReglasGeometria.Escuela(modo), r.Porcentaje, r.Duracion)
		end
		local e = v.Escudo
		if e then
			CombatManager.DarEscudo(a, e.Base + e.Factor * statDe(c, modo), e.Duracion)
		end
	end
	CombatManager.EmitirVisual(centro, "Estado", c.Modelo, "Fortaleza Euclidiana")
end

local function refraccion(c: Combatiente, hab: Habilidad)
	local modo: Modo? = modoDe(c)
	if not modo then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local v = varianteDe(f, modo)
	-- Una por Geómetra: la nueva reemplaza a la anterior (no se suman).
	for i = #refracciones, 1, -1 do
		if refracciones[i].Fuente == c then
			table.remove(refracciones, i)
		end
	end
	table.insert(refracciones, {
		Fuente = c,
		Radio = f.Radio or 16,
		Restantes = v.Desvios or 6,
		Hasta = ahora() + (f.Duracion or 12),
		Modo = modo,
	})
end

-- ¿Un proyectil de `fuente` hacia `objetivo` lo frena una refracción?
local function desviar(fuente: Combatiente, objetivo: Combatiente, _hab: Habilidad): boolean
	local t = ahora()
	for i = #refracciones, 1, -1 do
		local r = refracciones[i]
		if r.Hasta <= t or r.Restantes <= 0 or not CombatManager.EstaVivo(r.Fuente) then
			table.remove(refracciones, i)
			continue
		end
		if fuente == r.Fuente or not enParty(r.Fuente, objetivo) then
			continue
		end
		if not CombatManager.MismaInstancia(r.Fuente, objetivo) then
			continue
		end
		if (objetivo.Raiz.Position - r.Fuente.Raiz.Position).Magnitude <= r.Radio then
			r.Restantes -= 1
			CombatManager.EmitirVisual(
				objetivo.Raiz.Position,
				"Estado",
				objetivo.Modelo,
				if r.Modo == "MAGICAL" then "Desviado" else "Interceptado"
			)
			return true
		end
	end
	return false
end

local function puedeSimetria(c: Combatiente, _hab: Habilidad, o: Combatiente?): string?
	local _, motivo = puedeBase(c)
	if motivo then
		return motivo
	end
	if not o or o == c or not o.Player or not enParty(c, o) then
		return "Elegí a un aliado de tu Party."
	end
	if not CombatManager.EstaVivo(o) or not CombatManager.MismaInstancia(c, o) then
		return "Ese aliado no está disponible."
	end
	return nil
end

local function simetria(c: Combatiente, hab: Habilidad, o: Combatiente?)
	local modo: Modo? = modoDe(c)
	if not modo or not o or puedeSimetria(c, hab, o) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local v = varianteDe(f, modo)
	local rs = v.Reserva
	if not rs then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local total = rs.Base + rs.Factor * statDe(c, modo)
	local reserva: Reserva = {
		A = c,
		B = o,
		Restante = total,
		Max = total,
		Ambas = rs.Ambas,
		Hasta = ahora() + (f.Duracion or 15),
	}
	-- Cada uno, en UNA reserva: la nueva reemplaza a la que tuviera.
	simetrias[c] = reserva
	simetrias[o] = reserva
	CombatManager.PublicarEfectos(c)
	CombatManager.PublicarEfectos(o)
end

local function aceleracion(c: Combatiente, hab: Habilidad)
	local modo: Modo? = modoDe(c)
	if not modo then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local v = varianteDe(f, modo)
	local dur = f.Duracion or 10
	-- Solo acelera acciones que el motor admite (ataques o casteos). Las
	-- recargas exactas de 120/600/1200 s no se tocan: el motor nunca acorta
	-- una RecargaExacta.
	if v.AtaquesFactor then
		CombatManager.AcelerarAtaques(c, v.AtaquesFactor, dur)
	end
	if v.Casteo then
		CombatManager.AcelerarCasteo(c, hab.Id, v.Casteo, dur)
	end
end

------------------------------------------------------------------------
-- IV · Legendarias
------------------------------------------------------------------------

local function transformar(c: Combatiente, hab: Habilidad)
	local player = c.Player :: Player
	local modo: Modo? = modoDe(c)
	if not modo then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local v = varianteDe(f, modo)
	local extra = extraDe(f)
	local lista = transformaciones[player] or {}
	transformaciones[player] = lista
	local escuela = ReglasGeometria.Escuela(modo)
	lista[hab.Id] = {
		Hasta = ahora() + (f.Duracion or 20),
		FactorLimites = extra.FactorLimites or 1,
		RangoExtra = extra.RangoExtra or 0,
		Potencia = { [escuela] = v.Potencia or 0 },
		DuracionNodos = extra.DuracionNodos or 1,
	}
	local r = v.Reduccion
	if r then
		if hab.Id == "GEOMETER_030" then
			-- El Legado protege también a la Party cercana (las dos escuelas).
			for _, a in partyEn(c, c.Raiz.Position, f.Radio or 20, (extra.MaxAliados or 5) :: number) do
				darReduccion(a, hab.Id .. "F", "Fisico", r.Porcentaje, r.Duracion)
				darReduccion(a, hab.Id .. "M", "Magico", r.Porcentaje, r.Duracion)
			end
		else
			darReduccion(c, hab.Id, escuela, r.Porcentaje, r.Duracion)
		end
	end
	CombatManager.Anunciar(c, `{c.Nombre}: {hab.Nombre}`)
	sincronizar(player)
end

local function teorema(c: Combatiente, hab: Habilidad)
	local modo: Modo? = modoDe(c)
	local plano = planoDe(c)
	if not modo or not plano then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local extra = extraDe(f)
	local v = varianteDe(f, modo)
	local golpes: { [Combatiente]: number } = {}
	local distintos = 0
	local maxGolpes = (extra.MaxGolpesPorObjetivo or 3) :: number
	local maxObj = f.MaxObjetivos or 12
	local function pegar(o: Combatiente)
		local g = golpes[o] or 0
		if g >= maxGolpes then
			return
		end
		if g == 0 then
			if distintos >= maxObj then
				return
			end
			distintos += 1
		end
		golpes[o] = g + 1
		-- El control solo en el primer golpe: superponer figuras no encadena.
		golpear(c, o, hab, modo, v, 1, g == 0)
	end
	local usado = false
	-- Figuras (como mucho MaxFiguras, las más cercanas).
	local figs: { { Pts: { Vector3 }, D: number } } = {}
	for _, fig in plano.Figuras do
		if fig.Estado == "Valida" or fig.Estado == "EnUso" then
			local pts = PlanoGeometra.Posiciones(plano, fig.Nodos)
			if pts then
				local d = ReglasGeometria.Largo(ReglasGeometria.Centroide(pts), c.Raiz.Position)
				if d <= f.Rango + 4 then
					table.insert(figs, { Pts = pts, D = d })
				end
			end
		end
	end
	table.sort(figs, function(a, b)
		return a.D < b.D
	end)
	for i = 1, math.min(#figs, (extra.MaxFiguras or 3) :: number) do
		usado = true
		local pts = figs[i].Pts
		local cen = ReglasGeometria.Centroide(pts)
		for _, o in enemigosEn(c, cen, ReglasGeometria.RadioCircunscrito(pts, cen) + 1) do
			if dentro(pts, o) then
				pegar(o)
			end
		end
	end
	-- Aristas (como mucho MaxAristas).
	local n = 0
	for _, ar in plano.Aristas do
		if n >= ((extra.MaxAristas or 8) :: number) then
			break
		end
		local a, b = plano.Nodos[ar.A], plano.Nodos[ar.B]
		if a and b and ReglasGeometria.Largo((a.Position + b.Position) / 2, c.Raiz.Position) <= f.Rango + 4 then
			n += 1
			usado = true
			local medio = (a.Position + b.Position) / 2
			for _, o in enemigosEn(c, medio, ReglasGeometria.Largo(a.Position, b.Position) / 2 + 4) do
				local d = ReglasGeometria.DistanciaSegmento(o.Raiz.Position, a.Position, b.Position)
				if d <= ((extra.AnchoLinea or 2.5) :: number) then
					pegar(o)
				end
			end
		end
	end
	-- Sin construcción: estalla alrededor del Geómetra.
	if not usado then
		for _, o in enemigosEn(c, c.Raiz.Position, f.Radio or 10) do
			pegar(o)
		end
	end
	CombatManager.Anunciar(c, `{c.Nombre}: {hab.Nombre}`)
end

local function dominioAbsoluto(c: Combatiente, hab: Habilidad)
	local player = c.Player :: Player
	local modo: Modo? = modoDe(c)
	local plano = planoDe(c)
	if not modo or not plano then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local campo = f.Campo :: GeometraBalanceConfig.Campo
	crearCampo({
		Id = nuevoId("C"),
		Duenio = c,
		Player = player,
		Skill = hab.Id,
		Modo = modo,
		Variante = varianteDe(f, modo),
		Ficha = f,
		Generacion = plano.Generacion,
		Centro = c.Raiz.Position,
		Radio = f.Radio or 18,
		Hasta = ahora() + campo.Duracion,
		Siguiente = ahora(),
		Pulsos = {},
		Control = {},
		Escudados = {},
		Atraido = {},
		Primero = true,
	})
	CombatManager.Anunciar(c, `{c.Nombre}: {hab.Nombre}`)
end

------------------------------------------------------------------------
-- 027 · Círculo de Ascensión Geométrica (resurrección por el coordinador)
------------------------------------------------------------------------

local function permitidoRevivir(c: Combatiente): (Player) -> boolean
	return function(otro: Player): boolean
		local p = c.Player
		return p ~= nil and table.find(GrupoManager.MiembrosDe(p), otro) ~= nil and not BandoManager.SonRivales(p, otro)
	end
end

local function liberarRevive(player: Player)
	local r = reservasRevive[player]
	reservasRevive[player] = nil
	if r then
		for _, x in r.Lista do
			Resurrecciones.Liberar(x.Caida, x.Token)
		end
		local plano = planos[player]
		if plano then
			PlanoGeometra.Liberar(plano, r.ShapeId, "Ascension")
		end
	end
end

-- Las caídas DENTRO de la figura (o a menos de `Margen` de ella).
local function caidasEnFigura(c: Combatiente, pts: { Vector3 }, extra: { [string]: any }): ({ any }, string?)
	local centro = ReglasGeometria.Centroide(pts)
	local radio = ReglasGeometria.RadioCircunscrito(pts, centro) + (extra.Margen or 4)
	local lista, motivo = Resurrecciones.Candidatas(c, centro, radio, extra.Ventana or 120, permitidoRevivir(c))
	local out: { any } = {}
	for _, caida in lista do
		local pos = caida.Posicion :: Vector3
		local cerca = ReglasGeometria.Contiene(pts, pos, B.Colocacion.AlturaContencion)
		if not cerca then
			-- A menos de Margen del borde también cuenta (un cuerpo sobre la línea).
			local n = #pts
			for i = 1, n do
				local d = ReglasGeometria.DistanciaSegmento(pos, pts[i], pts[i % n + 1])
				if d <= (extra.Margen or 4) then
					cerca = true
					break
				end
			end
		end
		if cerca then
			table.insert(out, caida)
		end
	end
	if #out == 0 then
		return out, motivo or "No hay ningún aliado de tu Party caído dentro de tu hexágono."
	end
	return out, nil
end

local function puedeAscension(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?): string?
	local _, motivo = puedeBase(c)
	if motivo then
		return motivo
	end
	local player = c.Player :: Player
	-- Un intento anterior cortado suelta sus reservas y su figura primero.
	liberarRevive(player)
	local plano = planoDe(c) :: Plano
	local fig, m = figuraPara(c, hab, apunte)
	if not fig then
		return m
	end
	local pts = PlanoGeometra.Posiciones(plano, fig.Nodos) :: { Vector3 }
	local extra = extraDe(fichaDe(hab))
	local lista, porque = caidasEnFigura(c, pts, extra)
	if #lista == 0 then
		return porque
	end
	local gen = plano.Generacion
	-- La figura queda ocupada durante el casteo: ninguna otra técnica la toma.
	if not PlanoGeometra.Ocupar(plano, fig.ShapeId, gen, "Ascension") then
		return "Esa figura ya está en uso."
	end
	local reservadas = {}
	for _, caida in lista do
		if #reservadas >= ((extra.Max or 3) :: number) then
			break
		end
		local token = Resurrecciones.Reservar(caida, c, hab.TiempoCasteo + ((extra.Reserva or 4) :: number))
		if token then
			table.insert(reservadas, { Caida = caida, Token = token })
		end
	end
	if #reservadas == 0 then
		PlanoGeometra.Liberar(plano, fig.ShapeId, "Ascension")
		return "Otro ya lo está resucitando."
	end
	reservasRevive[player] = {
		ShapeId = fig.ShapeId,
		Generacion = gen,
		Hasta = ahora() + hab.TiempoCasteo + ((extra.Reserva or 4) :: number),
		Lista = reservadas,
	}
	return nil
end

local function ascension(c: Combatiente, hab: Habilidad)
	local player = c.Player :: Player
	local r = reservasRevive[player]
	reservasRevive[player] = nil
	local plano = planos[player]
	if not r or not plano then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local function soltarTodo()
		for _, x in r.Lista do
			Resurrecciones.Liberar(x.Caida, x.Token)
		end
	end
	-- Revalidación de la figura al terminar el casteo: si se rompió, se
	-- deformó o cambió la generación, se cancela limpio (reservas sueltas,
	-- costo devuelto, figura intacta si sigue existiendo).
	local fig = plano.Figuras[r.ShapeId]
	if
		not fig
		or fig.Estado ~= "EnUso"
		or fig.OcupadaPor ~= "Ascension"
		or not PlanoGeometra.Vigente(plano, r.ShapeId, r.Generacion)
	then
		soltarTodo()
		if fig then
			PlanoGeometra.Liberar(plano, r.ShapeId, "Ascension")
		end
		CombatManager.Reembolsar(c, hab)
		avisar(player, "Tu hexágono se rompió: se canceló la resurrección.")
		return
	end
	local pts = PlanoGeometra.Posiciones(plano, fig.Nodos) :: { Vector3 }
	local extra = extraDe(fichaDe(hab))
	local permitido = permitidoRevivir(c)
	local instancia = CombatManager.InstanciaDe(c)
	local revividos, pendientes, exitos, devuelto = 0, 0, 0, false
	local function devolverTodo(mensaje: string)
		if devuelto then
			return
		end
		devuelto = true
		CombatManager.Reembolsar(c, hab)
		avisar(player, mensaje)
	end
	local lanzando = true
	local function alTerminar(volvio: boolean)
		pendientes -= 1
		if volvio then
			exitos += 1
		end
		if not lanzando and pendientes == 0 and exitos == 0 then
			devolverTodo("No volvió nadie: se te devolvió el costo.")
		end
	end
	for _, x in r.Lista do
		local caida = x.Caida
		local otro = caida.Jugador :: Player
		local pos = caida.Posicion :: Vector3
		local sigue = ReglasGeometria.Contiene(pts, pos, B.Colocacion.AlturaContencion)
		if not sigue then
			local n = #pts
			for i = 1, n do
				if ReglasGeometria.DistanciaSegmento(pos, pts[i], pts[i % n + 1]) <= (extra.Margen or 4) :: number then
					sigue = true
					break
				end
			end
		end
		pendientes += 1
		if
			sigue
			and permitido(otro)
			and caida.Instancia == instancia
			and Resurrecciones.Revivir(caida, x.Token, {
				Vida = (extra.Vida or 0.4) :: number,
				Recurso = (extra.Recurso or 0.3) :: number,
				Aviso = `{c.Nombre} te resucitó con el Círculo de Ascensión.`,
				AlTerminar = alTerminar,
			})
		then
			revividos += 1
		else
			pendientes -= 1
			Resurrecciones.Liberar(caida, x.Token)
		end
	end
	lanzando = false
	if revividos == 0 then
		PlanoGeometra.Liberar(plano, r.ShapeId, "Ascension")
		devolverTodo("No se pudo resucitar a nadie.")
		sincronizar(player)
		return
	end
	-- Al menos una resurrección arrancó: la figura se consume (una vez).
	PlanoGeometra.Liberar(plano, r.ShapeId, "Ascension")
	PlanoGeometra.Consumir(plano, r.ShapeId, r.Generacion)
	if pendientes == 0 and exitos == 0 then
		devolverTodo("No volvió nadie: se te devolvió el costo.")
	end
	sincronizar(player)
end

------------------------------------------------------------------------
-- Construcción rápida (AccionClase "GeoRapida")
------------------------------------------------------------------------

local function construirRapida(player: Player, dato: unknown)
	local c = CombatManager.DeJugador(player)
	if not c or not CombatManager.EstaVivo(c) or not esGeometra(c) then
		return
	end
	if typeof(dato) ~= "table" then
		return
	end
	local d = dato :: { [string]: unknown }
	local forma = d.Forma
	local centro = d.Centro
	local giro = d.Giro
	local solicitud = d.Solicitud
	if typeof(forma) ~= "string" or not ReglasGeometria.Formas[forma :: string] then
		return
	end
	if not ReglasGeometria.PuntoValido(centro, B.Colocacion.LimiteMapa) then
		return
	end
	if typeof(giro) ~= "number" or giro ~= giro or math.abs(giro :: number) > 1e4 then
		return
	end
	if typeof(solicitud) ~= "string" or #(solicitud :: string) < 1 or #(solicitud :: string) > 40 then
		return
	end
	local id = solicitud :: string
	local t = ahora()
	local vistas: { [string]: number } = solicitudes[player] or {}
	solicitudes[player] = vistas
	for k, cuando in vistas do
		if t - cuando > B.Rapida.VentanaSolicitud then
			vistas[k] = nil
		end
	end
	if vistas[id] then
		return -- la misma solicitud no se confirma dos veces
	end
	vistas[id] = t
	local modo: Modo? = modoDe(c)
	if not modo then
		avisar(player, "Tu arma no sirve para las runas: espada, daga o báculo (o ninguna).")
		return
	end
	local plano = planoDe(c) :: Plano
	local rango = extrasConstruccion(player)
	local c0 = centro :: Vector3
	if ReglasGeometria.Largo(c0, c.Raiz.Position) > rango + 2 then
		avisar(player, "Está demasiado lejos.")
		return
	end
	local n = ReglasGeometria.Formas[forma :: string]
	local radio = math.clamp((B.Rapida.Radio :: any)[forma] or 7, B.Rapida.RadioMin, B.Rapida.RadioMax)
	-- Cada vértice, con las MISMAS reglas que un anclaje manual.
	local puntos: { Vector3 } = {}
	for i, v in ReglasGeometria.PoligonoRegular(c0, radio, n, (giro :: number) % 360) do
		local pos, m = lugarNodo(c, v, rango + radio)
		if not pos then
			avisar(player, `Vértice {i}: {m or "no se puede anclar"}`)
			return
		end
		table.insert(puntos, pos)
	end
	local lim = limitesDe(player)
	local _, largo = extrasConstruccion(player)
	local motivo = PlanoGeometra.PuedeConstruirRapida(plano, puntos, lim, TOL, largo, true)
	if motivo then
		avisar(player, motivo)
		return
	end
	-- Costo: EXACTAMENTE el de la construcción manual equivalente.
	local ok, porque = CombatManager.CobrarCompuesto(c, {
		{ Id = GeometraConfig.Anclaje, Veces = n },
		{ Id = GeometraConfig.Conexion, Veces = n },
	})
	if not ok then
		avisar(player, porque or "No se puede construir ahora.")
		return
	end
	local _, _, durNodos = transformDe(player)
	local fig, err = PlanoGeometra.ConstruirRapida(
		plano,
		puntos,
		modo,
		B.Colocacion.DuracionNodo * durNodos,
		ahora(),
		lim,
		TOL,
		largo,
		true
	)
	if not fig then
		-- No debería pasar (se validó todo y no se cedió el hilo); si pasa,
		-- se devuelve cada cobro.
		local h1 = GeometraConfig.Habilidades[GeometraConfig.Indice(GeometraConfig.Anclaje) :: number]
		local h4 = GeometraConfig.Habilidades[GeometraConfig.Indice(GeometraConfig.Conexion) :: number]
		for _ = 1, n do
			CombatManager.Reembolsar(c, h1)
			CombatManager.Reembolsar(c, h4)
		end
		avisar(player, err or "No se pudo construir.")
		return
	end
	plano.Seleccion = fig.Nodos[1]
	avisar(player, "Figura construida.", "Info")
	sincronizar(player)
end

local function seleccionar(player: Player, dato: unknown)
	local c = CombatManager.DeJugador(player)
	local plano = planos[player]
	if not c or not plano or typeof(dato) ~= "string" or #(dato :: string) > 40 then
		return
	end
	local n = plano.Nodos[dato :: string]
	if n and n.OwnerUserId == player.UserId and ReglasGeometria.NodoVivo(n.State) then
		plano.Seleccion = n.NodeId
		sincronizar(player)
	end
end

------------------------------------------------------------------------
-- Modificadores del motor
------------------------------------------------------------------------

local function factorRecibido(o: Combatiente, escuela: string): number
	local lista = reducciones[o]
	if not lista then
		return 1
	end
	local t = ahora()
	local suma = 0
	for k, r in lista do
		if r.Hasta <= t then
			lista[k] = nil
		elseif r.Escuela == escuela then
			suma += r.Porcentaje
		end
	end
	return 1 - math.min(suma, B.Topes.Reduccion) / 100
end

local function defensaExtra(o: Combatiente, escuela: string): number
	local lista = debilitados[o]
	if not lista then
		return 0
	end
	local t = ahora()
	local peor = 0
	for k, r in lista do
		if r.Hasta <= t then
			lista[k] = nil
		elseif r.Escuela == escuela then
			peor = math.max(peor, r.Porcentaje)
		end
	end
	return -math.min(peor, B.Topes.Debilitar)
end

local function absorber(o: Combatiente, escuela: string, cantidad: number): number
	local r = simetrias[o]
	if not r or cantidad <= 0 then
		return 0
	end
	local t = ahora()
	if r.Hasta <= t or r.Restante <= 0 or not CombatManager.EstaVivo(r.A) or not CombatManager.EstaVivo(r.B) then
		simetrias[o] = nil
		return 0
	end
	if not r.Ambas and escuela ~= "Fisico" then
		return 0
	end
	local otro = if o == r.A then r.B else r.A
	local maxD = (extraDe(B.Fichas.GEOMETER_023).DistanciaMax or 40) :: number
	if (otro.Raiz.Position - o.Raiz.Position).Magnitude > maxD then
		return 0
	end
	local usado = math.min(r.Restante, cantidad)
	r.Restante -= usado
	return usado
end

local function infligido(fuente: Combatiente, _o: Combatiente, escuela: string): number
	local p = fuente.Player
	local lista = p and transformaciones[p]
	if not lista then
		return 1
	end
	local t = ahora()
	local suma = 0
	for _, tr in lista do
		if tr.Hasta > t then
			suma += tr.Potencia[escuela] or 0
		end
	end
	return 1 + math.min(suma, B.Topes.Potencia)
end

local function efectosDe(c: Combatiente): { { Nombre: string, Hasta: number, Bueno: boolean } }
	local out = {}
	local t = ahora()
	local reds: { [string]: Red } = reducciones[c] or {}
	for _, r in reds do
		if r.Hasta > t then
			table.insert(out, { Nombre = `Geometría −{r.Porcentaje}% {r.Escuela}`, Hasta = r.Hasta, Bueno = true })
		end
	end
	local debs: { [string]: Red } = debilitados[c] or {}
	for _, r in debs do
		if r.Hasta > t then
			table.insert(out, { Nombre = `Descomposición {r.Escuela}`, Hasta = r.Hasta, Bueno = false })
		end
	end
	local s = simetrias[c]
	if s and s.Hasta > t and s.Restante > 0 then
		table.insert(out, { Nombre = `Simetría {math.floor(s.Restante)}`, Hasta = s.Hasta, Bueno = true })
	end
	return out
end

------------------------------------------------------------------------
-- Limpieza y bucle (solo lo que cambia: nodos móviles, vencimientos)
------------------------------------------------------------------------

local function olvidarCombatiente(c: Combatiente)
	reducciones[c] = nil
	debilitados[c] = nil
	-- Solo se borra la reserva de ESTE combatiente: si su compañero ya está
	-- en otra (un segundo Geómetra le lanzó Simetría después), esa sigue.
	local s = simetrias[c]
	if s then
		for _, x in { s.A, s.B } do
			if simetrias[x] == s then
				simetrias[x] = nil
			end
		end
	end
	for i = #refracciones, 1, -1 do
		if refracciones[i].Fuente == c then
			table.remove(refracciones, i)
		end
	end
end

-- Todo lo temporal de un Geómetra se va; sube la generación.
function GeometraManager.Limpiar(player: Player)
	liberarRevive(player)
	local plano = planos[player]
	if plano then
		local c = CombatManager.DeJugador(player)
		PlanoGeometra.Limpiar(plano, if c then instanciaDe(c) else nil)
	end
	for i = #campos, 1, -1 do
		if campos[i].Player == player then
			terminarCampo(i)
		end
	end
	for i = #muros, 1, -1 do
		if muros[i].Player == player then
			muros[i].Pieza:Destroy()
			table.remove(muros, i)
		end
	end
	transformaciones[player] = nil
	lecturas[player] = nil
	limpiarPiezas(player)
	if player.Parent then
		player:SetAttribute("GeoConteo", nil)
		player:SetAttribute("GeoFiguras", nil)
		player:SetAttribute("GeoSeleccion", nil)
		player:SetAttribute("GeoCierres", nil)
	end
end

local ultimoVencimiento = 0

local function tick(dt: number)
	local t = ahora()
	-- Nodos móviles (incremental: solo los planos que tienen alguno).
	for player, plano in planos do
		local c = CombatManager.DeJugador(player)
		if not c or not CombatManager.EstaVivo(c) then
			continue
		end
		if instanciaDe(c) ~= plano.InstanceId then
			-- Cambió de instancia: nada de lo construido viaja.
			GeometraManager.Limpiar(player)
			continue
		end
		local movio = false
		for _, n in PlanoGeometra.NodosVivos(plano) do
			local pol = n.MovementPolicy
			if pol.Tipo == "Seguir" then
				local frente = c.Raiz.CFrame.LookVector
				local plano2 = Vector3.new(frente.X, 0, frente.Z)
				local atras = if plano2.Magnitude > 1e-3 then plano2.Unit else Vector3.new(0, 0, 1)
				local destino = c.Raiz.Position - atras * pol.Separacion
				local nueva = ReglasGeometria.PasoMovil(n.Position, destino, pol.Velocidad, dt)
				if (nueva - n.Position).Magnitude < 0.05 then
					continue
				end
				-- No atraviesa paredes: si hay algo, se queda donde está.
				if pared(n.Position, nueva, c) then
					continue
				end
				paramsRayo.FilterDescendantsInstances = excluidos(c)
				local suelo = Workspace:Raycast(nueva + Vector3.new(0, 3, 0), Vector3.new(0, -10, 0), paramsRayo)
				if not suelo then
					continue
				end
				local pos = suelo.Position + Vector3.new(0, B.Colocacion.NodoSobreSuelo, 0)
				local _, largo = extrasConstruccion(player)
				PlanoGeometra.MoverNodo(plano, n.NodeId, pos, TOL, largo)
				movio = true
			end
		end
		if movio then
			sincronizar(player)
		end
	end
	-- Vencimientos (una vez por segundo).
	if t - ultimoVencimiento >= 1 then
		ultimoVencimiento = t
		for player, plano in planos do
			local antes = PlanoGeometra.Contar(plano)
			local idos = PlanoGeometra.Expirar(plano, t)
			if #idos > 0 or antes > 0 then
				sincronizar(player)
			end
			local r = reservasRevive[player]
			if r and r.Hasta <= t then
				liberarRevive(player)
			end
			local tr = transformaciones[player]
			if tr then
				for k, x in tr do
					if x.Hasta <= t then
						tr[k] = nil
					end
				end
			end
		end
		for i = #muros, 1, -1 do
			local m = muros[i]
			local plano = planos[m.Player]
			local vigente = m.Hasta > t
				and m.Pieza.Parent ~= nil
				and plano ~= nil
				and plano.Generacion == m.Generacion
				and plano.Aristas[m.Arista] ~= nil
			if not vigente then
				m.Pieza:Destroy()
				table.remove(muros, i)
			end
		end
	end
	tickCampos(t)
end

------------------------------------------------------------------------
-- Init
------------------------------------------------------------------------

function GeometraManager.Init()
	assert(not iniciado, "GeometraManager.Init() se llamó dos veces")
	iniciado = true

	local function R(nombre: string, e: CombatManager.Especial)
		CombatManager.RegistrarEspecial(nombre, e)
	end
	local function propia(fn: (Combatiente, Habilidad) -> ())
		return {
			Puede = function(c: Combatiente)
				return puedePropia(c)
			end,
			Hacer = function(c: Combatiente, hab: Habilidad)
				fn(c, hab)
			end,
		}
	end
	R("GE_Anclaje", { Puede = puedeAnclaje, Hacer = anclaje })
	R("GE_Vector", { Puede = puedeVector, Hacer = vector })
	R("GE_Desplazar", { Puede = puedeDesplazar, Hacer = desplazar })
	R("GE_Conectar", { Puede = puedeConectar, Hacer = conectar })
	R("GE_Golpe", { Puede = puedeObjetivo, Hacer = golpe })
	R("GE_Estabilidad", propia(estabilidad))
	R("GE_Impulso", { Puede = puedeImpulso, Hacer = impulso })
	R("GE_Lectura", propia(lectura))
	R("GE_Convergencia", {
		Puede = puedeGolpeFigura,
		Hacer = function(c, hab, _o, apunte)
			golpeFigura(c, hab, apunte)
		end,
	})
	R("GE_Muralla", { Puede = puedeMuralla, Hacer = muralla })
	R("GE_Proteccion", {
		Puede = puedeCampoFigura,
		Hacer = function(c, hab, _o, apunte)
			campoFigura(c, hab, apunte)
		end,
	})
	R("GE_Prisma", { Puede = puedeObjetivo, Hacer = prisma })
	R("GE_Interseccion", { Puede = puedeInterseccion, Hacer = interseccion })
	R("GE_Descomposicion", { Puede = puedeObjetivo, Hacer = descomposicion })
	R("GE_Traslacion", { Puede = puedeTraslacion, Hacer = traslacion })
	R("GE_Paralelismo", { Puede = puedeParalelismo, Hacer = paralelismo })
	R("GE_Dominio", {
		Puede = puedeCampoFigura,
		Hacer = function(c, hab, _o, apunte)
			campoFigura(c, hab, apunte)
		end,
	})
	R("GE_Ruptura", { Puede = puedeRuptura, Hacer = ruptura })
	R("GE_Estasis", {
		Puede = puedeCampoFigura,
		Hacer = function(c, hab, _o, apunte)
			campoFigura(c, hab, apunte)
		end,
	})
	R("GE_Fortaleza", propia(fortaleza))
	R("GE_Refraccion", propia(refraccion))
	R("GE_Gravedad", {
		Puede = puedeCampoFigura,
		Hacer = function(c, hab, _o, apunte)
			campoFigura(c, hab, apunte)
		end,
	})
	R("GE_Simetria", { Puede = puedeSimetria, Hacer = simetria })
	R("GE_Aceleracion", propia(aceleracion))
	R("GE_Transformar", propia(transformar))
	R("GE_Colapso", {
		Puede = puedeGolpeFigura,
		Hacer = function(c, hab, _o, apunte)
			golpeFigura(c, hab, apunte)
		end,
	})
	R("GE_Ascension", {
		Puede = puedeAscension,
		Hacer = function(c, hab)
			ascension(c, hab)
		end,
	})
	R("GE_DominioAbsoluto", propia(dominioAbsoluto))
	R("GE_Teorema", propia(teorema))
	R("GE_Legado", propia(transformar))

	CombatManager.RegistrarModificadores({
		Recibido = factorRecibido,
		Defensa = defensaExtra,
		Absorber = absorber,
		Infligido = infligido,
		Efectos = efectosDe,
	})
	ProyectilesManager.RegistrarDesvio(desviar)

	-- La clase va escrita (no CLASE): la regla estática 14 cruza estas
	-- acciones con las del mando (ControlesGamepad.AccionesClase.Geometra).
	AccionesClase.Registrar("Geometra", "GeoRapida", construirRapida, 0.5)
	AccionesClase.Registrar("Geometra", "GeoSeleccionar", seleccionar, 0.1)
	AccionesClase.Registrar("Geometra", "GeoCancelar", function(player: Player)
		local plano = planos[player]
		if plano then
			plano.Seleccion = nil
			sincronizar(player)
		end
	end, 0.2)

	CombatManager.Murio:Connect(function(c: Combatiente)
		olvidarCombatiente(c)
		local p = c.Player
		if p and planos[p] then
			GeometraManager.Limpiar(p)
		end
	end)
	CombatManager.RegistrarCambioClase(function(player: Player)
		GeometraManager.Limpiar(player)
		local c = CombatManager.DeJugador(player)
		if c then
			olvidarCombatiente(c)
		end
	end)
	CombatManager.JugadorListo:Connect(function(player: Player)
		publicarModo(player)
	end)
	DataManager.DatosCambiados:Connect(function(player: Player, seccion: string)
		if seccion == "Equipamiento" or seccion == "Clase" then
			publicarModo(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local c = CombatManager.DeJugador(player)
		if c then
			olvidarCombatiente(c)
		end
		GeometraManager.Limpiar(player)
		planos[player] = nil
		solicitudes[player] = nil
	end)

	task.spawn(function()
		local paso = 1 / B.Movil.Frecuencia
		while true do
			local dt = task.wait(paso)
			local ok, err = pcall(function(): nil
				tick(dt)
				return nil
			end)
			if not ok then
				warn(`[Geometra] {err}`)
			end
		end
	end)
end

-- Un paso del reloj del Geómetra (nodos móviles, vencimientos, campos). Lo
-- corre su propio bucle; las pruebas lo llaman para avanzar el tiempo.
function GeometraManager.Tick(dt: number)
	tick(dt)
end

-- Para las pruebas y la QA: el plano de un jugador (solo lectura).
function GeometraManager.PlanoDe(player: Player): Plano?
	return planos[player]
end

function GeometraManager.Modo(player: Player): string?
	local c = CombatManager.DeJugador(player)
	return if c then modoDe(c) else nil
end

return GeometraManager
