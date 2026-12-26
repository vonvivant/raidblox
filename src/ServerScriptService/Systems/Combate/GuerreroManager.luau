--!strict
-- GuerreroManager: las 30 habilidades del Guerrero (orden del 22/12,
-- docs/guerrero.md), su Furia, sus combos y sus hemorragias.
--
-- Nada paralelo: el motor (CombatManager) valida clase, objetivo, alcance,
-- visión, PvP, instancia, maná, recarga, arma y estado antes de llegar acá, y
-- cobra el maná y pone la recarga. Tajo, Golpe Brutal y Torbellino los sigue
-- resolviendo el motor con sus efectos de siempre. Acá:
--   * Furia (0..100, solo del Guerrero): se gana con golpes directos que
--     sacan vida (GolpeResuelto del motor: nunca con ticks, golpes bloqueados,
--     aliados o pedidos repetidos), con tope por segundo; decae fuera de
--     combate. Se cobra en el mismo paso que la habilidad.
--   * Combos (0..5, propios: nada que ver con los del Asesino).
--   * Hemorragia: el daño en el tiempo del motor con nombre y dosis por
--     fuente (5 como mucho de cada Guerrero). La detonación la extrae del motor
--     (ConsumirVenenos): no se repite un tick ni se detona dos veces.
--   * Estados (Frenesí, Furia Desatada, Duelista, Avatar, Legado, Juramento,
--     la marca del Duelo): modificadores registrados del motor.
-- Furia y combos se publican en atributos del jugador (`FuriaGuerrero`,
-- `CombosGuerrero`) para su HUD; nada de eso se guarda en el perfil.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local HabilidadTipos = require(ReplicatedStorage.Configs.HabilidadTipos)
local GuerreroConfig = require(ReplicatedStorage.Configs.GuerreroConfig)
local ItemCatalog = require(ReplicatedStorage.Configs.ItemCatalog)
local Geometria = require(ReplicatedStorage.Modules.Geometria)
local ReglasBardo = require(ReplicatedStorage.Modules.ReglasBardo)
local ReglasGuerrero = require(ReplicatedStorage.Modules.ReglasGuerrero)
local CombatManager = require(script.Parent.CombatManager)
local Desplazamiento = require(script.Parent.Desplazamiento)
local DataManager = require(script.Parent.Parent.DataManager)
local GrupoManager = require(script.Parent.Parent.GrupoManager)

type Combatiente = CombatManager.Combatiente
type Habilidad = HabilidadTipos.Habilidad
type Efecto = HabilidadTipos.Efecto

local B = GuerreroConfig.Balance
local CLASE = GuerreroConfig.ClaseId
local ALTURA_PARTY = 8

local GuerreroManager = {}
local iniciado = false

local function ahora(): number
	return CombatManager.Ahora()
end

local function debil(): any
	return setmetatable({}, { __mode = "k" })
end

------------------------------------------------------------------------
-- Estado por Guerrero (en sesión)
------------------------------------------------------------------------

type Estado = {
	Furia: number,
	Ganado: { { T: number, N: number } }, -- ganancias del último segundo
	UltimoGolpe: number,
	Combos: number,
	CombosHasta: number,
}
local estados: { [Combatiente]: Estado } = debil()

local frenesi: { [Combatiente]: number } = debil()
local desatada: { [Combatiente]: number } = debil()
local duelista: { [Combatiente]: number } = debil()
local avatares: { [Combatiente]: number } = debil()
local legados: { [Combatiente]: number } = debil()
local juramentos: { [Combatiente]: number } = debil()
type Marca = { Fuente: Combatiente, Hasta: number }
local marcas: { [Combatiente]: Marca } = debil()
local destinos: { [Combatiente]: CFrame } = debil()

local function activo(tabla: { [Combatiente]: number }, c: Combatiente): boolean
	local h = tabla[c]
	return h ~= nil and h > ahora()
end

local function esGuerrero(c: Combatiente): boolean
	local p = c.Player
	local datos = p and DataManager.GetData(p)
	return datos ~= nil and datos.Clase == CLASE
end

local function estadoDe(c: Combatiente): Estado
	local e = estados[c]
	if not e then
		e = { Furia = 0, Ganado = {}, UltimoGolpe = 0, Combos = 0, CombosHasta = 0 }
		estados[c] = e
	end
	return e
end

local function publicar(c: Combatiente)
	local p = c.Player
	local e = estados[c]
	if p and e then
		p:SetAttribute("FuriaGuerrero", math.floor(e.Furia))
		p:SetAttribute("CombosGuerrero", if e.CombosHasta > ahora() then e.Combos else 0)
	end
end

local function generacion(c: Combatiente): number?
	local p = c.Player
	return if p then CombatManager.GeneracionClase(p) else nil
end

