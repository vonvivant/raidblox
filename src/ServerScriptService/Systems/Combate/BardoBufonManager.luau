--!strict
-- BardoBufonManager: las mecánicas del Bardo y Bufón (docs/bardo-bufon.md).
--
-- No es un sistema de habilidades paralelo: las 30 entran por CombatManager
-- (barras, maná, recarga, objetivo, rango, línea de visión) y acá solo están
-- sus especiales (`BardoBuff`, `BardoDebuff`, `BardoDanio`) y los
-- modificadores que el motor consulta (CombatManager.RegistrarModificadores).
--
-- Autoridad: todo lo decide el servidor. El cliente pide la habilidad, el
-- objetivo; quién recibe, cuánto, cuánto dura, la escuela del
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
local MedidorRendimiento = require(ReplicatedStorage.Modules.MedidorRendimiento)
local ReglasBardo = require(ReplicatedStorage.Modules.ReglasBardo)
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

local B = BardoBufonConfig.Balance
local FICHAS = BardoBufonConfig.Fichas
local DURACION = B.DuracionBuff
local CLASE = "BardoBufon"

local BardoBufonManager = {}

local EJES = ReglasBardo.Ejes
local NOMBRES: { [string]: string } = {}
for _, h in BardoBufonConfig.Habilidades do
	NOMBRES[h.Id] = h.Nombre
end

local estados: { [Combatiente]: Estado } = setmetatable({}, { __mode = "k" }) :: any
local publicados: { [Combatiente]: string } = setmetatable({}, { __mode = "k" }) :: any
-- Silencio selectivo (Imitación Burlesca) en PvP: ventana de inmunidad.
local silencioInmune: { [Combatiente]: number } = setmetatable({}, { __mode = "k" }) :: any

