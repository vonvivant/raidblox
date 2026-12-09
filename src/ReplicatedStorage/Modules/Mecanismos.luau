--!strict
-- Mecanismos: las reglas de cerraduras, cofres y trampas, sin Roblox.
--
-- Estado y transiciones en un solo lugar, con funciones que comprueban y
-- cambian en el mismo paso (sin ceder el hilo entre las dos cosas). Así dos
-- jugadores no pueden reservar, abrir, desarmar ni reclamar lo mismo a la vez:
-- el segundo encuentra el estado que dejó el primero.
--
-- Las posiciones no viven acá: las guardan CerradurasManager y TrampasManager
-- en el servidor, que también miden las distancias. Este módulo se replica (el
-- código es público, como todo en ReplicatedStorage), pero los registros con
-- datos existen solo en la memoria del servidor.
--
--   Cerradura: Bloqueada → Abriendose (reservada) → Desbloqueada
--   Trampa:    Armada → Desarmandose (reservada) → Desarmada
--              Armada → Activada (alguien la pisó, o falló el desarme)

local MecanismosConfig = require(script.Parent.Parent.Configs.MecanismosConfig)

export type TipoCerradura = "Puerta" | "Cofre" | "Mecanismo"
export type EstadoCerradura = "Bloqueada" | "Abriendose" | "Desbloqueada"
export type EstadoTrampa = "Armada" | "Desarmandose" | "Desarmada" | "Activada"
export type Reserva = { Usuario: number, Hasta: number }

-- Definición, tal como la escribe una mazmorra.
export type DefCerradura = {
	Id: string,
	Instancia: string,
	Tipo: TipoCerradura,
	Dificultad: string,
	ProtegidaPorJefe: boolean?,
	-- Si hace falta abrirla para terminar la mazmorra.
	Requerida: boolean?,
	-- Cómo se abre sin Asesino ("Jefe": al morir el jefe; "Sala": al despejar
	-- la sala; "Llave": con una llave del botín). Obligatoria si es requerida.
	Alternativa: string?,
	-- Solo una instancia diseñada para exigir esa clase puede omitir la
	-- alternativa de una cerradura requerida.
	ExigeClase: string?,
}

export type Cerradura = DefCerradura & {
	Estado: EstadoCerradura,
	Reserva: Reserva?,
	JefeVivo: boolean,
	AbiertaPor: number?, -- UserId; 0 si la abrió una alternativa
	Reclamos: { [number]: boolean },
}

export type DefTrampa = {
	Id: string,
	Instancia: string,
	Dificultad: string,
	Origen: "Mazmorra" | "Jugador",
	Duenio: number?, -- UserId, trampas de jugador
	-- Qué pasa si falla el desarme: queda armada o se activa sobre quien desarmaba.
	AlFallar: "Armada" | "Activar",
}

export type Trampa = DefTrampa & {
	Estado: EstadoTrampa,
	Reserva: Reserva?,
	Detectada: { [number]: number }, -- UserId → hasta cuándo la ve
}

export type Fallos = { [number]: { number } } -- UserId → instantes de los fallos

local Mecanismos = {}

local function existeDificultad(d: string): boolean
	return (MecanismosConfig.Ganzua :: any)[d] ~= nil
end

------------------------------------------------------------------------
-- Definiciones
------------------------------------------------------------------------

-- Motivo por el que una definición de cerradura es inválida, o nil. La regla
-- de fondo: un mecanismo necesario para terminar una mazmorra tiene que tener
-- una vía sin Asesino, salvo que la instancia exija la clase a propósito.
function Mecanismos.Validar(def: DefCerradura): string?
	if not existeDificultad(def.Dificultad) then
		return `{def.Id}: dificultad desconocida {def.Dificultad}`
	end
	if def.Requerida and def.Alternativa == nil and def.ExigeClase == nil then
		return `{def.Id}: es requerida y no tiene alternativa sin Asesino`
	end
	if
		def.Alternativa ~= nil
		and def.Alternativa ~= "Jefe"
		and def.Alternativa ~= "Sala"
		and def.Alternativa ~= "Llave"
	then
		return `{def.Id}: alternativa desconocida {def.Alternativa}`
	end
	if def.Alternativa == "Jefe" and not def.ProtegidaPorJefe then
		return `{def.Id}: se abre con el jefe pero no está atada al jefe`
	end
	return nil
