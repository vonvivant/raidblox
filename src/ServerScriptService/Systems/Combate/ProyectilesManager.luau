--!strict
-- ProyectilesManager: proyectiles simulados en el servidor (flechas, virotes,
-- y en el futuro cualquier clase que dispare).
--
-- Autoridad: el servidor elige el origen (la raíz del tirador), integra la
-- trayectoria con gravedad en subpasos y decide qué tocó. El cliente solo
-- pidió una dirección y recibe un evento visual para dibujar la misma
-- parábola (`CombateEvento` tipo "Proyectil" / "ProyectilFin").
--
-- Qué detiene a una flecha:
--   * una pieza colisionable del mundo (pared, suelo, obstáculo registrado);
--     las piezas no colisionables (zonas, disparadores, accesorios) se ignoran;
--   * un enemigo, si no le quedan penetraciones;
--   * la distancia máxima del perfil o la vida máxima.
-- A un personaje se le pega por geometría (eje vertical con radio), no por
-- sus piezas: las de R15 no colisionan y se escaparían del raycast.
--
-- A quién se le puede pegar y qué le pasa lo decide CombatManager en el
-- momento del impacto (ImpactoBalistico): hostilidad, invisibilidad,
-- instancia, invulnerabilidad, escudos y prevención de muerte. Acá no hay
-- fórmulas de daño.
--
-- Presupuesto: `PorJugador` vivos por tirador y `PorServidor` en total; si no
-- hay lugar, Lanzar devuelve nil y quien cobró devuelve (Municion.Libro).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MedidorRendimiento = require(ReplicatedStorage.Modules.MedidorRendimiento)
local Balistica = require(ReplicatedStorage.Modules.Balistica)
local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local CombatManager = require(script.Parent.CombatManager)

type Combatiente = CombatManager.Combatiente
type Habilidad = ClassConfig.Habilidad

local ProyectilesManager = {}

-- Geometría del personaje para el impacto: eje vertical desde la raíz.
local EJE_ABAJO = 2.6
local EJE_ARRIBA = 2.2
local RADIO_PERSONAJE = 1.3
-- Reintentos por subpaso al atravesar piezas no colisionables.
local MAX_ATRAVESADAS = 4
-- Tope de la lista de excluidos de un proyectil (se copia en cada cambio).
local MAX_EXCLUIDOS = 24

export type Opciones = {
	Fuente: Combatiente,
	Habilidad: Habilidad,
	Direccion: Vector3, -- unitaria, ya validada
	Velocidad: number,
	Gravedad: number,
	Efectivo: number,
	Maximo: number,
	CaidaMinima: number,
	Penetracion: number?, -- enemigos extra que atraviesa
	Radio: number?, -- radio del barrido contra el mundo
	Estilo: string?, -- para el cliente ("Flecha", "Virote")
	-- Solo se detiene al tocar a un enemigo atacable, sin aplicarle nada (la
	-- flecha explosiva: los efectos los pone la explosión, a todos por igual).
	SoloDetener: boolean?,
	-- Atraviesa piezas con el atributo `AtravesablePorFlechas = true`. Nada
	-- más: una pared, puerta o límite sin la marca la para igual.
	Atravesar: boolean?,
	-- Guiado (Flecha de Sombra; reutilizable por las legendarias): sigue a
	-- `Objetivo` girando como mucho `Giro` grados por segundo. Si el objetivo
	-- deja de ser elegible (muere, se vuelve invisible, cambia de instancia,
	-- deja de ser atacable), la flecha sigue de largo sin guiado.
	-- `Adquisicion`: el guiado empieza a corregir cuando el objetivo está a
	-- esa distancia o menos (antes vuela como cualquier flecha).
	Guiado: { Objetivo: Combatiente, Giro: number, Adquisicion: number? }?,
	-- Potencia fijada al lanzar (Ojo del Caza-Dioses): viaja con la flecha.
	Potencia: { Critico: boolean, IgnorarArmadura: boolean }?,
	-- Al tocar a un enemigo, después del daño (empuje, explosión...). Si
	-- falta, solo se aplica la habilidad por CombatManager.
	AlImpactar: ((p: Proyectil, objetivo: Combatiente) -> ())?,
	-- Al terminar por cualquier motivo ("Pared", "Alcance", "Vida", "Objetivo",
	-- "Fuente", "Limpieza").
	AlTerminar: ((p: Proyectil, motivo: string) -> ())?,
}

