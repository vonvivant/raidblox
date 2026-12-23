--!nonstrict
-- (--!nonstrict a propósito: es una herramienta de QA fuera de src/, que toca
-- tablas internas de los sistemas sin sus tipos; el juego sigue en --!strict.)
-- QA multijugador del Paladín (solo en el place de tools/qa-studio armado con
-- qa-multi.project.json, que trae la marca ServerStorage.RaidBloxQA_Multi).
-- Corre en el servidor local de Studio con 5 jugadores de prueba:
--   A  Player1  Paladín (Party)
--   B  Player2  Chatarrero (fuera de la Party)
--   C  Player3  Guerrero/otra clase (Party), recibe el daño y muere
--   D  Player4  Paladín (Party), el segundo Paladín
--   E  Player5  otra clase (Party)
-- Cada caso sale por el log como [QA] CASO|<id>|<estado>|<detalle>.

local HttpService = game:GetService("HttpService")
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")

if not RunService:IsStudio() or not ServerStorage:FindFirstChild("RaidBloxQA_Multi") then
	return
end

local Systems = ServerScriptService:WaitForChild("Systems")
local CombatManager = require(Systems.Combate.CombatManager)
local DataManager = require(Systems.DataManager)
local GrupoManager = require(Systems.GrupoManager)
local BandoManager = require(Systems.BandoManager)
local AntiCheat = require(Systems.AntiCheat)
local Resurrecciones = require(Systems.Combate.Resurrecciones)
local Estadisticas = require(Systems.Combate.Estadisticas)
local Configs = ReplicatedStorage:WaitForChild("Configs")
local ClassConfig = require(Configs.ClassConfig)
local PaladinConfig = require(Configs.PaladinConfig)
local B = PaladinConfig.Balance
local CLASE = PaladinConfig.ClaseId

print("[QA] VERSION|multi 11")

local casos = {}
local errores = {}
local T0 = os.clock()

local function caso(id: string, estado: string, detalle: string)
	table.insert(casos, { Id = id, Estado = estado, Detalle = detalle })
	print(`[QA] CASO|{id}|{estado}|{detalle}`)
end
local function comprobar(id: string, cond: boolean, detalle: string): boolean
	caso(id, if cond then "APROBADO" else "FALLA", detalle)
	return cond
end
LogService.MessageOut:Connect(function(msg, tipo)
	if tipo == Enum.MessageType.MessageError and #errores < 40 then
		table.insert(errores, string.sub(msg, 1, 300))
	end
end)

------------------------------------------------------------------------
-- Canal con los clientes de QA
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

local function cliente(p: Player, accion: string, ...): any
	siguiente += 1
	local id = siguiente
	pendientes[id] = { Listo = false }
	orden:FireClient(p, id, accion, ...)
	local t = os.clock()
	while not pendientes[id].Listo and os.clock() - t < 15 do
		task.wait(0.05)
	end
	local r = pendientes[id]
	pendientes[id] = nil
	return if r.Listo then r.Datos else { Error = "sin respuesta del cliente" }
end

local function avisos(p: Player): string
	local r = cliente(p, "Avisos")
	return if typeof(r) == "table" and typeof(r.Lista) == "table" then table.concat(r.Lista, " / ") else ""
end

------------------------------------------------------------------------
-- Utilidades
------------------------------------------------------------------------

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

local function cb(p: Player): any
	return CombatManager.DeJugador(p)
end
local function vivo(p: Player): boolean
	local x = cb(p)
	return x ~= nil and CombatManager.EstaVivo(x) and x.Modelo == p.Character and not Resurrecciones.EstaCaido(p)
end
local function fe(p: Player): number
	local n = p:GetAttribute("FeCargas")
	return if typeof(n) == "number" then n else -1
end
local function efectos(p: Player): string
	local x = cb(p)
	local e = x and x.Modelo:GetAttribute("Efectos")
	local l = {}
	if typeof(e) == "string" then
		for parte in string.gmatch(e, "[^;]+") do
			table.insert(l, string.match(parte, "^([^|]+)") or parte)
		end
	end
	table.sort(l)
	return table.concat(l, ", ")
end
local function curar(p: Player)
	local x = cb(p)
	if x and CombatManager.EstaVivo(x) then
		x.Humanoid.Health = x.Humanoid.MaxHealth
		CombatManager.FijarRecurso(x, 1)
	end
end
local function listo(p: Player)
	local x = cb(p)
	if x then
		x.BloqueoHasta = 0
		CombatManager.ReiniciarCooldowns(x, function()
			return true
		end)
	end
end
local function elegir(p: Player, clase: string)
	cliente(p, "ElegirClase", clase)
	esperar(function()
		local d = DataManager.GetData(p)
		return d ~= nil and d.Clase == clase and cb(p) ~= nil
	end, 6)
end
-- Por AntiCheat.Mover: un CFrame asignado a mano lo revierte el anti-cheat
-- (devuelve al jugador a donde estaba) y deja la escena desarmada.
local function llevar(p: Player, cf: CFrame)
	for _ = 1, 5 do
		local x = cb(p)
		if not x then
			return
		end
		AntiCheat.Mover(p, cf)
		task.wait(0.3)
		x = cb(p)
		if x and (x.Raiz.Position - cf.Position).Magnitude < 2 then
			return
		end
	end
end
local function matar(p: Player)
	local x = cb(p)
	if x and CombatManager.EstaVivo(x) then
		x.Humanoid.Health = 0
	end
	esperar(function()
		return Resurrecciones.EstaCaido(p)
	end, 5)
end
local function reaparecer(p: Player)
	if not Resurrecciones.EstaCaido(p) then
		return
	end
	local t = os.clock()
	while os.clock() - t < 40 and not vivo(p) do
		if Resurrecciones.EstaCaido(p) then
			Resurrecciones.Coordinador():Voluntaria(p)
		end
		task.wait(0.5)
	end
end
local function personajes(p: Player): number
	local n = 0
	for _, m in workspace:GetChildren() do
		if m:IsA("Model") and m.Name == p.Name and m:FindFirstChildOfClass("Humanoid") then
			n += 1
		end
	end
	return n
end

-- Estado de cada jugador para entender un rechazo (bando, equipo, política).
local function diag(etiqueta: string, lista: { Player })
	for _, p in lista do
		local d = DataManager.GetData(p)
		local v = Resurrecciones.Coordinador():De(p)
		local linea =
			`[QA] DIAG|{etiqueta}|{p.Name}|bando {tostring(BandoManager.De(p))}|equipo {tostring(p.Team)}|ignora {tostring(
				d and d.Ajustes.IgnorarGuerra
			)}|vida {if v then tostring(v.Estado) else "?"}`
		if v and v.Estado == "Caido" then
			linea ..= `|revivible {tostring(v.Revivible)}|ventana {math.floor(v.Vence - v.Muerte)}`
		end
		print(linea)
	end
end

local munieco: any = nil
local function crearMunieco(cerca: Player): any
	local x = cb(cerca)
	local modelo = Instance.new("Model")
	modelo.Name = "QA_Munieco"
	local raiz = Instance.new("Part")
	raiz.Name = "HumanoidRootPart"
	raiz.Size = Vector3.new(2, 2, 1)
	raiz.Anchored = true
	raiz.CanCollide = false
	raiz.CFrame = x.Raiz.CFrame * CFrame.new(0, 0, -8)
	raiz.Parent = modelo
	local hum = Instance.new("Humanoid")
	hum.Parent = modelo
	modelo.PrimaryPart = raiz
	modelo.Parent = workspace
	return CombatManager.RegistrarNpc(modelo, "QA Muñeco", 10, Estadisticas.DeEnemigo(1000000, 20, 0))
end
local function golpe(p: Player, cantidad: number, escuela: string?): number
	local x = cb(p)
	if not x or not munieco or not CombatManager.EstaVivo(x) then
		return -1
	end
	local antes = x.Humanoid.Health
	CombatManager.DanioDirecto(munieco, x, cantidad, (escuela or "Fisico") :: any, false)
	return antes - x.Humanoid.Health
end
local function llenarFe(p: Player, n: number): number
	local x = cb(p)
	if munieco and x then
		munieco.Modelo:PivotTo(x.Raiz.CFrame * CFrame.new(0, 0, -6) * CFrame.Angles(0, math.pi, 0))
	end
	local t = os.clock()
	while fe(p) < n and os.clock() - t < 20 do
		golpe(p, 5)
		curar(p)
		task.wait(0.8)
	end
	return fe(p)
end

local indice = {}
for i, h in ClassConfig.Clases[CLASE].Habilidades do
	indice[h.Id] = i
end

-- Lanza una habilidad del Paladín `p` sobre `objetivo` por el remote real.
local function usar(p: Player, id: string, objetivo: Player?, punto: Vector3?): any
	local ficha = B.Fichas[id]
	listo(p)
	llenarFe(p, ficha.Fe)
	curar(p)
	avisos(p)
	local x = cb(p)
	local mana = x.Mana
	local minimo = x.Mana
	local vigia = RunService.Heartbeat:Connect(function()
		if x.Mana < minimo then
			minimo = x.Mana
		end
	end)
	local f0 = fe(p)
	local modelo = if objetivo and objetivo.Character then objetivo.Character else nil
	cliente(p, "Usar", indice[id], modelo, punto)
	task.wait(0.4 + (ficha.Casteo or 0))
	esperar(function()
		return x.Casteo == nil
	end, 6)
	task.wait(0.3)
	vigia:Disconnect()
	return {
		Mana = mana - minimo,
		Fe = f0 - fe(p),
		Recarga = CombatManager.EnRecarga(p, id),
		Aviso = avisos(p),
	}
end

------------------------------------------------------------------------
-- Escenarios
------------------------------------------------------------------------

local A, Bj, C, D, E

local function preparar()
	for _, p in { A, Bj, C, D, E } do
		DataManager.SetAjuste(p, "IgnorarGuerra", true)
		DataManager.AddExperience(p, 10 ^ 9)
	end
	task.wait(1)
	elegir(A, CLASE)
	elegir(D, CLASE)
	elegir(Bj, "Chatarrero")
	local otra = nil
	for id, def in ClassConfig.Clases do
		if id ~= CLASE and id ~= "SinClase" and id ~= "Chatarrero" and not def.Elemental and not otra then
			otra = id
		end
	end
	elegir(C, otra)
	elegir(E, otra)
	GrupoManager.Formar(A, { C, D, E })
	task.wait(0.5)
	-- Todos juntos, a 4 studs uno de otro.
	local base = cb(A).Raiz.CFrame
	llevar(Bj, base * CFrame.new(-8, 0, -8))
	llevar(C, base * CFrame.new(6, 0, 3))
	llevar(D, base * CFrame.new(-6, 0, 6))
	llevar(E, base * CFrame.new(10, 0, -4))
	task.wait(0.5)
	munieco = crearMunieco(C)
	comprobar(
		"MP-00",
		GrupoManager.MismoGrupo(A, C)
			and GrupoManager.MismoGrupo(A, D)
			and not GrupoManager.MismoGrupo(A, Bj)
			and munieco ~= nil,
		`Party A+C+D+E, Chatarrero B afuera; clases {DataManager.GetData(A).Clase}/{DataManager.GetData(Bj).Clase}/{DataManager.GetData(
			C
		).Clase}/{DataManager.GetData(D).Clase}`
	)
end

-- Habilidades de aliado de A sobre C: cobro, recarga y efecto en C.
local function aliados()
	for _, id in
		{ "PALADIN_002", "PALADIN_004", "PALADIN_005", "PALADIN_007", "PALADIN_015", "PALADIN_018", "PALADIN_024" }
	do
		local hab = ClassConfig.Clases[CLASE].Habilidades[indice[id]]
		local ficha = B.Fichas[id]
		matar(C)
		reaparecer(C)
		llevar(C, cb(A).Raiz.CFrame * CFrame.new(6, 0, 3))
		curar(C)
		if id == "PALADIN_005" then
			local xc = cb(C)
			xc.Humanoid.Health = xc.Humanoid.MaxHealth * 0.5
		elseif id == "PALADIN_007" then
			table.insert(
				cb(C).Buffs,
				{ Fuente = "QA_Debil", Stat = "Defensa", Porcentaje = -30, Hasta = CombatManager.Ahora() + 60 }
			)
		end
		local vidaC = cb(C).Humanoid.Health
		local maxC = cb(C).Humanoid.MaxHealth
		local r = usar(A, id, C, nil)
		local xc = cb(C)
		local quedaDebil = false
		for _, b in xc.Buffs do
			if b.Fuente == "QA_Debil" then
				quedaDebil = true
			end
		end
		local escuela = if ficha.Escudo and ficha.Escudo.Escuela then ficha.Escudo.Escuela else "Fisico"
		curar(C)
		local perdio = golpe(C, 100, escuela)
		comprobar(
			`{id}-MP-A`,
			r.Recarga and math.abs(r.Mana - ficha.Mana) <= 1 and r.Fe >= ficha.Fe,
			`{hab.Nombre} sobre C: maná −{math.floor(r.Mana + 0.5)}/{ficha.Mana}, Fe −{r.Fe}/{ficha.Fe}, recarga {tostring(
				r.Recarga
			)}; C: vida {math.floor(vidaC)}→{math.floor(xc.Humanoid.Health)} de {math.floor(maxC)}→{math.floor(
				xc.Humanoid.MaxHealth
			)}, efectos [{efectos(C)}], debilitamiento {if quedaDebil then "sigue" else "no"}; golpe de 100 {escuela} → {math.floor(
				perdio + 0.5
			)}{if r.Aviso ~= "" then ` · aviso «{r.Aviso}»` else ""}`
		)
		-- Objetivo inválido: enemigo en lugar de aliado y aliado fuera de alcance.
		if hab.Objetivo == "Aliado" then
			local m0 = cb(A).Mana
			local ra = usar(A, id, nil, nil)
			caso(
				`{id}-MP-C`,
				"OBSERVADO",
				`Sin objetivo aliado elegido: recarga {tostring(ra.Recarga)}, maná −{math.floor(ra.Mana + 0.5)}{if ra.Aviso
						~= ""
					then ` · «{ra.Aviso}»`
					else ""} (sobre sí mismo si la habilidad lo permite)`
			)
			-- Lejos, anclado: fuera de la plataforma de QA caería al vacío.
			cb(C).Raiz.Anchored = true
			llevar(C, cb(A).Raiz.CFrame * CFrame.new(200, 0, 0))
			task.wait(0.3)
			local rl = usar(A, id, C, nil)
			cb(C).Raiz.Anchored = false
			comprobar(
				`{id}-MP-Lejos`,
				not rl.Recarga and math.abs(rl.Mana) <= 1,
				`C a 200 studs: rechazo sin cobro{if rl.Aviso ~= "" then ` · «{rl.Aviso}»` else ""}`
			)
			llevar(C, cb(A).Raiz.CFrame * CFrame.new(6, 0, 3))
			local _ = m0
		end
	end
end

-- Redirección: 100 de daño a C con la Interposición de A activa.
local function redireccion()
	for _, id in { "PALADIN_003", "PALADIN_011", "PALADIN_014", "PALADIN_019", "PALADIN_028" } do
		matar(A)
		reaparecer(A)
		matar(C)
		reaparecer(C)
		llevar(C, cb(A).Raiz.CFrame * CFrame.new(6, 0, 3))
		curar(A)
		curar(C)
		local hab = ClassConfig.Clases[CLASE].Habilidades[indice[id]]
		local r = usar(A, id, C, nil)
		curar(A)
		curar(C)
		local va, vc = cb(A).Humanoid.Health, cb(C).Humanoid.Health
		local feA = fe(A)
		golpe(C, 100)
		task.wait(0.3)
		local da, dc = va - cb(A).Humanoid.Health, vc - cb(C).Humanoid.Health
		comprobar(
			`{id}-MP-Red`,
			r.Recarga and da > 0 and da + dc <= 100.5,
			`{hab.Nombre}: golpe de 100 a C → C pierde {math.floor(dc + 0.5)}, A pierde {math.floor(da + 0.5)} (suma {math.floor(
				da + dc + 0.5
			)} ≤ 100), Fe de A {feA}→{fe(A)}; efectos C [{efectos(C)}]{if r.Aviso ~= ""
				then ` · «{r.Aviso}»`
				else ""}`
		)
	end
end

