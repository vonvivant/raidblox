--!strict
-- ChamanManager: las 30 habilidades del Chamán (orden del 22/12,
-- docs/chaman.md). Maldiciones, control y tótems destructibles.
--
-- Nada paralelo: el motor (CombatManager) valida objetivo, alcance, PvP,
-- instancia, costo, recarga, casteo y estado; aplica aturdir, inmovilizar,
-- silenciar, desarmar, cegar, ralentizar, empujar y daño; y consulta los
-- modificadores que este módulo registra (defensa efectiva, daño infligido,
-- regeneración, casteo, críticos recibidos, curas externas, sigilo,
-- restricciones). Los tótems son combatientes reales del motor
-- (RegistrarInvocacion: vida, daño por la tubería común, PvP del dueño) y
-- sus pulsos y los campos usan el planificador compartido (ZonasCombate).
--
-- Estado temporal, nunca persistente: maldiciones, tótems, campos, canal,
-- Avatar y Legado viven en tablas de este módulo y vencen solos; morir,
-- salir o cambiar de clase los limpia. Las recargas largas las guarda el
-- motor, como las de cualquier clase.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ChamanConfig = require(ReplicatedStorage.Configs.ChamanConfig)
local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local Geometria = require(ReplicatedStorage.Modules.Geometria)
local ReglasChaman = require(ReplicatedStorage.Modules.ReglasChaman)
local CombatManager = require(script.Parent.CombatManager)
local Desplazamiento = require(script.Parent.Desplazamiento)
local ZonasCombate = require(script.Parent.ZonasCombate)
local DataManager = require(script.Parent.Parent.DataManager)
local GrupoManager = require(script.Parent.Parent.GrupoManager)

type Combatiente = CombatManager.Combatiente
type Habilidad = ClassConfig.Habilidad
type Entrada = ReglasChaman.Entrada
type Zona = ZonasCombate.Zona

local CLASE = ChamanConfig.ClaseId
local B = ChamanConfig.Balance
local H = B.Habilidad :: { [string]: any }
local TOTEMS = ChamanConfig.Totems

local VERDE = Color3.fromRGB(90, 200, 120)
local HUMO = Color3.fromRGB(70, 50, 90)

local Manager = {}
local iniciado = false

local function ahora(): number
	return CombatManager.Ahora()
end

local function esChaman(p: Player?): boolean
	local datos = p and DataManager.GetData(p)
	return datos ~= nil and datos.Clase == CLASE
end
Manager.EsChaman = esChaman

local function aviso(c: Combatiente, texto: string)
	CombatManager.Anunciar(c, texto)
end

------------------------------------------------------------------------
-- Maldiciones (estados temporales sobre estadísticas DERIVADAS)
------------------------------------------------------------------------

-- Tipos: DefFisico, DefMagico, InfFisico, InfMagico, Regen, CasteoLento
-- (factores < 1); y estados sí/no guardados como factor 0: Neutralizar,
-- BloqueaCura, Marca, Anulado, Juicio. Cada fuente (jugador + habilidad)
-- renueva SU entrada; entre fuentes vale la más fuerte (ReglasChaman).
local maldiciones: { [Combatiente]: { [string]: { Entrada } } } = setmetatable({}, { __mode = "k" }) :: any
local orden = 0

local NOMBRES: { [string]: string } = {
	DefFisico = "Defensa física reducida",
	DefMagico = "Defensa mágica reducida",
	InfFisico = "Daño físico reducido",
	InfMagico = "Daño mágico reducido",
	Regen = "Regeneración de maná reducida",
	CasteoLento = "Casteo lento",
	Neutralizar = "Defensas invertidas",
	BloqueaCura = "Curación externa bloqueada",
	Marca = "Marcado",
	Anulado = "Anulado",
	Juicio = "Juicio de los Espíritus",
}

local function clave(c: Combatiente, idHabilidad: string): string
	local p = CombatManager.JugadorDe(c)
	return `{if p then p.UserId else 0}|{idHabilidad}`
end

local function poner(
	o: Combatiente,
	tipo: string,
	c: Combatiente,
	idHabilidad: string,
	factor: number,
	duracion: number
)
	local t = ahora()
	local porTipo = maldiciones[o]
	if not porTipo then
		porTipo = {}
		maldiciones[o] = porTipo
	end
	local lista = porTipo[tipo]
	if not lista then
		lista = {}
		porTipo[tipo] = lista
	end
	orden += 1
	ReglasChaman.Poner(lista, clave(c, idHabilidad), factor, t + duracion, t, orden)
end

local function vigente(o: Combatiente, tipo: string): (number, string?)
	local porTipo = maldiciones[o]
	local lista = porTipo and porTipo[tipo]
	if not lista then
		return 1, nil
	end
	return ReglasChaman.Vigente(lista, ahora())
end

local function activo(o: Combatiente, tipo: string): boolean
	return (vigente(o, tipo)) < 1
end

local function limpiarMaldiciones(o: Combatiente)
	maldiciones[o] = nil
end

-- Vulnerabilidad crítica: a quién (enemigo) y para qué Party (dueño).
type Vulnerable = { Hasta: number, Duenio: Player }
local vulnerables: { [Combatiente]: { Vulnerable } } = setmetatable({}, { __mode = "k" }) :: any

------------------------------------------------------------------------
-- Selección de objetivos
------------------------------------------------------------------------

-- Enemigos válidos del Chamán en un radio: atacables por el motor (bando,
-- PvP, instancia, visibles). Sin repetidos (un combatiente es un modelo).
local function enemigos(c: Combatiente, centro: Vector3, radio: number): { Combatiente }
	local lista: { Combatiente } = {}
	for _, o in CombatManager.EnemigosEnRadio(c, centro, radio) do
		if CombatManager.PuedeAtacarA(c, o) then
			table.insert(lista, o)
		end
	end
	return lista
end

local function enFase(o: Combatiente): boolean
	return o.Modelo:GetAttribute("Invulnerable") == true
end

------------------------------------------------------------------------
-- Avatar, Legado, canal
------------------------------------------------------------------------

local avatares: { [Combatiente]: number } = setmetatable({}, { __mode = "k" }) :: any
type Legado = { Hasta: number, Libro: ReglasChaman.Libro }
local legados: { [Combatiente]: Legado } = setmetatable({}, { __mode = "k" }) :: any
type Canal = { Hasta: number, Siguiente: number, Inicio: Vector3 }
local canales: { [Combatiente]: Canal } = setmetatable({}, { __mode = "k" }) :: any

local function enAvatar(c: Combatiente): boolean
	return (avatares[c] or 0) > ahora()
