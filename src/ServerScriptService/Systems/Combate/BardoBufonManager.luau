--!strict
-- BardoBufonManager: las mecánicas del Bardo y Bufón (docs/bardo-bufon.md).
--
-- No es un sistema de habilidades paralelo: las 30 entran por CombatManager
-- (barras, maná, recarga, objetivo, rango, línea de visión) y acá solo están
-- sus especiales (`BardoBuff`, `BardoDebuff`, `BardoDanio`) y los
-- modificadores que el motor consulta (CombatManager.RegistrarModificadores).
--
-- Autoridad: todo lo decide el servidor. El cliente pide la habilidad, el
-- objetivo y la postura; quién recibe, cuánto, cuánto dura, la escuela del
-- arma, el daño y el crítico salen de acá y del perfil.
--
-- Estado por combatiente (EstadosBardo): buffs con fuente y vencimiento, escudos
-- por escuela, regeneración y debuffs. Tablas con claves débiles: un
-- combatiente que deja de existir no deja nada. Muere → se vacía. No se
-- guarda en el perfil (estado de sesión); las recargas largas sí, por el motor.
--
-- Estado: Implementado sin verificar en Studio.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BardoBufonConfig = require(ReplicatedStorage.Configs.BardoBufonConfig)
local HabilidadTipos = require(ReplicatedStorage.Configs.HabilidadTipos)
local ItemCatalog = require(ReplicatedStorage.Configs.ItemCatalog)
local ForjaConfig = require(ReplicatedStorage.Configs.ForjaConfig)
local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local EstadosBardo = require(ReplicatedStorage.Modules.EstadosBardo)
local EfectosCombate = require(ReplicatedStorage.Modules.EfectosCombate)
local CombatManager = require(script.Parent.CombatManager)
local AccionesClase = require(script.Parent.AccionesClase)
local ZonasCombate = require(script.Parent.ZonasCombate)
local GrupoManager = require(script.Parent.Parent.GrupoManager)
local DataManager = require(script.Parent.Parent.DataManager)

type Combatiente = CombatManager.Combatiente
type Habilidad = HabilidadTipos.Habilidad
type Efecto = HabilidadTipos.Efecto
type Estado = EstadosBardo.Estado
-- Local (no el del config): las uniones de literales se ensanchan a string
-- al cruzar módulos. `aEscuela` la vuelve a estrechar.
type Escuela = "Fisico" | "Magico"
type Postura = BardoBufonConfig.Postura

local B = BardoBufonConfig.Balance
local FICHAS = BardoBufonConfig.Fichas
local DURACION = B.DuracionBuff
local CLASE = "BardoBufon"

local BardoBufonManager = {}

-- Ejes de cada buff, para EstadosBardo.Eje.
local EJES: EstadosBardo.Ejes = {}
-- Debuffs del Bufón (Corte Armónico pide «algún debuff real del Bufón»).
local BUFON: { [string]: boolean } = {}
-- Vulnerabilidades que se suman (Risa Sardónica + marca de la Danza de la Muerte).
local VULNERABILIDADES: { [string]: boolean } = { RisaSardonica = true, DanzaMuerteAcordes = true }
-- Reducciones de defensa del Bufón (Broma, Banquete, Caos): se suman con tope.
local DEFENSAS: { [string]: boolean } = { BromaMacabra = true, BanqueteBufon = true, CaosAbsolutoJuglar = true }
local NOMBRES: { [string]: string } = {}
for _, h in BardoBufonConfig.Habilidades do
	local f = FICHAS[h.Id]
	NOMBRES[h.Id] = h.Nombre
	if f.Ejes then
		EJES[h.Id] = f.Ejes
	end
	if f.Pilar == "Bufon" then
		BUFON[h.Id] = true
	end
end

local estados: { [Combatiente]: Estado } = setmetatable({}, { __mode = "k" }) :: any
local publicados: { [Combatiente]: string } = setmetatable({}, { __mode = "k" }) :: any
local posturas: { [Player]: Postura } = {}
local ultimoCambio: { [Player]: number } = {}
-- Silencio selectivo (Imitación Burlesca) en PvP: ventana de inmunidad.
local silencioInmune: { [Combatiente]: number } = setmetatable({}, { __mode = "k" }) :: any

type Canal = {
	Id: number,
	Hab: Habilidad,
	Origen: Vector3,
	Pulsos: number,
	Golpeados: { [Combatiente]: boolean },
}
local canales: { [Combatiente]: Canal } = setmetatable({}, { __mode = "k" }) :: any
local contadorCanal = 0
local iniciado = false

local paramsVision = RaycastParams.new()
paramsVision.FilterType = Enum.RaycastFilterType.Exclude
paramsVision.RespectCanCollide = true

local function aEscuela(s: string?): Escuela?
	if s == "Fisico" then
		return "Fisico"
	elseif s == "Magico" then
		return "Magico"
	end
	return nil
end

local function ahora(): number
	return Workspace:GetServerTimeNow()
end

local function estadoDe(c: Combatiente, crear: boolean): Estado?
	local e = estados[c]
	if not e and crear then
		e = EstadosBardo.Nuevo()
		estados[c] = e
	end
	return e
end

local function fuenteDe(c: Combatiente): string
	local p = CombatManager.JugadorDe(c)
	return if p then tostring(p.UserId) else "0"
end

local function eje(c: Combatiente, nombre: string): number
	local e = estados[c]
	if not e then
		return 0
	end
	return EstadosBardo.Eje(e, ahora(), nombre, EJES, B.Topes)
