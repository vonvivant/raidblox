--!nonstrict
-- (--!nonstrict a propósito: es una herramienta de QA fuera de src/, que toca
-- tablas internas de los sistemas sin sus tipos; el juego sigue en --!strict.)
-- QA de Studio del Paladín (solo en el place que arma tools/qa-studio; nunca en
-- default.project.json). Corre en modo Play lanzado por StudioTestService desde
-- el plugin de QA: lee los argumentos con GetTestArgs y devuelve el informe
-- con EndTest. En una partida normal de Studio (sin argumentos) no hace nada.
--
-- Usa el juego real: CombatManager, PaladinManager, DataManager y
-- Resurrecciones tal como los arrancó Main.server. El cliente de QA
-- (QAPaladinCliente) usa los remotes reales del jugador.
--
-- Cada línea del informe sale también por el log como
--   [QA] CASO|<id>|<estado>|<detalle>
-- para que el informe sobreviva aunque EndTest falle.

local HttpService = game:GetService("HttpService")
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Stats = game:GetService("Stats")
local StudioTestService = game:GetService("StudioTestService")

if not RunService:IsStudio() then
	return
end
local okArgs, args = pcall(function()
	return StudioTestService:GetTestArgs()
end)
if not okArgs or typeof(args) ~= "table" or args.Suite ~= "Paladin" then
	return
end

local Systems = ServerScriptService:WaitForChild("Systems")
local CombatManager = require(Systems.Combate.CombatManager)
local DataManager = require(Systems.DataManager)
local Resurrecciones = require(Systems.Combate.Resurrecciones)
local Estadisticas = require(Systems.Combate.Estadisticas)
local Configs = ReplicatedStorage:WaitForChild("Configs")
local ClassConfig = require(Configs.ClassConfig)
local PaladinConfig = require(Configs.PaladinConfig)

local B = PaladinConfig.Balance
local CLASE = PaladinConfig.ClaseId

------------------------------------------------------------------------
-- Informe
------------------------------------------------------------------------

local casos = {}
local errores = {}
local T0 = os.clock()

local function caso(id: string, estado: string, detalle: string)
	table.insert(casos, { Id = id, Estado = estado, Detalle = detalle })
	print(`[QA] CASO|{id}|{estado}|{detalle}`)
end

local function comprobar(id: string, cond: boolean, detalle: string)
	caso(id, if cond then "APROBADO" else "FALLA", detalle)
	return cond
end

LogService.MessageOut:Connect(function(msg, tipo)
	if tipo == Enum.MessageType.MessageError and #errores < 40 then
		-- Los errores propios de la QA también cuentan: no se filtran.
		table.insert(errores, string.sub(msg, 1, 300))
	end
end)

------------------------------------------------------------------------
-- Canal con el cliente de QA
------------------------------------------------------------------------

local orden = Instance.new("RemoteEvent")
orden.Name = "QAOrden"
orden.Parent = ReplicatedStorage
local respuesta = Instance.new("RemoteEvent")
respuesta.Name = "QARespuesta"
respuesta.Parent = ReplicatedStorage

local pendientes = {}
local siguiente = 0
respuesta.OnServerEvent:Connect(function(_p, id, datos)
	if typeof(id) == "number" and pendientes[id] then
		pendientes[id] = { Listo = true, Datos = datos }
	end
end)

local jugador: Player

local function cliente(accion: string, ...): any
	siguiente += 1
	local id = siguiente
	pendientes[id] = { Listo = false }
	orden:FireClient(jugador, id, accion, ...)
	local t = os.clock()
	while not pendientes[id].Listo and os.clock() - t < 15 do
		task.wait(0.05)
	end
	local r = pendientes[id]
	pendientes[id] = nil
	if not r.Listo then
		return { Error = "sin respuesta del cliente" }
	end
	return r.Datos
end

------------------------------------------------------------------------
-- Utilidades
------------------------------------------------------------------------

local function c(): any
	return CombatManager.DeJugador(jugador)
end

local function esperarCombatiente(segundos: number): any
	local t = os.clock()
	while os.clock() - t < segundos do
		local x = c()
		if x and CombatManager.EstaVivo(x) and x.Modelo == jugador.Character then
			return x
		end
		task.wait(0.1)
	end
	return nil
end

local function fe(): number
	local n = jugador:GetAttribute("FeCargas")
	return if typeof(n) == "number" then n else -1
end

local function efectos(x: any): string
	local e = x and x.Modelo:GetAttribute("Efectos")
	return if typeof(e) == "string" then e else ""
end

local function nombresEfectos(x: any): { [string]: boolean }
	local s = {}
	for parte in string.gmatch(efectos(x), "[^;]+") do
		local nombre = string.match(parte, "^([^|]+)")
		if nombre then
			s[nombre] = true
		end
	end
	return s
end

local function listaEfectos(x: any): string
	local l = {}
	for n in nombresEfectos(x) do
		table.insert(l, n)
	end
	table.sort(l)
	return table.concat(l, ", ")
end

local function curarTodo(x: any)
	if x and CombatManager.EstaVivo(x) then
		x.Humanoid.Health = x.Humanoid.MaxHealth
		CombatManager.FijarRecurso(x, 1)
	end
end

local function listoParaLanzar(x: any)
	x.BloqueoHasta = 0
	CombatManager.ReiniciarCooldowns(x, function()
		return true
	end)
	local t = os.clock()
	while x.Casteo and os.clock() - t < 8 do
		task.wait(0.1)
	end
end

local indicePorId = {}
local habPorId = {}
for i, h in ClassConfig.Clases[CLASE].Habilidades do
	indicePorId[h.Id] = i
	habPorId[h.Id] = h
end

-- Otra clase cualquiera (no elemental) para los cambios de clase.
local OTRA = nil
for id, def in ClassConfig.Clases do
	if id ~= CLASE and id ~= "SinClase" and not def.Elemental and not OTRA then
		OTRA = id
	end
end

------------------------------------------------------------------------
-- Muñeco enemigo (combatiente real del motor, sin IA)
------------------------------------------------------------------------

local function crearMunieco(nombre: string, delante: number): any
	local x = c()
	local modelo = Instance.new("Model")
	modelo.Name = nombre
	local raiz = Instance.new("Part")
	raiz.Name = "HumanoidRootPart"
	raiz.Size = Vector3.new(2, 2, 1)
	raiz.Anchored = true
	raiz.CanCollide = false
	raiz.CFrame = x.Raiz.CFrame * CFrame.new(0, 0, -delante)
	raiz.Parent = modelo
	local cabeza = Instance.new("Part")
	cabeza.Name = "Head"
	cabeza.Size = Vector3.new(1, 1, 1)
	cabeza.Anchored = true
	cabeza.CanCollide = false
	cabeza.CFrame = raiz.CFrame * CFrame.new(0, 1.5, 0)
	cabeza.Parent = modelo
	local hum = Instance.new("Humanoid")
	hum.Parent = modelo
	modelo.PrimaryPart = raiz
	modelo.Parent = workspace
	return CombatManager.RegistrarNpc(modelo, nombre, 10, Estadisticas.DeEnemigo(1000000, 20, 0))
end

local munieco: any = nil
local baseGolpe = 0

-- Golpe de prueba: 100 de daño físico ya calculado desde el muñeco.
-- Devuelve la vida que perdió el jugador (lo absorbido no cuenta).
local function esperar(cond: () -> boolean, segundos: number): boolean
	local t = os.clock()
	while os.clock() - t < segundos do
		if cond() then
			return true
		end
		task.wait(0.1)
	end
	return cond()
end

local function golpe(cantidad: number, escuela: string?): number
	local x = c()
	if not x or not munieco or not CombatManager.EstaVivo(x) then
		return -1
	end
	local antes = x.Humanoid.Health
	CombatManager.DanioDirecto(munieco, x, cantidad, (escuela or "Fisico") :: any, false)
	return antes - x.Humanoid.Health
end

-- Espera a que el personaje deje de moverse (recién aparecido cae unos
-- studs: castear en el aire cancela por movimiento) y pone el muñeco
-- delante, en la misma instancia y al alcance.
local function asentar(x: any)
	local t = os.clock()
	local quieto: number? = nil
	while os.clock() - t < 6 do
		if x.Raiz.AssemblyLinearVelocity.Magnitude < 0.5 then
			quieto = quieto or os.clock()
			if os.clock() - (quieto :: number) > 0.4 then
				break
			end
		else
			quieto = nil
		end
		task.wait(0.05)
	end
	if munieco then
		munieco.Modelo:PivotTo(x.Raiz.CFrame * CFrame.new(0, 0, -6) * CFrame.Angles(0, math.pi, 0))
	end
end

-- Motivos de rechazo que recibió el cliente (Notificacion de error).
local function avisos(): string
	local r = cliente("Avisos")
	if typeof(r) == "table" and typeof(r.Lista) == "table" then
		return table.concat(r.Lista, " / ")
	end
	return ""
end

-- Aislamiento entre habilidades: morir y reaparecer borra todo lo del
-- Paladín (olvidar) y reinicia la Fe. Las recargas largas persisten.
local function reiniciar(): boolean
	local x = c()
	if x and CombatManager.EstaVivo(x) then
		x.Humanoid.Health = 0
	end
	esperar(function()
		return Resurrecciones.EstaCaido(jugador)
	end, 5)
	local t = os.clock()
	while os.clock() - t < 40 do
		local y = c()
		if
			y
			and CombatManager.EstaVivo(y)
			and not Resurrecciones.EstaCaido(jugador)
			and y.Modelo == jugador.Character
		then
			break
		end
		if Resurrecciones.EstaCaido(jugador) then
			Resurrecciones.Coordinador():Voluntaria(jugador)
		end
		task.wait(0.5)
	end
	local y = esperarCombatiente(10)
	if y then
		local t0 = os.clock()
		local hum = y.Humanoid
		local con = hum.HealthChanged:Connect(function(v)
			if v < hum.MaxHealth * 0.99 then
				print(
					`[QA] DIAG|vida {math.floor(v)} a los {string.format("%.2f", os.clock() - t0)} s del reinicio, posición {tostring(
						y.Raiz.Position
					)}, velocidad {math.floor(y.Raiz.AssemblyLinearVelocity.Magnitude)}`
				)
			end
		end)
		print(
			`[QA] DIAG|reapareció en {tostring(y.Raiz.Position)}, vida {math.floor(hum.Health)}/{math.floor(
				hum.MaxHealth
			)}`
		)
		asentar(y)
		print(
			`[QA] DIAG|tras asentar ({string.format("%.2f", os.clock() - t0)} s): vivo {tostring(
				CombatManager.EstaVivo(y)
			)}, posición {tostring(y.Raiz.Position)}`
		)
		curarTodo(y)
		avisos()
		task.delay(8, function()
			con:Disconnect()
		end)
	end
	return y ~= nil and CombatManager.EstaVivo(y)
end

local function llenarFe(objetivo: number): number
	local t = os.clock()
	while fe() < objetivo and os.clock() - t < 20 do
		golpe(5)
		curarTodo(c())
		task.wait(0.8)
	end
	if fe() < objetivo then
		local x = c()
		print(
			`[QA] DIAG|Fe no sube: hostil {tostring(x and munieco and CombatManager.PuedeAtacarA(munieco, x))}, misma instancia {tostring(
				x and munieco and CombatManager.MismaInstancia(munieco, x)
			)}, instancias {tostring(x and CombatManager.InstanciaDe(x))}/{tostring(
				munieco and CombatManager.InstanciaDe(munieco)
			)}, distancia {x and munieco and math.floor((x.Raiz.Position - munieco.Raiz.Position).Magnitude)}`
		)
	end
	return fe()
end

local function elegir(clase: string): any
	local r = cliente("ElegirClase", clase)
	esperar(function()
		local d = DataManager.GetData(jugador)
		return d ~= nil and d.Clase == clase and c() ~= nil
	end, 5)
	return r
end

------------------------------------------------------------------------
-- Escenarios
------------------------------------------------------------------------

local function arranque()
	comprobar(
		"ARR-01",
		not Players.CharacterAutoLoads,
		"CharacterAutoLoads apagado (solo Resurrecciones carga personajes)"
	)
	comprobar("ARR-02", Resurrecciones.Activo(), `Resurrecciones activo, estado {Resurrecciones.Estado()}`)
	local x = esperarCombatiente(30)
	comprobar("ARR-03", x ~= nil, "Primera aparición: personaje cargado por el coordinador, con combatiente vivo")
	comprobar(
		"ARR-04",
		#ClassConfig.Clases[CLASE].Habilidades == 30,
		`Catálogo: {#ClassConfig.Clases[CLASE].Habilidades} habilidades`
	)
	local cats = { 0, 0, 0, 0 }
	for _, h in ClassConfig.Clases[CLASE].Habilidades do
		local cat = h.Categoria or 0
		if cats[cat] then
			cats[cat] += 1
		end
	end
	comprobar(
		"ARR-05",
		cats[1] == 8 and cats[2] == 8 and cats[3] == 8 and cats[4] == 6,
		`Reparto {cats[1]}/{cats[2]}/{cats[3]}/{cats[4]}`
	)
end

local function claseYEscudo()
	local d = DataManager.GetData(jugador)
	local antes = d and d.Clase
	local r = elegir(CLASE)
	d = DataManager.GetData(jugador)
	comprobar(
		"CLS-01",
		d ~= nil and d.Clase == CLASE,
		`ElegirClase por el remote real: {tostring(antes)} → {d and d.Clase} (respuesta {HttpService:JSONEncode(r)})`
	)
	-- Regalo del Escudo de Roble, una vez por cuenta.
	local function contar(): number
		local n = 0
		local dd = DataManager.GetData(jugador)
		if dd then
			for _, it in dd.Inventario.Slots do
				if it.ItemId == B.EscudoInicial then
					n += it.Cantidad
				end
			end
			local s = dd.Equipamiento.ArmaSecundaria
			if s and s.ItemId == B.EscudoInicial then
				n += 1
			end
		end
		return n
	end
	esperar(function()
		return contar() > 0
	end, 5)
	local n1 = contar()
	d = DataManager.GetData(jugador)
	comprobar(
		"ESC-01",
		n1 == 1 and d ~= nil and d.RegalosClase ~= nil and d.RegalosClase[B.EscudoInicial] == true,
		`Escudo de Roble regalado: {n1}, marca de regalo {tostring(
			d and d.RegalosClase and d.RegalosClase[B.EscudoInicial]
		)}`
	)
	local equipado = d and d.Equipamiento.ArmaSecundaria
	comprobar(
		"ESC-02",
		equipado ~= nil and equipado.ItemId == B.EscudoInicial,
		`Equipado en ArmaSecundaria: {equipado and equipado.ItemId or "nada"}`
	)
	-- Cambiar de clase y volver: no hay segundo regalo.
	if OTRA then
		elegir(OTRA)
		elegir(CLASE)
		task.wait(1)
		comprobar("ESC-03", contar() == 1, `Volver a elegir Paladín no regala otro escudo (total {contar()})`)
	end
end

local function pruebasFe()
	local x = c()
	curarTodo(x)
	comprobar("FE-01", fe() == 0, `Fe inicial tras elegir la clase: {fe()}`)
	-- Un golpe real del muñeco (lejos del golpe base: intervalo de 0,75 s).
	task.wait(1)
	local perdio = golpe(10)
	task.wait(0.2)
	comprobar("FE-02", fe() == 1, `Golpe hostil real (perdió {perdio} de vida) → Fe {fe()}`)
	-- Dos golpes dentro de 0,75 s: solo cuenta uno.
	golpe(10)
	task.wait(0.2)
	comprobar("FE-03", fe() == 1, `Segundo golpe a 0,2 s: Fe sigue en {fe()} (intervalo 0,75 s)`)
	-- Ventana deslizante de 6 s: como mucho 4. Se arranca de 0 (el cambio de
	-- clase vacía la Fe y la ventana) y se golpea cada 0,8 s durante 5,2 s.
	if OTRA then
		elegir(OTRA)
		elegir(CLASE)
		asentar(x)
	end
	task.wait(1)
	local t = os.clock() - 0.8
	while os.clock() - t < 5 do
		task.wait(0.8)
		golpe(5)
		curarTodo(x)
	end
	local f6 = fe()
	comprobar("FE-04", f6 == 4, `Desde 0, golpes cada 0,8 s durante 5,2 s: Fe {f6} (máximo 4 por ventana de 6 s)`)
	-- Tope 5.
	local fin = llenarFe(5)
	for _ = 1, 4 do
		task.wait(0.8)
		golpe(5)
		curarTodo(x)
	end
	comprobar("FE-05", fe() == 5 and fin == 5, `Tope absoluto: Fe {fe()} tras seguir recibiendo golpes`)
	-- La UI del cliente: cinco segmentos, los encendidos igual al servidor.
	task.wait(0.5)
	local ui = cliente("UI")
	comprobar(
		"FE-06",
		typeof(ui) == "table" and ui.Visible == true and ui.Segmentos == B.MaxFe and ui.Encendidos == fe(),
		`UI: visible {tostring(ui.Visible)}, segmentos {tostring(ui.Segmentos)}, encendidos {tostring(ui.Encendidos)}, servidor {fe()}`
	)
	-- El cliente no puede fabricar Fe: el atributo que se cambie del lado del
	-- cliente no replica.
	local falso = cliente("FalsificarFe", 5)
	task.wait(0.5)
	comprobar(
		"FE-07",
		fe() == 5 and typeof(falso) == "table",
		`El cliente puso FeCargas=99 en su copia; el servidor sigue en {fe()} (cliente leía {tostring(falso.Leido)})`
	)
end

-- Una habilidad, aislada: reinicio (muerte y reaparición), rechazo sin Fe,
-- rechazo sin maná, activación por el remote real, efecto medido, repetición
-- en recarga y cambio de clase.
local PERSISTEN = { ["Corazón de Mártir"] = true } -- lo recibido queda (diseño)
local function persisteRecibido(nombre: string): boolean
	return PERSISTEN[nombre] == true
		or string.match(nombre, "^Escudo sagrado") ~= nil
		or string.match(nombre, "^Protección") ~= nil
end

local function habilidad(id: string)
	local hab = habPorId[id]
	local ficha = B.Fichas[id]
	local entrada = PaladinConfig.Entradas[id]
	local indice = indicePorId[id]
	if not reiniciar() then
		caso(id .. "-A", "FALLA", "no se pudo reiniciar el personaje")
		return
	end
	local x = c()
	listoParaLanzar(x)

	-- B1: Fe insuficiente (0 tras reaparecer).
	if ficha.Fe > 0 then
		local manaAntes = x.Mana
		CombatManager.IntentarPorId(jugador, id)
		task.wait(0.3 + (ficha.Casteo or 0))
		local av = avisos()
		comprobar(
			id .. "-B-Fe",
			fe() == 0 and not CombatManager.EnRecarga(jugador, id) and x.Mana >= manaAntes - 0.01,
			`Fe 0 < {ficha.Fe}: rechazo sin recarga ni maná · aviso «{av}»`
		)
	end

	-- B2: maná insuficiente.
	listoParaLanzar(x)
	llenarFe(ficha.Fe)
	if (ficha.Mana or 0) > 0 then
		CombatManager.FijarRecurso(x, 0)
		local feAntes = fe()
		CombatManager.IntentarPorId(jugador, id)
		task.wait(0.3 + (ficha.Casteo or 0))
		local av = avisos()
		comprobar(
			id .. "-B-Mana",
			not CombatManager.EnRecarga(jugador, id) and fe() == feAntes,
			`Maná 0 (cuesta {ficha.Mana}): rechazo sin recarga; Fe {feAntes}→{fe()} · aviso «{av}»`
		)
		CombatManager.FijarRecurso(x, 1)
	end

	-- Preparación específica.
	if id == "PALADIN_007" then
		table.insert(
			x.Buffs,
			{ Fuente = "QA_Debil", Stat = "Defensa", Porcentaje = -30, Hasta = CombatManager.Ahora() + 60 }
		)
		CombatManager.PublicarEfectos(x)
	end

	-- A: activación por el remote real del cliente, sin regeneración.
	listoParaLanzar(x)
	local feAntes = llenarFe(ficha.Fe)
	curarTodo(x)
	avisos()
	local manaAntes = x.Mana
	local manaMin = x.Mana
	local vigia = RunService.Heartbeat:Connect(function()
		local y = c()
		if y == x and x.Mana < manaMin then
			manaMin = x.Mana
		end
	end)
	local vidaMaxAntes = x.Humanoid.MaxHealth
	local efAntes = listaEfectos(x)
	local objetivo = if hab.Objetivo == "Enemigo" and munieco then munieco.Modelo else nil
	print(
		`[QA] DIAG|{id} antes de usar: vivo {tostring(CombatManager.EstaVivo(x))}, mismo combatiente {tostring(c() == x)}, modelo actual {tostring(
			x.Modelo == jugador.Character
		)}, estado {tostring(x.Estado)}, caído {tostring(Resurrecciones.EstaCaido(jugador))}, maná {math.floor(
			x.Mana
		)}`
	)
	local r = cliente("Usar", indice, objetivo)
	task.wait(0.4 + (ficha.Casteo or 0))
	esperar(function()
		return x.Casteo == nil
	end, 6)
	task.wait(0.2)
	vigia:Disconnect()
	local cobroMana = manaAntes - manaMin
	local enRecarga = CombatManager.EnRecarga(jugador, id)
	local feDespues = fe()
	local efDespues = listaEfectos(x)
	local cambioVida = x.Humanoid.MaxHealth - vidaMaxAntes
	local av = avisos()
	local detalle =
		`{hab.Nombre} [{entrada.Handler}] maná −{math.floor(cobroMana + 0.5)} (ficha {ficha.Mana}), Fe {feAntes}→{feDespues} (ficha {ficha.Fe}), recarga {tostring(
			enRecarga
		)}, efectos [{efAntes}]→[{efDespues}], vida máx {if cambioVida >= 0 then "+" else ""}{math.floor(
			cambioVida
		)}`
	if av ~= "" then
		detalle ..= ` · aviso «{av}»`
	end
	if r and r.Error then
		detalle ..= ` · cliente: {r.Error}`
	end

	if enRecarga and munieco then
		local escuela = if ficha.Escudo and ficha.Escudo.Escuela then ficha.Escudo.Escuela else "Fisico"
		curarTodo(x)
		local perdio = golpe(100, escuela)
		detalle ..= ` · golpe de 100 {escuela} → perdió {math.floor(perdio + 0.5)} (base {math.floor(
			baseGolpe + 0.5
		)})`
		if hab.Objetivo == "Enemigo" then
			detalle ..= ` · muñeco provocado por {if munieco.ProvocadoPor == x
				then "el Paladín"
				else tostring(munieco.ProvocadoPor and munieco.ProvocadoPor.Nombre)}, vida del muñeco {math.floor(
				munieco.Humanoid.Health
			)}/{math.floor(munieco.Humanoid.MaxHealth)}`
		end
		if id == "PALADIN_007" then
			local queda = false
			for _, b in x.Buffs do
				if b.Fuente == "QA_Debil" then
					queda = true
				end
			end
			detalle ..= ` · debilitamiento de prueba {if queda then "SIGUE" else "quitado"}`
		end
	end

	if enRecarga then
		local cobroOk = math.abs(cobroMana - (ficha.Mana or 0)) <= 1 and (feAntes - feDespues) >= ficha.Fe
		caso(id .. "-A", if cobroOk then "APROBADO" else "FALLA", detalle)
	elseif math.abs(cobroMana) <= 1 and feDespues == feAntes and av ~= "" then
		caso(id .. "-C", "APROBADO", `Rechazo con motivo y sin cobro. {detalle}`)
		caso(id .. "-A", "PENDIENTE", "Necesita otro jugador u otro escenario (ver el motivo en el caso C)")
	else
		caso(id .. "-A", "FALLA", `No se lanzó o cobró sin efecto. {detalle}`)
	end

	-- Topes de escudo: segunda aplicación.
	if enRecarga and entrada.Handler == "PA_Escudo" and ficha.Escudo then
		listoParaLanzar(x)
		llenarFe(ficha.Fe)
		curarTodo(x)
		CombatManager.IntentarPorId(jugador, id)
		task.wait(0.5 + (ficha.Casteo or 0))
		CombatManager.IntentarPorId(jugador, id)
		task.wait(0.5 + (ficha.Casteo or 0))
		local total = 0
		for nombre in nombresEfectos(x) do
			local n = string.match(nombre, "^Escudo sagrado (%d+)")
			if n then
				total = tonumber(n) or 0
			end
		end
		comprobar(
			id .. "-Tope",
			total > 0 and total <= (ficha.Escudo.Max or math.huge),
			`Renovar el escudo: {total} (tope {tostring(ficha.Escudo.Max)})`
		)
	end

	-- Prevención letal (Corazón de Mártir sobre sí mismo).
	if enRecarga and entrada.Handler == "PA_Prevencion" then
		local vivo1 = golpe(1e6) >= 0 and CombatManager.EstaVivo(x)
		local sigue = nombresEfectos(x)["Corazón de Mártir"] == true
		comprobar(
			id .. "-Letal",
			vivo1 and not sigue,
			`Golpe letal común: sobrevive {tostring(vivo1)}, protección consumida {tostring(not sigue)}`
		)
		golpe(1e6)
		comprobar(
			id .. "-Letal2",
			not CombatManager.EstaVivo(x),
			"Segundo golpe letal: la protección no se usa dos veces"
		)
		-- Daño inevitable: no lo para.
		reiniciar()
		local y = c()
		listoParaLanzar(y)
		llenarFe(ficha.Fe)
		CombatManager.IntentarPorId(jugador, id)
		task.wait(0.5)
		munieco.Modelo:SetAttribute(B.AtributoInevitable, true)
		golpe(1e6)
		munieco.Modelo:SetAttribute(B.AtributoInevitable, nil)
		comprobar(
			id .. "-Inevitable",
			not CombatManager.EstaVivo(y),
			"DanioInevitable letal: la protección no lo evita"
		)
		return
	end

	-- D: repetición inmediata (recarga).
	if enRecarga then
		-- Con el mínimo observado: la regeneración sube el maná mientras se
		-- espera y no es un cobro.
		local m = x.Mana
		local minimo = x.Mana
		local vigia = RunService.Heartbeat:Connect(function()
			if x.Mana < minimo then
				minimo = x.Mana
			end
		end)
		local f = fe()
		CombatManager.IntentarPorId(jugador, id)
		task.wait(0.3)
		vigia:Disconnect()
		comprobar(
			id .. "-D-Rep",
			minimo >= m - 1 and fe() == f and CombatManager.EnRecarga(jugador, id),
			`Repetir en recarga: rechazo sin cobro (maná {math.floor(m)}, mínimo {math.floor(minimo)})`
		)
	end

	-- D: cambio de clase. La Fe vuelve a 0; lo que el Paladín sostiene
	-- (zonas, vínculos, cúpula, avatar, bloqueo) se corta; lo que quedó
	-- aplicado como protección recibida dura su tiempo (diseño documentado).
	if OTRA and enRecarga then
		local antes = listaEfectos(x)
		elegir(OTRA)
		local feOtra = fe()
		task.wait(0.3)
		local y = c()
		local noPermitidos, recibidos = {}, {}
		for n in nombresEfectos(y) do
			if persisteRecibido(n) then
				table.insert(recibidos, n)
			else
				table.insert(noPermitidos, n)
			end
		end
		elegir(CLASE)
		comprobar(
			id .. "-D-Clase",
			feOtra == 0 and fe() == 0 and #noPermitidos == 0,
			`Cambio de clase: Fe {feOtra}/{fe()}; antes [{antes}]; con la otra clase quedan recibidos [{table.concat(
				recibidos,
				", "
			)}] y no permitidos [{table.concat(noPermitidos, ", ")}]`
		)
	end