end

function Mecanismos.NuevaCerradura(def: DefCerradura): (Cerradura?, string?)
	local motivo = Mecanismos.Validar(def)
	if motivo then
		return nil, motivo
	end
	local c = table.clone(def) :: any
	c.Estado = "Bloqueada"
	c.Reserva = nil
	c.JefeVivo = def.ProtegidaPorJefe == true
	c.AbiertaPor = nil
	c.Reclamos = {}
	return c :: Cerradura, nil
end

function Mecanismos.NuevaTrampa(def: DefTrampa): (Trampa?, string?)
	if not existeDificultad(def.Dificultad) then
		return nil, `{def.Id}: dificultad desconocida {def.Dificultad}`
	end
	if def.Origen == "Jugador" and def.Duenio == nil then
		return nil, `{def.Id}: trampa de jugador sin dueño`
	end
	local t = table.clone(def) :: any
	t.Estado = "Armada"
	t.Reserva = nil
	t.Detectada = {}
	return t :: Trampa, nil
end

------------------------------------------------------------------------
-- Fallos (contra el spam)
------------------------------------------------------------------------

local function podar(lista: { number }, ahora: number)
	local ventana = MecanismosConfig.Fallos.Ventana
	for i = #lista, 1, -1 do
		if ahora - lista[i] >= ventana then
			table.remove(lista, i)
		end
	end
end

