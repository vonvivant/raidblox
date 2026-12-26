--!strict
-- ProfetaManager: las bendiciones, auras y legendarias del Profeta (antes
-- Buffer), orden del 25/12 (docs/profeta.md).
--
-- Nada paralelo al motor: CombatManager valida clase, estado, maná, recarga e
-- instancia, cobra y pone la recarga (exacta en II–IV). Golpe Rúnico lo
-- resuelve el motor con su daño histórico. Acá:
--   * Cada bendición es una APLICACIÓN sobre un receptor: habilidad, emisor,
--     componentes (familia -> magnitud), vencimiento absoluto, linaje (Pacto)
--     y overlay del Avatar. Una por habilidad y emisor: renovar no suma.
--   * Los efectos se leen por familia con la regla StrongestWins
--     (ReglasProfeta.Familia): dentro del Profeta nunca se suman dos fuentes de
--     la misma familia. Se publican como modificadores del motor, que aplica
--     sus topes (crítico, esquiva, velocidad, costo, vida).
--   * Receptores: el Profeta y su Party (GrupoManager) vivos, en la misma
--     instancia y dentro del radio AL LANZAR. Salir del radio no la quita;
--     entrar después no la da. Morir la quita y no vuelve al revivir.
--   * La regeneración de maná solo es del propio emisor; los descuentos de
--     costo nunca tocan la transferencia del Arcanista (que cobra aparte).
-- Nada de esto se guarda en el perfil.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local HabilidadTipos = require(ReplicatedStorage.Configs.HabilidadTipos)
local ProfetaConfig = require(ReplicatedStorage.Configs.ProfetaConfig)
local ReglasBardo = require(ReplicatedStorage.Modules.ReglasBardo)
local ReglasProfeta = require(ReplicatedStorage.Modules.ReglasProfeta)
local CombatManager = require(script.Parent.CombatManager)
local AntiCheat = require(script.Parent.Parent.AntiCheat)
local DataManager = require(script.Parent.Parent.DataManager)
local Respiracion = require(script.Parent.Parent.Respiracion)
local GrupoManager = require(script.Parent.Parent.GrupoManager)

type Combatiente = CombatManager.Combatiente
type Habilidad = HabilidadTipos.Habilidad

local B = ProfetaConfig.Balance
local CLASE = ProfetaConfig.ClaseId
local ALTURA_PARTY = 10
local NOMBRES: { [string]: string } = {}
for _, h in ProfetaConfig.Habilidades do
	NOMBRES[h.Id] = h.Nombre
end

local ProfetaManager = {}
local iniciado = false

local function ahora(): number
	return CombatManager.Ahora()
end

local function debil(): any
	return setmetatable({}, { __mode = "k" })
end

------------------------------------------------------------------------
-- Aplicaciones
------------------------------------------------------------------------

export type Aplicacion = {
	Skill: string,
	Emisor: Combatiente,
	EmisorPlayer: Player?,
	Generacion: number?,
	Hasta: number,
	AplicadoEn: number,
	DuracionBase: number,
	Componentes: { [string]: number },
	Overlay: number?,
	OverlayHasta: number?,
	Linaje: number,
	Extendido: boolean,
	ProtegidoHasta: number,
	SoloAvatar: boolean,
	Etiqueta: string?,
}

local aplicaciones: { [Combatiente]: { [string]: Aplicacion } } = debil()
local avatares: { [Combatiente]: number } = debil()
local destinos: { [Combatiente]: Combatiente } = debil()
-- Lo último que se le aplicó al receptor de vida máxima y movimiento: para
-- recalcular solo cuando cambia.
local ultimaVida: { [Combatiente]: number } = debil()
local ultimoMovimiento: { [Combatiente]: number } = debil()
local ultimoMana: { [Combatiente]: number } = debil()
-- Counter Critical disparado: hasta cuándo dobla el daño crítico.
local contraCritico: { [Combatiente]: number } = debil()
-- Objetivo pedido de una bendición de 10 min (false = la Party).
local pedidosDiez: { [Combatiente]: Combatiente | false } = debil()
local contadorLinaje = 0

local function claveEmisor(c: Combatiente): string
	local p = c.Player
	return if p then tostring(p.UserId) else tostring(c.Modelo)
end

local function lista(receptor: Combatiente): { Aplicacion }
	local salida: { Aplicacion } = {}
	local t = ahora()
	local tabla = aplicaciones[receptor]
	if tabla then
		for _, a in tabla do
			if a.Hasta > t then
				table.insert(salida, a)
			end
		end
	end
	return salida
end

-- Familia efectiva del receptor (la más fuerte, con el tope del Profeta).
local function familia(receptor: Combatiente, nombre: string): number
	local tabla = aplicaciones[receptor]
	if not tabla then
		return 0
	end
	local t = ahora()
	local mejor = 0
	for _, a in tabla do
		local m = ReglasProfeta.Magnitud(a :: any, nombre, t)
		if m > mejor then
			mejor = m
		end
	end
	local tope = (B.Topes :: any)[nombre]
	if typeof(tope) == "number" then
		mejor = math.min(mejor, tope)
	end
	return mejor
