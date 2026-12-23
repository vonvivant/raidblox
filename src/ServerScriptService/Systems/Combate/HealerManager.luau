--!strict
-- El Sanador usa el mismo cobro, daño, curación y coordinador de vida de las demás clases.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClassConfig = require(ReplicatedStorage.Configs.ClassConfig)
local Config = require(ReplicatedStorage.Configs.HealerConfig)
local B = require(ReplicatedStorage.Configs.HealerBalanceConfig)
local GameConfig = require(ReplicatedStorage.Configs.GameConfig)
local ReglasResurreccion = require(ReplicatedStorage.Modules.ReglasResurreccion)
local ReglasSanador = require(ReplicatedStorage.Modules.ReglasSanador)
local CombatManager = require(script.Parent.CombatManager)
local Resurrecciones = require(script.Parent.Resurrecciones)
local ZonasCombate = require(script.Parent.ZonasCombate)
local DataManager = require(script.Parent.Parent.DataManager)
local GrupoManager = require(script.Parent.Parent.GrupoManager)
local BandoManager = require(script.Parent.Parent.BandoManager)

type Combatiente = CombatManager.Combatiente
type Habilidad = ClassConfig.Habilidad
type Ficha = B.Ficha
type Zona = ZonasCombate.Zona
type Caida = ReglasResurreccion.Caida
type Fuente = { C: Combatiente, Jugador: Player, Generacion: number, Instancia: string? }
type Estado = { Fuente: Fuente, Hasta: number, Ficha: Ficha, Nombre: string }
type HoT = { Estado: Estado, Id: string, Potencia: number, Restantes: number, Siguiente: number }
type Enlace = {
	Estado: Estado,
	Objetivos: { Combatiente },
	Restante: number,
	Ventana: number,
	Gastado: number,
}
type Campo = { Estado: Estado, Zona: Zona }
type Reserva = { Caida: Caida, Token: string }
type Lanzamiento = { Estado: Estado, Id: string, Reservas: { Reserva } }

local Manager = {}
local hots: { [Combatiente]: { HoT } } = {}
local auras: { [Combatiente]: { Estado } } = {}
local avatares: { [Combatiente]: Estado } = {}
local prevenciones: { [Combatiente]: Estado } = {}
local enlaces: { [Combatiente]: Enlace } = {}
local campos: { [Combatiente]: { Campo } } = {}
local reservas: { [Combatiente]: Lanzamiento } = {}
-- 22/12: Impulso Vital (próxima cura +%, una vez) y Juramento de Rescate
-- (una cura al bajar del umbral de vida). Por objetivo.
local impulsos: { [Combatiente]: Estado } = {}
type Rescate = { Estado: Estado, Potencia: number }
local rescates: { [Combatiente]: Rescate } = {}
local iniciado = false

local function ahora(): number
	return CombatManager.Ahora()
end

local function ficha(h: Habilidad): Ficha
	return Config.BalancePorId[h.Id]
end

local function capturar(c: Combatiente): Fuente?
	local p = c.Player
	local datos = p and DataManager.GetData(p)
	if not p or not datos or datos.Clase ~= Config.ClaseId or p.Character ~= c.Modelo then
		return nil
	end
	return {
		C = c,
		Jugador = p,
		Generacion = CombatManager.GeneracionClase(p),
		Instancia = CombatManager.InstanciaDe(c),
	}
end

local function vigente(f: Fuente): boolean
	return f.Jugador.Parent == Players
		and f.Jugador.Character == f.C.Modelo
		and CombatManager.DeJugador(f.Jugador) == f.C
		and CombatManager.GeneracionClase(f.Jugador) == f.Generacion
		and CombatManager.InstanciaDe(f.C) == f.Instancia
		and CombatManager.EstaVivo(f.C)
end

local function mismoGrupo(p: Player, o: Player): boolean
	return p == o or GrupoManager.MismoGrupo(p, o)
end

local function permitido(p: Player, o: Player): boolean
	return mismoGrupo(p, o)
		and not BandoManager.SonRivales(p, o)
		and not (BandoManager.De(p) == "Neutral" and BandoManager.De(o) ~= "Neutral" and BandoManager.EnZonaPvP(o))
