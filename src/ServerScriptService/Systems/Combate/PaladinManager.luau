--!strict
-- PaladinManager: las mecánicas del Paladín (docs/paladin.md). Todo pasa por
-- la tubería común de CombatManager; acá no se toca la vida a mano salvo la
-- resurrección (que hace Resurrecciones sobre un personaje NUEVO y vivo).
--
-- Enganches con el motor (uno de cada uno, sin contadores rivales):
--   * Recibido  → reducciones del Paladín (suma por habilidad distinta, tope).
--   * Bloqueo   → bloqueo físico con escudo equipado (leído del perfil).
--   * Absorber  → escudos del Paladín (escuela, prioridad, topes). Van después
--                 de los escudos por escuela del Bardo y antes del escudo común
--                 (DarEscudo): cada uno absorbe lo que dejó el anterior.
--   * VidaMaxima, Efectos (marco del objetivo).
--   * RegistrarRedireccion → vínculos (003, 011, 014, 019, 028).
--   * RegistrarPrevencionMuerte → Corazón de Mártir (022) y Cúpula (027),
--                 después de las del Asesino y el Arquero (orden de registro).
--   * ImpactoResuelto → Cargas de Fe (solo golpes hostiles reales).
-- Todo el estado de efectos es por combatiente (claves débiles): un personaje
-- nuevo empieza limpio. La Fe es por jugador y se reinicia al morir, cambiar
-- de clase o salir; nunca toca recargas.
--
-- Estado (19/12): cerrado técnicamente. Las 30 habilidades corrieron en el
-- motor de Roblox con las suites de tools/qa-studio (1 y 5 jugadores) además
-- del banco puro (tests/paladin-servidor.spec.luau); falta lo que mira una
-- persona (interfaz, mando, efectos, persistencia). docs/qa-paladin-studio.md.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HabilidadTipos = require(ReplicatedStorage.Configs.HabilidadTipos)
local ItemCatalog = require(ReplicatedStorage.Configs.ItemCatalog)
local PaladinConfig = require(ReplicatedStorage.Configs.PaladinConfig)
local PaladinBalanceConfig = require(ReplicatedStorage.Configs.PaladinBalanceConfig)
local ReglasBardo = require(ReplicatedStorage.Modules.ReglasBardo)
local ReglasPaladin = require(ReplicatedStorage.Modules.ReglasPaladin)
local ReglasResurreccion = require(ReplicatedStorage.Modules.ReglasResurreccion)
local NetworkBridge = require(ReplicatedStorage.Modules.NetworkBridge)
local CombatManager = require(script.Parent.CombatManager)
local ZonasCombate = require(script.Parent.ZonasCombate)
local Desplazamiento = require(script.Parent.Desplazamiento)
local Resurrecciones = require(script.Parent.Resurrecciones)
local DataManager = require(script.Parent.Parent.DataManager)
local GrupoManager = require(script.Parent.Parent.GrupoManager)
local BandoManager = require(script.Parent.Parent.BandoManager)

type Combatiente = CombatManager.Combatiente
type Habilidad = HabilidadTipos.Habilidad
type Ficha = PaladinBalanceConfig.Ficha
type EscudoCfg = PaladinBalanceConfig.Escudo

local B = PaladinConfig.Balance
local CLASE = PaladinConfig.ClaseId
local PREFIJO_CONSUMIBLE = "Buff_"
local DORADO = Color3.fromRGB(255, 210, 90)

local PaladinManager = {}
local iniciado = false

-- Estado por combatiente (claves débiles).
local function debil<T>(): { [Combatiente]: T }
	return setmetatable({}, { __mode = "k" }) :: any
end
local escudos = debil() :: { [Combatiente]: { ReglasPaladin.Escudo } }
local reducciones = debil() :: { [Combatiente]: { ReglasPaladin.Reduccion } }
local bloqueos = debil() :: { [Combatiente]: { [string]: { Probabilidad: number, Eficiencia: number, Hasta: number } } }
local protecciones = debil() :: { [Combatiente]: { ReglasPaladin.Proteccion } }
local vidaExtra = debil() :: { [Combatiente]: { [string]: { Valor: number, Hasta: number } } }
local ampRecibido = debil() :: { [Combatiente]: { Valor: number, Hasta: number } }
local ampLanzador = debil() :: { [Combatiente]: { Valor: number, Hasta: number } }
local guardias = debil() :: { [Combatiente]: { Umbral: number, Reduccion: number, Hasta: number } }
local avatares = debil() :: { [Combatiente]: { Hasta: number, Luz: Highlight? } }
local reservas =
	debil() :: { [Combatiente]: { Id: string, Lista: { { Caida: ReglasResurreccion.Caida, Token: string } } } }

-- Vínculos de redirección (guardián → protegido) y cúpulas.
local vinculos: { ReglasPaladin.Vinculo } = {}
type Cupula = {
	Fuente: Combatiente,
	Zona: ZonasCombate.Zona,
	Centro: Vector3,
	Radio: number,
	Hasta: number,
	VidaPost: number,
	Usados: { [Combatiente]: boolean },
	Salvados: number,
	Max: number,
}
local cupulas: { Cupula } = {}
local zonasDe: { [Player]: { ZonasCombate.Zona } } = {}

-- Fe por jugador (volátil: no se guarda).
local fe: { [Player]: ReglasPaladin.EstadoFe } = {}

local contadorEscudos = 0

------------------------------------------------------------------------
-- Utilidades
------------------------------------------------------------------------

local function ahora(): number
	return CombatManager.Ahora()
end

local function fichaDe(hab: Habilidad): Ficha
	return B.Fichas[hab.Id]
end

local function esPaladin(c: Combatiente?): boolean
	local p = c and c.Player
	local datos = p and DataManager.GetData(p)
	return datos ~= nil and datos.Clase == CLASE
end

local function avisar(player: Player?, texto: string)
	if player then
		NetworkBridge.Server.FireClient("Notificacion", player, texto, "Error")
	end
end

local function feDe(player: Player): ReglasPaladin.EstadoFe
	local e = fe[player]
	if not e then
		e = ReglasPaladin.NuevaFe()
		fe[player] = e
	end
	return e
end

local function publicarFe(player: Player)
	player:SetAttribute("FeCargas", feDe(player).Cargas)
end

-- ¿`o` es de la Party de `c` (o es `c`)? Sin Party, solo él mismo.
local function enParty(c: Combatiente, o: Combatiente): boolean
	if o == c then
		return true
	end
	local p, po = c.Player, o.Player
	if not p or not po then
		return false
	end
	return table.find(GrupoManager.MiembrosDe(p), po) ~= nil
end

