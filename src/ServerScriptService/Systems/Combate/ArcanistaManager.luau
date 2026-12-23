--!strict
-- ArcanistaManager: las 30 habilidades del Arcanista y su Energía Arcana
-- (orden maestra del 22/12; docs/arcanista.md).
--
-- Todo lo decide el servidor: el cliente solo pide «usar la habilidad N
-- sobre el objetivo seleccionado». Cantidad, costo, profesión del receptor,
-- línea de visión, energía y estados salen de acá y del motor compartido
-- (CombatManager): recargas, cobros, curas, controles, proyectiles
-- (ProyectilesManager), purificación y modificadores. Nada paralelo.
--
-- Maná en centésimas (ReglasArcanista): la transferencia lee los dos saldos,
-- calcula y escribe los dos sin ceder el hilo; dos pedidos simultáneos son
-- dos ejecuciones en serie y la recarga de la primera frena a la segunda.
--
-- Energía Arcana: por jugador y por combatiente+generación de clase. Morir,
-- salir o cambiar de clase la deja en 0 (y corta la Sobrecarga). Se muestrea
-- cada 0,25 s con la posición que ve el servidor.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ArcanistaConfig = require(ReplicatedStorage.Configs.ArcanistaConfig)
local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local ItemCatalog = require(ReplicatedStorage.Configs.ItemCatalog)
local MagoElementalConfig = require(ReplicatedStorage.Configs.MagoElementalConfig)
local ReglasArcanista = require(ReplicatedStorage.Modules.ReglasArcanista)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local CombatManager = require(script.Parent.CombatManager)
local ProyectilesManager = require(script.Parent.ProyectilesManager)
local DataManager = require(script.Parent.Parent.DataManager)

type Combatiente = CombatManager.Combatiente
type Habilidad = ClassConfig.Habilidad
type Energia = ReglasArcanista.Energia

local CLASE = ArcanistaConfig.ClaseId
local B = ArcanistaConfig.Balance
local P = ArcanistaConfig.Parametros
local LENTITUD = "ArcanistaLentitud" -- un solo factor: nunca se suman
local VELOCIDAD = "ArcanistaVelocidad"
local AURA = "AuraSobrecargaArcana"

local Manager = {}
local iniciado = false

local function ahora(): number
	return CombatManager.Ahora()
end

------------------------------------------------------------------------
-- Clase, equipo y afinidad
------------------------------------------------------------------------

local function esArcanista(p: Player?): boolean
	local datos = p and DataManager.GetData(p)
	return datos ~= nil and datos.Clase == CLASE
end
Manager.EsArcanista = esArcanista

-- Bonos porcentuales del equipo para el Arcanista: campo opcional
-- `Arcanista = { Cantidad, Descuento, Sobrecarga }` en la ficha del ítem
-- (ItemCatalog). Hoy ningún ítem lo trae: es el punto de enganche para
-- cuando existan. Se SUMAN; sin tope de diseño.
type Bonos = { Cantidad: { number }, Descuento: number, Sobrecarga: { number } }
local function bonosEquipo(p: Player): Bonos
	local b: Bonos = { Cantidad = {}, Descuento = 0, Sobrecarga = {} }
	local datos = DataManager.GetData(p)
	if not datos then
		return b
	end
	for _, item in datos.Equipamiento :: { [string]: any } do
		local def = (ItemCatalog :: any)[item.ItemId]
		local a = def and def.Arcanista
		if typeof(a) == "table" then
			if typeof(a.Cantidad) == "number" then
				table.insert(b.Cantidad, a.Cantidad)
			end
			if typeof(a.Descuento) == "number" and ReglasArcanista.Finito(a.Descuento) then
				b.Descuento += a.Descuento
			end
			if typeof(a.Sobrecarga) == "number" then
				table.insert(b.Sobrecarga, a.Sobrecarga)
			end
		end
	end
	return b
end

-- Afinidad elemental del personaje: el elemento consagrado de su perfil (el
-- de los Templos). Sin consagración: daño mágico sin elemento (fallback
-- explícito, documentado).
local function afinidad(p: Player?): any
	local datos = p and DataManager.GetData(p)
	if not datos then
		return nil
	end
	local estado = DataManager.EstadoElemental(datos)
	local id = estado.Elemento
	local info = if id then (MagoElementalConfig.Elementos :: any)[id] else nil
	return if info then info.ElementoDanio else nil
end

------------------------------------------------------------------------
-- Energía Arcana
------------------------------------------------------------------------