end

-- ¿Hay una pared entre dos puntos? (los modelos de `excluir` no cuentan)
local function pared(desde: Vector3, hasta: Vector3, excluir: { Instance }): boolean
	paramsVision.FilterDescendantsInstances = excluir
	local r = Workspace:Raycast(desde, hasta - desde, paramsVision)
	if not r then
		return false
	end
	-- Una pieza de otro personaje no es pared.
	local modelo = r.Instance:FindFirstAncestorOfClass("Model")
	return not (modelo and modelo:FindFirstChildOfClass("Humanoid"))
end

------------------------------------------------------------------------
-- Arma y afinidad (del perfil, nunca de una Tool ni del cliente)
------------------------------------------------------------------------

local function armaDe(player: Player): (string?, boolean)
	local datos = DataManager.GetData(player)
	local arma = datos and datos.Equipamiento.ArmaPrincipal
	if not arma then
		return nil, false
	end
	local def = ItemCatalog[arma.ItemId]
	return if def then def.TipoArma else nil, ForjaConfig.Roto(arma)
end

local function afinidadDe(player: Player): BardoBufonConfig.Afinidad?
	local datos = DataManager.GetData(player)
	if not datos then
		return nil
	end
	local tipo, rota = armaDe(player)
	return BardoBufonConfig.AfinidadDe(datos.Clase, tipo, rota)
end

-- Escuela del daño del Bardo ahora (nil = el arma no sirve).
local function escuelaDe(c: Combatiente): Escuela?
	local p = c.Player
	if not p then
		return nil
	end
	local datos = DataManager.GetData(p)
	if not datos then
		return nil
	end
	local arma = datos.Equipamiento.ArmaPrincipal
	if arma and not ItemCatalog[arma.ItemId] then
		return nil
	end
	local tipo, rota = armaDe(p)
	if arma and not tipo then
		return nil -- un ítem que no es arma en la mano principal
	end
	return aEscuela(BardoBufonConfig.EscuelaDe(tipo, rota))
end

------------------------------------------------------------------------
-- Publicación para la interfaz (Party frame): atributo del modelo
-- `BardoEfectos` = "Id|Hasta|Fuente|Valor;…". Solo se reescribe si cambió.
------------------------------------------------------------------------

local function publicar(c: Combatiente)
	local e = estados[c]
	local t = ahora()
	local partes: { string } = {}
	if e then
		for _, b in e.Buffs do
			if b.Hasta > t then
				table.insert(partes, `{b.SkillId}|{math.floor(b.Hasta * 10 + 0.5) / 10}|{b.Fuente}|0`)
			end
		end
		for _, s in e.Escudos do
			if s.Hasta > t and s.Restante > 0 then
				table.insert(
					partes,
					`Escudo{s.Escuela}|{math.floor(s.Hasta * 10 + 0.5) / 10}|{s.Fuente}|{math.floor(s.Restante)}`
				)
			end
		end
		for _, d in e.Debuffs do
			if d.Hasta > t then
				table.insert(partes, `{d.SkillId}|{math.floor(d.Hasta * 10 + 0.5) / 10}|{d.Fuente}|-1`)
			end
		end
	end
	table.sort(partes)
	local texto = table.concat(partes, ";")
	if publicados[c] ~= texto then
		publicados[c] = texto
		if c.Modelo.Parent then
			c.Modelo:SetAttribute("BardoEfectos", texto)
		end
		CombatManager.PublicarEfectos(c)
	end
end

------------------------------------------------------------------------
-- Posturas (SONG / DANCE): estado de sesión del servidor
------------------------------------------------------------------------

local function posturaDe(player: Player): Postura
	return posturas[player] or BardoBufonConfig.PosturaInicial
end

local function fijarPostura(player: Player, postura: Postura)
	posturas[player] = postura
	player:SetAttribute("PosturaBardo", postura)
end

local function cambiarPostura(player: Player, dato: unknown)
	if dato ~= "SONG" and dato ~= "DANCE" then
		return
	end
	local t = os.clock()
	if t - (ultimoCambio[player] or 0) < B.EsperaPostura then
		return
	end
	local c = CombatManager.DeJugador(player)
	if not c or not CombatManager.PuedeActuar(c) then
		return
	end
	ultimoCambio[player] = t
	-- Cambiar de postura no toca armas, recargas ni buffs ya aplicados.
	fijarPostura(player, dato)
	CombatManager.Anunciar(c, if dato == "SONG" then "Postura: Canto" else "Postura: Baile")
end

------------------------------------------------------------------------
-- Party: snapshot autoritativo de receptores
------------------------------------------------------------------------

-- El Bardo y los de su grupo (GrupoManager), vivos, aliados (sin rivales ni
-- la regla del Violeta), misma instancia, a `RadioBuffParty` del Bardo, sin
-- pasar a otro piso, y con la afinidad del buff. Nadie fuera de la Party.
local function receptores(c: Combatiente, afinidad: string): { Combatiente }
	local p = c.Player
	local lista: { Combatiente } = {}
	if not p then
		return lista
	end
	local miembros: { [Player]: boolean } = {}
	for _, m in GrupoManager.MiembrosDe(p) do
		miembros[m] = true
	end
	local origen = c.Raiz.Position
	for _, o in CombatManager.AliadosEnRadio(c, origen, B.RadioBuffParty) do
		local po = o.Player
		if
			po
			and miembros[po]
			and CombatManager.EstaVivo(o)
			and CombatManager.MismaInstancia(c, o)
			and math.abs(o.Raiz.Position.Y - origen.Y) <= B.AlturaBuffParty
			and afinidadDe(po) == afinidad
		then
			table.insert(lista, o)
		end
	end
	return lista