end

local function asociado(c: Combatiente, o: Combatiente): boolean
	local p, otro = c.Player, o.Player
	return p ~= nil
		and otro ~= nil
		and otro.Character == o.Modelo
		and CombatManager.DeJugador(otro) == o
		and permitido(p, otro)
		and CombatManager.PuedeAsistir(c, o)
end

local function elegible(c: Combatiente, o: Combatiente, centro: Vector3, radio: number): boolean
	return asociado(c, o)
		and (o.Raiz.Position - centro).Magnitude <= radio
		and CombatManager.LineaDeVision(centro, o.Raiz.Position)
end

local function vida(o: Combatiente): number
	local h = o.Humanoid
	return if h.MaxHealth > 0 then h.Health / h.MaxHealth else 1
end

local function aliados(c: Combatiente, centro: Vector3, f: Ficha): { Combatiente }
	local lista: { Combatiente } = {}
	local p = c.Player
	if not p then
		return lista
	end
	local vistos: { [Combatiente]: boolean } = {}
	local miembros = table.clone(GrupoManager.MiembrosDe(p))
	table.insert(miembros, p)
	for _, otro in miembros do
		local o = CombatManager.DeJugador(otro)
		if o and not vistos[o] and elegible(c, o, centro, f.Radio or f.Alcance) then
			vistos[o] = true
			table.insert(lista, o)
		end
	end
	table.sort(lista, function(a, b)
		local x, y = vida(a), vida(b)
		return ReglasSanador.Antes(x, (a.Player :: Player).UserId, y, (b.Player :: Player).UserId)
	end)
	return lista
end

local function estado(c: Combatiente, h: Habilidad, duracion: number): Estado?
	local f = capturar(c)
	return if f then { Fuente = f, Hasta = ahora() + duracion, Ficha = ficha(h), Nombre = h.Nombre } else nil
end

local function activo(e: Estado?, o: Combatiente, t: number): boolean
	return e ~= nil and e.Hasta > t and vigente(e.Fuente) and asociado(e.Fuente.C, o)
end

local function aviso(c: Combatiente, mensaje: string)
	CombatManager.Anunciar(c, mensaje)
end

local function reembolsar(c: Combatiente, h: Habilidad, mensaje: string, secuencia: number?)
	if secuencia and CombatManager.Reembolsar(c, h, secuencia) then
		aviso(c, mensaje)
	end
end

local function puedeAliado(c: Combatiente, h: Habilidad, o: Combatiente?): string?
	if not capturar(c) or not o or not elegible(c, o, c.Raiz.Position, CombatManager.AlcanceDe(c, h)) then
		return "Elegí un compañero vivo de tu Party dentro de alcance."
	end
	return nil
end

local function potencia(c: Combatiente, f: Ficha): number
	return (f.Base or 0) + (f.Factor or 0) * CombatManager.PoderEfectivo(c)
end