-- Corazón de Mártir de A sobre C, y el de dos Paladines.
local function prevencion()
	matar(C)
	reaparecer(C)
	llevar(C, cb(A).Raiz.CFrame * CFrame.new(6, 0, 3))
	local r = usar(A, "PALADIN_022", C, nil)
	golpe(C, 1e6)
	local salvo = vivo(C)
	golpe(C, 1e6)
	comprobar(
		"PALADIN_022-MP",
		r.Recarga and salvo and not vivo(C),
		`Corazón de Mártir sobre C: 1.er letal salva {tostring(salvo)}, 2.º letal mata {tostring(not vivo(C))}`
	)
	reaparecer(C)
	llevar(C, cb(A).Raiz.CFrame * CFrame.new(6, 0, 3))
	reaparecer(D)
	llevar(D, cb(C).Raiz.CFrame * CFrame.new(-4, 0, 0))
	local ra = usar(A, "PALADIN_022", C, nil)
	local rd = usar(D, "PALADIN_022", C, nil)
	local salvos = 0
	for _ = 1, 3 do
		golpe(C, 1e6)
		if vivo(C) then
			salvos += 1
		end
	end
	caso(
		"PALADIN_022-MP-Dos",
		"OBSERVADO",
		`Dos Paladines con Corazón de Mártir sobre C: A recarga {tostring(ra.Recarga)} «{ra.Aviso}», D recarga {tostring(
			rd.Recarga
		)} «{rd.Aviso}»; salvado {salvos} vez/veces`
	)
	reaparecer(C)
end