export type Proyectil = {
	Id: number,
	Fuente: Combatiente,
	Habilidad: Habilidad,
	Origen: Vector3,
	Pos: Vector3,
	Vel: Vector3,
	Gravedad: number,
	Recorrido: number,
	Efectivo: number,
	Maximo: number,
	CaidaMinima: number,
	Penetracion: number,
	Golpeados: { [any]: boolean },
	Impactos: number,
	Nace: number,
	Radio: number,
	Params: RaycastParams,
	Excluir: { Instance },
	AlImpactar: ((p: Proyectil, objetivo: Combatiente) -> ())?,
	AlTerminar: ((p: Proyectil, motivo: string) -> ())?,
	SoloDetener: boolean,
	Atravesar: boolean,
	Guiado: { Objetivo: Combatiente, Giro: number, Adquisicion: number? }?,
	Potencia: { Critico: boolean, IgnorarArmadura: boolean }?,
	UltimoRumbo: number,
}

local balance = {
	PorJugador = 12,
	PorServidor = 300,
	VidaMaxima = 4,
	Subpaso = 1 / 60,
	Radio = 0.6,
	MaxSubpasos = 16,
	IntervaloRumbo = 0.1,
	RumbosPorSegundo = 120,
	RafagaRumbos = 60,
}
-- Diagnóstico opcional (apagado por defecto: no cuenta ni escribe nada).
-- Se prende en Studio, desde la barra de comandos del servidor:
--   workspace:SetAttribute("DiagnosticoProyectiles", true)
-- y escribe UNA línea `[Proyectiles] diagnóstico: ...` cada 5 s con:
-- proyectiles activos (máximo), consultas de candidatos (EnemigosEnRadio),
-- segundos de CPU de Luau en la balística (os.clock), trayectorias enviadas y
-- recortadas por el cupo. Se apaga con `false`. No mide red ni memoria: eso
-- es del panel de rendimiento de Studio.
local ATRIBUTO_DIAGNOSTICO = "DiagnosticoProyectiles"
local medidor = MedidorRendimiento.Nuevo(5)
local diagnostico = false

-- Cupo de eventos de trayectoria (ProyectilRumbo) de todo el servidor.
local cupoRumbo = Balistica.Cupo(balance.RafagaRumbos)

local vivos: { Proyectil } = {}
local porFuente: { [Combatiente]: number } = {}
-- Desvíos (Refracción de Trayectorias del Geómetra): antes de que un
-- proyectil REAL toque a un combatiente, cada desvío registrado puede
-- frenarlo (devuelve true: el proyectil se detiene sin aplicar nada). Solo
-- proyectiles simulados: un golpe instantáneo nunca pasa por acá. Sin
-- desvíos registrados, nada cambia.
type Desvio = (fuente: Combatiente, objetivo: Combatiente, hab: Habilidad) -> boolean
local desvios: { Desvio } = {}
local contador = 0
local iniciado = false

-- El presupuesto lo fija la clase (ArqueroConfig.Balance.Proyectiles).
function ProyectilesManager.Configurar(b: {
	PorJugador: number,
	PorServidor: number,
	VidaMaxima: number,
	Subpaso: number,
	Radio: number,
	MaxSubpasos: number?,
	IntervaloRumbo: number?,
	RumbosPorSegundo: number?,
	RafagaRumbos: number?,
})
	balance.PorJugador = b.PorJugador
	balance.PorServidor = b.PorServidor
	balance.VidaMaxima = b.VidaMaxima
	balance.Subpaso = b.Subpaso
	balance.Radio = b.Radio
	balance.MaxSubpasos = b.MaxSubpasos or balance.MaxSubpasos
	balance.IntervaloRumbo = b.IntervaloRumbo or balance.IntervaloRumbo
	balance.RumbosPorSegundo = b.RumbosPorSegundo or balance.RumbosPorSegundo
	balance.RafagaRumbos = b.RafagaRumbos or balance.RafagaRumbos
	cupoRumbo = Balistica.Cupo(balance.RafagaRumbos)
end

function ProyectilesManager.RegistrarDesvio(fn: Desvio)
	table.insert(desvios, fn)
end

function ProyectilesManager.Activos(): number
	return #vivos
end