end

-- Regeneración de maná: solo las aplicaciones que el receptor se dio a sí mismo.
local function regenManaPropia(receptor: Combatiente): number
	local tabla = aplicaciones[receptor]
	if not tabla then
		return 0
	end
	local t = ahora()
	local mejor = 0
	for _, a in tabla do
		if a.Emisor == receptor then
			mejor = math.max(mejor, ReglasProfeta.Magnitud(a :: any, "RegenMana", t))
		end
	end
	return mejor
end

-- Lo que el motor no lee en cada golpe (vida máxima y movimiento), cuando
-- cambia; y la lista de efectos del HUD.
local function refrescar(receptor: Combatiente)
	if not CombatManager.EstaVivo(receptor) then
		return
	end
	local vida = familia(receptor, "VidaMax")
	local mana = familia(receptor, "ManaMax")
	if vida ~= (ultimaVida[receptor] or 0) or mana ~= (ultimoMana[receptor] or 0) then
		ultimaVida[receptor] = vida
		ultimoMana[receptor] = mana
		local p = receptor.Player
		if p then
			CombatManager.RecalcularJugador(p)
		end
	end
	local mov = familia(receptor, "VelMovimiento")
	if mov ~= (ultimoMovimiento[receptor] or 0) then
		ultimoMovimiento[receptor] = mov
		if mov > 0 then
			-- El vencimiento lo maneja este módulo (lo quita al cambiar).
			CombatManager.AplicarFactorVelocidad(receptor, "ProfetaMovimiento", 1 + mov / 100, 3600)
		else
			CombatManager.QuitarFactorVelocidad(receptor, "ProfetaMovimiento")
		end
	end
	CombatManager.PublicarEfectos(receptor)
end

local function quitarTodo(receptor: Combatiente)
	aplicaciones[receptor] = nil
	if ultimoMovimiento[receptor] then
		ultimoMovimiento[receptor] = nil
		CombatManager.QuitarFactorVelocidad(receptor, "ProfetaMovimiento")
	end
	if (ultimaVida[receptor] or 0) ~= 0 or (ultimoMana[receptor] or 0) ~= 0 then
		ultimaVida[receptor] = nil
		ultimoMana[receptor] = nil
		local p = receptor.Player
		if p and CombatManager.EstaVivo(receptor) then
			CombatManager.RecalcularJugador(p)
		end
	end
	ultimaVida[receptor] = nil
end

type OpcionesAplicar = {
	Componentes: { [string]: number },
	Duracion: number,
	Overlay: boolean?,
	Extendido: boolean?, -- alcanzado solo por el alcance extra del Avatar
	Clave: string?,
	Etiqueta: string?,
}

local function aplicar(emisor: Combatiente, receptor: Combatiente, skill: string, o: OpcionesAplicar)
	local t = ahora()
	local tabla = aplicaciones[receptor]
	if not tabla then
		tabla = {}
		aplicaciones[receptor] = tabla
	end
	local comps: { [string]: number? } = table.clone(o.Componentes) :: any
	-- La regeneración de maná es solo del propio emisor (nunca de otro).
	if receptor ~= emisor then
		comps.RegenMana = nil
	end
	local clave = o.Clave or `{skill}#{claveEmisor(emisor)}`
	local previo = tabla[clave]
	local hasta = t + o.Duracion
	local avatarHasta = avatares[emisor]
	local conOverlay = o.Overlay == true and avatarHasta ~= nil and avatarHasta > t
	local soloAvatar = o.Extendido == true and avatarHasta ~= nil and avatarHasta > t
	if soloAvatar and avatarHasta then
		hasta = math.min(hasta, avatarHasta)
	end
	local linaje, extendido = 0, false
	if previo and previo.Hasta > t then
		-- Renovar: no suma duración ni magnitud y conserva el linaje (el Pacto
		-- no se vuelve a ganar por renovar).
		linaje, extendido = previo.Linaje, previo.Extendido
		hasta = math.max(hasta, if soloAvatar then hasta else previo.Hasta)
	else
		contadorLinaje += 1
		linaje = contadorLinaje
	end
	local p = emisor.Player
	tabla[clave] = {
		Skill = skill,
		Emisor = emisor,
		EmisorPlayer = p,
		Generacion = if p then CombatManager.GeneracionClase(p) else nil,
		Hasta = hasta,
		AplicadoEn = t,
		DuracionBase = o.Duracion,
		Componentes = comps :: { [string]: number },
		Overlay = if conOverlay then B.Avatar.Magnitud else nil,
		OverlayHasta = if conOverlay then avatarHasta else nil,
		Linaje = linaje,
		Extendido = extendido,
		ProtegidoHasta = if previo and previo.Hasta > t then previo.ProtegidoHasta else 0,
		SoloAvatar = soloAvatar,
		Etiqueta = o.Etiqueta,
	}
	refrescar(receptor)
end