local paramsVision = RaycastParams.new()
paramsVision.FilterType = Enum.RaycastFilterType.Exclude
paramsVision.RespectCanCollide = true

-- ¿Hay una pared (no un personaje) entre dos puntos?
local function pared(desde: Vector3, hacia: Vector3): boolean
	local lista: { Instance } = {}
	local carpeta = Workspace:FindFirstChild("ZonasCombate")
	if carpeta then
		table.insert(lista, carpeta)
	end
	for _ = 1, 8 do
		paramsVision.FilterDescendantsInstances = lista
		local r = Workspace:Raycast(desde, hacia - desde, paramsVision)
		if not r then
			return false
		end
		local m = r.Instance:FindFirstAncestorOfClass("Model")
		if not (m and m:FindFirstChildOfClass("Humanoid")) then
			return true
		end
		table.insert(lista, m)
	end
	return false
end

-- El Paladín y su Party elegible alrededor de `centro` (la regla pura de los
-- receptores, la misma que los cantos del Bardo): vivos, aliados, misma
-- instancia, en radio, a su altura y con visión. Sin filtros de clase, raza,
-- arma ni afinidad. `lanzadorEnRadio`: en una zona el Paladín también tiene
-- que estar dentro. Como mucho `max`, los más cercanos.
local function partyEn(
	c: Combatiente,
	centro: Vector3,
	radio: number,
	lanzadorEnRadio: boolean,
	max: number?
): { Combatiente }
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
			Visible = o == c or (miembro and not pared(centro, o.Raiz.Position)),
		})
	end
	sumar(c)
	for _, o in CombatManager.AliadosEnRadio(c, centro, radio) do
		sumar(o)
	end
	local lista = ReglasBardo.Receptores(candidatos, radio, B.AlturaParty) :: { Combatiente }
	local salida: { Combatiente } = {}
	for _, o in lista do
		if not lanzadorEnRadio or o ~= c or (c.Raiz.Position - centro).Magnitude <= radio then
			table.insert(salida, o)
		end
	end
	table.sort(salida, function(a, b)
		return (a.Raiz.Position - centro).Magnitude < (b.Raiz.Position - centro).Magnitude
	end)
	if max and #salida > max then
		-- El Paladín (si está) siempre entra.
		local recorte: { Combatiente } = {}
		for _, o in salida do
			if o == c then
				table.insert(recorte, o)
			end
		end
		for _, o in salida do
			if #recorte >= max then
				break
			end
			if o ~= c then
				table.insert(recorte, o)
			end
		end
		return recorte
	end
	return salida
end

-- ¿Tiene equipado un escudo físico en la mano secundaria? (del perfil)
local function tieneEscudo(c: Combatiente): boolean
	local p = c.Player
	local datos = p and DataManager.GetData(p)
	local item = datos and datos.Equipamiento.ArmaSecundaria
	local def = item and ItemCatalog[item.ItemId]
	return def ~= nil and def.TipoArma == B.TipoEscudo
end

-- Objetivo aliado válido para una habilidad de un solo destinatario.
local function aliadoValido(c: Combatiente, hab: Habilidad, o: Combatiente?): string?
	if not o or not CombatManager.EstaVivo(o) then
		return "Ese aliado no está vivo."
	end
	local e = PaladinConfig.Entradas[hab.Id]
	if e.SoloAliado and o == c then
		return "Elegí a un aliado de tu Party (no a vos mismo)."
	end
	if o ~= c and not CombatManager.MismaInstancia(c, o) then
		return "Ese aliado está en otra instancia."
	end
	if e.SoloAliado and not enParty(c, o) then
		return "Solo podés proteger así a alguien de tu Party."
	end
	return nil
end

-- ¿Alcanza la Fe? (Puede: sin tocarla)
local function feSuficiente(c: Combatiente, hab: Habilidad): string?
	local p = c.Player
	local f = fichaDe(hab)
	if f.Fe <= 0 then
		return nil
	end
	if not p or feDe(p).Cargas < f.Fe then
		return `Necesitás {f.Fe} Carga{if f.Fe == 1 then "" else "s"} de Fe.`
	end
	return nil
end

-- Cobra la Fe (atómico, sin ceder el hilo). (ok, cargas extra usadas).
local function pagarFe(c: Combatiente, hab: Habilidad): (boolean, number)
	local p = c.Player
	if not p then
		return false, 0
	end
	local f = fichaDe(hab)
	local ok, extra = ReglasPaladin.ConsumirFe(feDe(p), f.Fe, f.FeAmp)
	publicarFe(p)
	return ok, extra
end

-- Devuelve Fe cobrada (cuando la habilidad no pudo hacer nada).
local function devolverFe(c: Combatiente, cantidad: number)
	local p = c.Player
	if p then
		local e = feDe(p)
		e.Cargas = math.clamp(e.Cargas + math.max(0, math.floor(cantidad)), 0, B.MaxFe)
		publicarFe(p)
	end
end

------------------------------------------------------------------------
-- Escudos, reducciones, vida máxima
------------------------------------------------------------------------

local function ampDe(lista: { [Combatiente]: { Valor: number, Hasta: number } }, c: Combatiente): number
	local a = lista[c]
	return if a and a.Hasta > ahora() then a.Valor else 0
end

-- Escudo del Paladín sobre `o`. La amplificación (Fe, Avatar del lanzador,
-- Legado del receptor) se aplica UNA vez al crear el escudo (nunca se
-- propaga ni se vuelve a aplicar sobre otro escudo).
local function darEscudo(c: Combatiente, o: Combatiente, skill: string, e: EscudoCfg, ampFe: number)
	local amp = math.min(ampFe + ampDe(ampLanzador, c) + ampDe(ampRecibido, o), 1)
	local cap = ReglasPaladin.CapacidadEscudo(e.Base, e.Factor, c.Stats.Poder, e.Max, amp)
	if cap <= 0 or not CombatManager.EstaVivo(o) then
		return
	end
	contadorEscudos += 1
	local lista = escudos[o] or {}
	escudos[o] = lista
	ReglasPaladin.AgregarEscudo(lista, {
		Id = contadorEscudos,
		Fuente = c,
		Skill = skill,
		Escuela = e.Escuela,
		Capacidad = cap,
		Restante = cap,
		Hasta = ahora() + e.Duracion,
		Prioridad = e.Prioridad,
	}, o.Humanoid.MaxHealth, ahora())
	CombatManager.PublicarEfectos(o)
end

local function darReduccion(o: Combatiente, skill: string, valor: number, duracion: number)
	local lista = reducciones[o] or {}
	reducciones[o] = lista
	for i = #lista, 1, -1 do
		if lista[i].Skill == skill or lista[i].Hasta <= ahora() then
			table.remove(lista, i)
		end
	end
	table.insert(lista, { Skill = skill, Valor = valor, Hasta = ahora() + duracion })
	CombatManager.PublicarEfectos(o)