end

------------------------------------------------------------------------
-- Clasificación de habilidades ajenas (costo, recarga, cadencia, silencio)
------------------------------------------------------------------------

local function tieneEscuela(hab: Habilidad, escuela: string): boolean
	for _, e in hab.Efectos do
		local tipo: string = e.Tipo
		if (tipo == "Danio" or tipo == "DanioTiempo") and (e :: any).Escuela == escuela then
			return true
		end
	end
	return false
end

-- Hechizo: daña con magia o cura. Lo usan el costo y la recarga del Zapateo.
local function esHechizo(hab: Habilidad): boolean
	if tieneEscuela(hab, "Magico") then
		return true
	end
	for _, e in hab.Efectos do
		local tipo: string = e.Tipo
		if tipo == "Cura" or tipo == "CuraTiempo" then
			return true
		end
	end
	return false
end

-- Mágica o verbal (la bloquea la Imitación Burlesca).
local function esMagicaOVerbal(hab: Habilidad): boolean
	if esHechizo(hab) then
		return true
	end
	local f = FICHAS[hab.Id]
	return f ~= nil and (f.Verbal == true or f.Pilar == "Canto")
end

------------------------------------------------------------------------
-- Modificadores que consulta el motor
------------------------------------------------------------------------

local function debuffDe(c: Combatiente, id: string): EstadosBardo.Debuff?
	local e = estados[c]
	return if e then EstadosBardo.Debuff(e, id, ahora()) else nil
end

local function defensaBufon(c: Combatiente): number
	local e = estados[c]
	if not e then
		return 0
	end
	return EstadosBardo.SumaDebuffs(e, ahora(), DEFENSAS, ClassConfig.ReduccionDefensaMaxima)
end

local MODIFICADORES: CombatManager.Modificadores = {
	Stat = function(c: Combatiente, stat: HabilidadTipos.Stat): number
		if not estados[c] then
			return 0
		end
		if stat == "Ataque" then
			return eje(c, "AtaqueFisico")
		elseif stat == "Poder" then
			return eje(c, "AtaqueMagico")
		end
		return -defensaBufon(c)
	end,
	Defensa = function(c: Combatiente, escuela: string): number
		return eje(c, if escuela == "Magico" then "DefensaMagica" else "DefensaFisica")
	end,
	Critico = function(c: Combatiente, escuela: string): number
		return eje(c, if escuela == "Magico" then "CriticoMagico" else "CriticoFisico") / 100
	end,
	AnularCriticoForzado = function(fuente: Combatiente, _objetivo: Combatiente): boolean
		local e = estados[fuente]
		if e and EstadosBardo.ConsumirDebuff(e, "FintaHumillante", ahora()) then
			CombatManager.Anunciar(fuente, "¡Finta! Crítico anulado")
			publicar(fuente)
			return true
		end
		return false
	end,
	Fallo = function(fuente: Combatiente): number
		local d = debuffDe(fuente, "BurlaDesconcertante")
		return if d then d.Magnitud / 100 else 0
	end,
	Infligido = function(fuente: Combatiente, _objetivo: Combatiente, escuela: string): number
		if escuela ~= "Fisico" or not estados[fuente] then
			return 1
		end
		return 1 + eje(fuente, "DanioFisico") / 100
	end,
	Recibido = function(objetivo: Combatiente, escuela: string): number
		local e = estados[objetivo]
		if not e then
			return 1
		end
		local t = ahora()
		local f = 1 + EstadosBardo.SumaDebuffs(e, t, VULNERABILIDADES, B.TopeVulnerabilidad) / 100
		if escuela == "Magico" then
			f *= 1 - eje(objetivo, "MitigacionMagica") / 100
		end
		return f
	end,
	Absorber = function(objetivo: Combatiente, escuela: string, cantidad: number): number
		local e = estados[objetivo]
		if not e then
			return 0
		end
		local a = EstadosBardo.Absorber(e, escuela, cantidad, ahora())
		if a > 0 then
			publicar(objetivo)
		end
		return a
	end,
	Cadencia = function(c: Combatiente, hab: Habilidad): number
		if not estados[c] or not tieneEscuela(hab, "Fisico") then
			return 1
		end
		return 1 + eje(c, "VelocidadAtaque") / 100
	end,
	Casteo = function(c: Combatiente): number
		return 1 + eje(c, "VelocidadCasteo") / 100
	end,
	Costo = function(c: Combatiente, hab: Habilidad): number
		if not estados[c] or not esHechizo(hab) then
			return 1
		end
		return 1 - eje(c, "CostoMagico") / 100
	end,
	Recarga = function(c: Combatiente, hab: Habilidad): number
		if hab.RecargaExacta or not estados[c] or not esHechizo(hab) then
			return 1
		end
		return 1 - eje(c, "RecargaMagica") / 100
	end,
	RegenMana = function(c: Combatiente): number
		return 1 + eje(c, "RegenMana") / 100
	end,
	VidaMaxima = function(c: Combatiente): number
		return 1 + eje(c, "VidaMaxima") / 100
	end,
	CuraRecibida = function(c: Combatiente): number
		local d = debuffDe(c, "BanqueteBufon")
		return if d then d.Extra else 1
	end,
	Empuje = function(c: Combatiente): number
		return 1 - eje(c, "ResistenciaEmpuje") / 100
	end,
	Restriccion = function(c: Combatiente, hab: Habilidad): string?
		local canal = canales[c]
		if canal and canal.Hab.Id ~= hab.Id then
			return "Estás canalizando la Danza de la Muerte."
		end
		if debuffDe(c, "ImitacionBurlesca") and esMagicaOVerbal(hab) then
			return "Te imitaron: no podés usar magia ni la voz."
		end
		return nil
	end,
	Efectos = function(c: Combatiente): { { Nombre: string, Hasta: number, Bueno: boolean } }
		local salida: { { Nombre: string, Hasta: number, Bueno: boolean } } = {}
		local e = estados[c]
		if not e then
			return salida
		end
		local t = ahora()
		for id, hasta in EstadosBardo.Activos(e, t) do
			table.insert(salida, { Nombre = NOMBRES[id] or id, Hasta = hasta, Bueno = true })
		end
		for _, s in e.Escudos do
			if s.Hasta > t and s.Restante > 0 then
				local nombre = if s.Escuela == "Fisico" then "Escudo físico" else "Escudo mágico"
				table.insert(salida, { Nombre = `{nombre} {math.floor(s.Restante)}`, Hasta = s.Hasta, Bueno = true })
			end
		end
		for id, d in e.Debuffs do
			if d.Hasta > t then
				table.insert(salida, { Nombre = NOMBRES[id] or id, Hasta = d.Hasta, Bueno = false })
			end
		end
		return salida
	end,
	Purificar = function(c: Combatiente): number
		local e = estados[c]
		if not e then
			return 0
		end
		local n = EstadosBardo.QuitarDebuffs(e)
		if n > 0 then
			publicar(c)
		end
		return n
	end,
}