type Registro = {
	E: Energia,
	C: Combatiente,
	Gen: number,
	Pos: Vector3,
	T: number,
	Publicado: number,
	EstadoPublicado: string,
}
local registros: { [Player]: Registro } = {}

local function quitarAura(c: Combatiente?)
	local raiz = c and c.Raiz
	local aura = raiz and raiz:FindFirstChild(AURA)
	if aura then
		aura:Destroy()
	end
end

local function ponerAura(c: Combatiente)
	quitarAura(c)
	-- Visible para todos (lo crea el servidor). Morado y azul arcano.
	local adjunto = Instance.new("Attachment")
	adjunto.Name = AURA
	local p = Instance.new("ParticleEmitter")
	p.Color = ColorSequence.new(Color3.fromRGB(150, 80, 255), Color3.fromRGB(70, 140, 255))
	p.LightEmission = 0.8
	p.Rate = 18
	p.Lifetime = NumberRange.new(0.8, 1.2)
	p.Speed = NumberRange.new(1, 2.5)
	p.SpreadAngle = Vector2.new(180, 180)
	p.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	p.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	p.Parent = adjunto
	local luz = Instance.new("PointLight")
	luz.Color = Color3.fromRGB(140, 90, 255)
	luz.Range = 10
	luz.Brightness = 1.5
	luz.Parent = adjunto
	adjunto.Parent = c.Raiz
end

local function publicar(p: Player, r: Registro?)
	if not r then
		if p:GetAttribute("EnergiaArcana") ~= nil then
			p:SetAttribute("EnergiaArcana", nil)
			p:SetAttribute("EnergiaArcanaEstado", nil)
			p:SetAttribute("SobrecargaRestante", nil)
		end
		return
	end
	local pct = ReglasArcanista.Porcentaje(r.E)
	if pct ~= r.Publicado or r.E.Estado ~= r.EstadoPublicado then
		r.Publicado = pct
		r.EstadoPublicado = r.E.Estado
		p:SetAttribute("EnergiaArcana", pct)
		p:SetAttribute("EnergiaArcanaEstado", r.E.Estado)
	end
	local restante = if r.E.Estado == "Sobrecarga" then math.max(0, r.E.Hasta - ahora()) else 0
	local redondo = math.ceil(restante)
	if p:GetAttribute("SobrecargaRestante") ~= redondo then
		p:SetAttribute("SobrecargaRestante", redondo)
	end
end

local function reiniciar(p: Player)
	local r = registros[p]
	if r then
		ReglasArcanista.Reiniciar(r.E, ahora())
		quitarAura(r.C)
		publicar(p, r)
	end
end

-- El registro vigente del jugador (lo crea o lo reinicia si cambió el
-- combatiente o la generación de clase). nil si no es Arcanista o no está.
local function registro(p: Player): Registro?
	if not esArcanista(p) then
		return nil
	end
	local c = CombatManager.DeJugador(p)
	if not c or not CombatManager.EstaVivo(c) then
		return nil
	end
	local gen = CombatManager.GeneracionClase(p)
	local r = registros[p]
	if r and r.C == c and r.Gen == gen then
		return r
	end
	if r then
		quitarAura(r.C)
	end
	local t = ahora()
	local nuevo: Registro = {
		E = ReglasArcanista.NuevaEnergia(t),
		C = c,
		Gen = gen,
		Pos = c.Raiz.Position,
		T = t,
		Publicado = -1,
		EstadoPublicado = "",
	}
	registros[p] = nuevo
	return nuevo
end

-- Una acción de apoyo EFECTIVA del Arcanista `c` (control logrado,
-- limpieza real, mitigación puesta). Supuesto provisional (criterio A).
local function cargarAccion(c: Combatiente)
	local p = c.Player
	if not p then
		return
	end
	local r = registro(p)
	if r and r.C == c then
		ReglasArcanista.PorAccion(r.E, B.Energia, ahora())
		publicar(p, r)
	end
end

function Manager.EnSobrecarga(p: Player): boolean
	local r = registros[p]
	return r ~= nil and ReglasArcanista.EnSobrecarga(r.E, ahora())
end

function Manager.Energia(p: Player): (number, string)
	local r = registros[p]
	if not r then
		return 0, "Inactiva"
	end
	return ReglasArcanista.Porcentaje(r.E), r.E.Estado
end

local function sentado(p: Player, c: Combatiente): boolean
	return c.Humanoid.Sit or c.Humanoid.SeatPart ~= nil or typeof(p:GetAttribute("Montura")) == "string"
end