end

local function recalcular(o: Combatiente)
	local p = o.Player
	if p then
		CombatManager.RecalcularJugador(p)
	end
end

-- Vida máxima temporal: con la regla del motor (se conserva el PORCENTAJE de
-- vida al sumarla y al quitarla; tope global ×1,5; nunca permanente).
local function darVidaMax(o: Combatiente, skill: string, valor: number, duracion: number)
	local mapa = vidaExtra[o] or {}
	vidaExtra[o] = mapa
	mapa[skill] = { Valor = valor, Hasta = ahora() + duracion }
	recalcular(o)
	task.delay(duracion + 0.05, function()
		local m = vidaExtra[o]
		if m and m[skill] and m[skill].Hasta <= ahora() then
			m[skill] = nil
			if CombatManager.EstaVivo(o) then
				recalcular(o)
			end
		end
	end)
end

------------------------------------------------------------------------
-- Enganches con el motor
------------------------------------------------------------------------

local function factorRecibido(o: Combatiente): number
	local propias, g = reducciones[o], guardias[o]
	if not propias and not g then
		return 1
	end
	local t = ahora()
	local lista: { ReglasPaladin.Reduccion } = if propias then table.clone(propias) else {}
	if g and g.Hasta > t and o.Humanoid.Health <= o.Humanoid.MaxHealth * g.Umbral then
		table.insert(lista, { Skill = "PALADIN_023", Valor = g.Reduccion, Hasta = g.Hasta })
	end
	if #lista == 0 then
		return 1
	end
	return ReglasPaladin.FactorRecibido(lista, t)
end

local function bloquear(o: Combatiente, _fuente: Combatiente, escuela: string, cantidad: number): number
	if escuela ~= "Fisico" then
		return 0
	end
	local mapa = bloqueos[o]
	if not mapa then
		return 0
	end
	local t = ahora()
	local prob, ef = 0, 0
	for _, b in mapa do
		if b.Hasta > t then
			prob += b.Probabilidad
			ef = math.max(ef, b.Eficiencia)
		end
	end
	if prob <= 0 or not tieneEscudo(o) then
		return 0
	end
	return ReglasPaladin.Bloquear(prob, ef, math.random(), cantidad)
end

local function absorber(o: Combatiente, escuela: string, cantidad: number): number
	local lista = escudos[o]
	if not lista or #lista == 0 then
		return 0
	end
	local a = ReglasPaladin.Absorber(lista, escuela, cantidad, ahora())
	if a > 0 then
		CombatManager.PublicarEfectos(o)
	end
	return a
end

local function vidaMaxima(o: Combatiente): number
	local mapa = vidaExtra[o]
	if not mapa then
		return 1
	end
	local t, suma = ahora(), 0
	for _, v in mapa do
		if v.Hasta > t then
			suma += v.Valor
		end
	end
	return 1 + math.min(suma, 0.5)
end

-- Redirección: el vínculo que actúa sobre este golpe (uno solo).
local function redirigir(
	fuente: Combatiente,
	objetivo: Combatiente,
	cantidad: number,
	_escuela: string
): (Combatiente?, number)
	if #vinculos == 0 then
		return nil, 0
	end
	local t = ahora()
	local propios: { ReglasPaladin.Vinculo } = {}
	for i = #vinculos, 1, -1 do
		local v = vinculos[i]
		if v.Hasta <= t or v.Restante <= 0 then
			table.remove(vinculos, i)
		elseif v.Protegido == objetivo then
			table.insert(propios, v)
		end
	end
	if #propios == 0 then
		return nil, 0
	end
	local v = ReglasPaladin.Elegir(propios, cantidad, t, function(w: ReglasPaladin.Vinculo): boolean
		local g = w.Guardian :: Combatiente
		return g ~= fuente
			and CombatManager.EstaVivo(g)
			and CombatManager.PuedeAtacarA(fuente, g)
			and esPaladin(g)
			and CombatManager.MismaInstancia(g, objetivo)
			and (g.Raiz.Position - objetivo.Raiz.Position).Magnitude <= (w :: any).Alcance
			and enParty(g, objetivo)
	end)
	if not v then
		return nil, 0
	end
	local parte = ReglasPaladin.Repartir(cantidad, v)
	if parte <= 0 then
		return nil, 0
	end
	ReglasPaladin.Gastar(v, parte)
	return v.Guardian :: Combatiente, parte
end

local function prevenir(o: Combatiente, fuente: Combatiente?, _final: number): number?
	local inevitable = fuente ~= nil and fuente.Modelo:GetAttribute(B.AtributoInevitable) == true
	local t = ahora()
	local lista = protecciones[o]
	if lista then
		local vida = ReglasPaladin.Prevenir(lista, o.Humanoid.MaxHealth, inevitable, t)
		if vida then
			CombatManager.Anunciar(o, "¡Salvado!")
			CombatManager.PublicarEfectos(o)
			return vida
		end
	end
	if inevitable then
		return nil
	end
	-- Cúpula de Salvación: una vez por persona y por cúpula.
	for i = #cupulas, 1, -1 do
		local cu = cupulas[i]
		if cu.Hasta <= t or cu.Zona.Hasta <= t or not CombatManager.EstaVivo(cu.Fuente) then
			table.remove(cupulas, i)
			continue
		end
		if
			not cu.Usados[o]
			and cu.Salvados < cu.Max
			and (o.Raiz.Position - cu.Centro).Magnitude <= cu.Radio
			and CombatManager.MismaInstancia(cu.Fuente, o)
			and enParty(cu.Fuente, o)
		then
			cu.Usados[o] = true
			cu.Salvados += 1
			CombatManager.Anunciar(o, "¡Salvado!")
			return math.max(1, math.floor(o.Humanoid.MaxHealth * cu.VidaPost))
		end
	end
	return nil
end

-- Fe: solo golpes hostiles reales al Paladín (vida sacada, bloqueo o parry).
local function alImpacto(imp: CombatManager.Impacto)
	local o = imp.Objetivo
	local p = o.Player
	if not p or not esPaladin(o) then
		return
	end
	local f = imp.Fuente
	local hostil = f ~= nil and f ~= o and (f.Player == nil or f.Player ~= p) and CombatManager.PuedeAtacarA(f, o)
	if
		ReglasPaladin.GanarFe(feDe(p), {
			Id = imp.Id,
			Original = imp.Original,
			Hostil = hostil,
			AHp = imp.AHp,
			Bloqueado = imp.Bloqueado,
			Absorbido = imp.Absorbido,
			Parry = imp.Parry,
		}, ahora())
	then
		publicarFe(p)
	end