------------------------------------------------------------------------
-- Cantos y Bailes: buffs de Party de 120 s
------------------------------------------------------------------------

local function puedeBuff(c: Combatiente, hab: Habilidad): string?
	local p = c.Player
	local f = FICHAS[hab.Id]
	if not p or not f or not f.Afinidad then
		return "Solo un Bardo puede usarla."
	end
	local requerida = BardoBufonConfig.PosturaDe(hab.Id)
	if requerida and posturaDe(p) ~= requerida then
		return if requerida == "SONG" then "Necesitás la postura Canto." else "Necesitás la postura Baile."
	end
	if #receptores(c, f.Afinidad) == 0 then
		return if f.Afinidad == "MAGICAL"
			then "Nadie de tu Party cerca tiene afinidad mágica."
			else "Nadie de tu Party cerca tiene afinidad física."
	end
	return nil
end

local function aplicarBuff(c: Combatiente, hab: Habilidad)
	local f = FICHAS[hab.Id]
	local ejes = f.Ejes
	local afinidad = f.Afinidad
	if not ejes or not afinidad then
		return
	end
	local t = ahora()
	local fuente = fuenteDe(c)
	for _, o in receptores(c, afinidad) do
		local e = estadoDe(o, true) :: Estado
		local vidaAntes = EstadosBardo.Eje(e, t, "VidaMaxima", EJES, B.Topes)
		EstadosBardo.AplicarBuff(e, hab.Id, fuente, t, DURACION)
		-- Escudos: reserva del 25 % de la vida máxima al aplicar. La Sinfonía
		-- Celestial usa la vida máxima ORIGINAL (sin su propio +20 %).
		local escF = ejes.EscudoFisico
		if escF then
			EstadosBardo.DarEscudo(e, hab.Id, fuente, "Fisico", o.Humanoid.MaxHealth * escF / 100, t, DURACION)
		end
		local escM = ejes.EscudoMagico
		if escM then
			EstadosBardo.DarEscudo(e, hab.Id, fuente, "Magico", o.Stats.VidaMax * escM / 100, t, DURACION)
		end
		if ejes.RegenVida then
			EstadosBardo.ProgramarRegen(e, hab.Id, fuente, t, DURACION, B.IntervaloRegenVida)
		end
		local po = o.Player
		if ejes.VidaMaxima and po and EstadosBardo.Eje(e, t, "VidaMaxima", EJES, B.Topes) ~= vidaAntes then
			CombatManager.RecalcularJugador(po)
		end
		publicar(o)
		CombatManager.EmitirVisual(o.Raiz.Position, "Impacto", o.Modelo, hab.Id)
	end
end

------------------------------------------------------------------------
-- Bufón: debuffs
------------------------------------------------------------------------

local function rangoDe(o: Combatiente): string
	if o.Player then
		return "Jugador"
	end
	return CombatManager.Jerarquia(o)
end

local function puedeDebuff(c: Combatiente, hab: Habilidad, o: Combatiente?): string?
	if hab.Id == "CaosAbsolutoJuglar" then
		return nil -- área: no necesita objetivo
	end
	if not o or not CombatManager.PuedeImpactar(c, o) then
		return "Necesitás un enemigo."
	end
	if pared(c.Raiz.Position, o.Raiz.Position, { c.Modelo, o.Modelo }) then
		return "Hay una pared en el medio."
	end
	if o.Modelo:GetAttribute("Invulnerable") == true then
		return "Ese objetivo es inmune ahora."
	end
	if hab.Id == "RisaSardonica" and not o.Player and not B.RangosVulnerables[rangoDe(o)] then
		return "Solo contra élites, jefes o jugadores."
	end
	return nil