-- ¿Sigue autorizada la aplicación? Emisor en la sesión, Profeta de la misma
-- generación, el receptor en su Party y en la misma instancia. La muerte del
-- emisor no la quita.
local function autorizada(receptor: Combatiente, a: Aplicacion): boolean
	if a.Emisor == receptor then
		return true
	end
	local p = a.EmisorPlayer
	if not p or p.Parent == nil then
		return false
	end
	local datos = DataManager.GetData(p)
	if not datos or datos.Clase ~= CLASE or CombatManager.GeneracionClase(p) ~= a.Generacion then
		return false
	end
	local pr = receptor.Player
	if not pr or pr.Parent == nil then
		return false
	end
	local enParty = false
	for _, m in GrupoManager.MiembrosDe(p) do
		if m == pr then
			enParty = true
			break
		end
	end
	return enParty and CombatManager.MismaInstancia(a.Emisor, receptor)
end

------------------------------------------------------------------------
-- Receptores
------------------------------------------------------------------------

local function enParty(c: Combatiente, o: Combatiente): boolean
	if o == c then
		return true
	end
	local p, po = c.Player, o.Player
	if not p or not po then
		return false
	end
	for _, m in GrupoManager.MiembrosDe(p) do
		if m == po then
			return true
		end
	end
	return false
end

-- El Profeta y su Party dentro del radio (snapshot al lanzar).
local function partyEn(c: Combatiente, radio: number): { Combatiente }
	local centro = c.Raiz.Position
	local candidatos: { ReglasBardo.CandidatoBuff } = {}
	local function sumar(o: Combatiente)
		table.insert(candidatos, {
			Clave = o,
			EsLanzador = o == c,
			Miembro = enParty(c, o),
			Vivo = CombatManager.EstaVivo(o),
			MismaInstancia = CombatManager.MismaInstancia(c, o),
			Aliado = o == c or CombatManager.PuedeAsistir(c, o),
			Distancia = (o.Raiz.Position - centro).Magnitude,
			DeltaAltura = o.Raiz.Position.Y - centro.Y,
			Visible = true,
		})
	end
	sumar(c)
	for _, o in CombatManager.AliadosEnRadio(c, centro, radio) do
		if o ~= c and not o.EsInvocacion and o.Player then
			sumar(o)
		end
	end
	return ReglasBardo.Receptores(candidatos, radio, ALTURA_PARTY) :: { Combatiente }
end

local function avatarActivo(c: Combatiente): boolean
	local h = avatares[c]
	return h ~= nil and h > ahora()
end

local function alcanceBendicion(c: Combatiente, hab: Habilidad): number
	local base = math.max(hab.Rango, 1)
	return if avatarActivo(c) and B.Avatar.Potencia[hab.Id] then base * B.Avatar.Alcance else base
end

local function radioGrupo(c: Combatiente, hab: Habilidad): (number, number)
	local base = math.max(CombatManager.RadioDe(c, hab), 1)
	if avatarActivo(c) and B.Avatar.Potencia[hab.Id] then
		return base * B.Avatar.Alcance, base
	end
	return base, base
end

local function rolDe(o: Combatiente): string?
	local p = o.Player
	local datos = p and DataManager.GetData(p)
	local def = datos and ClassConfig.Clases[datos.Clase]
	return if def then def.Rol else nil
end

-- ¿El receptor `o` puede recibir una bendición individual de `c`?
local function validoIndividual(c: Combatiente, o: Combatiente, alcance: number): string?
	if not CombatManager.EstaVivo(o) then
		return "Ese aliado no está disponible."
	end
	if o == c then
		return nil
	end
	if not o.Player or o.EsInvocacion then
		return "Solo podés bendecir a jugadores de tu Party."
	end
	if not CombatManager.PuedeAsistir(c, o) then
		return "No podés bendecir a un enemigo."
	end
	if not enParty(c, o) then
		return "Solo podés bendecir a vos o a tu Party."
	end
	if not CombatManager.MismaInstancia(c, o) then
		return "Ese aliado no está disponible."
	end
	if (o.Raiz.Position - c.Raiz.Position).Magnitude > alcance + ClassConfig.ToleranciaRango then
		return "Tu aliado está demasiado lejos."
	end
	return nil
end