type Canal = {
	Id: number,
	Hab: Habilidad,
	Cobro: number?, -- el cobro de ESTA ejecución (CombatManager.UltimoCobro)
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

-- Diagnóstico opcional (hito K.6), mismo patrón que el Summoner y el Arquero.
-- Apagado por defecto; apagado no cuenta nada (una comparación de booleano):
--   workspace:SetAttribute("DiagnosticoBardo", true)
-- escribe en F9 → Server una línea cada 5 s con: estados vivos, buffs y
-- debuffs anotados, llamadas a los modificadores por golpe, resultados de
-- debuffs (aplicado, refrescado, resistido, bloqueado), pulsos de canal y de
-- Caos, y marcas de inversión de controles. `diag` se refresca en el tick
-- (no se lee el atributo en cada golpe).
local ATRIBUTO_DIAGNOSTICO = "DiagnosticoBardo"
local medidor = MedidorRendimiento.Nuevo(5)
local diag = false
-- Claves fijas: sin armar strings por debuff con el diagnóstico apagado.
local CLAVE_DEBUFF: { [string]: string } = {
	Aplicado = "debuff_aplicado",
	Refrescado = "debuff_refrescado",
	Resistido = "debuff_resistido",
	Bloqueado = "debuff_bloqueado",
	Invalido = "debuff_invalido",
}
local function contar(clave: string, n: number?)
	if diag then
		MedidorRendimiento.Sumar(medidor, clave, n or 1)
	end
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

-- Primera pieza de mundo (no de un personaje) entre `desde` y `desde + dir`.
-- Un personaje en el medio NO es pared, pero tampoco la tapa: se lo excluye y
-- se sigue buscando detrás (revisión del hito J). Como mucho 8 personajes.
local function primeraPared(desde: Vector3, dir: Vector3, excluir: { Instance }): RaycastResult?
	local lista = table.clone(excluir)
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

-- ¿Hay una pared entre dos puntos? (los modelos de `excluir` no cuentan)
local function pared(desde: Vector3, hasta: Vector3, excluir: { Instance }): boolean
	return primeraPared(desde, hasta - desde, excluir) ~= nil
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

-- Escuela del daño del Bardo ahora (nil = el arma no sirve).
local function escuelaDe(c: Combatiente): Escuela?
	local p = c.Player
	-- Solo un Bardo: una serie o una zona que sigue después de cambiar de
	-- clase no pega más (revisión del hito J).
	if not p then
		return nil
	end
	local datos = DataManager.GetData(p)
	if not datos or datos.Clase ~= CLASE then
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
-- Sin posturas (hito L): los Cantos y Bailes se usan directo desde la barra.
-- `CambiarPostura` de un cliente viejo o modificado se ignora sin efectos.
------------------------------------------------------------------------

local function posturaObsoleta(_player: Player, _dato: unknown)
	-- Nada: no cambia estado, no toca buffs, no cobra, no lanza habilidades.
end

------------------------------------------------------------------------
-- Party: snapshot autoritativo de receptores
------------------------------------------------------------------------

-- Todo Canto/Baile afecta SIEMPRE al Bardo vivo (también sin Party) y a
-- cualquier miembro válido de su Party, independientemente de raza, clase,
-- profesión, arma o afinidad. Solo se mantienen restricciones de mundo:
-- aliados, misma instancia, alcance, altura, visión y personajes vivos.
-- El servidor selecciona destinatarios, nunca el cliente.
local function receptores(c: Combatiente): { Combatiente }
	local p = c.Player
	if not p then
		return {}
	end
	-- Los candidatos los arma el servidor con lo que él sabe, en el mismo
	-- instante (sin ceder el hilo); la regla es ReglasBardo.Receptores (pura y
	-- probada): el Bardo vivo siempre, una sola vez, aunque no tenga grupo ni
	-- AliadosEnRadio lo enumere; y los de su grupo vivos, aliados, de su
	-- instancia, a su piso, en el radio y con línea de visión. Sin mirar raza,
	-- clase, arma ni afinidad: esos datos ni entran.
	local miembros: { [Player]: boolean } = { [p] = true }
	for _, m in GrupoManager.MiembrosDe(p) do
		miembros[m] = true
	end
	local origen = c.Raiz.Position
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
			Aliado = true, -- AliadosEnRadio ya sacó a los rivales
			Distancia = (o.Raiz.Position - origen).Magnitude,
			DeltaAltura = o.Raiz.Position.Y - origen.Y,
			-- La pared solo se calcula para miembros (nadie más puede recibir).
			Visible = o == c or (miembro and not pared(origen, o.Raiz.Position, { c.Modelo, o.Modelo })),
		})
	end
	sumar(c)
	for _, o in CombatManager.AliadosEnRadio(c, origen, B.RadioBuffParty) do
		sumar(o)
	end
	return ReglasBardo.Receptores(candidatos, B.RadioBuffParty, B.AlturaBuffParty) :: { Combatiente }
end

------------------------------------------------------------------------
-- Modificadores que consulta el motor (la lógica pura está en ReglasBardo)
------------------------------------------------------------------------

-- Escuela que cuenta para una habilidad del propio Bardo (la de su arma):
-- solo se calcula para sus ataques adaptativos.
local function escuelaPropia(c: Combatiente, hab: Habilidad): string?
	local f = FICHAS[hab.Id]
	if f and f.Pilar == "Danio" then
		return escuelaDe(c)
	end
	return nil
end

local SIN_EFECTOS: { { Nombre: string, Hasta: number, Bueno: boolean } } = table.freeze({}) :: any