local function muestrear(t: number)
	for _, p in Players:GetPlayers() do
		local r = registro(p)
		if not r then
			local viejo = registros[p]
			if viejo then
				quitarAura(viejo.C)
				registros[p] = nil
			end
			publicar(p, nil)
			continue
		end
		local c = r.C
		local pos = c.Raiz.Position
		local dt = t - r.T
		local d = Vector3.new(pos.X - r.Pos.X, 0, pos.Z - r.Pos.Z).Magnitude
		r.Pos, r.T = pos, t
		local terminada = ReglasArcanista.Avanzar(r.E, t)
		if terminada then
			quitarAura(c)
		end
		local segundos = ReglasArcanista.SegundosMovimiento(
			B.Energia,
			d,
			dt,
			c.Humanoid.WalkSpeed,
			c.Humanoid:GetState().Name,
			sentado(p, c)
		)
		ReglasArcanista.PorMovimiento(r.E, B.Energia, segundos, t)
		local enCombate = t - c.UltimoCombate < ClassConfig.SegundosParaFueraDeCombate
		ReglasArcanista.Decaer(r.E, B.Energia, dt, t, enCombate)
		publicar(p, r)
	end
end

------------------------------------------------------------------------
-- Estados propios (mitigación, ahorro, velocidad, casteo, transformación,
-- HoT): por objetivo, con vencimiento y generación del lanzador.
------------------------------------------------------------------------

type Fuente = { C: Combatiente, Jugador: Player, Gen: number }
type Estado = { Fuente: Fuente, Nombre: string, Hasta: number, Factor: number }

local function fuenteDe(c: Combatiente): Fuente?
	local p = c.Player
	if not p then
		return nil
	end
	return { C = c, Jugador = p, Gen = CombatManager.GeneracionClase(p) }
end

local function vigente(f: Fuente): boolean
	return f.Jugador.Parent == Players
		and CombatManager.DeJugador(f.Jugador) == f.C
		and CombatManager.GeneracionClase(f.Jugador) == f.Gen
		and CombatManager.EstaVivo(f.C)
		and esArcanista(f.Jugador)
end

local function activo(e: Estado?, t: number): boolean
	return e ~= nil and e.Hasta > t and vigente(e.Fuente)
end

-- objetivo -> clave (habilidad + lanzador) -> estado
local mitigaciones: { [Combatiente]: { [string]: Estado } } = setmetatable({}, { __mode = "k" }) :: any
local ahorros: { [Combatiente]: { [string]: Estado } } = setmetatable({}, { __mode = "k" }) :: any
local claridades: { [Combatiente]: Estado } = setmetatable({}, { __mode = "k" }) :: any
local trascendencias: { [Combatiente]: Estado } = setmetatable({}, { __mode = "k" }) :: any
local velocidades: { [Combatiente]: Estado } = setmetatable({}, { __mode = "k" }) :: any
local lentitudes: { [Combatiente]: { Porcentaje: number, Hasta: number } } = setmetatable({}, { __mode = "k" }) :: any
type HoT = { Estado: Estado, Token: number }
local hots: { [Combatiente]: { [Combatiente]: HoT } } = setmetatable({}, { __mode = "k" }) :: any
local tokenHoT = 0

local function clave(c: Combatiente, h: Habilidad): string
	return h.Id .. ":" .. tostring(c.Player and c.Player.UserId or 0)
end

local function mejorFactor(lista: { [string]: Estado }?, t: number): number
	local f = 1
	if lista then
		for k, e in lista do
			if activo(e, t) then
				f = math.min(f, e.Factor)
			else
				lista[k] = nil
			end
		end
	end
	return f
end

------------------------------------------------------------------------
-- Habilidades
------------------------------------------------------------------------

local function aviso(c: Combatiente, texto: string)
	CombatManager.Anunciar(c, texto)
end

local function reembolsar(c: Combatiente, h: Habilidad, texto: string)
	CombatManager.Reembolsar(c, h, CombatManager.UltimoCobro(c, h.Id))
	aviso(c, texto)
end

-- Cura directa propia (la base de la Curación Arcana y de su HoT): 20 % de
-- la cura del Sanador con el mismo Poder.
local function curaDirecta(c: Combatiente): number
	local cu = B.Cura
	return (cu.BaseSanador + cu.FactorSanador * CombatManager.PoderEfectivo(c)) * cu.FraccionSanador
end
Manager.CuraDirecta = curaDirecta

local function noJefe(o: Combatiente?): string?
	if o and CombatManager.EsJefe(o) then
		return "Los jefes son inmunes a tus controles."
	end
	return nil