-- Elige el receptor de una bendición individual: el pedido explícito (o se
-- rechaza) o, sin selección, el mejor de la Party (o uno mismo).
local function elegirReceptor(c: Combatiente, hab: Habilidad, pedido: Combatiente?): (Combatiente?, string?)
	local alcance = alcanceBendicion(c, hab)
	if pedido then
		local motivo = validoIndividual(c, pedido, alcance)
		if motivo then
			return nil, motivo
		end
		return pedido, nil
	end
	local ficha = B.Fichas[hab.Id]
	local candidatos: { ReglasProfeta.Candidato } = {}
	local t = ahora()
	local function evaluar(o: Combatiente)
		if validoIndividual(c, o, alcance) then
			return
		end
		-- Lo que ya tiene de esta ficha (la familia principal).
		local falta = false
		local restante = 0
		for fam, mag in ficha.Componentes do
			if familia(o, fam) < mag then
				falta = true
			end
		end
		local tabla = aplicaciones[o]
		local propia = tabla and tabla[`{hab.Id}#{claveEmisor(c)}`]
		if propia and propia.Hasta > t then
			restante = propia.Hasta - t
		end
		local h = o.Humanoid
		local p = o.Player
		table.insert(candidatos, {
			Clave = o,
			Id = if p then p.UserId else 0,
			Falta = falta,
			Puntaje = ReglasProfeta.Necesidad(hab.Id, {
				Ataque = o.Stats.Ataque,
				Poder = o.Stats.Poder,
				FraccionVida = if h.MaxHealth > 0 then h.Health / h.MaxHealth else 1,
				Defensor = rolDe(o) == "Defensor" or (o.Stats.MultiplicadorAmenaza or 1) > 1,
			}),
			Restante = restante,
			Distancia = (o.Raiz.Position - c.Raiz.Position).Magnitude,
		})
	end
	evaluar(c)
	for _, o in CombatManager.AliadosEnRadio(c, c.Raiz.Position, alcance) do
		if o ~= c then
			evaluar(o)
		end
	end
	local orden = ReglasProfeta.Ordenar(candidatos)
	if #orden == 0 then
		return c, nil
	end
	return orden[1].Clave :: Combatiente, nil
end

------------------------------------------------------------------------
-- Manejadores
------------------------------------------------------------------------

local function bendicion(c: Combatiente, hab: Habilidad)
	local o = destinos[c]
	destinos[c] = nil
	local alcance = alcanceBendicion(c, hab)
	if not o or validoIndividual(c, o, alcance) then
		CombatManager.Reembolsar(c, hab)
		CombatManager.Anunciar(c, "Ese aliado ya no está disponible.")
		return
	end
	local ficha = B.Fichas[hab.Id]
	local distancia = (o.Raiz.Position - c.Raiz.Position).Magnitude
	aplicar(c, o, hab.Id, {
		Componentes = ficha.Componentes,
		Duracion = ficha.Duracion,
		Overlay = B.Avatar.Potencia[hab.Id] == true,
		Extendido = distancia > hab.Rango + ClassConfig.ToleranciaRango,
	})
	CombatManager.EmitirVisual(o.Raiz.Position, "Estado", o.Modelo, hab.Nombre)
end

local function grupo(c: Combatiente, hab: Habilidad)
	local ficha = B.Fichas[hab.Id]
	local radio, base = radioGrupo(c, hab)
	local receptores = partyEn(c, radio)
	local id = hab.Id
	for _, o in receptores do
		local d = (o.Raiz.Position - c.Raiz.Position).Magnitude
		if id == "PROFETA_011" then
			-- La cura va antes del buff: el poder nuevo no la agranda.
			CombatManager.AplicarEfecto(
				c,
				o,
				{
					Tipo = "Cura",
					Base = B.Inspiracion.CuraBase,
					Factor = B.Inspiracion.CuraFactor,
				} :: any,
				id,
				hab
			)
		elseif id == "PROFETA_021" then
			CombatManager.DisiparSelectivo(o, B.Purificacion.Nivel, B.Purificacion.Maximo)
		end
		aplicar(c, o, id, {
			Componentes = ficha.Componentes,
			Duracion = ficha.Duracion,
			Overlay = B.Avatar.Potencia[id] == true,
			Extendido = d > base + 0.5,
		})
	end
	CombatManager.EmitirVisual(c.Raiz.Position, "Accion", c.Modelo, id, { Radio = radio })
end

-- Termina el Avatar de `c` antes de tiempo (muerte): lo que dio con él vuelve
-- a la base y lo que solo alcanzó por el alcance extra se termina.
local function terminarAvatar(c: Combatiente)
	if not avatares[c] then
		return
	end
	avatares[c] = nil
	local t = ahora()
	for receptor, tabla in aplicaciones do
		local cambio = false
		for _, a in tabla do
			if a.Emisor == c then
				if a.OverlayHasta and a.OverlayHasta > t then
					a.OverlayHasta = t
					cambio = true
				end
				if a.SoloAvatar and a.Hasta > t then
					a.Hasta = t
					cambio = true
				end
			end
		end
		if cambio then
			refrescar(receptor)
		end
	end
	CombatManager.PublicarEfectos(c)
end

local function avatar(c: Combatiente, hab: Habilidad)
	avatares[c] = ahora() + B.Avatar.Duracion
	CombatManager.Anunciar(c, hab.Nombre)
	CombatManager.EmitirVisual(c.Raiz.Position, "Accion", c.Modelo, hab.Id)
	CombatManager.PublicarEfectos(c)
end