end

-- Interrumpe el casteo de un hechizo o canto en curso (silencio selectivo).
local function interrumpirMagia(c: Combatiente, o: Combatiente)
	local casteo = o.Casteo
	if casteo and esMagicaOVerbal(casteo.Habilidad) then
		CombatManager.AplicarEfecto(c, o, { Tipo = "Interrumpir" }, "ImitacionBurlesca")
	end
	local canal = canales[o]
	if canal then
		BardoBufonManager.CancelarCanal(o, "Te imitaron: se cortó la Danza.")
	end
end

local cancelarCanal: (c: Combatiente, motivo: string) -> ()

local function aplicarDebuff(c: Combatiente, hab: Habilidad, o: Combatiente?)
	local f = FICHAS[hab.Id]
	local d = f.Debuff
	if not d then
		return
	end
	if hab.Id == "CaosAbsolutoJuglar" then
		BardoBufonManager.Caos(c, hab)
		return
	end
	if not o or not CombatManager.PuedeImpactar(c, o) then
		CombatManager.Reembolsar(c, hab)
		return
	end
	CombatManager.AgresionPvP(c, o)
	local t = ahora()
	local fuente = fuenteDe(c)
	local e = estadoDe(o, true) :: Estado
	local id = hab.Id
	if id == "ZancadillaGrotesca" then
		CombatManager.AplicarEfecto(
			c,
			o,
			{ Tipo = "Ralentizar", Porcentaje = d.Magnitud or 30, Duracion = d.Duracion },
			id
		)
		EstadosBardo.AplicarDebuff(e, id, fuente, t, d.Duracion, d.Magnitud)
	elseif id == "ImitacionBurlesca" then
		if o.Player then
			-- Silencio SELECTIVO (solo magia y voz) con rendimientos en PvP.
			local previo = EstadosBardo.Debuff(e, id, t)
			local dur = EfectosCombate.DuracionConRendimientos(
				d.Duracion,
				t,
				if previo then previo.Hasta else 0,
				silencioInmune[o] or 0
			)
			if dur <= 0 then
				CombatManager.Anunciar(o, "Inmune")
				publicar(o)
				return
			end
			local nuevo = EstadosBardo.AplicarDebuff(e, id, fuente, t, dur)
			silencioInmune[o] = nuevo.Hasta + ClassConfig.InmunidadAturdir
		else
			-- Un NPC no distingue hechizos de golpes: silencio del motor, jefes
			-- a la mitad.
			CombatManager.Silenciar(o, d.Duracion, { ReduccionJefes = true, Rendimientos = true })
			EstadosBardo.AplicarDebuff(e, id, fuente, t, d.Duracion)
		end
		interrumpirMagia(c, o)
	elseif id == "BanqueteBufon" then
		local fila = B.Banquete[rangoDe(o)] or B.Banquete.Comun
		local dur = d.Duracion
		CombatManager.Silenciar(o, dur * fila.Silencio, { Rendimientos = true })
		if fila.Desarme then
			CombatManager.Desarmar(o, dur)
		end
		local nuevo = EstadosBardo.AplicarDebuff(e, id, fuente, t, dur, -fila.Defensa)
		nuevo.Extra = fila.CuraRecibida
		if canales[o] then
			cancelarCanal(o, "El Banquete te cortó la Danza.")
		end
	else
		-- Burla (precisión), Risa (vulnerabilidad), Broma (defensa), Finta.
		EstadosBardo.AplicarDebuff(e, id, fuente, t, d.Duracion, d.Magnitud)
	end
	publicar(o)
	CombatManager.EmitirVisual(o.Raiz.Position, "Impacto", o.Modelo, id)
end

------------------------------------------------------------------------
-- Daño adaptativo al arma
------------------------------------------------------------------------

local function efectoDanio(escuela: Escuela, base: number, factor: number): Efecto
	return {
		Tipo = "Danio",
		Escuela = escuela,
		Base = base,
		Escala = if escuela == "Fisico" then "Ataque" else "Poder",
		Factor = factor,
	}
end

local function golpear(c: Combatiente, o: Combatiente, hab: Habilidad, escuela: Escuela, base: number, factor: number)
	if not CombatManager.PuedeImpactar(c, o) then
		return
	end
	CombatManager.AgresionPvP(c, o)
	CombatManager.AplicarEfecto(c, o, efectoDanio(escuela, base, factor), hab.Id, hab)
	CombatManager.EmitirVisual(o.Raiz.Position, "Impacto", o.Modelo, hab.Id)
end

-- Enemigos en un radio con línea de visión, sin pasar a otro piso, los más
-- cercanos primero, como mucho `maximo`.
local function enemigosVisibles(
	c: Combatiente,
	centro: Vector3,
	radio: number,
	altura: number,
	maximo: number,
	filtro: ((Combatiente) -> boolean)?
): { Combatiente }
	local lista: { Combatiente } = {}
	for _, o in CombatManager.EnemigosEnRadio(c, centro, radio) do
		if
			CombatManager.PuedeImpactar(c, o)
			and math.abs(o.Raiz.Position.Y - centro.Y) <= altura
			and (filtro == nil or filtro(o))
			and not pared(centro, o.Raiz.Position, { c.Modelo, o.Modelo })
		then
			table.insert(lista, o)
		end
	end
	table.sort(lista, function(a: Combatiente, b: Combatiente): boolean
		return (a.Raiz.Position - centro).Magnitude < (b.Raiz.Position - centro).Magnitude
	end)
	while #lista > maximo do
		table.remove(lista)
	end
	return lista