-- Segundos que le faltan a un jugador para poder intentar de nuevo (0 si ya).
function Mecanismos.EsperaFallo(fallos: Fallos, usuario: number, ahora: number): number
	local lista = fallos[usuario]
	if not lista then
		return 0
	end
	podar(lista, ahora)
	if #lista == 0 then
		fallos[usuario] = nil
		return 0
	end
	local F = MecanismosConfig.Fallos
	local espera = lista[#lista] + F.Espera - ahora
	if #lista >= F.Maximo then
		espera = math.max(espera, lista[1] + F.Ventana - ahora)
	end
	return math.max(0, espera)
end

function Mecanismos.RegistrarFallo(fallos: Fallos, usuario: number, ahora: number)
	local lista = fallos[usuario] or {}
	fallos[usuario] = lista
	podar(lista, ahora)
	table.insert(lista, ahora)
end

------------------------------------------------------------------------
-- Reservas (comunes a cerraduras y trampas)
------------------------------------------------------------------------

local function reservaVigente(r: Reserva?, ahora: number): Reserva?
	if r and r.Hasta > ahora then
		return r
	end
	return nil
end

------------------------------------------------------------------------
-- Cerraduras
------------------------------------------------------------------------

-- Por qué este jugador no puede forzar esta cerradura con este método
-- ("Ganzua" = UNLOCK, "Cripto" = Cripto-Análisis), o nil.
function Mecanismos.PuedeForzar(c: Cerradura, metodo: string, usuario: number, ahora: number, fallos: Fallos): string?
	if c.Estado == "Desbloqueada" then
		return "Ya está abierta."
	end
	if c.ProtegidaPorJefe and c.JefeVivo then
		return "Un poder la sella mientras el jefe siga vivo."
	end
	local permitidas = MecanismosConfig.Metodos[metodo]
	if not permitidas or not permitidas[c.Dificultad] then
		return if metodo == "Cripto"
			then "Cripto-Análisis es para mecanismos épicos o legendarios."
			else "Es demasiado compleja para una ganzúa: hace falta Cripto-Análisis."
	end
	local r = reservaVigente(c.Reserva, ahora)
	if r then
		return if r.Usuario == usuario then "Ya la estás forzando." else "Otro jugador la está forzando."
	end
	if metodo == "Ganzua" then
		local espera = Mecanismos.EsperaFallo(fallos, usuario, ahora)
		if espera > 0 then
			return `Te tiemblan las manos: esperá {math.ceil(espera)} s.`
		end
	end
	return nil
end

-- Reserva la cerradura para un jugador mientras resuelve el minijuego. Revisa
-- y reserva en el mismo paso: si dos llegan juntos, el segundo ve la reserva.
function Mecanismos.Reservar(c: Cerradura, usuario: number, ahora: number, hasta: number): boolean
	if c.Estado == "Desbloqueada" or reservaVigente(c.Reserva, ahora) then
		return false
	end
	c.Reserva = { Usuario = usuario, Hasta = hasta }
	c.Estado = "Abriendose"
	return true
end

function Mecanismos.Liberar(c: Cerradura, usuario: number)
	local r = c.Reserva
	if r and r.Usuario == usuario and c.Estado == "Abriendose" then
		c.Reserva = nil
		c.Estado = "Bloqueada"
	end
end

-- Una reserva vencida (se desconectó, cerró la ventana) se libera sola.
function Mecanismos.Vencer(c: Cerradura, ahora: number)
	if c.Estado == "Abriendose" and not reservaVigente(c.Reserva, ahora) then
		c.Reserva = nil
		c.Estado = "Bloqueada"
	end
end

-- La abre quien la tenía reservada, con la reserva vigente.
function Mecanismos.Confirmar(c: Cerradura, usuario: number, ahora: number): boolean
	local r = reservaVigente(c.Reserva, ahora)
	if c.Estado ~= "Abriendose" or not r or r.Usuario ~= usuario then
		return false
	end
	c.Estado = "Desbloqueada"
	c.Reserva = nil
	c.AbiertaPor = usuario
	return true
end

-- Cripto-Análisis: abre al instante. Revisa y abre en el mismo paso.
function Mecanismos.AbrirAlInstante(c: Cerradura, usuario: number, ahora: number, fallos: Fallos): (boolean, string?)
	local motivo = Mecanismos.PuedeForzar(c, "Cripto", usuario, ahora, fallos)
	if motivo then
		return false, motivo
	end
	c.Estado = "Desbloqueada"
	c.Reserva = nil
	c.AbiertaPor = usuario
	return true, nil
end

-- Vías sin Asesino: murió el jefe (las protegidas quedan forzables, y las
-- que tienen esa alternativa se abren), se despejó la sala, se usó la llave.
-- Devuelve si la abrió.
function Mecanismos.AlternativaCumplida(c: Cerradura, alternativa: string): boolean
	if alternativa == "Jefe" then
		c.JefeVivo = false
	end
	if c.Alternativa ~= alternativa or c.Estado == "Desbloqueada" then
		return false
	end
	c.Estado = "Desbloqueada"
	c.Reserva = nil
	c.AbiertaPor = 0
	return true
end

-- Reclamar el contenido de un cofre abierto: una vez por jugador, solo los de
-- la instancia. Revisa y marca en el mismo paso: dos reclamos simultáneos del
-- mismo jugador dan un solo botín.
function Mecanismos.Reclamar(c: Cerradura, usuario: number, autorizado: boolean): (boolean, string?)
	if c.Tipo ~= "Cofre" then
		return false, "No es un cofre."
	end
	if c.Estado ~= "Desbloqueada" then
		return false, "Está cerrado."
	end
	if not autorizado then
		return false, "Este cofre no es de tu grupo."
	end
	if c.Reclamos[usuario] then
		return false, "Ya tomaste tu parte."
	end
	c.Reclamos[usuario] = true
	return true, nil
end

-- Id de reclamo, para registros y para el buzón (idempotencia).
function Mecanismos.IdReclamo(c: Cerradura, usuario: number): string
	return `cofre:{c.Instancia}:{c.Id}:{usuario}`
end

------------------------------------------------------------------------
-- Trampas
------------------------------------------------------------------------

function Mecanismos.ChanceDeteccion(dificultad: string): number
	return (MecanismosConfig.Deteccion :: any)[dificultad] or 0
end

function Mecanismos.MarcarDetectada(t: Trampa, usuario: number, hasta: number)
	if t.Estado == "Armada" or t.Estado == "Desarmandose" then
		t.Detectada[usuario] = math.max(t.Detectada[usuario] or 0, hasta)
	end
end

function Mecanismos.LaVe(t: Trampa, usuario: number, ahora: number): boolean
	return (t.Detectada[usuario] or 0) > ahora
end

-- Por qué este jugador no puede desarmar esta trampa, o nil. `hostil`: si el
-- dueño de una trampa de jugador es su enemigo (las de aliados no se tocan).
function Mecanismos.PuedeDesarmar(t: Trampa, usuario: number, ahora: number, hostil: boolean, fallos: Fallos): string?
	if t.Estado == "Desarmada" or t.Estado == "Activada" then
		return "Ya no está armada."
	end
	if t.Origen == "Jugador" and (t.Duenio == usuario or not hostil) then
		return "Es la trampa de un aliado."
	end
	if not Mecanismos.LaVe(t, usuario, ahora) then
		return "No la detectaste."
	end
	local r = reservaVigente(t.Reserva, ahora)
	if r then
		return if r.Usuario == usuario then "Ya la estás desarmando." else "Otro jugador la está desarmando."
	end
	local espera = Mecanismos.EsperaFallo(fallos, usuario, ahora)
	if espera > 0 then
		return `Te tiemblan las manos: esperá {math.ceil(espera)} s.`
	end
	return nil
end

function Mecanismos.ReservarTrampa(t: Trampa, usuario: number, ahora: number, hasta: number): boolean
	if t.Estado ~= "Armada" or reservaVigente(t.Reserva, ahora) then
		return false
	end
	t.Reserva = { Usuario = usuario, Hasta = hasta }
	t.Estado = "Desarmandose"
	return true
end

function Mecanismos.VencerTrampa(t: Trampa, ahora: number)
	if t.Estado == "Desarmandose" and not reservaVigente(t.Reserva, ahora) then
		t.Reserva = nil
		t.Estado = "Armada"
	end
end

function Mecanismos.ConfirmarDesarme(t: Trampa, usuario: number, ahora: number): boolean
	local r = reservaVigente(t.Reserva, ahora)
	if t.Estado ~= "Desarmandose" or not r or r.Usuario ~= usuario then
		return false
	end
	t.Estado = "Desarmada"
	t.Reserva = nil
	return true
end

-- Falló el desarme: según la trampa, vuelve a quedar armada o se activa.
-- Devuelve true si se activó (quien desarmaba recibe el golpe).
function Mecanismos.FallarDesarme(t: Trampa, usuario: number): boolean
	local r = t.Reserva
	if t.Estado ~= "Desarmandose" or not r or r.Usuario ~= usuario then
		return false
	end
	t.Reserva = nil
	if t.AlFallar == "Activar" then
		t.Estado = "Activada"
		return true
	end
	t.Estado = "Armada"
	return false
end

-- De qué instancia es una trampa que pone un jugador: la mazmorra donde está,
-- o "mundo" si está afuera. Una trampa puesta adentro de una mazmorra nunca
-- queda registrada como "mundo" (la verían y pisarían desde afuera).
function Mecanismos.InstanciaDeTrampa(instanciaJugador: string?): string
	if typeof(instanciaJugador) == "string" and instanciaJugador ~= "" and instanciaJugador ~= "mundo" then
		return instanciaJugador
	end
	return "mundo"
end

-- ¿Un jugador puede ver o tocar una trampa de esta instancia? En el mundo
-- abierto, sí; en una mazmorra, solo si está autorizado en ella.
function Mecanismos.TrampaAlAlcance(instancia: string, autorizado: boolean): boolean
	return instancia == "mundo" or autorizado
end

-- Alguien la pisó. Una trampa se dispara una sola vez: devuelve si fue este
-- disparo. Mientras alguien la desarma también salta (pisarla es pisarla).
function Mecanismos.Disparar(t: Trampa): boolean
	if t.Estado ~= "Armada" and t.Estado ~= "Desarmandose" then
		return false
	end
	t.Estado = "Activada"
	t.Reserva = nil
	return true
end

return Mecanismos