local function pacto(c: Combatiente, hab: Habilidad)
	local t = ahora()
	local P = B.Pacto
	local n = 0
	for _, o in partyEn(c, math.max(CombatManager.RadioDe(c, hab), 1)) do
		local tabla = aplicaciones[o]
		if tabla then
			for _, a in tabla do
				if P.Elegibles[a.Skill] and not a.Extendido and not a.SoloAvatar and a.Hasta > t then
					local nuevo = ReglasProfeta.ExtenderPacto(
						a.Hasta,
						t,
						a.AplicadoEn,
						a.DuracionBase,
						P.Extension,
						P.TopeDuracion
					)
					-- Una sola vez por linaje, aunque no hubiera nada que alargar.
					a.Extendido = true
					if nuevo then
						a.Hasta = nuevo
					end
					a.ProtegidoHasta = math.min(t + P.Ventana, a.Hasta)
					n += 1
				end
			end
		end
		CombatManager.PublicarEfectos(o)
	end
	CombatManager.Anunciar(c, `{hab.Nombre}: {n} bendiciones`)
	CombatManager.EmitirVisual(c.Raiz.Position, "Accion", c.Modelo, hab.Id)
end

local ETIQUETAS = { Fisico = "Físico", Magico = "Mágico", Defensivo = "Defensivo", Soporte = "Soporte" }

-- Perfil del Legado de un receptor (sin buffs temporales: Stats es base +
-- nivel + equipo; los buffs del motor se suman aparte).
function ProfetaManager.PerfilLegado(o: Combatiente): { [string]: number }
	return ReglasProfeta.PerfilLegado({
		Ataque = o.Stats.Ataque,
		Poder = o.Stats.Poder,
		Rol = rolDe(o),
		Amenaza = o.Stats.MultiplicadorAmenaza,
	}, B.Legado.UmbralHibrido, B.Legado.MinimoHibrido)
end

local function legado(c: Combatiente, hab: Habilidad)
	for _, o in partyEn(c, math.max(CombatManager.RadioDe(c, hab), 1)) do
		local pesos = ProfetaManager.PerfilLegado(o)
		local comps = ReglasProfeta.Mezclar(pesos, B.Legado.Paquetes)
		local nombres = {}
		for nombre, _ in pesos do
			table.insert(nombres, ETIQUETAS[nombre] or nombre)
		end
		table.sort(nombres)
		-- Un solo Legado por receptor, venga de quien venga.
		aplicar(c, o, hab.Id, {
			Componentes = comps,
			Duracion = B.Legado.Duracion,
			Clave = hab.Id,
			Etiqueta = table.concat(nombres, " + "),
		})
	end
	CombatManager.EmitirVisual(c.Raiz.Position, "Accion", c.Modelo, hab.Id)
end

------------------------------------------------------------------------
-- Bendiciones de 10 minutos (031–062): sin selección, a vos y tu Party;
-- con una selección válida (vos o un jugador aliado), solo a ese.
------------------------------------------------------------------------

local function validoDiez(c: Combatiente, o: Combatiente, alcance: number): string?
	if not CombatManager.EstaVivo(o) then
		return "Ese jugador no está disponible."
	end
	if o == c then
		return nil
	end
	if not o.Player or o.EsInvocacion then
		return "Solo podés bendecir a jugadores."
	end
	if not CombatManager.PuedeAsistir(c, o) then
		return "No podés bendecir a un enemigo."
	end
	if not CombatManager.MismaInstancia(c, o) then
		return "Ese jugador no está disponible."
	end
	if (o.Raiz.Position - c.Raiz.Position).Magnitude > alcance + ClassConfig.ToleranciaRango then
		return "Está demasiado lejos."
	end
	return nil
end

-- Receptores de una de 10 min al ejecutarse (revalidados).
local function receptoresDiez(c: Combatiente, hab: Habilidad): { Combatiente }
	local pedido = pedidosDiez[c]
	pedidosDiez[c] = nil
	if pedido then
		local o = pedido :: Combatiente
		if validoDiez(c, o, math.max(hab.Rango, 1)) then
			return {}
		end
		return { o }
	end
	return partyEn(c, math.max(CombatManager.RadioDe(c, hab), 1))
end

local function puedeDiez(c: Combatiente, hab: Habilidad, pedido: Combatiente?): string?
	if pedido then
		local motivo = validoDiez(c, pedido, math.max(hab.Rango, 1))
		if motivo then
			return motivo
		end
	end
	pedidosDiez[c] = pedido or false
	return nil
end

local function diez(c: Combatiente, hab: Habilidad)
	local ficha = B.Diez[hab.Id]
	local receptores = receptoresDiez(c, hab)
	if #receptores == 0 then
		CombatManager.Reembolsar(c, hab)
		CombatManager.Anunciar(c, "Ya no hay a quién bendecir.")
		return
	end
	for _, o in receptores do
		-- Greater Might y Greater Shield se excluyen: el nuevo saca al otro.
		local excluye = ficha.Excluye
		local tabla = aplicaciones[o]
		if excluye and tabla then
			for k, a in tabla do
				if a.Skill == excluye then
					tabla[k] = nil
				end
			end
		end
		aplicar(c, o, hab.Id, { Componentes = ficha.Componentes, Duracion = B.DuracionDiez })
		CombatManager.EmitirVisual(o.Raiz.Position, "Estado", o.Modelo, hab.Nombre)
	end