end

local function radio(c: Combatiente, base: number, admite: boolean): number
	return ReglasChaman.Radio(base, enAvatar(c), admite)
end

------------------------------------------------------------------------
-- Tótems: entidades reales con vida, en el planificador compartido
------------------------------------------------------------------------

type Totem = {
	Id: number,
	Creado: number,
	Hasta: number,
	Habilidad: string,
	Entidad: Combatiente,
	Zona: Zona?,
	Instancia: string?,
	RadioBase: number,
	Terminado: boolean,
}
type Registro = { Duenio: Combatiente, Totems: { Totem }, UltimaInvocacion: number }
local registros: { [Player]: Registro } = {}
local porEntidad: { [Combatiente]: Totem } = setmetatable({}, { __mode = "k" }) :: any
local siguienteId = 0
local carpeta: Folder? = nil

local function carpetaTotems(): Folder
	local f = carpeta
	if f and f.Parent then
		return f
	end
	local nueva = Instance.new("Folder")
	nueva.Name = "TotemsChaman"
	nueva:SetAttribute("Temporal", true) -- creada por el software, no es del mapa
	nueva.Parent = Workspace
	carpeta = nueva
	return nueva
end

local function registroDe(c: Combatiente): Registro?
	local p = c.Player
	if not p or not esChaman(p) then
		return nil
	end
	local r = registros[p]
	if r and r.Duenio == c then
		return r
	end
	local nuevo: Registro = { Duenio = c, Totems = {}, UltimaInvocacion = 0 }
	registros[p] = nuevo
	return nuevo
end

local function cupo(c: Combatiente): number
	return if enAvatar(c) then B.Totems.CupoAvatar else B.Totems.Cupo
end

-- Termina un tótem (idempotente): sin más pulsos, la entidad se va.
local function terminarTotem(t: Totem)
	if t.Terminado then
		return
	end
	t.Terminado = true
	local z = t.Zona
	if z then
		z.Hasta = 0 -- el planificador la cierra en su próximo paso
	end
	porEntidad[t.Entidad] = nil
	CombatManager.QuitarInvocacion(t.Entidad)
end

local function quitarDeRegistro(r: Registro, id: number)
	for i, t in r.Totems do
		if t.Id == id then
			table.remove(r.Totems, i)
			terminarTotem(t)
			return
		end
	end
end

local function limpiarTotems(p: Player)
	local r = registros[p]
	if not r then
		return
	end
	for _, t in r.Totems do
		terminarTotem(t)
	end
	table.clear(r.Totems)
	registros[p] = nil
end

local function modeloTotem(pos: Vector3, mayor: boolean, nombre: string): Model
	local m = Instance.new("Model")
	m.Name = nombre
	local alto = if mayor then 6 else 4
	local base = CFrame.new(pos + Vector3.new(0, alto / 2, 0))
	local nucleo = Instance.new("Part")
	nucleo.Name = "HumanoidRootPart"
	nucleo.Size = Vector3.new(1.6, alto, 1.6)
	nucleo.Transparency = 1
	nucleo.Anchored = true
	nucleo.CanCollide = false
	nucleo.CFrame = base
	nucleo.Parent = m
	local poste = Instance.new("Part")
	poste.Name = "Torso"
	poste.Size = Vector3.new(1.4, alto, 1.4)
	poste.Color = Color3.fromRGB(85, 60, 40)
	poste.Material = Enum.Material.Wood
	poste.Anchored = true
	poste.CanCollide = false
	poste.CFrame = base
	poste.Parent = m
	local cabeza = Instance.new("Part")
	cabeza.Name = "Head"
	cabeza.Size = Vector3.new(1.8, 1.2, 1.8)
	cabeza.Color = if mayor then HUMO else VERDE
	cabeza.Material = Enum.Material.Neon
	cabeza.Anchored = true
	cabeza.CanCollide = false
	cabeza.CFrame = base * CFrame.new(0, alto / 2 + 0.6, 0)
	cabeza.Parent = m
	local h = Instance.new("Humanoid")
	h.RequiresNeck = false
	h.BreakJointsOnDeath = false
	h.Parent = m
	m.PrimaryPart = nucleo
	m:SetAttribute("TotemChaman", true)
	return m
end

-- Lo que hace cada tótem en un pulso, sobre los enemigos de su radio.
local function pulsoTotem(t: Totem, duenio: Combatiente, lista: { Combatiente })
	local id = t.Habilidad
	local h = H[id]
	local P = B.Persistencia
	for _, o in lista do
		if not CombatManager.PuedeAtacarA(duenio, o) then
			continue
		end
		if id == "CHAMAN_001" then
			CombatManager.AplicarEfecto(
				duenio,
				o,
				{ Tipo = "Ralentizar", Porcentaje = h.Porcentaje, Duracion = P } :: any,
				id
			)
		elseif id == "CHAMAN_004" then
			if not enFase(o) then
				poner(o, "InfMagico", duenio, id, h.Factor, P)
				poner(o, "Regen", duenio, id, h.Regen, P)
				CombatManager.PublicarEfectos(o)
			end
		elseif id == "CHAMAN_009" then
			CombatManager.AplicarEfecto(
				duenio,
				o,
				{ Tipo = "Silenciar", Duracion = h.Silencio, ReduccionJefes = true } :: any,
				id
			)
		elseif id == "CHAMAN_013" then
			-- Una aplicación de 4 s; la siguiente, cuando vence (acotado).
			if not CombatManager.Desarmado(o) and not enFase(o) then
				CombatManager.Desarmar(o, h.Desarme)
			end
		elseif id == "CHAMAN_017" then
			CombatManager.AplicarEfecto(
				duenio,
				o,
				{ Tipo = "Ralentizar", Porcentaje = h.Porcentaje, Duracion = P } :: any,
				id
			)
			if not enFase(o) then
				poner(o, "DefFisico", duenio, id, h.Factor, P)
				CombatManager.PublicarEfectos(o)
			end
			-- La única fuente de daño del Chamán: leve, del tótem (la amenaza
			-- de los monstruos va a la entidad), por la tubería común.
			CombatManager.AplicarEfecto(
				t.Entidad,
				o,
				{
					Tipo = "Danio",
					Escuela = "Magico",
					Base = h.DanioBase,
					Escala = "Poder",
					Factor = h.DanioFactor,
				} :: any,
				id
			)
		elseif id == "CHAMAN_021" then
			if CombatManager.ResultadoControl(o, "Ralentizar") == "Aplicable" then
				CombatManager.RalentizarAtaques(o, id, h.Porcentaje, P)
			end
		end
	end