end

local function muerteYReaparicion()
	local x = c()
	llenarFe(3)
	local feAntes = fe()
	local personajeAntes = jugador.Character
	x.Humanoid.Health = 0
	local caido = esperar(function()
		return Resurrecciones.EstaCaido(jugador)
	end, 5)
	comprobar("VID-01", caido, "Muerte por daño: queda caído en el coordinador")
	local vida = Resurrecciones.Coordinador():De(jugador)
	local ventana = if vida then vida.Vence - vida.Muerte else -1
	comprobar(
		"VID-00",
		vida ~= nil and vida.Revivible == true and math.abs(ventana - 120) < 1,
		`Política fuera de la Guerra: revivible {tostring(vida and vida.Revivible)}, ventana {math.floor(ventana + 0.5)} s, reaparecer desde {vida and math.floor(
			vida.Voluntaria - vida.Muerte + 0.5
		)} s, equipo {tostring(jugador.Team)}`
	)
	comprobar("VID-02", fe() == 0, `La Fe se reinicia al morir ({feAntes} → {fe()})`)
	local v0 = Resurrecciones.Coordinador():De(jugador)
	local estado0 = v0 and `{v0.Estado}, muerte hace {string.format("%.1f", CombatManager.Ahora() - v0.Muerte)} s`
		or "sin registro"
	local antes5, motivo = Resurrecciones.Coordinador():Voluntaria(jugador)
	comprobar("VID-03", not antes5, `Reaparecer enseguida: rechazado ({tostring(motivo)}); estado {estado0}`)
	task.wait(5.5)
	local ok, m2 = Resurrecciones.Coordinador():Voluntaria(jugador)
	comprobar("VID-04", ok == true, `Reaparecer ahora a los 5,5 s: {tostring(ok)} {tostring(m2 or "")}`)
	local y = esperarCombatiente(30)
	comprobar(
		"VID-05",
		y ~= nil and jugador.Character ~= personajeAntes and not Resurrecciones.EstaCaido(jugador),
		"Personaje nuevo, vivo, con combatiente; ya no figura caído"
	)
	local cuantos = 0
	for _, m in workspace:GetChildren() do
		if m:IsA("Model") and m.Name == jugador.Name then
			cuantos += 1
		end
	end
	comprobar("VID-06", cuantos == 1, `Un solo personaje del jugador en el mundo ({cuantos})`)
	local otraVez, m3 = Resurrecciones.Coordinador():Voluntaria(jugador)
	comprobar("VID-07", not otraVez, `Reaparecer estando vivo: rechazado ({tostring(m3)})`)
end

local function muerteEnCasteo()
	-- Una habilidad con casteo: morir en el medio no cobra la Fe ni deja la
	-- habilidad en recarga.
	local id = "PALADIN_020"
	reiniciar()
	local x = c()
	listoParaLanzar(x)
	llenarFe(B.Fichas[id].Fe)
	local f0 = fe()
	CombatManager.IntentarPorId(jugador, id)
	task.wait(0.2)
	local casteando = x.Casteo ~= nil
	x.Humanoid.Health = 0
	task.wait(0.5)
	comprobar(
		"VID-08",
		casteando and not CombatManager.EnRecarga(jugador, id),
		`{id} con casteo {B.Fichas[id].Casteo} s: casteando {tostring(casteando)}, muere → recarga {tostring(
			CombatManager.EnRecarga(jugador, id)
		)}, Fe {f0}→{fe()}`
	)
	task.wait(5.5)
	Resurrecciones.Coordinador():Voluntaria(jugador)
	esperarCombatiente(30)
end

local function simulador()
	local dbg = game:GetService("ServerStorage"):FindFirstChild("RaidBloxDebug")
	if not dbg then
		caso("SIM-00", "FALLA", "No existe ServerStorage.RaidBloxDebug")
		return
	end
	local r = dbg:Invoke("Carga", "Concurrentes")
	comprobar(
		"SIM-01",
		typeof(r) == "table" and r.Primera == true and r.Segunda == false and r.Voluntaria == false,
		`Concurrentes: 1º {tostring(r and r.Primera)}, 2º {tostring(r and r.Segunda)} ({tostring(
			r and r.SegundaMotivo
		)}), voluntaria {tostring(r and r.Voluntaria)} ({tostring(r and r.VoluntariaMotivo)})`
	)
	local y = esperarCombatiente(40)
	local maxSim = dbg:Invoke("Carga", "Informe")
	comprobar(
		"SIM-02",
		y ~= nil and maxSim == 1,
		`Tras la carga retrasada 10 s: vivo {tostring(y ~= nil)}, máximo de cargas físicas simultáneas {tostring(
			maxSim
		)}`
	)
	local d = dbg:Invoke("Carga", "Diagnostico")
	caso(
		"SIM-03",
		"OBSERVADO",
		`Diagnóstico: estado {tostring(d and d.Estado)}, incidente {tostring(d and d.Incidente)}, métricas {HttpService:JSONEncode(
			d and d.Metricas or {}
		)}`
	)
	dbg:Invoke("Carga", "Apagar")
end

local function estres()
	local x = c()
	local memAntes = Stats:GetTotalMemoryUsageMb()
	local errAntes = #errores
	local id = "PALADIN_001"
	local lanzados = 0
	avisos()
	for _ = 1, 50 do
		x = c()
		if not x then
			break
		end
		listoParaLanzar(x)
		curarTodo(x)
		CombatManager.IntentarPorId(jugador, id)
		if CombatManager.EnRecarga(jugador, id) then
			lanzados += 1
		end
		task.wait(0.05)
	end
	comprobar(
		"RND-01",
		lanzados == 50 and #errores == errAntes,
		`50 usos seguidos de {id}: {lanzados} lanzados, errores nuevos {#errores - errAntes}`
	)
	local ciclos = 0
	local rechazos = {}
	for _ = 1, 20 do
		if OTRA then
			-- Con pausa: ElegirClase tiene límite de frecuencia (RATE_LIMITED es la
			-- protección del puente, no una falla).
			local r1 = elegir(OTRA)
			task.wait(0.6)
			local r2 = elegir(CLASE)
			task.wait(0.6)
			for _, r in { r1, r2 } do
				if typeof(r) == "table" and r.Success == false then
					table.insert(rechazos, tostring(r.Error or r.Codigo or HttpService:JSONEncode(r)))
				end
			end
			if DataManager.GetData(jugador).Clase == CLASE then
				ciclos += 1
			end
		end
	end
	x = c()
	comprobar(
		"RND-02",
		ciclos == 20 and fe() == 0 and listaEfectos(x) == "" and #errores == errAntes,
		`20 cambios de clase ida y vuelta: {ciclos}; Fe {fe()}; efectos [{listaEfectos(x)}]; errores nuevos {#errores - errAntes}; rechazos [{table.concat(
			rechazos,
			", "
		)}]`
	)
	task.wait(2)
	local memDespues = Stats:GetTotalMemoryUsageMb()
	caso(
		"RND-03",
		"OBSERVADO",
		`Memoria total del proceso de Studio {math.floor(memAntes)} → {math.floor(memDespues)} MB (Studio local, no vale como cifra de producción)`
	)
end

------------------------------------------------------------------------
-- Facciones (19/12): Neutral en blanco, equipos de Roblox y la Guerra
------------------------------------------------------------------------

local function bandoDe(): string
	return require(Systems.BandoManager).De(jugador)
end

local function facciones()
	local Teams = game:GetService("Teams")
	local GameConfig = require(Configs.GameConfig)
	local FaccionesManager = require(Systems.FaccionesManager)
	local MigracionesDatos = require(Systems.MigracionesDatos)

	-- Los tres equipos.
	local colores = { Neutral = "White", Rojo = "Really red", Azul = "Really blue" }
	local bien, detalle = true, {}
	for nombre, color in colores do
		local t = Teams:FindFirstChild(nombre)
		local okT = t ~= nil and t:IsA("Team") and t.TeamColor.Name == color and t.AutoAssignable == false
		bien = bien and okT
		table.insert(detalle, `{nombre}={if t then (t :: Team).TeamColor.Name else "falta"}`)
	end
	local nombres = {}
	for _, t in Teams:GetChildren() do
		table.insert(nombres, t.Name)
	end
	comprobar("FAC-01", bien, `Equipos de facción: {table.concat(detalle, ", ")}; en Teams: {table.concat(nombres, ", ")}`)

	-- Perfil nuevo: Neutral. En la zona de pruebas la Guerra lo tiene prestado.
	local d = DataManager.GetData(jugador)
	comprobar("FAC-02", d ~= nil and d.Faccion == "Neutral", `Perfil nuevo: Faccion {d and d.Faccion}`)
	DataManager.SetAjuste(jugador, "IgnorarGuerra", false)
	task.wait(1)
	local equipoGuerra = if jugador.Team then jugador.Team.Name else "ninguno"
	comprobar(
		"FAC-03",
		string.find(equipoGuerra, "^Reino") ~= nil and FaccionesManager.Reclamado(jugador) == "Guerra",
		`Con la Guerra activa: equipo {equipoGuerra}, reclamado por {tostring(FaccionesManager.Reclamado(jugador))}`
	)
	DataManager.SetAjuste(jugador, "IgnorarGuerra", true)
	task.wait(1)
	comprobar(
		"FAC-04",
		jugador.Team == Teams:FindFirstChild("Neutral") and jugador.Neutral == false,
		`Ignorar Guerra: vuelve a {tostring(jugador.Team)} (Player.Neutral {tostring(jugador.Neutral)}); antes quedaba sin equipo`
	)

	-- Lo que ve el cliente siendo Neutral.
	task.wait(1)
	local v = cliente("Faccion")
	local blanco = GameConfig.Bandos.Colores.Neutral
	local auraBien = typeof(v.Aura) == "table"
		and math.abs(v.Aura[1] - blanco.R * 255) <= 2
		and math.abs(v.Aura[2] - blanco.G * 255) <= 2
		and math.abs(v.Aura[3] - blanco.B * 255) <= 2
	comprobar(
		"FAC-05",
		v.Bando == "Neutral" and v.Equipo == "Neutral" and auraBien,
		`Cliente: bando {tostring(v.Bando)}, equipo {tostring(v.Equipo)}, aura {if typeof(v.Aura) == "table" then table.concat(v.Aura, ",") else "sin dibujar"}`
	)
	caso("FAC-05b", "OBSERVADO", `Nombre sobre la cabeza: {tostring(v.Nombre)}`)

	-- Cambio de bando por el remote real del panel.
	local r = cliente("ElegirBando", "Rojo")
	task.wait(1)
	v = cliente("Faccion")
	comprobar(
		"FAC-06",
		typeof(r) == "table" and r.Success == true and bandoDe() == "Rojo" and jugador.Team == Teams:FindFirstChild("Rojo") and v.Equipo == "Rojo" and v.Bando == "Rojo",
		`BandoElegir Rojo: ok {tostring(r and r.Success)}, perfil {bandoDe()}, equipo {tostring(jugador.Team)}, cliente {tostring(v.Equipo)}/{tostring(v.Bando)}, aura {if typeof(v.Aura) == "table" then table.concat(v.Aura, ",") else "sin dibujar"}`
	)
	r = cliente("ElegirBando", "Violeta")
	comprobar(
		"FAC-07",
		typeof(r) == "table" and r.Success == false and bandoDe() == "Rojo",
		`BandoElegir Violeta (nombre viejo): ok {tostring(r and r.Success)} código {tostring(r and r.ErrorCode)}; sigue {bandoDe()}`
	)
	-- La espera entre cambios es de 60 s: la QA la vence para volver.
	DataManager.SetCooldownLargo(jugador, "bando:cambio", 0)
	r = cliente("ElegirBando", "Neutral")
	task.wait(1)
	comprobar(
		"FAC-08",
		typeof(r) == "table" and r.Success == true and jugador.Team == Teams:FindFirstChild("Neutral"),
		`Vuelta a Neutral: ok {tostring(r and r.Success)}, equipo {tostring(jugador.Team)}`
	)

	-- La migración, ejecutada en el motor.
	local viejo = { Version = 5, Faccion = "Violeta", Oro = 77 }
	local okM = pcall(MigracionesDatos.Migrar, viejo, GameConfig.Datos.VersionEsquema)
	comprobar(
		"FAC-09",
		okM and viejo.Faccion == "Neutral" and viejo.Version == 6 and viejo.Oro == 77,
		`Perfil v5 Violeta migrado en el motor: {tostring(viejo.Faccion)} v{tostring(viejo.Version)}`
	)

	-- El autodiagnóstico de arranque.
	local linea = "(no apareció)"
	for _, m in game:GetService("LogService"):GetLogHistory() do
		if string.find(m.message, "[Autodiagnostico]", 1, true) then
			linea = m.message
		end
	end
	comprobar(
		"FAC-10",
		not string.find(linea, "equipo de facción", 1, true) and linea ~= "(no apareció)",
		`Autodiagnóstico: {string.sub(linea, 1, 200)}`
	)
end

------------------------------------------------------------------------
-- Geómetra (20/12): las 30 técnicas por el remote real, la construcción
-- rápida, el arma, la limpieza al morir y el panel. `-Solo Geometra`.
------------------------------------------------------------------------

------------------------------------------------------------------------
-- Gestor de ventanas (20/12): `-Solo Ventanas`. Las ventanas reales del
-- cliente por la API de QA de VentanaManager (mismo camino que el puntero),
-- y lo guardado leído del perfil en el servidor.
------------------------------------------------------------------------

------------------------------------------------------------------------
-- VFX del Mago Elemental (25/12): -Solo VfxMago. Lanza las 80 por el remote
-- real contra un muñeco, con la cámara fija, para mirarlas en capturas.
-- Cada caso anota la hora (UTC) para ubicar la captura.
------------------------------------------------------------------------

local marcaSoloGlobal: Instance? = nil
local function vfxMago()
	local MagoElementalConfig = require(Configs.MagoElementalConfig)
	-- "-Solo VfxMago:FIRE" prueba un solo elemento.
	local soloAttr = if marcaSoloGlobal then marcaSoloGlobal:GetAttribute("Solo") else nil
	local soloElemento = if typeof(soloAttr) == "string" then string.match(soloAttr, "^VfxMago:(%u+)") else nil
	-- ":lento": cada habilidad se lanza tres veces seguidas, para mirarla.
	local lento = typeof(soloAttr) == "string" and string.find(soloAttr, ":lento", 1, true) ~= nil
	elegir("MagoElemental")
	DataManager.AddExperience(jugador, 10 ^ 9)
	task.wait(1)
	reiniciar()
	local x = c()
	comprobar("VFX-00", x ~= nil and DataManager.GetData(jugador).Clase == "MagoElemental", "Clase Mago Elemental")
	if not x then
		return
	end
	local cf = x.Raiz.CFrame
	munieco = crearMunieco("QA_MuniecoVfx", 16)
	local camDesde = (cf * CFrame.new(14, 9, 8)).Position
	local camMira = (cf * CFrame.new(0, 1, -8)).Position
	cliente("Camara", camDesde, camMira)
	for _, el in { "FIRE", "AIR", "EARTH", "WATER", "LIGHTNING", "LIFE", "DEATH", "POISON" } do
		if typeof(soloElemento) == "string" and soloElemento ~= "" and soloElemento ~= el then
			continue
		end
		local d = DataManager.GetData(jugador)
		local gen = DataManager.EstadoElemental(d).Generacion
		DataManager.Consagrar(jugador, el, gen)
		task.wait(1.5)
		for _, id in MagoElementalConfig.De(el) do
			local h
			for _, hh in MagoElementalConfig.Habilidades do
				if hh.Id == id then
					h = hh
				end
			end
			x = c()
			if not x then
				break
			end
			-- Que quede quieto donde empezó (los dash lo mueven).
			x.Raiz.CFrame = cf
			curarTodo(x)
			listoParaLanzar(x)
			CombatManager.FijarRecurso(x, 1)
			if munieco and munieco.Humanoid then
				munieco.Humanoid.Health = munieco.Humanoid.MaxHealth
			end
			local objetivo = if h.Objetivo == "Aliado" or h.Objetivo == "Propio" or h.Objetivo == "AreaAliados"
				then x.Modelo
				else munieco.Modelo
			local punto = if h.Objetivo == "AreaAliados" then x.Raiz.Position else munieco.Raiz.Position
			cliente("VfxConteo") -- empieza la cuenta de lo creado por esta
			cliente("Usar", MagoElementalConfig.IndiceDe(id), objetivo, punto)
			-- Las manos del mago, al rato de lanzar (carga o resto de la salida).
			task.wait(0.15)
			local manos = cliente("VfxManos")
			if lento then
				for _ = 1, 2 do
					task.wait(h.TiempoCasteo + 1.6)
					x.Raiz.CFrame = cf
					listoParaLanzar(x)
					CombatManager.FijarRecurso(x, 1)
					cliente("Usar", MagoElementalConfig.IndiceDe(id), objetivo, punto)
				end
			end
			-- Evidencia: lo que dibujó el cliente.
			local espera = math.max(0.05, h.TiempoCasteo + (if h.Categoria >= 3 then 1.2 else 0.45) - 0.15)
			task.wait(espera)
			local n = cliente("VfxConteo")
			caso(
				"VFX-" .. id,
				if
						typeof(n) == "table"
						and typeof(n.Creadas) == "table"
						and (n.Creadas.Piezas or 0) + (n.Creadas.Emisores or 0) > 0
						and typeof(manos) == "table"
						and (manos.Emisores or 0) > 0
					then "APROBADO"
					else "FALLA",
				`{h.Nombre} (Cat {h.Categoria}, casteo {h.TiempoCasteo} s): manos {HttpService:JSONEncode(manos)}; el cliente dibujó {HttpService:JSONEncode(n)}; mago vivo {tostring(
					c() ~= nil and CombatManager.EstaVivo(c())
				)}, recarga {tostring(c() and (c() :: any).Cooldowns and (c() :: any).Cooldowns[id])}, elemento {tostring(
					DataManager.EstadoElemental(DataManager.GetData(jugador)).Elemento
				)}, avisos [{avisos()}]`
			)
			task.wait(if h.Categoria >= 3 then 2 else 1.6)
		end
	end
	cliente("Camara")
end

------------------------------------------------------------------------
-- Archimago (orden del 25/12): -Solo Archimago. Los 30 hechizos por el
-- remote real, midiendo el EFECTO en el servidor (vida, estados, maná,
-- posición, recargas), más el alias Mago -> Archimago.
------------------------------------------------------------------------