local function vigente(c: Combatiente, gen: number?): boolean
	if gen == nil or not CombatManager.EstaVivo(c) then
		return false
	end
	local p = c.Player
	if not p or p.Parent == nil then
		return false
	end
	return esGuerrero(c) and CombatManager.GeneracionClase(p) == gen
end

-- Tipo del arma principal equipada, leído del perfil (nunca del cliente).
local function tipoArma(c: Combatiente): string?
	local p = c.Player
	local datos = p and DataManager.GetData(p)
	local item = datos and datos.Equipamiento.ArmaPrincipal
	local def = item and ItemCatalog[item.ItemId]
	return if def then def.TipoArma else nil
end

------------------------------------------------------------------------
-- Furia y combos
------------------------------------------------------------------------

local function factorFuria(c: Combatiente): number
	local f = 1
	if activo(frenesi, c) then
		f = math.max(f, B.Frenesi.FactorFuria)
	end
	if activo(desatada, c) then
		f = math.max(f, B.FuriaDesatada.FactorFuria)
	end
	if activo(avatares, c) then
		f = math.max(f, B.Avatar.FactorFuria)
	end
	return f
end

local function ganarFuria(c: Combatiente, critico: boolean)
	local e = estadoDe(c)
	local t = ahora()
	local usado = 0
	for i = #e.Ganado, 1, -1 do
		local g = e.Ganado[i]
		if t - g.T >= 1 then
			table.remove(e.Ganado, i)
		else
			usado += g.N
		end
	end
	local cfg = B.Furia
	local nueva, gana = ReglasGuerrero.GanarFuria(
		e.Furia,
		cfg.PorGolpe,
		cfg.ExtraCritico,
		critico,
		factorFuria(c),
		usado,
		cfg.TopePorSegundo,
		cfg.Maximo
	)
	e.Furia = nueva
	e.UltimoGolpe = t
	if gana > 0 then
		table.insert(e.Ganado, { T = t, N = gana })
	end
	publicar(c)
end

-- Cobra Furia en el mismo paso (sin ceder el hilo). false si no alcanza.
local function pagarFuria(c: Combatiente, costo: number): boolean
	if costo <= 0 then
		return true
	end
	local e = estadoDe(c)
	local ok, queda = ReglasGuerrero.PagarFuria(e.Furia, costo)
	if not ok then
		return false
	end
	e.Furia = queda
	publicar(c)
	return true
end

local function combosVigentes(c: Combatiente): number
	local e = estadoDe(c)
	if e.CombosHasta <= ahora() then
		e.Combos = 0
	end
	return e.Combos
end

local function sumarCombo(c: Combatiente, objetivo: Combatiente, n: number)
	local e = estadoDe(c)
	local extra = 0
	if activo(duelista, c) then
		extra = math.max(extra, B.Duelista.ComboExtra)
	end
	if activo(legados, c) then
		extra = math.max(extra, B.Legado.ComboExtra)
	end
	local m = marcas[objetivo]
	if m and m.Fuente == c and m.Hasta > ahora() then
		extra = math.max(extra, B.DominioDuelo.ComboExtra)
	end
	e.Combos = ReglasGuerrero.SumarCombo(combosVigentes(c), n + extra, B.Combo.Maximo)
	e.CombosHasta = ahora() + B.Combo.Vence
	publicar(c)
end

-- Consume TODOS los combos en el mismo paso: dos finalizadores no gastan
-- los mismos puntos.
local function consumirCombos(c: Combatiente): number
	local n = combosVigentes(c)
	local e = estadoDe(c)
	e.Combos = 0
	e.CombosHasta = 0
	publicar(c)
	return n
end

------------------------------------------------------------------------
-- Golpes
------------------------------------------------------------------------

local function danio(base: number, factor: number, mult: number?): Efecto
	local m = mult or 1
	return { Tipo = "Danio", Escuela = "Fisico", Base = base * m, Escala = "Ataque", Factor = factor * m } :: Efecto
end

local function hemorragia(): Efecto
	local h = B.Hemorragia
	return {
		Tipo = "DanioTiempo",
		Escuela = "Fisico",
		Base = h.Base,
		Escala = "Ataque",
		Factor = h.Factor,
		Duracion = h.Duracion,
		Intervalo = h.Intervalo,
		Veneno = h.Nombre,
		MaxStacks = h.MaxDosis,
	} :: Efecto
end

local function golpear(c: Combatiente, o: Combatiente, efectos: { Efecto }, hab: Habilidad): boolean
	if not CombatManager.PuedeImpactar(c, o) then
		return false
	end
	CombatManager.AgresionPvP(c, o)
	for _, e in efectos do
		CombatManager.AplicarEfecto(c, o, e, hab.Id, hab)
	end
	return true
end