end

------------------------------------------------------------------------
-- Manejadores
------------------------------------------------------------------------

local function puedeGuardia(c: Combatiente, hab: Habilidad): string?
	if not tieneEscudo(c) then
		return "Necesitás un escudo equipado en la mano secundaria."
	end
	return feSuficiente(c, hab)
end

local function guardia(c: Combatiente, hab: Habilidad)
	-- Sin escudo al momento de aplicar (lo desequipó): no se gasta nada.
	if not tieneEscudo(c) then
		CombatManager.Reembolsar(c, hab)
		avisar(c.Player, "Necesitás un escudo equipado en la mano secundaria.")
		return
	end
	if not pagarFe(c, hab) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local bl = f.Bloqueo :: { Probabilidad: number, Eficiencia: number }
	local mapa = bloqueos[c] or {}
	bloqueos[c] = mapa
	mapa[hab.Id] = { Probabilidad = bl.Probabilidad, Eficiencia = bl.Eficiencia, Hasta = ahora() + (f.Duracion or 6) }
	CombatManager.PublicarEfectos(c)
end

local function puedeAliado(c: Combatiente, hab: Habilidad, objetivo: Combatiente?): string?
	return aliadoValido(c, hab, objetivo or c) or feSuficiente(c, hab)
end

local function escudo(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	local o = objetivo or c
	if aliadoValido(c, hab, o) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local ok, extra = pagarFe(c, hab)
	if not ok then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local esc = f.Escudo
	if esc then
		darEscudo(c, o, hab.Id, esc, extra * f.FeAmpPor)
	end
end

local function crearVinculo(c: Combatiente, o: Combatiente, hab: Habilidad)
	local r = fichaDe(hab).Redireccion :: any
	local vidaG = c.Humanoid.MaxHealth
	for i = #vinculos, 1, -1 do
		local v = vinculos[i]
		if v.Guardian == c and v.Protegido == o and v.Skill == hab.Id then
			table.remove(vinculos, i)
		end
	end
	local v: ReglasPaladin.Vinculo = {
		Guardian = c,
		Protegido = o,
		Skill = hab.Id,
		Porcentaje = r.Porcentaje,
		Hasta = ahora() + r.Duracion,
		Restante = vidaG * r.Presupuesto,
		MaxPorEvento = if r.MaxPorEvento then vidaG * r.MaxPorEvento else nil,
		Unica = r.Unica,
		Umbral = if r.Umbral then o.Humanoid.MaxHealth * r.Umbral else nil,
	}
	(v :: any).Alcance = r.Alcance
	table.insert(vinculos, v)
	CombatManager.PublicarEfectos(o)
end

local function puedeRedireccion(c: Combatiente, hab: Habilidad, objetivo: Combatiente?): string?
	local r = fichaDe(hab).Redireccion :: any
	if r.Grupal then
		return feSuficiente(c, hab)
	end
	return puedeAliado(c, hab, objetivo)
end

local function redireccion(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	local f = fichaDe(hab)
	local r = f.Redireccion :: any
	local destinos: { Combatiente } = {}
	if r.Grupal then
		for _, o in partyEn(c, c.Raiz.Position, f.Radio or 25, false, f.MaxObjetivos) do
			if o ~= c then
				table.insert(destinos, o)
			end
		end
		if #destinos == 0 then
			CombatManager.Reembolsar(c, hab)
			avisar(c.Player, "No hay nadie de tu Party cerca para proteger.")
			return
		end
	else
		if aliadoValido(c, hab, objetivo) or not objetivo then
			CombatManager.Reembolsar(c, hab)
			return
		end
		destinos = { objetivo }
	end
	local ok = pagarFe(c, hab)
	if not ok then
		CombatManager.Reembolsar(c, hab)
		return
	end
	for _, o in destinos do
		crearVinculo(c, o, hab)
	end
end

local function vidaMax(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	local o = objetivo or c
	if aliadoValido(c, hab, o) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	if not pagarFe(c, hab) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	darVidaMax(o, hab.Id, f.VidaMax or 0, f.Duracion or 10)
end

local function curacion(c: Combatiente, o: Combatiente, cura: { Base: number, Factor: number }, amp: number)
	local cantidad = (cura.Base + cura.Factor * c.Stats.Poder) * (1 + math.clamp(amp, 0, 1))
	CombatManager.Curar(c, o, cantidad)
end

local function cura(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	local o = objetivo or c
	if aliadoValido(c, hab, o) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local ok, extra = pagarFe(c, hab)
	if not ok then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	curacion(c, o, f.Cura :: any, extra * f.FeAmpPor)
end

local function mitigacion(c: Combatiente, hab: Habilidad)
	local ok, extra = pagarFe(c, hab)
	if not ok then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local dur = (f.Duracion or 5) + extra * f.FeAmpPor
	darReduccion(c, hab.Id, f.Reduccion or 0, dur)
	if f.Empuje then
		CombatManager.InmuneEmpuje(c, dur)
	end
end

local function limpiar(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	local o = objetivo or c
	if aliadoValido(c, hab, o) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	-- Nada que purificar: no se gasta nada (docs/paladin.md §4: si la
	-- habilidad no puede hacer nada, se devuelve).
	local ok, extra = pagarFe(c, hab)
	if not ok then
		CombatManager.Reembolsar(c, hab)
		return
	end
	if not CombatManager.PurificarUno(o, PREFIJO_CONSUMIBLE) then
		devolverFe(c, fichaDe(hab).Fe + extra)
		CombatManager.Reembolsar(c, hab)
		CombatManager.Anunciar(c, "Nada que purificar")
	end
end

-- Efectos grupales: escudo, reducción, cura, purificación (cada uno si la
-- ficha lo tiene). Los mismos valores para cualquier integrante elegible.
local function aplicarGrupo(c: Combatiente, hab: Habilidad, o: Combatiente, extra: number)
	local f = fichaDe(hab)
	if f.Limpiar == 2 then
		CombatManager.Purificar(o, PREFIJO_CONSUMIBLE)
	elseif f.Limpiar == 1 then
		CombatManager.PurificarUno(o, PREFIJO_CONSUMIBLE)
	end
	local cu = f.Cura
	if cu then
		curacion(c, o, cu, extra * f.FeAmpPor)
	end
	local esc = f.Escudo
	if esc then
		darEscudo(c, o, hab.Id, esc, extra * f.FeAmpPor)
	end
	local red = f.Reduccion
	if red then
		darReduccion(o, hab.Id, red, f.Duracion or 10)
	end
end

local function grupo(c: Combatiente, hab: Habilidad)
	local f = fichaDe(hab)
	local lista = partyEn(c, c.Raiz.Position, f.Radio or 30, false, f.MaxObjetivos)
	if #lista == 0 then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local ok, extra = pagarFe(c, hab)
	if not ok then
		CombatManager.Reembolsar(c, hab)
		return
	end
	for _, o in lista do
		if CombatManager.EstaVivo(o) then -- nadie revive con esto
			aplicarGrupo(c, hab, o, extra)
		end
	end
end

-- Centro de una zona apuntada: el punto de la mira, si no el objetivo, si
-- no el Paladín; acotado al alcance y cortado en la primera pared.
local function centroZona(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?): Vector3
	local origen = c.Raiz.Position
	local punto = apunte or (if objetivo and objetivo ~= c then objetivo.Raiz.Position else origen)
	local v = punto - origen
	local plano = Vector3.new(v.X, 0, v.Z)
	local alcance = math.max(hab.Rango, 1) + 4
	if plano.Magnitude > alcance then
		punto = origen + plano.Unit * alcance
	end
	punto = Vector3.new(punto.X, math.clamp(punto.Y, origen.Y - B.AlturaParty, origen.Y + B.AlturaParty), punto.Z)
	paramsVision.FilterDescendantsInstances = { c.Modelo }
	local r = Workspace:Raycast(origen + Vector3.new(0, 1.5, 0), punto - origen, paramsVision)
	if r then
		punto = r.Position - (punto - origen).Unit * 1.5
	end
	return ZonasCombate.AlSuelo(punto, { c.Modelo })
end

local function registrarZona(c: Combatiente, z: ZonasCombate.Zona)
	local p = c.Player
	if not p then
		return
	end
	local lista = zonasDe[p] or {}
	zonasDe[p] = lista
	for i = #lista, 1, -1 do
		if lista[i].Hasta <= ahora() then
			table.remove(lista, i)
		end
	end
	while #lista >= 2 do -- presupuesto: 2 zonas del Paladín a la vez
		local vieja = table.remove(lista, 1)
		if vieja then
			vieja.Hasta = 0
		end
	end
	table.insert(lista, z)
end

local function zona(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local f = fichaDe(hab)
	local ok = pagarFe(c, hab)
	if not ok then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local centro = centroZona(c, hab, objetivo, apunte)
	local intervalo = (f.Zona :: any).Intervalo
	local z = ZonasCombate.Crear({
		Duenio = c,
		Centro = centro,
		Radio = f.Radio or 12,
		Duracion = f.Duracion or 10,
		Intervalo = intervalo,
		Nombre = hab.Id,
		Color = DORADO,
		AlPulso = function(_enemigos, zz)
			if not esPaladin(c) then
				zz.Hasta = 0
				return
			end
			for _, o in partyEn(c, zz.Parametros.Centro, zz.Parametros.Radio, true, f.MaxObjetivos) do
				local cu = f.Cura
				if cu then
					curacion(c, o, cu, 0)
				end
				local esc = f.Escudo
				if esc then
					darEscudo(c, o, hab.Id, esc, 0)
				end
				local red = f.Reduccion
				if red then
					-- Mientras esté dentro: se renueva en cada pulso y vence al salir.
					darReduccion(o, hab.Id, red, intervalo + 0.5)
				end
			end
		end,
	})
	registrarZona(c, z)
end

local function cupula(c: Combatiente, hab: Habilidad, objetivo: Combatiente?, apunte: Vector3?)
	local f = fichaDe(hab)
	local ok = pagarFe(c, hab)
	if not ok then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local centro = centroZona(c, hab, objetivo, apunte)
	local dur = f.Duracion or 8
	local z = ZonasCombate.Crear({
		Duenio = c,
		Centro = centro,
		Radio = f.Radio or 15,
		Duracion = dur,
		Intervalo = 1,
		Nombre = hab.Id,
		Color = DORADO,
		Forma = "Cupula",
		AlPulso = function(_enemigos, zz)
			if not esPaladin(c) then
				zz.Hasta = 0
			end
		end,
	})
	registrarZona(c, z)
	table.insert(cupulas, {
		Fuente = c,
		Zona = z,
		Centro = centro,
		Radio = f.Radio or 15,
		Hasta = ahora() + dur,
		VidaPost = (f.Prevencion :: any).VidaPost,
		Usados = {},
		Salvados = 0,
		Max = f.MaxObjetivos or 8,
	})
end

local function prevencion(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	local o = objetivo or c
	if aliadoValido(c, hab, o) or (o ~= c and not enParty(c, o)) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local ok = pagarFe(c, hab)
	if not ok then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local lista = protecciones[o] or {}
	protecciones[o] = lista
	for i = #lista, 1, -1 do
		if lista[i].Skill == hab.Id and lista[i].Fuente == c then
			table.remove(lista, i)
		end
	end
	table.insert(lista, {
		Skill = hab.Id,
		Fuente = c,
		Hasta = ahora() + (f.Duracion or 15),
		VidaPost = (f.Prevencion :: any).VidaPost,
		Usada = false,
	})
	CombatManager.PublicarEfectos(o)
end

local function guardiaCaidos(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	if aliadoValido(c, hab, objetivo) or not objetivo then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local ok = pagarFe(c, hab)
	if not ok then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local g = f.Guardia :: any
	local dur = f.Duracion or 12
	guardias[objetivo] = { Umbral = g.Umbral, Reduccion = g.Reduccion, Hasta = ahora() + dur }
	local po = objetivo.Player
	if po then
		Resurrecciones.ExtenderVentana(po, g.VentanaExtra, dur)
	end
	CombatManager.PublicarEfectos(objetivo)
end

local destinosAlas = debil() :: { [Combatiente]: CFrame }

-- Ancho horizontal de un cuerpo (lo mayor entre X y Z de su caja).
-- Ancho horizontal de un cuerpo (el mayor de X y Z de su caja): lo que hay
-- que dejar entre dos centros para que los cuerpos no se toquen.
local function anchoDe(m: Model): number
	local t = m:GetExtentsSize()
	return math.max(t.X, t.Z)
end

local function puedeAlas(c: Combatiente, hab: Habilidad, objetivo: Combatiente?): string?
	local motivo = puedeAliado(c, hab, objetivo)
	if motivo or not objetivo then
		return motivo or "Elegí a un aliado de tu Party."
	end
	if CombatManager.Inmovil(c) then
		return "Estás inmovilizado."
	end
	local f = fichaDe(hab)
	local desde = c.Raiz.Position
	local hacia = objetivo.Raiz.Position
	local v = hacia - desde
	if v.Magnitude > (f.Alas :: any).Distancia then
		return "Tu aliado está demasiado lejos."
	end
	local plano = Vector3.new(v.X, 0, v.Z)
	-- Aterriza al lado del aliado, no dentro de él: la separación despeja los
	-- dos cuerpos (QA de Studio del 19/12: a 3 studs del centro, la caja del
	-- cuerpo del Paladín siempre tocaba el torso del aliado y la habilidad
	-- decía «No hay un camino libre» con cualquier aliado de pie). El aliado
	-- tampoco cuenta como obstáculo del camino.
	local separacion = math.max(3, (anchoDe(c.Modelo) + anchoDe(objetivo.Modelo)) / 2 + 0.5)
	local punto = if plano.Magnitude > separacion then hacia - plano.Unit * separacion else desde
	local cf = Desplazamiento.LugarSeguro(
		c,
		desde,
		punto,
		hacia,
		{ Subida = 6, Caida = 10, Ignorar = { objetivo.Modelo :: Instance } }
	)
	if not cf then
		return "No hay un camino libre hasta tu aliado."
	end
	destinosAlas[c] = cf
	return nil
end

local function alas(c: Combatiente, hab: Habilidad, objetivo: Combatiente?)
	local cf = destinosAlas[c]
	destinosAlas[c] = nil
	if not cf or not objetivo or aliadoValido(c, hab, objetivo) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local ok, extra = pagarFe(c, hab)
	if not ok then
		CombatManager.Reembolsar(c, hab)
		return
	end
	if not Desplazamiento.Mover(c, cf) then
		devolverFe(c, fichaDe(hab).Fe + extra)
		CombatManager.Reembolsar(c, hab)
		return
	end
	local esc = fichaDe(hab).Escudo
	if esc then
		darEscudo(c, objetivo, hab.Id, esc, 0)
	end
end

local function avatar(c: Combatiente, hab: Habilidad)
	local ok, extra = pagarFe(c, hab)
	if not ok then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local dur = (f.Duracion or 15) + extra * f.FeAmpPor
	local t = ahora()
	darReduccion(c, hab.Id, f.Reduccion or 0, dur)
	local bl = f.Bloqueo :: { Probabilidad: number, Eficiencia: number }
	local mapa = bloqueos[c] or {}
	bloqueos[c] = mapa
	mapa[hab.Id] = { Probabilidad = bl.Probabilidad, Eficiencia = bl.Eficiencia, Hasta = t + dur }
	ampLanzador[c] = { Valor = f.AmpEscudos or 0, Hasta = t + dur }
	CombatManager.OtorgarEstado(c, "InmuneControl", dur)
	CombatManager.InmuneEmpuje(c, dur)
	-- Apariencia sagrada (provisional): un brillo dorado que se va solo.
	local viejo = avatares[c]
	if viejo and viejo.Luz then
		viejo.Luz:Destroy()
	end
	local luz = Instance.new("Highlight")
	luz.Name = "AvatarProtector"
	luz.FillColor = DORADO
	luz.OutlineColor = Color3.fromRGB(255, 245, 200)
	luz.FillTransparency = 0.7
	luz.Parent = c.Modelo
	avatares[c] = { Hasta = t + dur, Luz = luz }
	task.delay(dur, function()
		if luz.Parent then
			luz:Destroy()
		end
	end)
	CombatManager.PublicarEfectos(c)
end

local function legado(c: Combatiente, hab: Habilidad)
	local f = fichaDe(hab)
	local lista = partyEn(c, c.Raiz.Position, f.Radio or 40, false, f.MaxObjetivos)
	local ok = pagarFe(c, hab)
	if not ok then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local dur = f.Duracion or 15
	for _, o in lista do
		if CombatManager.EstaVivo(o) then
			darVidaMax(o, hab.Id, f.VidaMax or 0, dur)
			darReduccion(o, hab.Id, f.Reduccion or 0, dur)
			-- Amplifica los escudos que RECIBE mientras dure (una vez por
			-- escudo, al crearlo; no se propaga).
			ampRecibido[o] = { Valor = f.AmpEscudos or 0, Hasta = ahora() + dur }
			CombatManager.PublicarEfectos(o)
		end
	end
end

------------------------------------------------------------------------
-- Resurrecciones (PALADIN_013 y PALADIN_026)
------------------------------------------------------------------------

local function permitidoRevivir(c: Combatiente): (Player) -> boolean
	return function(otro: Player): boolean
		local p = c.Player
		return p ~= nil and table.find(GrupoManager.MiembrosDe(p), otro) ~= nil and not BandoManager.SonRivales(p, otro)
	end
end

local function liberarReservas(c: Combatiente)
	local r = reservas[c]
	reservas[c] = nil
	if r then
		for _, x in r.Lista do
			Resurrecciones.Liberar(x.Caida, x.Token)
		end
	end
end

local function puedeRevivir(c: Combatiente, hab: Habilidad, _objetivo: Combatiente?, apunte: Vector3?): string?
	local motivo = feSuficiente(c, hab)
	if motivo then
		return motivo
	end
	local f = fichaDe(hab)
	local rv = f.Revive :: any
	-- Primero se suelta la reserva de un intento anterior (casteo cortado):
	-- si no, la caída propia figuraría como «otro ya lo está resucitando».
	liberarReservas(c)
	local lista, porque =
		Resurrecciones.Candidatas(c, c.Raiz.Position, f.Radio or 30, B.Revive.Ventana, permitidoRevivir(c))
	if #lista == 0 then
		return porque or "No hay ningún aliado de tu Party caído cerca."
	end
	-- La individual: la caída más cercana al punto apuntado (o a vos).
	if rv.Max == 1 and apunte then
		table.sort(lista, function(a, b)
			return (a.Posicion - apunte).Magnitude < (b.Posicion - apunte).Magnitude
		end)
	end
	-- Reserva ahora (mientras dura el casteo): nadie más las puede revivir.
	local reservadas = {}
	for _, caida in lista do
		if #reservadas >= rv.Max then
			break
		end
		local token = Resurrecciones.Reservar(caida, c, hab.TiempoCasteo + B.Revive.Reserva)
		if token then
			table.insert(reservadas, { Caida = caida, Token = token })
		end
	end
	if #reservadas == 0 then
		return "Otro ya lo está resucitando."
	end
	reservas[c] = { Id = hab.Id, Lista = reservadas }
	return nil
end

local function revivir(c: Combatiente, hab: Habilidad)
	local r = reservas[c]
	reservas[c] = nil
	if not r or r.Id ~= hab.Id then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local f = fichaDe(hab)
	local rv = f.Revive :: any
	local ok, extra = pagarFe(c, hab)
	if not ok then
		for _, x in r.Lista do
			Resurrecciones.Liberar(x.Caida, x.Token)
		end
		CombatManager.Reembolsar(c, hab)
		return
	end
	local permitido = permitidoRevivir(c)
	local instancia = CombatManager.InstanciaDe(c)
	local vida = ReglasResurreccion.VidaAlVolver(rv.Hp, rv.HpPorFe, extra, rv.MaxHp)
	-- Un solo cobro por activación. Si al final no vuelve nadie (todos los
	-- arranques fallan, o fallan después al recargar el personaje), se
	-- devuelve todo una vez: Fe solo si sigue vivo y siendo Paladín.
	local revividos, pendientes, exitos, devuelto = 0, 0, 0, false
	local function devolverTodo(mensaje: string)
		if devuelto then
			return
		end
		devuelto = true
		if CombatManager.EstaVivo(c) and esPaladin(c) then
			devolverFe(c, f.Fe + extra)
		end
		CombatManager.Reembolsar(c, hab)
		avisar(c.Player, mensaje)
	end
	-- Mientras se recorren los objetivos no se decide nada: un resultado que
	-- llegue en el mismo hilo (una carga que falla sin ceder) no puede
	-- devolver el costo con otros objetivos todavía por arrancar.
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
		local player = caida.Jugador :: Player
		-- Revalidación al terminar el casteo: sigue en la Party, en esta
		-- instancia y cerca (el resto lo vuelve a mirar Revivir con el token).
		-- El pendiente se cuenta antes de arrancar (el resultado puede llegar
		-- antes de que Revivir devuelva).
		pendientes += 1
		if
			permitido(player)
			and caida.Instancia == instancia
			and (caida.Posicion - c.Raiz.Position).Magnitude <= (f.Radio or 30) + 4
			and Resurrecciones.Revivir(caida, x.Token, {
				Vida = vida,
				Recurso = rv.Mp,
				Aviso = `{c.Nombre} te resucitó.`,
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
		-- Ningún destino válido: no se gasta nada (fallo parcial: uno inválido
		-- no anula a los demás; si todos fallan, se devuelve todo).
		devolverTodo("No se pudo resucitar a nadie.")
	elseif pendientes == 0 and exitos == 0 then
		-- Todos los que arrancaron ya fallaron en el mismo hilo.
		devolverTodo("No volvió nadie: se te devolvió el costo.")
	end
end

------------------------------------------------------------------------
-- Escudo inicial, limpieza y Efectos
------------------------------------------------------------------------

local function tieneEscudoEnAlgunLado(player: Player): boolean
	local datos = DataManager.GetData(player)
	if not datos then
		return true
	end
	local esEscudo = function(id: string): boolean
		local d = ItemCatalog[id]
		return d ~= nil and d.TipoArma == B.TipoEscudo
	end
	local s = datos.Equipamiento.ArmaSecundaria
	if s and esEscudo(s.ItemId) then
		return true
	end
	for _, item in datos.Inventario.Slots do
		if esEscudo(item.ItemId) then
			return true
		end
	end
	return false
end

-- Un Escudo de Roble de regalo, UNA vez por cuenta (15/12): antes bastaba
-- con no tener ningún escudo, así que venderlo y volver a elegir Paladín daba
-- otro. Quien ya tiene un escudo queda marcado sin recibir nada. Equipado si
-- la mano secundaria está libre.
local function darEscudoInicial(player: Player)
	local datos = DataManager.GetData(player)
	if not datos or datos.Clase ~= CLASE then
		return
	end
	local regalos = datos.RegalosClase
	if regalos and regalos[B.EscudoInicial] then
		return
	end
	if tieneEscudoEnAlgunLado(player) then
		DataManager.MarcarRegaloClase(player, B.EscudoInicial)
		return
	end
	-- Sin ceder el hilo entre el alta y la marca.
	if not DataManager.AddItem(player, B.EscudoInicial, 1) then
		return
	end
	DataManager.MarcarRegaloClase(player, B.EscudoInicial)
	datos = DataManager.GetData(player)
	if datos and datos.Equipamiento.ArmaSecundaria == nil then
		for _, item in datos.Inventario.Slots do
			if item.ItemId == B.EscudoInicial then
				DataManager.EquiparItem(player, item.Uid)
				break
			end
		end
	end
	NetworkBridge.Server.FireClient(
		"Notificacion",
		player,
		"Te dimos un Escudo de Roble: el Paladín bloquea con él.",
		"Oro"
	)
end

-- Todo lo que dejó un Paladín (vínculos, cúpulas, zonas) y su Fe.
-- Suelta todo lo que cuelga de un combatiente. Las tablas son débiles, pero
-- algunos valores apuntan a su propia clave (un escudo propio, la reserva
-- con su ejecutor), así que no se confía en el recolector: se borra al morir,
-- al salir y al cambiar de clase.
local function olvidar(c: Combatiente)
	liberarReservas(c)
	escudos[c] = nil
	reducciones[c] = nil
	bloqueos[c] = nil
	protecciones[c] = nil
	vidaExtra[c] = nil
	ampRecibido[c] = nil
	ampLanzador[c] = nil
	guardias[c] = nil
	local av = avatares[c]
	if av and av.Luz then
		av.Luz:Destroy()
	end
	avatares[c] = nil
end

-- Vínculos y cúpulas vencidos se podan también sin golpes (cada 5 s).
local function podar()
	local t = ahora()
	for i = #vinculos, 1, -1 do
		local v = vinculos[i]
		if v.Hasta <= t or v.Restante <= 0 then
			table.remove(vinculos, i)
		end
	end
	for i = #cupulas, 1, -1 do
		local cu = cupulas[i]
		if cu.Hasta <= t or cu.Zona.Hasta <= t then
			table.remove(cupulas, i)
		end
	end
end

function PaladinManager.Limpiar(player: Player)
	local e = fe[player]
	if e then
		ReglasPaladin.ReiniciarFe(e)
		if player.Parent then
			publicarFe(player)
		end
	end
	for i = #vinculos, 1, -1 do
		local g = vinculos[i].Guardian :: Combatiente
		if g.Player == player then
			table.remove(vinculos, i)
		end
	end
	for i = #cupulas, 1, -1 do
		if cupulas[i].Fuente.Player == player then
			cupulas[i].Zona.Hasta = 0
			table.remove(cupulas, i)
		end
	end
	local zs = zonasDe[player]
	if zs then
		for _, z in zs do
			z.Hasta = 0
		end
		zonasDe[player] = nil
	end
	local c = CombatManager.DeJugador(player)
	if c then
		-- Lo que el Paladín se dio a sí mismo como clase (bloqueo, avatar,
		-- reservas); los escudos y buffs que recibió de otros quedan.
		liberarReservas(c)
		bloqueos[c] = nil
		ampLanzador[c] = nil
		local av = avatares[c]
		if av and av.Luz then
			av.Luz:Destroy()
		end
		avatares[c] = nil
	end
end

local function efectosDe(c: Combatiente): { { Nombre: string, Hasta: number, Bueno: boolean } }
	local t = ahora()
	local salida = {}
	local lista = escudos[c]
	if lista then
		local total, hasta = 0, 0
		for _, s in lista do
			if s.Hasta > t and s.Restante > 0 then
				total += s.Restante
				hasta = math.max(hasta, s.Hasta)
			end
		end
		if total > 0 then
			table.insert(salida, { Nombre = `Escudo sagrado {math.floor(total)}`, Hasta = hasta, Bueno = true })
		end
	end
	local reds: { ReglasPaladin.Reduccion } = reducciones[c] or {}
	for _, r in reds do
		if r.Hasta > t then
			table.insert(
				salida,
				{ Nombre = `Protección −{math.floor(r.Valor * 100)} %`, Hasta = r.Hasta, Bueno = true }
			)
			break
		end
	end
	for _, v in vinculos do
		if v.Protegido == c and v.Hasta > t and v.Restante > 0 then
			table.insert(salida, { Nombre = "Custodiado", Hasta = v.Hasta, Bueno = true })
			break
		end
	end
	local prots: { ReglasPaladin.Proteccion } = protecciones[c] or {}
	for _, p in prots do
		if not p.Usada and p.Hasta > t then
			table.insert(salida, { Nombre = "Corazón de Mártir", Hasta = p.Hasta, Bueno = true })
			break
		end
	end
	local g = guardias[c]
	if g and g.Hasta > t then
		table.insert(salida, { Nombre = "Guardia de los Caídos", Hasta = g.Hasta, Bueno = true })
	end
	local av = avatares[c]
	if av and av.Hasta > t then
		table.insert(salida, { Nombre = "Avatar del Protector", Hasta = av.Hasta, Bueno = true })
	end
	return salida
end

------------------------------------------------------------------------
-- Init
------------------------------------------------------------------------

function PaladinManager.Init()
	assert(not iniciado, "PaladinManager.Init() se llamó dos veces")
	iniciado = true

	local function R(nombre: string, e: CombatManager.Especial)
		CombatManager.RegistrarEspecial(nombre, e)
	end
	R("PA_Guardia", {
		Puede = function(c, hab)
			return puedeGuardia(c, hab)
		end,
		Hacer = function(c, hab)
			guardia(c, hab)
		end,
	})
	R("PA_Escudo", { Puede = puedeAliado, Hacer = escudo })
	R("PA_Redireccion", { Puede = puedeRedireccion, Hacer = redireccion })
	R("PA_VidaMax", { Puede = puedeAliado, Hacer = vidaMax })
	R("PA_Cura", { Puede = puedeAliado, Hacer = cura })
	R("PA_Mitigacion", {
		Puede = function(c, hab)
			return feSuficiente(c, hab)
		end,
		Hacer = function(c, hab)
			mitigacion(c, hab)
		end,
	})
	R("PA_Limpiar", { Puede = puedeAliado, Hacer = limpiar })
	R("PA_Party", {
		Puede = function(c, hab)
			return feSuficiente(c, hab)
		end,
		Hacer = function(c, hab)
			grupo(c, hab)
		end,
	})
	R("PA_Zona", {
		Puede = function(c, hab)
			return feSuficiente(c, hab)
		end,
		Hacer = zona,
	})
	R("PA_Cupula", {
		Puede = function(c, hab)
			return feSuficiente(c, hab)
		end,
		Hacer = cupula,
	})
	R("PA_Prevencion", { Puede = puedeAliado, Hacer = prevencion })
	R("PA_GuardiaCaidos", { Puede = puedeAliado, Hacer = guardiaCaidos })
	R("PA_Alas", { Puede = puedeAlas, Hacer = alas })
	R("PA_Avatar", {
		Puede = function(c, hab)
			return feSuficiente(c, hab)
		end,
		Hacer = function(c, hab)
			avatar(c, hab)
		end,
	})
	R("PA_Legado", {
		Puede = function(c, hab)
			return feSuficiente(c, hab)
		end,
		Hacer = function(c, hab)
			legado(c, hab)
		end,
	})
	R("PA_Revivir", {
		Puede = puedeRevivir,
		Hacer = function(c, hab)
			revivir(c, hab)
		end,
	})

	CombatManager.RegistrarModificadores({
		Recibido = function(o: Combatiente, _escuela): number
			return factorRecibido(o)
		end,
		Bloqueo = bloquear,
		Absorber = absorber,
		VidaMaxima = vidaMaxima,
		Efectos = efectosDe,
	})
	task.spawn(function()
		while true do
			task.wait(5)
			podar()
		end
	end)
	CombatManager.RegistrarRedireccion(redirigir)
	CombatManager.RegistrarPrevencionMuerte(prevenir)
	CombatManager.ImpactoResuelto:Connect(alImpacto)

	-- Fe: vuelve a 0 al morir, al cambiar de clase y al salir.
	CombatManager.Murio:Connect(function(c: Combatiente)
		local p = c.Player
		if p and fe[p] then
			ReglasPaladin.ReiniciarFe(fe[p])
			publicarFe(p)
		end
		olvidar(c)
		-- Un protegido o un guardián muerto rompe sus vínculos.
		for i = #vinculos, 1, -1 do
			if vinculos[i].Guardian == c or vinculos[i].Protegido == c then
				table.remove(vinculos, i)
			end
		end
	end)
	CombatManager.RegistrarCambioClase(function(player: Player)
		PaladinManager.Limpiar(player)
	end)
	CombatManager.JugadorListo:Connect(function(player: Player)
		darEscudoInicial(player)
		publicarFe(player)
	end)
	DataManager.DatosCambiados:Connect(function(player: Player, seccion: string)
		if seccion == "Clase" then
			darEscudoInicial(player)
		end
	end)
	-- Salir de la Party rompe los vínculos con ese grupo (se mira en cada golpe
	-- con enParty; esto limpia la lista de los que ya no sirven).
	Players.PlayerRemoving:Connect(function(player: Player)
		local c = CombatManager.DeJugador(player)
		if c then
			olvidar(c)
		end
		PaladinManager.Limpiar(player)
		fe[player] = nil
		for i = #vinculos, 1, -1 do
			local pr = vinculos[i].Protegido :: Combatiente
			if pr.Player == player then
				table.remove(vinculos, i)
			end
		end
	end)
end

return PaladinManager