local function archimago()
	local ArchimagoConfig = require(Configs.ArchimagoConfig)
	local AB = ArchimagoConfig.Balance
	local ArchimagoManager = require(Systems.Combate.ArchimagoManager)
	local defA = ClassConfig.Clases.Archimago
	local idx: { [string]: number } = {}
	local habA: { [string]: any } = {}
	for i, h in defA.Habilidades do
		idx[h.Id] = i
		habA[h.Id] = h
	end
	local enc = function(v: any): string
		return HttpService:JSONEncode(v)
	end
	local function T(): number
		return CombatManager.Ahora()
	end

	-- 1. Alias: un cliente que pide "Mago" recibe el Archimago.
	cliente("ElegirClase", "Mago")
	local okAlias = esperar(function()
		local d = DataManager.GetData(jugador)
		return d ~= nil and d.Clase == "Archimago" and c() ~= nil
	end, 6)
	comprobar("ARC-00", okAlias, `pedir "Mago" da {tostring(DataManager.GetData(jugador) and DataManager.GetData(jugador).Clase)}`)
	if not okAlias then
		elegir("Archimago")
	end
	DataManager.AddExperience(jugador, 10 ^ 9)
	task.wait(1)
	reiniciar()
	local x = c()
	if not x then
		comprobar("ARC-01", false, "sin personaje")
		return
	end
	local cf = x.Raiz.CFrame
	-- Piso para lo que se mueve (empujes, atracción, blink).
	local piso = Instance.new("Part")
	piso.Name = "QA_PisoArchimago"
	piso.Anchored = true
	piso.Size = Vector3.new(160, 1, 160)
	local pies = x.Raiz.Position.Y - x.Humanoid.HipHeight - x.Raiz.Size.Y / 2
	piso.CFrame = CFrame.new(cf.Position.X, pies - 0.5, cf.Position.Z)
	piso.Parent = workspace

	-- Muñecos: combatientes reales del motor, en el lugar pedido.
	local muniecos: { any } = {}
	local function muniecoEn(nombre: string, donde: CFrame, anclado: boolean, rango: string?): any
		local modelo = Instance.new("Model")
		modelo.Name = nombre
		local raiz = Instance.new("Part")
		raiz.Name = "HumanoidRootPart"
		raiz.Size = Vector3.new(2, 2, 1)
		raiz.Anchored = anclado
		raiz.CanCollide = true
		raiz.CFrame = donde
		raiz.Parent = modelo
		local cabeza = Instance.new("Part")
		cabeza.Name = "Head"
		cabeza.Size = Vector3.new(1, 1, 1)
		cabeza.Anchored = anclado
		cabeza.CanCollide = false
		cabeza.CFrame = donde * CFrame.new(0, 1.5, 0)
		cabeza.Parent = modelo
		if not anclado then
			local w = Instance.new("WeldConstraint")
			w.Part0 = raiz
			w.Part1 = cabeza
			w.Parent = raiz
		end
		local hum = Instance.new("Humanoid")
		hum.HipHeight = 1
		hum.Parent = modelo
		modelo.PrimaryPart = raiz
		if rango then
			modelo:SetAttribute("Rango", rango)
		end
		modelo.Parent = workspace
		local m = CombatManager.RegistrarNpc(modelo, nombre, 10, Estadisticas.DeEnemigo(1000000, 20, 0))
		table.insert(muniecos, m)
		return m
	end
	local function delante(d: number, lado: number?): CFrame
		return cf * CFrame.new(lado or 0, 0, -d) * CFrame.Angles(0, math.pi, 0)
	end
	local A = muniecoEn("QA_ArcA", delante(16), true)
	local Bm = muniecoEn("QA_ArcB", delante(16, 6), true)
	local Cm = muniecoEn("QA_ArcC", delante(16, 12), true)

	local function vida(m: any): number
		return m.Humanoid.Health
	end
	local function sanarMuniecos()
		for _, m in muniecos do
			if m.Modelo.Parent then
				m.Humanoid.Health = m.Humanoid.MaxHealth
				m.AturdidoHasta = 0
				m.InmuneAturdirHasta = 0
				table.clear(m.Periodicos)
				if m.Estado == "Stunned" then
					m.Estado = "Idle"
				end
			end
		end
	end
	local function preparar()
		x = c()
		if not x then
			return
		end
		ArchimagoManager.Limpiar(jugador)
		x.Raiz.CFrame = cf
		curarTodo(x)
		listoParaLanzar(x)
		CombatManager.FijarRecurso(x, 1)
		sanarMuniecos()
		task.wait(0.3)
		avisos()
	end
	local function usar(id: string, objetivo: Instance?, punto: Vector3?)
		cliente("Usar", idx[id], objetivo, punto)
	end
	local function quemado(m: any): boolean
		for _, p in m.Periodicos do
			if p.Veneno == "QuemaduraArchimago" then
				return true
			end
		end
		return false
	end
	local golpesDe: { [any]: number } = {}
	local conGolpes = CombatManager.DanioAplicado:Connect(function(fuente, objetivo, final)
		if fuente and final > 0 then
			golpesDe[objetivo] = (golpesDe[objetivo] or 0) + 1
		end
	end)

	-- 001 Descarga de Fuego: casteo 1 s, vuelo, daño de fuego y quemadura.
	preparar()
	local v0 = vida(A)
	usar("ARCHIMAGO_001", A.Modelo)
	task.wait(0.5)
	local casteando = x and x.Estado == "Casting"
	task.wait(1.3)
	comprobar("ARC-001", casteando and vida(A) < v0 and quemado(A), `casteando {tostring(casteando)}, daño {math.floor(v0 - vida(A))}, quemadura {tostring(quemado(A))}; avisos [{avisos()}]`)

	-- 002 Flecha de Hielo: daño y −20 % de velocidad.
	preparar()
	local vel0 = A.Humanoid.WalkSpeed
	v0 = vida(A)
	usar("ARCHIMAGO_002", A.Modelo)
	task.wait(0.8)
	comprobar("ARC-002", vida(A) < v0 and math.abs(A.Humanoid.WalkSpeed - vel0 * 0.8) < 0.6, `daño {math.floor(v0 - vida(A))}, velocidad {vel0} -> {A.Humanoid.WalkSpeed}`)

	-- 003 Orbe de Chispa: dos enemigos distintos como mucho.
	preparar()
	local va, vb, vc = vida(A), vida(Bm), vida(Cm)
	usar("ARCHIMAGO_003", A.Modelo)
	task.wait(0.5)
	local dos = (if vida(A) < va then 1 else 0) + (if vida(Bm) < vb then 1 else 0) + (if vida(Cm) < vc then 1 else 0)
	comprobar("ARC-003", dos == 2 and vida(A) < va, `golpeados {dos} (A {math.floor(va - vida(A))}, B {math.floor(vb - vida(Bm))}, C {math.floor(vc - vida(Cm))})`)

	-- 004 Barrera Arcana: absorbe el 60 % pagando maná.
	preparar()
	usar("ARCHIMAGO_004")
	task.wait(0.4)
	munieco = A
	local mana0 = x.Mana
	local perdida = golpe(100, "Fisico")
	local gasto = mana0 - x.Mana
	comprobar("ARC-004", perdida >= 38 and perdida <= 42 and math.abs(gasto - 60 * AB.Barrera.ManaPorPunto) < 2, `vida perdida {perdida} de 100, maná gastado {math.floor(gasto)}`)
	-- Sin maná no absorbe.
	CombatManager.FijarManaExacto(x, 0)
	local perdida0 = golpe(50, "Fisico")
	comprobar("ARC-004b", perdida0 >= 49, `sin maná entró todo: {perdida0} de 50`)

	-- 005 Teletransporte Corto: 8 studs, y una pared lo corta.
	preparar()
	local p0 = x.Raiz.Position
	usar("ARCHIMAGO_005", nil, (cf * CFrame.new(0, 0, -30)).Position)
	task.wait(0.6)
	local d1 = (Vector3.new(x.Raiz.Position.X, 0, x.Raiz.Position.Z) - Vector3.new(p0.X, 0, p0.Z)).Magnitude
	preparar()
	local pared = Instance.new("Part")
	pared.Name = "QA_ParedBlink"
	pared.Anchored = true
	pared.Size = Vector3.new(12, 12, 1)
	pared.CFrame = cf * CFrame.new(0, 3, -4)
	pared.Parent = workspace
	p0 = x.Raiz.Position
	usar("ARCHIMAGO_005", nil, (cf * CFrame.new(0, 0, -30)).Position)
	task.wait(0.6)
	local d2 = (Vector3.new(x.Raiz.Position.X, 0, x.Raiz.Position.Z) - Vector3.new(p0.X, 0, p0.Z)).Magnitude
	local cruzo = (cf:PointToObjectSpace(x.Raiz.Position)).Z < -4
	pared:Destroy()
	comprobar("ARC-005", d1 >= 7 and d1 <= 8.6 and not cruzo and d2 < 4, `sin pared {string.format("%.1f", d1)} studs; con pared a 4: {string.format("%.1f", d2)} studs, la cruzó {tostring(cruzo)}; avisos [{avisos()}]`)

	-- 006 Nova: congela a los de 5 studs, no a los de 16.
	preparar()
	local cerca = muniecoEn("QA_ArcCerca", delante(4), true)
	usar("ARCHIMAGO_006")
	task.wait(0.4)
	comprobar("ARC-006", cerca.AturdidoHasta > T() + 0.7 and A.AturdidoHasta <= T(), `cerca congelado {string.format("%.1f", cerca.AturdidoHasta - T())} s, lejos {tostring(A.AturdidoHasta > T())}`)

	-- 007 Misiles: exactamente 3 impactos.
	preparar()
	golpesDe[A] = 0
	usar("ARCHIMAGO_007", A.Modelo)
	task.wait(1.4)
	comprobar("ARC-007", golpesDe[A] == 3, `impactos {golpesDe[A]}`)

	-- 008 Meditación: 30 % al completar; moverse la corta sin dar nada.
	preparar()
	CombatManager.FijarRecurso(x, 0.1)
	local m0 = x.Mana
	usar("ARCHIMAGO_008")
	task.wait(1)
	local enCanal = x.Estado == "Casting"
	local m1 = x.Mana
	task.wait(2.4)
	local ganado = x.Mana - m0
	local cd = (x.Cooldowns.ARCHIMAGO_008 or 0) - T()
	preparar()
	CombatManager.FijarRecurso(x, 0.1)
	local n0 = x.Mana
	usar("ARCHIMAGO_008")
	task.wait(1)
	x.Raiz.CFrame = cf * CFrame.new(5, 0, 0)
	task.wait(2.6)
	local ganadoCortado = x.Mana - n0
	comprobar(
		"ARC-008",
		enCanal and (m1 - m0) < x.Stats.ManaMax * 0.1 and ganado >= x.Stats.ManaMax * 0.28 and cd > 2 and cd <= 3.1 and ganadoCortado < x.Stats.ManaMax * 0.2,
		`canal {tostring(enCanal)}, maná durante +{math.floor(m1 - m0)}, al completar +{math.floor(ganado)} de {x.Stats.ManaMax}, recarga {string.format("%.1f", cd)} s; cortado +{math.floor(ganadoCortado)}`
	)

	-- 009 Meteorito: casteo 2,5 s, aviso y daño en el área.
	preparar()
	v0 = vida(A)
	usar("ARCHIMAGO_009", nil, A.Raiz.Position)
	task.wait(1.5)
	local casteo9 = x.Estado == "Casting"
	task.wait(2.6)
	comprobar("ARC-009", casteo9 and vida(A) < v0, `casteando {tostring(casteo9)}, daño {math.floor(v0 - vida(A))}; avisos [{avisos()}]`)

	-- 010 Ventisca: daño por pulsos y congela por frío acumulado.
	preparar()
	v0 = vida(A)
	usar("ARCHIMAGO_010", nil, A.Raiz.Position)
	local congelo = esperar(function()
		return A.AturdidoHasta > T()
	end, 6)
	comprobar("ARC-010", vida(A) < v0 and congelo, `daño {math.floor(v0 - vida(A))}, congeló {tostring(congelo)}`)
	task.wait(3)

	-- 011 Cadena: salta a los tres muñecos.
	preparar()
	va, vb, vc = vida(A), vida(Bm), vida(Cm)
	usar("ARCHIMAGO_011", A.Modelo)
	task.wait(1.6)
	local da, db, dc = va - vida(A), vb - vida(Bm), vc - vida(Cm)
	comprobar("ARC-011", da > 0 and db > 0 and dc > 0 and da > dc, `daños {math.floor(da)} / {math.floor(db)} / {math.floor(dc)} (decrece)`)

	-- 012 Escudo de Llamas: −20 % mágico y quema al que pega de cerca.
	preparar()
	usar("ARCHIMAGO_012")
	task.wait(0.4)
	munieco = cerca
	local perdidaMag = golpe(100, "Magico")
	task.wait(0.4)
	comprobar("ARC-012", perdidaMag >= 78 and perdidaMag <= 82 and quemado(cerca), `mágico {perdidaMag} de 100, atacante cercano quemado {tostring(quemado(cerca))}`)

	-- 013 Polimorfia: controla, se rompe con daño; un jefe es inmune.
	preparar()
	usar("ARCHIMAGO_013", A.Modelo)
	task.wait(1.5)
	local oveja = A.Modelo:GetAttribute("Polimorfia") ~= nil and A.AturdidoHasta > T() + 3
	CombatManager.DanioDirecto(x, A, 5, "Magico", false)
	task.wait(0.3)
	local rota = A.Modelo:GetAttribute("Polimorfia") == nil and A.AturdidoHasta <= T() + 0.05
	preparar()
	local jefe = muniecoEn("QA_ArcJefe", delante(10, -6), true, "Jefe")
	usar("ARCHIMAGO_013", jefe.Modelo)
	task.wait(1.6)
	local avJ = avisos()
	comprobar("ARC-013", oveja and rota and jefe.Modelo:GetAttribute("Polimorfia") == nil, `oveja {tostring(oveja)}, rota con daño {tostring(rota)}, jefe [{avJ}]`)
	jefe.Modelo:Destroy()

	-- 014 Invisibilidad Arcana.
	preparar()
	usar("ARCHIMAGO_014")
	task.wait(0.3)
	comprobar("ARC-014", CombatManager.EsInvisible(x) and math.abs(x.InvisibleHasta - T() - AB.Invisibilidad.Duracion) < 0.6, `invisible {tostring(CombatManager.EsInvisible(x))} por {string.format("%.1f", x.InvisibleHasta - T())} s`)
	CombatManager.Revelar(x, "QA")

	-- 015 Pozo: maná propio dentro y −10 % a la recarga de un básico.
	-- Primero la recarga de la flecha SIN pozo (prisa, talentos y cadencia
	-- del personaje ya la cambian), para comparar.
	preparar()
	usar("ARCHIMAGO_002", A.Modelo)
	task.wait(0.4)
	local cdSin = (x.Cooldowns.ARCHIMAGO_002 or 0) - T() + 0.4
	preparar()
	CombatManager.FijarRecurso(x, 0.2)
	usar("ARCHIMAGO_015", nil, x.Raiz.Position)
	task.wait(0.3)
	local q0 = x.Mana
	task.wait(3)
	local ganadoPozo = x.Mana - q0
	listoParaLanzar(x)
	usar("ARCHIMAGO_002", A.Modelo)
	task.wait(0.4)
	local cd2 = (x.Cooldowns.ARCHIMAGO_002 or 0) - T() + 0.4
	local razon = if cdSin > 0 then cd2 / cdSin else 0
	comprobar(
		"ARC-015",
		ganadoPozo >= x.Stats.ManaMax * 0.03 * 2.5 and math.abs(razon - 0.9) < 0.05,
		`maná en 3 s +{math.floor(ganadoPozo)} (regen sola {x.Stats.RegenMana}/s), recarga de la flecha {string.format("%.2f", cdSin)} s sin pozo y {string.format("%.2f", cd2)} s con pozo (×{string.format("%.2f", razon)})`
	)

	-- 016 Onda de Choque: empuja a un enemigo suelto a 5 studs.
	preparar()
	-- Al costado, lejos de los otros muñecos: un cuerpo que arranca metido en
	-- otro no se puede desplazar (Desplazamiento.LugarSeguro).
	local suelto = muniecoEn("QA_ArcSuelto", delante(5, -4), false)
	task.wait(1)
	local ds0 = (suelto.Raiz.Position - x.Raiz.Position).Magnitude
	usar("ARCHIMAGO_016")
	task.wait(0.6)
	local ds1 = (suelto.Raiz.Position - x.Raiz.Position).Magnitude
	comprobar("ARC-016", ds1 > ds0 + 4, `distancia {string.format("%.1f", ds0)} -> {string.format("%.1f", ds1)}`)

	-- 017 Tormenta de Fuego: daño y quemadura en el área.
	preparar()
	v0 = vida(A)
	usar("ARCHIMAGO_017", nil, A.Raiz.Position)
	task.wait(3.5)
	comprobar("ARC-017", vida(A) < v0 and quemado(A), `daño {math.floor(v0 - vida(A))}, quemadura {tostring(quemado(A))}`)
	task.wait(5)

	-- 018 Prisión de Hielo: 5 s sin actuar.
	preparar()
	usar("ARCHIMAGO_018", A.Modelo)
	task.wait(1.4)
	local resta = A.AturdidoHasta - T()
	comprobar("ARC-018", resta > 3.5 and resta <= 5 and A.Modelo:GetAttribute("PrisionHielo") ~= nil, `encerrado {string.format("%.1f", resta)} s más`)

	-- 019 Sobrecarga: un golpe eléctrico lanza un rayo extra.
	preparar()
	usar("ARCHIMAGO_019")
	task.wait(0.3)
	golpesDe[Bm] = 0
	golpesDe[A] = 0
	listoParaLanzar(x) -- fuera del bloqueo global de la sobrecarga
	usar("ARCHIMAGO_003", A.Modelo)
	task.wait(0.6)
	comprobar("ARC-019", (golpesDe[Bm] or 0) >= 2, `golpes a B {golpesDe[Bm]} (orbe + rayo extra), a A {golpesDe[A]}`)

	-- 020 Cono: pega adelante, no atrás.
	preparar()
	local atras = muniecoEn("QA_ArcAtras", cf * CFrame.new(0, 0, 6), true)
	local frente = muniecoEn("QA_ArcFrente", delante(8), true)
	local vf, vt = vida(frente), vida(atras)
	usar("ARCHIMAGO_020", nil, frente.Raiz.Position)
	task.wait(0.5)
	comprobar("ARC-020", vida(frente) < vf and frente.AturdidoHasta > T() and vida(atras) == vt, `adelante daño {math.floor(vf - vida(frente))} congelado {tostring(frente.AturdidoHasta > T())}, atrás daño {math.floor(vt - vida(atras))}`)
	atras.Modelo:Destroy()
	frente.Modelo:Destroy()

	-- 021 Elemental: uno solo, pelea de verdad.
	preparar()
	usar("ARCHIMAGO_021")
	task.wait(2)
	listoParaLanzar(x)
	usar("ARCHIMAGO_021")
	task.wait(2)
	local carpetaI = workspace:FindFirstChild("InvocacionesArchimago")
	local cuantos = if carpetaI then #carpetaI:GetChildren() else 0
	local deElemental = 0
	local conE = CombatManager.DanioAplicado:Connect(function(fuente, _o, final)
		if fuente and fuente.EsInvocacion and final > 0 then
			deElemental += 1
		end
	end)
	task.wait(4)
	conE:Disconnect()
	comprobar("ARC-021", cuantos == 1 and deElemental >= 1, `elementales {cuantos}, ataques {deElemental}`)
	ArchimagoManager.Limpiar(jugador)

	-- 022 Singularidad: atrae al enemigo suelto.
	preparar()
	suelto.Modelo:PivotTo(delante(12, 4))
	task.wait(0.8)
	local centroS = (cf * CFrame.new(0, 0, -12)).Position
	local ds = (suelto.Raiz.Position - centroS).Magnitude
	usar("ARCHIMAGO_022", nil, centroS)
	task.wait(3.2)
	local ds2 = (suelto.Raiz.Position - centroS).Magnitude
	comprobar("ARC-022", ds2 < ds - 1, `al centro {string.format("%.1f", ds)} -> {string.format("%.1f", ds2)}`)

	-- 023 Claridad: el meteorito sale sin casteo; la meditación no se acelera.
	preparar()
	usar("ARCHIMAGO_023")
	task.wait(0.3)
	listoParaLanzar(x)
	usar("ARCHIMAGO_009", nil, A.Raiz.Position)
	task.wait(0.3)
	local instantaneo = x.Estado ~= "Casting" and (x.Cooldowns.ARCHIMAGO_009 or 0) > T()
	task.wait(1.5)
	listoParaLanzar(x)
	usar("ARCHIMAGO_008")
	task.wait(0.4)
	local medita = x.Estado == "Casting"
	comprobar("ARC-023", instantaneo and medita, `meteorito instantáneo {tostring(instantaneo)}, meditación sigue en canal {tostring(medita)}`)
	listoParaLanzar(x)

	-- 024 Espejo: devuelve el 40 %.
	preparar()
	usar("ARCHIMAGO_024")
	task.wait(0.3)
	munieco = A
	v0 = vida(A)
	local p24 = golpe(100, "Fisico")
	task.wait(0.4)
	comprobar("ARC-024", p24 >= 99 and math.abs((v0 - vida(A)) - 40) <= 1, `recibió {p24}, devolvió {math.floor(v0 - vida(A))}`)

	-- 025 Avatar: maná máximo ×2 sin rellenar, costo a la mitad.
	preparar()
	CombatManager.FijarRecurso(x, 0.5)
	local max0, man0 = x.Stats.ManaMax, x.Mana
	usar("ARCHIMAGO_025")
	task.wait(0.4)
	local cost25 = man0 - x.Mana -- el propio avatar (a mitad no: se cobra antes)
	local max1, man1 = x.Stats.ManaMax, x.Mana
	listoParaLanzar(x)
	usar("ARCHIMAGO_002", A.Modelo)
	task.wait(0.4)
	local costoFlecha = man1 - x.Mana
	comprobar(
		"ARC-025",
		math.abs(max1 - 2 * max0) < 1 and man1 <= man0 and costoFlecha <= habA.ARCHIMAGO_002.CostoMana * 0.5 + 1,
		`máximo {max0} -> {max1}, maná {math.floor(man0)} -> {math.floor(man1)} (cobro {math.floor(cost25)}), flecha costó {string.format("%.1f", costoFlecha)} (base {habA.ARCHIMAGO_002.CostoMana})`
	)
	ArchimagoManager.Limpiar(jugador)
	task.wait(0.3)
	comprobar("ARC-025b", math.abs(x.Stats.ManaMax - max0) < 1 and x.Mana <= x.Stats.ManaMax, `al terminar: máximo {x.Stats.ManaMax}, maná {math.floor(x.Mana)}`)

	-- 026 Apocalipsis: los tres elementos a los de alrededor.
	preparar()
	local apo = muniecoEn("QA_ArcApo", delante(10), true)
	v0 = vida(apo)
	usar("ARCHIMAGO_026")
	task.wait(3.8)
	comprobar("ARC-026", vida(apo) < v0, `daño {math.floor(v0 - vida(apo))}`)
	apo.Modelo:Destroy()

	-- 027 Dominio: velocidad de ataque, casteo y movimiento.
	preparar()
	local ws0 = x.Humanoid.WalkSpeed
	usar("ARCHIMAGO_027")
	task.wait(0.4)
	local acel = x.AceleracionAtaque
	comprobar("ARC-027", acel ~= nil and math.abs(acel.Factor - 1 / 1.5) < 0.01 and math.abs(x.Humanoid.WalkSpeed - ws0 * 1.3) < 0.6, `ataque ×{acel and string.format("%.2f", acel.Factor)}, movimiento {ws0} -> {x.Humanoid.WalkSpeed}`)
	CombatManager.QuitarFactorVelocidad(x, "DominioTemporal")
	CombatManager.AcelerarAtaques(x, 1, 0)

	-- 028 Cataclismo: exactamente 5 meteoritos.
	preparar()
	local impactos = 0
	local carpetaE = workspace:FindFirstChild("EfectosElementales")
	local conI: RBXScriptConnection? = nil
	local function contar(p: Instance)
		if p.Name == "Impacto" and p:GetAttribute("Habilidad") == "ARCHIMAGO_028" then
			impactos += 1
		end
	end
	conI = workspace.DescendantAdded:Connect(contar)
	v0 = vida(A)
	usar("ARCHIMAGO_028", nil, A.Raiz.Position)
	task.wait(2 + 5 * AB.Cataclismo.Intervalo + AB.Cataclismo.Aviso + 1)
	if conI then
		conI:Disconnect()
	end
	comprobar("ARC-028", impactos == 5 and vida(A) < v0, `impactos {impactos}, daño {math.floor(v0 - vida(A))}`)
	local _ = carpetaE

	-- 029 Invulnerabilidad: ni daño ni control.
	preparar()
	usar("ARCHIMAGO_029")
	task.wait(0.3)
	munieco = A
	local p29 = golpe(100, "Fisico")
	CombatManager.AplicarEfecto(A, x, { Tipo = "Aturdir", Duracion = 2 } :: any, "QA")
	comprobar("ARC-029", p29 == 0 and x.AturdidoHasta <= T(), `vida perdida {p29}, aturdido {tostring(x.AturdidoHasta > T())}`)
	ArchimagoManager.Limpiar(jugador)

	-- 030 Legado: sin costo e instantáneo.
	preparar()
	usar("ARCHIMAGO_030")
	task.wait(0.4)
	listoParaLanzar(x)
	CombatManager.FijarRecurso(x, 0.5)
	local l0 = x.Mana
	usar("ARCHIMAGO_009", nil, A.Raiz.Position)
	task.wait(0.2)
	local sinCasteo = x.Estado ~= "Casting"
	local costo30 = l0 - x.Mana
	comprobar("ARC-030", sinCasteo and costo30 <= 0.01, `meteorito instantáneo {tostring(sinCasteo)}, costó {string.format("%.2f", costo30)}`)
	ArchimagoManager.Limpiar(jugador)

	conGolpes:Disconnect()
	for _, m in muniecos do
		if m.Modelo.Parent then
			m.Modelo:Destroy()
		end
	end
	piso:Destroy()
end

------------------------------------------------------------------------
-- Guerrero (orden del 25/12): -Solo Guerrero. Las 30 habilidades por el
-- remote real del cliente, midiendo lo que cada una cambia: vida, Furia,
-- combos, dosis de hemorragia, posición, estados.
------------------------------------------------------------------------