end

-- Vitalize: cura y quita veneno y sangrado (los daños físicos en el tiempo y
-- los venenos con nombre que no son quemaduras).
local function esVenenoOSangrado(escuela: string, veneno: string?): boolean
	if escuela == "Fisico" then
		return true
	end
	return veneno ~= nil and string.find(veneno, "Quemadura", 1, true) == nil
end

local function vitalizar(c: Combatiente, hab: Habilidad)
	local v = B.Vitalizar
	for _, o in receptoresDiez(c, hab) do
		CombatManager.QuitarDanioTiempo(o, esVenenoOSangrado)
		CombatManager.AplicarEfecto(
			c,
			o,
			{ Tipo = "Cura", Base = v.CuraBase, Factor = v.CuraFactor } :: any,
			hab.Id,
			hab
		)
	end
end

-- Return: al punto de aparición neutral más cercano, solo en el mundo abierto.
local function motivoRetorno(o: Combatiente): string?
	local p = o.Player
	if not p then
		return "Solo jugadores."
	end
	if CombatManager.EnCombate(p) then
		return "No se puede volver en combate."
	end
	if CombatManager.InstanciaDe(o) ~= nil or p:GetAttribute("EnGuerra") or p:GetAttribute("EnArena") then
		return "Desde acá no se puede volver a la ciudad."
	end
	return nil
end

local function ciudadMasCercana(desde: Vector3): BasePart?
	local mejor: BasePart? = nil
	local dist = math.huge
	for _, x in workspace:GetDescendants() do
		if x:IsA("SpawnLocation") and x.Enabled and x.Neutral then
			local d = (x.Position - desde).Magnitude
			if d < dist then
				mejor, dist = x, d
			end
		end
	end
	return mejor
end

local function puedeRetorno(c: Combatiente, hab: Habilidad, pedido: Combatiente?): string?
	local motivo = motivoRetorno(c)
	if motivo then
		return motivo
	end
	if not ciudadMasCercana(c.Raiz.Position) then
		return "No hay una ciudad a la que volver."
	end
	return puedeDiez(c, hab, pedido)
end

local function retorno(c: Combatiente, hab: Habilidad)
	local n = 0
	for _, o in receptoresDiez(c, hab) do
		local p = o.Player
		local destino = ciudadMasCercana(o.Raiz.Position)
		if p and destino and not motivoRetorno(o) then
			if AntiCheat.Mover(p, CFrame.new(destino.Position + Vector3.new(0, 4, 0))) then
				n += 1
			end
		end
	end
	if n == 0 then
		CombatManager.Reembolsar(c, hab)
		CombatManager.Anunciar(c, "Nadie pudo volver a la ciudad.")
	end
end

------------------------------------------------------------------------
-- API
------------------------------------------------------------------------