function ProyectilesManager.ActivosDe(c: Combatiente): number
	return porFuente[c] or 0
end

-- ¿Hay lugar para `n` proyectiles más de `c`?
function ProyectilesManager.HayLugar(c: Combatiente, n: number): boolean
	return Balistica.HayLugar(#vivos, porFuente[c] or 0, n, balance.PorServidor, balance.PorJugador)
end

local function terminar(p: Proyectil, indice: number, motivo: string)
	local ultimo = #vivos
	vivos[indice] = vivos[ultimo]
	vivos[ultimo] = nil
	porFuente[p.Fuente] = math.max(0, (porFuente[p.Fuente] or 1) - 1)
	if porFuente[p.Fuente] == 0 then
		porFuente[p.Fuente] = nil
	end
	CombatManager.EmitirVisual(p.Pos, "ProyectilFin", p.Fuente.Modelo, p.Habilidad.Id, { Id = p.Id, Pos = p.Pos })
	local alTerminar = p.AlTerminar
	if alTerminar then
		local ok, err = pcall(function(): nil
			alTerminar(p, motivo)
			return nil
		end)
		if not ok then
			warn(`[Proyectiles] AlTerminar de {p.Habilidad.Id}: {err}`)
		end
	end
end

-- Valida un proyectil sin crearlo: tirador vivo, parámetros finitos y que
-- no nazca del otro lado de una pared pegada al tirador. Devuelve el origen
-- o nil y el motivo. No mira el presupuesto (lo mira quien lanza, por grupo).
local function validar(o: Opciones): (Vector3?, string?)
	local c = o.Fuente
	if not CombatManager.EstaVivo(c) then
		return nil, "Fuente"
	end
	local dir = o.Direccion
	if not Balistica.Finito(dir) or dir.Magnitude < 0.5 then
		return nil, "Direccion"
	end
	for _, x in { o.Velocidad, o.Gravedad, o.Efectivo, o.Maximo, o.CaidaMinima } do
		if not Balistica.NumeroFinito(x) or x < 0 then
			return nil, "Parametros"
		end
	end
	if o.Velocidad <= 0 or o.Maximo <= 0 then
		return nil, "Parametros"
	end
	-- Sale un poco adelante y a la altura del pecho: no nace dentro de su
	-- propia raíz ni del suelo. Ese tramo se revisa contra el mundo: pegado a
	-- una puerta, la flecha no puede nacer del otro lado (el barrido ignora lo
	-- que ya contiene a la esfera al empezar).
	local pecho = c.Raiz.Position + Vector3.new(0, 1.2, 0)
	local adelanto = dir.Unit * 1.5
	local paramsSalida = RaycastParams.new()
	paramsSalida.FilterType = Enum.RaycastFilterType.Exclude
	paramsSalida.FilterDescendantsInstances = { c.Modelo }
	paramsSalida.RespectCanCollide = true
	if Workspace:Raycast(pecho, adelanto + dir.Unit * (o.Radio or balance.Radio), paramsSalida) then
		return nil, "Pared"
	end
	return pecho + adelanto, nil
end

-- Crea un proyectil ya validado.
local function crear(o: Opciones, origen: Vector3): number
	local c = o.Fuente
	contador += 1
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = false
	local excluir: { Instance } = { c.Modelo }
	params.FilterDescendantsInstances = excluir
	local p: Proyectil = {
		Id = contador,
		Fuente = c,
		Habilidad = o.Habilidad,
		Origen = origen,
		Pos = origen,
		Vel = o.Direccion.Unit * o.Velocidad,
		Gravedad = o.Gravedad,
		Recorrido = 0,
		Efectivo = o.Efectivo,
		Maximo = o.Maximo,
		CaidaMinima = o.CaidaMinima,
		Penetracion = math.max(0, math.floor(o.Penetracion or 0)),
		Golpeados = {},
		Impactos = 0,
		Nace = os.clock(),
		Radio = o.Radio or balance.Radio,
		Params = params,
		Excluir = excluir,
		AlImpactar = o.AlImpactar,
		AlTerminar = o.AlTerminar,
		SoloDetener = o.SoloDetener == true,
		Atravesar = o.Atravesar == true,
		Guiado = o.Guiado,
		Potencia = o.Potencia,
		UltimoRumbo = 0,
	}
	table.insert(vivos, p)
	porFuente[c] = (porFuente[c] or 0) + 1
	-- El visual no puede romper el disparo: si fallara acá, el error subiría
	-- hasta el que cobró y devolvería la munición con la flecha ya volando.
	local okVisual, err = pcall(function(): nil
		CombatManager.EmitirVisual(origen, "Proyectil", c.Modelo, o.Habilidad.Id, {
			Id = p.Id,
			Origen = origen,
			Velocidad = p.Vel,
			Gravedad = p.Gravedad,
			Vida = balance.VidaMaxima,
			Maximo = p.Maximo,
			Estilo = o.Estilo or "Flecha",
		})
		return nil
	end)
	if not okVisual then
		warn(`[Proyectiles] visual de {o.Habilidad.Id}: {err}`)
	end
	return p.Id
end

-- Lanza un grupo de proyectiles (un abanico) como una sola cosa: o salen
-- todos o no sale ninguno. Valida cada uno y el presupuesto para el grupo
-- entero ANTES de crear el primero, así nunca queda un disparo parcial.
-- Devuelve los ids, o nil y el motivo. No cobra nada.
function ProyectilesManager.LanzarGrupo(lista: { Opciones }): ({ number }?, string?)
	if #lista == 0 then
		return nil, "Vacio"
	end
	local c = lista[1].Fuente
	for _, o in lista do
		if o.Fuente ~= c then
			return nil, "Fuente"
		end
	end
	if not ProyectilesManager.HayLugar(c, #lista) then
		return nil, "Presupuesto"
	end
	local origenes: { Vector3 } = {}
	for i, o in lista do
		local origen, motivo = validar(o)
		if not origen then
			return nil, motivo
		end
		origenes[i] = origen
	end
	local ids: { number } = {}
	for i, o in lista do
		table.insert(ids, crear(o, origenes[i]))
	end
	return ids, nil
end

-- Lanza un proyectil. Devuelve su id, o nil y el motivo.
function ProyectilesManager.Lanzar(o: Opciones): (number?, string?)
	local ids, motivo = ProyectilesManager.LanzarGrupo({ o })
	return if ids then ids[1] else nil, motivo
end

-- Primera pieza colisionable del mundo entre `desde` y `desde + delta`.
-- Atraviesa (y recuerda) las no colisionables y las de combatientes: a esos
-- se les pega por geometría, no por pieza.
local function pared(p: Proyectil, desde: Vector3, delta: Vector3): RaycastResult?
	for _ = 1, MAX_ATRAVESADAS do
		local r = Workspace:Spherecast(desde, p.Radio, delta, p.Params)
		if not r then
			return nil
		end
		local pieza = r.Instance
		local modelo = pieza:FindFirstAncestorOfClass("Model")
		local esCombatiente = modelo ~= nil and CombatManager.Obtener(modelo) ~= nil
		local atravesable = p.Atravesar and pieza:GetAttribute("AtravesablePorFlechas") == true
		if pieza:IsA("BasePart") and pieza.CanCollide and not esCombatiente and not atravesable then
			return r
		end
		if #p.Excluir >= MAX_EXCLUIDOS then
			return r -- demasiadas cosas atravesadas: se trata como pared
		end
		table.insert(p.Excluir, if esCombatiente and modelo then modelo else pieza)
		p.Params.FilterDescendantsInstances = p.Excluir
	end
	-- Se agotaron los reintentos en un solo subpaso: una última consulta que
	-- solo mira lo colisionable, para no pasar una pared escondida detrás de
	-- follaje o zonas.
	local soloSolido = RaycastParams.new()
	soloSolido.FilterType = Enum.RaycastFilterType.Exclude
	soloSolido.FilterDescendantsInstances = p.Excluir
	soloSolido.RespectCanCollide = true
	local r = Workspace:Spherecast(desde, p.Radio, delta, soloSolido)
	if r then
		local modelo = r.Instance:FindFirstAncestorOfClass("Model")
		if not (modelo and CombatManager.Obtener(modelo)) then
			return r
		end
	end
	return nil
end

-- Enemigos cuyo eje pasa a menos de RADIO_PERSONAJE del segmento, ordenados
-- por la fracción del segmento donde se tocan.
local function tocados(p: Proyectil, a: Vector3, b: Vector3, candidatos: { Combatiente }): { { Id: any, S: number } }
	local lista: { { Id: any, S: number } } = {}
	for _, o in candidatos do
		if p.Golpeados[o] or not CombatManager.EstaVivo(o) then
			continue
		end
		local raiz = o.Raiz.Position
		local d, s = Balistica.DistanciaSegmentos(
			a,
			b,
			raiz - Vector3.new(0, EJE_ABAJO, 0),
			raiz + Vector3.new(0, EJE_ARRIBA, 0)
		)
		if d <= RADIO_PERSONAJE + p.Radio then
			table.insert(lista, { Id = o, S = s })
		end
	end
	table.sort(lista, function(x, y)
		return x.S < y.S
	end)
	return lista
end

-- Avanza un proyectil `dt` segundos. Devuelve el motivo si terminó.
local function avanzar(p: Proyectil, dt: number, ahora: number): string?
	if not CombatManager.EstaVivo(p.Fuente) then
		return "Fuente"
	end
	if ahora - p.Nace > balance.VidaMaxima then
		return "Vida"
	end
	local n = Balistica.Subpasos(dt, balance.Subpaso, balance.MaxSubpasos)
	if n == 0 then
		return nil
	end
	local h = dt / n
	-- Una sola consulta de candidatos por frame: los enemigos cerca del tramo
	-- entero que va a recorrer.
	local finFrame = Balistica.Posicion(p.Pos, p.Vel, p.Gravedad, dt)
	local centro = (p.Pos + finFrame) * 0.5
	local alcance = (finFrame - p.Pos).Magnitude * 0.5 + EJE_ABAJO + RADIO_PERSONAJE + p.Radio
	local candidatos = CombatManager.EnemigosEnRadio(p.Fuente, centro, alcance)
	if diagnostico then
		MedidorRendimiento.Sumar(medidor, "consultas", 1)
	end
	for _ = 1, n do
		-- Guiado: corrige el rumbo hacia el objetivo, de a poco (Giro °/s),
		-- mientras siga siendo elegible. Si deja de serlo, se pierde para
		-- siempre (no se re-adquiere otro).
		local guiado = p.Guiado
		if guiado then
			local o = guiado.Objetivo
			if CombatManager.PuedeImpactar(p.Fuente, o) then
				local hacia = o.Raiz.Position - p.Pos
				local adq = guiado.Adquisicion
				if not adq or hacia.Magnitude <= adq then
					p.Vel = Balistica.Girar(p.Vel, hacia, math.rad(guiado.Giro) * h)
				end
			else
				p.Guiado = nil
			end
		end
		local nuevaPos, nuevaVel = Balistica.Paso(p.Pos, p.Vel, p.Gravedad, h)
		local delta = nuevaPos - p.Pos
		local largo = delta.Magnitude
		-- Alcance máximo: recorta el último tramo.
		local resta = p.Maximo - p.Recorrido
		local corte = 1
		if largo > resta then
			corte = if largo > 0 then resta / largo else 0
		end
		local tramo = delta * corte
		local golpe = pared(p, p.Pos, tramo)
		local fraccionPared = if golpe then (golpe.Position - p.Pos).Magnitude / math.max(tramo.Magnitude, 1e-6) else 2
		-- Orden, pared, deduplicación y penetración: Balistica.ResolverToques
		-- (puro y probado). Acá solo se aplica cada golpe.
		local desde, largoTramo = p.Pos, tramo.Magnitude
		local fraccionActual = 0
		local function impactar(o: any): boolean
			local objetivo = o :: Combatiente
			local recorrido = p.Recorrido + largoTramo * fraccionActual
			local mult = Balistica.FactorDistancia(recorrido, p.Efectivo, p.Maximo, p.CaidaMinima)
			if p.SoloDetener then
				return CombatManager.PuedeImpactar(p.Fuente, objetivo)
			end
			if CombatManager.PuedeImpactar(p.Fuente, objetivo) then
				for _, fn in desvios do
					local okD, desviado = pcall(fn, p.Fuente, objetivo, p.Habilidad)
					if okD and desviado == true then
						return true -- frenado: el proyectil termina acá
					end
				end
			end
			if not CombatManager.ImpactoBalistico(p.Fuente, p.Habilidad, objetivo, mult, p.Potencia) then
				return false
			end
			local alImpactar = p.AlImpactar
			if alImpactar then
				local ok, err = pcall(function(): nil
					alImpactar(p, objetivo)
					return nil
				end)
				if not ok then
					warn(`[Proyectiles] AlImpactar de {p.Habilidad.Id}: {err}`)
				end
			end
			return true
		end
		local toques = tocados(p, desde, desde + tramo, candidatos)
		local impactos, fin = Balistica.ResolverToques(
			toques,
			fraccionPared,
			p.Golpeados,
			p.Impactos,
			p.Penetracion,
			function(o: any): boolean
				for _, t in toques do
					if t.Id == o then
						fraccionActual = t.S
					end
				end
				return impactar(o)
			end
		)
		p.Impactos = impactos
		if fin then
			p.Pos = desde + tramo * fin
			p.Recorrido += largoTramo * fin
			return "Objetivo"
		end
		if golpe then
			p.Recorrido += (golpe.Position - p.Pos).Magnitude
			p.Pos = golpe.Position
			return "Pared"
		end
		p.Pos = p.Pos + tramo
		p.Recorrido += tramo.Magnitude
		p.Vel = nuevaVel
		if corte < 1 or p.Recorrido >= p.Maximo - 1e-6 then
			return "Alcance"
		end
	end
	return nil
end

local function paso(dt: number)
	diagnostico = Workspace:GetAttribute(ATRIBUTO_DIAGNOSTICO) == true
	if #vivos == 0 then
		if diagnostico then
			local linea = MedidorRendimiento.Frame(medidor, os.clock())
			if linea then
				print(`[Proyectiles] diagnóstico: {linea}`)
			end
		end
		return
	end
	local ahora = os.clock()
	if diagnostico then
		MedidorRendimiento.Maximo(medidor, "activos", #vivos)
	end
	-- De atrás para adelante: terminar() mueve el último al hueco.
	for i = #vivos, 1, -1 do
		local p = vivos[i]
		local ok, motivo = pcall(avanzar, p, dt, ahora)
		-- Una flecha guiada cambia de rumbo: el cliente recibe la trayectoria
		-- autorizada cada `IntervaloRumbo` para dibujar lo mismo que simula el
		-- servidor, si queda cupo de red.
		local toca = ok and not motivo and p.Guiado and ahora - p.UltimoRumbo >= balance.IntervaloRumbo
		local enviar = toca and Balistica.GastarCupo(cupoRumbo, ahora, balance.RumbosPorSegundo, balance.RafagaRumbos)
		if diagnostico and toca then
			MedidorRendimiento.Sumar(medidor, if enviar then "trayectorias" else "trayectorias_recortadas", 1)
		end
		if enviar then
			p.UltimoRumbo = ahora
			pcall(function(): nil
				CombatManager.EmitirVisual(p.Pos, "ProyectilRumbo", p.Fuente.Modelo, p.Habilidad.Id, {
					Id = p.Id,
					Pos = p.Pos,
					Velocidad = p.Vel,
					Gravedad = p.Gravedad,
				})
				return nil
			end)
		end
		if not ok then
			warn(`[Proyectiles] {p.Habilidad.Id}: {motivo}`)
			terminar(p, i, "Error")
		elseif motivo then
			terminar(p, i, motivo)
		end
	end
	if diagnostico then
		local fin = os.clock()
		MedidorRendimiento.Sumar(medidor, "cpu_balistica_s", fin - ahora)
		local linea = MedidorRendimiento.Frame(medidor, fin)
		if linea then
			print(`[Proyectiles] diagnóstico: {linea}`)
		end
	end
end

-- Termina todos los proyectiles de un tirador (desconexión, cambio de clase).
function ProyectilesManager.TerminarDe(c: Combatiente)
	for i = #vivos, 1, -1 do
		if vivos[i].Fuente == c then
			terminar(vivos[i], i, "Limpieza")
		end
	end
end

function ProyectilesManager.Init()
	assert(not iniciado, "ProyectilesManager.Init() se llamó dos veces")
	iniciado = true
	RunService.Heartbeat:Connect(paso)
	-- Por jugador, no por combatiente: CombatManager ya lo quitó en su propio
	-- PlayerRemoving (conectado antes), así que `DeJugador` daría nil.
	Players.PlayerRemoving:Connect(function(player: Player)
		for i = #vivos, 1, -1 do
			if vivos[i].Fuente.Player == player then
				terminar(vivos[i], i, "Limpieza")
			end
		end
	end)
end

return ProyectilesManager