local function propagar(c: Combatiente, original: Combatiente, real: number)
	local e = enlaces[c]
	local t = ahora()
	if not e or not activo(e.Estado, c, t) or e.Restante < 1 then
		return
	end
	local f = e.Estado.Ficha
	if t - e.Ventana >= 1 then
		e.Ventana, e.Gastado = t, 0
	end
	local saldo = ReglasSanador.Presupuesto(real * (f.Fraccion or 0), (f.PorPulso or 0) - e.Gastado, e.Restante)
	local elegibles: { Combatiente } = {}
	for _, o in e.Objetivos do
		if o ~= original and vida(o) < 1 and elegible(c, o, c.Raiz.Position, f.Alcance) then
			table.insert(elegibles, o)
		end
	end
	for i, o in elegibles do
		-- Ruta sin propagación ni crítico. La amenaza corresponde a esta cura efectiva distinta.
		local aplicada = CombatManager.Curar(c, o, math.floor(saldo / (#elegibles - i + 1)), false, saldo)
		saldo -= aplicada
		e.Gastado += aplicada
		e.Restante -= aplicada
	end
end

local function curar(c: Combatiente, o: Combatiente, cantidad: number, criticos: boolean, tope: number?): number
	local avatar = avatares[c]
	if avatar and activo(avatar, c, ahora()) then
		cantidad *= avatar.Ficha.Fraccion or 1
	end
	local critico = criticos and math.random() < CombatManager.ProbabilidadCritico(c, "Magico")
	local real = CombatManager.Curar(
		c,
		o,
		math.min(tope or math.huge, cantidad * (if critico then ClassConfig.MultiplicadorCritico else 1)),
		critico,
		tope
	)
	if real > 0 then
		propagar(c, o, real)
	end
	return real
end

local function cura(c: Combatiente, h: Habilidad, o: Combatiente?)
	if o then
		curar(c, o, potencia(c, ficha(h)), true)
	end
end

local function curarGrupo(c: Combatiente, h: Habilidad, plena: boolean)
	local f = ficha(h)
	for i, o in aliados(c, c.Raiz.Position, f) do
		if i > (f.Max or 6) then
			break
		end
		curar(c, o, if plena then o.Humanoid.MaxHealth else potencia(c, f), not plena)
	end
end

local function aplicarHot(c: Combatiente, h: Habilidad, o: Combatiente?)
	if not o then
		return
	end
	local f = ficha(h)
	local intervalo, pulsos = f.Intervalo or 1, f.Pulsos or 1
	local e = estado(c, h, intervalo * pulsos + B.IntervaloRevision)
	if not e then
		return
	end
	local lista: { HoT } = hots[o] or {}
	hots[o] = lista
	local entrada =
		{ Estado = e, Id = h.Id, Potencia = potencia(c, f), Restantes = pulsos, Siguiente = ahora() + intervalo }
	for i, x in lista do
		if x.Estado.Fuente.C == c and x.Id == h.Id then
			lista[i] = entrada
			CombatManager.PublicarEfectos(o)
			return
		end
	end
	if #lista >= B.MaxHoTPorObjetivo then
		table.remove(lista, 1)
	end
	table.insert(lista, entrada)
	CombatManager.PublicarEfectos(o)
end

local function escogerCentro(c: Combatiente, h: Habilidad, apunte: Vector3?): Vector3?
	local origen = c.Raiz.Position
	local punto = apunte or origen
	local centro = ZonasCombate.AlSuelo(punto, { c.Modelo })
	if
		(punto - origen).Magnitude > CombatManager.AlcanceDe(c, h)
		or (centro - origen).Magnitude > CombatManager.AlcanceDe(c, h)
		or not CombatManager.LineaDeVision(origen, centro + Vector3.new(0, 1, 0))
	then
		return nil
	end
	return centro
end

local function zona(c: Combatiente, h: Habilidad, _o: Combatiente?, apunte: Vector3?)
	local f = ficha(h)
	local intervalo, pulsos = f.Intervalo or 2, f.Pulsos or 1
	local duracion = intervalo * pulsos
	local e, centro = estado(c, h, duracion), escogerCentro(c, h, apunte)
	if not e or not centro then
		reembolsar(c, h, "El campo ya no se puede colocar.", CombatManager.UltimoCobro(c, h.Id))
		return
	end
	local curaRestante = if f.Base then f.Presupuesto or 0 else 0
	local escudoRestante = f.PresupuestoEscudo or 0
	local centroZona = centro + Vector3.new(0, 1, 0)
	local realizados = 0
	local z = ZonasCombate.Crear({
		Duenio = c,
		Centro = centro,
		Radio = f.Radio or 15,
		Duracion = duracion,
		Intervalo = intervalo,
		Nombre = h.Nombre,
		Color = Color3.fromRGB(130, 233, 190),
		AlPulso = function(_enemigos, area)
			if not vigente(e.Fuente) then
				area.Hasta = 0
				return
			end
			if realizados >= pulsos then
				return
			end
			realizados += 1
			for i, o in aliados(c, centroZona, f) do
				if i > (f.Max or 6) then
					break
				end
				if f.Base and curaRestante > 0 then
					curaRestante -= curar(c, o, potencia(c, f), false, curaRestante)
				end
				-- Paraíso: escudo chico por pulso, dentro de un presupuesto total
				-- del campo (conserva el mayor: no se apila por quedarse).
				local escudo = f.Escudo
				if escudo and escudoRestante > 0 then
					local cantidad = math.min(escudo, escudoRestante)
					CombatManager.DarEscudo(o, cantidad, intervalo + 0.5, true)
					escudoRestante -= cantidad
				end
				if f.Limite then
					CombatManager.DisiparSelectivo(o, f.Nivel or 1, f.Limite)
				end
			end
		end,
	})
	local lista: { Campo } = campos[c] or {}
	campos[c] = lista
	if #lista >= B.MaxZonasPorFuente then
		local anterior = table.remove(lista, 1)
		if anterior then
			anterior.Zona.Hasta = 0
		end
	end
	table.insert(lista, { Estado = e, Zona = z })
end

local function disipar(c: Combatiente, h: Habilidad, o: Combatiente?)
	if o then
		local f = ficha(h)
		if CombatManager.DisiparSelectivo(o, f.Nivel or 1, f.Limite or 1) == 0 then
			reembolsar(c, h, "El aliado ya no tiene debilitamientos elegibles.", CombatManager.UltimoCobro(c, h.Id))
		end
	end
end

local function otorgarEscudo(c: Combatiente, o: Combatiente, f: Ficha, segundos: number)
	local maximo = math.floor(o.Humanoid.MaxHealth * (f.Vida or 0.25))
	local cantidad = math.min(maximo, potencia(c, f))
	if cantidad >= 1 then
		CombatManager.DarEscudo(o, cantidad, segundos, true)
	end
end

local function aura(c: Combatiente, h: Habilidad, legado: boolean)
	local f = ficha(h)
	local e = estado(c, h, f.Duracion or 1)
	if not e then
		return
	end
	for i, o in aliados(c, c.Raiz.Position, f) do
		if i > (f.Max or 6) then
			break
		end
		local lista: { Estado } = auras[o] or {}
		auras[o] = lista
		for j = #lista, 1, -1 do
			local vieja = lista[j]
			if vieja.Nombre == e.Nombre and vieja.Fuente.C == c then
				table.remove(lista, j)
			end
		end
		table.insert(lista, e)
		if legado then
			otorgarEscudo(c, o, f, B.DuracionEscudoLegado)
			CombatManager.DisiparSelectivo(o, f.Nivel or 1, f.Limite or 1)
		end
		CombatManager.PublicarEfectos(o)
	end
end

local function auraFactor(o: Combatiente, campo: "Cura" | "Mitigacion" | "Resistencia"): number
	local mejor = 1
	local t = ahora()
	local lista: { Estado } = auras[o] or {}
	for _, e in lista do
		if activo(e, o, t) and (o.Raiz.Position - e.Fuente.C.Raiz.Position).Magnitude <= e.Ficha.Alcance then
			if campo == "Mitigacion" then
				mejor = math.min(mejor, e.Ficha.Mitigacion or 1)
			elseif campo == "Resistencia" then
				-- Aurora: acorta los debilitamientos disipables (factor ≤ 1).
				mejor = math.min(mejor, 1 - math.clamp(e.Ficha.Resistencia or 0, 0, 0.5))
			else
				mejor = math.max(mejor, e.Ficha.Fraccion or 1)
			end
		end
	end
	return mejor
end

local function proteger(c: Combatiente, h: Habilidad, o: Combatiente): boolean
	local t = ahora()
	if activo(prevenciones[o], o, t) or CombatManager.PrevencionReciente(o, B.BloqueoPrevencion) then
		return false
	end
	local e = estado(c, h, ficha(h).Duracion or 1)
	if not e then
		return false
	end
	prevenciones[o] = e
	CombatManager.PublicarEfectos(o)
	return true
end

local function prevenir(o: Combatiente, _fuente: Combatiente?, _danio: number): number?
	local e = prevenciones[o]
	if not e or not activo(e, o, ahora()) or CombatManager.PrevencionReciente(o, B.BloqueoPrevencion) then
		return nil
	end
	prevenciones[o] = nil
	CombatManager.PausarPrevencion(o, B.BloqueoPrevencion)
	CombatManager.PublicarEfectos(o)
	CombatManager.EmitirVisual(o.Raiz.Position, "Estado", o.Modelo, e.Nombre)
	return math.max(1, math.floor(o.Humanoid.MaxHealth * (e.Ficha.Vida or 0.15)))
end

local function liberar(c: Combatiente)
	local r = reservas[c]
	reservas[c] = nil
	if r then
		for _, x in r.Reservas do
			Resurrecciones.Liberar(x.Caida, x.Token)
		end
	end
end

local function caidoElegible(e: Estado, x: Caida): boolean
	local c = e.Fuente.C
	return vigente(e.Fuente)
		and x.Instancia == e.Fuente.Instancia
		and x.Jugador.Parent == Players
		and permitido(e.Fuente.Jugador, x.Jugador)
		and (x.Posicion - c.Raiz.Position).Magnitude <= e.Ficha.Alcance
		and CombatManager.LineaDeVision(c.Raiz.Position, x.Posicion + Vector3.new(0, 1, 0))
end

local function reservar(
	c: Combatiente,
	h: Habilidad,
	_o: Combatiente?,
	_punto: Vector3?,
	seleccionado: Player?
): string?
	liberar(c)
	if h.SeleccionCaido and not seleccionado then
		return "Elegí al compañero caído en el marco de Party."
	end
	local ttl = h.TiempoCasteo + B.ReservaCaida
	local e = estado(c, h, ttl)
	if not e then
		return "No podés iniciar una resurrección."
	end
	local lista, motivo = Resurrecciones.Candidatas(c, c.Raiz.Position, e.Ficha.Alcance, B.VentanaCaida, function(p)
		return (not seleccionado or p == seleccionado) and permitido(e.Fuente.Jugador, p)
	end)
	table.sort(lista, function(a, b)
		return ReglasSanador.Antes(
			(a.Posicion - c.Raiz.Position).Magnitude,
			a.Jugador.UserId,
			(b.Posicion - c.Raiz.Position).Magnitude,
			b.Jugador.UserId
		)
	end)
	local tomadas: { Reserva } = {}
	for _, caida in lista do
		if #tomadas >= math.min(e.Ficha.Max or 1, GameConfig.Grupos.MaxMiembros - 1) then
			break
		end
		if caidoElegible(e, caida) then
			local token = Resurrecciones.Reservar(caida, c, ttl)
			if token then
				table.insert(tomadas, { Caida = caida, Token = token })
			end
		end
	end
	if #tomadas == 0 then
		return motivo or "No hay un compañero elegible para resucitar."
	end
	reservas[c] = { Estado = e, Id = h.Id, Reservas = tomadas }
	return nil
end

local function revisarReserva(c: Combatiente, h: Habilidad): string?
	local r = reservas[c]
	if r and r.Id == h.Id and r.Estado.Hasta > ahora() then
		for _, x in r.Reservas do
			if x.Caida.Token == x.Token and x.Caida.ReservaHasta > ahora() and caidoElegible(r.Estado, x.Caida) then
				return nil
			end
		end
	end
	liberar(c)
	return "Ningún compañero sigue disponible para la resurrección."
end

local function resucitar(c: Combatiente, h: Habilidad)
	local r = reservas[c]
	reservas[c] = nil
	local secuencia = CombatManager.UltimoCobro(c, h.Id)
	if not r or r.Id ~= h.Id then
		reembolsar(c, h, "No se pudo resucitar a nadie.", secuencia)
		return
	end
	local total = #r.Reservas
	local terminar = ReglasSanador.Resultados(total, function(exitos: number)
		if exitos == 0 then
			reembolsar(c, h, "No volvió nadie. Se devolvió el costo.", secuencia)
		elseif c.Player and c.Player.Parent == Players then
			aviso(c, ("Compañeros resucitados: %d de %d."):format(exitos, total))
		end
	end)
	for i, x in r.Reservas do
		local caida = x.Caida
		local function resultado(ok: boolean)
			terminar(i, ok)
		end
		if
			not caidoElegible(r.Estado, caida)
			or not Resurrecciones.Revivir(caida, x.Token, {
				Vida = r.Estado.Ficha.Vida or 0.3,
				Recurso = r.Estado.Ficha.Recurso,
				Aviso = c.Nombre .. " te resucitó.",
				AlTerminar = resultado,
			})
		then
			Resurrecciones.Liberar(caida, x.Token)
			resultado(false)
		end
	end
end

local function revisar(t: number)
	for o, lista in hots do
		local cambio = false
		for i = #lista, 1, -1 do
			local x = lista[i]
			local c = x.Estado.Fuente.C
			if activo(x.Estado, o, t) and t >= x.Siguiente and x.Restantes > 0 then
				x.Restantes -= 1
				x.Siguiente += x.Estado.Ficha.Intervalo or 1
				curar(c, o, x.Potencia, true)
			end
			if not activo(x.Estado, o, t) or x.Restantes <= 0 then
				table.remove(lista, i)
				cambio = true
			end
		end
		if #lista == 0 then
			hots[o] = nil
		end
		if cambio then
			CombatManager.PublicarEfectos(o)
		end
	end
	for o, lista in auras do
		local cambio = false
		for i = #lista, 1, -1 do
			if not activo(lista[i], o, t) then
				table.remove(lista, i)
				cambio = true
			end
		end
		if #lista == 0 then
			auras[o] = nil
		end
		if cambio then
			CombatManager.PublicarEfectos(o)
		end
	end
	for o, e in prevenciones do
		if not activo(e, o, t) then
			prevenciones[o] = nil
			CombatManager.PublicarEfectos(o)
		end
	end
	for o, e in impulsos do
		if not activo(e, o, t) then
			impulsos[o] = nil
			CombatManager.PublicarEfectos(o)
		end
	end
	for o, x in rescates do
		if not activo(x.Estado, o, t) then
			rescates[o] = nil
			CombatManager.PublicarEfectos(o)
		end
	end
	for c, e in avatares do
		if not activo(e, c, t) then
			avatares[c] = nil
			CombatManager.PublicarEfectos(c)
		end
	end
	for c, e in enlaces do
		if not activo(e.Estado, c, t) or e.Restante < 1 then
			enlaces[c] = nil
			CombatManager.PublicarEfectos(c)
		end
	end
	for c, lista in campos do
		for i = #lista, 1, -1 do
			local x = lista[i]
			if not activo(x.Estado, c, t) or x.Zona.Hasta <= t then
				x.Zona.Hasta = 0
				table.remove(lista, i)
			end
		end
		if #lista == 0 then
			campos[c] = nil
		end
	end
	for c, r in reservas do
		if not activo(r.Estado, c, t) or not c.Casteo or c.Casteo.Habilidad.Id ~= r.Id then
			liberar(c)
		end
	end
end

function Manager.Init()
	assert(not iniciado, "HealerManager.Init ya se llamó")
	iniciado = true
	local R = CombatManager.RegistrarEspecial
	R("HE_Cura", { Puede = puedeAliado, Hacer = cura })
	R("HE_HoT", { Puede = puedeAliado, Hacer = aplicarHot })
	R("HE_CuraGrupo", {
		Hacer = function(c, h)
			curarGrupo(c, h, false)
		end,
	})
	R("HE_Plena", {
		Hacer = function(c, h)
			curarGrupo(c, h, true)
		end,
	})
	R("HE_Disipar", {
		Puede = function(c, h, o)
			local motivo = puedeAliado(c, h, o)
			if motivo then
				return motivo
			end
			local f = ficha(h)
			return if o and CombatManager.DisiparSelectivo(o, f.Nivel or 1, 1, true) > 0
				then nil
				else "El aliado no tiene debilitamientos elegibles."
		end,
		Hacer = disipar,
	})
	R("HE_DisiparGrupo", {
		Hacer = function(c, h)
			local f = ficha(h)
			local afectados = 0
			for _, o in aliados(c, c.Raiz.Position, f) do
				if CombatManager.DisiparSelectivo(o, f.Nivel or 1, f.Limite or 1) > 0 then
					afectados += 1
					if afectados >= (f.Max or 6) then
						break
					end
				end
			end
			if afectados == 0 then
				reembolsar(c, h, "Tu Party no tiene debilitamientos elegibles.", CombatManager.UltimoCobro(c, h.Id))
			end
		end,
	})
	R("HE_Impulso", {
		Puede = puedeAliado,
		Hacer = function(c, h, o)
			local e = estado(c, h, ficha(h).Duracion or 1)
			if o and e then
				-- Uno por objetivo: el nuevo reemplaza al anterior (no se apila).
				impulsos[o] = e
				CombatManager.PublicarEfectos(o)
			end
		end,
	})
	R("HE_Rescate", {
		Puede = puedeAliado,
		Hacer = function(c, h, o)
			local f = ficha(h)
			local e = estado(c, h, f.Duracion or 1)
			if o and e then
				rescates[o] = { Estado = e, Potencia = potencia(c, f) }
				CombatManager.PublicarEfectos(o)
			end
		end,
	})
	R("HE_HoTGrupo", {
		Hacer = function(c, h)
			local f = ficha(h)
			local n = 0
			for i, o in aliados(c, c.Raiz.Position, f) do
				if i > (f.Max or 6) then
					break
				end
				aplicarHot(c, h, o)
				n += 1
			end
			if n == 0 then
				reembolsar(c, h, "No hay compañeros cerca para regenerar.", CombatManager.UltimoCobro(c, h.Id))
			end
		end,
	})
	R("HE_Zona", {
		Puede = function(c, h, _o, punto)
			return if capturar(c) and escogerCentro(c, h, punto)
				then nil
				else "El campo requiere una posición visible y cercana."
		end,
		Hacer = zona,
	})
	R("HE_Resucitar", { Puede = reservar, Hacer = resucitar }, revisarReserva)
	R("HE_Escudo", {
		Puede = puedeAliado,
		Hacer = function(c, h, o)
			local f = ficha(h)
			if o then
				otorgarEscudo(c, o, f, f.Duracion or 1)
			end
		end,
	})
	R("HE_Vinculo", {
		Hacer = function(c, h)
			local f = ficha(h)
			local e = estado(c, h, f.Duracion or 1)
			if not e then
				return
			end
			local objetivos: { Combatiente } = {}
			for _, o in aliados(c, c.Raiz.Position, f) do
				if o ~= c then
					table.insert(objetivos, o)
				end
				if #objetivos >= (f.Max or 3) then
					break
				end
			end
			if #objetivos == 0 then
				reembolsar(c, h, "No hay compañeros disponibles para vincular.", CombatManager.UltimoCobro(c, h.Id))
				return
			end
			enlaces[c] =
				{ Estado = e, Objetivos = objetivos, Restante = f.Presupuesto or 0, Ventana = ahora(), Gastado = 0 }
			CombatManager.PublicarEfectos(c)
		end,
	})
	R("HE_Prevencion", {
		Puede = puedeAliado,
		Hacer = function(c, h, o)
			if not o or not proteger(c, h, o) then
				reembolsar(
					c,
					h,
					"El aliado ya tiene protección o recién evitó una caída.",
					CombatManager.UltimoCobro(c, h.Id)
				)
			end
		end,
	})
	R("HE_PrevencionGrupo", {
		Hacer = function(c, h)
			local f = ficha(h)
			local protegidos = 0
			for i, o in aliados(c, c.Raiz.Position, f) do
				if i <= (f.Max or 6) and proteger(c, h, o) then
					protegidos += 1
				end
			end
			if protegidos == 0 then
				reembolsar(
					c,
					h,
					"Ningún aliado está disponible para la protección.",
					CombatManager.UltimoCobro(c, h.Id)
				)
			end
		end,
	})
	R("HE_CuraCritica", {
		Puede = function(c, h, o)
			local motivo = puedeAliado(c, h, o)
			if motivo then
				return motivo
			end
			return if o and vida(o) <= (ficha(h).Vida or 0) then nil else "El aliado tiene demasiada vida."
		end,
		Hacer = cura,
	})
	R("HE_Aura", {
		Hacer = function(c, h)
			aura(c, h, false)
		end,
	})
	R("HE_Legado", {
		Hacer = function(c, h)
			aura(c, h, true)
		end,
	})
	R("HE_Avatar", {
		Hacer = function(c, h)
			local e = estado(c, h, ficha(h).Duracion or 1)
			if e then
				avatares[c] = e
			end
			CombatManager.PublicarEfectos(c)
		end,
	})
	CombatManager.RegistrarPrevencionMuerte(prevenir)
	CombatManager.RegistrarModificadores({
		CuraRecibida = function(c)
			local f = auraFactor(c, "Cura")
			local imp = impulsos[c]
			if imp and activo(imp, c, ahora()) then
				-- No se multiplican: vale el mayor (el motor acota igual).
				f = math.max(f, imp.Ficha.Fraccion or 1)
			end
			return f
		end,
		Recibido = function(c)
			return auraFactor(c, "Mitigacion")
		end,
		Casteo = function(c)
			local e = avatares[c]
			return if e and activo(e, c, ahora()) then e.Ficha.VelCasteo or 1 else 1
		end,
		ResisteInterrupcion = function(c)
			return if activo(avatares[c], c, ahora()) then B.ResistenciaInterrupcion else 0
		end,
		DuracionDebuff = function(o, nivel)
			local t = ahora()
			local factor = auraFactor(o, "Resistencia")
			for c, lista in campos do
				for _, campo in lista do
					local e, z = campo.Estado, campo.Zona
					if
						e.Ficha.Fraccion
						and (e.Ficha.Nivel or 0) >= nivel
						and z.Hasta > t
						and activo(e, o, t)
						and elegible(c, o, z.Parametros.Centro + Vector3.new(0, 1, 0), z.Parametros.Radio)
					then
						factor = math.min(factor, 1 - e.Ficha.Fraccion)
					end
				end
			end
			return factor
		end,
		Efectos = function(o)
			local t = ahora()
			local salida: { { Nombre: string, Hasta: number, Bueno: boolean } } = {}
			local function mostrar(e: Estado?)
				if e and activo(e, o, t) then
					table.insert(salida, { Nombre = e.Nombre, Hasta = e.Hasta, Bueno = true })
				end
			end
			local curas: { HoT } = hots[o] or {}
			local bendiciones: { Estado } = auras[o] or {}
			for _, x in curas do
				mostrar(x.Estado)
			end
			for _, e in bendiciones do
				if (o.Raiz.Position - e.Fuente.C.Raiz.Position).Magnitude <= e.Ficha.Alcance then
					mostrar(e)
				end
			end
			mostrar(avatares[o])
			mostrar(prevenciones[o])
			mostrar(impulsos[o])
			mostrar(if rescates[o] then rescates[o].Estado else nil)
			mostrar(if enlaces[o] then enlaces[o].Estado else nil)
			return salida
		end,
	})
	-- Impulso Vital: se consume con la PRIMERA curación efectiva que recibe.
	CombatManager.CuraAplicada:Connect(function(_fuente, o, real)
		if real > 0 and impulsos[o] then
			impulsos[o] = nil
			CombatManager.PublicarEfectos(o)
		end
	end)
	-- Juramento de Rescate: una sola cura cuando la vida baja del umbral
	-- estando vivo. Se quita ANTES de curar (idempotente: un segundo golpe
	-- en el mismo paso no vuelve a curar). Una cura no dispara daño.
	CombatManager.DanioAplicado:Connect(function(_fuente, o)
		local x = rescates[o]
		if not x then
			return
		end
		if not activo(x.Estado, o, ahora()) then
			rescates[o] = nil
			CombatManager.PublicarEfectos(o)
			return
		end
		if CombatManager.EstaVivo(o) and vida(o) < (x.Estado.Ficha.Vida or 0.35) then
			rescates[o] = nil
			curar(x.Estado.Fuente.C, o, x.Potencia, false)
			CombatManager.PublicarEfectos(o)
		end
	end)
	CombatManager.Murio:Connect(function(c)
		liberar(c)
		impulsos[c] = nil
		rescates[c] = nil
		revisar(ahora())
	end)
	CombatManager.RegistrarCambioClase(function(_p, c)
		if c then
			liberar(c)
		end
		revisar(ahora())
	end)
	local siguiente = 0
	RunService.Heartbeat:Connect(function()
		local t = ahora()
		if t >= siguiente then
			siguiente = t + B.IntervaloRevision
			revisar(t)
		end
	end)
end

return Manager