-- Disipación ordinaria de bendiciones del Profeta (hasta `limite`, la más
-- reciente primero). Las que protege el Pacto no se quitan. Devuelve cuántas.
function ProfetaManager.Disipar(receptor: Combatiente, limite: number): number
	local tabla = aplicaciones[receptor]
	if not tabla then
		return 0
	end
	local t = ahora()
	-- Arcane Protection: la mitad (o lo que diga) de lo que se iba a quitar.
	limite = math.floor(limite * (1 - familia(receptor, "ResCancel")))
	local claves: { string } = {}
	for k, a in tabla do
		if a.Hasta > t and a.ProtegidoHasta <= t then
			table.insert(claves, k)
		end
	end
	table.sort(claves, function(x, y)
		local ax, ay = tabla[x], tabla[y]
		if ax.AplicadoEn ~= ay.AplicadoEn then
			return ax.AplicadoEn > ay.AplicadoEn
		end
		return x < y
	end)
	local n = 0
	for i = 1, math.min(#claves, math.max(0, math.floor(limite))) do
		tabla[claves[i]] = nil
		n += 1
	end
	if n > 0 then
		refrescar(receptor)
	end
	return n
end

-- Lo vigente de un receptor (QA y HUD): copia.
function ProfetaManager.Aplicaciones(receptor: Combatiente): { Aplicacion }
	return lista(receptor)
end

function ProfetaManager.Familia(receptor: Combatiente, nombre: string): number
	return familia(receptor, nombre)
end

function ProfetaManager.Limpiar(player: Player)
	local c = CombatManager.DeJugador(player)
	if c then
		quitarTodo(c)
		avatares[c] = nil
		destinos[c] = nil
		-- Lo que este Profeta les dio a otros se va con la próxima revisión
		-- (deja de estar autorizado al irse o cambiar de clase).
	end
end

------------------------------------------------------------------------
-- Init
------------------------------------------------------------------------

local function esProfetaId(hab: Habilidad): boolean
	return string.match(hab.Id, "^PROFETA_%d+$") ~= nil
end

function ProfetaManager.Init()
	assert(not iniciado, "ProfetaManager.Init() se llamó dos veces")
	iniciado = true

	CombatManager.RegistrarEspecial("PR_Bendicion", {
		Puede = function(c, hab, pedido)
			local o, motivo = elegirReceptor(c, hab, pedido)
			if motivo then
				return motivo
			end
			if o then
				destinos[c] = o
			end
			return nil
		end,
		Hacer = function(c, hab)
			bendicion(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("PR_Grupo", {
		Hacer = function(c, hab)
			grupo(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("PR_Avatar", {
		Hacer = function(c, hab)
			avatar(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("PR_Pacto", {
		Hacer = function(c, hab)
			pacto(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("PR_Diez", {
		Puede = function(c, hab, pedido)
			return puedeDiez(c, hab, pedido)
		end,
		Hacer = function(c, hab)
			diez(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("PR_Vitalizar", {
		Puede = function(c, hab, pedido)
			return puedeDiez(c, hab, pedido)
		end,
		Hacer = function(c, hab)
			vitalizar(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("PR_Retorno", {
		Puede = function(c, hab, pedido)
			return puedeRetorno(c, hab, pedido)
		end,
		Hacer = function(c, hab)
			retorno(c, hab)
		end,
	})
	CombatManager.RegistrarEspecial("PR_Legado", {
		Hacer = function(c, hab)
			legado(c, hab)
		end,
	})

	CombatManager.RegistrarModificadores({
		Stat = function(c: Combatiente, stat: any): number
			if stat == "Ataque" then
				return familia(c, "Ataque")
			elseif stat == "Poder" then
				return familia(c, "Poder")
			elseif stat == "Defensa" then
				-- Berserker Spirit: resta defensa (física y mágica).
				return -familia(c, "Pen_Defensa")
			end
			return 0
		end,
		ResisteInterrupcion = function(c: Combatiente): number
			return familia(c, "ResisteInterrupcion")
		end,
		ResistenciaMental = function(c: Combatiente): number
			return familia(c, "ResMental")
		end,
		DanioCritico = function(f: Combatiente): number
			local x = 1 + familia(f, "DanioCritico") / 100
			local h = contraCritico[f]
			if h and h > ahora() then
				x *= B.ContraCritico.Factor
			end
			return x
		end,
		DefensaCritico = function(o: Combatiente): number
			return 1 - familia(o, "DefensaCritico") / 100
		end,
		ElementoAtaque = function(f: Combatiente): string?
			return if familia(f, "ArmaSagrada") > 0 then "Sagrado" else nil
		end,
		ManaMaxima = function(c: Combatiente): number
			return 1 + familia(c, "ManaMax") / 100
		end,
		Defensa = function(o: Combatiente, escuela: any): number
			return if escuela == "Magico" then familia(o, "ResMagica") else familia(o, "DefensaFisica")
		end,
		Critico = function(f: Combatiente, escuela: any): number
			local propia = if escuela == "Magico" then familia(f, "CritMagico") else familia(f, "CritFisico")
			return math.max(propia, familia(f, "CritTodo"))
		end,
		Precision = function(f: Combatiente): number
			return familia(f, "Precision")
		end,
		Esquiva = function(c: Combatiente): number
			return familia(c, "Evasion") - familia(c, "Pen_Evasion")
		end,
		RegenVida = function(c: Combatiente): number
			return 1 + familia(c, "RegenVida") / 100
		end,
		RegenMana = function(c: Combatiente): number
			return 1 + regenManaPropia(c) / 100
		end,
		ResistenciaElemental = function(o: Combatiente, elemento: string): number
			return math.max(familia(o, "ResElemental"), familia(o, `Res_{elemento}`))
		end,
		DuracionDebuff = function(c: Combatiente): number
			return 1 - familia(c, "ReduccionDebuff") / 100
		end,
		DuracionControl = function(c: Combatiente, tipo: string?): number
			-- Resist Shock: solo aturdimientos; vale la mayor reducción.
			local aturdir = if tipo == "Aturdir" then familia(c, "ReduccionAturdir") else 0
			-- Con la protección de la Purificación no se suma otra reducción.
			if familia(c, "ReduccionDebuff") > 0 then
				return 1 - aturdir / 100
			end
			return 1 - math.max(familia(c, "ReduccionControl"), aturdir) / 100
		end,
		Recibido = function(o: Combatiente, escuela: any): number
			local f = 1 - familia(o, "Mitigacion") / 100
			-- Invigor: los ticks físicos (sangrado) duelen menos.
			local sangrado = familia(o, "ResSangrado")
			if sangrado > 0 and escuela == "Fisico" then
				local imp = CombatManager.ImpactoEnCurso()
				if imp and imp.Periodico then
					f *= 1 - sangrado / 100
				end
			end
			return f
		end,
		Infligido = function(f: Combatiente): number
			local x = familia(f, "DanioFinal")
			if x <= 0 then
				return 1
			end
			local imp = CombatManager.ImpactoEnCurso()
			if imp and imp.Reflejo then
				return 1
			end
			return 1 + x / 100
		end,
		Cadencia = function(c: Combatiente): number
			return 1 + familia(c, "VelAtaque") / 100
		end,
		Casteo = function(c: Combatiente): number
			return 1 + familia(c, "VelCasteo") / 100
		end,
		Costo = function(c: Combatiente, hab: Habilidad): number
			-- La transferencia del Arcanista y lo gratis nunca cambian.
			if hab.CostoMana <= 0 or hab.Especial == "ARC_Transferir" then
				return 1
			end
			local reduccion = familia(c, "Eficiencia")
			if avatarActivo(c) and esProfetaId(hab) and hab.Id ~= "PROFETA_001" and hab.Id ~= "PROFETA_025" then
				reduccion = math.max(reduccion, B.Avatar.Descuento)
			end
			-- El motor redondea para abajo: un costo positivo nunca queda en 0.
			local f = ReglasProfeta.FactorCosto(reduccion, B.Topes.Eficiencia)
			return math.max(f, 1 / hab.CostoMana)
		end,
		CuraHecha = function(f: Combatiente): number
			return 1 + familia(f, "CuraHecha") / 100
		end,
		VidaMaximaAbsoluta = function(c: Combatiente): number
			return 1 + familia(c, "VidaMax") / 100
		end,
		Efectos = function(c: Combatiente): { { Nombre: string, Hasta: number, Bueno: boolean } }
			local salida = {}
			local t = ahora()
			local vistos: { [string]: boolean } = {}
			for _, a in lista(c) do
				local nombre = NOMBRES[a.Skill] or a.Skill
				if a.Etiqueta then
					nombre = `{nombre}: {a.Etiqueta}`
				end
				if not vistos[nombre] then
					vistos[nombre] = true
					table.insert(salida, { Nombre = nombre, Hasta = a.Hasta, Bueno = true })
				end
			end
			local av = avatares[c]
			if av and av > t then
				table.insert(salida, { Nombre = NOMBRES.PROFETA_025, Hasta = av, Bueno = true })
			end
			return salida
		end,
	})

	-- Vencimientos y autorizaciones: cada 0,5 s, sobre los receptores con
	-- algo vigente (Party, no el servidor entero).
	local acumulado = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acumulado += dt
		if acumulado < 0.5 then
			return
		end
		acumulado = 0
		local t = ahora()
		for receptor, tabla in aplicaciones do
			local cambio = false
			for k, a in tabla do
				if a.Hasta <= t or not autorizada(receptor, a) then
					tabla[k] = nil
					cambio = true
				end
			end
			-- El overlay del Avatar que venció cambia la vida o el movimiento.
			if
				cambio
				or familia(receptor, "VidaMax") ~= (ultimaVida[receptor] or 0)
				or familia(receptor, "ManaMax") ~= (ultimoMana[receptor] or 0)
				or familia(receptor, "VelMovimiento") ~= (ultimoMovimiento[receptor] or 0)
			then
				refrescar(receptor)
			end
			if next(tabla) == nil then
				aplicaciones[receptor] = nil
			end
		end
	end)

	-- Counter Critical: un golpe fuerte (vida sacada) dobla el daño crítico.
	CombatManager.ImpactoResuelto:Connect(function(imp: CombatManager.Impacto)
		local o = imp.Objetivo
		if imp.AHp > 0 and familia(o, "ContraCritico") > 0 then
			if imp.AHp >= o.Humanoid.MaxHealth * B.ContraCritico.Umbral then
				contraCritico[o] = ahora() + B.ContraCritico.Duracion
				CombatManager.EmitirVisual(o.Raiz.Position, "Estado", o.Modelo, "Counter Critical")
			end
		end
	end)
	-- Kiss of Eva: más aire bajo el agua.
	Respiracion.RegistrarFactor(function(player: Player): number
		local c = CombatManager.DeJugador(player)
		return if c then 1 + familia(c, "Respiracion") / 100 else 1
	end)

	CombatManager.Murio:Connect(function(c: Combatiente)
		-- El receptor pierde sus bendiciones (no vuelven al revivir).
		aplicaciones[c] = nil
		ultimaVida[c] = nil
		ultimoMovimiento[c] = nil
		ultimoMana[c] = nil
		contraCritico[c] = nil
		-- El emisor pierde su Avatar.
		terminarAvatar(c)
	end)
	CombatManager.RegistrarCambioClase(function(player: Player)
		ProfetaManager.Limpiar(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		ProfetaManager.Limpiar(player)
	end)
end

-- ¿Está disparado el Counter Critical de `c`? (QA)
function ProfetaManager.ContraCriticoActivo(c: Combatiente): boolean
	local h = contraCritico[c]
	return h ~= nil and h > ahora()
end

-- Solo para pruebas de Studio: termina el Avatar ya.
function ProfetaManager.TerminarAvatar(c: Combatiente)
	if RunService:IsStudio() then
		terminarAvatar(c)
	end
end

return ProfetaManager