local function guerrero()
	local GuerreroConfig = require(Configs.GuerreroConfig)
	local GB = GuerreroConfig.Balance
	local GuerreroManager = require(Systems.Combate.GuerreroManager)
	local defG = ClassConfig.Clases.Guerrero
	local idx: { [string]: number } = {}
	for i, h in defG.Habilidades do
		idx[h.Id] = i
	end
	local function T(): number
		return CombatManager.Ahora()
	end

	elegir("Guerrero")
	local okClase = esperar(function()
		local d = DataManager.GetData(jugador)
		return d ~= nil and d.Clase == "Guerrero" and c() ~= nil
	end, 6)
	comprobar("GUE-00", okClase, `clase {tostring(DataManager.GetData(jugador) and DataManager.GetData(jugador).Clase)}`)
	DataManager.AddExperience(jugador, 10 ^ 9)
	task.wait(1)
	reiniciar()
	local x = c()
	if not x then
		comprobar("GUE-01", false, "sin personaje")
		return
	end
	local cf = x.Raiz.CFrame
	local piso = Instance.new("Part")
	piso.Name = "QA_PisoGuerrero"
	piso.Anchored = true
	piso.Size = Vector3.new(160, 1, 160)
	local pies = x.Raiz.Position.Y - x.Humanoid.HipHeight - x.Raiz.Size.Y / 2
	piso.CFrame = CFrame.new(cf.Position.X, pies - 0.5, cf.Position.Z)
	piso.Parent = workspace

	local muniecos: { any } = {}
	local function muniecoEn(nombre: string, donde: CFrame, anclado: boolean, defensa: number?, rango: string?): any
		local modelo = Instance.new("Model")
		modelo.Name = nombre
		local raiz = Instance.new("Part")
		raiz.Name = "HumanoidRootPart"
		raiz.Size = Vector3.new(2, 2, 1)
		raiz.Anchored = anclado
		raiz.CanCollide = true
		raiz.CFrame = donde
		raiz.Parent = modelo
		local cabeza = Instance.new("Part")
		cabeza.Name = "Head"
		cabeza.Size = Vector3.new(1, 1, 1)
		cabeza.Anchored = anclado
		cabeza.CanCollide = false
		cabeza.CFrame = donde * CFrame.new(0, 1.5, 0)
		cabeza.Parent = modelo
		if not anclado then
			local w = Instance.new("WeldConstraint")
			w.Part0 = raiz
			w.Part1 = cabeza
			w.Parent = raiz
		end
		local hum = Instance.new("Humanoid")
		hum.HipHeight = 1
		hum.Parent = modelo
		modelo.PrimaryPart = raiz
		if rango then
			modelo:SetAttribute("Rango", rango)
		end
		modelo.Parent = workspace
		local m = CombatManager.RegistrarNpc(modelo, nombre, 10, Estadisticas.DeEnemigo(1000000, 20, defensa or 0))
		table.insert(muniecos, m)
		return m
	end
	local function delante(d: number, lado: number?): CFrame
		return cf * CFrame.new(lado or 0, 0, -d) * CFrame.Angles(0, math.pi, 0)
	end
	local A = muniecoEn("QA_GueA", delante(4), true)
	local Bm = muniecoEn("QA_GueB", delante(4, 4), true)

	local function vida(m: any): number
		return m.Humanoid.Health
	end
	local function sanarMuniecos()
		for _, m in muniecos do
			if m.Modelo.Parent then
				m.Humanoid.Health = m.Humanoid.MaxHealth
				m.AturdidoHasta = 0
				m.InmuneAturdirHasta = 0
				table.clear(m.Periodicos)
				if m.Estado == "Stunned" then
					m.Estado = "Idle"
				end
			end
		end
	end
	local function preparar(furia: number?)
		x = c()
		if not x then
			return
		end
		GuerreroManager.Limpiar(jugador)
		x.Raiz.CFrame = cf
		curarTodo(x)
		listoParaLanzar(x)
		CombatManager.FijarRecurso(x, 1)
		sanarMuniecos()
		task.wait(0.3)
		GuerreroManager.FijarFuria(x, furia or 0)
		avisos()
	end
	local function usar(id: string, objetivo: Instance?, punto: Vector3?)
		cliente("Usar", idx[id], objetivo, punto)
	end
	local function furia(): number
		local f = GuerreroManager.Estado(x)
		return f
	end
	local function combos(): number
		local _, n = GuerreroManager.Estado(x)
		return n
	end
	local function dosis(m: any): number
		local n = 0
		for _, p in m.Periodicos do
			if p.Veneno == GB.Hemorragia.Nombre then
				n += p.Dosis or 1
			end
		end
		return n
	end
	local golpesDe: { [any]: number } = {}
	local conGolpes = CombatManager.DanioAplicado:Connect(function(fuente, objetivo, final)
		if fuente == x and final > 0 then
			golpesDe[objetivo] = (golpesDe[objetivo] or 0) + 1
		end
	end)
	-- Furia ganada con un Tajo (sin crítico forzado: 6 o 10 por el crítico).
	local function furiaDeTajo(): number
		listoParaLanzar(x)
		local f0 = furia()
		usar("GUERRERO_001", A.Modelo)
		task.wait(0.5)
		return furia() - f0
	end

	-- 001 Tajo: daño y Furia (6, o 10 con crítico); el HUD la recibe.
	preparar()
	local v0 = vida(A)
	local g1 = furiaDeTajo()
	local hud = jugador:GetAttribute("FuriaGuerrero")
	comprobar("GUE-001", vida(A) < v0 and (g1 == 6 or g1 == 10) and hud == furia(), `daño {math.floor(v0 - vida(A))}, Furia +{g1}, HUD {tostring(hud)}; avisos [{avisos()}]`)

	-- 002 Golpe Brutal: daño.
	preparar()
	v0 = vida(A)
	usar("GUERRERO_002", A.Modelo)
	task.wait(0.5)
	comprobar("GUE-002", vida(A) < v0, `daño {math.floor(v0 - vida(A))}; avisos [{avisos()}]`)

	-- 003 Torbellino: los dos de alrededor.
	preparar()
	local va, vb = vida(A), vida(Bm)
	usar("GUERRERO_003")
	task.wait(0.5)
	comprobar("GUE-003", vida(A) < va and vida(Bm) < vb, `A {math.floor(va - vida(A))}, B {math.floor(vb - vida(Bm))}; avisos [{avisos()}]`)

	-- 004 Grito de Guerra: el buff de ataque en el Guerrero (Party).
	preparar()
	usar("GUERRERO_004")
	task.wait(0.4)
	local e4 = efectos(x)
	comprobar("GUE-004", string.find(e4, "Ataque") ~= nil, `efectos [{listaEfectos(x)}]; avisos [{avisos()}]`)

	-- 005 Estocada: un combo.
	preparar()
	usar("GUERRERO_005", A.Modelo)
	task.wait(0.5)
	local c5 = combos()
	comprobar("GUE-005", c5 == 1 and jugador:GetAttribute("CombosGuerrero") == 1, `combos {c5}; avisos [{avisos()}]`)

	-- 006 Corte Desgarrante: una dosis de hemorragia.
	preparar()
	usar("GUERRERO_006", A.Modelo)
	task.wait(0.5)
	comprobar("GUE-006", dosis(A) == 1, `dosis {dosis(A)}; avisos [{avisos()}]`)

	-- 007 Paso Ofensivo: queda frente al objetivo lejano.
	preparar()
	-- Al costado: el camino no cruza a los otros muñecos (los cuerpos frenan la carga).
	local lejos = muniecoEn("QA_GueLejos", delante(1, -13), true)
	usar("GUERRERO_007", lejos.Modelo)
	task.wait(0.6)
	local d7 = (x.Raiz.Position - lejos.Raiz.Position).Magnitude
	comprobar("GUE-007", d7 <= GB.Paso.Frente + 1.5, `distancia {string.format("%.1f", d7)}; avisos [{avisos()}]`)
	lejos.Modelo:Destroy()

	-- 008 Corte Ascendente: daño y aturdimiento corto.
	preparar()
	v0 = vida(A)
	usar("GUERRERO_008", A.Modelo)
	task.wait(0.2)
	comprobar("GUE-008", vida(A) < v0 and A.AturdidoHasta > T(), `daño {math.floor(v0 - vida(A))}, aturdido {tostring(A.AturdidoHasta > T())}; avisos [{avisos()}]`)

	-- 009 Herida Profunda: 20 de Furia, 3 dosis; sin Furia no sale.
	preparar(0)
	v0 = vida(A)
	usar("GUERRERO_009", A.Modelo)
	task.wait(0.5)
	local sinFuria = dosis(A) == 0
	preparar(50)
	usar("GUERRERO_009", A.Modelo)
	task.wait(0.5)
	local f9 = furia() - 30
	comprobar("GUE-009", sinFuria and dosis(A) == 3 and (math.abs(f9 - 6) < 0.01 or math.abs(f9 - 10) < 0.01), `sin Furia no salió {tostring(sinFuria)}, dosis {dosis(A)}, Furia {furia()}; avisos [{avisos()}]`)

	-- 010 Frenesí: la Furia rinde ×1,5.
	preparar()
	usar("GUERRERO_010")
	task.wait(0.3)
	local g10 = furiaDeTajo()
	comprobar("GUE-010", g10 == 9 or g10 == 15, `Furia +{g10}; efectos [{listaEfectos(x)}]`)

	-- 011 Media Luna: el de adelante sí, el de atrás no.
	preparar()
	local atras = muniecoEn("QA_GueAtras", cf * CFrame.new(0, 0, 4), true)
	va = vida(A)
	local vt = vida(atras)
	usar("GUERRERO_011", nil, A.Raiz.Position)
	task.wait(0.5)
	comprobar("GUE-011", vida(A) < va and vida(atras) == vt, `adelante {math.floor(va - vida(A))}, atrás {math.floor(vt - vida(atras))}; avisos [{avisos()}]`)
	atras.Modelo:Destroy()

	-- 012 Rompearmaduras: −20 % de defensa.
	preparar()
	local duro = muniecoEn("QA_GueDuro", delante(4, -4), true, 100)
	usar("GUERRERO_012", duro.Modelo)
	task.wait(0.5)
	local ef12 = efectos(duro)
	comprobar("GUE-012", ef12 ~= "", `efectos del objetivo [{listaEfectos(duro)}]; avisos [{avisos()}]`)

	-- 013 Embestida: 10 de Furia, llega y golpea.
	preparar(40)
	local lejos2 = muniecoEn("QA_GueLejos2", delante(1, -14), true)
	v0 = vida(lejos2)
	usar("GUERRERO_013", lejos2.Modelo)
	task.wait(0.7)
	local d13 = (x.Raiz.Position - lejos2.Raiz.Position).Magnitude
	comprobar("GUE-013", d13 <= GB.Paso.Frente + 1.5 and vida(lejos2) < v0 and math.abs(furia() - 30) < 0.01 + GB.Furia.PorGolpe + GB.Furia.ExtraCritico, `distancia {string.format("%.1f", d13)}, daño {math.floor(v0 - vida(lejos2))}, Furia {furia()}; avisos [{avisos()}]`)
	lejos2.Modelo:Destroy()

	-- 014 Remate: consume los combos; sin combos no sale.
	preparar()
	usar("GUERRERO_005", A.Modelo)
	task.wait(1)
	listoParaLanzar(x)
	usar("GUERRERO_005", A.Modelo)
	task.wait(1)
	local antes14 = combos()
	listoParaLanzar(x)
	v0 = vida(A)
	usar("GUERRERO_014", A.Modelo)
	task.wait(0.5)
	comprobar("GUE-014", antes14 == 2 and combos() == 0 and vida(A) < v0, `combos {antes14} -> {combos()}, daño {math.floor(v0 - vida(A))}; avisos [{avisos()}]`)

	-- 015 Cruce de Filos: pide las Dagas Gemelas; con ellas, dos golpes.
	preparar()
	v0 = vida(A)
	usar("GUERRERO_015", A.Modelo)
	task.wait(0.5)
	local sinDagas = vida(A) == v0
	DataManager.AddItem(jugador, "DagasGemelas", 1)
	local dd = DataManager.GetData(jugador)
	for _, it in dd.Inventario.Slots do
		if it.ItemId == "DagasGemelas" then
			cliente("Equipar", it.Uid)
			break
		end
	end
	task.wait(0.8)
	preparar()
	golpesDe[A] = 0
	usar("GUERRERO_015", A.Modelo)
	task.wait(0.7)
	comprobar("GUE-015", sinDagas and (golpesDe[A] or 0) == GB.Cruce.Golpes, `sin dagas no salió {tostring(sinDagas)}, golpes con dagas {golpesDe[A] or 0}; avisos [{avisos()}]`)

	-- 016 Golpe Interruptor: daño (la interrupción la hace el motor).
	preparar()
	v0 = vida(A)
	usar("GUERRERO_016", A.Modelo)
	task.wait(0.5)
	comprobar("GUE-016", vida(A) < v0, `daño {math.floor(v0 - vida(A))}; avisos [{avisos()}]`)

	-- 017 Danza: 40 de Furia (con 39 no sale), golpea a los dos varias veces.
	preparar(39)
	v0 = vida(A)
	usar("GUERRERO_017")
	task.wait(0.6)
	local sin17 = vida(A) == v0
	preparar(40)
	golpesDe[A] = 0
	va, vb = vida(A), vida(Bm)
	usar("GUERRERO_017")
	task.wait(GB.Danza.Golpes * GB.Danza.Intervalo + 0.6)
	comprobar("GUE-017", sin17 and (golpesDe[A] or 0) >= GB.Danza.Golpes - 1 and vida(Bm) < vb, `con 39 no salió {tostring(sin17)}, golpes a A {golpesDe[A] or 0}, B {math.floor(vb - vida(Bm))}, Furia {furia()}; avisos [{avisos()}]`)

	-- 018 Furia Desatada: Furia ×1,5 y su estado.
	preparar()
	usar("GUERRERO_018")
	task.wait(0.3)
	local g18 = furiaDeTajo()
	comprobar("GUE-018", (g18 == 9 or g18 == 15) and nombresEfectos(x)["Furia Desatada"] == true, `Furia +{g18}; efectos [{listaEfectos(x)}]`)

	-- 019 Tormenta de Sangre: 2 dosis como mucho por objetivo.
	preparar(100)
	usar("GUERRERO_019")
	task.wait(GB.TormentaSangre.Pulsos * GB.TormentaSangre.Intervalo + 0.6)
	comprobar("GUE-019", dosis(A) == GB.TormentaSangre.MaxDosis and dosis(Bm) == GB.TormentaSangre.MaxDosis, `dosis A {dosis(A)}, B {dosis(Bm)}; avisos [{avisos()}]`)

	-- 020 Ejecución Perforante: 30 de Furia, daño a uno con defensa.
	preparar(100)
	v0 = vida(duro)
	usar("GUERRERO_020", duro.Modelo)
	task.wait(0.5)
	comprobar("GUE-020", vida(duro) < v0 and furia() < 100, `daño {math.floor(v0 - vida(duro))}, Furia {furia()}; avisos [{avisos()}]`)

	-- 021 Duelista: cada Estocada da 2 combos.
	preparar()
	usar("GUERRERO_021")
	task.wait(0.3)
	listoParaLanzar(x)
	usar("GUERRERO_005", A.Modelo)
	task.wait(0.4)
	comprobar("GUE-021", combos() == 2, `combos {combos()}; efectos [{listaEfectos(x)}]`)

	-- 022 Remolino: empuja al suelto.
	preparar(100)
	local suelto = muniecoEn("QA_GueSuelto", delante(6, -6), false)
	task.wait(0.4)
	local p0 = suelto.Raiz.Position
	v0 = vida(suelto)
	usar("GUERRERO_022")
	task.wait(0.6)
	local mov = (suelto.Raiz.Position - p0).Magnitude
	comprobar("GUE-022", vida(suelto) < v0 and mov >= 2, `daño {math.floor(v0 - vida(suelto))}, empujado {string.format("%.1f", mov)}; avisos [{avisos()}]`)
	suelto.Modelo:Destroy()

	-- 023 Quebrantahuesos: −40 % de velocidad.
	preparar(100)
	local ws0 = A.Humanoid.WalkSpeed
	usar("GUERRERO_023", A.Modelo)
	task.wait(0.5)
	comprobar("GUE-023", math.abs(A.Humanoid.WalkSpeed - ws0 * 0.6) < 0.6, `velocidad {ws0} -> {A.Humanoid.WalkSpeed}; avisos [{avisos()}]`)

	-- 024 Juramento de Acero: el estado en el Guerrero.
	preparar()
	usar("GUERRERO_024")
	task.wait(0.4)
	comprobar("GUE-024", nombresEfectos(x)["Juramento de Acero"] == true, `efectos [{listaEfectos(x)}]`)

	-- 025 Avatar: Furia ×2.
	preparar()
	usar("GUERRERO_025")
	task.wait(0.3)
	local g25 = furiaDeTajo()
	comprobar("GUE-025", g25 == 12 or g25 == 20, `Furia +{g25}; efectos [{listaEfectos(x)}]`)

	-- 026 Corte del Fin: gasta toda la Furia y los combos; tope contra jefes.
	preparar(100)
	local jefe = muniecoEn("QA_GueJefe", delante(4, -4) * CFrame.new(0, 0, 0.1), true, 0, "Jefe")
	duro.Modelo:Destroy()
	v0 = vida(jefe)
	usar("GUERRERO_026", jefe.Modelo)
	task.wait(0.5)
	local quito = v0 - vida(jefe)
	comprobar("GUE-026", quito > 0 and quito <= jefe.Humanoid.MaxHealth * GB.CorteFin.TopeJefe + 1 and furia() == 0, `daño {math.floor(quito)} (tope {math.floor(jefe.Humanoid.MaxHealth * GB.CorteFin.TopeJefe)}), Furia {furia()}; avisos [{avisos()}]`)
	jefe.Modelo:Destroy()

	-- 027 Mil Filos: 3 dosis como mucho.
	preparar(100)
	usar("GUERRERO_027")
	task.wait(GB.MilFilos.Pulsos * GB.MilFilos.Intervalo + 0.6)
	comprobar("GUE-027", dosis(A) == GB.MilFilos.MaxDosis, `dosis A {dosis(A)}; avisos [{avisos()}]`)

	-- 028 Dominio del Duelo: la marca y un combo extra contra el marcado.
	preparar()
	usar("GUERRERO_028", A.Modelo)
	task.wait(0.3)
	local marcado = nombresEfectos(A)["Dominio del Duelo"] == true
	listoParaLanzar(x)
	usar("GUERRERO_005", A.Modelo)
	task.wait(0.4)
	comprobar("GUE-028", marcado and combos() == 2, `marcado {tostring(marcado)}, combos {combos()}; avisos [{avisos()}]`)

	-- 029 Apocalipsis: detona las hemorragias (una vez, nada queda).
	preparar(100)
	usar("GUERRERO_009", A.Modelo)
	task.wait(0.4)
	local d29 = dosis(A)
	listoParaLanzar(x)
	GuerreroManager.FijarFuria(x, 100)
	v0 = vida(A)
	usar("GUERRERO_029")
	task.wait(0.4)
	comprobar("GUE-029", d29 == 3 and dosis(A) == 0 and vida(A) < v0, `dosis {d29} -> {dosis(A)}, daño {math.floor(v0 - vida(A))}; avisos [{avisos()}]`)

	-- 030 Legado: combo y dosis extra.
	preparar(100)
	usar("GUERRERO_030")
	task.wait(0.3)
	listoParaLanzar(x)
	usar("GUERRERO_005", A.Modelo)
	task.wait(0.4)
	local c30 = combos()
	listoParaLanzar(x)
	GuerreroManager.FijarFuria(x, 100)
	usar("GUERRERO_009", A.Modelo)
	task.wait(0.4)
	comprobar("GUE-030", c30 == 2 and dosis(A) == 4, `combos {c30}, dosis {dosis(A)}; efectos [{listaEfectos(x)}]`)

	-- Furia fuera de combate: al limpiar queda en 0 y el HUD se vacía.
	GuerreroManager.Limpiar(jugador)
	task.wait(0.3)
	comprobar("GUE-31", jugador:GetAttribute("FuriaGuerrero") == nil and furia() == 0, `HUD {tostring(jugador:GetAttribute("FuriaGuerrero"))}`)

	conGolpes:Disconnect()
	for _, m in muniecos do
		if m.Modelo.Parent then
			m.Modelo:Destroy()
		end
	end
	piso:Destroy()
end

------------------------------------------------------------------------
-- Profeta (orden del 25/12, antes Buffer): -Solo Profeta. Un jugador (sin
-- Party: las de grupo caen en él), las 30 por el remote real, midiendo lo
-- que el motor ve: vida máxima, movimiento, costo, daño recibido, cura,
-- purificación, vencimientos y el Pacto.
------------------------------------------------------------------------