-- Dosis de hemorragia (con la extra del Legado), por el motor: el tope de 5
-- por fuente lo hace la regla de dosis del motor.
local function sangrar(c: Combatiente, o: Combatiente, dosis: number, hab: Habilidad)
	local n = dosis + (if activo(legados, c) then B.Legado.DosisExtra else 0)
	for _ = 1, n do
		golpear(c, o, { hemorragia() }, hab)
	end
end

local paramsVision = RaycastParams.new()
paramsVision.FilterType = Enum.RaycastFilterType.Exclude
paramsVision.RespectCanCollide = true

local function primeraPared(desde: Vector3, hacia: Vector3, excluir: { Instance }): RaycastResult?
	local lista = table.clone(excluir)
	for _, nombre in { "ZonasCombate", "EfectosElementales" } do
		local carpeta = Workspace:FindFirstChild(nombre)
		if carpeta then
			table.insert(lista, carpeta)
		end
	end
	local dir = hacia - desde
	for _ = 1, 8 do
		paramsVision.FilterDescendantsInstances = lista
		local r = Workspace:Raycast(desde, dir, paramsVision)
		if not r then
			return nil
		end
		local modelo = r.Instance:FindFirstAncestorOfClass("Model")
		if not (modelo and modelo:FindFirstChildOfClass("Humanoid")) then
			return r
		end
		table.insert(lista, modelo)
	end
	return nil
end

local function visible(desde: Vector3, hacia: Vector3): boolean
	return primeraPared(desde, hacia, {}) == nil
end