-- Guardia de los Caídos (023) sobre C: el efecto, y al morir la ventana es de
-- 150 s (guion #14). Después, la reaparición automática al vencer (#9).
local function guardiaYVencimiento()
	reaparecer(C)
	llevar(C, cb(A).Raiz.CFrame * CFrame.new(6, 0, 3))
	local ficha = B.Fichas.PALADIN_023
	local r = usar(A, "PALADIN_023", C, nil)
	local ef = efectos(C)
	comprobar(
		"PALADIN_023-MP-A",
		r.Recarga
			and math.abs(r.Mana - ficha.Mana) <= 1
			and r.Fe >= ficha.Fe
			and string.find(ef, "Guardia de los Caídos", 1, true) ~= nil,
		`Guardia de los Caídos sobre C: maná −{math.floor(r.Mana + 0.5)}/{ficha.Mana}, Fe −{r.Fe}/{ficha.Fe}, recarga {tostring(
			r.Recarga
		)}; efectos de C [{ef}]{if r.Aviso ~= "" then ` · «{r.Aviso}»` else ""}`
	)
	matar(C)
	local v = Resurrecciones.Coordinador():De(C)
	local ventana = if v then v.Vence - v.Muerte else -1
	comprobar(
		"PALADIN_023-MP-Ventana",
		math.abs(ventana - 150) < 1,
		`C cae con la Guardia: ventana {math.floor(ventana + 0.5)} s (esperada 150)`
	)
	-- Vencimiento: se acorta la ventana y C tiene que volver solo, una vez.
	Resurrecciones.Acortar(C, 1)
	esperar(function()
		return vivo(C)
	end, 12)
	comprobar(
		"VID-MP-Vence",
		vivo(C) and personajes(C) == 1,
		`Al vencer la ventana C reaparece solo: vivo {tostring(vivo(C))}, personajes {personajes(C)}`
	)
end

-- Escudos de dos Paladines sobre C: topes.
local function topes()
	llevar(C, cb(A).Raiz.CFrame * CFrame.new(6, 0, 3))
	for _, id in { "PALADIN_002", "PALADIN_024" } do
		matar(C)
		reaparecer(C)
		llevar(C, cb(A).Raiz.CFrame * CFrame.new(6, 0, 3))
		reaparecer(D)
		llevar(D, cb(C).Raiz.CFrame * CFrame.new(-4, 0, 0))
		usar(A, id, C, nil)
		usar(D, id, C, nil)
		usar(A, id, C, nil)
		local total = 0
		for n in string.gmatch(efectos(C), "Escudo sagrado (%d+)") do
			total += tonumber(n) or 0
		end
		-- Tope por Paladín (Max de la ficha) y tope total sobre la persona
		-- (TopeVidaMax × vida máxima, sumando todas las fuentes).
		local porFuente = B.Fichas[id].Escudo and B.Fichas[id].Escudo.Max or math.huge
		local topeTotal = B.Escudos.TopeVidaMax * cb(C).Humanoid.MaxHealth
		comprobar(
			`{id}-MP-Tope`,
			total <= topeTotal + 0.5 and total <= 2 * porFuente,
			`Dos Paladines, tres aplicaciones: escudo total {total} (tope por Paladín {porFuente}, tope total {math.floor(
				topeTotal
			)})`
		)
	end
end

-- Resurrecciones.
local function resurrecciones()
	-- Individual.
	reaparecer(C)
	llevar(C, cb(A).Raiz.CFrame * CFrame.new(5, 0, 0))
	matar(C)
	local r = usar(A, "PALADIN_013", nil, nil)
	esperar(function()
		return vivo(C)
	end, 6)
	comprobar(
		"PALADIN_013-MP-A",
		r.Recarga and vivo(C) and personajes(C) == 1,
		`Resurrección Sagrada: C vivo {tostring(vivo(C))}, personajes de C {personajes(C)}, maná −{math.floor(
			r.Mana + 0.5
		)}, Fe −{r.Fe}{if r.Aviso ~= "" then ` · «{r.Aviso}»` else ""}`
	)
	-- Sobre alguien vivo: no.
	local rv = usar(A, "PALADIN_013", nil, nil)
	comprobar(
		"PALADIN_013-MP-Vivo",
		not rv.Recarga and math.abs(rv.Mana) <= 1,
		`Nadie caído: rechazo sin cobro · «{rv.Aviso}»`
	)
	-- Masiva con menos caídos que el máximo, y uno que se va durante el casteo.
	for _, p in { C, D, E } do
		reaparecer(p)
		llevar(p, cb(A).Raiz.CFrame * CFrame.new(math.random(3, 8), 0, math.random(-4, 4)))
	end
	matar(C)
	matar(E)
	diag("antes de la masiva", { A, C, E })
	local rm = usar(A, "PALADIN_026", nil, nil)
	esperar(function()
		return vivo(C) and vivo(E)
	end, 8)
	comprobar(
		"PALADIN_026-MP-A",
		rm.Recarga and vivo(C) and vivo(E) and personajes(C) == 1 and personajes(E) == 1,
		`Resurrección Masiva con 2 caídos (máx {B.Fichas.PALADIN_026.Revive and B.Fichas.PALADIN_026.Revive.Max}): C {tostring(
			vivo(C)
		)}, E {tostring(vivo(E))}; maná −{math.floor(rm.Mana + 0.5)}{if rm.Aviso ~= ""
			then ` · «{rm.Aviso}»`
			else ""}`
	)
	-- El caído pide «Reaparecer ahora» mientras lo resucitan: se rechaza
	-- (Rescate) y la resurrección termina; nunca dos personajes.
	reaparecer(C)
	llevar(C, cb(A).Raiz.CFrame * CFrame.new(6, 0, 3))
	matar(C)
	task.wait(5.2)
	listo(A)
	llenarFe(A, B.Fichas.PALADIN_013.Fe)
	local x = cb(A)
	CombatManager.IntentarPorId(A, "PALADIN_013")
	task.wait(0.3)
	local vol, motivoVol = Resurrecciones.Coordinador():Voluntaria(C)
	esperar(function()
		return x.Casteo == nil and vivo(C)
	end, 6)
	task.wait(0.5)
	comprobar(
		"PALADIN_013-MP-Rescate",
		not vol and motivoVol == "Rescate" and vivo(C) and personajes(C) == 1,
		`C pide reaparecer durante el casteo: {tostring(vol)} ({tostring(motivoVol)}); C vivo {tostring(vivo(C))}, personajes {personajes(
			C
		)}`
	)
	-- DeathId viejo: C reaparece por su cuenta y después A intenta resucitar
	-- esa muerte: no hay caída vigente, no cobra.
	matar(C)
	task.wait(5.2)
	local vol2 = Resurrecciones.Coordinador():Voluntaria(C)
	esperar(function()
		return vivo(C)
	end, 10)
	local rv2 = usar(A, "PALADIN_013", nil, nil)
	comprobar(
		"PALADIN_013-MP-Vieja",
		vol2 and vivo(C) and personajes(C) == 1 and not rv2.Recarga and math.abs(rv2.Mana) <= 1,
		`C reapareció solo ({tostring(vol2)}); resucitar esa muerte: recarga {tostring(rv2.Recarga)}, maná −{math.floor(
			rv2.Mana + 0.5
		)} · «{rv2.Aviso}»`
	)
	-- Paladín y Chatarrero compiten por la misma caída.
	reaparecer(C)
	llevar(C, cb(A).Raiz.CFrame * CFrame.new(5, 0, 0))
	llevar(Bj, cb(A).Raiz.CFrame * CFrame.new(5, 0, 3))
	matar(C)
	listo(A)
	listo(Bj)
	llenarFe(A, B.Fichas.PALADIN_013.Fe)
	curar(Bj)
	CombatManager.IntentarPorId(A, "PALADIN_013")
	CombatManager.IntentarPorId(Bj, "ResurreccionDesfibrilador")
	task.wait(4)
	comprobar(
		"MP-Compiten",
		vivo(C) and personajes(C) == 1,
		`Paladín y Chatarrero a la vez: C vivo {tostring(vivo(C))}, personajes {personajes(C)}; recarga A {tostring(
			CombatManager.EnRecarga(A, "PALADIN_013")
		)}, recarga B {tostring(CombatManager.EnRecarga(Bj, "ResurreccionDesfibrilador"))} · A «{avisos(A)}» · B «{avisos(
			Bj
		)}»`
	)
	-- El Chatarrero revive a alguien que no es de su Party (regla del desfibrilador).
	matar(C)
	diag("antes del desfibrilador", { Bj, C })
	caso(
		"MP-Rivales",
		"OBSERVADO",
		`B y C rivales: {tostring(BandoManager.SonRivales(Bj, C))}; distancia {math.floor(
			(cb(Bj).Raiz.Position - (Resurrecciones.De(C) and Resurrecciones.De(C).Posicion or cb(Bj).Raiz.Position)).Magnitude
		)}`
	)
	listo(Bj)
	curar(Bj)
	CombatManager.IntentarPorId(Bj, "ResurreccionDesfibrilador")
	esperar(function()
		return vivo(C)
	end, 6)
	comprobar(
		"MP-Chatarrero",
		vivo(C),
		`Chatarrero (fuera de la Party) revive a C: {tostring(vivo(C))} · «{avisos(Bj)}»`
	)
	-- Reserva al límite: la ventana se acorta a 1,5 s y la resurrección (2 s de
	-- casteo) se reserva antes: tiene que terminar.
	matar(C)
	Resurrecciones.Acortar(C, 1.5)
	listo(A)
	llenarFe(A, B.Fichas.PALADIN_013.Fe)
	CombatManager.IntentarPorId(A, "PALADIN_013")
	esperar(function()
		return vivo(C)
	end, 6)
	comprobar(
		"PALADIN_013-MP-Limite",
		vivo(C) and personajes(C) == 1,
		`Reservada con la ventana abierta y terminada después de vencer: C vivo {tostring(vivo(C))}`
	)
	-- Ventana ya vencida: no se reserva.
	matar(C)
	Resurrecciones.Acortar(C, 0.2)
	task.wait(0.4)
	local rr = usar(A, "PALADIN_013", nil, nil)
	caso(
		"PALADIN_013-MP-Vencida",
		if not rr.Recarga then "APROBADO" else "FALLA",
		`Ventana vencida: recarga {tostring(rr.Recarga)} · «{rr.Aviso}»`
	)
	reaparecer(C)
	-- Se desconecta durante el casteo de la masiva.
	for _, p in { C, E } do
		reaparecer(p)
		llevar(p, cb(A).Raiz.CFrame * CFrame.new(4, 0, 2))
	end
	matar(C)
	matar(E)
	listo(A)
	llenarFe(A, B.Fichas.PALADIN_026.Fe)
	CombatManager.IntentarPorId(A, "PALADIN_026")
	task.wait(0.5)
	E:Kick("QA: desconexión durante la Resurrección Masiva")
	task.wait(4)
	comprobar(
		"PALADIN_026-MP-Desconexion",
		vivo(C) and personajes(C) == 1,
		`E se desconecta durante el casteo: C vivo {tostring(vivo(C))}; recarga de A {tostring(
			CombatManager.EnRecarga(A, "PALADIN_026")
		)} (fallo parcial: cobra porque volvió uno)`
	)
end

------------------------------------------------------------------------
-- Geómetra en multijugador (orden del 20/12 21:06: GEOMETER_007 en PvP,
-- GEOMETER_023 y GEOMETER_027). Se corre aparte: ejecutar-multi.ps1 -Solo
-- Geometra (marca RaidBloxQA_Multi con Solo = "Geometra"). Roles:
--   A Player1  Paladín (Party)        B Player2  Chatarrero (fuera)
--   C Player3  aliado que cae (Party) D Player4  Geómetra (Party)
--   E Player5  compañero (Party); por momentos, segundo Geómetra
------------------------------------------------------------------------

local GeometraConfig = require(Configs.GeometraConfig)
local GB = require(Configs.GeometraBalanceConfig)
local GEO = GeometraConfig.ClaseId
local GeometraManager = nil
local PlanoGeometra = nil
local MecanismosComun = nil

local function equipar(p: Player, item: string): boolean
	DataManager.AddItem(p, item, 1)
	local dd = DataManager.GetData(p)
	for _, it in dd.Inventario.Slots do
		if it.ItemId == item then
			cliente(p, "Equipar", it.Uid)
			task.wait(0.6)
			return true
		end
	end
	return false
end
local function figurasDe(p: Player): number
	local pl = GeometraManager.PlanoDe(p)
	if not pl then
		return 0
	end
	local _, _, f = PlanoGeometra.Contar(pl)
	return f
end
local function pie(p: Player): Vector3
	local x = cb(p)
	return x.Raiz.Position - Vector3.new(0, 2.5, 0)
end
local function rapidaGeo(p: Player, forma: string, centro: Vector3, giro: number?)
	cliente(p, "Accion", "GeoRapida", {
		Forma = forma,
		Centro = centro,
		Giro = giro or 0,
		Solicitud = HttpService:GenerateGUID(false),
	})
	task.wait(0.8)
end
-- Fija el maná del Geómetra en `costo + margen` (no al máximo): así un
-- reembolso doble se vería (el máximo lo escondería).
local function manaJusto(p: Player, costo: number)
	local x = cb(p)
	local max = x.Stats.ManaMax or 1
	CombatManager.FijarRecurso(x, math.clamp((costo + 100) / max, 0, 1))
end
-- Lanza una técnica del Geómetra por el remote real. `esperarFin`: espera el
-- casteo. Devuelve gasto neto (inicio − final), gasto máximo (inicio − mínimo
-- visto), recarga y aviso.
local function usarGeo(p: Player, id: string, objetivo: Player?, punto: Vector3?, op: any?): any
	op = op or {}
	local hab = ClassConfig.Clases[GEO].Habilidades[GeometraConfig.Indice(id)]
	if not op.SinPreparar then
		listo(p)
		curar(p)
		if op.ManaJusto then
			manaJusto(p, hab.CostoMana)
		end
	end
	avisos(p)
	local x = cb(p)
	local m0 = x.Mana
	local minimo = m0
	-- Cobros y reembolsos: saltos de un frame a otro de casi todo el costo.
	-- La regeneración (rápida con poco maná) sube de a poco y no cuenta.
	local cobros, reembolsos = 0, 0
	local previo = m0
	local umbral = hab.CostoMana * 0.8
	local vigia = RunService.Heartbeat:Connect(function()
		local m = x.Mana
		minimo = math.min(minimo, m)
		if m <= previo - umbral then
			cobros += 1
		elseif m >= previo + umbral then
			reembolsos += 1
		end
		previo = m
	end)
	local modelo = if objetivo and objetivo.Character then objetivo.Character else nil
	cliente(p, "Usar", GeometraConfig.Indice(id), modelo, punto)
	if op.Durante then
		task.wait(op.EsperaDurante or 0.6)
		op.Durante()
	end
	task.wait(0.4 + (hab.TiempoCasteo or 0))
	esperar(function()
		return x.Casteo == nil
	end, 8)
	task.wait(op.Despues or 0.4)
	vigia:Disconnect()
	return {
		Neto = m0 - x.Mana,
		Max = m0 - minimo,
		Costo = hab.CostoMana,
		Cobros = cobros,
		Reembolsos = reembolsos,
		Recarga = CombatManager.EnRecarga(p, id),
		Aviso = avisos(p),
	}
end
local function txtUso(r: any): string
	return `maná −{math.floor(r.Max + 0.5)} (neto {math.floor(r.Neto + 0.5)}, ficha {r.Costo}; cobros {r.Cobros}, reembolsos {r.Reembolsos}), recarga {tostring(r.Recarga)}{if r.Aviso ~= ""
		then ` · «{r.Aviso}»`
		else ""}`
end
local function simetriaPublicada(p: Player): number?
	local x = cb(p)
	local e = x and x.Modelo:GetAttribute("Efectos")
	if typeof(e) ~= "string" then
		return nil
	end
	local n = string.match(e, "Simetría (%d+)")
	return if n then tonumber(n) else nil
end
local function todosVivos(lista: { Player })
	for _, p in lista do
		reaparecer(p)
		curar(p)
	end
end
-- Máximo de personajes de un jugador visto mientras corre `fn`.
local function vigilarPersonajes(lista: { Player }, segundos: number): { [Player]: number }
	local maximo = {}
	local t = os.clock()
	while os.clock() - t < segundos do
		for _, p in lista do
			maximo[p] = math.max(maximo[p] or 0, personajes(p))
		end
		task.wait(0.1)
	end
	return maximo
end

local function geoPvP()
	-- 8 y 9 de GEOMETER_007: jugador rival en PvP válido / fuera de PvP.
	todosVivos({ D, Bj })
	local okD = DataManager.SetFaccion(D, "Rojo")
	local okB = DataManager.SetFaccion(Bj, "Azul")
	-- Lejos de los demás (los cuerpos de C y A frenarían el empuje).
	GeometraManager.Limpiar(D)
	llevar(D, cb(D).Raiz.CFrame * CFrame.new(-30, 0, 20))
	llevar(Bj, cb(D).Raiz.CFrame * CFrame.new(0, 0, -7))
	task.wait(0.5)
	local p0 = cb(Bj).Raiz.Position
	local r0 = usarGeo(D, "GEOMETER_007", Bj, nil)
	local mov0 = (cb(Bj).Raiz.Position - p0).Magnitude
	comprobar(
		"GEOMETER_007-PVP-PROTEGIDO",
		not r0.Recarga and math.abs(r0.Max) < 0.5 and mov0 < 1,
		`Rojo ({tostring(okD)}) contra Azul ({tostring(okB)}) fuera de zona PvP: movido {string.format("%.1f", mov0)}; {txtUso(
			r0
		)}`
	)
	local zona = Instance.new("Part")
	zona.Name = "QA_ZonaPvP"
	zona.Anchored = true
	zona.CanCollide = false
	zona.CanQuery = false
	zona.Transparency = 1
	zona.Size = Vector3.new(200, 60, 200)
	zona.CFrame = CFrame.new(cb(D).Raiz.Position)
	zona.Parent = workspace
	CollectionService:AddTag(zona, "ZonaPvP")
	task.wait(0.3)
	listo(D)
	local p1 = cb(Bj).Raiz.Position
	local r1 = usarGeo(D, "GEOMETER_007", Bj, nil, { Despues = 1 })
	local mov1 = (cb(Bj).Raiz.Position - p1).Magnitude
	comprobar(
		"GEOMETER_007-PVP-VALIDO",
		r1.Recarga and mov1 >= 4,
		`En zona PvP: Rojo empuja a Azul {string.format("%.1f", mov1)} studs (ficha {GB.Fichas.GEOMETER_007.Fisico.Distancia}); {txtUso(
			r1
		)}`
	)
	zona:Destroy()
end

local function geoSimetria()
	local F = GB.Fichas.GEOMETER_023
	todosVivos({ C, D, E, Bj })
	equipar(D, "EspadaHierro")
	llevar(C, cb(D).Raiz.CFrame * CFrame.new(5, 0, 0))
	task.wait(0.4)
	local baseF = golpe(C, 50, "Fisico")
	curar(C)
	local baseM = golpe(C, 50, "Magico")
	curar(C)
	local baseD = golpe(D, 50, "Fisico")
	curar(D)
	local xd = cb(D)
	local esperado = F.Fisico.Reserva.Base + F.Fisico.Reserva.Factor * (xd.Stats.Ataque or 0)
	local r = usarGeo(D, "GEOMETER_023", C, nil)
	local publicado = simetriaPublicada(C)
	comprobar(
		"GEOMETER_023-MP-PARTY",
		r.Recarga and math.abs(r.Max - r.Costo) < 1 and publicado ~= nil,
		`Física sobre C (Party): reserva publicada {tostring(publicado)} (base {F.Fisico.Reserva.Base} + {F.Fisico.Reserva.Factor}×Ataque {xd.Stats.Ataque} = {math.floor(
			esperado
		)}); {txtUso(r)}`
	)
	local total = publicado or esperado
	local perdioF = golpe(C, 50, "Fisico")
	curar(C)
	local perdioM = golpe(C, 50, "Magico")
	curar(C)
	local perdioD = golpe(D, 50, "Fisico")
	curar(D)
	local absF, absD = baseF - perdioF, baseD - perdioD
	comprobar(
		"GEOMETER_023-MP-FISICO",
		absF > 0 and math.abs(perdioM - baseM) <= 1,
		`Golpe físico a C: perdió {math.floor(perdioF)} (sin reserva {math.floor(baseF)}) → absorbió {math.floor(
			absF
		)}; golpe mágico: perdió {math.floor(perdioM)} (sin reserva {math.floor(baseM)}): la física no toma magia`
	)
	comprobar(
		"GEOMETER_023-MP-COMPARTIDA",
		absD > 0,
		`El Geómetra también usa la reserva: perdió {math.floor(perdioD)} (sin reserva {math.floor(baseD)})`
	)
	-- Agotamiento: golpes hasta que no absorba más; nunca más que el total.
	local suma = absF + absD
	local ultimo = 1
	local golpes = 2
	while ultimo > 0 and golpes < 40 do
		local perdio = golpe(C, 50, "Fisico")
		curar(C)
		ultimo = baseF - perdio
		suma += math.max(0, ultimo)
		golpes += 1
	end
	comprobar(
		"GEOMETER_023-MP-AGOTAMIENTO",
		ultimo <= 0.5 and suma <= total + 1 and suma >= total - 50,
		`{golpes} golpes de 50: absorbió en total {math.floor(suma)} de una reserva de {math.floor(total)}; el último absorbió {math.floor(
			math.max(0, ultimo)
		)}`
	)
	-- Varios golpes en el mismo instante.
	local r2 = usarGeo(D, "GEOMETER_023", C, nil)
	local antes = cb(C).Humanoid.Health
	local n = 8
	for _ = 1, n do
		CombatManager.DanioDirecto(munieco, cb(C), 50, "Fisico", false)
	end
	local perdioJunto = antes - cb(C).Humanoid.Health
	curar(C)
	local absJunto = n * baseF - perdioJunto
	comprobar(
		"GEOMETER_023-MP-SIMULTANEOS",
		r2.Recarga and absJunto <= total + 1 and absJunto >= math.min(total, n * baseF) - 2,
		`{n} golpes de 50 en el mismo frame: perdió {math.floor(perdioJunto)} de {math.floor(n * baseF)} → absorbió {math.floor(
			absJunto
		)} (reserva {math.floor(total)})`
	)
	-- Mágica: toma las dos escuelas.
	equipar(D, "BaculoRoble")
	local esperadoM = F.Magico.Reserva.Base + F.Magico.Reserva.Factor * (cb(D).Stats.Poder or 0)
	local rm = usarGeo(D, "GEOMETER_023", C, nil)
	local pubM = simetriaPublicada(C)
	local pm = golpe(C, 50, "Magico")
	curar(C)
	comprobar(
		"GEOMETER_023-MP-MAGICA",
		rm.Recarga and baseM - pm > 0,
		`Mágica: reserva {tostring(pubM)} (esperada {math.floor(esperadoM)}); golpe mágico perdió {math.floor(pm)} (sin reserva {math.floor(
			baseM
		)}); {txtUso(rm)}`
	)
	equipar(D, "EspadaHierro")
	-- Fuera de la Party.
	llevar(Bj, cb(D).Raiz.CFrame * CFrame.new(-5, 0, 0))
	local rb = usarGeo(D, "GEOMETER_023", Bj, nil)
	comprobar("GEOMETER_023-MP-FUERA", not rb.Recarga and math.abs(rb.Max) < 0.5, `Sobre B (fuera de la Party): {txtUso(rb)}`)
	-- Otra instancia.
	MecanismosComun.AbrirInstancia("QA-geo-c", { [C] = true })
	local ri = usarGeo(D, "GEOMETER_023", C, nil)
	MecanismosComun.CerrarInstancia("QA-geo-c")
	comprobar("GEOMETER_023-MP-INSTANCIA", not ri.Recarga and math.abs(ri.Max) < 0.5, `C en otra instancia: {txtUso(ri)}`)
	-- Distancia máxima entre los dos.
	usarGeo(D, "GEOMETER_023", C, nil)
	llevar(C, cb(D).Raiz.CFrame * CFrame.new(F.Extra.DistanciaMax + 10, 0, 0))
	local pl = golpe(C, 50, "Fisico")
	curar(C)
	comprobar(
		"GEOMETER_023-MP-DISTANCIA",
		math.abs(pl - baseF) <= 1,
		`C a {F.Extra.DistanciaMax + 10} studs del Geómetra (máx {F.Extra.DistanciaMax}): perdió {math.floor(pl)} (sin reserva {math.floor(
			baseF
		)})`
	)
	llevar(C, cb(D).Raiz.CFrame * CFrame.new(5, 0, 0))
	-- Dos Geómetras sobre el mismo aliado; muere el primero.
	elegir(E, GEO)
	equipar(E, "EspadaHierro")
	llevar(E, cb(D).Raiz.CFrame * CFrame.new(0, 0, 5))
	usarGeo(D, "GEOMETER_023", C, nil)
	local r2g = usarGeo(E, "GEOMETER_023", C, nil)
	local totalE = simetriaPublicada(C)
	local p2 = golpe(C, 50, "Fisico")
	curar(C)
	matar(D)
	task.wait(0.5)
	local p3 = golpe(C, 50, "Fisico")
	curar(C)
	comprobar(
		"GEOMETER_023-MP-DOS-GEOMETRAS",
		r2g.Recarga and baseF - p2 > 0 and baseF - p3 > 0 and (totalE or 0) <= esperado + 200,
		`D y después E sobre C: C publica una sola reserva ({tostring(totalE)}); absorbe {math.floor(baseF - p2)}; muere D y C sigue absorbiendo {math.floor(
			baseF - p3
		)} (la de E)`
	)
	reaparecer(D)
	equipar(D, "EspadaHierro")
	-- Muere el aliado: la reserva se va.
	llevar(C, cb(D).Raiz.CFrame * CFrame.new(5, 0, 0))
	usarGeo(D, "GEOMETER_023", C, nil)
	matar(C)
	reaparecer(C)
	llevar(C, cb(D).Raiz.CFrame * CFrame.new(5, 0, 0))
	local pm2 = golpe(C, 50, "Fisico")
	curar(C)
	comprobar(
		"GEOMETER_023-MP-MUERTE",
		math.abs(pm2 - baseF) <= 1 and simetriaPublicada(C) == nil,
		`C murió con la reserva y reapareció: perdió {math.floor(pm2)} (sin reserva {math.floor(baseF)})`
	)
	-- Vencimiento a los 15 s.
	usarGeo(D, "GEOMETER_023", C, nil)
	task.wait(F.Duracion + 0.5)
	local pv = golpe(C, 50, "Fisico")
	curar(C)
	comprobar("GEOMETER_023-MP-VENCE", math.abs(pv - baseF) <= 1, `A los {F.Duracion + 0.5} s: perdió {math.floor(pv)} (sin reserva {math.floor(baseF)})`)
	-- Cambio de clase del Geómetra.
	usarGeo(D, "GEOMETER_023", C, nil)
	local otra = DataManager.GetData(A).Clase
	elegir(D, otra)
	task.wait(0.5)
	local pc = golpe(C, 50, "Fisico")
	curar(C)
	comprobar(
		"GEOMETER_023-MP-CLASE",
		math.abs(pc - baseF) <= 1,
		`D cambió a {otra}: C perdió {math.floor(pc)} (sin reserva {math.floor(baseF)})`
	)
	elegir(D, GEO)
	equipar(D, "EspadaHierro")
	elegir(E, DataManager.GetData(C).Clase)
	return baseF
end

local function geoAscension()
	local F = GB.Fichas.GEOMETER_027
	local idPal = "PALADIN_013"
	local fichaPal = B.Fichas[idPal]
	local function escena(lista: { Player }, offset: Vector3?): Vector3
		todosVivos({ A, C, D, E })
		equipar(D, "EspadaHierro")
		GeometraManager.Limpiar(D)
		local base = cb(D).Raiz.CFrame
		local centro = (base * CFrame.new(0, 0, -12)).Position
		for i, p in lista do
			llevar(p, CFrame.new(centro + (offset or Vector3.zero) + Vector3.new(i * 2 - 3, 0.5, 0)))
		end
		task.wait(0.5)
		return Vector3.new(centro.X, base.Position.Y - 2.5, centro.Z)
	end
	-- 1, 3, 21, 22: un caído, hexágono válido.
	local centro = escena({ C })
	rapidaGeo(D, "Hexagono", centro)
	local f0 = figurasDe(D)
	matar(C)
	local v = Resurrecciones.Coordinador():De(C)
	local ventana = if v then math.floor(v.Vence - v.Muerte + 0.5) else -1
	local r = usarGeo(D, "GEOMETER_027", nil, centro, { ManaJusto = true })
	local maxPj = vigilarPersonajes({ C }, 4)
	esperar(function()
		return vivo(C)
	end, 6)
	comprobar(
		"GEOMETER_027-MP-VALIDO",
		r.Recarga and vivo(C) and personajes(C) == 1 and (maxPj[C] or 0) <= 1 and f0 == 1 and figurasDe(D) == 0 and r.Cobros == 1 and r.Reembolsos == 0,
		`Hexágono con C caído (ventana {ventana} s): C vivo {tostring(vivo(C))}, personajes {personajes(C)} (máx visto {maxPj[C]}), figuras {f0}→{figurasDe(
			D
		)}; {txtUso(r)}`
	)
	comprobar("GEOMETER_027-MP-VENTANA", ventana == F.Extra.Ventana, `Ventana del coordinador: {ventana} s (ficha {F.Extra.Ventana})`)
	-- 21: la recarga de 1200 s persiste al morir y al cambiar de clase.
	local resta0 = (cb(D).Cooldowns.GEOMETER_027 or 0) - CombatManager.Ahora()
	matar(D)
	reaparecer(D)
	local trasMorir = CombatManager.EnRecarga(D, "GEOMETER_027")
	elegir(D, DataManager.GetData(A).Clase)
	elegir(D, GEO)
	local resta1 = (cb(D).Cooldowns.GEOMETER_027 or 0) - CombatManager.Ahora()
	comprobar(
		"GEOMETER_027-MP-RECARGA",
		trasMorir and CombatManager.EnRecarga(D, "GEOMETER_027") and resta1 > resta0 - 60,
		`Recarga tras usar {math.floor(resta0)} s; tras morir {tostring(trasMorir)}; tras cambiar de clase {math.floor(resta1)} s`
	)
	-- 2: hexágono inválido (triángulo).
	centro = escena({ C })
	rapidaGeo(D, "Triangulo", centro)
	matar(C)
	local ri = usarGeo(D, "GEOMETER_027", nil, centro)
	comprobar(
		"GEOMETER_027-MP-INVALIDO",
		not ri.Recarga and math.abs(ri.Max) < 0.5 and not vivo(C),
		`Solo un triángulo: C sigue caído {tostring(not vivo(C))}; {txtUso(ri)}`
	)
	-- 4, 23: varios caídos (C y E).
	centro = escena({ C, E })
	rapidaGeo(D, "Hexagono", centro)
	matar(C)
	matar(E)
	local rv = usarGeo(D, "GEOMETER_027", nil, centro)
	local maxV = vigilarPersonajes({ C, E }, 4)
	esperar(function()
		return vivo(C) and vivo(E)
	end, 6)
	comprobar(
		"GEOMETER_027-MP-VARIOS",
		rv.Recarga and vivo(C) and vivo(E) and personajes(C) == 1 and personajes(E) == 1 and (maxV[C] or 0) <= 1 and (maxV[E] or 0) <= 1,
		`C y E caídos adentro: vivos {tostring(vivo(C))}/{tostring(vivo(E))}, personajes máx {maxV[C]}/{maxV[E]} (nunca dos cargas a la vez); {txtUso(
			rv
		)}`
	)
	-- 5: caído fuera del área.
	centro = escena({ C }, Vector3.new(30, 0, 0))
	centro = Vector3.new(centro.X - 0, centro.Y, centro.Z)
	rapidaGeo(D, "Hexagono", centro)
	matar(C)
	local rf = usarGeo(D, "GEOMETER_027", nil, centro)
	comprobar(
		"GEOMETER_027-MP-FUERA",
		not rf.Recarga and math.abs(rf.Max) < 0.5 and not vivo(C),
		`C cayó a 30 studs del hexágono: sigue caído {tostring(not vivo(C))}; {txtUso(rf)}`
	)
	-- 6: Party diferente (B).
	centro = escena({ Bj })
	rapidaGeo(D, "Hexagono", centro)
	matar(Bj)
	local rp = usarGeo(D, "GEOMETER_027", nil, centro)
	comprobar(
		"GEOMETER_027-MP-PARTY",
		not rp.Recarga and math.abs(rp.Max) < 0.5 and not vivo(Bj),
		`B (fuera de la Party) caído adentro: sigue caído {tostring(not vivo(Bj))}; {txtUso(rp)}`
	)
	todosVivos({ Bj })
	-- 7: instancia diferente.
	centro = escena({ C })
	MecanismosComun.AbrirInstancia("QA-geo-otra", { [C] = true })
	rapidaGeo(D, "Hexagono", centro)
	matar(C)
	local rin = usarGeo(D, "GEOMETER_027", nil, centro)
	MecanismosComun.CerrarInstancia("QA-geo-otra")
	comprobar(
		"GEOMETER_027-MP-INSTANCIA",
		not rin.Recarga and math.abs(rin.Max) < 0.5 and not vivo(C),
		`C cayó en otra instancia: sigue caído {tostring(not vivo(C))}; {txtUso(rin)}`
	)
	-- 8, 14: reserva del DeathId; el Paladín intenta la misma caída.
	centro = escena({ C })
	llevar(A, cb(D).Raiz.CFrame * CFrame.new(3, 0, -6))
	rapidaGeo(D, "Hexagono", centro)
	listo(A)
	llenarFe(A, fichaPal.Fe)
	matar(C)
	local recPal = nil
	local rr = usarGeo(D, "GEOMETER_027", nil, centro, {
		Durante = function()
			CombatManager.IntentarPorId(A, idPal)
			task.wait(0.3)
			recPal = CombatManager.EnRecarga(A, idPal)
		end,
	})
	esperar(function()
		return vivo(C)
	end, 6)
	comprobar(
		"GEOMETER_027-MP-PALADIN",
		rr.Recarga and recPal == false and vivo(C) and personajes(C) == 1,
		`Durante la Ascensión el Paladín pide la misma caída: recarga del Paladín {tostring(recPal)} · «{avisos(A)}»; C vivo {tostring(
			vivo(C)
		)}, personajes {personajes(C)}; {txtUso(rr)}`
	)
	-- 15: el Chatarrero intenta la misma caída.
	centro = escena({ C })
	llevar(Bj, CFrame.new(centro + Vector3.new(3, 3, 0)))
	rapidaGeo(D, "Hexagono", centro)
	listo(Bj)
	curar(Bj)
	matar(C)
	local recCh = nil
	local rc = usarGeo(D, "GEOMETER_027", nil, centro, {
		Durante = function()
			CombatManager.IntentarPorId(Bj, "ResurreccionDesfibrilador")
			task.wait(0.3)
			recCh = CombatManager.EnRecarga(Bj, "ResurreccionDesfibrilador")
		end,
	})
	esperar(function()
		return vivo(C)
	end, 6)
	comprobar(
		"GEOMETER_027-MP-CHATARRERO",
		rc.Recarga and vivo(C) and personajes(C) == 1,
		`Durante la Ascensión el Chatarrero pide la misma caída: recarga del desfibrilador {tostring(recCh)} · «{avisos(
			Bj
		)}»; C vivo {tostring(vivo(C))}, personajes {personajes(C)}; {txtUso(rc)}`
	)
	-- 11: reserva tomada antes del vencimiento (la ventana vence durante el casteo).
	centro = escena({ C })
	rapidaGeo(D, "Hexagono", centro)
	matar(C)
	local rl = usarGeo(D, "GEOMETER_027", nil, centro, {
		EsperaDurante = 0.4,
		Durante = function()
			Resurrecciones.Acortar(C, 0.5)
		end,
	})
	esperar(function()
		return vivo(C)
	end, 6)
	comprobar(
		"GEOMETER_027-MP-RESERVA-LIMITE",
		rl.Recarga and vivo(C) and personajes(C) == 1,
		`Ventana vencida a mitad del casteo de 3 s: C vivo {tostring(vivo(C))}; {txtUso(rl)}`
	)
	-- 9: ventana vencida antes de empezar.
	centro = escena({ C })
	rapidaGeo(D, "Hexagono", centro)
	matar(C)
	Resurrecciones.Acortar(C, 0.2)
	task.wait(0.4)
	local rw = usarGeo(D, "GEOMETER_027", nil, centro)
	comprobar(
		"GEOMETER_027-MP-VENCIDA",
		not rw.Recarga and math.abs(rw.Max) < 0.5,
		`Ventana ya vencida: {txtUso(rw)}`
	)
	todosVivos({ C })
	-- 10: extensión a 150 s (Guardia de los Caídos: +30 s). Tiempo simulado:
	-- la hora de la caída se corre 125 s hacia atrás (no se esperan 2 minutos).
	local function caerHace(seg: number)
		matar(C)
		local caida = Resurrecciones.De(C)
		if caida then
			caida.Hora -= seg
		end
	end
	centro = escena({ C })
	rapidaGeo(D, "Hexagono", centro)
	caerHace(125)
	local rsin = usarGeo(D, "GEOMETER_027", nil, centro)
	comprobar(
		"GEOMETER_027-MP-SIN-EXTENSION",
		not rsin.Recarga and math.abs(rsin.Max) < 0.5 and not vivo(C),
		`Caída de hace 125 s sin extensión (tiempo simulado): {txtUso(rsin)}`
	)
	centro = escena({ C })
	rapidaGeo(D, "Hexagono", centro)
	Resurrecciones.ExtenderVentana(C, 30, 60)
	caerHace(125)
	local caidaExt = Resurrecciones.De(C)
	local vExt = Resurrecciones.Coordinador():De(C)
	local rext = usarGeo(D, "GEOMETER_027", nil, centro)
	esperar(function()
		return vivo(C)
	end, 6)
	comprobar(
		"GEOMETER_027-MP-EXTENSION",
		rext.Recarga and vivo(C) and personajes(C) == 1,
		`Con +{caidaExt and caidaExt.VentanaExtra} s (ventana {if vExt then math.floor(vExt.Vence - vExt.Muerte + 0.5) else "?"} s), caída de hace 125 s (tiempo simulado): C vivo {tostring(
			vivo(C)
		)}; {txtUso(rext)}`
	)
	-- 12, 20: figura destruida durante el casteo → cancela y reembolsa una vez.
	centro = escena({ C })
	rapidaGeo(D, "Hexagono", centro)
	matar(C)
	local rd = usarGeo(D, "GEOMETER_027", nil, centro, {
		ManaJusto = true,
		EsperaDurante = 1,
		Durante = function()
			local pl = GeometraManager.PlanoDe(D)
			for _, n in (if pl then PlanoGeometra.NodosVivos(pl) else {}) do
				PlanoGeometra.DestruirNodo(pl, n.NodeId, "Destruido")
				break
			end
		end,
	})
	local libre = Resurrecciones.De(C)
	comprobar(
		"GEOMETER_027-MP-FIGURA-ROTA",
		not rd.Recarga and rd.Cobros == rd.Reembolsos and rd.Reembolsos <= 1 and not vivo(C) and libre ~= nil and libre.Estado ~= "Reservado",
		`Nodo destruido a mitad del casteo: C sigue caído {tostring(not vivo(C))}, caída {libre and libre.Estado}; {txtUso(
			rd
		)} (un reembolso doble dejaría el neto en ≈ −{rd.Costo})`
	)
	-- 13, 20: Geómetra interrumpido.
	centro = escena({ C })
	rapidaGeo(D, "Hexagono", centro)
	matar(C)
	local cancelo = nil
	local rint = usarGeo(D, "GEOMETER_027", nil, centro, {
		ManaJusto = true,
		EsperaDurante = 1,
		Durante = function()
			cancelo = CombatManager.CancelarCasteo(cb(D), "QA: interrumpido")
		end,
	})
	-- Un casteo cortado no llega a Hacer: la reserva se suelta al vencer
	-- (casteo + 4 s), no en el acto (docs/geometra.md §7).
	local estado0 = Resurrecciones.De(C) and Resurrecciones.De(C).Estado
	local suelta = esperar(function()
		local cc = Resurrecciones.De(C)
		return cc ~= nil and cc.Estado ~= "Reservado"
	end, F.Casteo + F.Extra.Reserva + 2)
	comprobar(
		"GEOMETER_027-MP-INTERRUMPIDO",
		cancelo == true and not rint.Recarga and rint.Cobros == rint.Reembolsos and not vivo(C) and suelta,
		`Casteo cancelado ({tostring(cancelo)}): C sigue caído {tostring(not vivo(C))}; caída {estado0} al cancelar, suelta al vencer la reserva {tostring(
			suelta
		)}; {txtUso(rint)}`
	)
	-- 18: derrota definitiva de la mazmorra durante el casteo.
	centro = escena({ C })
	MecanismosComun.AbrirInstancia("QA-geo-mazmorra", { [C] = true, [D] = true })
	task.wait(0.5)
	rapidaGeo(D, "Hexagono", centro)
	matar(C)
	local rder = usarGeo(D, "GEOMETER_027", nil, centro, {
		ManaJusto = true,
		EsperaDurante = 1,
		Durante = function()
			Resurrecciones.DerrotaDeInstancia({ C }, "QA-geo-mazmorra")
		end,
		Despues = 1.5,
	})
	MecanismosComun.CerrarInstancia("QA-geo-mazmorra")
	local vivoTrasDerrota = vivo(C)
	comprobar(
		"GEOMETER_027-MP-DERROTA",
		not rder.Recarga and rder.Cobros == rder.Reembolsos and rder.Reembolsos <= 1 and personajes(C) <= 1,
		`Derrota de la instancia durante el casteo: C vivo {tostring(vivoTrasDerrota)} (reaparición rápida, no resurrección), personajes {personajes(
			C
		)}; {txtUso(rder)}`
	)
	todosVivos({ C })
	-- 16: dos Geómetras compiten por la misma caída.
	elegir(A, GEO)
	equipar(A, "EspadaHierro")
	centro = escena({ C })
	llevar(A, cb(D).Raiz.CFrame * CFrame.new(6, 0, 0))
	task.wait(0.4)
	rapidaGeo(D, "Hexagono", centro)
	rapidaGeo(A, "Hexagono", centro, 30)
	local fa = figurasDe(A)
	matar(C)
	listo(A)
	curar(A)
	local ra = nil
	local rcomp = usarGeo(D, "GEOMETER_027", nil, centro, {
		EsperaDurante = 0.05,
		Durante = function()
			ra = usarGeo(A, "GEOMETER_027", nil, centro, { SinPreparar = true })
		end,
	})
	esperar(function()
		return vivo(C)
	end, 6)
	local cobraron = (if rcomp.Recarga then 1 else 0) + (if ra and ra.Recarga then 1 else 0)
	comprobar(
		"GEOMETER_027-MP-DOS-GEOMETRAS",
		fa == 1 and vivo(C) and personajes(C) == 1 and cobraron == 1,
		`Dos Geómetras (D y A) con hexágono sobre C: C vivo {tostring(vivo(C))}, personajes {personajes(C)}; cobraron {cobraron}; D {txtUso(
			rcomp
		)}; A {if ra then txtUso(ra) else "?"}`
	)
	elegir(A, CLASE)
	-- 17, 19, 20: desconexión de un caído durante el casteo (resultado parcial).
	centro = escena({ C, E })
	rapidaGeo(D, "Hexagono", centro)
	matar(C)
	matar(E)
	local rdes = usarGeo(D, "GEOMETER_027", nil, centro, {
		ManaJusto = true,
		EsperaDurante = 0.8,
		Durante = function()
			E:Kick("QA: desconexión del caído durante la Ascensión")
		end,
		Despues = 2,
	})
	esperar(function()
		return vivo(C)
	end, 6)
	comprobar(
		"GEOMETER_027-MP-DESCONEXION",
		rdes.Recarga and vivo(C) and personajes(C) == 1 and rdes.Cobros == 1 and rdes.Reembolsos == 0,
		`E se desconecta caído a mitad del casteo: C vivo {tostring(vivo(C))} (resultado parcial: cobra una vez porque volvió uno); {txtUso(
			rdes
		)}`
	)
end

local function geometraMulti()
	GeometraManager = require(Systems.Combate.GeometraManager)
	PlanoGeometra = require(Systems.Combate.PlanoGeometra)
	MecanismosComun = require(Systems.Mecanismos.MecanismosComun)
	elegir(D, GEO)
	equipar(D, "EspadaHierro")
	comprobar(
		"GEO-MP-00",
		DataManager.GetData(D).Clase == GEO and D:GetAttribute("GeoModo") == "PHYSICAL",
		`D es {DataManager.GetData(D).Clase} con runa {tostring(D:GetAttribute("GeoModo"))}; Party A+C+D+E, B afuera`
	)
	local pasos = {
		{ "GEOMETER_023-MP-X", geoSimetria },
		{ "GEOMETER_027-MP-X", geoAscension },
		{ "GEOMETER_007-PVP-X", geoPvP },
	}
	for _, paso in pasos do
		local okP, errP = pcall(paso[2])
		if not okP then
			caso(paso[1], "FALLA", "Error en la prueba: " .. tostring(errP))
		end
	end
	-- 023: el Geómetra se desconecta con la reserva puesta (al final: lo echa).
	local okD, errD = pcall(function()
		reaparecer(C)
		reaparecer(D)
		equipar(D, "EspadaHierro")
		llevar(C, cb(D).Raiz.CFrame * CFrame.new(5, 0, 0))
		local base = golpe(C, 50, "Fisico")
		curar(C)
		usarGeo(D, "GEOMETER_023", C, nil)
		local con = golpe(C, 50, "Fisico")
		curar(C)
		D:Kick("QA: el Geómetra se desconecta con la Simetría puesta")
		task.wait(2)
		local sin = golpe(C, 50, "Fisico")
		curar(C)
		comprobar(
			"GEOMETER_023-MP-DESCONEXION",
			base - con > 0 and math.abs(sin - base) <= 1,
			`Con la reserva C perdió {math.floor(con)}; el Geómetra se fue y C pierde {math.floor(sin)} (sin reserva {math.floor(base)})`
		)
	end)
	if not okD then
		caso("GEOMETER_023-MP-DESCONEXION-X", "FALLA", "Error en la prueba: " .. tostring(errD))
	end
end


------------------------------------------------------------------------
-- Summoner en PvP (orden del 21/12: todo lo que el Summoner y sus
-- invocaciones le hacen a un NPC vale contra un jugador). Se corre aparte:
-- ejecutar-multi.ps1 -Solo Summoner. Roles: D Summoner (Rojo), Bj rival
-- (Azul, Chatarrero), C compañero de grupo de D (Rojo). Todo por el remote
-- real de habilidades y de órdenes, contra los personajes de los clientes.
------------------------------------------------------------------------

local SummonerManager: any = nil
local SUM = "Summoner"
local idxSum: { [string]: number } = {}
local fichaSum: { [string]: any } = {}

local function inv(): any
	return (SummonerManager.Activa(D))
end

local function vida(x: any): number
	return if x and x.Humanoid then x.Humanoid.Health else -1
end

-- Deja a D, a la entidad y a Bj listos y a Bj a `dist` studs delante de la
-- entidad (con C, si se pide, al costado de la entidad).
local function escena(dist: number, conC: boolean?)
	local e = inv()
	listo(D)
	curar(D)
	curar(Bj)
	curar(C)
	if e then
		e.Humanoid.Health = e.Humanoid.MaxHealth
		CombatManager.FijarRecurso(e, 1)
		CombatManager.ReiniciarCooldowns(e, function()
			return true
		end)
		llevar(Bj, e.Raiz.CFrame * CFrame.new(0, 0, -dist) * CFrame.Angles(0, math.pi, 0))
		if conC then
			llevar(C, e.Raiz.CFrame * CFrame.new(4, 0, 0))
		end
	end
	task.wait(0.3)
end

local function invocar(id: string): any
	listo(D)
	curar(D)
	cliente(D, "Usar", idxSum[id], nil, nil)
	task.wait(0.4 + (fichaSum[id].TiempoCasteo or 0))
	esperar(function()
		return inv() ~= nil and cb(D).Casteo == nil
	end, 8)
	task.wait(0.5)
	cliente(D, "Accion", "Pasivo", nil)
	task.wait(0.4)
	return inv()
end

-- Lanza la habilidad `id` de la entidad sobre Bj (o hacia `punto`) y mide lo
-- que le pasó a Bj y a C.
local function lanzarSum(id: string, espera: number?, punto: Vector3?): any
	local x = cb(Bj)
	local h0, hc0 = vida(x), vida(cb(C))
	local e0 = efectos(Bj)
	local crudo0 = x.Modelo:GetAttribute("Efectos")
	local vel0 = x.Humanoid.WalkSpeed
	local p0 = x.Raiz.Position
	avisos(D)
	cliente(D, "Usar", idxSum[id], if punto then nil else Bj.Character, punto)
	task.wait(0.5 + (fichaSum[id].TiempoCasteo or 0) + (espera or 0.8))
	local x1 = cb(Bj)
	local e1 = efectos(Bj)
	local nuevos = {}
	for nombre in string.gmatch(e1, "[^,]+") do
		nombre = string.gsub(nombre, "^%s+", "")
		if not string.find(", " .. e0 .. ",", ", " .. nombre .. ",", 1, true) then
			table.insert(nuevos, nombre)
		end
	end
	return {
		-- Aplicado o renovado: cambia el vencimiento publicado.
		Renovado = x1.Modelo:GetAttribute("Efectos") ~= crudo0,
		Vel0 = vel0,
		Vel1 = x1.Humanoid.WalkSpeed,
		Danio = h0 - vida(x1),
		DanioC = hc0 - vida(cb(C)),
		Efectos = e1,
		Nuevos = table.concat(nuevos, " "),
		Mov = (x1.Raiz.Position - p0).Magnitude,
		Aviso = avisos(D),
		Recarga = CombatManager.EnRecarga(D, id),
	}
end

local function txtSum(r: any): string
	return `daño a Bj {math.floor(r.Danio)}; efectos nuevos [{r.Nuevos}]{if r.Renovado then " (lista renovada)" else ""}; velocidad {string.format(
		"%.1f",
		r.Vel0
	)}→{string.format("%.1f", r.Vel1)}; movido {string.format("%.1f", r.Mov)}; daño a C {math.floor(
		r.DanioC
	)}; recarga {tostring(r.Recarga)}{if r.Aviso ~= "" then "; aviso: " .. r.Aviso else ""}`
end

local function sumPvP()
	local okD = DataManager.SetFaccion(D, "Rojo")
	local okC = DataManager.SetFaccion(C, "Rojo")
	local okB = DataManager.SetFaccion(Bj, "Azul")
	todosVivos({ D, Bj, C })
	llevar(D, cb(D).Raiz.CFrame * CFrame.new(-40, 0, 30))
	llevar(C, cb(D).Raiz.CFrame * CFrame.new(6, 0, 0))
	llevar(Bj, cb(D).Raiz.CFrame * CFrame.new(0, 0, -30))
	task.wait(0.5)

	-- Físico, sin zona PvP: protegido.
	local e = invocar("InvocarFisica")
	comprobar(
		"SUM-PVP-00",
		e ~= nil and okD and okB and okC and BandoManager.SonRivales(D, Bj) and not BandoManager.SonRivales(D, C),
		`D Summoner Rojo, C Rojo (grupo de D), Bj Azul; entidad física {if e then "activa" else "NO"}`
	)
	if not e then
		return
	end
	escena(5)
	cliente(D, "Accion", "Atacar", Bj.Character)
	task.wait(0.6)
	local ordenFuera = e.Modelo:GetAttribute("Orden")
	local r0 = lanzarSum("ZarpazoBrutal")
	comprobar(
		"SUM-PVP-PROTEGIDO",
		ordenFuera ~= "Atacar" and r0.Danio < 0.5,
		`Fuera de zona PvP: la orden Atacar sobre Bj queda en {tostring(ordenFuera)}; Zarpazo: {txtSum(r0)}`
	)

	local zona = Instance.new("Part")
	zona.Name = "QA_ZonaPvP"
	zona.Anchored = true
	zona.CanCollide = false
	zona.CanQuery = false
	zona.Transparency = 1
	zona.Size = Vector3.new(300, 80, 300)
	zona.CFrame = CFrame.new(cb(D).Raiz.Position)
	zona.Parent = workspace
	CollectionService:AddTag(zona, "ZonaPvP")
	task.wait(0.5)

	-- Golpe básico de la entidad por la orden Atacar.
	escena(5)
	local hb = vida(cb(Bj))
	cliente(D, "Accion", "Atacar", Bj.Character)
	task.wait(4)
	local basico = hb - vida(cb(Bj))
	comprobar(
		"SUM-PVP-BASICO",
		e.Modelo:GetAttribute("Orden") == "Atacar" and basico > 0,
		`En zona PvP la entidad física ataca a Bj por orden: orden {tostring(e.Modelo:GetAttribute("Orden"))}; daño en 4 s {math.floor(basico)}`
	)
	cliente(D, "Accion", "Pasivo", nil)
	task.wait(0.4)

	local function ofensiva(id: string, cond: (any) -> boolean, que: string, dist: number?, espera: number?, punto: (() -> Vector3)?)
		escena(dist or 5, true)
		local r = lanzarSum(id, espera, if punto then punto() else nil)
		comprobar(`SUM-PVP-{id}`, cond(r) and r.DanioC < 0.5, `{que}: {txtSum(r)}`)
		return r
	end
	local function danio(r: any): boolean
		return r.Danio > 0
	end

	ofensiva("ZarpazoBrutal", danio, "Zarpazo (cono)", 4)
	ofensiva("DesgarroProfundo", function(r)
		return r.Danio > 0 or r.Nuevos ~= ""
	end, "Desgarro (sangrado)", 4, 2)
	ofensiva("EmbestidaSismica", function(r)
		return r.Danio > 0 or r.Nuevos ~= ""
	end, "Embestida (carga y aturdimiento)", 10)
	ofensiva("CataclismoTelurico", danio, "Cataclismo (área)", 6)
	ofensiva("FrenesiBestia", function(r)
		return r.Recarga
	end, "Frenesí (sobre la entidad: su básico contra Bj va al doble)", 5)

	-- Rugido: Bj queda provocado y su habilidad contra D va a la entidad.
	escena(4)
	local rr = lanzarSum("RugidoIntimidante", 0.3)
	local provocado = cb(Bj).ProvocadoPor == e
	local hD, hE = vida(cb(D)), vida(e)
	listo(Bj)
	CombatManager.FijarRecurso(cb(Bj), 1)
	llevar(D, e.Raiz.CFrame * CFrame.new(0, 0, 3))
	cliente(Bj, "Usar", 1, D.Character, nil)
	task.wait(1.2)
	local aD, aE = hD - vida(cb(D)), hE - vida(e)
	comprobar(
		"SUM-PVP-RugidoIntimidante",
		provocado and aE > 0 and aD < 0.5,
		`Rugido: Bj provocado {tostring(provocado)} ({rr.Nuevos}); Bj usa su habilidad 1 contra D y le pega a la entidad: entidad −{math.floor(
			aE
		)}, D −{math.floor(aD)}`
	)
	comprobar(
		"SUM-PVP-RIVAL-PEGA",
		aE > 0,
		`Un rival puede dañar a la invocación en PvP: −{math.floor(aE)} a la entidad`
	)

	-- Mágico.
	e = invocar("InvocarMagica")
	if e then
		ofensiva("DescargaEterea", danio, "Descarga Etérea (40 studs)", 15)
		ofensiva("ChispaCadena", danio, "Chispa en cadena", 12)
		ofensiva("NovaElemental", function(r)
			return r.Danio > 0 and r.Mov >= 3
		end, "Nova (daño y empuje)", 4)
		ofensiva("LluviaArcana", danio, "Lluvia Arcana (zona)", 12, 3)
		ofensiva("SobrecargaMana", function(r)
			return r.Recarga
		end, "Sobrecarga de Maná (sobre la entidad)", 5)
		ofensiva("SingularidadAstral", function(r)
			return r.Danio > 0 and r.Mov >= 1.5
		end, "Singularidad (daño y atracción hacia el centro)", 14, 0.8, function()
			local ent = inv()
			local pb = cb(Bj).Raiz.Position
			return pb + (ent.Raiz.Position - pb).Unit * 7
		end)
	else
		caso("SUM-PVP-MAGICA", "FALLA", "No se pudo invocar la entidad mágica")
	end

	-- Debuffer.
	e = invocar("InvocarDebuffer")
	if e then
		local function debuff(r: any): boolean
			return r.Nuevos ~= "" or r.Renovado or r.Danio > 0
		end
		-- Plaga: copia los debuffs de su objetivo a los enemigos cercanos. Un
		-- NPC debilitado de objetivo y Bj al lado: Bj recibe la copia.
		escena(10, true)
		local ent = inv()
		munieco.Modelo:PivotTo(ent.Raiz.CFrame * CFrame.new(0, 0, -12))
		task.wait(0.2)
		listo(D)
		cliente(D, "Usar", idxSum.ToqueFragilidad, munieco.Modelo, nil)
		task.wait(0.8)
		local debMunieco = (function()
			local e = munieco.Modelo:GetAttribute("Efectos")
			return if typeof(e) == "string" then e else ""
		end)()
		CombatManager.FijarRecurso(inv(), 1)
		llevar(Bj, munieco.Raiz.CFrame * CFrame.new(3, 0, 0))
		task.wait(0.3)
		local eb0 = efectos(Bj)
		cliente(D, "Usar", idxSum.PlagaCorrupcion, munieco.Modelo, nil)
		task.wait(1)
		local eb1 = efectos(Bj)
		comprobar(
			"SUM-PVP-PlagaCorrupcion",
			string.find(debMunieco, "Defensa", 1, true) ~= nil and eb1 ~= eb0 and string.find(eb1, "Defensa", 1, true) ~= nil,
			`Plaga sobre un NPC con Fragilidad ({string.match(debMunieco, "[^;]+") or "sin debuffs"}) con Bj al lado: Bj antes [{eb0}], después [{eb1}]; recarga {tostring(
				CombatManager.EnRecarga(D, "PlagaCorrupcion")
			)}`
		)
		ofensiva("ToqueFragilidad", debuff, "Toque de Fragilidad", 10)
		ofensiva("MiasmaRalentizador", function(r)
			return r.Vel1 < r.Vel0 - 0.5
		end, "Miasma Ralentizador (−30 % de velocidad)", 10)
		ofensiva("GritoSilenciador", debuff, "Grito Silenciador", 5)
		ofensiva("VinculoTorpeza", debuff, "Vínculo de Torpeza", 10)
		ofensiva("DominioAbismo", debuff, "Dominio del Abismo", 10)
	else
		caso("SUM-PVP-DEBUFFER", "FALLA", "No se pudo invocar la entidad debilitadora")
	end

	-- Buffer: lo bueno es para el grupo, nunca para el rival.
	e = invocar("InvocarBuffer")
	if e then
		escena(5, true)
		local eb0, ec0 = efectos(Bj), efectos(C)
		cliente(D, "Usar", idxSum.PulsoVigor, nil, nil)
		task.wait(1)
		local eb1, ec1 = efectos(Bj), efectos(C)
		comprobar(
			"SUM-PVP-BUFFER",
			eb1 == eb0 and ec1 ~= ec0,
			`Pulso de Vigor con Bj (rival) y C (grupo) a 5 studs: Bj [{eb1}] (antes [{eb0}]); C [{ec1}] (antes [{ec0}])`
		)
	end
	SummonerManager.Retirar(D)
	zona:Destroy()
end

local function summonerMulti()
	SummonerManager = require(Systems.Combate.SummonerManager)
	for i, h in ClassConfig.Clases[SUM].Habilidades do
		idxSum[h.Id] = i
		fichaSum[h.Id] = h
	end
	elegir(D, SUM)
	comprobar("SUM-MP-00", DataManager.GetData(D).Clase == SUM, `D es {DataManager.GetData(D).Clase}`)
	local okP, errP = pcall(sumPvP)
	if not okP then
		caso("SUM-PVP-X", "FALLA", "Error en la prueba: " .. tostring(errP))
	end
end

------------------------------------------------------------------------
local function sanadorMulti()
	elegir(A, "Healer")
	elegir(D, "Healer")
	elegir(E, "Chatarrero")
	comprobar(
		"HE-MP-00",
		DataManager.GetData(A).Clase == "Healer" and DataManager.GetData(D).Clase == "Healer",
		"Dos Sanadores en Party"
	)
	local function lanzar(p, i, objetivo, caido)
		return cliente(p, "Usar", i, objetivo and objetivo.Character, nil, caido and caido.UserId)
	end
	local function prepararUso(p)
		listo(p)
		CombatManager.FijarRecurso(cb(p), 1)
	end

	prepararUso(A)
	cb(Bj).Humanoid.Health = cb(Bj).Humanoid.MaxHealth * 0.25
	local ajeno = 0
	local curaAjena = CombatManager.CuraAplicada:Connect(function(fuente, objetivo)
		if fuente == cb(A) and objetivo.Player == Bj then
			ajeno += 1
		end
	end)
	lanzar(A, 2, Bj)
	task.wait(0.4)
	comprobar(
		"HE-MP-01",
		ajeno == 0 and not CombatManager.EnRecarga(A, "Sanar"),
		"Sanar rechaza otro grupo antes del cobro"
	)
	curaAjena:Disconnect()

	-- 22/12: el Sanador no da maná. Juramento de Rescate (013) sobre D, que
	-- está sin maná y sin regeneración: se coloca, D sigue en 0 y, al caer
	-- bajo el 35 %, recibe una sola cura de vida.
	local regenD = cb(D).Stats.RegenMana
	cb(D).Stats.RegenMana = 0
	CombatManager.FijarRecurso(cb(D), 0)
	lanzar(A, 13, D)
	local puesto = esperar(function()
		return CombatManager.EnRecarga(A, "HEALER_013")
	end, 2)
	local curasD = 0
	local obsD = CombatManager.CuraAplicada:Connect(function(fuente, objetivo)
		if fuente == cb(A) and objetivo.Player == D then
			curasD += 1
		end
	end)
	golpe(D, cb(D).Humanoid.Health - cb(D).Humanoid.MaxHealth * 0.3)
	task.wait(0.3)
	golpe(D, 5)
	task.wait(0.3)
	obsD:Disconnect()
	comprobar(
		"HE-MP-02",
		puesto and curasD == 1 and cb(D).Mana < 1,
		`Juramento de Rescate: colocado {tostring(puesto)}, curas al bajar del 35 % {curasD} (esperado 1), maná de D {cb(D).Mana} (esperado 0)`
	)

	prepararUso(A)
	cb(C).Humanoid.Health = cb(C).Humanoid.MaxHealth * 0.23
	local curasCampo = 0
	local observador = CombatManager.CuraAplicada:Connect(function(fuente, objetivo)
		if fuente == cb(A) and objetivo.Player == C then
			curasCampo += 1
		end
	end)
	lanzar(A, 16)
	local pulso = esperar(function()
		return curasCampo > 0
	end, 4)
	local base = cb(A).Raiz.CFrame
	llevar(C, base * CFrame.new(38, 0, 0))
	local antes = curasCampo
	task.wait(2.3)
	comprobar(
		"HE-MP-04",
		pulso and curasCampo == antes,
		"Círculo de Recuperación se aplica dentro y deja de curar al salir"
	)
	observador:Disconnect()
	llevar(C, base * CFrame.new(6, 0, 3))

	prepararUso(A)
	prepararUso(D)
	matar(C)
	local caida = Resurrecciones.De(C)
	local plazoVisible = esperar(function()
		return cliente(A, "CaidaEnParty").Visible == true
	end, 4)
	local ajenoVe = cliente(Bj, "CaidaEnParty")
	comprobar("HE-MP-08", plazoVisible and ajenoVe.Visible == false, "El plazo de caída se muestra en Party")
	lanzar(A, 14, nil, C)
	local reservado = esperar(function()
		return caida and caida.Token ~= nil
	end, 1.5)
	lanzar(D, 14, nil, C)
	local vive = esperar(function()
		return vivo(C)
	end, 19)
	comprobar(
		"HE-MP-05",
		reservado and vive and personajes(C) == 1,
		"Resurrección individual recupera un solo personaje"
	)
	comprobar(
		"HE-MP-06",
		vive and CombatManager.EnRecarga(A, "HEALER_014") and not CombatManager.EnRecarga(D, "HEALER_014"),
		"El segundo Sanador respeta la reserva"
	)
	if not vive then
		reaparecer(C)
	end

	prepararUso(A)
	matar(C)
	matar(E)
	lanzar(A, 26)
	local x = Resurrecciones.De(C)
	local y = Resurrecciones.De(E)
	local dos = esperar(function()
		return x and x.Token ~= nil and y and y.Token ~= nil
	end, 2)
	if dos then
		GrupoManager.Formar(E, {})
	end
	local volvio = esperar(function()
		return vivo(C)
	end, 19)
	comprobar(
		"HE-MP-07",
		dos and volvio and not vivo(E) and CombatManager.EnRecarga(A, "HEALER_026"),
		"Éxito parcial conserva el cobro y no revive al que salió de Party"
	)

	-- Las 30 técnicas, ninguna sube el maná de un aliado sin regeneración.
	todosVivos({ C, D })
	prepararUso(A)
	local regenC = cb(C).Stats.RegenMana
	local regenD = cb(D).Stats.RegenMana
	cb(D).Stats.RegenMana = 0
	cb(C).Stats.RegenMana = 0
	CombatManager.FijarRecurso(cb(C), 0)
	CombatManager.FijarRecurso(cb(D), 0)
	local maxSubida = 0
	for i = 2, 30 do
		listo(A)
		CombatManager.FijarRecurso(cb(A), 1)
		CombatManager.Curar(cb(A), cb(C), 1)
		lanzar(A, i, C, nil)
		task.wait(0.25)
		maxSubida = math.max(maxSubida, cb(C).Mana, cb(D).Mana)
	end
	task.wait(2.5)
	maxSubida = math.max(maxSubida, cb(C).Mana, cb(D).Mana)
	cb(C).Stats.RegenMana = regenC
	cb(D).Stats.RegenMana = regenD
	comprobar(
		"HE-MP-09",
		maxSubida < 1,
		`Las 29 técnicas del Sanador sobre la Party: maná máximo alcanzado por C y D {maxSubida} (esperado 0)`
	)
	CombatManager.FijarRecurso(cb(C), 1)
	CombatManager.FijarRecurso(cb(D), 1)
	listo(A)
	CombatManager.ReiniciarCooldowns(cb(A), function()
		return true
	end)
end

------------------------------------------------------------------------
-- Arcanista (orden del 22/12). Se corre aparte: ejecutar-multi.ps1 -Solo
-- Arcanista. D Arcanista (Rojo); A del grupo (maná); C del grupo (después
-- Arcanista, para el 120 % invariable); Bj rival Azul, Sanador (usa maná y
-- castea); todo por los remotes reales contra los personajes de los clientes.
------------------------------------------------------------------------

local ArcanistaManager: any = nil
local ARC = "Arcanista"
local idxArc: { [string]: number } = {}

local function manaC(p: Player): number
	local x = cb(p)
	return if x then math.floor(x.Mana * 100 + 0.5) else -1
end
local function fijarMana(p: Player, valor: number)
	local x = cb(p)
	if x then
		CombatManager.FijarManaExacto(x, valor)
	end
end
-- La regeneración natural (maná y vida fuera de combate) tapa lo que se
-- mide: mientras dura la suite, maná sin regeneración y todos «en combate».
local congelados: { [any]: number } = {}
local function congelar(lista: { Player })
	for _, p in lista do
		local x = cb(p)
		if x then
			-- Siempre a 0 (el motor puede recalcular las estadísticas al
			-- cambiar de clase); el valor original se guarda una sola vez.
			if congelados[x] == nil then
				congelados[x] = x.Stats.RegenMana
			end
			x.Stats.RegenMana = 0
		end
	end
end
local function descongelar()
	for x, regen in congelados do
		x.Stats.RegenMana = regen
	end
	table.clear(congelados)
end
local enCombate = false
local function mantenerEnCombate(lista: { Player })
	enCombate = true
	task.spawn(function()
		while enCombate do
			for _, p in lista do
				local x = cb(p)
				if x then
					x.UltimoCombate = CombatManager.Ahora()
				end
			end
			task.wait(0.3)
		end
	end)
end

local function usarArc(id: string, objetivo: Player?, espera: number?)
	listo(D)
	cliente(D, "Usar", idxArc[id], if objetivo then objetivo.Character else nil, nil)
	task.wait(espera or 0.6)
end

local function arcanistaMulti()
	ArcanistaManager = require(Systems.Combate.ArcanistaManager)
	for i, h in ClassConfig.Clases[ARC].Habilidades do
		idxArc[h.Id] = i
	end
	elegir(D, ARC)
	elegir(Bj, "Healer")
	DataManager.SetFaccion(D, "Rojo")
	DataManager.SetFaccion(A, "Rojo")
	DataManager.SetFaccion(Bj, "Azul")
	todosVivos({ A, Bj, C, D })
	local cats = { 0, 0, 0, 0 }
	for _, h in ClassConfig.Clases[ARC].Habilidades do
		cats[h.Categoria] += 1
	end
	local nivel = cb(D).Nivel
	comprobar(
		"ARC-00",
		DataManager.GetData(D).Clase == ARC and #ClassConfig.Clases[ARC].Habilidades == 30 and table.concat(cats, "/") == "8/8/8/6",
		`D es {DataManager.GetData(D).Clase}, nivel {nivel}; 30 habilidades {table.concat(cats, "/")}; maná máx {cb(D).Stats.ManaMax}`
	)
	local base = cb(D).Raiz.CFrame * CFrame.new(-60, 0, 40)
	llevar(D, base)
	llevar(A, base * CFrame.new(0, 0, -10))
	llevar(Bj, base * CFrame.new(10, 0, -10))
	llevar(C, base * CFrame.new(-10, 0, -10))
	task.wait(0.5)
	local nominal = nivel * 100
	congelar({ A, Bj, C, D })
	mantenerEnCombate({ A, Bj, C, D })

	-- Transferencia normal: 1 por nivel, cuesta 120 %.
	curar(D)
	fijarMana(A, 0)
	local d0 = manaC(D)
	usarArc("ARC_001", A)
	local entregado, costo = manaC(A), d0 - manaC(D)
	comprobar(
		"ARC-TR-NORMAL",
		entregado == nominal and costo == math.floor(nominal * 1.2 + 0.5) and CombatManager.EnRecarga(D, "ARC_001"),
		`nivel {nivel}: A recibió {entregado / 100}, D pagó {costo / 100} (120 % = {nominal * 1.2 / 100}); recarga 3 s {tostring(
			CombatManager.EnRecarga(D, "ARC_001")
		)}`
	)

	-- Receptor parcial: solo lo que falta, costo sobre eso.
	curar(D)
	local maxA = math.floor(cb(A).Stats.ManaMax * 100 + 0.5)
	fijarMana(A, (maxA - 250) / 100)
	d0 = manaC(D)
	usarArc("ARC_001", A)
	comprobar(
		"ARC-TR-PARCIAL",
		manaC(A) == maxA and d0 - manaC(D) == 300,
		`A tenía 2,50 de lugar: recibió {(manaC(A) - (maxA - 250)) / 100}, D pagó {(d0 - manaC(D)) / 100} (esperado 3,00)`
	)

	-- Receptor lleno: cobra el nominal íntegro, entrega 0, recarga.
	curar(D)
	curar(A)
	d0 = manaC(D)
	usarArc("ARC_001", A)
	comprobar(
		"ARC-TR-LLENO",
		manaC(A) == maxA and d0 - manaC(D) == math.floor(nominal * 1.2 + 0.5) and CombatManager.EnRecarga(D, "ARC_001"),
		`A lleno: D pagó {(d0 - manaC(D)) / 100} sin entregar; recarga {tostring(CombatManager.EnRecarga(D, "ARC_001"))}`
	)

	-- Sin maná para el costo entero: no entrega ni cobra, pero recarga.
	fijarMana(D, nominal * 1.2 / 100 - 0.01)
	fijarMana(A, 0)
	d0 = manaC(D)
	usarArc("ARC_001", A)
	comprobar(
		"ARC-TR-SINMANA",
		manaC(A) == 0 and manaC(D) == d0 and CombatManager.EnRecarga(D, "ARC_001"),
		`D con {d0 / 100} (le falta 0,01): A {manaC(A) / 100}, D {manaC(D) / 100}; recarga {tostring(CombatManager.EnRecarga(D, "ARC_001"))}`
	)

	-- Fuera de alcance y detrás de una pared: sin cobrar, con recarga.
	curar(D)
	fijarMana(A, 0)
	llevar(A, base * CFrame.new(0, 0, -60))
	d0 = manaC(D)
	usarArc("ARC_001", A)
	local lejos = manaC(A) == 0 and manaC(D) == d0 and CombatManager.EnRecarga(D, "ARC_001")
	llevar(A, base * CFrame.new(0, 0, -14))
	local muro = Instance.new("Part")
	muro.Name = "QA_Muro"
	muro.Anchored = true
	muro.Size = Vector3.new(30, 20, 2)
	local pd, pa = cb(D).Raiz.Position, cb(A).Raiz.Position
	muro.CFrame = CFrame.lookAt((pd + pa) / 2, pa)
	muro.Parent = workspace
	-- La línea de visión del combate solo mira las paredes registradas
	-- (CombatManager.RegistrarObstaculo), como las de los mapas.
	CombatManager.RegistrarObstaculo(muro)
	task.wait(0.2)
	d0 = manaC(D)
	usarArc("ARC_001", A)
	local pared = manaC(A) == 0 and manaC(D) == d0 and CombatManager.EnRecarga(D, "ARC_001")
	muro:Destroy()
	llevar(A, base * CFrame.new(0, 0, -10))
	comprobar(
		"ARC-TR-INVALIDO",
		lejos and pared,
		`a 60 studs: sin cobro y con recarga {tostring(lejos)}; detrás de un muro: sin cobro y con recarga {tostring(pared)}`
	)

	-- Sin objetivo: no se lanza (ni recarga).
	listo(D)
	cliente(D, "Usar", idxArc.ARC_001, nil, nil)
	task.wait(0.5)
	comprobar("ARC-TR-SINOBJETIVO", not CombatManager.EnRecarga(D, "ARC_001"), `sin objetivo: no hay recarga; aviso: {avisos(D)}`)

	-- A un enemigo (rival Azul, fuera de zona PvP): también.
	curar(D)
	fijarMana(Bj, 0)
	usarArc("ARC_001", Bj)
	comprobar("ARC-TR-ENEMIGO", manaC(Bj) == nominal, `Bj (Azul, Sanador) recibió {manaC(Bj) / 100}`)

	-- Sobrecarga: manual al 100 %, 80 % a no Arcanistas, 15 s, vuelve a 0.
	local okFijar = ArcanistaManager.QAFijarEnergia(D, 100)
	task.wait(0.4)
	local lista = D:GetAttribute("EnergiaArcanaEstado")
	usarArc("ARC_008", nil, 0.5)
	local enSobre = D:GetAttribute("EnergiaArcanaEstado") == "Sobrecarga"
	local aura = cb(D).Raiz:FindFirstChild("AuraSobrecargaArcana") ~= nil
	curar(D)
	fijarMana(A, 0)
	d0 = manaC(D)
	usarArc("ARC_001", A)
	local costoSobre = d0 - manaC(D)
	comprobar(
		"ARC-SOBRECARGA",
		okFijar and lista == "Lista" and enSobre and aura and costoSobre == math.floor(nominal * 0.8 + 0.5),
		`energía fijada {tostring(okFijar)} → {tostring(lista)}; activada {tostring(enSobre)}, aura visible {tostring(aura)}; a A costó {costoSobre / 100} (80 % = {nominal * 0.8 / 100})`
	)

	-- A otro Arcanista: 120 % aun en Sobrecarga.
	elegir(C, ARC)
	task.wait(0.5)
	todosVivos({ C })
	congelar({ C })
	llevar(C, base * CFrame.new(-10, 0, -10))
	curar(D)
	congelar({ C, D })
	fijarMana(C, 0)
	d0 = manaC(D)
	usarArc("ARC_001", C)
	local costoArc = d0 - manaC(D)
	comprobar(
		"ARC-TR-ARCANISTA",
		D:GetAttribute("EnergiaArcanaEstado") == "Sobrecarga" and costoArc == math.floor(nominal * 1.2 + 0.5) and manaC(C) == nominal,
		`en Sobrecarga, a C (Arcanista): costó {costoArc / 100} (120 % = {nominal * 1.2 / 100}); C recibió {manaC(C) / 100}`
	)
	esperar(function()
		return D:GetAttribute("EnergiaArcanaEstado") ~= "Sobrecarga"
	end, 17)
	comprobar(
		"ARC-SOBRECARGA-FIN",
		D:GetAttribute("EnergiaArcanaEstado") == "Inactiva" and D:GetAttribute("EnergiaArcana") == 0 and cb(D).Raiz:FindFirstChild("AuraSobrecargaArcana") == nil,
		`al terminar: {tostring(D:GetAttribute("EnergiaArcanaEstado"))} {tostring(D:GetAttribute("EnergiaArcana"))} %, aura quitada`
	)

	-- Energía caminando de verdad (el cliente mueve su personaje). Fuera de
	-- combate a propósito (no importa: caminar carga igual).
	enCombate = false
	local e0 = D:GetAttribute("EnergiaArcana") or 0
	-- El servidor mide por su cuenta cuánto se movió de verdad D (las vueltas
	-- del cliente y el arranque comen tiempo): la energía tiene que ser
	-- movido / 90 s, ± 1,5 puntos.
	local midiendo = true
	local movido = 0
	task.spawn(function()
		local x = cb(D)
		local prev = x and x.Raiz.Position
		local tPrev = os.clock()
		while midiendo and x and prev do
			task.wait(0.25)
			-- El intervalo real (task.wait se estira con carga), como el servidor.
			local tAhora = os.clock()
			local dt = tAhora - tPrev
			tPrev = tAhora
			local pos = x.Raiz.Position
			local v = Vector3.new(pos.X - prev.X, 0, pos.Z - prev.Z).Magnitude / math.max(dt, 1e-3)
			if v >= 4 and dt < 2 then
				movido += dt
			end
			prev = pos
		end
	end)
	cliente(D, "Caminar", 9, 30)
	midiendo = false
	task.wait(0.3)
	local e1 = D:GetAttribute("EnergiaArcana") or 0
	local esperado = movido / 90 * 100
	comprobar(
		"ARC-ENERGIA-CAMINAR",
		movido >= 3 and math.abs((e1 - e0) - esperado) <= 1.5,
		`caminando ({movido} s en movimiento medidos por el servidor): energía {e0} → {e1} %, esperado {string.format("%.2f", esperado)} % (90 s = 100 %)`
	)

	mantenerEnCombate({ A, Bj, C, D })
	-- Zona PvP para lo ofensivo y el control sobre Bj.
	local zona = Instance.new("Part")
	zona.Name = "QA_ZonaPvP"
	zona.Anchored = true
	zona.CanCollide = false
	zona.CanQuery = false
	zona.Transparency = 1
	zona.Size = Vector3.new(300, 80, 300)
	zona.CFrame = CFrame.new(cb(D).Raiz.Position)
	zona.Parent = workspace
	CollectionService:AddTag(zona, "ZonaPvP")
	llevar(Bj, cb(D).Raiz.CFrame * CFrame.new(0, 0, -12))
	task.wait(0.5)

	-- Control: lentitud −20 % sin sumar, raíz, energía por control logrado.
	local v0 = cb(Bj).Humanoid.WalkSpeed
	local en0 = D:GetAttribute("EnergiaArcana") or 0
	usarArc("ARC_005", Bj)
	local v1 = cb(Bj).Humanoid.WalkSpeed
	usarArc("ARC_005", Bj)
	local v2 = cb(Bj).Humanoid.WalkSpeed
	local en1 = D:GetAttribute("EnergiaArcana") or 0
	comprobar(
		"ARC-LENTITUD",
		math.abs(v1 - v0 * 0.8) < 0.05 and math.abs(v2 - v1) < 0.05 and en1 > en0,
		`velocidad de Bj {v0} → {v1} (−20 %), relanzada {v2} (no suma); energía {en0} → {en1}`
	)
	usarArc("ARC_006", Bj)
	comprobar("ARC-RAIZ", CombatManager.Inmovil(cb(Bj)), `Bj inmovilizado {tostring(CombatManager.Inmovil(cb(Bj)))}`)
	task.wait(2.2)

	-- Interrupción: Bj castea Sanar (1,2 s); D lo corta: Sanar en recarga
	-- completa y 1 s sin poder empezar otro hechizo con casteo.
	curar(Bj)
	listo(Bj)
	local idxSanar = 0
	for i, h in ClassConfig.Clases.Healer.Habilidades do
		if h.Id == "Sanar" then
			idxSanar = i
		end
	end
	cliente(Bj, "Usar", idxSanar, nil, nil)
	task.wait(0.3)
	local casteaba = cb(Bj).Estado == "Casting"
	usarArc("ARC_007", Bj, 0.3)
	local cortado = cb(Bj).Estado ~= "Casting" and CombatManager.EnRecarga(Bj, "Sanar")
	local bloqueo = (cb(Bj).BloqueoCasteoHasta or 0) - CombatManager.Ahora()
	comprobar(
		"ARC-INTERRUPCION",
		casteaba and cortado and bloqueo > 0.3 and bloqueo <= 1,
		`Bj casteaba {tostring(casteaba)}; cortado y Sanar en recarga {tostring(cortado)}; bloqueo de casteo restante {string.format("%.2f", bloqueo)} s`
	)
	usarArc("ARC_007", Bj)
	comprobar(
		"ARC-INTERRUPCION-VACIA",
		not CombatManager.EnRecarga(D, "ARC_007"),
		`Bj sin casteo: no se gasta la interrupción; aviso: {avisos(D)}`
	)

	-- Proyectil esquivable con daño: quieto pega, corriéndose no.
	curar(Bj)
	local h0 = cb(Bj).Humanoid.Health
	usarArc("ARC_002", Bj, 1.2)
	local quieto = h0 - cb(Bj).Humanoid.Health
	curar(Bj)
	h0 = cb(Bj).Humanoid.Health
	listo(D)
	cliente(D, "Usar", idxArc.ARC_002, Bj.Character, nil)
	llevar(Bj, cb(Bj).Raiz.CFrame * CFrame.new(14, 0, 0))
	task.wait(1.2)
	local esquivo = h0 - cb(Bj).Humanoid.Health
	comprobar(
		"ARC-PROYECTIL",
		quieto > 0 and esquivo < 0.5,
		`Proyectil de Afinidad: quieto {math.floor(quieto)} de daño; corriéndose a un lado {math.floor(esquivo)}`
	)
	llevar(Bj, cb(D).Raiz.CFrame * CFrame.new(0, 0, -12))

	-- Drenaje: destruye maná enemigo, D no gana.
	curar(Bj)
	curar(D)
	local b0, dd0 = manaC(Bj), manaC(D)
	usarArc("ARC_010", Bj)
	local quitado, ganado = b0 - manaC(Bj), manaC(D) - dd0
	comprobar(
		"ARC-DRENAJE",
		math.abs(quitado - math.floor(cb(Bj).Stats.ManaMax * 0.15 * 100 + 0.5)) <= 1 and ganado < 0,
		`Bj perdió {quitado / 100} (15 % del máximo); D cambió {ganado / 100} (solo el costo)`
	)

	-- Curación (20 % de Sanar del Sanador) y HoT en t=2/t=6.
	local poder = CombatManager.PoderEfectivo(cb(D))
	local esperado = math.floor((25 + 1.4 * poder) * 0.2 + 0.5)
	cb(A).Humanoid.Health = cb(A).Humanoid.MaxHealth * 0.3
	local a0 = cb(A).Humanoid.Health
	usarArc("ARC_003", A, 1.6)
	local curado = cb(A).Humanoid.Health - a0
	comprobar(
		"ARC-CURA",
		math.abs(curado - esperado) <= 1,
		`Curación Arcana sobre A: {math.floor(curado)} (esperado {esperado} = 20 % de Sanar con Poder {math.floor(poder)})`
	)
	cb(A).Humanoid.Health = cb(A).Humanoid.MaxHealth * 0.3
	a0 = cb(A).Humanoid.Health
	usarArc("ARC_004", A, 1.5)
	local t1 = cb(A).Humanoid.Health - a0
	task.wait(1)
	local t2 = cb(A).Humanoid.Health - a0
	task.wait(4.2)
	local t6 = cb(A).Humanoid.Health - a0
	comprobar(
		"ARC-HOT",
		t1 < 0.5 and t2 > 0 and t6 > t2 and math.abs(t6 - math.floor(esperado * 0.25 + 0.5)) <= 1,
		`HoT sobre A: a 1,5 s +{math.floor(t1)}, a 2,5 s +{math.floor(t2)}, a 6,7 s +{math.floor(t6)} (total esperado {math.floor(esperado * 0.25 + 0.5)})`
	)

	-- Mitigación (Guarda Arcana −25 %) medida con golpes reales.
	curar(A)
	local g0 = golpe(A, 100, "Magico")
	curar(A)
	usarArc("ARC_016", A)
	local g1 = golpe(A, 100, "Magico")
	comprobar(
		"ARC-MITIGACION",
		g0 > 0 and math.abs(g1 / g0 - 0.75) < 0.05,
		`golpe de 100 a A: {math.floor(g0)} sin Guarda, {math.floor(g1)} con Guarda (×{string.format("%.2f", g1 / math.max(g0, 1))})`
	)

	-- Purificación de un debilitamiento leve.
	CombatManager.AplicarEfecto(munieco, cb(A), {
		Tipo = "Ralentizar",
		Porcentaje = 30,
		Duracion = 10,
		Disipacion = { Nivel = 1, Disipable = true },
	} :: any, "QA_Lento")
	local antesP = efectos(A)
	usarArc("ARC_011", A)
	comprobar(
		"ARC-PURIFICAR",
		string.find(antesP, "Ralentizado", 1, true) ~= nil and string.find(efectos(A), "Ralentizado", 1, true) == nil,
		`A antes [{antesP}], después [{efectos(A)}]`
	)

	-- Ahorro de Conjuros: A gasta 20 % menos maná.
	curar(A)
	usarArc("ARC_013", A)
	comprobar("ARC-AHORRO", string.find(efectos(A), "Ahorro", 1, true) ~= nil, `efectos de A: [{efectos(A)}]`)

	-- Paso Ligero: +25 % de velocidad propia.
	local vd0 = cb(D).Humanoid.WalkSpeed
	usarArc("ARC_014", nil)
	local vd1 = cb(D).Humanoid.WalkSpeed
	comprobar("ARC-VELOCIDAD", math.abs(vd1 - vd0 * 1.25) < 0.1, `velocidad de D {vd0} → {vd1}`)

	-- Jefe inmune a los controles.
	munieco.Modelo:SetAttribute("Rango", "RaidBoss")
	munieco.Modelo:PivotTo(cb(D).Raiz.CFrame * CFrame.new(0, 0, -10))
	task.wait(0.3)
	local jefe = CombatManager.EsJefe(munieco)
	listo(D)
	cliente(D, "Usar", idxArc.ARC_006, munieco.Modelo, nil)
	task.wait(0.5)
	comprobar(
		"ARC-JEFE",
		jefe and not CombatManager.Inmovil(munieco) and not CombatManager.EnRecarga(D, "ARC_006"),
		`jefe {tostring(jefe)}: no inmovilizado y sin gastar la recarga; aviso: {avisos(D)}`
	)
	munieco.Modelo:SetAttribute("Rango", nil)

	-- Morir deja la energía en 0.
	ArcanistaManager.QAFijarEnergia(D, 60)
	task.wait(0.3)
	matar(D)
	reaparecer(D)
	todosVivos({ D })
	task.wait(0.6)
	comprobar("ARC-MUERTE", (D:GetAttribute("EnergiaArcana") or 0) == 0, `energía tras morir: {tostring(D:GetAttribute("EnergiaArcana"))} %`)
	enCombate = false
	descongelar()
	zona:Destroy()
end

------------------------------------------------------------------------
-- Chamán (orden del 22/12): tótems reales, maldiciones en la tubería,
-- controles del motor, PvP sobre Bj (Azul) y legendarias.
------------------------------------------------------------------------
local ChamanManager: any = nil
local CH = "Chaman"
local idxCh: { [string]: number } = {}

local function usarCh(id: string, objetivo: Instance?, punto: Vector3?, espera: number?)
	listo(D)
	curar(D)
	cliente(D, "Usar", idxCh[id], objetivo, punto)
	task.wait(espera or 0.5)
end

local function efectosModelo(m: Model): string
	local e = m:GetAttribute("Efectos")
	local l = {}
	if typeof(e) == "string" then
		for parte in string.gmatch(e, "[^;]+") do
			table.insert(l, string.match(parte, "^([^|]+)") or parte)
		end
	end
	table.sort(l)
	return table.concat(l, ", ")
end

local function totemsEnMundo(): { Model }
	local lista = {}
	local f = workspace:FindFirstChild("TotemsChaman")
	if f then
		for _, m in f:GetChildren() do
			if m:IsA("Model") and CombatManager.Obtener(m) then
				table.insert(lista, m)
			end
		end
	end
	return lista
end

-- Daño de prueba sin azar (sin crítico ni escala): base 100 de `fuente`.
local function danioDe(fuente: any, objetivo: any, escuela: string): number
	local antes = objetivo.Humanoid.Health
	CombatManager.AplicarEfecto(
		fuente,
		objetivo,
		{ Tipo = "Danio", Escuela = escuela, Base = 100, Escala = "Ataque", Factor = 0 } :: any,
		"QA"
	)
	return antes - objetivo.Humanoid.Health
end

local function chamanMulti()
	ChamanManager = require(Systems.Combate.ChamanManager)
	for i, h in ClassConfig.Clases[CH].Habilidades do
		idxCh[h.Id] = i
	end
	elegir(D, CH)
	elegir(Bj, "Healer")
	DataManager.SetFaccion(D, "Rojo")
	DataManager.SetFaccion(A, "Rojo")
	DataManager.SetFaccion(Bj, "Azul")
	todosVivos({ A, Bj, C, D })
	local cats = { 0, 0, 0, 0 }
	for _, h in ClassConfig.Clases[CH].Habilidades do
		cats[h.Categoria] += 1
	end
	comprobar(
		"CH-00",
		DataManager.GetData(D).Clase == CH and table.concat(cats, "/") == "8/8/8/6",
		`D es {DataManager.GetData(D).Clase}; 30 habilidades {table.concat(cats, "/")}; maná máx {cb(D).Stats.ManaMax}`
	)
	local base = cb(D).Raiz.CFrame * CFrame.new(-60, 0, -60)
	llevar(D, base)
	llevar(A, base * CFrame.new(-6, 0, 0))
	-- El muñeco: un NPC del motor, sin jefe al principio.
	munieco.Modelo:SetAttribute("Rango", nil)
	munieco.Modelo:PivotTo(base * CFrame.new(0, 0, -10))
	munieco.Humanoid.Health = munieco.Humanoid.MaxHealth
	task.wait(0.4)
	local pm = munieco.Raiz.Position

	-- 001: tótem real (combatiente con vida) y lentitud real por pulso.
	local v0 = munieco.Humanoid.WalkSpeed
	usarCh("CHAMAN_001", nil, pm + Vector3.new(3, 0, 0), 0.6)
	local tot = totemsEnMundo()
	local ent = if #tot > 0 then CombatManager.Obtener(tot[1]) else nil
	local v1 = munieco.Humanoid.WalkSpeed
	comprobar(
		"CH-TOTEM",
		ent ~= nil and math.abs(ent.Humanoid.MaxHealth - math.floor(cb(D).Humanoid.MaxHealth * 0.25)) <= 1 and v1 < v0 * 0.75,
		`tótems en el mundo {#tot}; vida {if ent then ent.Humanoid.MaxHealth else "-"}; velocidad del muñeco {v0} → {v1} (−30 %)`
	)
	-- Cupo 2: el tercero saca al más viejo.
	task.wait(0.5) -- ritmo mínimo entre tótems (0,75 s)
	usarCh("CHAMAN_004", nil, pm + Vector3.new(-3, 0, 0), 1)
	usarCh("CHAMAN_013", nil, pm + Vector3.new(0, 0, 3), 1)
	local n = ChamanManager.Totems(D)
	comprobar(
		"CH-CUPO",
		n == 2 and #totemsEnMundo() == 2 and (ent == nil or not CombatManager.EstaVivo(ent) or ent.Modelo.Parent == nil),
		`activos {n} (cupo 2), en el mundo {#totemsEnMundo()}; el primero se fue {tostring(ent == nil or ent.Modelo.Parent == nil)}`
	)
	comprobar(
		"CH-DESARME",
		CombatManager.Desarmado(munieco),
		`muñeco desarmado por el tótem {tostring(CombatManager.Desarmado(munieco))}`
	)
	-- 004: −15 % daño mágico y regeneración del muñeco (en sus efectos).
	comprobar(
		"CH-SUPRESION",
		string.find(efectosModelo(munieco.Modelo), "Daño mágico reducido", 1, true) ~= nil,
		`efectos del muñeco [{efectosModelo(munieco.Modelo)}]`
	)
	-- Destruir un tótem: sale del cupo y no pulsa más.
	local vivos = totemsEnMundo()
	local victima = if #vivos > 0 then CombatManager.Obtener(vivos[1]) else nil
	if victima then
		CombatManager.DanioDirecto(munieco, victima, 1e7, "Fisico" :: any, false)
	end
	task.wait(0.6)
	comprobar(
		"CH-DESTRUIR",
		ChamanManager.Totems(D) == 1 and #totemsEnMundo() == 1,
		`tras destruir uno: activos {ChamanManager.Totems(D)}, en el mundo {#totemsEnMundo()}`
	)
	-- 021: gemelos, dos entidades, −60 % velocidad de ataque.
	task.wait(0.5)
	usarCh("CHAMAN_021", nil, pm + Vector3.new(0, 0, 4), 1)
	comprobar(
		"CH-GEMELOS",
		ChamanManager.Totems(D) == 2 and CombatManager.FactorCadencia(munieco) > 2,
		`activos {ChamanManager.Totems(D)}; cadencia del muñeco ×{string.format("%.2f", CombatManager.FactorCadencia(munieco))} (−60 % = ×2,5)`
	)

	-- 002 Fragilidad: defensa física efectiva −20 % (daño medido). El muñeco
	-- no tiene defensa propia: se le pone una para medir.
	local defensaMunieco = munieco.Stats.Defensa
	munieco.Stats.Defensa = 50
	local xa = cb(A)
	local critico = xa.Stats.Critico
	xa.Stats.Critico = 0
	munieco.Humanoid.Health = munieco.Humanoid.MaxHealth
	local sin = danioDe(xa, munieco, "Fisico")
	usarCh("CHAMAN_002", munieco.Modelo, nil)
	local con = danioDe(xa, munieco, "Fisico")
	comprobar(
		"CH-FRAGILIDAD",
		con > sin,
		`golpe de 100 de A al muñeco: {string.format("%.1f", sin)} sin maldición, {string.format("%.1f", con)} con −20 % de defensa física`
	)

	-- 006 + 030 Legado: el muñeco pega 15 % menos y lo evitado es escudo.
	usarCh("CHAMAN_006", munieco.Modelo, nil)
	usarCh("CHAMAN_030", nil, nil)
	GrupoManager.Formar(D, { A })
	task.wait(0.3)
	curar(A)
	xa.Escudo, xa.EscudoHasta = 0, 0
	local h0 = xa.Humanoid.Health
	CombatManager.DanioDirecto(munieco, xa, 100, "Fisico" :: any, false)
	local perdio = h0 - xa.Humanoid.Health
	local escudo = if xa.EscudoHasta > CombatManager.Ahora() then xa.Escudo else 0
	local acreditado = ChamanManager.Legado(cb(D))
	comprobar(
		"CH-LEGADO",
		math.abs(perdio - 85) <= 1 and escudo >= 6 and escudo <= 8 and math.abs(acreditado - 15) <= 1,
		`golpe de 100 a A: perdió {perdio} (−15 %); evitado acreditado {acreditado}; escudo {escudo} (×0,5)`
	)

	-- Inversión: un común no; un élite sí.
	listo(D)
	cliente(D, "Usar", idxCh.CHAMAN_015, munieco.Modelo, nil)
	task.wait(0.4)
	local rechazo = not CombatManager.EnRecarga(D, "CHAMAN_015")
	munieco.Modelo:SetAttribute("Rango", "Elite")
	usarCh("CHAMAN_015", munieco.Modelo, nil)
	comprobar(
		"CH-INVERSION",
		rechazo and CombatManager.EnRecarga(D, "CHAMAN_015"),
		`común rechazado {tostring(rechazo)}; élite: aplicada {tostring(CombatManager.EnRecarga(D, "CHAMAN_015"))}; aviso: {avisos(D)}`
	)
	munieco.Modelo:SetAttribute("Rango", nil)

	-- Hex, Conmoción (cono al frente), Vórtice, Prisión no aplica a anclado.
	usarCh("CHAMAN_005", munieco.Modelo, nil)
	comprobar("CH-HEX", CombatManager.Confundido(munieco), `muñeco confundido {tostring(CombatManager.Confundido(munieco))}`)
	llevar(D, CFrame.lookAt(base.Position, Vector3.new(pm.X, base.Position.Y, pm.Z)))
	munieco.InmuneAturdirHasta = 0
	munieco.AturdidoHasta = 0
	usarCh("CHAMAN_016", nil, nil)
	comprobar(
		"CH-CONMOCION",
		munieco.AturdidoHasta > CombatManager.Ahora(),
		`muñeco al frente aturdido {tostring(munieco.AturdidoHasta > CombatManager.Ahora())}`
	)
	usarCh("CHAMAN_012", nil, pm, 0.6)
	comprobar(
		"CH-VORTICE",
		string.find(efectosModelo(munieco.Modelo), "Defensa mágica reducida", 1, true) ~= nil,
		`efectos del muñeco [{efectosModelo(munieco.Modelo)}]`
	)

	-- Vulnerabilidad: crítico forzado de A (Party) contra el de Bj (no).
	usarCh("CHAMAN_024", nil, nil)
	CombatManager.OtorgarEstado(xa, "CriticoGarantizado", 3)
	munieco.Humanoid.Health = munieco.Humanoid.MaxHealth
	local critA = danioDe(xa, munieco, "Magico")
	local xb = cb(Bj)
	local critB0 = xb.Stats.Critico
	CombatManager.OtorgarEstado(xb, "CriticoGarantizado", 3)
	llevar(Bj, base * CFrame.new(4, 0, -6))
	local critB = danioDe(xb, munieco, "Magico")
	comprobar(
		"CH-VULNERABILIDAD",
		critB > 0 and critA / critB > 1.3 and critA / critB < 1.5,
		`crítico de A (Party) {string.format("%.1f", critA)} vs de Bj {string.format("%.1f", critB)}: ×{string.format("%.2f", critA / math.max(critB, 1))} (esperado ×1,4)`
	)
	xb.Stats.Critico = critB0
	xa.Stats.Critico = critico
	CombatManager.OtorgarEstado(xa, "CriticoGarantizado", 0)
	CombatManager.OtorgarEstado(xb, "CriticoGarantizado", 0)

	-- PvP sobre Bj (Azul) en una zona PvP.
	local zona = Instance.new("Part")
	zona.Name = "QA_ZonaPvP"
	zona.Anchored = true
	zona.CanCollide = false
	zona.CanQuery = false
	zona.Transparency = 1
	zona.Size = Vector3.new(300, 80, 300)
	zona.CFrame = CFrame.new(base.Position)
	zona.Parent = workspace
	CollectionService:AddTag(zona, "ZonaPvP")
	llevar(Bj, base * CFrame.new(0, 0, 8))
	task.wait(0.5)
	local pb = cb(Bj).Raiz.Position
	-- Torpeza: la próxima recarga de Bj es un 30 % más larga.
	usarCh("CHAMAN_003", nil, nil)
	listo(Bj)
	local idxCastigo = 0
	for i, h in ClassConfig.Clases.Healer.Habilidades do
		if h.Id == "Castigo" then
			idxCastigo = i
		end
	end
	munieco.Modelo:PivotTo(cb(Bj).Raiz.CFrame * CFrame.new(0, 0, -8))
	task.wait(0.2)
	-- Otras lentitudes de ataque (los gemelos) también estiran Castigo.
	local cadencia = CombatManager.FactorCadencia(cb(Bj))
	local t0 = CombatManager.Ahora()
	cliente(Bj, "Usar", idxCastigo, munieco.Modelo, nil)
	task.wait(0.3)
	local recarga = (cb(Bj).Cooldowns.Castigo or 0) - t0
	local castigo = ClassConfig.Clases.Healer.Habilidades[idxCastigo].Cooldown * cadencia
	comprobar(
		"CH-TORPEZA",
		recarga > castigo * 1.2 and recarga < castigo * 1.4,
		`recarga de Castigo de Bj: {string.format("%.2f", recarga)} s (sin Torpeza {string.format("%.2f", castigo)}; +30 % = {string.format("%.2f", castigo * 1.3)})`
	)
	munieco.Modelo:PivotTo(base * CFrame.new(0, 0, -10))
	-- Onda: a un jugador se lo corre por un lugar seguro.
	llevar(Bj, base * CFrame.new(0, 0, 6))
	local antesB = cb(Bj).Raiz.Position
	usarCh("CHAMAN_007", nil, nil, 0.8)
	local movido = (cb(Bj).Raiz.Position - antesB).Magnitude
	comprobar("CH-ONDA", movido > 3, `Bj desplazado {string.format("%.1f", movido)} studs`)
	-- Marca: revela y no deja volver al sigilo.
	llevar(Bj, base * CFrame.new(0, 0, 8))
	CombatManager.EntrarSigilo(cb(Bj), 10)
	local oculto = CombatManager.EsInvisible(cb(Bj))
	usarCh("CHAMAN_008", nil, cb(Bj).Raiz.Position)
	local revelado = not CombatManager.EsInvisible(cb(Bj))
	CombatManager.EntrarSigilo(cb(Bj), 10)
	local bloqueado = not CombatManager.EsInvisible(cb(Bj))
	comprobar(
		"CH-MARCA",
		oculto and revelado and bloqueado,
		`oculto {tostring(oculto)} → revelado {tostring(revelado)}; volver al sigilo bloqueado {tostring(bloqueado)}`
	)
	-- Silencio por tótem, Fatiga, Prisión, Tinieblas.
	usarCh("CHAMAN_009", nil, cb(Bj).Raiz.Position + Vector3.new(2, 0, 0), 0.6)
	comprobar("CH-SILENCIO", CombatManager.Silenciado(cb(Bj)), `Bj silenciado {tostring(CombatManager.Silenciado(cb(Bj)))}`)
	local vb0 = cb(Bj).Humanoid.WalkSpeed
	usarCh("CHAMAN_014", nil, nil)
	local vb1 = cb(Bj).Humanoid.WalkSpeed
	comprobar("CH-FATIGA", vb1 <= vb0 * 0.55, `velocidad de Bj {vb0} → {vb1} (−50 %)`)
	usarCh("CHAMAN_011", nil, cb(Bj).Raiz.Position)
	comprobar("CH-PRISION", CombatManager.Inmovil(cb(Bj)), `Bj inmovilizado {tostring(CombatManager.Inmovil(cb(Bj)))}`)
	usarCh("CHAMAN_019", nil, nil)
	comprobar(
		"CH-TINIEBLAS",
		cb(Bj).CegadoHasta > CombatManager.Ahora() and typeof(Bj:GetAttribute("CegueraChamanHasta")) == "number",
		`Bj cegado {tostring(cb(Bj).CegadoHasta > CombatManager.Ahora())}; aviso solo a Bj {tostring(Bj:GetAttribute("CegueraChamanHasta") ~= nil)}`
	)
	-- Vacío: la cura de otro a Bj no entra; la propia sí.
	usarCh("CHAMAN_018", nil, cb(Bj).Raiz.Position, 0.6)
	local xbj = cb(Bj)
	xbj.Humanoid.Health = xbj.Humanoid.MaxHealth * 0.5
	local hb0 = xbj.Humanoid.Health
	CombatManager.Curar(cb(C), xbj, 50)
	local externa = xbj.Humanoid.Health - hb0
	CombatManager.Curar(xbj, xbj, 50)
	local propia = xbj.Humanoid.Health - hb0 - externa
	comprobar(
		"CH-VACIO",
		externa == 0 and propia > 0,
		`cura de C a Bj: +{externa} (bloqueada); cura propia de Bj: +{propia}`
	)
	-- Rompe-Escudos sobre el escudo común.
	CombatManager.DarEscudo(xbj, 100, 10)
	usarCh("CHAMAN_022", nil, nil)
	comprobar("CH-ROMPE", xbj.Escudo == 0, `escudo de Bj 100 → {xbj.Escudo}`)
	-- Éxtasis: moverse dentro paraliza (no cada cuadro).
	task.wait(3.2) -- que venza la raíz y la ventana de rendimientos
	usarCh("CHAMAN_023", nil, cb(Bj).Raiz.Position, 0.6)
	llevar(Bj, cb(Bj).Raiz.CFrame * CFrame.new(3, 0, 0))
	task.wait(0.7)
	comprobar(
		"CH-EXTASIS",
		cb(Bj).AturdidoHasta > CombatManager.Ahora() - 0.5,
		`Bj se movió dentro del campo: paralizado {tostring(cb(Bj).AturdidoHasta > CombatManager.Ahora() - 0.5)}`
	)
	-- Cúpula: Bj no lanza nada y va al 10 %.
	task.wait(1.5)
	usarCh("CHAMAN_029", nil, nil, 0.7)
	listo(Bj)
	cliente(Bj, "Usar", idxCastigo, munieco.Modelo, nil)
	task.wait(0.4)
	comprobar(
		"CH-CUPULA",
		not CombatManager.EnRecarga(Bj, "Castigo") and cb(Bj).Humanoid.WalkSpeed <= 16 * 0.12,
		`Bj intentó Castigo: lanzado {tostring(CombatManager.EnRecarga(Bj, "Castigo"))}; velocidad {cb(Bj).Humanoid.WalkSpeed}; aviso: {avisos(Bj)}`
	)
	zona:Destroy()
	llevar(Bj, base * CFrame.new(80, 0, 80))

	-- Tormenta (necesita tótem), Congelar a un jefe, Apocalipsis, Juicio.
	munieco.Modelo:PivotTo(base * CFrame.new(0, 0, -10))
	task.wait(0.3)
	usarCh("CHAMAN_001", nil, munieco.Raiz.Position + Vector3.new(2, 0, 0), 0.9)
	usarCh("CHAMAN_020", nil, nil, 1.2)
	comprobar(
		"CH-TORMENTA",
		CombatManager.Inmovil(munieco) and typeof(D:GetAttribute("CanalChamanHasta")) == "number",
		`canalizando {tostring(D:GetAttribute("CanalChamanHasta") ~= nil)}; muñeco inmovilizado {tostring(CombatManager.Inmovil(munieco))}`
	)
	task.wait(5)
	munieco.Modelo:SetAttribute("Rango", "RaidBoss")
	munieco.AturdidoHasta = 0
	munieco.InmuneAturdirHasta = 0
	usarCh("CHAMAN_027", nil, nil)
	local congelado = munieco.AturdidoHasta - CombatManager.Ahora()
	comprobar(
		"CH-CONGELAR",
		congelado > 7,
		`jefe congelado {string.format("%.1f", congelado)} s (8 s: ignora la reducción de jefe)`
	)
	munieco.AturdidoHasta = 0
	munieco.InmuneAturdirHasta = 0
	munieco.Humanoid.Health = munieco.Humanoid.MaxHealth
	xa.Stats.Critico = 0 -- sin azar: un crítico confundiría la medida
	local antesJ = danioDe(xa, munieco, "Fisico")
	usarCh("CHAMAN_028", munieco.Modelo, nil, 6.6)
	local conJ = danioDe(xa, munieco, "Fisico")
	xa.Stats.Critico = critico
	comprobar(
		"CH-JUICIO",
		string.find(efectosModelo(munieco.Modelo), "Juicio", 1, true) ~= nil and math.abs(conJ - 100) <= 1 and antesJ < 100,
		`golpe de 100: {string.format("%.1f", antesJ)} antes, {string.format("%.1f", conJ)} con defensas efectivas en 0`
	)
	munieco.Modelo:SetAttribute("Rango", nil)
	munieco.Stats.Defensa = defensaMunieco
	munieco.AturdidoHasta = 0
	munieco.InmuneAturdirHasta = 0
	usarCh("CHAMAN_026", nil, nil, 1.2)
	comprobar(
		"CH-APOCALIPSIS",
		munieco.AturdidoHasta > CombatManager.Ahora() + 10
			and string.find(efectosModelo(munieco.Modelo), "Defensa física reducida", 1, true) ~= nil,
		`muñeco paralizado {string.format("%.1f", munieco.AturdidoHasta - CombatManager.Ahora())} s; efectos [{efectosModelo(munieco.Modelo)}]`
	)
	munieco.AturdidoHasta = 0

	-- Avatar: cupo 4, tótems sin recarga, al terminar quedan 2.
	usarCh("CHAMAN_025", nil, nil)
	local idsAntes = CombatManager.EnRecarga(D, "CHAMAN_001")
	for i = 1, 4 do
		curar(D)
		cb(D).BloqueoHasta = 0 -- el bloqueo global, no las recargas
		cliente(D, "Usar", idxCh.CHAMAN_001, nil, munieco.Raiz.Position + Vector3.new(i * 2 - 5, 0, 3))
		task.wait(0.9)
	end
	local enAvatar = ChamanManager.Totems(D)
	comprobar(
		"CH-AVATAR",
		enAvatar == 4 and D:GetAttribute("CupoTotemsChaman") == 4,
		`cuatro tótems seguidos sin esperar la recarga: activos {enAvatar}, cupo {tostring(D:GetAttribute("CupoTotemsChaman"))}; recarga previa {tostring(idsAntes)}`
	)
	esperar(function()
		return D:GetAttribute("AvatarChamanHasta") == nil
	end, 22)
	task.wait(0.5)
	comprobar(
		"CH-AVATAR-FIN",
		ChamanManager.Totems(D) <= 2 and D:GetAttribute("CupoTotemsChaman") == 2,
		`al terminar: activos {ChamanManager.Totems(D)}, cupo {tostring(D:GetAttribute("CupoTotemsChaman"))}`
	)

	-- Morir: no quedan tótems huérfanos.
	usarCh("CHAMAN_001", nil, munieco.Raiz.Position + Vector3.new(3, 0, 0), 0.9)
	local xd = cb(D)
	xd.Humanoid.Health = 0
	task.wait(1)
	comprobar("CH-MUERTE", ChamanManager.Totems(D) == 0 and #totemsEnMundo() == 0, `tras morir: tótems {#totemsEnMundo()}`)
	reaparecer(D)
	GrupoManager.Formar(D, {})
end

local ok, err = pcall(function()
	local t = os.clock()
	while #Players:GetPlayers() < 5 and os.clock() - t < 120 do
		task.wait(1)
	end
	local lista = Players:GetPlayers()
	table.sort(lista, function(a, b)
		return a.Name < b.Name
	end)
	caso(
		"MP-JUG",
		if #lista >= 5 then "APROBADO" else "FALLA",
		`{#lista} jugadores: {(function()
			local n = {}
			for _, p in lista do
				table.insert(n, p.Name)
			end
			return table.concat(n, ", ")
		end)()}`
	)
	if #lista < 5 then
		error("hacen falta 5 jugadores")
	end
	A, Bj, C, D, E = lista[1], lista[2], lista[3], lista[4], lista[5]
	for _, p in lista do
		esperar(function()
			return vivo(p) and typeof(cliente(p, "Hola")) == "table"
		end, 60)
	end
	preparar()
	diag("tras preparar", { A, Bj, C, D, E })
	local marca = ServerStorage:FindFirstChild("RaidBloxQA_Multi")
	if marca and marca:GetAttribute("Solo") == "Sanador" then
		sanadorMulti()
		return
	end
	if marca and marca:GetAttribute("Solo") == "Geometra" then
		geometraMulti()
		return
	end
	if marca and marca:GetAttribute("Solo") == "Summoner" then
		summonerMulti()
		return
	end
	if marca and marca:GetAttribute("Solo") == "Chaman" then
		local okC, errC = pcall(chamanMulti)
		if not okC then
			caso("CH-X", "FALLA", "Error en la prueba: " .. tostring(errC))
		end
		return
	end
	if marca and marca:GetAttribute("Solo") == "Arcanista" then
		local okA, errA = pcall(arcanistaMulti)
		if not okA then
			caso("ARC-X", "FALLA", "Error en la prueba: " .. tostring(errA))
		end
		return
	end
	aliados()
	redireccion()
	prevencion()
	guardiaYVencimiento()
	topes()
	resurrecciones()
end)
if not ok then
	caso("QA-ERROR", "FALLA", tostring(err))
end
local resumen = {}
for _, k in casos do
	resumen[k.Estado] = (resumen[k.Estado] or 0) + 1
end
print(`[QA] RESUMEN|{HttpService:JSONEncode(resumen)}|segundos {math.floor(os.clock() - T0)}`)
for i, e in errores do
	print(`[QA] ERROR|{i}|{e}`)
end
print("[QA] FIN")