end

local function puedeDanio(c: Combatiente, hab: Habilidad, o: Combatiente?): string?
	if CombatManager.Desarmado(c) then
		return "Estás desarmado."
	end
	if not escuelaDe(c) then
		return "Tu arma no sirve para el Bardo: espada, daga, báculo o sin arma (y que no esté rota)."
	end
	if hab.Objetivo == "Enemigo" then
		if not o or not CombatManager.PuedeImpactar(c, o) then
			return "Necesitás un enemigo."
		end
		if pared(c.Raiz.Position, o.Raiz.Position, { c.Modelo, o.Modelo }) then
			return "Hay una pared en el medio."
		end
	end
	return nil
end

-- Una serie de golpes espaciados contra un objetivo. Cada golpe revalida
-- todo (vivo, control, arma, alcance, pared): si algo falla, la serie corta
-- ahí (lo ya pegado queda; no se reembolsa).
local function serie(c: Combatiente, o: Combatiente, hab: Habilidad, golpes: number, intervalo: number)
	local dan = FICHAS[hab.Id].Danio :: any
	local alcance = hab.Rango + ClassConfig.ToleranciaRango
	local function golpe(i: number)
		if not CombatManager.PuedeActuar(c) or CombatManager.Desarmado(c) then
			return
		end
		local escuela: Escuela? = escuelaDe(c)
		if
			not escuela
			or not CombatManager.PuedeImpactar(c, o)
			or (c.Raiz.Position - o.Raiz.Position).Magnitude > alcance
			or pared(c.Raiz.Position, o.Raiz.Position, { c.Modelo, o.Modelo })
		then
			return
		end
		golpear(c, o, hab, escuela, dan.Base, dan.Factor)
		if i < golpes then
			if intervalo > 0 then
				task.delay(intervalo, golpe, i + 1)
			else
				golpe(i + 1)
			end
		end
	end
	golpe(1)
end

local function danioAdaptativo(c: Combatiente, hab: Habilidad, o: Combatiente?)
	local escuela: Escuela? = escuelaDe(c)
	local dan = FICHAS[hab.Id].Danio
	if not escuela or not dan then
		CombatManager.Reembolsar(c, hab)
		return
	end
	local id = hab.Id
	local origen = c.Raiz.Position
	if id == "OndasChoqueSonicas" then
		local frente = c.Raiz.CFrame.LookVector
		local plano = Vector3.new(frente.X, 0, frente.Z)
		local coseno = math.cos(math.rad(B.Ondas.MedioAngulo))
		local function enCono(x: Combatiente): boolean
			local v = x.Raiz.Position - origen
			local vp = Vector3.new(v.X, 0, v.Z)
			return vp.Magnitude < 2.5 or (plano.Magnitude > 0.01 and vp.Unit:Dot(plano.Unit) >= coseno)
		end
		for _, x in enemigosVisibles(c, origen, B.Ondas.Alcance, 8, B.Ondas.MaxObjetivos, enCono) do
			golpear(c, x, hab, escuela, dan.Base, dan.Factor)
		end
	elseif id == "ConciertoRuina" then
		local radio = hab.Radio or 12
		for _, x in enemigosVisibles(c, origen, radio, B.Concierto.AlturaMaxima, B.Concierto.MaxObjetivos) do
			golpear(c, x, hab, escuela, dan.Base, dan.Factor)
		end
		CombatManager.EmitirVisual(origen, "Impacto", c.Modelo, id)
	elseif id == "GranFinale" then
		BardoBufonManager.Finale(c, hab)
	elseif id == "DanzaMuerteAcordes" then
		BardoBufonManager.IniciarCanal(c, hab)
	elseif o then
		local golpes = dan.Golpes or 1
		if golpes > 1 then
			serie(c, o, hab, golpes, dan.Intervalo or 0)
		else
			golpear(c, o, hab, escuela, dan.Base, dan.Factor)
		end
	else
		CombatManager.Reembolsar(c, hab)
	end
end

-- El Gran Finale: cuatro descargas en línea recta hacia donde mira el Bardo,
-- cortada por la primera pared (no la atraviesa). La dirección se fija al
-- lanzar; cada descarga revalida el arma.
function BardoBufonManager.Finale(c: Combatiente, hab: Habilidad)
	local dan = FICHAS[hab.Id].Danio :: any
	local frente = c.Raiz.CFrame.LookVector
	local dir = Vector3.new(frente.X, 0, frente.Z)
	if dir.Magnitude < 0.01 then
		return
	end
	dir = dir.Unit
	local origen = c.Raiz.Position
	paramsVision.FilterDescendantsInstances = { c.Modelo }
	local largo = B.Finale.Largo
	local r = Workspace:Raycast(origen, dir * largo, paramsVision)
	if r then
		local modelo = r.Instance:FindFirstAncestorOfClass("Model")
		if not (modelo and modelo:FindFirstChildOfClass("Humanoid")) then
			largo = (r.Position - origen).Magnitude
		end
	end
	local function descarga(i: number)
		if not CombatManager.PuedeActuar(c) or CombatManager.Desarmado(c) then
			return
		end
		local escuela: Escuela? = escuelaDe(c)
		if not escuela then
			return
		end
		local golpeados = 0
		for _, o in CombatManager.EnemigosEnRadio(c, origen + dir * (largo / 2), largo / 2 + B.Finale.Ancho) do
			local v = o.Raiz.Position - origen
			local a = v:Dot(dir)
			local lateral = (v - dir * a).Magnitude
			if
				a >= 0
				and a <= largo
				and lateral <= B.Finale.Ancho
				and math.abs(v.Y) <= 8
				and golpeados < B.Finale.MaxObjetivos
				and CombatManager.PuedeImpactar(c, o)
			then
				golpeados += 1
				golpear(c, o, hab, escuela, dan.Base, dan.Factor)
			end
		end
		CombatManager.EmitirVisual(origen + dir * largo, "Impacto", c.Modelo, hab.Id)
		if i < (dan.Golpes or 4) then
			task.delay(dan.Intervalo or 0.25, descarga, i + 1)
		end
	end
	descarga(1)