local function profeta()
	local ProfetaConfig = require(Configs.ProfetaConfig)
	local PB = ProfetaConfig.Balance
	local ProfetaManager = require(Systems.Combate.ProfetaManager)
	local defP = ClassConfig.Clases.Profeta
	local idx: { [string]: number } = {}
	for i, h in defP.Habilidades do
		idx[h.Id] = i
	end

	-- Alias: un cliente que pide "Buffer" recibe el Profeta.
	cliente("ElegirClase", "Buffer")
	local okAlias = esperar(function()
		local d = DataManager.GetData(jugador)
		return d ~= nil and d.Clase == "Profeta" and c() ~= nil
	end, 6)
	comprobar("PRO-00", okAlias, `pedir "Buffer" da {tostring(DataManager.GetData(jugador) and DataManager.GetData(jugador).Clase)}`)
	if not okAlias then
		elegir("Profeta")
	end
	DataManager.AddExperience(jugador, 10 ^ 9)
	task.wait(1)
	reiniciar()
	local x = c()
	if not x then
		comprobar("PRO-01", false, "sin personaje")
		return
	end
	local cf = x.Raiz.CFrame
	local modelo = Instance.new("Model")
	modelo.Name = "QA_ProA"
	local raiz = Instance.new("Part")
	raiz.Name = "HumanoidRootPart"
	raiz.Size = Vector3.new(2, 2, 1)
	raiz.Anchored = true
	raiz.CFrame = cf * CFrame.new(0, 0, -10) * CFrame.Angles(0, math.pi, 0)
	raiz.Parent = modelo
	local cabeza = Instance.new("Part")
	cabeza.Name = "Head"
	cabeza.Size = Vector3.new(1, 1, 1)
	cabeza.Anchored = true
	cabeza.CanCollide = false
	cabeza.CFrame = raiz.CFrame * CFrame.new(0, 1.5, 0)
	cabeza.Parent = modelo
	local hum = Instance.new("Humanoid")
	hum.Parent = modelo
	modelo.PrimaryPart = raiz
	modelo.Parent = workspace
	local A = CombatManager.RegistrarNpc(modelo, "QA_ProA", 10, Estadisticas.DeEnemigo(1000000, 20, 0))

	local function preparar()
		x = c()
		if not x then
			return
		end
		ProfetaManager.Limpiar(jugador)
		x.Raiz.CFrame = cf
		curarTodo(x)
		listoParaLanzar(x)
		CombatManager.FijarRecurso(x, 1)
		A.Humanoid.Health = A.Humanoid.MaxHealth
		task.wait(0.6)
		avisos()
	end
	local function usar(id: string, objetivo: Instance?)
		listoParaLanzar(x)
		cliente("Usar", idx[id], objetivo, nil)
		task.wait(0.4)
	end
	local function F(nombre: string): number
		return ProfetaManager.Familia(x, nombre)
	end
	local function aprox(a: number, b: number, tol: number?): boolean
		return math.abs(a - b) <= (tol or 0.01)
	end
	-- Costo medido sin la regeneración natural (que lo tapa en un jugador de
	-- nivel alto) y vida medida en combate (sin la regeneración de afuera).
	local function costoDe(fn: () -> ()): number
		local regen = x.Stats.RegenMana
		x.Stats.RegenMana = 0
		local m = x.Mana
		fn()
		local gasto = m - x.Mana
		x.Stats.RegenMana = regen
		return gasto
	end
	local function enCombate()
		munieco = A
		golpe(1, "Fisico")
	end

	-- 001 Golpe Rúnico: daño mágico, 3 de maná.
	preparar()
	local v0 = A.Humanoid.Health
	local g1 = costoDe(function()
		usar("PROFETA_001", A.Modelo)
		task.wait(0.6)
	end)
	comprobar("PRO-001", A.Humanoid.Health < v0 and aprox(g1, 3, 0.01), `daño {math.floor(v0 - A.Humanoid.Health)}, maná {string.format("%.2f", g1)}; avisos [{avisos()}]`)

	-- 002 Fuerza: sin selección cae en él; con un enemigo seleccionado se rechaza sin gastar.
	preparar()
	local g2 = costoDe(function()
		usar("PROFETA_002", A.Modelo)
	end)
	local rechazo = F("Ataque") == 0 and g2 == 0
	local av = avisos()
	usar("PROFETA_002")
	comprobar("PRO-002", rechazo and F("Ataque") == 15, `enemigo rechazado {tostring(rechazo)} [{av}], ataque +{F("Ataque")}`)

	-- 003–005, 007: su familia.
	for id, par in { PROFETA_003 = { "Poder", 15 }, PROFETA_004 = { "DefensaFisica", 15 }, PROFETA_005 = { "ResMagica", 15 }, PROFETA_007 = { "Precision", 0.10 } } do
		preparar()
		usar(id, x.Modelo)
		comprobar(`PRO-{string.sub(id, -3)}`, aprox(F(par[1] :: string), par[2] :: number), `{par[1]} {F(par[1] :: string)} (objetivo propio explícito); avisos [{avisos()}]`)
	end

	-- 006 Agilidad: movimiento ×1,10 por el motor, +5 pp de evasión.
	preparar()
	local ws0 = x.Humanoid.WalkSpeed
	usar("PROFETA_006")
	comprobar("PRO-006", aprox(x.Humanoid.WalkSpeed, ws0 * 1.1, 0.3) and aprox(F("Evasion"), 0.05), `movimiento {ws0} -> {x.Humanoid.WalkSpeed}, evasión {F("Evasion")}`)

	-- 008 Vitalidad: vida máxima ×1,10 sin curar (vida absoluta).
	preparar()
	local max0 = x.Humanoid.MaxHealth
	enCombate()
	x.Humanoid.Health = max0 * 0.5
	local h0 = x.Humanoid.Health
	usar("PROFETA_008")
	task.wait(0.3)
	comprobar("PRO-008", aprox(x.Humanoid.MaxHealth, max0 * 1.1, 1) and aprox(x.Humanoid.Health, h0, 1), `máxima {math.floor(max0)} -> {math.floor(x.Humanoid.MaxHealth)}, vida {math.floor(h0)} -> {math.floor(x.Humanoid.Health)}`)
	-- Al terminar vuelve, sin bajar de más ni curar.
	ProfetaManager.Limpiar(jugador)
	task.wait(0.3)
	comprobar("PRO-008b", aprox(x.Humanoid.MaxHealth, max0, 1) and x.Humanoid.Health <= x.Humanoid.MaxHealth, `al quitar: máxima {math.floor(x.Humanoid.MaxHealth)}, vida {math.floor(x.Humanoid.Health)}`)

	-- 009: con Fuerza (15) y Aura de Fuerza (20) vale 20, no 35.
	preparar()
	usar("PROFETA_002")
	usar("PROFETA_009")
	comprobar("PRO-009", F("Ataque") == 20, `ataque +{F("Ataque")}`)

	-- 010.
	preparar()
	usar("PROFETA_010")
	comprobar("PRO-010", F("DefensaFisica") == 25, `defensa +{F("DefensaFisica")}`)

	-- 011 Inspiración: cura una vez y +30 % de poder.
	preparar()
	enCombate()
	x.Humanoid.Health = x.Humanoid.MaxHealth * 0.5
	local h11 = x.Humanoid.Health
	usar("PROFETA_011")
	local cura = x.Humanoid.Health - h11
	task.wait(1)
	local cura2 = x.Humanoid.Health - h11
	comprobar("PRO-011", cura >= 10 and math.abs(cura2 - cura) < 1 and F("Poder") == 30, `cura {math.floor(cura)} (después {math.floor(cura2)}), poder +{F("Poder")}`)

	-- 012.
	preparar()
	usar("PROFETA_012")
	comprobar("PRO-012", F("VelAtaque") == 15 and F("VelCasteo") == 15, `ataque {F("VelAtaque")}, casteo {F("VelCasteo")}`)

	-- 013 Concentración: −10 % al costo (Fuerza 12 -> 10,8) y maná propio.
	preparar()
	usar("PROFETA_013")
	local c13 = costoDe(function()
		usar("PROFETA_002")
	end)
	comprobar("PRO-013", c13 == math.floor(12 * 0.9) and F("RegenMana") == 20, `Fuerza costó {string.format("%.2f", c13)}, regeneración +{F("RegenMana")}`)

	-- 014–020 y 022, 024, 026–028: sus familias.
	local casos: { { any } } = {
		{ "PROFETA_014", "ResElemental", 0.2 },
		{ "PROFETA_015", "CritFisico", 0.05 },
		{ "PROFETA_016", "CritMagico", 0.05 },
		{ "PROFETA_017", "Ataque", 30 },
		{ "PROFETA_018", "Poder", 30 },
		{ "PROFETA_019", "ResMagica", 30 },
		{ "PROFETA_020", "RegenVida", 25 },
		{ "PROFETA_022", "DanioFinal", 15 },
		{ "PROFETA_024", "Precision", 0.15 },
		{ "PROFETA_026", "Ataque", 35 },
		{ "PROFETA_028", "Eficiencia", 30 },
	}
	for _, cs in casos do
		preparar()
		local id, fam, valor = cs[1] :: string, cs[2] :: string, cs[3] :: number
		usar(id)
		comprobar(`PRO-{string.sub(id, -3)}`, aprox(F(fam), valor), `{fam} {F(fam)}; avisos [{avisos()}]`)
	end

	-- 021 Purificación: quita un debuff disipable y acorta los nuevos.
	preparar()
	CombatManager.AplicarEfecto(A, x, { Tipo = "Ralentizar", Porcentaje = 40, Duracion = 20, Disipacion = { Nivel = 1, Disipable = true } } :: any, "QA")
	task.wait(0.2)
	local lento = x.Humanoid.WalkSpeed
	usar("PROFETA_021")
	local libre = x.Humanoid.WalkSpeed
	comprobar("PRO-021", libre > lento + 1 and F("ReduccionDebuff") == 25, `velocidad {lento} -> {libre}, protección {F("ReduccionDebuff")}`)

	-- 023 y 027: daño recibido −15 % (no se suman: 85 de 100).
	preparar()
	usar("PROFETA_023")
	usar("PROFETA_027")
	munieco = A
	local p23 = golpe(100, "Fisico")
	comprobar("PRO-023", p23 >= 80 and p23 <= 86 and F("Mitigacion") == 15, `perdió {p23} de 100 (defensa incluida)`)
	comprobar("PRO-027", aprox(F("VidaMax"), 25) and F("DefensaFisica") == 35, `vida +{F("VidaMax")}, defensa +{F("DefensaFisica")}`)

	-- 025 Avatar: bendición nueva ×1,25 y a mitad de costo; al terminar vuelve a la base.
	preparar()
	usar("PROFETA_025")
	local c25 = costoDe(function()
		usar("PROFETA_002")
	end)
	local conAvatar = F("Ataque")
	ProfetaManager.TerminarAvatar(x)
	task.wait(0.2)
	comprobar("PRO-025", aprox(conAvatar, 18.75) and aprox(c25, 6, 0.01) and F("Ataque") == 15, `ataque +{conAvatar} -> +{F("Ataque")}, Fuerza costó {string.format("%.1f", c25)}`)

	-- 029 Pacto: +50 % de lo que queda, una sola vez; protege de disipar.
	preparar()
	usar("PROFETA_002")
	usar("PROFETA_009")
	local function hastaDe(skill: string): number
		for _, a in ProfetaManager.Aplicaciones(x) do
			if a.Skill == skill then
				return a.Hasta
			end
		end
		return 0
	end
	local t0 = CombatManager.Ahora()
	local h2 = hastaDe("PROFETA_002")
	local h9 = hastaDe("PROFETA_009")
	usar("PROFETA_029")
	local t1 = CombatManager.Ahora()
	local h2b = hastaDe("PROFETA_002")
	local esperado = h2 + 0.5 * (h2 - t1)
	usar("PROFETA_029")
	local h2c = hastaDe("PROFETA_002")
	local auraIgual = aprox(hastaDe("PROFETA_009"), h9, 0.01)
	local quitadas = ProfetaManager.Disipar(x, 5)
	local _ = t0
	comprobar("PRO-029", aprox(h2b, esperado, 0.6) and aprox(h2c, h2b, 0.01) and auraIgual and quitadas == 1 and F("Ataque") == 15, `Fuerza {string.format("%.1f", h2 - t1)} s -> +{string.format("%.1f", h2b - h2)}, segundo Pacto +{string.format("%.2f", h2c - h2b)}, aura sin cambio {tostring(auraIgual)}, disipadas {quitadas} (la protegida quedó)`)

	-- 030 Legado: el Profeta es de soporte.
	preparar()
	usar("PROFETA_030")
	comprobar("PRO-030", F("CuraHecha") == 20 and F("RegenMana") == 30 and F("Eficiencia") == 15 and F("Ataque") == 0, `cura +{F("CuraHecha")}, maná +{F("RegenMana")}, costo −{F("Eficiencia")}, ataque {F("Ataque")}; efectos [{listaEfectos(x)}]`)

	-- Bendiciones de 10 min (031–062): sin Party caen en él; un enemigo
	-- seleccionado se rechaza sin gastar.
	preparar()
	local g31 = costoDe(function()
		usar("PROFETA_031", A.Modelo)
	end)
	local rechazo31 = F("Ataque") == 0 and g31 == 0
	usar("PROFETA_031")
	local hasta31 = 0
	for _, a in ProfetaManager.Aplicaciones(x) do
		if a.Skill == "PROFETA_031" then
			hasta31 = a.Hasta - CombatManager.Ahora()
		end
	end
	comprobar("PRO-031", rechazo31 and F("Ataque") == 15 and hasta31 > 590, `enemigo rechazado {tostring(rechazo31)}, ataque +{F("Ataque")}, dura {math.floor(hasta31)} s`)

	local familias10: { { any } } = {
		{ "PROFETA_032", "DefensaFisica", 15 },
		{ "PROFETA_034", "ResisteInterrupcion", 0.3 },
		{ "PROFETA_035", "CritFisico", 0.05 },
		{ "PROFETA_038", "RegenVida", 20 },
		{ "PROFETA_039", "Res_Agua", 0.15 },
		{ "PROFETA_040", "VelCasteo", 20 },
		{ "PROFETA_041", "VelAtaque", 20 },
		{ "PROFETA_042", "DanioCritico", 30 },
		{ "PROFETA_043", "Precision", 0.08 },
		{ "PROFETA_047", "ResMagica", 20 },
		{ "PROFETA_048", "Evasion", 0.04 },
		{ "PROFETA_049", "ResSangrado", 30 },
		{ "PROFETA_052", "Res_Fuego", 0.15 },
		{ "PROFETA_053", "Res_Aire", 0.15 },
		{ "PROFETA_054", "Res_Veneno", 0.15 },
		{ "PROFETA_059", "Res_Tierra", 0.1 },
		{ "PROFETA_060", "ResCancel", 0.5 },
		{ "PROFETA_061", "Res_Oscuridad", 0.15 },
	}
	for _, cs in familias10 do
		preparar()
		local id, fam, valor = cs[1] :: string, cs[2] :: string, cs[3] :: number
		usar(id)
		comprobar(`PRO-{string.sub(id, -3)}`, aprox(F(fam), valor), `{fam} {F(fam)}; avisos [{avisos()}]`)
	end

	-- 033 Wind Walk: movimiento ×1,2.
	preparar()
	local ws33 = x.Humanoid.WalkSpeed
	usar("PROFETA_033")
	comprobar("PRO-033", aprox(x.Humanoid.WalkSpeed, ws33 * 1.2, 0.3), `movimiento {ws33} -> {x.Humanoid.WalkSpeed}`)

	-- 036 Mental Shield: sin él el sueño entra y el daño lo corta; con él se
	-- resiste a veces.
	preparar()
	CombatManager.Dormir(x, 3)
	local dormido = (x.DormidoHasta or 0) > CombatManager.Ahora()
	munieco = A
	golpe(1, "Fisico")
	local desperto = (x.DormidoHasta or 0) <= CombatManager.Ahora() and x.AturdidoHasta <= CombatManager.Ahora() + 0.05
	usar("PROFETA_036")
	local resistidos = 0
	for _ = 1, 40 do
		x.DormidoHasta, x.MiedoHasta, x.AturdidoHasta = 0, 0, 0
		CombatManager.Asustar(x, 1)
		if (x.MiedoHasta or 0) <= CombatManager.Ahora() then
			resistidos += 1
		end
	end
	x.DormidoHasta, x.MiedoHasta, x.AturdidoHasta, x.Estado = 0, 0, 0, "Idle"
	comprobar("PRO-036", dormido and desperto and resistidos >= 6 and resistidos <= 28, `durmió {tostring(dormido)}, despertó con daño {tostring(desperto)}, resistió {resistidos}/40 con el escudo`)

	-- 037 Kiss of Eva: el doble de aire.
	preparar()
	local Respiracion = require(Systems.Respiracion)
	local _, aire0 = Respiracion.Estado(jugador)
	usar("PROFETA_037")
	local _, aire1 = Respiracion.Estado(jugador)
	comprobar("PRO-037", aprox(aire1, aire0 * 2, 0.01), `aire máximo {aire0} -> {aire1} s`)

	-- 044 y 045: vida y maná máximos ×1,15 sin regalar nada.
	preparar()
	enCombate()
	local v44, m45 = x.Humanoid.MaxHealth, x.Stats.ManaMax
	x.Humanoid.Health = v44 * 0.5
	local h44 = x.Humanoid.Health
	usar("PROFETA_044")
	usar("PROFETA_045")
	task.wait(0.3)
	comprobar("PRO-044", aprox(x.Humanoid.MaxHealth, v44 * 1.15, 1) and aprox(x.Humanoid.Health, h44, 1), `vida máxima {math.floor(v44)} -> {math.floor(x.Humanoid.MaxHealth)}, vida {math.floor(h44)} -> {math.floor(x.Humanoid.Health)}`)
	comprobar("PRO-045", aprox(x.Stats.ManaMax, m45 * 1.15, 1), `maná máximo {math.floor(m45)} -> {math.floor(x.Stats.ManaMax)}`)

	-- 046 Berserker Spirit: suma y resta.
	preparar()
	usar("PROFETA_046")
	comprobar("PRO-046", F("Poder") == 16 and F("Pen_Defensa") == 10 and aprox(F("Pen_Evasion"), 0.04), `poder +{F("Poder")}, defensa −{F("Pen_Defensa")}, evasión −{F("Pen_Evasion")}`)

	-- 050 Vitalize: quita el sangrado y cura.
	preparar()
	enCombate()
	CombatManager.AplicarEfecto(A, x, { Tipo = "DanioTiempo", Escuela = "Fisico", Base = 1, Escala = "Ataque", Factor = 0, Duracion = 20, Intervalo = 1 } :: any, "QA")
	x.Humanoid.Health = x.Humanoid.MaxHealth * 0.5
	local h50 = x.Humanoid.Health
	local antes50 = #x.Periodicos
	usar("PROFETA_050")
	comprobar("PRO-050", antes50 >= 1 and #x.Periodicos == 0 and x.Humanoid.Health > h50, `periódicos {antes50} -> {#x.Periodicos}, vida {math.floor(h50)} -> {math.floor(x.Humanoid.Health)}`)

	-- 051 Return: en combate no; afuera, a la ciudad (punto neutral) tras 5 s.
	preparar()
	local spawnNeutral: BasePart? = nil
	for _, o in workspace:GetDescendants() do
		if o:IsA("SpawnLocation") and o.Enabled and o.Neutral then
			spawnNeutral = o
			break
		end
	end
	if spawnNeutral then
		enCombate()
		usar("PROFETA_051")
		local avisoCombate = avisos()
		x.UltimoCombate = 0
		x.Raiz.CFrame = cf * CFrame.new(40, 0, 0)
		task.wait(0.5)
		listoParaLanzar(x)
		cliente("Usar", idx["PROFETA_051"], nil, nil)
		task.wait(5.8)
		local d51 = (x.Raiz.Position - spawnNeutral.Position).Magnitude
		comprobar("PRO-051", string.find(avisoCombate, "combate") ~= nil and d51 < 12, `en combate: [{avisoCombate}], después a {math.floor(d51)} studs del punto neutral`)
		x.Raiz.CFrame = cf
	else
		caso("PRO-051", "NO_APLICA", "el place de QA no tiene un SpawnLocation neutral")
	end

	-- 055 Resist Shock: aturdir 2 s dura 1,4 s.
	preparar()
	usar("PROFETA_055")
	x.InmuneAturdirHasta = 0
	local t55 = CombatManager.Ahora()
	CombatManager.Aturdir(x, 2)
	local dur55 = x.AturdidoHasta - t55
	x.AturdidoHasta, x.Estado = 0, "Idle"
	comprobar("PRO-055", aprox(dur55, 2 * 0.7 * x.ReduccionAturdir, 0.05), `aturdimiento de 2 s duró {string.format("%.2f", dur55)} s`)

	-- 056 Holy Weapon: un golpe físico contra quien es inmune a lo Sagrado no entra.
	preparar()
	A.Modelo:SetAttribute("ResistenciaSagrado", 1)
	local golpeFisico = { Tipo = "Danio", Escuela = "Fisico", Base = 50, Escala = "Ataque", Factor = 0 } :: any
	local va56 = A.Humanoid.Health
	CombatManager.AplicarEfecto(x, A, golpeFisico, "QA")
	local sinArma = va56 - A.Humanoid.Health
	usar("PROFETA_056")
	local vb56 = A.Humanoid.Health
	CombatManager.AplicarEfecto(x, A, golpeFisico, "QA")
	local conArma = vb56 - A.Humanoid.Health
	A.Modelo:SetAttribute("ResistenciaSagrado", nil)
	comprobar("PRO-056", sinArma > 0 and conArma == 0, `sin el arma sagrada quitó {math.floor(sinArma)}, con ella {math.floor(conArma)} (inmune a Sagrado)`)

	-- 057 y 058 se excluyen.
	preparar()
	usar("PROFETA_057")
	local a57 = F("Ataque")
	usar("PROFETA_058")
	comprobar("PRO-057", a57 == 25 and F("Ataque") == 0 and F("DefensaFisica") == 25, `Greater Might +{a57}; con Greater Shield ataque +{F("Ataque")}, defensa +{F("DefensaFisica")}`)

	-- 062 Counter Critical: menos daño crítico y un golpe fuerte lo dispara.
	preparar()
	usar("PROFETA_062")
	munieco = A
	golpe(x.Humanoid.MaxHealth * 0.15, "Fisico")
	comprobar("PRO-062", F("DefensaCritico") == 30 and ProfetaManager.ContraCriticoActivo(x), `defensa crítica −{F("DefensaCritico")} %, disparado {tostring(ProfetaManager.ContraCriticoActivo(x))}`)

	-- Ventana de buffs recibidos e íconos (cliente real).
	preparar()
	usar("PROFETA_031")
	usar("PROFETA_041")
	usar("PROFETA_017")
	task.wait(1)
	local vb = cliente("BuffsRecibidos")
	local ic = cliente("IconosTarjetas")
	local okV = typeof(vb) == "table" and vb.Existe == true and vb.Visible == true and (vb.ConGlifo or 0) >= 3
	comprobar("PRO-UI1", okV, `ventana {HttpService:JSONEncode(vb)}`)
	comprobar("PRO-UI2", typeof(ic) == "table" and (ic.Pixeles or 0) >= 1, `íconos en pantalla {HttpService:JSONEncode(ic)}`)

	-- Morir quita todo.
	preparar()
	usar("PROFETA_017")
	usar("PROFETA_027")
	x.Humanoid.Health = 0
	task.wait(1)
	comprobar("PRO-31", #ProfetaManager.Aplicaciones(x) == 0, `quedaron {#ProfetaManager.Aplicaciones(x)}`)
	reiniciar()

	modelo:Destroy()
end

------------------------------------------------------------------------
-- Barra de casteo sobre la cabeza (pedido del 25/12): -Solo BarraCasteo.
-- Un casteo que sale y otro que se corta moviéndose, leyendo la barra en el
-- cliente a mitad de camino.
------------------------------------------------------------------------

local function barraCasteo()
	local MagoElementalConfig = require(Configs.MagoElementalConfig)
	elegir("MagoElemental")
	DataManager.AddExperience(jugador, 10 ^ 9)
	task.wait(1)
	reiniciar()
	local x = c()
	if not x then
		comprobar("BAR-00", false, "Mago Elemental listo")
		return
	end
	local d = DataManager.GetData(jugador)
	DataManager.Consagrar(jugador, "FIRE", DataManager.EstadoElemental(d).Generacion)
	task.wait(1.5)
	-- La de fuego con el casteo más largo contra un enemigo.
	local h: any = nil
	for _, id in MagoElementalConfig.De("FIRE") do
		for _, hh in MagoElementalConfig.Habilidades do
			if hh.Id == id and hh.TiempoCasteo >= 1 and hh.Objetivo ~= "Aliado" and hh.Objetivo ~= "Propio" and hh.Objetivo ~= "AreaAliados" then
				if not h or hh.TiempoCasteo > h.TiempoCasteo then
					h = hh
				end
			end
		end
	end
	comprobar("BAR-00", h ~= nil, `habilidad de prueba {if h then h.Nombre .. " (" .. h.TiempoCasteo .. " s)" else "ninguna"}`)
	if not h then
		return
	end
	local cf = x.Raiz.CFrame
	munieco = crearMunieco("QA_MuniecoBarra", 16)
	local function lanzar()
		x = c()
		if not x then
			return
		end
		x.Raiz.CFrame = cf
		curarTodo(x)
		listoParaLanzar(x)
		CombatManager.FijarRecurso(x, 1)
		cliente("Usar", MagoElementalConfig.IndiceDe(h.Id), munieco.Modelo, munieco.Raiz.Position)
	end
	local T = h.TiempoCasteo

	-- 1. Sale.
	lanzar()
	task.wait(T * 0.3)
	local a = cliente("BarraCasteo")
	task.wait(T * 0.4)
	local b = cliente("BarraCasteo")
	local function enc(_: any, v: any): string
		return HttpService:JSONEncode(v)
	end
	comprobar(
		"BAR-01",
		typeof(a) == "table" and a.Existe == true and a.Estado == "Casteando" and a.Ancla == "Head" and a.Nombre == h.Nombre,
		`a los {T * 0.3} s se ve sobre la cabeza con el nombre: {enc(HttpService, a)}`
	)
	comprobar(
		"BAR-02",
		typeof(a) == "table" and typeof(b) == "table" and a.Progreso > 0.1 and a.Progreso < 0.55 and b.Progreso > a.Progreso and b.Progreso < 0.95,
		`se llena de a poco: {tostring(a and a.Progreso)} → {tostring(b and b.Progreso)}; tiempo {tostring(a and a.Tiempo)} → {tostring(b and b.Tiempo)}`
	)
	task.wait(T * 0.3 + 0.25)
	local fin = cliente("BarraCasteo")
	comprobar(
		"BAR-03",
		typeof(fin) == "table" and (fin.Existe == false or (fin.Estado == "Completo" and fin.Progreso >= 0.999)),
		`al salir el hechizo queda llena y se apaga: {enc(HttpService, fin)}`
	)
	task.wait(1)
	local nada = cliente("BarraCasteo")
	comprobar("BAR-04", typeof(nada) == "table" and nada.Existe == false, `después no queda nada: {enc(HttpService, nada)}`)

	-- 2. Se corta al moverse.
	task.wait(1)
	lanzar()
	task.wait(T * 0.35)
	x = c()
	if x then
		x.Raiz.CFrame = cf * CFrame.new(8, 0, 0)
	end
	task.wait(0.25)
	local corte = cliente("BarraCasteo")
	comprobar(
		"BAR-05",
		typeof(corte) == "table" and corte.Existe == true and corte.Estado == "Interrumpido" and corte.Nombre == "Interrumpido" and corte.Progreso < 0.8,
		`al moverse se corta y lo dice: {enc(HttpService, corte)}; avisos [{avisos()}]`
	)
	task.wait(1.2)
	local nada2 = cliente("BarraCasteo")
	comprobar("BAR-06", typeof(nada2) == "table" and nada2.Existe == false, `y se apaga: {enc(HttpService, nada2)}`)
end

------------------------------------------------------------------------
-- Gemas, Joyería y equipo de 18 ranuras (pedido del 25/12): -Solo Gemas
------------------------------------------------------------------------

local function gemasJoyeria()
	local CollectionServiceG = game:GetService("CollectionService")
	local AntiCheatG = require(Systems.AntiCheat)
	local Economia = Systems:WaitForChild("Economia")
	local RecoleccionManager = require(Economia.RecoleccionManager)
	local CraftingManager = require(Economia.CraftingManager)
	local ProfesionesConfig = require(Configs.ProfesionesConfig)
	local GemasConfig = require(Configs.GemasConfig)
	local ItemCatalog = require(Configs.ItemCatalog)
	local ItemRarityConfig = require(Configs.ItemRarityConfig)

	-- El place de QA no tiene mapa: piso bajo los nodos y las estaciones de prueba.
	local piso = Instance.new("Part")
	piso.Name = "QA_PisoGemas"
	piso.Anchored = true
	piso.Size = Vector3.new(160, 1, 140)
	piso.CFrame = CFrame.new(90, -0.5, -50)
	piso.Parent = workspace

	local function contar(itemId: string): number
		local d = DataManager.GetData(jugador)
		local n = 0
		if d then
			for _, it in d.Inventario.Slots do
				if it.ItemId == itemId then
					n += it.Cantidad
				end
			end
		end
		return n
	end
	local function uidDe(itemId: string, excluir: { [string]: boolean }?): string?
		local d = DataManager.GetData(jugador)
		if d then
			for _, it in d.Inventario.Slots do
				if it.ItemId == itemId and not (excluir and excluir[it.Uid]) then
					return it.Uid
				end
			end
		end
		return nil
	end
	-- XP acumulada total (la de los niveles ya pasados más la del nivel actual):
	-- subir de nivel deja Xp en lo que sobra.
	local function xp(prof: string): number
		local d = DataManager.GetData(jugador)
		local p = d and d.Profesiones[prof]
		if not p then
			return 0
		end
		local total = p.Xp
		for n = 1, p.Nivel - 1 do
			total += CraftingManager.XpPorNivel(n)
		end
		return total
	end
	local function veta(id: string): BasePart?
		for _, n in CollectionServiceG:GetTagged("NodoRecoleccion") do
			if n:IsA("BasePart") and n:GetAttribute("Nodo") == GemasConfig.IdVeta(id) then
				return n
			end
		end
		return nil
	end
	local function irA(pos: Vector3)
		AntiCheatG.Mover(jugador, CFrame.new(pos + Vector3.new(3, 3, 0)))
		task.wait(2)
	end
	local function avisos(): string
		local r = cliente("Avisos")
		return if typeof(r) == "table" and typeof(r.Lista) == "table" then table.concat(r.Lista, " | ") else ""
	end
	local function promptEncendido(n: BasePart): boolean
		local pp = n:FindFirstChildOfClass("ProximityPrompt")
		return pp ~= nil and pp.Enabled
	end

	-- GEM-00: las vetas de prueba con su cartel y su nivel.
	local gemas = 0
	for _, n in CollectionServiceG:GetTagged("NodoRecoleccion") do
		local id = n:GetAttribute("Nodo")
		local def = if typeof(id) == "string" then ProfesionesConfig.Nodos[id] else nil
		if def and def.ProbabilidadExito and promptEncendido(n :: BasePart) then
			gemas += 1
		end
	end
	local diamante = veta("Diamante")
	local ppD = diamante and diamante:FindFirstChildOfClass("ProximityPrompt")
	comprobar(
		"GEM-00",
		gemas >= 11 and ppD ~= nil and string.find(ppD.ObjectText, "nivel 100", 1, true) ~= nil,
		`{gemas} vetas de gema encendidas; cartel del diamante: {tostring(ppD and ppD.ObjectText)}`
	)

	-- GEM-NIVEL-BAJO: con Minería 1 el diamante se rechaza diciendo por qué (E real).
	cliente("Avisos")
	if diamante then
		irA(diamante.Position)
		local r = cliente("Mantener", diamante.Position, 0.3)
		task.wait(1)
		local texto = avisos()
		comprobar(
			"GEM-NIVEL-BAJO",
			string.find(texto, "Necesitás nivel 50 de Minería (piedra de nivel 100)", 1, true) ~= nil,
			`E sobre {tostring(r and r.Nombre)} con Minería {DataManager.NivelProfesion(jugador, "Mineria")}: avisos [{texto}]`
		)
	end

	-- GEM-EXITO: la pómez (100%) da su bruto, agota la veta y da toda la XP.
	local pomez = veta("PiedraPomez")
	if pomez then
		local defP = ProfesionesConfig.Nodos.VetaPiedraPomez
		local antes, xp0 = contar("PiedraPomezBruto"), xp("Mineria")
		RecoleccionManager.Entregar(jugador, pomez, defP)
		task.wait(0.3)
		comprobar(
			"GEM-EXITO",
			contar("PiedraPomezBruto") == antes + 1 and xp("Mineria") - xp0 == defP.Xp and not promptEncendido(pomez),
			`Piedra pómez en bruto {antes} → {contar("PiedraPomezBruto")}; XP +{xp("Mineria") - xp0} (esperado {defP.Xp}); veta agotada {tostring(not promptEncendido(pomez))}`
		)
	end

	-- GEM-FALLA: el diamante, forzado a fallar: nada, veta agotada, media XP, aviso.
	if diamante then
		local defD = ProfesionesConfig.Nodos.VetaDiamante
		cliente("Avisos")
		local antes, xp0 = contar("DiamanteBruto"), xp("Mineria")
		RecoleccionManager.ForzarExtraccion(false)
		RecoleccionManager.Entregar(jugador, diamante, defD)
		task.wait(0.5)
		local texto = avisos()
		local esperadoXp = math.floor(defD.Xp * GemasConfig.Extraccion.XpSiFalla)
		comprobar(
			"GEM-FALLA",
			contar("DiamanteBruto") == antes
				and not promptEncendido(diamante)
				and xp("Mineria") - xp0 == esperadoXp
				and string.find(texto, "falló", 1, true) ~= nil
				and string.find(texto, "2%", 1, true) ~= nil,
			`Diamante en bruto {antes} → {contar("DiamanteBruto")}; veta agotada {tostring(not promptEncendido(diamante))}; XP +{xp("Mineria") - xp0} (esperado {esperadoXp}); avisos [{texto}]`
		)
	end

	-- GEM-SALE: una veta alta forzada a salir da su piedra (una sola, sin extra por nivel).
	local crisoberilo = veta("Crisoberilo")
	if crisoberilo then
		local antes = contar("CrisoberiloBruto")
		RecoleccionManager.ForzarExtraccion(true)
		RecoleccionManager.Entregar(jugador, crisoberilo, ProfesionesConfig.Nodos.VetaCrisoberilo)
		task.wait(0.3)
		comprobar(
			"GEM-SALE",
			contar("CrisoberiloBruto") == antes + 1,
			`Crisoberilo en bruto {antes} → {contar("CrisoberiloBruto")} (chance real {math.floor(
				ProfesionesConfig.Nodos.VetaCrisoberilo.ProbabilidadExito :: number * 1000 + 0.5
			) / 10}%)`
		)
	end

	-- GEM-NIVEL-ALTO: con Minería 50 la misma E ya no pide nivel.
	DataManager.AddXpProfesion(jugador, "Mineria", 10 ^ 9, ProfesionesConfig.NivelMaximo, CraftingManager.XpPorNivel)
	local peridoto = veta("Peridoto")
	if peridoto then
		irA(peridoto.Position)
		cliente("Avisos")
		cliente("Mantener", peridoto.Position, 0.3)
		task.wait(1)
		local texto = avisos()
		comprobar(
			"GEM-NIVEL-ALTO",
			DataManager.NivelProfesion(jugador, "Mineria") == 50 and string.find(texto, "Necesitás nivel", 1, true) == nil,
			`Minería {DataManager.NivelProfesion(jugador, "Mineria")}, E sobre la Veta de Peridoto (nivel 81): avisos [{texto}]`
		)
	end

	-- Joyería, en la Mesa de Joyero de prueba (CraftingManager la pone a 110,-40).
	local mesa: BasePart? = nil
	for _, e in CollectionServiceG:GetTagged("EstacionCrafteo") do
		if e:IsA("BasePart") and e:GetAttribute("Estacion") == "MesaJoyero" then
			mesa = e
		end
	end
	comprobar("JOY-00", mesa ~= nil, `Mesa de Joyero de prueba: {if mesa then mesa:GetFullName() else "no está"}`)
	if mesa then
		irA(mesa.Position)
		DataManager.AddItem(jugador, "DiamanteBruto", 1, "Comun", nil)
		local r = cliente("Craftear", "TallarDiamante")
		comprobar(
			"JOY-NIVEL",
			typeof(r) == "table" and r.Success == false,
			`Tallar Diamante con Joyería {DataManager.NivelProfesion(jugador, "Joyeria")}: {HttpService:JSONEncode(r)}`
		)
		local b0, t0 = contar("PiedraPomezBruto"), contar("PiedraPomez")
		r = cliente("Craftear", "TallarPiedraPomez")
		task.wait(ProfesionesConfig.Recetas.TallarPiedraPomez.Tiempo + 1.5)
		comprobar(
			"JOY-TALLAR",
			typeof(r) == "table" and r.Success == true and contar("PiedraPomez") == t0 + 1 and contar("PiedraPomezBruto") == b0 - 1,
			`respuesta {HttpService:JSONEncode(r)}; bruto {b0} → {contar("PiedraPomezBruto")}, tallada {t0} → {contar("PiedraPomez")}`
		)
		DataManager.AddItem(jugador, "Hierro", 1, "Comun", nil)
		local a0 = contar("AnilloPiedraPomez")
		r = cliente("Craftear", "AnilloPiedraPomez")
		task.wait(ProfesionesConfig.Recetas.AnilloPiedraPomez.Tiempo + 1.5)
		comprobar(
			"JOY-ANILLO",
			typeof(r) == "table" and r.Success == true and contar("AnilloPiedraPomez") == a0 + 1,
			`respuesta {HttpService:JSONEncode(r)}; Anillo de Piedra pómez {a0} → {contar("AnilloPiedraPomez")}`
		)
	end

	-- EQ-MOCHILA: la ventana dibuja las 18 ranuras.
	local rm = cliente("RanurasMochila")
	comprobar(
		"EQ-MOCHILA",
		typeof(rm) == "table" and rm.Cantidad == 18,
		`ranuras dibujadas: {tostring(rm and rm.Cantidad)} [{tostring(rm and rm.Nombres)}]`
	)

	-- Defensa de base y un golpe mágico de referencia, sin joyas.
	local x = c()
	local munieco = crearMunieco("QA_MuniecoGemas", 6)
	local function golpeMagico(): number
		curarTodo(x)
		task.wait(0.2)
		local h0 = x.Humanoid.Health
		CombatManager.DanioArea(munieco, x, 5)
		task.wait(0.2)
		return h0 - x.Humanoid.Health
	end
	local defF0, defM0 = x.Stats.Defensa, x.Stats.DefensaMagica or x.Stats.Defensa
	local danio0 = golpeMagico()

	-- EQ-ANILLOS: 5 anillos por el remote real: los 4 primeros llenan Anillo1..4,
	-- el quinto reemplaza al primero.
	for _ = 1, 4 do
		DataManager.AddItem(jugador, "AnilloDiamante", 1, "Comun", nil)
	end
	local orden: { string } = {}
	local usados: { [string]: boolean } = {}
	local uidP = uidDe("AnilloPiedraPomez")
	if uidP then
		table.insert(orden, uidP)
		usados[uidP] = true
	end
	for _ = 1, 4 do
		local u = uidDe("AnilloDiamante", usados)
		if u then
			table.insert(orden, u)
			usados[u] = true
		end
	end
	local quinto = table.remove(orden, 1)
	table.insert(orden, quinto :: string) -- el de pómez va último: reemplaza al Anillo1
	for _, u in orden do
		cliente("Equipar", u)
		task.wait(0.3)
	end
	local eq = (DataManager.GetData(jugador) :: any).Equipamiento
	local function uidEn(s: string): string
		return if eq[s] then eq[s].Uid else "-"
	end
	comprobar(
		"EQ-ANILLOS",
		#orden == 5
			and uidEn("Anillo1") == orden[5]
			and uidEn("Anillo2") == orden[2]
			and uidEn("Anillo3") == orden[3]
			and uidEn("Anillo4") == orden[4]
			and uidDe("AnilloDiamante") == orden[1],
		`5 anillos equipados: Anillo1 {uidEn("Anillo1")}, 2 {uidEn("Anillo2")}, 3 {uidEn("Anillo3")}, 4 {uidEn("Anillo4")}; el primero volvió a la mochila {tostring(uidDe("AnilloDiamante") == orden[1])}`
	)

	-- EQ-ELEGIDA: soltado sobre el Anillo 3, va ahí (el que estaba vuelve a la mochila).
	local suelto = uidDe("AnilloDiamante")
	local antes3 = uidEn("Anillo3")
	if suelto then
		cliente("Equipar", suelto, "Anillo3")
		task.wait(0.4)
	end
	eq = (DataManager.GetData(jugador) :: any).Equipamiento
	local rAro = cliente("Equipar", uidDe("AnilloDiamante") or "", "Aro1")
	comprobar(
		"EQ-ELEGIDA",
		suelto ~= nil and uidEn("Anillo3") == suelto and uidDe("AnilloDiamante") == antes3 and eq.Aro1 == nil,
		`Anillo3 {antes3} → {uidEn("Anillo3")}; un anillo en el Aro 1: {HttpService:JSONEncode(rAro)}`
	)

	-- EQ-COLLAR: el collar va a su ranura.
	DataManager.AddItem(jugador, "CollarDiamante", 1, "Comun", nil)
	cliente("Equipar", uidDe("CollarDiamante") or "")
	task.wait(0.6)
	eq = (DataManager.GetData(jugador) :: any).Equipamiento
	comprobar(
		"EQ-COLLAR",
		eq.Collar ~= nil and eq.Collar.ItemId == "CollarDiamante",
		`Collar: {if eq.Collar then eq.Collar.ItemId else "vacío"}`
	)

	-- DEF-STATS: la joyería suma defensa mágica y no toca la física.
	task.wait(0.5)
	x = c()
	local esperado = 0
	for _, s in { "Anillo1", "Anillo2", "Anillo3", "Anillo4", "Aro1", "Aro2", "Collar", "Brazalete1", "Brazalete2" } do
		local it = eq[s]
		if it then
			local def = ItemCatalog[it.ItemId]
			local mult = ItemRarityConfig.Rarezas[it.Rareza].Multiplicador
			esperado += (def.DefensaMagica or 0) * mult
		end
	end
	local defM1 = x.Stats.DefensaMagica or x.Stats.Defensa
	comprobar(
		"DEF-STATS",
		math.abs(defM1 - (defM0 + esperado)) < 0.01 and x.Stats.Defensa == defF0,
		`defensa mágica {defM0} → {defM1} (esperado +{esperado}); física {defF0} → {x.Stats.Defensa}`
	)

	-- DEF-GOLPE: el mismo golpe mágico pega menos, en la proporción de la fórmula.
	local danio1 = golpeMagico()
	local razonEsperada = (100 + defM0) / (100 + defM1)
	local razon = if danio0 > 0 then danio1 / danio0 else 0
	comprobar(
		"DEF-GOLPE",
		danio0 > 0 and danio1 < danio0 and math.abs(razon - razonEsperada) < 0.03,
		`golpe mágico: {math.floor(danio0 * 10) / 10} sin joyas, {math.floor(danio1 * 10) / 10} con joyas (razón {math.floor(
			razon * 1000
		) / 1000}, esperada {math.floor(razonEsperada * 1000) / 1000})`
	)
	curarTodo(x)
end

local function ventanas()
	local CLAVE = { "Habilidades", "Inventario", "Personaje", "Talentos", "Misiones", "MapaMundo", "Comercio", "Crafteo", "Subastas" }
	elegir("Paladin")
	task.wait(1)
	local lista = cliente("VentanasLista")
	local faltan = {}
	for _, id in CLAVE do
		if not string.find("," .. tostring(lista and lista.Ids) .. ",", "," .. id .. ",", 1, true) then
			table.insert(faltan, id)
		end
	end
	comprobar(
		"VEN-01",
		typeof(lista) == "table" and #faltan == 0 and lista.ZonasMal == "" and lista.Total >= 25,
		`{lista and lista.Total} ventanas registradas; faltan [{table.concat(faltan, ",")}]; sin 8 bordes: [{lista and lista.ZonasMal}]`
	)
	-- Recorrido completo por cada ventana clave.
	for _, id in CLAVE do
		local r = cliente("VentanaRecorrido", id)
		comprobar(
			"VEN-REC-" .. id,
			typeof(r) == "table" and r.Error == nil and r.Fallas == "",
			if typeof(r) == "table"
				then `{r.Error or ""}{r.Fallas ~= "" and r.Fallas or "bordes, esquinas, 8 redimensiones, maximizar/restaurar, 3 reaperturas (conexiones " .. tostring(r.Conexiones) .. "), cancelar y cerrar durante el arrastre"}`
				else "sin respuesta"
		)
	end
	-- Resoluciones (área forzada) con varias abiertas a la vez.
	local res = cliente("VentanaResoluciones", CLAVE)
	comprobar("VEN-RES", typeof(res) == "table" and res.Fallas == "", `9 resoluciones con 9 ventanas abiertas: {res and res.Fallas ~= "" and res.Fallas or "todas dentro"}`)
	-- Persistencia: un arrastre de 300 eventos = un guardado; queda en el perfil.
	-- Antes se espera a que se vacíe lo pendiente de las pruebas anteriores.
	esperar(function()
		local p = cliente("VentanaPendientes")
		return typeof(p) == "table" and p.Pendientes == 0
	end, 10)
	task.wait(2)
	local cambios = 0
	local con = DataManager.DatosCambiados:Connect(function(p: Player, seccion: string)
		if p == jugador and seccion == "Ajustes" then
			cambios += 1
		end
	end)
	cliente("VentanaMover", "Inventario", -137, 61, 300)
	task.wait(2.5)
	con:Disconnect()
	local d = DataManager.GetData(jugador)
	local guardada = d and d.Ajustes.Ventanas and d.Ajustes.Ventanas.Escritorio and d.Ajustes.Ventanas.Escritorio.Inventario
	comprobar(
		"VEN-PER-01",
		guardada ~= nil and cambios == 1,
		`300 eventos de arrastre → {cambios} escritura(s) al perfil; guardada {guardada and string.format("X %.3f Y %.3f W %.3f H %.3f", guardada.X, guardada.Y, guardada.W, guardada.H) or "nada"}`
	)
	cliente("VentanaCerrar", "Inventario")
	-- Reconexión simulada: el personaje se reinicia y la ventana vuelve a su lugar.
	local antes = cliente("VentanaEstado", "Inventario")
	reiniciar()
	local abierta = cliente("VentanaMover", "Inventario", 0, 0, 1)
	comprobar(
		"VEN-PER-02",
		typeof(antes) == "table" and typeof(abierta) == "table" and abierta.Geo and antes.Geo
			and math.abs(abierta.Geo.X - antes.Geo.X) < 1 and math.abs(abierta.Geo.W - antes.Geo.W) < 1,
		`Después de reiniciar el personaje: X {abierta and abierta.Geo and math.floor(abierta.Geo.X)} (antes {antes and antes.Geo and math.floor(antes.Geo.X)})`
	)
	cliente("VentanaCerrar", "Inventario")
	-- Escala del HUD: las ventanas siguen dentro con cada valor permitido.
	local escalas = {}
	for _, e in { 0.75, 0.85, 1.15, 1.3, 1 } do
		DataManager.SetAjuste(jugador, "EscalaUI", e)
		task.wait(0.3)
		local r = cliente("VentanaRecorrido", "Personaje")
		if typeof(r) ~= "table" or r.Fallas ~= "" then
			table.insert(escalas, `{e}: {r and r.Fallas}`)
		end
	end
	comprobar("VEN-ESC", #escalas == 0, `EscalaUI 0,75…1,3: {#escalas == 0 and "movible, redimensionable y dentro con cada una" or table.concat(escalas, " | ")}`)
	-- Foco y orden visual.
	local f = cliente("VentanaFoco")
	comprobar(
		"VEN-FOCO",
		typeof(f) == "table" and f.Primero and f.Despues and f.Banda and f.Muerte > 89 and f.Arrastre > 89,
		`Órdenes {f and f.Ordenes}; muerte {f and f.Muerte}, arrastre de tarjetas {f and f.Arrastre}`
	)
	-- Contenido responsivo.
	local c = cliente("VentanaContenido")
	comprobar("VEN-CONT", typeof(c) == "table" and c.Fallas == "", `{c and c.Fallas ~= "" and c.Fallas .. " · " or ""}{c and c.Detalle}`)
	-- Modo ajuste (mando y teclado): toma el mando y lo devuelve.
	local aj = cliente("VentanaAjuste", "Talentos")
	comprobar(
		"VEN-AJUSTE",
		typeof(aj) == "table" and aj.Activa == "Ventanas" and aj.Ayuda and aj.Despues ~= "Ventanas",
		`Interfaz modal durante el ajuste: {aj and aj.Activa}; ayuda visible {aj and tostring(aj.Ayuda)}; después: {aj and aj.Despues}`
	)
	-- Organización rápida (orden del 21/12).
	local pr = cliente("VentanaPresets", CLAVE)
	comprobar(
		"VEN-PRESETS",
		typeof(pr) == "table" and pr.Fallas == "",
		`7 presets × 4 resoluciones × {#CLAVE} ventanas, un solo botón ⋮, X siempre visible: {pr and pr.Fallas ~= "" and pr.Fallas or "todo dentro"} · Talentos en 1024×732: {pr and pr.Medidas}`
	)
	local lado = cliente("VentanaLadoALado", "Talentos", "Misiones")
	comprobar(
		"VEN-LADO",
		typeof(lado) == "table" and lado.SinPisar == true and lado.Dentro == true,
		`Tablet 1024×732: Talentos a la izquierda {lado and lado.A and math.floor(lado.A.W) or "?"} de ancho, Misiones a la derecha desde {lado and lado.B and math.floor(lado.B.X) or "?"}; sin pisarse {tostring(lado and lado.SinPisar)}`
	)
	for _, caso_ in { { "VEN-MENU", nil }, { "VEN-MENU-TEL", Vector2.new(390, 808) } } do
		local m = cliente("VentanaMenu", "Personaje", caso_[2])
		comprobar(
			caso_[1],
			typeof(m) == "table" and m.Dentro == true and m.CerroAlCerrar == true and m.CerroConBoton == true and typeof(m.Items) == "string",
			`{if caso_[2] then "Área de teléfono 390×808 (Studio no es táctil: clase escritorio)" else "Pantalla de Studio"}: menú {m and m.Tam} dentro {tostring(m and m.Dentro)}; dispositivo {m and m.Dispositivo}; entradas: {m and m.Items}; se cierra al cerrar la ventana {tostring(m and m.CerroAlCerrar)} y con ⋮ {tostring(m and m.CerroConBoton)}`
		)
	end
	for _, idc in { "Personaje", "Chatdevoz" } do
		local cu = cliente("VentanaClicUnico", idc)
		comprobar(
			"VEN-CLIC-UNICO-" .. idc,
			typeof(cu) == "table"
				and cu.Receptores == 1
				and cu.Max == false
				and cu.Igual == true
				and cu.TextoBoton == ""
				and cu.Puntos == 3
				and cu.Recorta == true
				and cu.Reusados == 3,
			`{idc} en compacto ({cu and cu.Tam}): debajo del título {cu and cu.Debajo} objetos de la ventana y {cu and cu.Receptores} receptor del clic; el mismo clic entregado dos veces no maximiza ({tostring(cu and cu.Max == false)}) ni cambia tamaño ni lugar ({tostring(cu and cu.Igual)}); botón de tres puntos dibujado ({cu and cu.Puntos} puntos, texto «{cu and cu.TextoBoton}»); contenido recortado {tostring(cu and cu.Recorta)}; con el mismo objeto de entrada en 3 clics separados (como el mouse de Roblox) empezaron {cu and cu.Reusados} arrastres de 3`
		)
	end
	local bk = cliente("BarrasK")
	if typeof(bk) == "table" and bk.Pasos then
		for _, p in bk.Pasos do
			comprobar("BAR-K-" .. p.Nombre, p.Ok == true, `Arrastrar entre K y la barra: {p.Detalle}`)
		end
	else
		caso("BAR-K", "FALLA", "No se pudo probar: " .. tostring(bk and bk.Error))
	end
	local dc = cliente("VentanaDobleClic", "Personaje")
	comprobar(
		"VEN-DOBLECLIC",
		typeof(dc) == "table" and dc.Max1 == true and dc.Max2 == false and dc.Max3 == false,
		`Doble clic en el título: maximiza {tostring(dc and dc.Max1)}, otra vez restaura {tostring(dc and not dc.Max2)}; dos clics lentos no cuentan {tostring(dc and not dc.Max3)}`
	)
	local am = cliente("VentanaAjusteMando", "Talentos", "Misiones")
	comprobar(
		"VEN-AJUSTE-NAV",
		typeof(am) == "table"
			and am.EnA == "Talentos"
			and am.CambioPreset == true
			and am.Volvio == true
			and am.Otra == "Misiones"
			and am.DeVuelta == "Talentos"
			and am.Tras == nil
			and am.Modal ~= "Ventanas",
		`Manejador del ajuste: RT aplica un preset {tostring(am and am.CambioPreset)}, B lo deshace {tostring(am and am.Volvio)}; RB pasa a {am and am.Otra}, LB vuelve a {am and am.DeVuelta}; A confirma y suelta los controles (interfaz modal después: {am and tostring(am.Modal)})`
	)
	-- Un preset se guarda como un arrastre (perfil Escritorio, una escritura).
	esperar(function()
		local p = cliente("VentanaPendientes")
		return typeof(p) == "table" and p.Pendientes == 0
	end, 10)
	task.wait(2)
	local escrituras = 0
	local con2 = DataManager.DatosCambiados:Connect(function(p: Player, seccion: string)
		if p == jugador and seccion == "Ajustes" then
			escrituras += 1
		end
	end)
	cliente("VentanaLadoALado", "Talentos", "Misiones")
	task.wait(2.5)
	con2:Disconnect()
	local d2 = DataManager.GetData(jugador)
	local gT = d2 and d2.Ajustes.Ventanas and d2.Ajustes.Ventanas.Escritorio and d2.Ajustes.Ventanas.Escritorio.Talentos
	local gM = d2 and d2.Ajustes.Ventanas and d2.Ajustes.Ventanas.Escritorio and d2.Ajustes.Ventanas.Escritorio.Misiones
	comprobar(
		"VEN-PER-PRESET",
		gT ~= nil and gM ~= nil and gT.X < 0.5 and gM.X > 0.5 and escrituras >= 1 and escrituras <= 2,
		`Izquierda/Derecha guardadas en el perfil como fracciones: Talentos X {gT and string.format("%.3f", gT.X)}, Misiones X {gM and string.format("%.3f", gM.X)}; {escrituras} escritura(s)`
	)
	cliente("VentanaCerrar", "Talentos")
	cliente("VentanaCerrar", "Misiones")
	caso("VEN-MANDO", "PENDIENTE", "Mover, redimensionar, LT/RT presets y LB/RB entre ventanas con un mando REAL (la suite usa el mismo manejador, no botones físicos)")
	caso("VEN-TACTIL", "PENDIENTE", "Arrastrar el título y la esquina ◢ con el dedo en una tablet y un teléfono reales, y el menú ⋮ con el dedo")
	caso("VEN-PUNTERO", "PENDIENTE", "Arrastrar el título y los bordes con el mouse y con el dedo de verdad (la suite usa el mismo camino de código, no un puntero físico)")
	-- Restablecer: borra solo las ventanas; la escala queda.
	DataManager.SetAjuste(jugador, "EscalaUI", 1.15)
	local r = cliente("VentanaRestablecer")
	task.wait(0.5)
	d = DataManager.GetData(jugador)
	comprobar(
		"VEN-REST",
		typeof(r) == "table" and r.Ok and d and d.Ajustes.Ventanas == nil and d.Ajustes.EscalaUI == 1.15,
		`Restablecer: ventanas en el perfil {d and tostring(d.Ajustes.Ventanas)}; EscalaUI {d and d.Ajustes.EscalaUI} (se conserva)`
	)
	DataManager.SetAjuste(jugador, "EscalaUI", 1)
end

local function geometra()
	local GeometraConfig = require(Configs.GeometraConfig)
	local GB = require(Configs.GeometraBalanceConfig)
	local GeometraManager = require(Systems.Combate.GeometraManager)
	local PlanoGeometra = require(Systems.Combate.PlanoGeometra)
	local EnemyManager = require(Systems.Combate.EnemyManager)
	local ProyectilesManager = require(Systems.Combate.ProyectilesManager)
	local AntiCheat = require(Systems.AntiCheat)
	local GEO = GeometraConfig.ClaseId

	local function contar(): (number, number, number)
		local p = GeometraManager.PlanoDe(jugador)
		if not p then
			return 0, 0, 0
		end
		return PlanoGeometra.Contar(p)
	end
	-- Un punto del suelo relativo al personaje (adelante, a la derecha).
	local function suelo(adelante: number, derecha: number): Vector3
		local x = c()
		local cf = x.Raiz.CFrame
		local p = x.Raiz.Position + cf.LookVector * adelante + cf.RightVector * derecha
		return Vector3.new(p.X, x.Raiz.Position.Y - 2.5, p.Z)
	end
	local function piezas(): ({ BasePart }, number)
		local lista = {}
		local altas = 0
		local carpeta = workspace:FindFirstChild("GeometraConstrucciones")
		for _, p in (if carpeta then carpeta:GetChildren() else {}) do
			if p:IsA("BasePart") and p:GetAttribute("Duenio") == jugador.UserId then
				table.insert(lista, p)
				if p.Name == "MurallaDeVectores" then
					altas += 1
				end
			end
		end
		return lista, altas
	end

	-- Objetivo de prueba REAL (orden del 20/12 21:06, GEOMETER_007): un enemigo
	-- del juego creado por EnemyManager.Crear: modelo R15 con Humanoid,
	-- HumanoidRootPart, colisiones de un personaje, sin anclar y con la red
	-- del servidor. Sin agro ni velocidad: no camina ni persigue, pero la
	-- física lo mueve como a cualquier enemigo.
	local actuales: { Model } = {}
	local function npcReal(pos: Vector3, nombre: string?, velocidad: number?): any
		local npc = EnemyManager.Crear({
			Nombre = nombre or "QA Objetivo",
			Nivel = 10,
			Vida = 1000000,
			Danio = 30, -- la flecha de control tiene que hacer daño visible
			Defensa = 0,
			RangoAtaque = 0.5,
			CadenciaAtaque = 60,
			Velocidad = velocidad or 0,
			RadioAgro = 0,
			RadioCorrea = 5000,
			Escala = 1,
			Color = Color3.fromRGB(150, 150, 165),
			Pasivo = false,
			Posicion = pos,
		})
		if not npc then
			return nil
		end
		table.insert(actuales, npc.Modelo)
		local co = npc.Combatiente
		task.wait(0.3)
		esperar(function()
			return co.Raiz.AssemblyLinearVelocity.Magnitude < 0.5
		end, 4)
		task.wait(0.2)
		return co
	end
	local function soltarNpcs()
		for _, m in actuales do
			if m.Parent then
				m:Destroy()
			end
		end
		table.clear(actuales)
	end
	local function describirNpc(o: any): string
		local raiz = o.Raiz
		local hum = o.Humanoid
		return `R15 {tostring(hum.RigType == Enum.HumanoidRigType.R15)}, raíz colisiona {tostring(raiz.CanCollide)}, anclado {tostring(
			raiz.Anchored
		)}, alto {string.format("%.1f", o.Modelo:GetExtentsSize().Y)}, en el suelo {tostring(
			hum.FloorMaterial ~= Enum.Material.Air
		)}, desplazable {tostring(CombatManager.Desplazable(o))}`
	end

	local function rapida(forma: string, centro: Vector3, solicitud: string?)
		cliente("Accion", "GeoRapida", {
			Forma = forma,
			Centro = centro,
			Giro = 0,
			Solicitud = solicitud or HttpService:GenerateGUID(false),
		})
		task.wait(0.6)
	end
	local function usar(id: string, objetivo: any, punto: Vector3?)
		cliente("Usar", GeometraConfig.Indice(id), if objetivo then objetivo.Modelo else nil, punto)
	end
	local function nodoEn(p: Vector3): string?
		local plano = GeometraManager.PlanoDe(jugador)
		local n = plano and PlanoGeometra.NodoCerca(plano, p + Vector3.new(0, 1.5, 0), 6, nil)
		return n and n.NodeId
	end
	local function anclarEn(p: Vector3)
		listoParaLanzar(c())
		usar("GEOMETER_001", nil, p)
		task.wait(0.5)
	end
	local function conectar(desde: Vector3, hasta: Vector3)
		local id = nodoEn(desde)
		if id then
			cliente("Accion", "GeoSeleccionar", id)
			task.wait(0.3)
		end
		listoParaLanzar(c())
		usar("GEOMETER_004", nil, hasta)
		task.wait(0.5)
	end
	local function equipar(item: string): boolean
		DataManager.AddItem(jugador, item, 1)
		local dd = DataManager.GetData(jugador)
		for _, it in dd.Inventario.Slots do
			if it.ItemId == item then
				cliente("Equipar", it.Uid)
				task.wait(0.6)
				return true
			end
		end
		return false
	end
	-- Vida que pierde el Geómetra con 100 de daño ya calculado de esa escuela
	-- (lo absorbido por escudos no cuenta). Lo cura después.
	local function recibido(escuela: string): number
		local v = golpe(100, escuela)
		curarTodo(c())
		return v
	end
	-- Vida que pierde el objetivo con 100 de daño del Geómetra (Infligido).
	local function infligido(escuela: string): number
		local x, o = c(), munieco
		if not o or not CombatManager.EstaVivo(o) then
			return -1
		end
		local antes = o.Humanoid.Health
		CombatManager.DanioDirecto(x, o, 100, escuela :: any, false)
		local d = antes - o.Humanoid.Health
		o.Humanoid.Health = o.Humanoid.MaxHealth
		return d
	end
	-- Un proyectil real del enemigo hacia el Geómetra (ProyectilesManager, la
	-- misma tubería de las flechas). Devuelve la vida perdida y cómo terminó.
	local habFlecha = nil
	for _, h in (ClassConfig.Clases.Arquero and ClassConfig.Clases.Arquero.Habilidades or {}) do
		if not habFlecha then
			habFlecha = h
		end
	end
	local function flecha(): (number, string)
		local x, o = c(), munieco
		if not habFlecha or not o then
			return -1, "sin habilidad o sin enemigo"
		end
		local antes = x.Humanoid.Health
		local fin = "?"
		local dir = x.Raiz.Position - o.Raiz.Position
		local _, motivo = ProyectilesManager.Lanzar({
			Fuente = o,
			Habilidad = habFlecha,
			Direccion = dir.Unit,
			Velocidad = 120,
			Gravedad = 0,
			Efectivo = 80,
			Maximo = 100,
			CaidaMinima = 1,
			Radio = 0.5,
			AlTerminar = function(_p, m)
				fin = m
			end,
		})
		esperar(function()
			return fin ~= "?"
		end, 3)
		task.wait(0.2)
		local d = antes - x.Humanoid.Health
		curarTodo(x)
		return d, if motivo then `no salió ({motivo})` else fin
	end
	local function tiene(s: { [string]: boolean }, patron: string): boolean
		for n in s do
			if string.find(n, patron, 1, true) then
				return true
			end
		end
		return false
	end
	local function preparar(): Vector3
		local x = c()
		GeometraManager.Limpiar(jugador)
		listoParaLanzar(x)
		CombatManager.FijarRecurso(x, 1)
		curarTodo(x)
		avisos()
		return suelo(7, 0)
	end
	local function ponerNpc(pos: Vector3, velocidad: number?): any
		soltarNpcs()
		munieco = npcReal(pos, nil, velocidad)
		return munieco
	end

	-- Clase y nivel.
	elegir(GEO)
	local d = DataManager.GetData(jugador)
	comprobar(
		"GEO-01",
		d ~= nil and d.Clase == GEO and #ClassConfig.Clases[GEO].Habilidades == 30,
		`Clase {d and d.Clase}, {#ClassConfig.Clases[GEO].Habilidades} técnicas`
	)
	DataManager.AddExperience(jugador, 10 ^ 9)
	task.wait(1)
	if not reiniciar() then
		caso("GEO-02", "FALLA", "no reapareció como Geómetra")
		return
	end
	local x = c()
	caso(
		"GEO-02",
		"OBSERVADO",
		`Maná máximo {math.floor(x.Stats.ManaMax or 0)}; runa {tostring(jugador:GetAttribute("GeoModo"))}; Ataque {x.Stats.Ataque}, Poder {x.Stats.Poder}`
	)
	local prueba = ponerNpc(suelo(7, 0))
	comprobar(
		"GEO-NPC-01",
		prueba ~= nil
			and prueba.Humanoid ~= nil
			and not prueba.Raiz.Anchored
			and CombatManager.Desplazable(prueba)
			and prueba.Raiz.Position.Y > x.Raiz.Position.Y - 4,
		if prueba then `Objetivo real: {describirNpc(prueba)}` else "EnemyManager.Crear no devolvió nada"
	)

	------------------------------------------------------------------
	-- GEOMETER_007 con un objetivo desplazable real (12 casos; los dos de
	-- PvP van en la QA multijugador).
	------------------------------------------------------------------
	local function impulso(tag: string, prep: ((o: any) -> ())?, donde: Vector3?): any
		local centro = preparar()
		x = c()
		local o = ponerNpc(donde or centro)
		if prep then
			prep(o)
		end
		listoParaLanzar(x)
		CombatManager.FijarRecurso(x, 1)
		local mana0 = x.Mana
		local minimo = mana0
		local vigia = RunService.Heartbeat:Connect(function()
			minimo = math.min(minimo, x.Mana)
		end)
		local antes = o.Raiz.Position
		local dist0 = (Vector3.new(antes.X, 0, antes.Z) - Vector3.new(x.Raiz.Position.X, 0, x.Raiz.Position.Z)).Magnitude
		usar("GEOMETER_007", o, nil)
		task.wait(1.2)
		vigia:Disconnect()
		local despues = o.Raiz.Position
		local plano = Vector3.new(despues.X - antes.X, 0, despues.Z - antes.Z)
		local dist1 = (Vector3.new(despues.X, 0, despues.Z) - Vector3.new(x.Raiz.Position.X, 0, x.Raiz.Position.Z)).Magnitude
		return {
			O = o,
			Movio = plano.Magnitude,
			Antes = dist0,
			Despues = dist1,
			Alto = despues.Y - antes.Y,
			Gasto = mana0 - minimo,
			Recarga = CombatManager.EnRecarga(jugador, "GEOMETER_007"),
			Aviso = avisos(),
			Vel = o.Raiz.AssemblyLinearVelocity.Magnitude,
			Piso = o.Humanoid.FloorMaterial ~= Enum.Material.Air,
		}
	end
	local function txt(r: any): string
		return `movido {string.format("%.1f", r.Movio)} studs (distancia al Geómetra {string.format("%.1f", r.Antes)}→{string.format(
			"%.1f",
			r.Despues
		)}), altura {string.format("%+.1f", r.Alto)}, maná −{math.floor(r.Gasto + 0.5)}, recarga {tostring(r.Recarga)}, en el piso {tostring(
			r.Piso
		)} · aviso «{r.Aviso}»`
	end
	local okImp, errImp = pcall(function()
		equipar("EspadaHierro")
		local distF = GB.Fichas.GEOMETER_007.Fisico.Distancia
		-- 1 y 3: empuje físico, distancia.
		local r = impulso("F")
		comprobar(
			"GEOMETER_007-EMPUJE",
			r.Recarga and r.Despues > r.Antes + 4 and math.abs(r.Movio - distF) <= 2 and math.abs(r.Gasto - 12) < 1,
			`Física (empuje): {txt(r)}`
		)
		comprobar(
			"GEOMETER_007-DISTANCIA",
			math.abs(r.Movio - distF) <= 2 and math.abs(r.Alto) < 3 and r.Piso,
			`Ficha {distF} studs; medido {string.format("%.1f", r.Movio)}; quedó de pie en el suelo {tostring(r.Piso)}`
		)
		-- 12: limpieza (después del empuje queda quieto, sin estados raros).
		task.wait(1)
		comprobar(
			"GEOMETER_007-LIMPIEZA",
			r.O.Raiz.AssemblyLinearVelocity.Magnitude < 1
				and not r.O.Raiz.Anchored
				and CombatManager.Desplazable(r.O)
				and CombatManager.EstaVivo(r.O),
			`Tras el empuje: velocidad {string.format("%.2f", r.O.Raiz.AssemblyLinearVelocity.Magnitude)}, anclado {tostring(
				r.O.Raiz.Anchored
			)}, sigue desplazable {tostring(CombatManager.Desplazable(r.O))}`
		)
		-- 4: obstáculo intermedio (pared colisionable detrás del objetivo).
		local pared: BasePart? = nil
		local rp = impulso("Obstaculo", function(o)
			local xx = c()
			local dir = Vector3.new(o.Raiz.Position.X - xx.Raiz.Position.X, 0, o.Raiz.Position.Z - xx.Raiz.Position.Z).Unit
			local p = Instance.new("Part")
			p.Name = "QA_ParedImpulso"
			p.Anchored = true
			p.CanCollide = true
			p.Size = Vector3.new(14, 10, 1)
			p.CFrame = CFrame.lookAt(o.Raiz.Position + dir * 3.5, o.Raiz.Position + dir * 10)
			p.Parent = workspace
			pared = p
		end)
		local pasa = false
		if pared then
			local local1 = (pared :: BasePart).CFrame:PointToObjectSpace(rp.O.Raiz.Position)
			pasa = local1.Z < 0 -- del otro lado (adelante de la pared, mirando hacia afuera)
			;(pared :: BasePart):Destroy()
		end
		comprobar(
			"GEOMETER_007-OBSTACULO",
			not pasa and (rp.Movio < 3.5 or not rp.Recarga) and (rp.Recarga or math.abs(rp.Gasto) < 0.5),
			`Pared a 3,5 studs detrás: atravesó {tostring(pasa)}; {txt(rp)}`
		)
		-- 5: superficie insegura (plataforma alta sin nada detrás).
		local plataforma: BasePart? = nil
		local alto = suelo(7, 0) + Vector3.new(0, 14, 0)
		local base = Instance.new("Part")
		base.Name = "QA_PlataformaImpulso"
		base.Anchored = true
		base.Size = Vector3.new(4, 1, 4)
		base.CFrame = CFrame.new(alto)
		base.Parent = workspace
		plataforma = base
		local ri = impulso("Borde", nil, alto + Vector3.new(0, 0.5, 0))
		local enPlataforma = (ri.O.Raiz.Position - alto).Magnitude < 6 and ri.O.Raiz.Position.Y > alto.Y
		comprobar(
			"GEOMETER_007-SUPERFICIE",
			enPlataforma and (not ri.Recarga and math.abs(ri.Gasto) < 0.5 or ri.Movio < 2),
			`Objetivo en una plataforma de 4×4 a 14 studs de altura: sigue arriba {tostring(enPlataforma)}; {txt(ri)}`
		)
		if plataforma then
			(plataforma :: BasePart):Destroy()
		end
		-- 6: objetivo resistente (inmune al empuje un rato, Concentración Zen).
		local rr = impulso("Resistente", function(o)
			CombatManager.InmuneEmpuje(o, 6)
		end)
		comprobar(
			"GEOMETER_007-RESISTENTE",
			not rr.Recarga and math.abs(rr.Gasto) < 0.5 and rr.Movio < 0.5,
			`Inmune al empuje: {txt(rr)}`
		)
		-- 7: jefe.
		local rj = impulso("Jefe", function(o)
			o.Modelo:SetAttribute("Rango", "Jefe")
		end)
		comprobar(
			"GEOMETER_007-JEFE",
			CombatManager.EsJefe(rj.O) and not rj.Recarga and math.abs(rj.Gasto) < 0.5 and rj.Movio < 0.5,
			`Rango Jefe: {txt(rj)}`
		)
		-- 10: otra instancia.
		local rin = impulso("Instancia", function(o)
			o.Modelo:SetAttribute("Instancia", "QA-otra-instancia")
		end)
		comprobar(
			"GEOMETER_007-INSTANCIA",
			not rin.Recarga and math.abs(rin.Gasto) < 0.5 and rin.Movio < 0.5,
			`Objetivo en otra instancia: {txt(rin)}`
		)
		-- 11: recursos y recarga.
		local centro = preparar()
		local o = ponerNpc(centro)
		x = c()
		listoParaLanzar(x)
		-- Con poco maná la regeneración es rápida: se lo deja en 0 mientras dura
		-- el pedido (si no, en el viaje del remote ya alcanza para 12).
		local sinRecurso = RunService.Heartbeat:Connect(function()
			CombatManager.FijarRecurso(x, 0)
		end)
		local p0 = o.Raiz.Position
		usar("GEOMETER_007", o, nil)
		task.wait(1)
		sinRecurso:Disconnect()
		local sinMana = not CombatManager.EnRecarga(jugador, "GEOMETER_007") and (o.Raiz.Position - p0).Magnitude < 0.5
		local avSin = avisos()
		CombatManager.FijarRecurso(x, 1)
		usar("GEOMETER_007", o, nil)
		task.wait(0.6)
		local p1 = o.Raiz.Position
		local m1 = x.Mana
		usar("GEOMETER_007", o, nil) -- en recarga
		task.wait(0.6)
		comprobar(
			"GEOMETER_007-RECURSOS",
			sinMana and (o.Raiz.Position - p1).Magnitude < 0.5 and x.Mana >= m1 - 0.5,
			`Sin maná: rechazo sin mover · «{avSin}»; en recarga: segundo uso movió {string.format(
				"%.1f",
				(o.Raiz.Position - p1).Magnitude
			)} studs, maná −{math.floor(m1 - x.Mana + 0.5)} · «{avisos()}»`
		)
		-- 2: atracción mágica (hacia el Geómetra, sin pasarse).
		equipar("BaculoRoble")
		local rm = impulso("M")
		local esperada = math.min(GB.Fichas.GEOMETER_007.Magico.Distancia, rm.Antes - 2)
		comprobar(
			"GEOMETER_007-ATRACCION",
			rm.Recarga and rm.Despues < rm.Antes - 2 and rm.Despues >= 1.5 and math.abs(rm.Movio - esperada) <= 2,
			`Mágica (atracción): esperado ≈{string.format("%.1f", esperada)}; {txt(rm)}`
		)
		equipar("EspadaHierro")
	end)
	if not okImp then
		caso("GEOMETER_007-X", "FALLA", "Error en la prueba: " .. tostring(errImp))
	end

	------------------------------------------------------------------
	-- Las 30, en sus dos variantes: costo, recarga Y efecto observable.
	------------------------------------------------------------------
	local soloOtro = {
		GEOMETER_023 = "necesita un aliado de la Party (QA multijugador)",
		GEOMETER_027 = "necesita un aliado caído (QA multijugador)",
	}
	local dentroAliado = { GEOMETER_011 = true, GEOMETER_016 = true }
	local antesLimpio = { GEOMETER_020 = true, GEOMETER_025 = true, GEOMETER_030 = true }
	local function pasada(modo: string, arma: string)
		local sufijo = if modo == "MAGICAL" then "-MAG" else ""
		equipar(arma)
		reiniciar()
		equipar(arma)
		x = c()
		local modoReal = jugador:GetAttribute("GeoModo")
		local centro0 = preparar()
		ponerNpc(centro0 + c().Raiz.CFrame.RightVector * 3)
		local base = {
			F = recibido("Fisico"),
			M = recibido("Magico"),
			IF = infligido("Fisico"),
			IM = infligido("Magico"),
		}
		-- La flecha puede errar (esquiva): hasta 4 intentos para la base.
		local bFlecha, finFlecha = 0, "?"
		for _ = 1, 4 do
			bFlecha, finFlecha = flecha()
			if bFlecha > 0 then
				break
			end
		end
		caso(
			"GEO-BASE" .. sufijo,
			if modoReal == modo then "OBSERVADO" else "FALLA",
			`Runa {tostring(modoReal)} con {arma}; recibido 100 físico → {math.floor(base.F)}, 100 mágico → {math.floor(
				base.M
			)}; infligido 100 físico → {math.floor(base.IF)}, mágico → {math.floor(base.IM)}; flecha → {math.floor(
				bFlecha
			)} ({finFlecha})`
		)
		for i = 1, 30 do
			local id = string.format("GEOMETER_%03d", i)
			local hab = ClassConfig.Clases[GEO].Habilidades[i]
			local f = GB.Fichas[id]
			local v = if modo == "MAGICAL" then f.Magico else f.Fisico
			local okH, e = pcall(function()
				if antesLimpio[id] then
					reiniciar()
					equipar(arma)
				end
				local centro = preparar()
				x = c()
				local derecha = x.Raiz.CFrame.RightVector
				local npcEn = centro + derecha * 3
				if id == "GEOMETER_005" then
					npcEn = suelo(5, 0)
				elseif id == "GEOMETER_007" then
					npcEn = centro
				elseif id == "GEOMETER_003" then
					npcEn = suelo(-6, 0) -- detrás: el camino de la carrera queda libre
				end
				-- Velocidad 1 (casi quieto) para que la ralentización se vea en
				-- su WalkSpeed: el motor no la publica entre los Efectos.
				ponerNpc(npcEn, if id == "GEOMETER_007" then 0 else 1)
				local objetivo: any = nil
				local punto: Vector3? = centro
				if id == "GEOMETER_001" then
					punto = suelo(4, 4)
				elseif id == "GEOMETER_004" then
					anclarEn(suelo(5, -4))
					anclarEn(suelo(5, 4))
					punto = suelo(5, -4)
				elseif id == "GEOMETER_013" then
					local a1, a2, b1, b2 = suelo(3, -4), suelo(11, 4), suelo(3, 4), suelo(11, -4)
					for _, p in { a1, a2, b1, b2 } do
						anclarEn(p)
					end
					conectar(a1, a2)
					conectar(b1, b2)
				elseif id == "GEOMETER_015" then
					punto = suelo(4, 5)
				elseif table.find({ "GEOMETER_002", "GEOMETER_005", "GEOMETER_007", "GEOMETER_012", "GEOMETER_014" }, id) then
					objetivo = munieco
					punto = nil
				elseif table.find({ "GEOMETER_009", "GEOMETER_019", "GEOMETER_026" }, id) then
					rapida("Triangulo", centro)
				elseif id == "GEOMETER_011" then
					rapida("Cuadrilatero", centro)
				elseif table.find({ "GEOMETER_010", "GEOMETER_016", "GEOMETER_017", "GEOMETER_022", "GEOMETER_027" }, id) then
					rapida("Hexagono", centro)
					if id == "GEOMETER_010" then
						local plano = GeometraManager.PlanoDe(jugador)
						local lejos = -1
						for _, ar in (plano and plano.Aristas or {}) do
							local m = (plano.Nodos[ar.A].Position + plano.Nodos[ar.B].Position) / 2
							local dd = (m - x.Raiz.Position).Magnitude
							if dd > lejos then
								punto, lejos = m, dd
							end
						end
					end
				end
				if dentroAliado[id] then
					AntiCheat.Mover(jugador, CFrame.new(centro + Vector3.new(0, 3, 0)))
					task.wait(0.6)
				end
				listoParaLanzar(x)
				CombatManager.FijarRecurso(x, 1)
				local manaAntes = x.Mana
				local o = munieco
				local vidaAntes = o and o.Humanoid.Health or 0
				local nAntes, aAntes, fAntes = contar()
				local piezasAntes, murosAntes = piezas()
				local posJ, posN = x.Raiz.Position, o and o.Raiz.Position
				local minimo = manaAntes
				local vistosN, vistosJ = {}, {}
				local velBase = if o then o.Humanoid.WalkSpeed else 0
				local velMin = velBase
				local vidaMin = vidaAntes
				local dCentro0 = if o then (Vector3.new(o.Raiz.Position.X, 0, o.Raiz.Position.Z) - Vector3.new(centro.X, 0, centro.Z)).Magnitude else 0
				local vigia = RunService.Heartbeat:Connect(function()
					minimo = math.min(minimo, x.Mana)
					if o and o.Humanoid then
						velMin = math.min(velMin, o.Humanoid.WalkSpeed)
						vidaMin = math.min(vidaMin, o.Humanoid.Health)
					end
					for n in nombresEfectos(o) do
						vistosN[n] = true
					end
					for n in nombresEfectos(x) do
						vistosJ[n] = true
					end
				end)
				local function diag003(etiqueta: string)
					local posJ = x.Raiz.Position
					local dir = Vector3.new(centro.X - posJ.X, 0, centro.Z - posJ.Z).Unit
					local destino = posJ + dir * (v and v.Distancia or 12)
					local op = OverlapParams.new()
					op.FilterType = Enum.RaycastFilterType.Exclude
					op.FilterDescendantsInstances = { x.Modelo }
					local lista = {}
					for _, parte in workspace:GetPartBoundsInBox(CFrame.new(destino), Vector3.new(4, 6, 4), op) do
						table.insert(lista, parte:GetFullName())
					end
					local rp = RaycastParams.new()
					rp.FilterType = Enum.RaycastFilterType.Exclude
					rp.FilterDescendantsInstances = { x.Modelo }
					local piso = workspace:Raycast(destino + Vector3.new(0, 3, 0), Vector3.new(0, -12, 0), rp)
					-- El mismo barrido que Desplazamiento.LugarSeguro (caja 0,8 × 0,6
					-- × 0,8 del cuerpo, ida y vuelta) para ver con qué choca.
					local t = x.Modelo:GetExtentsSize()
					local sec = Vector3.new(t.X * 0.8, t.Y * 0.6, t.Z * 0.8)
					local ida = workspace:Blockcast(CFrame.new(posJ + Vector3.new(0, 0.5, 0)), sec, destino - posJ, rp)
					local vuelta = workspace:Blockcast(CFrame.new(destino + Vector3.new(0, 0.5, 0)), sec, posJ - destino, rp)
					local enInicio = workspace:GetPartBoundsInBox(CFrame.new(posJ), sec, op)
					local Desplazamiento = require(Systems.Combate.Desplazamiento)
					local tramos = {}
					for _, dd in { 8, 12, 14, 16, 18 } do
						local cf = Desplazamiento.LugarSeguro(x, x.Raiz.Position, x.Raiz.Position + dir * dd, x.Raiz.Position + dir * (dd + 1))
						table.insert(tramos, `{dd}:{if cf then "sí" else "no"}`)
					end
					table.insert(lista, `LugarSeguro desde la raíz actual {table.concat(tramos, " ")}`)
					-- Paso a paso, con los mismos parámetros (RespectCanCollide).
					do
						local pe = RaycastParams.new()
						pe.FilterType = Enum.RaycastFilterType.Exclude
						pe.RespectCanCollide = true
						pe.FilterDescendantsInstances = { x.Modelo }
						local pc = OverlapParams.new()
						pc.FilterType = Enum.RaycastFilterType.Exclude
						pc.RespectCanCollide = true
						pc.FilterDescendantsInstances = { x.Modelo }
						local desde = x.Raiz.Position
						local punto = desde + dir * 8
						local cuerpo = Vector3.new(
							math.clamp(t.X, 2, 12),
							math.clamp(t.Y, 4.5, 20),
							math.clamp(t.Z, 2, 12)
						)
						local seccion = Vector3.new(cuerpo.X * 0.8, cuerpo.Y * 0.6, cuerpo.Z * 0.8)
						local pasos = {}
						local o1 = workspace:GetPartBoundsInBox(CFrame.new(desde), seccion, pc)
						table.insert(pasos, `origen {#o1}{if #o1 > 0 then " (" .. o1[1]:GetFullName() .. ")" else ""}`)
						local sa = workspace:Raycast(desde, Vector3.new(0, -(cuerpo.Y + 6), 0), pe)
						local altura = if sa then math.clamp(desde.Y - sa.Position.Y, 1, cuerpo.Y) else 3
						table.insert(pasos, `suelo ahora {if sa then sa.Instance:GetFullName() else "ninguno"}, altura {string.format("%.2f", altura)}`)
						local su = workspace:Raycast(punto + Vector3.new(0, 4, 0), Vector3.new(0, -(4 + 6 + altura + 2), 0), pe)
						table.insert(pasos, `suelo destino {if su then su.Instance:GetFullName() else "ninguno"}`)
						if su then
							local centro = su.Position + Vector3.new(0, altura, 0)
							table.insert(pasos, `ΔY {string.format("%.2f", centro.Y - desde.Y)}`)
							local camino = centro - desde
							local b1 = workspace:Blockcast(CFrame.new(desde + Vector3.new(0, 0.5, 0)), seccion, camino, pe)
							local b2 = workspace:Blockcast(CFrame.new(centro + Vector3.new(0, 0.5, 0)), seccion, -camino, pe)
							table.insert(pasos, `ida {if b1 then b1.Instance:GetFullName() else "libre"}, vuelta {if b2 then b2.Instance:GetFullName() else "libre"}`)
							local o2 = workspace:GetPartBoundsInBox(CFrame.new(centro), cuerpo, pc)
							table.insert(pasos, `destino {#o2}{if #o2 > 0 then " (" .. o2[1]:GetFullName() .. ")" else ""}`)
						end
						table.insert(lista, "paso a paso a 8: " .. table.concat(pasos, "; "))
					end
					table.insert(
						lista,
						`cuerpo {tostring(t)}; ida {if ida then ida.Instance:GetFullName() .. " a " .. string.format("%.1f", ida.Distance) else "libre"}; vuelta {if vuelta
							then vuelta.Instance:GetFullName() .. " a " .. string.format("%.1f", vuelta.Distance)
							else "libre"}; en el origen {#enInicio}`
					)
					caso(
						"GEO-DIAG-003" .. sufijo .. "-" .. etiqueta,
						"OBSERVADO",
						`Destino a {v and v.Distancia} studs: {tostring(destino)}; piso {if piso then piso.Instance:GetFullName() else "ninguno"}; en la caja: {table.concat(lista, ", ")}`
					)
								end
				if id == "GEOMETER_003" then
					diag003("antes")
				end
				local t0 = CombatManager.Ahora()
				usar(id, objetivo, punto)
				task.wait(0.8 + (hab.TiempoCasteo or 0))
				if f.Campo then
					task.wait(1.2) -- un pulso más
				end
				vigia:Disconnect()
				local recarga = CombatManager.EnRecarga(jugador, id)
				local restante = (x.Cooldowns[id] or 0) - t0
				local gasto = manaAntes - minimo
				local m = {
					-- La mayor caída vista (un enemigo que se reinicia se cura solo).
					Danio = vidaAntes - math.min(vidaMin, o and o.Humanoid.Health or vidaMin),
					AcercaCentro = if o
						then dCentro0 - (Vector3.new(o.Raiz.Position.X, 0, o.Raiz.Position.Z) - Vector3.new(centro.X, 0, centro.Z)).Magnitude
						else 0,
					EfN = vistosN,
					VelBase = velBase,
					VelMin = velMin,
					EfJ = vistosJ,
					Escudo = x.Escudo,
					EscudoHasta = x.EscudoHasta - t0,
					MovJ = (x.Raiz.Position - posJ).Magnitude,
					MovN = if o and posN then (Vector3.new(o.Raiz.Position.X, 0, o.Raiz.Position.Z) - Vector3.new(posN.X, 0, posN.Z)).Magnitude else 0,
				}
				local nD, aD, fD = contar()
				local piezasDespues, murosDespues = piezas()
				m.Nodos, m.Aristas, m.Figuras = nD - nAntes, aD - aAntes, fD - fAntes
				m.Muros = murosDespues - murosAntes
				m.Piezas = #piezasDespues - #piezasAntes
				local av = avisos()
				-- Lo que solo se ve pegando: reducciones, escudos, potencia.
				m.RecF = recibido("Fisico")
				m.RecM = recibido("Magico")
				m.InfF = infligido("Fisico")
				m.InfM = infligido("Magico")
				if id == "GEOMETER_021" then
					-- Tres flechas (la Refracción frena 6/8): ninguna puede pasar.
					local suma, fines = 0, {}
					for _ = 1, 3 do
						local dd, fin = flecha()
						suma += math.max(0, dd)
						table.insert(fines, fin)
					end
					m.Flecha, m.FinFlecha = suma, table.concat(fines, "/")
				end
				local efN, efJ = {}, {}
				for n in m.EfN do
					table.insert(efN, n)
				end
				for n in m.EfJ do
					table.insert(efJ, n)
				end
				table.sort(efN)
				table.sort(efJ)
				local detalle =
					`maná −{math.floor(gasto + 0.5)} (ficha {hab.CostoMana}); recarga {string.format("%.1f", restante)} s (ficha {hab.Cooldown}) · aviso «{av}»`
				local medido =
					`daño al objetivo {math.floor(m.Danio)}; objetivo [{table.concat(efN, ", ")}] movido {string.format(
						"%.1f",
						m.MovN
					)}; Geómetra [{table.concat(efJ, ", ")}] movido {string.format("%.1f", m.MovJ)}, escudo {math.floor(
						m.Escudo
					)}; recibe 100 → F {math.floor(m.RecF)}/{math.floor(base.F)}, M {math.floor(m.RecM)}/{math.floor(
						base.M
					)}; inflige 100 → F {math.floor(m.InfF)}/{math.floor(base.IF)}, M {math.floor(m.InfM)}/{math.floor(
						base.IM
					)}; plano {if m.Nodos >= 0 then "+" else ""}{m.Nodos} nodos, {if m.Aristas >= 0 then "+" else ""}{m.Aristas} conexiones, {if m.Figuras >= 0
						then "+"
						else ""}{m.Figuras} figuras, {m.Muros} muros`
				if id == "GEOMETER_003" and not recarga then
					diag003("despues")
				end
				if soloOtro[id] then
					comprobar(id .. sufijo, not recarga and math.abs(gasto) < 0.5, `Sin {soloOtro[id]}: rechazo sin cobro · {detalle}`)
					return
				end
				local exacta = restante >= hab.Cooldown - 0.05 and restante <= hab.Cooldown + 0.6
				comprobar(id .. sufijo, recarga and math.abs(gasto - hab.CostoMana) < 1 and exacta, detalle)
				-- Efecto observable de esta variante.
				local function red(pct: number, recib: number, b: number): boolean
					return b > 0 and recib <= b * (1 - pct / 100) + 2
				end
				local ok: boolean? = nil
				local hay = {}
				local function exige(cond: boolean, que: string)
					table.insert(hay, `{que} {if cond then "sí" else "NO"}`)
					ok = (ok ~= false) and cond
				end
				if v and v.Danio then
					exige(m.Danio > 0, "daño")
				end
				if v and v.Sangrado then
					exige(m.EfN.Sangrado == true, "sangrado")
				end
				if v and v.Ralentizar then
					exige(
						m.VelBase > 0 and m.VelMin <= m.VelBase * (1 - v.Ralentizar.Porcentaje / 100) + 0.02,
						`ralentizado (WalkSpeed {string.format("%.2f", m.VelBase)}→{string.format("%.2f", m.VelMin)}, −{v.Ralentizar.Porcentaje}%)`
					)
				end
				if v and v.Inmovilizar then
					exige(m.EfN["Inmóvil"] == true, "inmóvil")
				end
				if v and v.Aturdir then
					exige(m.EfN.Aturdido == true, "aturdido")
				end
				if v and v.Silenciar then
					exige(m.EfN.Silenciado == true, "silenciado")
				end
				if v and v.Debilitar then
					exige(tiene(m.EfN, "Descomposición"), "defensa debilitada")
				end
				if v and v.Reduccion and id ~= "GEOMETER_015" then
					local esc = if modo == "MAGICAL" then "Magico" else "Fisico"
					local pct = math.min(v.Reduccion.Porcentaje, GB.Topes.Reduccion)
					if esc == "Fisico" then
						exige(red(pct, m.RecF, base.F) or m.Escudo > 0, `−{pct}% físico`)
					else
						exige(red(pct, m.RecM, base.M) or m.Escudo > 0, `−{pct}% mágico`)
					end
				end
				if v and v.Escudo then
					exige(m.Escudo > 0 or m.RecF < base.F - 5, "escudo")
				end
				if v and v.Potencia then
					local esc = if modo == "MAGICAL" then "IM" else "IF"
					local medidoP = if modo == "MAGICAL" then m.InfM else m.InfF
					exige(medidoP >= base[esc] * (1 + v.Potencia) - 2, `+{math.floor(v.Potencia * 100)}% daño`)
				end
				if id == "GEOMETER_001" or id == "GEOMETER_015" then
					exige(m.Nodos == 1, "nodo nuevo")
				elseif id == "GEOMETER_003" then
					exige(m.MovJ >= 4, "desplazamiento")
				elseif id == "GEOMETER_004" then
					exige(m.Aristas == 1, "conexión nueva")
				elseif id == "GEOMETER_007" then
					exige(m.MovN >= 3, "objetivo movido")
				elseif id == "GEOMETER_008" then
					local h = jugador:GetAttribute("GeoLecturaHasta")
					exige(typeof(h) == "number" and h > t0, "lectura publicada")
				elseif id == "GEOMETER_009" or id == "GEOMETER_026" then
					exige(m.Figuras == -1, "figura consumida")
				elseif id == "GEOMETER_010" then
					exige(m.Muros == 1, "muro en el mundo")
				elseif id == "GEOMETER_021" then
					if bFlecha > 0 then
						exige(m.Flecha == 0, `flecha frenada ({m.FinFlecha}; sin refracción hacía {math.floor(bFlecha)})`)
					else
						table.insert(hay, `la flecha de control no hizo daño ({finFlecha}): no hay con qué comparar; con refracción {math.floor(m.Flecha or -1)} ({m.FinFlecha})`)
					end
				elseif id == "GEOMETER_022" and modo == "MAGICAL" then
					exige(m.AcercaCentro >= 0.5, `atraído hacia el centro ({string.format("%.1f", m.AcercaCentro)} studs)`)
				elseif id == "GEOMETER_024" then
					if modo == "PHYSICAL" then
						local a = x.AceleracionAtaque
						exige(a ~= nil and math.abs(a.Factor - v.AtaquesFactor) < 0.01, `ataques ×{v.AtaquesFactor}`)
					else
						ok = nil
						table.insert(hay, "la velocidad de casteo no tiene lectura pública en el motor")
					end
				end
				local nombre = id .. sufijo .. "-EF"
				if ok == nil and #hay == 0 then
					caso(nombre, "OBSERVADO", medido)
				elseif ok == nil then
					caso(nombre, "PENDIENTE", `{table.concat(hay, "; ")} · {medido}`)
				else
					comprobar(nombre, ok :: boolean, `{table.concat(hay, ", ")} · {medido}`)
				end
			end)
			if not okH then
				caso(id .. sufijo .. "-X", "FALLA", "Error en la prueba: " .. tostring(e))
			end
		end
	end
	pasada("PHYSICAL", "EspadaHierro")
	pasada("MAGICAL", "BaculoRoble")
	equipar("EspadaHierro")
	reiniciar()
	equipar("EspadaHierro")
	ponerNpc(suelo(7, 3))

	-- Construcción rápida: costo exacto, solicitud repetida, carga hostil.
	local centro = preparar()
	x = c()
	local manaAntes = x.Mana
	local minimo = manaAntes
	local vigia = RunService.Heartbeat:Connect(function()
		minimo = math.min(minimo, x.Mana)
	end)
	rapida("Hexagono", centro, "qa-rapida-1")
	vigia:Disconnect()
	local n, a, f = contar()
	local gasto = manaAntes - minimo
	local esperado = 6 * (ClassConfig.Clases[GEO].Habilidades[1].CostoMana + ClassConfig.Clases[GEO].Habilidades[4].CostoMana)
	comprobar(
		"GEO-RAP-01",
		n == 6
			and a == 6
			and f == 1
			and math.abs(gasto - esperado) < 1
			and CombatManager.EnRecarga(jugador, "GEOMETER_001")
			and CombatManager.EnRecarga(jugador, "GEOMETER_004"),
		`Hexágono rápido: {n} nodos, {a} conexiones, {f} figuras; maná −{math.floor(gasto + 0.5)} (6×001 + 6×004 = {esperado}) · aviso «{avisos()}»`
	)
	listoParaLanzar(x)
	CombatManager.FijarRecurso(x, 1)
	manaAntes = x.Mana
	rapida("Triangulo", suelo(-8, 0), "qa-rapida-1")
	n, a, f = contar()
	comprobar(
		"GEO-RAP-02",
		f == 1 and math.abs(manaAntes - x.Mana) < 0.5,
		`Misma solicitud otra vez: {f} figuras, maná −{math.floor(manaAntes - x.Mana + 0.5)}`
	)
	for _, malo in {
		{ Forma = "Pentagono" },
		{ Forma = "Triangulo", Centro = Vector3.new(0 / 0, 0, 0), Giro = 0, Solicitud = "x" },
		"basura",
		{ Forma = "Triangulo", Centro = suelo(5, 0), Giro = math.huge, Solicitud = "y" },
		{ Forma = "Triangulo", Centro = Vector3.new(1e7, 0, 1e7), Giro = 0, Solicitud = "fuera" },
	} do
		cliente("Accion", "GeoRapida", malo)
	end
	task.wait(0.6)
	n, a, f = contar()
	comprobar(
		"GEO-RAP-03",
		f == 1 and math.abs(manaAntes - x.Mana) < 0.5,
		`Cargas hostiles (forma inexistente, NaN, basura, giro infinito, fuera del mapa): {f} figuras, maná −{math.floor(
			manaAntes - x.Mana + 0.5
		)}`
	)
	-- ShapeId / NodeId falsificados por la acción de selección.
	local selAntes = jugador:GetAttribute("GeoSeleccion")
	for _, malo in { "nodo-inventado", string.rep("x", 500), 42, { NodeId = "x" } } do
		cliente("Accion", "GeoSeleccionar", malo)
	end
	task.wait(0.4)
	comprobar(
		"GEO-SEG-01",
		jugador:GetAttribute("GeoSeleccion") == selAntes,
		`Selección con ids falsificados: GeoSeleccion «{tostring(selAntes)}» → «{tostring(jugador:GetAttribute("GeoSeleccion"))}»`
	)
	-- Doble pedido en el mismo frame de una técnica de figura (doble consumo).
	listoParaLanzar(x)
	CombatManager.FijarRecurso(x, 1)
	local _, _, fAntes = contar()
	local idx = GeometraConfig.Indice("GEOMETER_026")
	manaAntes = x.Mana
	minimo = manaAntes
	vigia = RunService.Heartbeat:Connect(function()
		minimo = math.min(minimo, x.Mana)
	end)
	task.spawn(cliente, "Usar", idx, nil, centro)
	cliente("Usar", idx, nil, centro)
	task.wait(0.8)
	vigia:Disconnect()
	local _, _, fDesp = contar()
	comprobar(
		"GEO-SEG-02",
		fAntes == 1 and math.abs((manaAntes - minimo) - GB.Fichas.GEOMETER_026.Mana) < 1 and fAntes - fDesp == 1,
		`Dos pedidos del Colapso (consume la figura) en el mismo instante: maná −{math.floor(manaAntes - minimo + 0.5)} (ficha {GB.Fichas.GEOMETER_026.Mana}), figuras {fAntes}→{fDesp}`
	)
	listoParaLanzar(x)
	local sinRecurso = RunService.Heartbeat:Connect(function()
		CombatManager.FijarRecurso(x, 0)
	end)
	rapida("Triangulo", suelo(-8, 0))
	sinRecurso:Disconnect()
	local _, _, f2 = contar()
	comprobar("GEO-RAP-04", f2 == fDesp, `Sin maná: {f2} figuras (antes {fDesp}) · aviso «{avisos()}»`)
	CombatManager.FijarRecurso(x, 1)

	-- El panel.
	local ui = cliente("GeoUI")
	comprobar(
		"GEO-UI-01",
		typeof(ui) == "table" and ui.Visible == true and typeof(ui.Textos) == "string" and string.find(ui.Textos, "Nodos", 1, true) ~= nil,
		`Panel: visible {tostring(ui and ui.Visible)} · {tostring(ui and ui.Textos)}`
	)

	-- Arma: arco no sirve; báculo da runa mágica.
	equipar("ArcoCorto")
	local modoArco = jugador:GetAttribute("GeoModo")
	centro = preparar()
	usar("GEOMETER_001", nil, suelo(4, 0))
	task.wait(0.6)
	local nArco = contar()
	comprobar(
		"GEO-ARMA-01",
		modoArco == "" and nArco == 0 and not CombatManager.EnRecarga(jugador, "GEOMETER_001"),
		`Con arco: runa «{tostring(modoArco)}», nodos {nArco} · aviso «{avisos()}»`
	)
	equipar("BaculoRoble")
	comprobar("GEO-ARMA-02", jugador:GetAttribute("GeoModo") == "MAGICAL", `Con báculo: runa {tostring(jugador:GetAttribute("GeoModo"))}`)

	-- Recargas largas: siguen corriendo tras morir y tras cambiar de clase
	-- (persistencia en la sesión; la reconexión real está en T-020).
	x = c()
	listoParaLanzar(x)
	for _, id in { "GEOMETER_024", "GEOMETER_028" } do
		x.BloqueoHasta = 0
		CombatManager.FijarRecurso(x, 1)
		usar(id, nil, nil)
		task.wait(1)
	end
	local function restantes(): string
		local y = c()
		local partes = {}
		for _, id in { "GEOMETER_024", "GEOMETER_028" } do
			table.insert(partes, `{id} {math.floor((y.Cooldowns[id] or 0) - CombatManager.Ahora())} s`)
		end
		return table.concat(partes, ", ")
	end
	local antesR = restantes()
	reiniciar()
	local trasMorir = CombatManager.EnRecarga(jugador, "GEOMETER_024") and CombatManager.EnRecarga(jugador, "GEOMETER_028")
	local trasMorirTxt = restantes()
	if OTRA then
		elegir(OTRA)
		elegir(GEO)
	end
	local trasClase = CombatManager.EnRecarga(jugador, "GEOMETER_024") and CombatManager.EnRecarga(jugador, "GEOMETER_028")
	comprobar(
		"GEO-CD-01",
		trasMorir and trasClase,
		`Recargas de 600/1200 s: al usar {antesR}; tras morir {trasMorirTxt}; tras cambiar de clase y volver {restantes()}`
	)

	-- Morir borra todo lo construido.
	centro = preparar()
	rapida("Triangulo", centro)
	local antesMorir = select(3, contar())
	reiniciar()
	n, a, f = contar()
	local quedan = #(piezas())
	comprobar(
		"GEO-LIMP-01",
		antesMorir == 1 and n == 0 and a == 0 and f == 0 and quedan == 0,
		`Antes de morir {antesMorir} figura; después {n}/{a}/{f} y {quedan} piezas en el mundo`
	)
	-- Cambiar de clase también.
	centro = preparar()
	rapida("Triangulo", centro)
	local antesClase = select(3, contar())
	if OTRA then
		elegir(OTRA)
	end
	task.wait(0.5)
	local quedanClase = #(piezas())
	comprobar(
		"GEO-LIMP-02",
		antesClase == 1 and quedanClase == 0,
		`Antes del cambio de clase {antesClase} figura; después {quedanClase} piezas en el mundo`
	)
	soltarNpcs()
end

------------------------------------------------------------------------
-- Ejecución
------------------------------------------------------------------------

local ok, err = pcall(function()
	jugador = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
	local marcaSolo = game:GetService("ServerStorage"):FindFirstChild("RaidBloxQA_Auto")
	if marcaSolo and marcaSolo:GetAttribute("Solo") == "Sanador" then
		esperar(function()
			return DataManager.GetData(jugador) ~= nil and c() ~= nil
		end, 30)
		DataManager.SetAjuste(jugador, "IgnorarGuerra", true)
		task.wait(1)
		require(script.Parent.QASanador).Ejecutar({
			Combatiente = c,
			Comprobar = comprobar,
			Combate = CombatManager,
			Datos = DataManager,
			Jugador = jugador,
			Cliente = cliente,
			Elegir = elegir,
			CrearMunieco = crearMunieco,
			Listo = listoParaLanzar,
			Esperar = esperar,
		})
		return
	end
	if marcaSolo and marcaSolo:GetAttribute("Solo") == "Recoleccion" then
		esperar(function()
			return DataManager.GetData(jugador) ~= nil and c() ~= nil
		end, 30)
		esperar(function()
			local r = cliente("Hola")
			return typeof(r) == "table" and r.Hola == true
		end, 20)
		-- Fuera de la Guerra (si no, en Studio puede entrar a una partida de uno).
		DataManager.SetAjuste(jugador, "IgnorarGuerra", true)
		task.wait(1)
		local CollectionServiceR = game:GetService("CollectionService")
		local AntiCheatR = require(Systems.AntiCheat)
		local nodos = CollectionServiceR:GetTagged("NodoRecoleccion")
		local conPrompt, encendidos = 0, 0
		local porTipo: { [string]: BasePart } = {}
		for _, n in nodos do
			local pp = n:FindFirstChildOfClass("ProximityPrompt")
			if pp then
				conPrompt += 1
				if pp.Enabled then
					encendidos += 1
				end
			end
			local id = n:GetAttribute("Nodo")
			if typeof(id) == "string" and n:IsA("BasePart") and not porTipo[id] then
				porTipo[id] = n
			end
		end
		comprobar(
			"REC-00",
			#nodos > 0 and conPrompt == #nodos and encendidos == #nodos,
			`servidor: {#nodos} nodos con la etiqueta, {conPrompt} con cartel, {encendidos} encendidos`
		)
		-- Guerra: nodos de la arena (árboles, piedra, hierro).
		local arena = 0
		for _, d in workspace:GetDescendants() do
			if d:IsA("ProximityPrompt") and d.Parent and d.Parent:GetAttribute("Recurso") ~= nil then
				arena += 1
			end
		end
		caso("REC-ARENA", "OBSERVADO", `carteles de nodos de la Guerra en el mundo: {arena}`)
		-- 25/12: los nodos de la Guerra entregan siempre. Sin partida (el QA no
		-- está en ningún equipo), al mantener la E el material va a la mochila.
		local GuerraConfigR = require(ReplicatedStorage.Configs.GuerraConfig)
		local function contar(itemId: string): number
			local d = DataManager.GetData(jugador)
			local n = 0
			if d then
				for _, it in d.Inventario.Slots do
					if it.ItemId == itemId then
						n += it.Cantidad
					end
				end
			end
			return n
		end
		local vistosRecurso: { [string]: boolean } = {}
		for _, d in workspace:GetDescendants() do
			local recurso = d:IsA("BasePart") and d:GetAttribute("Recurso")
			if typeof(recurso) ~= "string" or vistosRecurso[recurso] then
				continue
			end
			local def = GuerraConfigR.Recursos[recurso :: any]
			if not def then
				continue
			end
			vistosRecurso[recurso] = true
			local nodo = d :: BasePart
			AntiCheatR.Mover(jugador, CFrame.new(nodo.Position + Vector3.new(4, 3, 0)))
			task.wait(2)
			local visto = cliente("Prompts", nodo.Name)
			local antes = contar(def.Item)
			local r = cliente("Mantener", nodo.Position, def.Duracion + 0.2)
			task.wait(0.5)
			local despues = contar(def.Item)
			comprobar(
				"REC-GUERRA-" .. recurso,
				despues - antes == def.Cantidad,
				`sin partida, junto a {nodo.Name} ({recurso}): E visible [{tostring(visto and visto.Vistos)}]; mantener {tostring(r and (r.Error or r.Ok))}; {def.Item} {antes} → {despues} (esperado +{def.Cantidad})`
			)
			-- Segunda vez enseguida: espera personal, no entrega de nuevo.
			local r2 = cliente("Mantener", nodo.Position, def.Duracion + 0.2)
			task.wait(0.5)
			comprobar(
				"REC-GUERRA-" .. recurso .. "-ESPERA",
				contar(def.Item) == despues,
				`segunda recolección inmediata: {def.Item} {despues} → {contar(def.Item)} (espera personal de {def.Respawn} s); {tostring(r2 and (r2.Error or r2.Ok))}`
			)
		end
		-- El place de QA no tiene mapa: un piso bajo la zona de los nodos de
		-- prueba para poder pararse al lado (en el juego lo pone el mapa).
		local piso = Instance.new("Part")
		piso.Name = "QA_PisoRecoleccion"
		piso.Anchored = true
		piso.Size = Vector3.new(160, 1, 120)
		piso.CFrame = CFrame.new(90, -0.5, -60)
		piso.Parent = workspace
		for id, n in porTipo do
			AntiCheatR.Mover(jugador, CFrame.new(n.Position + Vector3.new(4, 3, 0)))
			task.wait(3)
			local r = cliente("Prompts", n.Name)
			local rs = c() and c().Raiz.Position or Vector3.zero
			caso(
				"REC-DATO-" .. id,
				"OBSERVADO",
				`servidor: nodo en {math.floor(n.Position.X)},{math.floor(n.Position.Y)},{math.floor(n.Position.Z)}, jugador en {math.floor(rs.X)},{math.floor(rs.Y)},{math.floor(rs.Z)}; cliente: raíz {tostring(r and r.Raiz)}, streaming {tostring(r and r.Streaming)}, copias [{tostring(r and r.Copias)}]`
			)
			local visto = typeof(r) == "table" and typeof(r.Vistos) == "string" and string.find(r.Vistos, n.Name, 1, true) ~= nil
			comprobar(
				"REC-" .. id,
				visto,
				`junto a {n.Name}: servicio {tostring(r and r.Servicio)}, visibles [{tostring(r and r.Vistos)}]; cercanos [{tostring(r and r.Cercanos)}]; error {tostring(r and r.Error)}`
			)
		end
		return
	end
	local soloV = if marcaSolo then marcaSolo:GetAttribute("Solo") else nil
	if typeof(soloV) == "string" and string.sub(soloV, 1, 7) == "VfxMago" then
		esperar(function()
			return DataManager.GetData(jugador) ~= nil and c() ~= nil
		end, 30)
		local listoV = esperar(function()
			local r = cliente("Hola")
			return typeof(r) == "table" and r.Hola == true
		end, 20)
		comprobar("ARR-06", listoV, "Cliente de QA conectado por remote")
		DataManager.SetAjuste(jugador, "IgnorarGuerra", true)
		task.wait(1)
		marcaSoloGlobal = marcaSolo
		vfxMago()
		return
	end
	if marcaSolo and marcaSolo:GetAttribute("Solo") == "Archimago" then
		esperar(function()
			return DataManager.GetData(jugador) ~= nil and c() ~= nil
		end, 30)
		local listoA = esperar(function()
			local r = cliente("Hola")
			return typeof(r) == "table" and r.Hola == true
		end, 20)
		comprobar("ARR-06", listoA, "Cliente de QA conectado por remote")
		DataManager.SetAjuste(jugador, "IgnorarGuerra", true)
		task.wait(1)
		archimago()
		return
	end
	if marcaSolo and marcaSolo:GetAttribute("Solo") == "Profeta" then
		esperar(function()
			return DataManager.GetData(jugador) ~= nil and c() ~= nil
		end, 30)
		local listoP = esperar(function()
			local r = cliente("Hola")
			return typeof(r) == "table" and r.Hola == true
		end, 20)
		comprobar("ARR-06", listoP, "Cliente de QA conectado por remote")
		DataManager.SetAjuste(jugador, "IgnorarGuerra", true)
		task.wait(1)
		profeta()
		return
	end
	if marcaSolo and marcaSolo:GetAttribute("Solo") == "Guerrero" then
		esperar(function()
			return DataManager.GetData(jugador) ~= nil and c() ~= nil
		end, 30)
		local listoG = esperar(function()
			local r = cliente("Hola")
			return typeof(r) == "table" and r.Hola == true
		end, 20)
		comprobar("ARR-06", listoG, "Cliente de QA conectado por remote")
		DataManager.SetAjuste(jugador, "IgnorarGuerra", true)
		task.wait(1)
		guerrero()
		return
	end
	if marcaSolo and marcaSolo:GetAttribute("Solo") == "BarraCasteo" then
		esperar(function()
			return DataManager.GetData(jugador) ~= nil and c() ~= nil
		end, 30)
		local listoB = esperar(function()
			local r = cliente("Hola")
			return typeof(r) == "table" and r.Hola == true
		end, 20)
		comprobar("ARR-06", listoB, "Cliente de QA conectado por remote")
		DataManager.SetAjuste(jugador, "IgnorarGuerra", true)
		task.wait(1)
		barraCasteo()
		return
	end
	if marcaSolo and marcaSolo:GetAttribute("Solo") == "Gemas" then
		esperar(function()
			return DataManager.GetData(jugador) ~= nil and c() ~= nil
		end, 30)
		local listoGe = esperar(function()
			local r = cliente("Hola")
			return typeof(r) == "table" and r.Hola == true
		end, 20)
		comprobar("ARR-06", listoGe, "Cliente de QA conectado por remote")
		DataManager.SetAjuste(jugador, "IgnorarGuerra", true)
		task.wait(1)
		gemasJoyeria()
		return
	end
	if marcaSolo and marcaSolo:GetAttribute("Solo") == "Ventanas" then
		esperar(function()
			return DataManager.GetData(jugador) ~= nil and c() ~= nil
		end, 30)
		local listoV = esperar(function()
			local r = cliente("Hola")
			return typeof(r) == "table" and r.Hola == true
		end, 20)
		comprobar("ARR-06", listoV, "Cliente de QA conectado por remote")
		DataManager.SetAjuste(jugador, "IgnorarGuerra", true)
		task.wait(1)
		ventanas()
		return
	end
	if marcaSolo and marcaSolo:GetAttribute("Solo") == "Geometra" then
		esperar(function()
			return DataManager.GetData(jugador) ~= nil and c() ~= nil
		end, 30)
		local listoG = esperar(function()
			local r = cliente("Hola")
			return typeof(r) == "table" and r.Hola == true
		end, 20)
		comprobar("ARR-06", listoG, "Cliente de QA conectado por remote")
		DataManager.SetAjuste(jugador, "IgnorarGuerra", true)
		task.wait(1)
		geometra()
		return
	end
	if marcaSolo and marcaSolo:GetAttribute("Solo") == "Facciones" then
		esperar(function()
			return DataManager.GetData(jugador) ~= nil and c() ~= nil
		end, 30)
		local listoF = esperar(function()
			local r = cliente("Hola")
			return typeof(r) == "table" and r.Hola == true
		end, 20)
		comprobar("ARR-06", listoF, "Cliente de QA conectado por remote")
		facciones()
		return
	end
	arranque()
	-- En la zona de pruebas todos entran a un equipo de la Guerra, y ahí la
	-- muerte es rápida (5 s, sin resurrección). La QA prueba la muerte común.
	local ignorar = DataManager.SetAjuste(jugador, "IgnorarGuerra", true)
	task.wait(1)
	caso("ARR-09", "OBSERVADO", `Ignorar Guerra: {tostring(ignorar)}; equipo ahora {tostring(jugador.Team)}`)
	-- Nivel máximo: las legendarias cuestan más maná del que tiene un nivel 1.
	DataManager.AddExperience(jugador, 10 ^ 9)
	task.wait(1)
	if not c() then
		error("el jugador no tiene combatiente")
	end
	-- El cliente de QA tiene que estar escuchando.
	local listo = esperar(function()
		local r = cliente("Hola")
		return typeof(r) == "table" and r.Hola == true
	end, 20)
	comprobar("ARR-06", listo, "Cliente de QA conectado por remote")
	claseYEscudo()
	munieco = crearMunieco("QA_Munieco", 6)
	comprobar("ARR-07", munieco ~= nil, "Muñeco enemigo registrado en el motor")
	curarTodo(c())
	baseGolpe = golpe(100)
	caso(
		"ARR-08",
		"OBSERVADO",
		`Golpe base de 100 físico sin protecciones: perdió {math.floor(baseGolpe + 0.5)} de vida`
	)
	-- La primera habilidad necesita la Fe en 0: cambio de clase.
	if OTRA then
		elegir(OTRA)
		elegir(CLASE)
	end
	local manaMax = c() and c().Stats.ManaMax or 0
	local d0 = DataManager.GetData(jugador)
	caso(
		"ARR-10",
		if manaMax >= 200 then "APROBADO" else "FALLA",
		`Nivel {d0 and d0.Nivel}, maná máximo {math.floor(manaMax)} (la más cara cuesta 200)`
	)
	pruebasFe()
	local marca = game:GetService("ServerStorage"):FindFirstChild("RaidBloxQA_Auto")
	local filtro = marca and marca:GetAttribute("Habilidades")
	local soloIds = args.Habilidades
		or (if typeof(filtro) == "string" and filtro ~= "" then string.split(filtro, ",") else nil)
	for i = 1, 30 do
		local id = string.format("PALADIN_%03d", i)
		if not soloIds or table.find(soloIds, id) then
			local okH, e = pcall(habilidad, id)
			if not okH then
				caso(id .. "-X", "FALLA", "Error en la prueba: " .. tostring(e))
			end
		end
	end
	reiniciar()
	muerteYReaparicion()
	muerteEnCasteo()
	reiniciar()
	estres()
	simulador()
end)
if not ok then
	caso("QA-ERROR", "FALLA", tostring(err))
end

local resumen = { APROBADO = 0, FALLA = 0, PENDIENTE = 0, OBSERVADO = 0, NO_APLICA = 0 }
for _, k in casos do
	resumen[k.Estado] = (resumen[k.Estado] or 0) + 1
end
print(`[QA] RESUMEN|{HttpService:JSONEncode(resumen)}|segundos {math.floor(os.clock() - T0)}`)
for i, e in errores do
	print(`[QA] ERROR|{i}|{e}`)
end
StudioTestService:EndTest({ Resumen = resumen, Errores = #errores, Segundos = os.clock() - T0 })