end

-- Número flotante de maná SOLO para emisor y receptor (o el dueño de la
-- invocación receptora).
local function mostrarMana(c: Combatiente, o: Combatiente, centesimas: number)
	local valor = ReglasArcanista.DesdeCentesimas(centesimas)
	local destinos: { Player } = {}
	if c.Player then
		table.insert(destinos, c.Player)
	end
	local receptor = CombatManager.JugadorDe(o)
	if receptor and receptor ~= c.Player then
		table.insert(destinos, receptor)
	end
	NetworkBridge.Server.FireList("CombateEvento", destinos, "Mana", o.Modelo, valor)
end

-- ARC_001: Transferencia de Maná. Cobro diferido: la recarga de 3 s se pone
-- SIEMPRE que el pedido se procesa (entrega, receptor lleno, sin maná,
-- objetivo inválido al ejecutar). Lo único que no pone recarga es no tener
-- a nadie seleccionado o seleccionarse a uno mismo (no hubo lanzamiento).
local function transferir(c: Combatiente, h: Habilidad, o: Combatiente?)
	local p = c.Player
	if not p then
		return
	end
	local function fallar(texto: string)
		CombatManager.CobrarDiferido(c, h.Id)
		aviso(c, texto)
	end
	if not o or o == c then
		return
	end
	local alcance = CombatManager.AlcanceDe(c, h) + ClassConfig.ToleranciaRango
	if not CombatManager.EstaVivo(o) or not CombatManager.MismaInstancia(c, o) then
		fallar("El objetivo ya no está disponible.")
		return
	end
	if not CombatManager.TieneMana(o) then
		fallar("Ese objetivo no usa maná.")
		return
	end
	if (o.Raiz.Position - c.Raiz.Position).Magnitude > alcance then
		fallar("Fuera de alcance.")
		return
	end
	if not CombatManager.LineaDeVision(c.Raiz.Position, o.Raiz.Position) then
		fallar("Hay una pared en el medio.")
		return
	end
	local r = registro(p)
	local t = ahora()
	local bonos = bonosEquipo(p)
	local res = ReglasArcanista.Transferir({
		Nivel = c.Nivel,
		Bonos = bonos.Cantidad,
		PuntosPorNivel = B.Transferencia.PuntosPorNivel,
		Descuento = bonos.Descuento,
		ReceptorArcanista = o.Player ~= nil and esArcanista(o.Player),
		Sobrecarga = r ~= nil and ReglasArcanista.EnSobrecarga(r.E, t),
		Emisor = ReglasArcanista.ACentesimas(c.Mana),
		Receptor = ReglasArcanista.ACentesimas(o.Mana),
		ReceptorMax = ReglasArcanista.ACentesimas(o.Stats.ManaMax),
	})
	if res.Resultado == "SinMana" then
		fallar(("No tenés maná suficiente: cuesta %.2f."):format(ReglasArcanista.DesdeCentesimas(res.Costo)))
		return
	end
	-- Escritura de los dos saldos sin ceder el hilo.
	CombatManager.FijarManaExacto(c, ReglasArcanista.DesdeCentesimas(res.Emisor))
	if res.Resultado == "Entregado" then
		CombatManager.FijarManaExacto(o, ReglasArcanista.DesdeCentesimas(res.Receptor))
	end
	CombatManager.CobrarDiferido(c, h.Id)
	mostrarMana(c, o, res.Entregado)
	if res.Resultado == "Lleno" then
		aviso(c, "Su maná ya estaba completo: se cobró igual.")
	end
end

-- Proyectil visible y esquivable hacia donde está el objetivo AL LANZAR: si
-- se corre, no le pega. El daño (con el elemento de la afinidad) se aplica
-- al impactar.
local function proyectil(c: Combatiente, h: Habilidad, o: Combatiente?)
	if not o then
		return
	end
	local d = ArcanistaConfig.Danios[h.Id]
	local origen = c.Raiz.Position + Vector3.new(0, 1.2, 0)
	local destino = o.Raiz.Position + Vector3.new(0, 0.5, 0)
	local dir = destino - origen
	if dir.Magnitude < 0.1 or not d then
		reembolsar(c, h, "No hay a dónde lanzar el proyectil.")
		return
	end
	local alcance = CombatManager.AlcanceDe(c, h)
	local elemento = afinidad(c.Player)
	local id = ProyectilesManager.Lanzar({
		Fuente = c,
		Habilidad = h,
		Direccion = dir.Unit,
		Velocidad = B.Proyectil.Velocidad,
		Gravedad = 0,
		Efectivo = alcance * 1.25,
		Maximo = alcance * 1.3,
		CaidaMinima = 1,
		Radio = B.Proyectil.Radio,
		Estilo = "Arcano",
		AlImpactar = function(_p, alcanzado: Combatiente)
			CombatManager.AplicarEfecto(
				c,
				alcanzado,
				{
					Tipo = "Danio",
					Escuela = "Magico",
					Base = d.Base,
					Escala = "Poder",
					Factor = d.Factor,
					Elemento = elemento,
				} :: any,
				h.Id,
				h
			)
		end,
	})
	if not id then
		reembolsar(c, h, "El proyectil no puede salir de ahí.")
	end