end

------------------------------------------------------------------------
-- La Danza de la Muerte: canal de 6 s con pulsos
------------------------------------------------------------------------

cancelarCanal = function(c: Combatiente, motivo: string)
	local canal = canales[c]
	if not canal then
		return
	end
	canales[c] = nil
	-- Retorno definido: cancelada antes del primer pulso, se devuelve todo;
	-- después, lo pegado queda y no se devuelve nada.
	if canal.Pulsos == 0 then
		CombatManager.Reembolsar(c, canal.Hab)
	end
	CombatManager.Anunciar(c, motivo)
	c.Modelo:SetAttribute("CanalBardo", nil)
end

function BardoBufonManager.CancelarCanal(c: Combatiente, motivo: string)
	cancelarCanal(c, motivo)
end

function BardoBufonManager.IniciarCanal(c: Combatiente, hab: Habilidad)
	contadorCanal += 1
	local id = contadorCanal
	local canal: Canal = { Id = id, Hab = hab, Origen = c.Raiz.Position, Pulsos = 0, Golpeados = {} }
	canales[c] = canal
	local C = B.Canal
	local dan = FICHAS[hab.Id].Danio :: any
	local total = dan.Golpes or C.Duracion
	c.Modelo:SetAttribute("CanalBardo", ahora() + C.Duracion)
	local function pulso()
		local actual = canales[c]
		if not actual or actual.Id ~= id then
			return
		end
		if not CombatManager.PuedeActuar(c) then
			cancelarCanal(c, "Se cortó la Danza.")
			return
		end
		if (c.Raiz.Position - actual.Origen).Magnitude > C.MovimientoMaximo then
			cancelarCanal(c, "Te moviste: se cortó la Danza.")
			return
		end
		local escuela: Escuela? = escuelaDe(c)
		if not escuela or CombatManager.Desarmado(c) then
			cancelarCanal(c, "Tu arma ya no sirve: se cortó la Danza.")
			return
		end
		if escuela == "Magico" and CombatManager.Silenciado(c) then
			cancelarCanal(c, "Estás silenciado: se cortó la Danza.")
			return
		end
		actual.Pulsos += 1
		local centro = c.Raiz.Position
		for _, o in enemigosVisibles(c, centro, hab.Radio or 10, C.AlturaMaxima, C.MaxObjetivos) do
			actual.Golpeados[o] = true
			golpear(c, o, hab, escuela, dan.Base, dan.Factor)
		end
		CombatManager.EmitirVisual(centro, "Impacto", c.Modelo, hab.Id)
		if actual.Pulsos >= total then
			-- Al terminar: vulnerabilidad a los que golpeó y siguen vivos.
			canales[c] = nil
			c.Modelo:SetAttribute("CanalBardo", nil)
			local t = ahora()
			local fuente = fuenteDe(c)
			local V = B.VulnerabilidadFinal
			for o in actual.Golpeados do
				if CombatManager.EstaVivo(o) and CombatManager.PuedeImpactar(c, o) then
					local e = estadoDe(o, true) :: Estado
					EstadosBardo.AplicarDebuff(e, hab.Id, fuente, t, V.Duracion, V.Porcentaje)
					publicar(o)
				end
			end
			return
		end
		task.delay(C.Duracion / total, pulso)
	end
	task.delay(C.Duracion / total, pulso)
end

------------------------------------------------------------------------
-- Caos Absoluto del Juglar: zona de 25 studs, 8 s
------------------------------------------------------------------------

function BardoBufonManager.Caos(c: Combatiente, hab: Habilidad)
	local K = B.Caos
	local centro = c.Raiz.Position
	local fuente = fuenteDe(c)
	-- La escuela del daño de la zona: la del arma al lanzar (snapshot).
	local escuela: Escuela = escuelaDe(c) or "Magico"
	ZonasCombate.Crear({
		Duenio = c,
		Centro = centro,
		Radio = hab.Radio or 25,
		Duracion = (FICHAS[hab.Id].Debuff :: any).Duracion,
		Intervalo = K.Intervalo,
		Nombre = hab.Id,
		Color = Color3.fromRGB(200, 80, 220),
		AlPulso = function(_enemigos: { Combatiente }, _zona: any)
			if not CombatManager.EstaVivo(c) then
				return
			end
			local t = ahora()
			for _, o in enemigosVisibles(c, centro, hab.Radio or 25, K.AlturaMaxima, K.MaxObjetivos) do
				if o.Modelo:GetAttribute("Invulnerable") == true then
					continue
				end
				golpear(c, o, hab, escuela, K.DanioBase, K.DanioFactor)
				local jefe = CombatManager.EsJefe(o)
				local e = estadoDe(o, true) :: Estado
				EstadosBardo.AplicarDebuff(
					e,
					hab.Id,
					fuente,
					t,
					K.Persistencia,
					-(if jefe then K.DefensaJefe else K.Defensa)
				)
				CombatManager.AplicarEfecto(
					c,
					o,
					{ Tipo = "Ralentizar", Porcentaje = K.Lentitud, Duracion = K.Persistencia },
					hab.Id
				)
				-- PvP: el cliente del afectado invierte su lectura de controles
				-- mientras dure (cosmético). La penalización real y verificable
				-- es la lentitud del servidor de arriba: omitir el visual no la
				-- evita. docs/bardo-bufon.md §3.8.
				if o.Player then
					o.Modelo:SetAttribute("ControlesInvertidosHasta", t + K.Persistencia)
				end
				publicar(o)
			end
		end,
	})