end

-- Plantar `n` tótems (1, o 2 los gemelos) en una sola decisión: salen los
-- más viejos que hagan falta y entran los nuevos sin ceder el hilo.
local function plantar(c: Combatiente, hab: Habilidad, centro: Vector3)
	local r = registroDe(c)
	if not r then
		return
	end
	local id = hab.Id
	local h = H[id]
	local n = if id == "CHAMAN_021" then 2 else 1
	local salen = ReglasChaman.Reemplazos(r.Totems :: any, cupo(c), n)
	if not salen then
		return
	end
	for _, quitar in salen do
		quitarDeRegistro(r, quitar)
	end
	local t = ahora()
	r.UltimaInvocacion = t
	local suelo = ZonasCombate.AlSuelo(centro, { c.Modelo, carpetaTotems() })
	local posiciones = { suelo }
	if n == 2 then
		local lado = c.Raiz.CFrame.RightVector
		local s = B.Totems.Separacion
		posiciones = {
			ZonasCombate.AlSuelo(centro + lado * s, { c.Modelo, carpetaTotems() }),
			ZonasCombate.AlSuelo(centro - lado * s, { c.Modelo, carpetaTotems() }),
		}
	end
	local mayor = h.Vida == "Mayor"
	local fraccion = if mayor then B.Totems.VidaMayor else B.Totems.VidaMenor
	for _, pos in posiciones do
		local modelo = modeloTotem(pos, mayor, hab.Nombre)
		modelo.Parent = carpetaTotems()
		local stats = table.clone(c.Stats)
		stats.VidaMax = math.max(1, math.floor(c.Humanoid.MaxHealth * fraccion))
		stats.ManaMax = 0
		stats.RoboVida = 0
		local entidad = CombatManager.RegistrarInvocacion(c, modelo, hab.Nombre, stats)
		if not entidad then
			modelo:Destroy()
			continue
		end
		local ent = entidad :: Combatiente
		siguienteId += 1
		local totem: Totem = {
			Id = siguienteId,
			Creado = t,
			Hasta = t + h.Duracion,
			Habilidad = id,
			Entidad = ent,
			Zona = nil,
			Instancia = CombatManager.InstanciaDe(c),
			RadioBase = h.Radio,
			Terminado = false,
		}
		modelo:SetAttribute("TotemId", totem.Id)
		modelo:SetAttribute("TotemHasta", totem.Hasta)
		modelo:SetAttribute("DuenioId", (c.Player :: Player).UserId)
		totem.Zona = ZonasCombate.Crear({
			Duenio = c,
			Centro = pos,
			Radio = radio(c, h.Radio, true),
			Duracion = h.Duracion,
			Intervalo = B.Pulso,
			Nombre = hab.Nombre,
			Color = if mayor then HUMO else VERDE,
			AlPulso = function(lista: { Combatiente }, _z: Zona)
				-- Sin tótem (destruido, otra instancia, dueño caído) no hay pulso.
				if
					totem.Terminado
					or not CombatManager.EstaVivo(ent)
					or not CombatManager.EstaVivo(c)
					or CombatManager.InstanciaDe(c) ~= totem.Instancia
				then
					local reg = c.Player and registros[c.Player]
					if reg then
						quitarDeRegistro(reg, totem.Id)
					else
						terminarTotem(totem)
					end
					return
				end
				pulsoTotem(totem, c, lista)
			end,
		})
		porEntidad[ent] = totem
		table.insert(r.Totems, totem)
	end
	local p = c.Player :: Player
	p:SetAttribute("TotemsChaman", #r.Totems)
	p:SetAttribute("CupoTotemsChaman", cupo(c))
end

local function puedeTotem(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?): string?
	local r = registroDe(c)
	if not r then
		return "Solo el Chamán planta tótems."
	end
	if ahora() - r.UltimaInvocacion < B.Totems.IntervaloMinimo then
		return "Esperá un instante entre tótems."
	end
	if not apunte or not ReglasChaman.Colocable(c.Raiz.Position, apunte, hab.Rango + ClassConfig.ToleranciaRango) then
		return "Elegí un lugar más cerca."
	end
	if not CombatManager.LineaDeVision(c.Raiz.Position, apunte) then
		return "Hay una pared en el medio."
	end
	return nil
end

-- Radios de los tótems y campos del dueño, según el Avatar.
local function actualizarRadios(c: Combatiente)
	local p = c.Player
	local r = p and registros[p]
	if not r then
		return
	end
	for _, t in r.Totems do
		local z = t.Zona
		if z then
			z.Parametros.Radio = radio(c, t.RadioBase, true)
		end
	end
end

------------------------------------------------------------------------
-- Campos (planificador compartido)
------------------------------------------------------------------------

type Campo = { Zona: Zona, RadioBase: number, Admite: boolean }
local campos: { [Combatiente]: { Campo } } = setmetatable({}, { __mode = "k" }) :: any

local function crearCampo(
	c: Combatiente,
	hab: Habilidad,
	centro: Vector3,
	radioBase: number,
	admite: boolean,
	duracion: number,
	intervalo: number,
	forma: string?,
	alPulso: ({ Combatiente }, Zona) -> ()
): Zona
	local instancia = CombatManager.InstanciaDe(c)
	local z = ZonasCombate.Crear({
		Duenio = c,
		Centro = centro,
		Radio = radio(c, radioBase, admite),
		Duracion = duracion,
		Intervalo = intervalo,
		Nombre = hab.Nombre,
		Color = if hab.Categoria >= 3 then HUMO else VERDE,
		Forma = forma,
		AlPulso = function(lista: { Combatiente }, zona: Zona)
			if CombatManager.InstanciaDe(c) ~= instancia then
				zona.Hasta = 0
				return
			end
			local validos: { Combatiente } = {}
			for _, o in lista do
				if CombatManager.PuedeAtacarA(c, o) then
					table.insert(validos, o)
				end
			end
			alPulso(validos, zona)
		end,
	})
	local lista = campos[c] or {}
	campos[c] = lista
	local t = ahora()
	for i = #lista, 1, -1 do
		if lista[i].Zona.Hasta <= t then
			table.remove(lista, i) -- los vencidos no se acumulan
		end
	end
	table.insert(lista, { Zona = z, RadioBase = radioBase, Admite = admite })
	return z
end

local function actualizarCampos(c: Combatiente)
	local lista = campos[c]
	if not lista then
		return
	end
	local t = ahora()
	for i = #lista, 1, -1 do
		local cp = lista[i]
		if cp.Zona.Hasta <= t then
			table.remove(lista, i)
		elseif cp.Admite then
			cp.Zona.Parametros.Radio = radio(c, cp.RadioBase, true)
		end
	end
end

local function terminarCampos(c: Combatiente)
	local lista = campos[c]
	if lista then
		for _, cp in lista do
			cp.Zona.Hasta = 0
		end
	end
	campos[c] = nil
end

------------------------------------------------------------------------
-- Habilidades
------------------------------------------------------------------------

local function puedeSuelo(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?): string?
	if not apunte or not ReglasChaman.Colocable(c.Raiz.Position, apunte, hab.Rango + ClassConfig.ToleranciaRango) then
		return "Elegí un lugar más cerca."
	end
	if not CombatManager.LineaDeVision(c.Raiz.Position, apunte) then
		return "Hay una pared en el medio."
	end
	return nil
end

local function puedeEnemigo(_c: Combatiente, _hab: Habilidad, o: Combatiente?): string?
	if not o then
		return "Necesitás un enemigo seleccionado."
	end
	if enFase(o) then
		return "Está protegido por su fase."
	end
	return nil
end

-- 002 Fragilidad
local function fragilidad(c: Combatiente, hab: Habilidad, o: Combatiente?)
	if not o then
		return
	end
	local h = H[hab.Id]
	poner(o, "DefFisico", c, hab.Id, h.Factor, h.Duracion)
	CombatManager.PublicarEfectos(o)
end

-- 006 Debilidad física
local function debilidad(c: Combatiente, hab: Habilidad, o: Combatiente?)
	if not o then
		return
	end
	local h = H[hab.Id]
	poner(o, "InfFisico", c, hab.Id, h.Factor, h.Duracion)
	CombatManager.PublicarEfectos(o)
end

-- 003 Torpeza
local function torpeza(c: Combatiente, hab: Habilidad)
	local h = H[hab.Id]
	for _, o in enemigos(c, c.Raiz.Position, radio(c, h.Radio, true)) do
		if not enFase(o) then
			CombatManager.PenalizarProximaRecarga(o, h.Factor, h.Duracion)
			CombatManager.Anunciar(o, "Torpe")
		end
	end
end

-- 005 Hex
local function hex(_c: Combatiente, hab: Habilidad, o: Combatiente?)
	if o then
		CombatManager.Confundir(o, H[hab.Id].Duracion)
	end
end

-- 007 Onda
local function onda(c: Combatiente, hab: Habilidad)
	local h = H[hab.Id]
	for _, o in enemigos(c, c.Raiz.Position, radio(c, h.Radio, true)) do
		if o.Player then
			-- Un jugador (PvP): se lo corre por un lugar seguro validado.
			if CombatManager.Desplazable(o) then
				local d = o.Raiz.Position - c.Raiz.Position
				local plano = Vector3.new(d.X, 0, d.Z)
				if plano.Magnitude < 0.1 then
					plano = Vector3.new(c.Raiz.CFrame.LookVector.X, 0, c.Raiz.CFrame.LookVector.Z)
				end
				if plano.Magnitude > 0.1 then
					local destino =
						Desplazamiento.LugarSeguro(o, o.Raiz.Position, o.Raiz.Position + plano.Unit * h.Distancia, nil)
					if destino then
						Desplazamiento.Mover(o, destino)
					end
				end
			end
		else
			-- Monstruos: el motor decide (los jefes no se mueven).
			CombatManager.AplicarEfecto(c, o, { Tipo = "Empujar", Fuerza = h.Fuerza } :: any, hab.Id)
		end
	end
end

-- 008 Marca: revela ocultos hostiles cerca del punto y los marca.
local function marca(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?)
	local h = H[hab.Id]
	local centro = apunte or c.Raiz.Position
	for _, o in CombatManager.EnemigosEnRadio(c, centro, radio(c, h.Radio, true)) do
		if not CombatManager.MismaInstancia(c, o) or enFase(o) then
			continue
		end
		if o.Player == nil and not o.EsInvocacion then
			continue -- el sigilo es de jugadores (y sus invocaciones)
		end
		if CombatManager.EsInvisible(o) then
			CombatManager.Revelar(o, "Detectado")
		end
		poner(o, "Marca", c, hab.Id, 0, h.Duracion)
		CombatManager.PublicarEfectos(o)
	end
end

-- 010 Cadena
local function cadena(c: Combatiente, hab: Habilidad, o: Combatiente?)
	if not o then
		return
	end
	local h = H[hab.Id]
	local cand = enemigos(c, o.Raiz.Position, h.Salto * h.Maximo)
	local puntos: { ReglasChaman.Punto } = {}
	local porId: { [number]: Combatiente } = {}
	local inicial: ReglasChaman.Punto = { Id = 0, Pos = o.Raiz.Position }
	porId[0] = o
	for i, x in cand do
		if x ~= o then
			table.insert(puntos, { Id = i, Pos = x.Raiz.Position })
			porId[i] = x
		end
	end
	for _, id in ReglasChaman.Cadena(inicial, puntos, h.Maximo, h.Salto) do
		local x = porId[id]
		if x and CombatManager.ResultadoControl(x, "Ralentizar") == "Aplicable" then
			CombatManager.RalentizarAtaques(x, hab.Id, h.Porcentaje, h.Duracion)
			CombatManager.Anunciar(x, "Maldito")
		end
	end
end

-- 011 Prisión
local function prision(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?)
	if not apunte then
		return
	end
	local h = H[hab.Id]
	for _, o in enemigos(c, apunte, radio(c, h.Radio, true)) do
		CombatManager.AplicarEfecto(c, o, { Tipo = "Inmovilizar", Duracion = h.Duracion } :: any, hab.Id)
	end
end

-- 012 / 018 / 023: campos en el suelo.
local function campo(c: Combatiente, hab: Habilidad, _o: Combatiente?, apunte: Vector3?)
	if not apunte then
		return
	end
	local id = hab.Id
	local h = H[id]
	local centro = ZonasCombate.AlSuelo(apunte, { c.Modelo })
	local P = B.Persistencia
	if id == "CHAMAN_012" or id == "CHAMAN_018" then
		crearCampo(c, hab, centro, h.Radio, true, h.Duracion, B.Pulso, nil, function(lista)
			for _, o in lista do
				if not enFase(o) then
					poner(o, "DefFisico", c, id, h.Factor, P)
					poner(o, "DefMagico", c, id, h.Factor, P)
					if id == "CHAMAN_018" then
						poner(o, "BloqueaCura", c, id, 0, P)
					end
					CombatManager.PublicarEfectos(o)
				end
			end
		end)
	elseif id == "CHAMAN_023" then
		-- Castiga el INTENTO de moverse (posición que ve el servidor), con
		-- recarga interna por objetivo: nunca un aturdimiento por cuadro.
		local previas: { [Combatiente]: Vector3 } = {}
		local recargas: { [Combatiente]: number } = {}
		crearCampo(c, hab, centro, h.Radio, true, h.Duracion, h.Muestra, nil, function(lista)
			local t = ahora()
			local vistos: { [Combatiente]: boolean } = {}
			for _, o in lista do
				vistos[o] = true
				local antes = previas[o]
				local pos = o.Raiz.Position
				previas[o] = pos
				if
					antes
					and ReglasChaman.SeMovio(antes, pos, h.Umbral)
					and ReglasChaman.Castigar(recargas, o, t, h.RecargaInterna)
				then
					CombatManager.AplicarEfecto(c, o, { Tipo = "Aturdir", Duracion = h.Castigo } :: any, id)
					CombatManager.Anunciar(o, "Paralizado")
				end
			end
			for o in previas do
				if not vistos[o] then
					previas[o] = nil -- salió: al volver empieza de cero
				end
			end
		end)
	end
end

-- 014 Fatiga
local function fatiga(c: Combatiente, hab: Habilidad)
	local h = H[hab.Id]
	for _, o in enemigos(c, c.Raiz.Position, radio(c, h.Radio, true)) do
		if CombatManager.ResultadoControl(o, "Ralentizar") == "Aplicable" then
			CombatManager.AplicarFactorVelocidad(o, "ChamanFatiga", h.Movimiento, h.Duracion)
			poner(o, "CasteoLento", c, hab.Id, h.Casteo, h.Duracion)
			CombatManager.Anunciar(o, "Fatigado")
			CombatManager.PublicarEfectos(o)
		end
	end
end

-- 015 Inversión: solo élites y jefes.
local function puedeInversion(c: Combatiente, hab: Habilidad, o: Combatiente?): string?
	local motivo = puedeEnemigo(c, hab, o)
	if motivo then
		return motivo
	end
	if CombatManager.Jerarquia(o :: Combatiente) == "Comun" then
		return "Solo funciona contra élites y jefes."
	end
	return nil
end
local function inversion(c: Combatiente, hab: Habilidad, o: Combatiente?)
	if o then
		poner(o, "Neutralizar", c, hab.Id, 0, H[hab.Id].Duracion)
		CombatManager.Anunciar(o, "Defensas invertidas")
		CombatManager.PublicarEfectos(o)
	end
end

-- 016 Conmoción: cono frontal validado en el servidor.
local function conmocion(c: Combatiente, hab: Habilidad)
	local h = H[hab.Id]
	local alcance = radio(c, h.Rango, true)
	local frente = c.Raiz.CFrame.LookVector
	for _, o in enemigos(c, c.Raiz.Position, alcance) do
		if Geometria.EnCono(c.Raiz.Position, frente, o.Raiz.Position, h.MedioAngulo, 1.5) then
			CombatManager.AplicarEfecto(c, o, { Tipo = "Aturdir", Duracion = h.Duracion } :: any, hab.Id)
		end
	end
end

-- 019 Tinieblas: ceguera del motor (fallo de golpes físicos, percepción de
-- los monstruos) y aviso solo al jugador cegado.
local function tinieblas(c: Combatiente, hab: Habilidad)
	local h = H[hab.Id]
	for _, o in enemigos(c, c.Raiz.Position, radio(c, h.Radio, true)) do
		CombatManager.AplicarEfecto(c, o, { Tipo = "Cegar", Duracion = h.Duracion } :: any, hab.Id)
		local po = o.Player
		if po and o.CegadoHasta > ahora() then
			po:SetAttribute("CegueraChamanHasta", o.CegadoHasta)
		end
	end
end

-- 020 Tormenta: canal de 5 s que depende de un tótem activo.
local function totemsActivos(c: Combatiente): { Totem }
	local p = c.Player
	local r = p and registros[p]
	local lista: { Totem } = {}
	if r and r.Duenio == c then
		for _, t in r.Totems do
			if not t.Terminado and CombatManager.EstaVivo(t.Entidad) then
				table.insert(lista, t)
			end
		end
	end
	return lista
end
local function puedeTormenta(c: Combatiente): string?
	if #totemsActivos(c) == 0 then
		return "Necesitás al menos un tótem activo."
	end
	if canales[c] then
		return "Ya estás canalizando."
	end
	return nil
end
local function tormenta(c: Combatiente, hab: Habilidad)
	local t = ahora()
	canales[c] = { Hasta = t + H[hab.Id].Duracion, Siguiente = t, Inicio = c.Raiz.Position }
	local p = c.Player
	if p then
		p:SetAttribute("CanalChamanHasta", t + H[hab.Id].Duracion)
	end
end

local function terminarCanal(c: Combatiente, motivo: string?)
	if canales[c] then
		canales[c] = nil
		local p = c.Player
		if p then
			p:SetAttribute("CanalChamanHasta", nil)
		end
		if motivo then
			aviso(c, motivo)
		end
	end
end

local function pasoCanal(c: Combatiente, k: Canal, t: number)
	if not CombatManager.EstaVivo(c) or not esChaman(c.Player) then
		terminarCanal(c, nil)
		return
	end
	if c.Estado == "Stunned" or CombatManager.Silenciado(c) then
		terminarCanal(c, "Tormenta interrumpida.")
		return
	end
	if (c.Raiz.Position - k.Inicio).Magnitude > ClassConfig.MovimientoMaxCasteo then
		terminarCanal(c, "Te moviste: la Tormenta se cortó.")
		return
	end
	local totems = totemsActivos(c)
	if #totems == 0 then
		terminarCanal(c, "Sin tótems, la Tormenta se corta.")
		return
	end
	if t >= k.Hasta then
		terminarCanal(c, nil)
		return
	end
	if t < k.Siguiente then
		return
	end
	k.Siguiente = t + B.Pulso
	local h = H.CHAMAN_020
	local vistos: { [Combatiente]: boolean } = {}
	for _, totem in totems do
		for _, o in enemigos(c, totem.Entidad.Raiz.Position, radio(c, h.Radio, true)) do
			if not vistos[o] then
				vistos[o] = true
				CombatManager.AplicarEfecto(c, o, { Tipo = "Inmovilizar", Duracion = h.Raiz } :: any, "CHAMAN_020")
			end
		end
	end
end

-- 022 Rompe-Escudos: el escudo común de absorción (el del motor). Las
-- barreras protegidas de un encuentro (`Invulnerable`, `EscudoProtegido`)
-- no se tocan.
local function rompeEscudos(c: Combatiente, hab: Habilidad)
	local h = H[hab.Id]
	local t = ahora()
	for _, o in enemigos(c, c.Raiz.Position, radio(c, h.Radio, true)) do
		if enFase(o) or o.Modelo:GetAttribute("EscudoProtegido") == true then
			continue
		end
		if o.Escudo > 0 and o.EscudoHasta > t then
			CombatManager.ReducirEscudo(o, o.Escudo)
			CombatManager.Anunciar(o, "Escudo roto")
		end
	end
end

-- 024 Vulnerabilidad: críticos de la Party del Chamán.
local function vulnerabilidad(c: Combatiente, hab: Habilidad)
	local h = H[hab.Id]
	local p = c.Player
	if not p then
		return
	end
	local hasta = ahora() + h.Duracion
	for _, o in enemigos(c, c.Raiz.Position, radio(c, h.Radio, true)) do
		if enFase(o) then
			continue
		end
		local lista: { Vulnerable } = vulnerables[o] or {}
		vulnerables[o] = lista
		local renovado = false
		for _, v in lista do
			if v.Duenio == p then
				v.Hasta = math.max(v.Hasta, hasta)
				renovado = true
			end
		end
		if not renovado then
			table.insert(lista, { Hasta = hasta, Duenio = p })
		end
		CombatManager.Anunciar(o, "Vulnerable")
		CombatManager.PublicarEfectos(o)
	end
end

local function mismaParty(a: Player, b: Player): boolean
	return a == b or GrupoManager.MismoGrupo(a, b)
end

-- 025 Avatar
local auraAvatar: (Combatiente) -> ()
local function avatar(c: Combatiente, hab: Habilidad)
	local hasta = ahora() + H[hab.Id].Duracion
	avatares[c] = hasta
	actualizarRadios(c)
	actualizarCampos(c)
	local p = c.Player
	if p then
		p:SetAttribute("AvatarChamanHasta", hasta)
		p:SetAttribute("CupoTotemsChaman", cupo(c))
	end
	CombatManager.Anunciar(c, "Avatar del Caos")
	-- Lo visual nunca frena la mecánica: si falla, el Avatar sigue.
	pcall(auraAvatar, c)
end

auraAvatar = function(c: Combatiente)
	local aura = Instance.new("Attachment")
	aura.Name = "AuraAvatarChaman"
	local brillo = Instance.new("PointLight")
	brillo.Color = HUMO
	brillo.Range = 14
	brillo.Brightness = 3
	brillo.Parent = aura
	local humo = Instance.new("ParticleEmitter")
	humo.Color = ColorSequence.new(HUMO, VERDE)
	humo.Rate = 18
	humo.Lifetime = NumberRange.new(0.8, 1.4)
	humo.Speed = NumberRange.new(1, 3)
	humo.Size = NumberSequence.new(1.2, 0)
	humo.LightEmission = 0.4
	humo.Parent = aura
	local viejo = c.Raiz:FindFirstChild("AuraAvatarChaman")
	if viejo then
		viejo:Destroy()
	end
	aura.Parent = c.Raiz
end

local function terminarAvatar(c: Combatiente)
	if avatares[c] == nil then
		return
	end
	avatares[c] = nil
	local aura = c.Raiz:FindFirstChild("AuraAvatarChaman")
	if aura then
		aura:Destroy()
	end
	-- Cupo normal: quedan los dos más nuevos; los sobrantes se van con sus
	-- efectos (sus pulsos no vuelven).
	local p = c.Player
	local r = p and registros[p]
	if r and r.Duenio == c then
		for _, id in ReglasChaman.Recortar(r.Totems :: any, B.Totems.Cupo) do
			quitarDeRegistro(r, id)
		end
	end
	actualizarRadios(c)
	actualizarCampos(c)
	if p then
		p:SetAttribute("AvatarChamanHasta", nil)
		p:SetAttribute("CupoTotemsChaman", B.Totems.Cupo)
		p:SetAttribute("TotemsChaman", if r then #r.Totems else 0)
	end
end

-- 026 Apocalipsis: el encuentro de su instancia, con un radio máximo.
local function apocalipsis(c: Combatiente, hab: Habilidad)
	local h = H[hab.Id]
	local t0 = ahora()
	local fin = t0 + h.Duracion
	local paralizados: { [Combatiente]: boolean } = {}
	crearCampo(c, hab, c.Raiz.Position, h.Encuentro, false, h.Duracion, B.Pulso, nil, function(lista)
		local resto = fin - ahora()
		if resto <= 0 then
			return
		end
		for _, o in lista do
			if enFase(o) then
				continue
			end
			poner(o, "DefFisico", c, hab.Id, h.Factor, B.Persistencia)
			poner(o, "DefMagico", c, hab.Id, h.Factor, B.Persistencia)
			CombatManager.PublicarEfectos(o)
			-- Parálisis una vez por objetivo y lanzamiento, lo que quede.
			if not paralizados[o] then
				paralizados[o] = true
				CombatManager.AplicarEfecto(c, o, { Tipo = "Aturdir", Duracion = resto } :: any, hab.Id)
			end
		end
	end)
end

-- 027 Congelar: ignora la resistencia COMÚN (reducción de jefes,
-- rendimientos), no la fase protegida ni la inmunidad otorgada.
local function congelar(c: Combatiente, hab: Habilidad)
	local h = H[hab.Id]
	for _, o in enemigos(c, c.Raiz.Position, h.Radio) do
		if CombatManager.ResultadoControl(o, "Aturdir") == "Fase" then
			CombatManager.Anunciar(o, "Inmune")
			continue
		end
		CombatManager.Aturdir(o, h.Duracion, true)
		CombatManager.Inmovilizar(o, h.Duracion)
		CombatManager.Anunciar(o, "Congelado")
	end
end

-- 028 Juicio: solo jefes; tras el casteo, defensas y resistencias efectivas
-- en cero 12 s (las bases intactas).
local function puedeJuicio(c: Combatiente, hab: Habilidad, o: Combatiente?): string?
	local motivo = puedeEnemigo(c, hab, o)
	if motivo then
		return motivo
	end
	if not CombatManager.EsJefe(o :: Combatiente) then
		return "Solo contra jefes."
	end
	return nil
end
local function juicio(c: Combatiente, hab: Habilidad, o: Combatiente?)
	if not o or enFase(o) then
		return
	end
	local d = H[hab.Id].Duracion
	poner(o, "DefFisico", c, hab.Id, 0, d)
	poner(o, "DefMagico", c, hab.Id, 0, d)
	poner(o, "Neutralizar", c, hab.Id, 0, d)
	poner(o, "Juicio", c, hab.Id, 0, d)
	CombatManager.Anunciar(o, "Juicio de los Espíritus")
	CombatManager.PublicarEfectos(o)
end

-- 029 Cúpula
local function cupula(c: Combatiente, hab: Habilidad)
	local h = H[hab.Id]
	local P = B.Persistencia
	crearCampo(c, hab, c.Raiz.Position, h.Radio, false, h.Duracion, 0.5, "Cupula", function(lista)
		for _, o in lista do
			if enFase(o) then
				continue
			end
			poner(o, "Anulado", c, hab.Id, 0, P)
			CombatManager.Silenciar(o, P, nil)
			if not o.Player then
				-- Un monstruo no lanza «habilidades»: se le anula el ataque.
				if CombatManager.ResultadoControl(o, "Desarmar") == "Aplicable" then
					CombatManager.Desarmar(o, P)
				end
			end
			if CombatManager.ResultadoControl(o, "Ralentizar") == "Aplicable" then
				CombatManager.AplicarFactorVelocidad(o, "ChamanCupula", h.Movimiento, P)
			end
			CombatManager.PublicarEfectos(o)
		end
	end)
end

-- 030 Legado
local function legado(c: Combatiente, hab: Habilidad)
	legados[c] = { Hasta = ahora() + H[hab.Id].Duracion, Libro = ReglasChaman.NuevoLibro() }
	local p = c.Player
	if p then
		p:SetAttribute("LegadoChamanHasta", legados[c].Hasta)
	end
	CombatManager.Anunciar(c, "Legado del Primer Chamán")
end

------------------------------------------------------------------------
-- Daño evitado (Legado): medido en la tubería, una vez por golpe
------------------------------------------------------------------------

-- El último factor de daño infligido que puso una maldición del Chamán, para
-- el golpe que se está resolviendo (el motor llama a `Infligido` y dispara
-- `ImpactoResuelto` en el mismo paso, sin ceder el hilo).
type Pendiente = {
	Fuente: Combatiente,
	Objetivo: Combatiente,
	Escuela: string,
	Factor: number,
	Clave: string,
	Vida: number,
}
local pendiente: Pendiente? = nil

local function chamanDeClave(k: string): Combatiente?
	-- En Studio los jugadores de prueba tienen UserId negativo.
	local uid = tonumber(string.match(k, "^(%-?%d+)|"))
	local p = uid and Players:GetPlayerByUserId(uid)
	return if p then CombatManager.DeJugador(p) else nil
end

local function alImpacto(imp: CombatManager.Impacto)
	local u = pendiente
	pendiente = nil
	if not u or u.Fuente ~= imp.Fuente or u.Objetivo ~= imp.Objetivo or u.Escuela ~= imp.Escuela then
		return
	end
	local chaman = chamanDeClave(u.Clave)
	local l = chaman and legados[chaman]
	if not chaman or not l or l.Hasta <= ahora() then
		return
	end
	local victima = imp.Objetivo
	local pv = victima.Player
	local pc = chaman.Player
	if not pv or not pc or not mismaParty(pc, pv) or not CombatManager.MismaInstancia(chaman, victima) then
		return
	end
	local evitado = ReglasChaman.Evitado({
		Modificado = imp.Modificado or 0,
		Factor = u.Factor,
		Bloqueado = imp.Bloqueado,
		Absorbido = imp.Absorbido,
		EscudoRestante = if victima.EscudoHasta > ahora() then victima.Escudo else 0,
		AHp = imp.AHp,
		VidaAntes = u.Vida,
		Anulado = imp.Parry or imp.Inmune or imp.Prevenido,
	})
	local h = H.CHAMAN_030
	local escudo = ReglasChaman.Acreditar(l.Libro, imp.Id, evitado, pv.UserId, {
		Conversion = h.Conversion,
		TopeTotal = h.TopeTotal,
		TopeAliado = h.TopeAliado,
	})
	if escudo > 0 and CombatManager.EstaVivo(victima) then
		local t = ahora()
		local actual = if victima.EscudoHasta > t then victima.Escudo else 0
		CombatManager.DarEscudo(victima, actual + escudo, h.EscudoDuracion)
	end
end

------------------------------------------------------------------------
-- Limpieza
------------------------------------------------------------------------

local function limpiarChaman(c: Combatiente)
	local p = c.Player
	if p then
		limpiarTotems(p)
		for _, a in { "TotemsChaman", "CupoTotemsChaman", "AvatarChamanHasta", "LegadoChamanHasta", "CanalChamanHasta" } do
			p:SetAttribute(a, nil)
		end
	end
	terminarAvatar(c)
	terminarCanal(c, nil)
	terminarCampos(c)
	legados[c] = nil
end

------------------------------------------------------------------------
-- Init
------------------------------------------------------------------------

function Manager.Init()
	assert(not iniciado, "ChamanManager.Init ya se llamó")
	iniciado = true
	local R = CombatManager.RegistrarEspecial
	R("CH_Totem", {
		Puede = puedeTotem,
		Hacer = function(c, hab, _o, apunte)
			if apunte then
				plantar(c, hab, apunte)
			end
		end,
	})
	R("CH_Fragilidad", { Puede = puedeEnemigo, Hacer = fragilidad })
	R("CH_Torpeza", { Hacer = torpeza })
	R("CH_Hex", { Puede = puedeEnemigo, Hacer = hex })
	R("CH_Debilidad", { Puede = puedeEnemigo, Hacer = debilidad })
	R("CH_Onda", { Hacer = onda })
	R("CH_Marca", { Puede = puedeSuelo, Hacer = marca })
	R("CH_Cadena", { Puede = puedeEnemigo, Hacer = cadena })
	R("CH_Prision", { Puede = puedeSuelo, Hacer = prision })
	R("CH_Campo", { Puede = puedeSuelo, Hacer = campo })
	R("CH_Fatiga", { Hacer = fatiga })
	R("CH_Inversion", { Puede = puedeInversion, Hacer = inversion })
	R("CH_Conmocion", { Hacer = conmocion })
	R("CH_Tinieblas", { Hacer = tinieblas })
	R("CH_Tormenta", { Puede = puedeTormenta, Hacer = tormenta })
	R("CH_RompeEscudos", { Hacer = rompeEscudos })
	R("CH_Vulnerabilidad", { Hacer = vulnerabilidad })
	R("CH_Avatar", { Hacer = avatar })
	R("CH_Apocalipsis", { Hacer = apocalipsis })
	R("CH_Congelar", { Hacer = congelar })
	R("CH_Juicio", { Puede = puedeJuicio, Hacer = juicio })
	R("CH_Cupula", { Hacer = cupula })
	R("CH_Legado", { Hacer = legado })

	CombatManager.RegistrarModificadores({
		DefensaFactor = function(o, escuela)
			return (vigente(o, if escuela == "Fisico" then "DefFisico" else "DefMagico"))
		end,
		NeutralizarDefensa = function(o)
			return activo(o, "Neutralizar")
		end,
		IgnorarResistenciaElemental = function(o)
			return activo(o, "Juicio")
		end,
		Infligido = function(fuente, o, escuela)
			local f, k = vigente(fuente, if escuela == "Fisico" then "InfFisico" else "InfMagico")
			if k and f < 1 then
				local nuevo: Pendiente = {
					Fuente = fuente,
					Objetivo = o,
					Escuela = escuela :: string,
					Factor = f,
					Clave = k :: string,
					Vida = o.Humanoid.Health,
				}
				pendiente = nuevo
			else
				pendiente = nil
			end
			return f
		end,
		RegenMana = function(c)
			return (vigente(c, "Regen"))
		end,
		CasteoLento = function(c)
			return (vigente(c, "CasteoLento"))
		end,
		BloqueaCura = function(_fuente, o)
			return activo(o, "BloqueaCura")
		end,
		CriticoRecibido = function(fuente, o)
			local lista = vulnerables[o]
			local pf = CombatManager.JugadorDe(fuente)
			if not lista or not pf then
				return 1
			end
			local t = ahora()
			for i = #lista, 1, -1 do
				local v = lista[i]
				if v.Hasta <= t then
					table.remove(lista, i)
				elseif mismaParty(v.Duenio, pf) then
					return H.CHAMAN_024.Factor
				end
			end
			return 1
		end,
		-- Confusión de un jugador (PvP): la mitad de sus golpes directos fallan.
		Fallo = function(fuente)
			if fuente.Player and CombatManager.Confundido(fuente) then
				return 0.5
			end
			return 0
		end,
		SinRecarga = function(c, hab)
			return TOTEMS[hab.Id] == true and c.Player ~= nil and enAvatar(c) and esChaman(c.Player)
		end,
		BloqueaSigilo = function(c)
			if activo(c, "Marca") then
				return "Estás marcado: no podés ocultarte."
			end
			return nil
		end,
		Restriccion = function(c, hab)
			if activo(c, "Anulado") then
				return "La Cúpula de Anulación bloquea tus habilidades."
			end
			if canales[c] and hab.Id ~= "CHAMAN_020" then
				return "Estás canalizando la Tormenta."
			end
			return nil
		end,
		Efectos = function(o)
			local salida: { { Nombre: string, Hasta: number, Bueno: boolean } } = {}
			local porTipo = maldiciones[o]
			if porTipo then
				local t = ahora()
				for tipo, lista in porTipo do
					local hasta = 0
					for _, e in lista do
						if e.Hasta > t then
							hasta = math.max(hasta, e.Hasta)
						end
					end
					if hasta > 0 then
						table.insert(salida, { Nombre = NOMBRES[tipo] or tipo, Hasta = hasta, Bueno = false })
					end
				end
			end
			local vul = vulnerables[o]
			if vul then
				for _, v in vul do
					if v.Hasta > ahora() then
						table.insert(salida, { Nombre = "Vulnerable a críticos", Hasta = v.Hasta, Bueno = false })
						break
					end
				end
			end
			local a = avatares[o]
			if a and a > ahora() then
				table.insert(salida, { Nombre = "Avatar del Caos", Hasta = a, Bueno = true })
			end
			local l = legados[o]
			if l and l.Hasta > ahora() then
				table.insert(salida, { Nombre = "Legado del Primer Chamán", Hasta = l.Hasta, Bueno = true })
			end
			return salida
		end,
	})

	CombatManager.ImpactoResuelto:Connect(alImpacto)

	CombatManager.Murio:Connect(function(c)
		-- Un tótem destruido: sale de su registro (y deja de pulsar).
		local totem = porEntidad[c]
		if totem then
			local duenio = totem.Entidad.Duenio
			local p = duenio and duenio.Player
			local r = p and registros[p]
			if r then
				quitarDeRegistro(r, totem.Id)
				local duenioP = p :: Player
				duenioP:SetAttribute("TotemsChaman", #r.Totems)
			else
				terminarTotem(totem)
			end
		end
		if c.Player and esChaman(c.Player) or avatares[c] or legados[c] then
			limpiarChaman(c)
		end
		limpiarMaldiciones(c)
		vulnerables[c] = nil
	end)
	CombatManager.RegistrarCambioClase(function(p, c)
		limpiarTotems(p)
		if c then
			limpiarChaman(c)
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		local c = CombatManager.DeJugador(p)
		limpiarTotems(p)
		if c then
			limpiarChaman(c)
		end
	end)

	-- Un solo paso para todo lo que vence: tótems, Avatar, canal, Legado.
	local siguiente = 0
	RunService.Heartbeat:Connect(function()
		local t = ahora()
		if t < siguiente then
			return
		end
		siguiente = t + 0.25
		for p, r in registros do
			local c = r.Duenio
			for i = #r.Totems, 1, -1 do
				local totem = r.Totems[i]
				if totem.Hasta <= t or not CombatManager.EstaVivo(totem.Entidad) then
					table.remove(r.Totems, i)
					terminarTotem(totem)
					p:SetAttribute("TotemsChaman", #r.Totems)
				end
			end
			if not c.Modelo.Parent then
				limpiarTotems(p)
			end
		end
		for c, hasta in avatares do
			if hasta <= t or not CombatManager.EstaVivo(c) then
				terminarAvatar(c)
			end
		end
		for c, k in canales do
			pasoCanal(c, k, t)
		end
		for c, l in legados do
			if l.Hasta <= t then
				legados[c] = nil
				local p = c.Player
				if p then
					p:SetAttribute("LegadoChamanHasta", nil)
				end
			end
		end
	end)
end

-- Para QA y la interfaz: cuántos tótems activos tiene un jugador.
function Manager.Totems(p: Player): number
	local r = registros[p]
	return if r then #r.Totems else 0
end

-- Para QA: el libro del Legado vigente (acreditado y escudos).
function Manager.Legado(c: Combatiente): (number, number)
	local l = legados[c]
	if not l then
		return 0, 0
	end
	return l.Libro.Acreditado, l.Libro.Escudos
end

return Manager