end

local function cura(c: Combatiente, _h: Habilidad, o: Combatiente?)
	if o then
		CombatManager.Curar(c, o, math.max(1, ReglasArcanista.Redondear(curaDirecta(c))), false)
	end
end

local function aplicarHot(c: Combatiente, h: Habilidad, o: Combatiente?)
	local f = fuenteDe(c)
	if not o or not f then
		return
	end
	local p1, p2 = ReglasArcanista.PulsosHoT(curaDirecta(c), B.Cura.HoTFraccion)
	tokenHoT += 1
	local token = tokenHoT
	local pulsos = B.Cura.HoTPulsos
	local t = ahora()
	local lista: { [Combatiente]: HoT } = hots[o] or {}
	hots[o] = lista
	-- Del mismo Arcanista al mismo objetivo: reemplaza (cancela los pulsos
	-- pendientes del anterior por el token) y renueva la duración.
	lista[c] = {
		Estado = { Fuente = f, Nombre = h.Nombre, Hasta = t + pulsos[#pulsos], Factor = 1 },
		Token = token,
	}
	CombatManager.PublicarEfectos(o)
	for i, segundo in pulsos do
		local cantidad = if i == 1 then p1 else p2
		task.delay(segundo, function()
			local x = hots[o] and hots[o][c]
			if not x or x.Token ~= token or not vigente(f) or not CombatManager.EstaVivo(o) then
				return
			end
			if CombatManager.MismaInstancia(c, o) and cantidad > 0 then
				CombatManager.Curar(c, o, cantidad, false)
			end
			if i == #pulsos then
				lista[c] = nil
				CombatManager.PublicarEfectos(o)
			end
		end)
	end
end

-- Ralentización: un solo factor del Arcanista por objetivo. Volver a
-- aplicar renueva la duración y NUNCA suma: queda el porcentaje más fuerte
-- vigente.
local function ralentizar(c: Combatiente, h: Habilidad, o: Combatiente, pct: number, dur: number): boolean
	if CombatManager.InmuneAControl(o) or CombatManager.EsJefe(o) then
		return false
	end
	local t = ahora()
	local previo = lentitudes[o]
	local porcentaje, hasta = pct, t + dur
	if previo and previo.Hasta > t and previo.Porcentaje > pct then
		porcentaje = previo.Porcentaje
		hasta = math.max(previo.Hasta, hasta)
	end
	lentitudes[o] = { Porcentaje = porcentaje, Hasta = hasta }
	CombatManager.AplicarEfecto(
		c,
		o,
		{
			Tipo = "Ralentizar",
			Porcentaje = porcentaje,
			Duracion = hasta - t,
			Disipacion = { Nivel = 1, Disipable = true },
		} :: any,
		LENTITUD,
		h
	)
	return true
end

local function inmovilizar(o: Combatiente, dur: number): boolean
	if CombatManager.InmuneAControl(o) or CombatManager.EsJefe(o) then
		return false
	end
	CombatManager.Inmovilizar(o, dur)
	return CombatManager.Inmovil(o)
end

local function lentitud(c: Combatiente, h: Habilidad, o: Combatiente?)
	local x = P[h.Id]
	if o and x and ralentizar(c, h, o, x.Porcentaje, x.Duracion) then
		cargarAccion(c)
	end
end

local function raiz(c: Combatiente, h: Habilidad, o: Combatiente?)
	local x = P[h.Id]
	if o and x and inmovilizar(o, x.Duracion) then
		cargarAccion(c)
	end
end

local function interrumpir(c: Combatiente, h: Habilidad, o: Combatiente?)
	local x = P[h.Id]
	if not o then
		return
	end
	local res =
		CombatManager.InterrumpirHechizo(o, c, B.Control.BloqueoCasteo, x ~= nil and x.IgnoraResistencia == true)
	if res == "Interrumpido" then
		cargarAccion(c)
	elseif res == "NoCasteaba" then
		aviso(c, "Ya no estaba lanzando un hechizo.")
	end
end

-- Sello de Desvío y Condena de Quietud: lentitud + inmovilización + corte,
-- cada parte solo si se cumple su condición. Una sola carga de energía.
local function combinado(c: Combatiente, h: Habilidad, o: Combatiente?)
	local x = P[h.Id]
	if not o or not x then
		return
	end
	local logrado = ralentizar(c, h, o, x.Porcentaje, x.Duracion)
	logrado = inmovilizar(o, x.Raiz) or logrado
	if CombatManager.InterrumpirHechizo(o, c, B.Control.BloqueoCasteo, false) == "Interrumpido" then
		logrado = true
	end
	if logrado then
		cargarAccion(c)
	end
end

local function drenaje(_c: Combatiente, _h: Habilidad, o: Combatiente?)
	if o then
		local real = CombatManager.DestruirMana(o, o.Stats.ManaMax * B.Drenaje.FraccionMax)
		if real > 0 then
			CombatManager.EmitirVisual(o.Raiz.Position, "Estado", o.Modelo, ("−%d maná"):format(math.floor(real)))
		end
	end
end

local function purificar(c: Combatiente, h: Habilidad, o: Combatiente?)
	local x = P[h.Id]
	if o and x and CombatManager.DisiparSelectivo(o, x.Nivel, 1) > 0 then
		cargarAccion(c)
	elseif o then
		reembolsar(c, h, "No le quedaba un debilitamiento que puedas quitar.")
	end
end

local function mitigar(c: Combatiente, h: Habilidad, o: Combatiente?)
	local x = P[h.Id]
	local f = fuenteDe(c)
	local destino = o or c
	if not x or not f then
		return
	end
	local lista = mitigaciones[destino] or {}
	mitigaciones[destino] = lista
	lista[clave(c, h)] = { Fuente = f, Nombre = h.Nombre, Hasta = ahora() + x.Duracion, Factor = x.Factor }
	CombatManager.PublicarEfectos(destino)
	cargarAccion(c)
end

local function ahorro(c: Combatiente, h: Habilidad, o: Combatiente?)
	local x = P[h.Id]
	local f = fuenteDe(c)
	local destino = o or c
	if not x or not f then
		return
	end
	local lista = ahorros[destino] or {}
	ahorros[destino] = lista
	lista[clave(c, h)] = { Fuente = f, Nombre = h.Nombre, Hasta = ahora() + x.Duracion, Factor = x.Factor }
	CombatManager.PublicarEfectos(destino)
end

local function velocidad(c: Combatiente, h: Habilidad)
	local x = P[h.Id]
	local f = fuenteDe(c)
	if not x or not f then
		return
	end
	local t = ahora()
	local previo = velocidades[c]
	local factor, hasta = x.Factor, t + x.Duracion
	-- Paso Ligero y Camino Acelerado no se multiplican: queda el más fuerte.
	if previo and activo(previo, t) and previo.Factor > factor then
		factor = previo.Factor
		hasta = math.max(previo.Hasta, hasta)
	end
	velocidades[c] = { Fuente = f, Nombre = h.Nombre, Hasta = hasta, Factor = factor }
	CombatManager.AplicarFactorVelocidad(c, VELOCIDAD, factor, hasta - t)
	CombatManager.PublicarEfectos(c)
end

local function estadoPropio(tabla: { [Combatiente]: Estado }, c: Combatiente, h: Habilidad, duracion: number)
	local f = fuenteDe(c)
	if f then
		tabla[c] = { Fuente = f, Nombre = h.Nombre, Hasta = ahora() + duracion, Factor = 1 }
		CombatManager.PublicarEfectos(c)
	end
end

local function sobrecarga(c: Combatiente, _h: Habilidad)
	local p = c.Player
	local r = p and registro(p)
	if not p or not r then
		return
	end
	local dur = ReglasArcanista.DuracionSobrecarga(B.Sobrecarga.Duracion, bonosEquipo(p).Sobrecarga)
	local ok, motivo = ReglasArcanista.Activar(r.E, ahora(), dur)
	if not ok then
		aviso(c, motivo or "No se pudo activar.")
		return
	end
	ponerAura(c)
	publicar(p, r)
	CombatManager.EmitirVisual(c.Raiz.Position, "Estado", c.Modelo, "Sobrecarga Arcana")
end

------------------------------------------------------------------------
-- Validaciones previas (antes de cobrar: un rechazo no gasta nada)
------------------------------------------------------------------------

local function puedeTransferir(c: Combatiente, _h: Habilidad, o: Combatiente?): string?
	if not o then
		return "Seleccioná a quién pasarle maná."
	end
	if o == c then
		return "No podés pasarte maná a vos mismo."
	end
	return nil
end

local function puedeJugador(_c: Combatiente, _h: Habilidad, o: Combatiente?): string?
	if not o or not o.Player then
		return "Solo sobre un jugador."
	end
	if o.Humanoid.Health >= o.Humanoid.MaxHealth then
		return "Ya tiene la vida completa."
	end
	return nil
end

local function puedeHot(_c: Combatiente, _h: Habilidad, o: Combatiente?): string?
	if not o then
		return "Elegí a quién curar."
	end
	if not o.Player and not (o.EsInvocacion and CombatManager.JugadorDe(o)) then
		return "Solo sobre jugadores o invocaciones de un jugador."
	end
	return nil
end

local function puedeControl(_c: Combatiente, _h: Habilidad, o: Combatiente?): string?
	return noJefe(o)
end

local function puedeInterrumpir(_c: Combatiente, _h: Habilidad, o: Combatiente?): string?
	local motivo = noJefe(o)
	if motivo then
		return motivo
	end
	if not o or o.Estado ~= "Casting" or not o.Casteo then
		return "No está lanzando ningún hechizo."
	end
	return nil
end

local function puedeDrenar(_c: Combatiente, _h: Habilidad, o: Combatiente?): string?
	if not o or not CombatManager.TieneMana(o) then
		return "Ese objetivo no tiene maná."
	end
	if o.Mana <= 0 then
		return "No le queda maná."
	end
	return nil
end

local function puedePurificar(_c: Combatiente, h: Habilidad, o: Combatiente?): string?
	local x = P[h.Id]
	if not o or not x then
		return "Elegí a quién purificar."
	end
	if not o.Player then
		return "Solo sobre un jugador."
	end
	if CombatManager.DisiparSelectivo(o, x.Nivel, 1, true) == 0 then
		return "No tiene un debilitamiento que puedas quitar."
	end
	return nil
end

local function puedeMitigar(_c: Combatiente, _h: Habilidad, o: Combatiente?): string?
	if o and not o.Player then
		return "Solo sobre un jugador."
	end
	return nil
end

local function puedeProyectil(c: Combatiente, _h: Habilidad, _o: Combatiente?): string?
	if not ProyectilesManager.HayLugar(c, 1) then
		return "Demasiados proyectiles en el aire."
	end
	return nil
end

local function puedeSobrecarga(c: Combatiente): string?
	local p = c.Player
	local r = p and registro(p)
	if not r then
		return "Solo un Arcanista vivo."
	end
	if r.E.Estado == "Sobrecarga" then
		return "La Sobrecarga Arcana ya está activa."
	end
	if r.E.Estado ~= "Lista" then
		return "La Energía Arcana no llegó al 100 %."
	end
	return nil
end

------------------------------------------------------------------------
-- Limpieza
------------------------------------------------------------------------

local function limpiarFuente(c: Combatiente)
	for o, lista in hots do
		if lista[c] then
			lista[c] = nil
			CombatManager.PublicarEfectos(o)
		end
	end
	for _, tabla in { claridades, trascendencias, velocidades } do
		if tabla[c] then
			tabla[c] = nil
		end
	end
	CombatManager.QuitarFactorVelocidad(c, VELOCIDAD)
	quitarAura(c)
end

------------------------------------------------------------------------
-- Init
------------------------------------------------------------------------

function Manager.Init()
	assert(not iniciado, "ArcanistaManager.Init ya se llamó")
	iniciado = true
	local R = CombatManager.RegistrarEspecial
	R("ARC_Transferir", { Puede = puedeTransferir, Hacer = transferir })
	R("ARC_Proyectil", { Puede = puedeProyectil, Hacer = proyectil })
	R("ARC_Cura", { Puede = puedeJugador, Hacer = cura })
	R("ARC_HoT", { Puede = puedeHot, Hacer = aplicarHot })
	R("ARC_Lentitud", { Puede = puedeControl, Hacer = lentitud })
	R("ARC_Raiz", { Puede = puedeControl, Hacer = raiz })
	R("ARC_Interrumpir", { Puede = puedeInterrumpir, Hacer = interrumpir })
	R("ARC_Combinado", { Puede = puedeControl, Hacer = combinado })
	R("ARC_Drenaje", { Puede = puedeDrenar, Hacer = drenaje })
	R("ARC_Purificar", { Puede = puedePurificar, Hacer = purificar })
	R("ARC_Mitigar", { Puede = puedeMitigar, Hacer = mitigar })
	R("ARC_Ahorro", { Hacer = ahorro })
	R("ARC_Velocidad", {
		Hacer = function(c, h)
			velocidad(c, h)
		end,
	})
	R("ARC_Claridad", {
		Hacer = function(c, h)
			estadoPropio(claridades, c, h, B.Claridad.Duracion)
		end,
	})
	R("ARC_Trascendencia", {
		Hacer = function(c, h)
			estadoPropio(trascendencias, c, h, B.Trascendencia.Duracion)
		end,
	})
	R("ARC_Sobrecarga", {
		Puede = function(c)
			return puedeSobrecarga(c)
		end,
		Hacer = sobrecarga,
	})

	CombatManager.RegistrarModificadores({
		Recibido = function(o)
			local t = ahora()
			local f = mejorFactor(mitigaciones[o], t)
			if activo(trascendencias[o], t) then
				-- No se multiplican: vale la reducción más fuerte.
				f = math.min(f, B.Trascendencia.Recibido)
			end
			return f
		end,
		Costo = function(c, hab)
			-- Solo hechizos que gastan maná de la clase. La transferencia del
			-- Arcanista no pasa por acá (su costo lo calcula ReglasArcanista).
			if hab.CostoMana <= 0 or not CombatManager.UsaMana(c) then
				return 1
			end
			return mejorFactor(ahorros[c], ahora())
		end,
		Casteo = function(c)
			local t = ahora()
			local f = 1
			if activo(claridades[c], t) then
				f = math.max(f, B.Claridad.Factor)
			end
			if activo(trascendencias[c], t) then
				f = math.max(f, B.Trascendencia.Casteo)
			end
			return f
		end,
		Infligido = function(fuente, _o, escuela)
			if escuela == "Magico" and activo(trascendencias[fuente], ahora()) then
				return B.Trascendencia.Infligido
			end
			return 1
		end,
		Efectos = function(o)
			local t = ahora()
			local salida: { { Nombre: string, Hasta: number, Bueno: boolean } } = {}
			local function mostrar(e: Estado?)
				if e and activo(e, t) then
					table.insert(salida, { Nombre = e.Nombre, Hasta = e.Hasta, Bueno = true })
				end
			end
			for _, lista in { mitigaciones[o], ahorros[o] } do
				if lista then
					for _, e in lista do
						mostrar(e)
					end
				end
			end
			local curas = hots[o]
			if curas then
				for _, x in curas do
					mostrar(x.Estado)
				end
			end
			mostrar(claridades[o])
			mostrar(trascendencias[o])
			mostrar(velocidades[o])
			local p = o.Player
			local r = p and registros[p]
			if r and r.C == o and ReglasArcanista.EnSobrecarga(r.E, t) then
				table.insert(salida, { Nombre = "Sobrecarga Arcana", Hasta = r.E.Hasta, Bueno = true })
			end
			return salida
		end,
	})

	CombatManager.Murio:Connect(function(c)
		limpiarFuente(c)
		local p = c.Player
		if p then
			reiniciar(p)
		end
	end)
	CombatManager.RegistrarCambioClase(function(p, c)
		if c then
			limpiarFuente(c)
		end
		reiniciar(p)
		registros[p] = nil
	end)
	Players.PlayerRemoving:Connect(function(p)
		local r = registros[p]
		if r then
			limpiarFuente(r.C)
		end
		registros[p] = nil
	end)
	local siguiente = 0
	RunService.Heartbeat:Connect(function()
		local t = ahora()
		if t >= siguiente then
			siguiente = t + B.Energia.Muestreo
			muestrear(t)
		end
	end)
end

-- Solo Studio (QA): llena o fija la energía de un jugador para probar la
-- Sobrecarga sin caminar 90 s. Fuera de Studio no hace nada.
function Manager.QAFijarEnergia(p: Player, porcentaje: number): boolean
	if not RunService:IsStudio() then
		return false
	end
	local r = registro(p)
	if not r or r.E.Estado == "Sobrecarga" then
		return false
	end
	r.E.Valor = 0
	r.E.Estado = "Inactiva"
	ReglasArcanista.Sumar(r.E, math.clamp(porcentaje, 0, 100) * 100)
	publicar(p, r)
	return true
end

return Manager