end

------------------------------------------------------------------------
-- Mantenimiento: vencimientos, regeneración, vida máxima
------------------------------------------------------------------------

local acumulado = 0
local function tick(dt: number)
	acumulado += dt
	if acumulado < 0.25 then
		return
	end
	acumulado = 0
	local t = ahora()
	for c, e in estados do
		if not CombatManager.EstaVivo(c) then
			continue
		end
		local vencidos = EstadosBardo.Purgar(e, t)
		local recalcular = false
		for _, b in vencidos do
			local ejes = EJES[b.SkillId]
			if ejes and ejes.VidaMaxima then
				recalcular = true
			end
		end
		-- Regeneración (Oda): 1 % de la vida máxima por tick, sin pasarla.
		for skillId, n in EstadosBardo.TicksRegen(e, t) do
			local ejes = EJES[skillId]
			local pct = if ejes then ejes.RegenVida or 0 else 0
			if pct > 0 then
				CombatManager.Curar(c, c, c.Humanoid.MaxHealth * pct / 100 * n)
			end
		end
		local p = c.Player
		-- Venció la Sinfonía Celestial: la vida máxima vuelve, con el mismo
		-- porcentaje de vida (RecalcularJugador: nunca mata ni cura de más).
		if recalcular and p then
			CombatManager.RecalcularJugador(p)
		end
		publicar(c)
		if EstadosBardo.Vacio(e) then
			estados[c] = nil
		end
	end
end

------------------------------------------------------------------------
-- Inicio
------------------------------------------------------------------------

function BardoBufonManager.Init()
	assert(not iniciado, "BardoBufonManager.Init() se llamó dos veces")
	iniciado = true

	CombatManager.RegistrarModificadores(MODIFICADORES)

	CombatManager.RegistrarEspecial("BardoBuff", { Puede = puedeBuff, Hacer = aplicarBuff })
	CombatManager.RegistrarEspecial("BardoDebuff", { Puede = puedeDebuff, Hacer = aplicarDebuff })
	CombatManager.RegistrarEspecial("BardoDanio", { Puede = puedeDanio, Hacer = danioAdaptativo })

	-- Corte Armónico: crítico seguro si el objetivo conserva un debuff real del
	-- Bufón al impactar (no sube la probabilidad global ni ignora escudos).
	CombatManager.RegistrarModificadorGolpe(function(_fuente: Combatiente, objetivo: Combatiente, hab: Habilidad?)
		if hab and hab.Id == "CorteArmonico" then
			local e = estados[objetivo]
			if e and EstadosBardo.TieneAlguno(e, ahora(), BUFON) then
				return 1, true
			end
		end
		return 1, false
	end)

	AccionesClase.Registrar(CLASE, "CambiarPostura", cambiarPostura, B.EsperaPostura)
	AccionesClase.Registrar(CLASE, "CancelarCanal", function(player: Player, _dato: unknown)
		local c = CombatManager.DeJugador(player)
		if c then
			cancelarCanal(c, "Cancelaste la Danza.")
		end
	end)

	-- Muerte: se vacían sus buffs, escudos y debuffs del Bardo (como las auras
	-- del motor) y se corta su canal.
	CombatManager.Murio:Connect(function(c: Combatiente)
		local e = estados[c]
		if e then
			EstadosBardo.Vaciar(e)
			publicar(c)
			estados[c] = nil
		end
		if canales[c] then
			canales[c] = nil
			c.Modelo:SetAttribute("CanalBardo", nil)
		end
	end)

	-- Reaparecer o cambiar de clase: postura inicial segura (sin DataStore).
	CombatManager.JugadorListo:Connect(function(player: Player)
		fijarPostura(player, BardoBufonConfig.PosturaInicial)
	end)
	local function vigilarClase(player: Player)
		player:GetAttributeChangedSignal("Clase"):Connect(function()
			fijarPostura(player, BardoBufonConfig.PosturaInicial)
			local c = CombatManager.DeJugador(player)
			if c and canales[c] then
				cancelarCanal(c, "Cambiaste de clase.")
			end
		end)
	end
	for _, player in Players:GetPlayers() do
		vigilarClase(player)
	end
	Players.PlayerAdded:Connect(vigilarClase)
	Players.PlayerRemoving:Connect(function(player: Player)
		posturas[player] = nil
		ultimoCambio[player] = nil
	end)

	RunService.Heartbeat:Connect(tick)
end

return BardoBufonManager
