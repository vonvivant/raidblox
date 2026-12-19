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

print("[QA] VERSION|multi 7")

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