local MODIFICADORES: CombatManager.Modificadores = {
	Stat = function(c: Combatiente, stat: HabilidadTipos.Stat): number
		contar("modificadores")
		local e = estados[c]
		if not e then
			return 0
		end
		local tope = if c.Player then nil else B.TopeDefensaBufon[CombatManager.Jerarquia(c)]
		return ReglasBardo.Stat(e, ahora(), stat, tope)
	end,
	Defensa = function(c: Combatiente, escuela: string): number
		return ReglasBardo.Defensa(estados[c], ahora(), escuela)
	end,
	Critico = function(c: Combatiente, escuela: string): number
		return ReglasBardo.Critico(estados[c], ahora(), escuela)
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
		return ReglasBardo.Fallo(estados[fuente], ahora())
	end,
	Infligido = function(fuente: Combatiente, _objetivo: Combatiente, escuela: string): number
		contar("modificadores")
		return ReglasBardo.Infligido(estados[fuente], ahora(), escuela)
	end,
	Recibido = function(objetivo: Combatiente, escuela: string): number
		contar("modificadores")
		return ReglasBardo.Recibido(estados[objetivo], ahora(), escuela)
	end,
	Absorber = function(objetivo: Combatiente, escuela: string, cantidad: number): number
		contar("modificadores")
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
		local e = estados[c]
		return if e then ReglasBardo.Cadencia(e, ahora(), hab, escuelaPropia(c, hab)) else 1
	end,
	Casteo = function(c: Combatiente): number
		return ReglasBardo.Casteo(estados[c], ahora())
	end,
	Costo = function(c: Combatiente, hab: Habilidad): number
		local e = estados[c]
		return if e then ReglasBardo.Costo(e, ahora(), hab, escuelaPropia(c, hab)) else 1
	end,
	Recarga = function(c: Combatiente, hab: Habilidad): number
		local e = estados[c]
		return if e then ReglasBardo.Recarga(e, ahora(), hab, escuelaPropia(c, hab)) else 1
	end,
	RegenMana = function(c: Combatiente): number
		return ReglasBardo.RegenMana(estados[c], ahora())
	end,
	VidaMaxima = function(c: Combatiente): number
		return ReglasBardo.VidaMaxima(estados[c], ahora())
	end,
	CuraRecibida = function(c: Combatiente): number
		return ReglasBardo.CuraRecibida(estados[c], ahora())
	end,
	Empuje = function(c: Combatiente): number
		return ReglasBardo.Empuje(estados[c], ahora())
	end,
	Restriccion = function(c: Combatiente, hab: Habilidad): string?
		local canal = canales[c]
		local e = estados[c]
		if not e and not canal then
			return nil
		end
		return ReglasBardo.Restriccion(e, ahora(), hab, if canal then canal.Hab.Id else nil, escuelaPropia(c, hab))
	end,
	Efectos = function(c: Combatiente): { { Nombre: string, Hasta: number, Bueno: boolean } }
		local e = estados[c]
		if not e then
			return SIN_EFECTOS
		end
		local salida: { { Nombre: string, Hasta: number, Bueno: boolean } } = {}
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
			-- El Caos es un debuff del Bufón: purificarlo restaura los controles.
			if c.Modelo:GetAttribute("CaosBardoHasta") ~= nil then
				c.Modelo:SetAttribute("CaosBardoHasta", nil)
			end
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
	if not p or not f or not f.Ejes then
		return "Solo un Bardo puede usarla."
	end
	-- Cantos y Bailes siempre están permitidos solo o en cualquier Party.
	-- No comprobar número de compañeros, afinidad, raza, arma ni clase.
	-- El motor ya validó requisitos legítimos como maná, GCD, recarga,
	-- silencio, estados y clase; el Bardo vivo siempre recibe su propio buff.
	return nil
end

local function aplicarBuff(c: Combatiente, hab: Habilidad)
	local f = FICHAS[hab.Id]
	local ejes = f.Ejes
	if not ejes then
		return
	end
	local t = ahora()
	local fuente = fuenteDe(c)
	for _, o in receptores(c) do
		local e = estadoDe(o, true) :: Estado
		local vidaAntes = EstadosBardo.Eje(e, t, "VidaMaxima", EJES, B.Topes)
		EstadosBardo.AplicarBuff(e, hab.Id, fuente, t, DURACION)
		-- Escudos: reserva del 25 % de la vida máxima al aplicar (la Sinfonía
		-- Celestial, de la ORIGINAL, sin su propio +20 %). ReglasBardo.Escudos.
		local escF, escM = ReglasBardo.Escudos(hab.Id, o.Humanoid.MaxHealth, o.Stats.VidaMax)
		if escF > 0 then
			EstadosBardo.DarEscudo(e, hab.Id, fuente, "Fisico", escF, t, DURACION)
		end
		if escM > 0 then
			EstadosBardo.DarEscudo(e, hab.Id, fuente, "Magico", escM, t, DURACION)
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
	if casteo and ReglasBardo.EsMagicaOVerbal(casteo.Habilidad) then
		CombatManager.AplicarEfecto(c, o, { Tipo = "Interrumpir" }, "ImitacionBurlesca")
	end
	local canal = canales[o]
	if canal then
		BardoBufonManager.CancelarCanal(o, "Te imitaron: se cortó la Danza.")
	end
end

local cancelarCanal: (c: Combatiente, motivo: string, causa: ReglasBardo.MotivoCorte?) -> ()

-- Resultado del último debuff aplicado, para las pruebas de Studio y el
-- diagnóstico: "Aplicado", "Refrescado", "Resistido", "Bloqueado", "Invalido".
local ultimoResultado: { [Combatiente]: string } = setmetatable({}, { __mode = "k" }) :: any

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
	local id = hab.Id
	-- K.2: qué pasaría con el control antes de aplicar nada. Un debuff
	-- resistido o bloqueado NO queda anotado (el Corte Armónico no lo usa).
	local tipo = ReglasBardo.Controles[id] or "Silenciar"
	local resultado = ReglasBardo.ClasificarDebuff(id, CombatManager.ResultadoControl(o, tipo))
	if resultado == "Invalido" or resultado == "Bloqueado" then
		-- Ya se validó antes de cobrar; si cambió en el mismo instante, se devuelve.
		CombatManager.Reembolsar(c, hab)
		CombatManager.Anunciar(o, if resultado == "Bloqueado" then "Protegido" else "Inválido")
		ultimoResultado[c] = resultado
		return
	end
	CombatManager.AgresionPvP(c, o)
	if resultado ~= "Aplicado" then
		contar(CLAVE_DEBUFF[resultado] or "debuff_otro")
	end
	if resultado == "Resistido" then
		-- Cuenta el intento (como cualquier control contra un inmune).
		CombatManager.Anunciar(o, "Resistido")
		ultimoResultado[c] = resultado
		CombatManager.EmitirVisual(o.Raiz.Position, "Impacto", o.Modelo, id)
		return
	end
	local t = ahora()
	local fuente = fuenteDe(c)
	local e = estadoDe(o, true) :: Estado
	local refrescado = false
	if id == "ZancadillaGrotesca" then
		CombatManager.AplicarEfecto(
			c,
			o,
			{ Tipo = "Ralentizar", Porcentaje = d.Magnitud or 30, Duracion = d.Duracion },
			id
		)
		local _anotado, r = EstadosBardo.AplicarDebuff(e, id, fuente, t, d.Duracion, d.Magnitud)
		refrescado = r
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
				ultimoResultado[c] = "Resistido"
				publicar(o)
				return
			end
			local nuevo, r = EstadosBardo.AplicarDebuff(e, id, fuente, t, dur)
			refrescado = r
			silencioInmune[o] = nuevo.Hasta + ClassConfig.InmunidadAturdir
		else
			-- Un NPC no distingue hechizos de golpes: silencio del motor, jefes
			-- a la mitad. Solo se anota si el silencio entró.
			if not CombatManager.Silenciar(o, d.Duracion, { ReduccionJefes = true, Rendimientos = true }) then
				ultimoResultado[c] = "Resistido"
				publicar(o)
				return
			end
			local _anotado, r = EstadosBardo.AplicarDebuff(e, id, fuente, t, d.Duracion)
			refrescado = r
		end
		interrumpirMagia(c, o)
	elseif id == "BanqueteBufon" then
		-- El Banquete como un todo solo lo frena una fase protegida; su silencio
		-- y su desarme respetan cada uno su inmunidad.
		local fila = B.Banquete[rangoDe(o)] or B.Banquete.Comun
		local dur = d.Duracion
		CombatManager.Silenciar(o, dur * fila.Silencio, { Rendimientos = true })
		if fila.Desarme then
			CombatManager.Desarmar(o, dur)
		end
		local nuevo, r = EstadosBardo.AplicarDebuff(e, id, fuente, t, dur, -fila.Defensa)
		refrescado = r
		nuevo.Extra = fila.CuraRecibida
		if canales[o] then
			cancelarCanal(o, "El Banquete te cortó la Danza.")
		end
	else
		-- Burla (precisión), Risa (vulnerabilidad), Broma (defensa), Finta.
		local _anotado, r = EstadosBardo.AplicarDebuff(e, id, fuente, t, d.Duracion, d.Magnitud)
		refrescado = r
	end
	ultimoResultado[c] = if refrescado then "Refrescado" else "Aplicado"
	contar(CLAVE_DEBUFF[ultimoResultado[c]] or "debuff_otro")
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
-- Generación de clase al lanzar: un golpe en vuelo se corta si el jugador
-- cambió de clase en el medio, aunque haya vuelto a Bardo (revisión L.11).
local function generacionDe(c: Combatiente): number
	local p = c.Player
	return if p then CombatManager.GeneracionClase(p) else 0
end

local function serie(c: Combatiente, o: Combatiente, hab: Habilidad, golpes: number, intervalo: number)
	local dan = FICHAS[hab.Id].Danio :: any
	local alcance = hab.Rango + ClassConfig.ToleranciaRango
	local generacion = generacionDe(c)
	local function golpe(i: number)
		if not CombatManager.PuedeActuar(c) or CombatManager.Desarmado(c) or generacionDe(c) ~= generacion then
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
		local function enCono(x: Combatiente): boolean
			return ReglasBardo.EnCono(origen, frente, B.Ondas.MedioAngulo, B.Ondas.Alcance, 8, x.Raiz.Position)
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
	local largo = B.Finale.Largo
	local r = primeraPared(origen, dir * largo, { c.Modelo })
	if r then
		largo = (r.Position - origen).Magnitude
	end
	local generacion = generacionDe(c)
	local function descarga(i: number)
		if not CombatManager.PuedeActuar(c) or CombatManager.Desarmado(c) or generacionDe(c) ~= generacion then
			return
		end
		local escuela: Escuela? = escuelaDe(c)
		if not escuela then
			return
		end
		-- En el pasillo, con línea de visión desde el Bardo, los más cercanos
		-- primero y como mucho MaxObjetivos.
		local dentro: { { O: Combatiente, A: number } } = {}
		for _, o in CombatManager.EnemigosEnRadio(c, origen + dir * (largo / 2), largo / 2 + B.Finale.Ancho) do
			local a = ReglasBardo.EnPasillo(origen, dir, largo, B.Finale.Ancho, 8, o.Raiz.Position)
			if
				a
				and CombatManager.PuedeImpactar(c, o)
				and not pared(origen, o.Raiz.Position, { c.Modelo, o.Modelo })
			then
				table.insert(dentro, { O = o, A = a })
			end
		end
		table.sort(dentro, function(x, y): boolean
			return x.A < y.A
		end)
		for n, x in dentro do
			if n > B.Finale.MaxObjetivos then
				break
			end
			golpear(c, x.O, hab, escuela, dan.Base, dan.Factor)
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

cancelarCanal = function(c: Combatiente, motivo: string, causa: ReglasBardo.MotivoCorte?)
	local canal = canales[c]
	if not canal then
		return -- ya cortada: una segunda cancelación no devuelve nada
	end
	canales[c] = nil
	-- Retorno definido (L.11): cancelada antes del primer pulso siguiendo
	-- Bardo, se devuelve lo cobrado por ESTA ejecución (maná y recarga);
	-- después del primer pulso, al cambiar de clase, al morir o al irse, nada.
	-- CombatManager.Reembolsar además rechaza un cobro de otra clase o
	-- generación, de un muerto o de un desconectado (doble llave).
	local p = c.Player
	local efectiva: ReglasBardo.MotivoCorte = if p and p.Parent == nil then "Desconexion" else causa or "Interrumpido"
	if ReglasBardo.ReembolsoCanal(canal.Pulsos, efectiva) then
		CombatManager.Reembolsar(c, canal.Hab, canal.Cobro)
	end
	CombatManager.Anunciar(c, motivo)
	c.Modelo:SetAttribute("CanalBardo", nil)
end

function BardoBufonManager.CancelarCanal(c: Combatiente, motivo: string)
	cancelarCanal(c, motivo, "Interrumpido")
end

-- ¿El jugador de `c` sigue siendo Bardo según su perfil? (Un pulso de una
-- Danza de antes de cambiar de clase no hace nada.)
local function sigueBardo(c: Combatiente): boolean
	local p = c.Player
	local datos = if p then DataManager.GetData(p) else nil
	return datos ~= nil and datos.Clase == "BardoBufon"
end

function BardoBufonManager.IniciarCanal(c: Combatiente, hab: Habilidad)
	contadorCanal += 1
	local id = contadorCanal
	local canal: Canal = {
		Id = id,
		Hab = hab,
		Cobro = CombatManager.UltimoCobro(c, hab.Id),
		Origen = c.Raiz.Position,
		Pulsos = 0,
		Golpeados = {},
	}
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
		if not sigueBardo(c) then
			cancelarCanal(c, "Cambiaste de clase: se cortó la Danza.", "CambioClase")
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
		contar("pulsos_canal")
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
	local duracion = (FICHAS[hab.Id].Debuff :: any).Duracion
	-- Ningún estado del Caos pasa del final de la zona más una persistencia.
	local finEstados = ahora() + duracion + K.Persistencia
	ZonasCombate.Crear({
		Duenio = c,
		Centro = centro,
		Radio = hab.Radio or 25,
		Duracion = duracion,
		Intervalo = K.Intervalo,
		Nombre = hab.Id,
		Color = Color3.fromRGB(200, 80, 220),
		AlPulso = function(_enemigos: { Combatiente }, _zona: any)
			if not CombatManager.EstaVivo(c) then
				return
			end
			local t = ahora()
			contar("pulsos_caos")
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
				-- Lo que es CONTROL (lentitud e inversión) respeta la inmunidad a
				-- control; el daño y la defensa, no (hito K.2/K.3).
				if CombatManager.ResultadoControl(o, "Ralentizar") == "Aplicable" then
					CombatManager.AplicarEfecto(
						c,
						o,
						{ Tipo = "Ralentizar", Porcentaje = K.Lentitud, Duracion = K.Persistencia },
						hab.Id
					)
					-- PvP (hito K.3): el SERVIDOR decide quién queda con los controles
					-- invertidos y hasta cuándo (`CaosBardoHasta`, hora del servidor,
					-- nunca más allá del fin de la zona). El cliente legítimo invierte
					-- su vector de movimiento mientras siga vigente (BardoBufonUI +
					-- ControlCaos). El servidor no puede ver qué tecla se apretó: un
					-- cliente modificado podría no invertir, por eso la lentitud, la
					-- defensa y el daño de arriba siguen siendo la penalización
					-- autoritativa. docs/bardo-bufon.md §3.8.
					if o.Player then
						o.Modelo:SetAttribute("CaosBardoHasta", math.min(t + K.Persistencia, finEstados))
						contar("marcas_inversion")
					end
				else
					CombatManager.Anunciar(o, "Resistido")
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
	diag = Workspace:GetAttribute(ATRIBUTO_DIAGNOSTICO) == true
	if diag then
		local n, buffs, debuffs = 0, 0, 0
		for _, e in estados do
			n += 1
			buffs += EstadosBardo.CantidadBuffs(e)
			for _ in e.Debuffs do
				debuffs += 1
			end
		end
		MedidorRendimiento.Maximo(medidor, "estados", n)
		MedidorRendimiento.Maximo(medidor, "buffs", buffs)
		MedidorRendimiento.Maximo(medidor, "debuffs", debuffs)
		local linea = MedidorRendimiento.Frame(medidor, os.clock())
		if linea then
			print(`[Bardo] diagnóstico: {linea}`)
		end
	end
	-- La escuela del arma del Bardo, para su panel (la decide el servidor).
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("Clase") == CLASE then
			local c = CombatManager.DeJugador(player)
			local escuela = if c then escuelaDe(c) else nil
			if player:GetAttribute("EscuelaBardo") ~= escuela then
				player:SetAttribute("EscuelaBardo", escuela)
			end
		end
	end
	for c, e in estados do
		if not CombatManager.EstaVivo(c) then
			continue
		end
		-- Caos: la marca de inversión se borra al vencer, o antes si el
		-- afectado ganó inmunidad a control (revisión del hito K).
		local caos = c.Modelo:GetAttribute("CaosBardoHasta")
		if
			typeof(caos) == "number"
			and (caos <= t or CombatManager.ResultadoControl(c, "Ralentizar") ~= "Aplicable")
		then
			c.Modelo:SetAttribute("CaosBardoHasta", nil)
		end
		-- Fase protegida de un encuentro: los debuffs del Bufón no la cruzan.
		if c.Modelo:GetAttribute("Invulnerable") == true and next(e.Debuffs) then
			EstadosBardo.QuitarDebuffs(e)
			if c.Modelo:GetAttribute("CaosBardoHasta") ~= nil then
				c.Modelo:SetAttribute("CaosBardoHasta", nil)
			end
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

	-- Fichas completas antes de registrar nada: una ficha rota fallaría dentro
	-- de `Hacer`, después de cobrar (revisión del hito J).
	for _, h in BardoBufonConfig.Habilidades do
		local f = FICHAS[h.Id]
		assert(f, `{h.Id} sin ficha`)
		assert(f.Pilar ~= "Danio" or f.Danio ~= nil, `{h.Id} sin daño`)
		assert(f.Pilar ~= "Bufon" or f.Debuff ~= nil, `{h.Id} sin debuff`)
		assert((f.Pilar ~= "Canto" and f.Pilar ~= "Baile") or f.Ejes ~= nil, `{h.Id} sin ejes`)
	end
	CombatManager.RegistrarModificadores(MODIFICADORES)

	CombatManager.RegistrarEspecial("BardoBuff", { Puede = puedeBuff, Hacer = aplicarBuff })
	CombatManager.RegistrarEspecial("BardoDebuff", { Puede = puedeDebuff, Hacer = aplicarDebuff })
	CombatManager.RegistrarEspecial("BardoDanio", { Puede = puedeDanio, Hacer = danioAdaptativo })

	-- Corte Armónico: crítico seguro si el objetivo conserva un debuff real del
	-- Bufón al impactar (no sube la probabilidad global ni ignora escudos).
	CombatManager.RegistrarModificadorGolpe(function(_fuente: Combatiente, objetivo: Combatiente, hab: Habilidad?)
		if hab and hab.Id == "CorteArmonico" then
			if ReglasBardo.CriticoCorte(estados[objetivo], ahora()) then
				return 1, true
			end
		end
		return 1, false
	end)

	-- Acción obsoleta con su propio reloj: un cliente viejo que la mande no
	-- cambia nada ni gasta el turno compartido de AccionClase (que demoraría
	-- «Cancelar Danza»).
	AccionesClase.Registrar("BardoBufon", "CambiarPostura", posturaObsoleta, 0.5)
	AccionesClase.Registrar("BardoBufon", "CancelarCanal", function(player: Player, _dato: unknown)
		local c = CombatManager.DeJugador(player)
		if c then
			cancelarCanal(c, "Cancelaste la Danza.", "Manual")
		end
	end, 0.3)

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
		-- Muerto: nada del Caos sigue (el personaje nuevo nace sin atributo).
		if c.Modelo:GetAttribute("CaosBardoHasta") ~= nil then
			c.Modelo:SetAttribute("CaosBardoHasta", nil)
		end
	end)

	-- Cambiar de clase corta la Danza de la Muerte SIN reembolso (L.11):
	-- antes de cambiar la clase, en el mismo hilo (gancho de CombatManager),
	-- y, como red, al cambiar el atributo `Clase`.
	CombatManager.RegistrarCambioClase(function(_player: Player, c: Combatiente?)
		if c and canales[c] then
			cancelarCanal(c, "Cambiaste de clase: se cortó la Danza.", "CambioClase")
		end
	end)
	local function vigilarClase(player: Player)
		player:GetAttributeChangedSignal("Clase"):Connect(function()
			local c = CombatManager.DeJugador(player)
			if c and canales[c] then
				cancelarCanal(c, "Cambiaste de clase: se cortó la Danza.", "CambioClase")
			end
		end)
	end
	for _, player in Players:GetPlayers() do
		vigilarClase(player)
	end
	Players.PlayerAdded:Connect(vigilarClase)

	RunService.Heartbeat:Connect(tick)
end

return BardoBufonManager