local function enemigosCerca(c: Combatiente, centro: Vector3, radio: number, maximo: number): { Combatiente }
	local lista: { Combatiente } = {}
	local ojo = centro + Vector3.new(0, 1.5, 0)
	for _, o in CombatManager.EnemigosEnRadio(c, centro, radio) do
		if CombatManager.PuedeImpactar(c, o) and visible(ojo, o.Raiz.Position) then
			table.insert(lista, o)
		end
	end
	table.sort(lista, function(a, b)
		return (a.Raiz.Position - centro).Magnitude < (b.Raiz.Position - centro).Magnitude
	end)
	local salida: { Combatiente } = {}
	for i = 1, math.min(#lista, maximo) do
		salida[i] = lista[i]
	end
	return salida
end

local function partyEn(c: Combatiente, centro: Vector3, radio: number): { Combatiente }
	local p = c.Player
	if not p then
		return {}
	end
	local miembros: { [Player]: boolean } = { [p] = true }
	for _, m in GrupoManager.MiembrosDe(p) do
		miembros[m] = true
	end
	local candidatos: { ReglasBardo.CandidatoBuff } = {}
	local function sumar(o: Combatiente)
		local po = o.Player
		local miembro = po ~= nil and miembros[po] == true
		table.insert(candidatos, {
			Clave = o,
			EsLanzador = o == c,
			Miembro = miembro,
			Vivo = CombatManager.EstaVivo(o),
			MismaInstancia = CombatManager.MismaInstancia(c, o),
			Aliado = true,
			Distancia = (o.Raiz.Position - centro).Magnitude,
			DeltaAltura = o.Raiz.Position.Y - centro.Y,
			Visible = o == c or (miembro and visible(centro, o.Raiz.Position)),
		})
	end
	sumar(c)
	for _, o in CombatManager.AliadosEnRadio(c, centro, radio) do
		if o ~= c and not o.EsInvocacion then
			sumar(o)
		end
	end
	return ReglasBardo.Receptores(candidatos, radio, ALTURA_PARTY) :: { Combatiente }
end

local function direccionPlana(c: Combatiente, apunte: Vector3?): Vector3
	local origen = c.Raiz.Position
	if apunte then
		local d = Vector3.new(apunte.X - origen.X, 0, apunte.Z - origen.Z)
		if d.Magnitude > 0.1 then
			return d.Unit
		end
	end
	local f = c.Raiz.CFrame.LookVector
	local plano = Vector3.new(f.X, 0, f.Z)
	return if plano.Magnitude > 0.01 then plano.Unit else Vector3.new(0, 0, -1)
end

local function empujar(c: Combatiente, o: Combatiente, desde: Vector3, distancia: number)
	if not CombatManager.Desplazable(o) or CombatManager.ResultadoControl(o, "Empujar") ~= "Aplicable" then
		return
	end
	local pos = o.Raiz.Position
	local d = Vector3.new(pos.X - desde.X, 0, pos.Z - desde.Z)
	if d.Magnitude < 0.1 then
		return
	end
	local dist = distancia * CombatManager.FactorEmpuje(o)
	for _, factor in { 1, 0.6, 0.3 } do
		local punto = pos + d.Unit * dist * factor
		if primeraPared(pos, punto, { o.Modelo }) == nil then
			local cf = Desplazamiento.LugarSeguro(o, pos, punto, desde, nil)
			if cf then
				Desplazamiento.Mover(o, cf)
				return
			end
		end
	end
	local _ = c
end

------------------------------------------------------------------------
-- Manejadores
------------------------------------------------------------------------

local function puedeFuria(c: Combatiente, hab: Habilidad): string?
	local costo = B.CostoFuria[hab.Id] or 0
	if costo > 0 and estadoDe(c).Furia + 1e-9 < costo then
		return `Necesitás {costo} de Furia.`
	end
	return nil
end

-- Golpes a un objetivo con sus efectos (005, 006, 008, 009, 012, 016, 020, 023).
local function golpeSimple(c: Combatiente, hab: Habilidad, o: Combatiente?)
	if not o or not pagarFuria(c, B.CostoFuria[hab.Id] or 0) then
		return
	end
	local id = hab.Id
	if id == "GUERRERO_005" then
		golpear(c, o, { danio(B.Estocada.Base, B.Estocada.Factor) }, hab)
	elseif id == "GUERRERO_006" then
		if golpear(c, o, { danio(B.Desgarro.Base, B.Desgarro.Factor) }, hab) then
			sangrar(c, o, 1, hab)
		end
	elseif id == "GUERRERO_008" then
		local a = B.Ascendente
		golpear(c, o, { danio(a.Base, a.Factor) }, hab)
		if not CombatManager.EsJefe(o) then
			golpear(c, o, { { Tipo = "Aturdir", Duracion = a.Aturdir } :: Efecto }, hab)
		end
	elseif id == "GUERRERO_009" then
		if golpear(c, o, { danio(B.Herida.Base, B.Herida.Factor) }, hab) then
			sangrar(c, o, B.Herida.Dosis, hab)
		end
	elseif id == "GUERRERO_012" then
		local r = B.Rompearmaduras
		golpear(c, o, {
			danio(r.Base, r.Factor),
			{ Tipo = "Aura", Stat = "Defensa", Porcentaje = -r.Porcentaje, Duracion = r.Duracion } :: Efecto,
		}, hab)
	elseif id == "GUERRERO_016" then
		golpear(c, o, { danio(B.Interruptor.Base, B.Interruptor.Factor), { Tipo = "Interrumpir" } :: Efecto }, hab)
	elseif id == "GUERRERO_020" then
		golpear(c, o, { danio(B.Perforante.Base, B.Perforante.Factor) }, hab)
	elseif id == "GUERRERO_023" then
		local q = B.Quebranta
		golpear(c, o, {
			danio(q.Base, q.Factor),
			{ Tipo = "Ralentizar", Porcentaje = q.Lentitud, Duracion = q.Duracion } :: Efecto,
		}, hab)
	end
end

local function grito(c: Combatiente, hab: Habilidad)
	local g = B.Grito
	for _, o in partyEn(c, c.Raiz.Position, math.max(CombatManager.RadioDe(c, hab), 1)) do
		CombatManager.AplicarEfecto(
			c,
			o,
			{ Tipo = "Aura", Stat = "Ataque", Porcentaje = g.Porcentaje, Duracion = g.Duracion } :: Efecto,
			hab.Id,
			hab
		)
	end
end

-- Destino para quedar a `frente` studs del objetivo, por el camino seguro.
local function destinoCarga(c: Combatiente, o: Combatiente?): (CFrame?, string?)
	if not o then
		return nil, "Necesitás un enemigo seleccionado."
	end
	if CombatManager.Inmovil(c) then
		return nil, "Estás inmovilizado."
	end
	local desde = c.Raiz.Position
	local hacia = o.Raiz.Position
	local d = Vector3.new(hacia.X - desde.X, 0, hacia.Z - desde.Z)
	local largo = d.Magnitude
	if largo <= B.Paso.Frente + 0.5 then
		return CFrame.lookAt(desde, Vector3.new(hacia.X, desde.Y, hacia.Z)), nil
	end
	local paso = math.min(largo - B.Paso.Frente, B.Paso.Distancia)
	for _, factor in { 1, 0.75, 0.5 } do
		local punto = desde + d.Unit * paso * factor
		if primeraPared(desde, punto, { c.Modelo }) == nil then
			local cf = Desplazamiento.LugarSeguro(
				c,
				desde,
				punto,
				hacia,
				{ Ignorar = { o.Modelo :: Instance } } :: Desplazamiento.Opciones
			)
			if cf then
				return cf, nil
			end
		end
	end
	return nil, "No hay camino seguro hasta ahí."
end

local function puedeCarga(c: Combatiente, hab: Habilidad, o: Combatiente?): string?
	local motivo = puedeFuria(c, hab)
	if motivo then
		return motivo
	end
	local cf, m = destinoCarga(c, o)
	if cf then
		destinos[c] = cf
	end
	return m
end

local function cargar(c: Combatiente, hab: Habilidad, o: Combatiente?): boolean
	local cf: CFrame? = destinos[c]
	destinos[c] = nil
	if not cf then
		cf = destinoCarga(c, o)
	end
	if not cf or not Desplazamiento.Mover(c, cf :: CFrame) then
		CombatManager.Reembolsar(c, hab)
		CombatManager.Anunciar(c, "No hay camino seguro hasta ahí.")
		return false
	end
	return true
end

local function paso(c: Combatiente, hab: Habilidad, o: Combatiente?)
	cargar(c, hab, o)
end

local function embestida(c: Combatiente, hab: Habilidad, o: Combatiente?)
	if not o or not pagarFuria(c, B.CostoFuria[hab.Id] or 0) then
		return
	end
	if not cargar(c, hab, o) then
		return
	end
	-- El golpe al llegar, si sigue siendo válido y está al alcance.
	if (o.Raiz.Position - c.Raiz.Position).Magnitude <= B.Rango + 2 then
		golpear(c, o, { danio(B.Embestida.Base, B.Embestida.Factor) }, hab)
	end
end

local function mediaLuna(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?)
	local m = B.MediaLuna
	local origen = c.Raiz.Position
	local frente = direccionPlana(c, apunte)
	local lista: { Combatiente } = {}
	for _, o in enemigosCerca(c, origen, m.Alcance, 50) do
		if Geometria.EnCono(origen, frente, o.Raiz.Position, m.MedioAngulo, 2) then
			table.insert(lista, o)
		end
	end
	for i = 1, math.min(#lista, m.MaxObjetivos) do
		golpear(c, lista[i], { danio(m.Base, m.Factor) }, hab)
	end
end

local function remate(c: Combatiente, hab: Habilidad, o: Combatiente?)
	if not o then
		return
	end
	local n = consumirCombos(c)
	local r = B.Remate
	golpear(c, o, { danio(r.Base, r.Factor, ReglasGuerrero.MultiplicadorRemate(n, r.PorPunto)) }, hab)
	CombatManager.EmitirVisual(o.Raiz.Position, "Estado", o.Modelo, `Remate ×{n}`)
end

local function cruce(c: Combatiente, hab: Habilidad, o: Combatiente?)
	if not o then
		return
	end
	local cr = B.Cruce
	local gen = generacion(c)
	for i = 1, cr.Golpes do
		task.delay((i - 1) * 0.15, function()
			if vigente(c, gen) and tipoArma(c) == "DagaDoble" then
				golpear(c, o, { danio(cr.Base, cr.Factor) }, hab)
			end
		end)
	end
end

-- Secuencias alrededor del Guerrero (017, 019, 027): pulsos con tope de
-- objetivos y de dosis por objetivo; se cortan si cae, lo controlan o cambia
-- de clase.
local function secuencia(c: Combatiente, hab: Habilidad)
	if not pagarFuria(c, B.CostoFuria[hab.Id] or 0) then
		return
	end
	local id = hab.Id
	local cfg: any = if id == "GUERRERO_017"
		then B.Danza
		elseif id == "GUERRERO_019" then B.TormentaSangre
		else B.MilFilos
	local pulsos = cfg.Golpes or cfg.Pulsos
	local maxDosis = cfg.MaxDosis or 0
	local dosisDe: { [Combatiente]: number } = {}
	local gen = generacion(c)
	local radio = math.max(CombatManager.RadioDe(c, hab), 1)
	for i = 1, pulsos do
		task.delay((i - 1) * cfg.Intervalo, function()
			if not vigente(c, gen) or CombatManager.Controlado(c) then
				return
			end
			for _, o in enemigosCerca(c, c.Raiz.Position, radio, cfg.MaxObjetivos) do
				if golpear(c, o, { danio(cfg.Base, cfg.Factor) }, hab) and maxDosis > 0 then
					if (dosisDe[o] or 0) < maxDosis then
						dosisDe[o] = (dosisDe[o] or 0) + 1
						golpear(c, o, { hemorragia() }, hab)
					end
				end
			end
		end)
	end
end

local function remolino(c: Combatiente, hab: Habilidad)
	if not pagarFuria(c, B.CostoFuria[hab.Id] or 0) then
		return
	end
	local r = B.Remolino
	local centro = c.Raiz.Position
	for _, o in enemigosCerca(c, centro, math.max(CombatManager.RadioDe(c, hab), 1), r.MaxObjetivos) do
		if golpear(c, o, { danio(r.Base, r.Factor) }, hab) then
			empujar(c, o, centro, r.Empuje)
		end
	end
end

local function juramento(c: Combatiente, hab: Habilidad)
	local j = B.Juramento
	local hasta = ahora() + j.Duracion
	for _, o in partyEn(c, c.Raiz.Position, math.max(CombatManager.RadioDe(c, hab), 1)) do
		-- No se suma consigo mismo: dos juramentos valen como uno.
		juramentos[o] = math.max(juramentos[o] or 0, hasta)
		CombatManager.EmitirVisual(o.Raiz.Position, "Estado", o.Modelo, "Juramento de Acero")
		CombatManager.PublicarEfectos(o)
	end
end

local function estadoPropio(c: Combatiente, hab: Habilidad)
	local t = ahora()
	local id = hab.Id
	local tabla, dura, nombre
	if id == "GUERRERO_010" then
		tabla, dura, nombre = frenesi, B.Frenesi.Duracion, "Frenesí de Acero"
	elseif id == "GUERRERO_018" then
		tabla, dura, nombre = desatada, B.FuriaDesatada.Duracion, "Furia Desatada"
	elseif id == "GUERRERO_021" then
		tabla, dura, nombre = duelista, B.Duelista.Duracion, "Postura del Duelista"
	elseif id == "GUERRERO_025" then
		tabla, dura, nombre = avatares, B.Avatar.Duracion, "Avatar del Berserker"
	else
		tabla, dura, nombre = legados, B.Legado.Duracion, "Legado del Primer Guerrero"
	end
	-- Renovar no suma: vale el vencimiento más tarde.
	tabla[c] = math.max(tabla[c] or 0, t + dura)
	CombatManager.Anunciar(c, nombre)
	CombatManager.PublicarEfectos(c)
end

local function corteFin(c: Combatiente, _hab: Habilidad, o: Combatiente?)
	if not o then
		return
	end
	local cf = B.CorteFin
	local e = estadoDe(c)
	local furia = e.Furia
	if furia + 1e-9 < cf.FuriaMinima then
		return
	end
	-- Todo en el mismo paso: la Furia y los combos se gastan una sola vez.
	e.Furia = 0
	local n = consumirCombos(c)
	publicar(c)
	if not CombatManager.PuedeImpactar(c, o) then
		return
	end
	local k = (furia / B.Furia.Maximo) * ReglasGuerrero.MultiplicadorRemate(n, cf.PorPunto)
	local defensa = o.Stats.Defensa
	local bruto = (cf.Base + c.Stats.Ataque * cf.Factor) * k * c.MultiplicadorDanio
	local mitigado = bruto * (1 - defensa / (defensa + 100))
	local final = ReglasGuerrero.TopeJefe(mitigado, o.Humanoid.MaxHealth, cf.TopeJefe, CombatManager.EsJefe(o))
	CombatManager.AgresionPvP(c, o)
	CombatManager.DanioDirecto(c, o, final, "Fisico", false)
	CombatManager.EmitirVisual(o.Raiz.Position, "Accion", c.Modelo, "GUERRERO_026_Impacto", { Objetivo = o.Modelo })
end

local function marcar(c: Combatiente, _hab: Habilidad, o: Combatiente?)
	if not o then
		return
	end
	marcas[o] = { Fuente = c, Hasta = ahora() + B.DominioDuelo.Duracion }
	CombatManager.PublicarEfectos(o)
end

local function apocalipsis(c: Combatiente, hab: Habilidad)
	if not pagarFuria(c, B.CostoFuria[hab.Id] or 0) then
		return
	end
	local a = B.Apocalipsis
	local nombre = B.Hemorragia.Nombre
	for _, o in enemigosCerca(c, c.Raiz.Position, math.max(CombatManager.RadioDe(c, hab), 1), 30) do
		-- Se extraen del motor en el mismo paso: lo que quedaba, una vez.
		local extraidos = CombatManager.ConsumirVenenos(o, function(f: Combatiente): boolean
			return f == c
		end, nombre)
		if #extraidos > 0 then
			local restantes: { number } = {}
			for _, x in extraidos do
				table.insert(restantes, x.Restante)
			end
			local total = ReglasGuerrero.DanioDetonacion(restantes)
			local final = ReglasGuerrero.TopeJefe(total, o.Humanoid.MaxHealth, a.TopeJefe, CombatManager.EsJefe(o))
			if final >= 1 and CombatManager.PuedeImpactar(c, o) then
				CombatManager.AgresionPvP(c, o)
				CombatManager.DanioDirecto(c, o, final, "Fisico", false)
				CombatManager.EmitirVisual(o.Raiz.Position, "Estado", o.Modelo, `Detonación {math.floor(final)}`)
			end
		end
	end
end

------------------------------------------------------------------------
-- Reacciones del motor
------------------------------------------------------------------------

local function alGolpe(
	fuente: Combatiente,
	objetivo: Combatiente,
	hab: Habilidad?,
	resultado: CombatManager.ResultadoGolpe
)
	if not hab or not resultado.Impacto or resultado.Danio <= 0 or fuente == objetivo then
		return
	end
	if not esGuerrero(fuente) or not string.match(hab.Id, "^GUERRERO_%d+$") then
		return
	end
	ganarFuria(fuente, resultado.Critico)
	local combo = B.Combo.Ganan[hab.Id]
	if combo then
		sumarCombo(fuente, objetivo, combo)
	end
end

-- Penetración (020 y la marca del 028) y el crítico contra el marcado.
local function modificadorGolpe(fuente: Combatiente, objetivo: Combatiente, hab: Habilidad?): (number, boolean)
	if not hab or not string.match(hab.Id, "^GUERRERO_%d+$") then
		return 1, false
	end
	local jefe = CombatManager.EsJefe(objetivo)
	local pen = 0
	if hab.Id == "GUERRERO_020" then
		pen = if jefe then B.Perforante.PenetracionJefe else B.Perforante.Penetracion
	end
	local m = marcas[objetivo]
	local forzar = false
	if m and m.Fuente == fuente and m.Hasta > ahora() then
		pen = math.max(pen, if jefe then B.DominioDuelo.PenetracionJefe else B.DominioDuelo.Penetracion)
		forzar = math.random() < B.DominioDuelo.Critico
	end
	local mult = if pen > 0 then ReglasGuerrero.MultiplicadorPenetracion(objetivo.Stats.Defensa, pen) else 1
	return mult, forzar
end

------------------------------------------------------------------------
-- Limpieza
------------------------------------------------------------------------

function GuerreroManager.Limpiar(player: Player)
	local c = CombatManager.DeJugador(player)
	if c then
		for _, tabla in { estados, frenesi, desatada, duelista, avatares, legados, destinos } :: { any } do
			tabla[c] = nil
		end
	end
	player:SetAttribute("FuriaGuerrero", nil)
	player:SetAttribute("CombosGuerrero", nil)
end

-- Lo de un Guerrero (para la QA): Furia y combos.
function GuerreroManager.Estado(c: Combatiente): (number, number)
	local e = estados[c]
	if not e then
		return 0, 0
	end
	return e.Furia, combosVigentes(c)
end

-- Fija la Furia (solo pruebas de Studio).
function GuerreroManager.FijarFuria(c: Combatiente, valor: number)
	if RunService:IsStudio() and valor == valor then
		estadoDe(c).Furia = math.clamp(valor, 0, B.Furia.Maximo)
		publicar(c)
	end
end

------------------------------------------------------------------------
-- Init
------------------------------------------------------------------------

function GuerreroManager.Init()
	assert(not iniciado, "GuerreroManager.Init() se llamó dos veces")
	iniciado = true

	local conFuria = function(fn: (Combatiente, Habilidad, Combatiente?) -> ()): CombatManager.Especial
		return {
			Puede = function(c, hab)
				return puedeFuria(c, hab)
			end,
			Hacer = function(c, hab, o)
				fn(c, hab, o)
			end,
		}
	end
	CombatManager.RegistrarEspecial("GU_Grito", {
		Hacer = function(c, hab)
			grito(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("GU_Golpe", conFuria(golpeSimple))
	CombatManager.RegistrarEspecial("GU_Paso", {
		Puede = function(c, hab, o)
			return puedeCarga(c, hab, o)
		end,
		Hacer = function(c, hab, o)
			paso(c, hab, o)
		end,
	})
	CombatManager.RegistrarEspecial("GU_Embestida", {
		Puede = function(c, hab, o)
			return puedeCarga(c, hab, o)
		end,
		Hacer = function(c, hab, o)
			embestida(c, hab, o)
		end,
	})
	CombatManager.RegistrarEspecial("GU_MediaLuna", {
		Hacer = function(c, hab, o, apunte)
			mediaLuna(c, hab, o, apunte)
		end,
	})
	CombatManager.RegistrarEspecial("GU_Remate", {
		Puede = function(c)
			if combosVigentes(c) <= 0 then
				return "Necesitás combos para el remate."
			end
			return nil
		end,
		Hacer = function(c, hab, o)
			remate(c, hab, o)
		end,
	})
	CombatManager.RegistrarEspecial("GU_Cruce", {
		Puede = function(c)
			if tipoArma(c) ~= "DagaDoble" then
				return "Necesitás las Dagas Gemelas."
			end
			return nil
		end,
		Hacer = function(c, hab, o)
			cruce(c, hab, o)
		end,
	})
	CombatManager.RegistrarEspecial(
		"GU_Secuencia",
		conFuria(function(c, hab)
			secuencia(c, hab)
		end)
	)
	CombatManager.RegistrarEspecial(
		"GU_Remolino",
		conFuria(function(c, hab)
			remolino(c, hab)
		end)
	)
	CombatManager.RegistrarEspecial("GU_Estado", {
		Hacer = function(c, hab)
			estadoPropio(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("GU_Juramento", {
		Hacer = function(c, hab)
			juramento(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("GU_CorteFin", {
		Puede = function(c)
			if estadoDe(c).Furia + 1e-9 < B.CorteFin.FuriaMinima then
				return `Necesitás {B.CorteFin.FuriaMinima} de Furia.`
			end
			return nil
		end,
		Hacer = function(c, hab, o)
			corteFin(c, hab, o)
		end,
	})
	CombatManager.RegistrarEspecial("GU_Marca", {
		Hacer = function(c, hab, o)
			marcar(c, hab, o)
		end,
	})
	CombatManager.RegistrarEspecial(
		"GU_Apocalipsis",
		conFuria(function(c, hab)
			apocalipsis(c, hab)
		end)
	)

	CombatManager.RegistrarModificadorGolpe(modificadorGolpe)
	CombatManager.RegistrarModificadores({
		-- Daño físico: el mayor de los estados propios (no se multiplican
		-- entre sí) y, aparte, el Juramento de la Party.
		Infligido = function(fuente: Combatiente, _o: Combatiente, escuela: any): number
			if escuela ~= "Fisico" then
				return 1
			end
			local f = 1
			if activo(desatada, fuente) then
				f = math.max(f, B.FuriaDesatada.FactorDanio)
			end
			if activo(avatares, fuente) then
				f = math.max(f, B.Avatar.FactorDanio)
			end
			if activo(legados, fuente) then
				f = math.max(f, B.Legado.FactorDanio)
			end
			if activo(juramentos, fuente) then
				f *= B.Juramento.FactorDanio
			end
			return f
		end,
		Critico = function(fuente: Combatiente, escuela: any): number
			if escuela ~= "Fisico" then
				return 0
			end
			local x = 0
			if activo(duelista, fuente) then
				x = math.max(x, B.Duelista.Critico)
			end
			if activo(legados, fuente) then
				x = math.max(x, B.Legado.Critico)
			end
			return x
		end,
		-- Velocidad de ataque: la mayor de las fuentes, nunca multiplicadas.
		Cadencia = function(c: Combatiente, hab: Habilidad): number
			if not string.match(hab.Id, "^GUERRERO_%d+$") then
				return 1
			end
			local factor = 1
			if activo(frenesi, c) then
				factor = math.min(factor, B.Frenesi.FactorAtaque)
			end
			if activo(desatada, c) then
				factor = math.min(factor, B.FuriaDesatada.FactorAtaque)
			end
			if activo(avatares, c) then
				factor = math.min(factor, B.Avatar.FactorAtaque)
			end
			if tipoArma(c) == "DagaDoble" then
				factor = math.min(factor, B.DobleArma.FactorAtaque)
			end
			return 1 / factor
		end,
		ResisteInterrupcion = function(c: Combatiente): number
			if activo(avatares, c) then
				return B.Avatar.ResisteInterrupcion
			end
			if activo(legados, c) then
				return B.Legado.ResisteInterrupcion
			end
			return 0
		end,
		Efectos = function(c: Combatiente): { { Nombre: string, Hasta: number, Bueno: boolean } }
			local salida = {}
			local t = ahora()
			local function sumar(tabla: { [Combatiente]: number }, nombre: string)
				local h = tabla[c]
				if h and h > t then
					table.insert(salida, { Nombre = nombre, Hasta = h, Bueno = true })
				end
			end
			sumar(frenesi, "Frenesí de Acero")
			sumar(desatada, "Furia Desatada")
			sumar(duelista, "Duelista Perfecto")
			sumar(avatares, "Avatar del Berserker")
			sumar(legados, "Legado del Guerrero")
			sumar(juramentos, "Juramento de Acero")
			local m = marcas[c]
			if m and m.Hasta > t then
				table.insert(salida, { Nombre = "Dominio del Duelo", Hasta = m.Hasta, Bueno = false })
			end
			return salida
		end,
	})

	CombatManager.GolpeResuelto:Connect(alGolpe)

	-- Decaimiento de la Furia fuera de combate y vencimiento de combos.
	local acumulado = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acumulado += dt
		if acumulado < 0.25 then
			return
		end
		local transcurrido = acumulado
		acumulado = 0
		local t = ahora()
		for c, e in estados do
			local cambio = false
			if e.Furia > 0 and t - e.UltimoGolpe >= B.Furia.DecaeTras then
				local p = c.Player
				if not (p and CombatManager.EnCombate(p)) then
					e.Furia = ReglasGuerrero.Decaer(e.Furia, B.Furia.DecaePorSegundo, transcurrido)
					cambio = true
				end
			end
			if e.Combos > 0 and e.CombosHasta <= t then
				e.Combos = 0
				cambio = true
			end
			if cambio then
				publicar(c)
			end
		end
	end)

	CombatManager.RegistrarCambioClase(function(player: Player)
		GuerreroManager.Limpiar(player)
	end)
	CombatManager.Murio:Connect(function(c: Combatiente)
		local player = c.Player
		if player then
			GuerreroManager.Limpiar(player)
		end
		marcas[c] = nil
		juramentos[c] = nil
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		GuerreroManager.Limpiar(player)
	end)
end

return GuerreroManager
