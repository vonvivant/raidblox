--!strict
-- ReglasVida: la máquina de estados pura de la vida de un jugador y de la
-- carga de su personaje (docs/combate.md, «Muerte, resurrección y
-- reaparición»). La usa CoordinadorVida; todo lo que cambia el estado pasa
-- por acá.
--
--   SinPersonaje --Primera--> Apareciendo --Confirmar--> Vivo
--   Vivo --Morir--> Caido
--   Caido --Revivir (caída Reservada→Reviviendo)--> Reviviendo --Confirmar--> Vivo
--   Caido --Voluntaria (≥ 5 s, sin reserva)--> Reapareciendo --Confirmar--> Vivo
--   Caido --Vencimiento (≥ ventana; reserva: espera acotada)--> Reapareciendo
--   Vivo|Caido|SinPersonaje --Forzada (admin, anticheat, modos)--> Reapareciendo
--   Apareciendo|Reviviendo|Reapareciendo --Fallar--> Caido (sin resurrección,
--     reaparece en `Recuperacion` s) o SinPersonaje (reintenta la primera)
--
-- Exclusión mutua: `Carga` es la única operación con permiso de cargar el
-- personaje; `Generacion` sube en cada una y una operación que ya no es la
-- vigente no confirma ni falla nada (resultado tardío). Una reaparición
-- invalida la caída: después no se la puede resucitar.

local ReglasResurreccion = require(script.Parent.ReglasResurreccion)

local ReglasVida = {}

type Caida = ReglasResurreccion.Caida

export type EstadoVida = "SinPersonaje" | "Apareciendo" | "Vivo" | "Caido" | "Reviviendo" | "Reapareciendo"
export type TipoCarga = "Primera" | "Revivir" | "Voluntaria" | "Vencimiento" | "Forzada"

export type Operacion = {
	Id: number, -- la Generacion que la autoriza
	Tipo: TipoCarga,
	Desde: number,
	Hasta: number, -- después de esto pierde el turno
	Caida: Caida?, -- solo Revivir: la muerte que se resucita
	DeathId: string?,
	GeneracionMuerte: number?, -- solo Revivir: la vida que murió
}

export type Vida = {
	Jugador: any,
	Estado: EstadoVida,
	Generacion: number,
	Carga: Operacion?,
	Caida: Caida?, -- la muerte vigente (puede estar ya invalidada)
	Revivible: boolean,
	Muerte: number,
	Vence: number, -- reaparición automática
	Voluntaria: number, -- desde cuándo puede «Reaparecer ahora»
	Reintento: number, -- SinPersonaje: próxima primera aparición
	-- Sube con cada cambio de estado o de muerte: quien leyó el estado y cedió
	-- el hilo sabe si otro lo cambió mientras tanto.
	Version: number,
}

export type Politica = {
	Ventana: number,
	Voluntaria: number,
	Revivible: boolean,
}

export type Config = {
	Ventana: number,
	ExtraMax: number,
	VoluntariaTras: number,
	EsperaReservaMax: number,
	TimeoutCarga: number,
	Recuperacion: number,
}

-- Lo que el servidor comprobó del personaje nuevo antes de confirmar.
export type Chequeo = {
	Conectado: boolean,
	PersonajeEsperado: boolean, -- player.Character sigue siendo el que se cargó
	Combatiente: boolean,
	Humanoid: boolean,
	HumanoidVivo: boolean,
	DelPersonaje: boolean, -- el combatiente es de ese personaje
	-- Resurrección: el combatiente nuevo está en la instancia de la caída.
	InstanciaCorrecta: boolean?,
	-- Ninguna otra invocación física pendiente (lo agrega el coordinador).
	SinCompetidora: boolean?,
}

-- Transiciones permitidas (docs/combate.md, «Estados y transiciones»). Todo
-- cambio de estado pasa por `cambiar`, que rechaza las imposibles.
local TRANSICIONES: { [EstadoVida]: { [EstadoVida]: boolean } } = {
	SinPersonaje = { Apareciendo = true, Reapareciendo = true, Vivo = true, Caido = true },
	Apareciendo = { Vivo = true, SinPersonaje = true },
	Vivo = { Caido = true, Reapareciendo = true, Vivo = true },
	Caido = { Reviviendo = true, Reapareciendo = true, Vivo = true, Caido = true },
	Reviviendo = { Vivo = true, Caido = true },
	Reapareciendo = { Vivo = true, Caido = true },
}
ReglasVida.Transiciones = TRANSICIONES

function ReglasVida.TransicionValida(desde: EstadoVida, hacia: EstadoVida): boolean
	local t = TRANSICIONES[desde]
	return t ~= nil and t[hacia] == true
end

local function cambiar(v: Vida, hacia: EstadoVida): boolean
	if not ReglasVida.TransicionValida(v.Estado, hacia) then
		return false
	end
	v.Estado = hacia
	v.Version += 1
	return true
end

local function finito(x: number): boolean
	return x == x and x > -math.huge and x < math.huge
end

function ReglasVida.Nueva(jugador: any): Vida
	return {
		Jugador = jugador,
		Estado = "SinPersonaje",
		Generacion = 0,
		Carga = nil,
		Caida = nil,
		Revivible = false,
		Muerte = 0,
		Vence = 0,
		Voluntaria = 0,
		Reintento = 0,
		Version = 0,
	}
end

function ReglasVida.PoliticaNormal(cfg: Config): Politica
	return { Ventana = cfg.Ventana, Voluntaria = cfg.VoluntariaTras, Revivible = true }
end

local function reservada(c: Caida?, ahora: number): boolean
	return c ~= nil and ((c.Estado == "Reservado" and c.ReservaHasta > ahora) or c.Estado == "Reviviendo")
end
ReglasVida.Reservada = reservada

-- La muerte: una sola por vida (Humanoid.Died + Murio + eventos tardíos de
-- un personaje anterior no anotan dos). Devuelve si la anotó.
function ReglasVida.Morir(v: Vida, caida: Caida, ahora: number, pol: Politica, cfg: Config): boolean
	if v.Estado ~= "Vivo" or v.Carga ~= nil then
		return false
	end
	local anterior = v.Caida
	if anterior and anterior ~= caida then
		ReglasResurreccion.Invalidar(anterior)
	end
	if not cambiar(v, "Caido") then
		return false
	end
	-- La muerte queda atada a la vida que murió.
	caida.Generacion = v.Generacion
	v.Caida = caida
	v.Muerte = ahora
	v.Revivible = pol.Revivible
	local extra = if pol.Revivible and finito(caida.VentanaExtra)
		then math.clamp(caida.VentanaExtra, 0, cfg.ExtraMax)
		else 0
	caida.VentanaExtra = extra
	local ventana = if finito(pol.Ventana) then math.max(0, pol.Ventana) else cfg.Ventana
	v.Vence = ahora + ventana + extra
	local vol = if finito(pol.Voluntaria) then math.max(0, pol.Voluntaria) else cfg.VoluntariaTras
	v.Voluntaria = ahora + math.min(vol, ventana + extra)
	if not pol.Revivible then
		ReglasResurreccion.Invalidar(caida)
	end
	return true
end

-- Estado que ve el jugador (la reserva se deriva de la caída).
function ReglasVida.EstadoVisible(v: Vida, ahora: number): string
	if v.Estado == "Caido" and reservada(v.Caida, ahora) then
		return "Reservado"
	end
	return v.Estado
end

-- Dos autorizaciones distintas (docs/combate.md, «Reservas y vencimiento»):
--
--   * CREAR una reserva nueva: solo con la ventana abierta, `ahora < Vence`
--     (en el segundo exacto del vencimiento ya no). Es `Resucitable`.
--   * COMPLETAR una reserva ya tomada: vale hasta
--         limite = min(ReservaHasta, Vence + EsperaReservaMax)
--     siempre que la reserva se haya tomado antes de `Vence`
--     (`ReservadaEn < Vence`); `ahora < limite`, estricto, igual que el
--     vencimiento del token (`ReservaHasta <= ahora` ya venció). Así un
--     casteo empezado en el segundo 119 termina en el 121, pero nunca después
--     de `Vence + EsperaReservaMax`, aunque el token dure más.
--
-- Ninguna de las dos alarga la ventana de nadie que no tenga una reserva.

-- ¿Se puede CREAR una reserva nueva para esta caída? (la ventana la impone
-- `Vence`).
function ReglasVida.Resucitable(v: Vida, caida: Caida, ahora: number): boolean
	return v.Estado == "Caido" and v.Revivible and v.Caida == caida and v.Carga == nil and ahora < v.Vence
end
ReglasVida.PuedeReservar = ReglasVida.Resucitable

-- Hasta cuándo (exclusivo) se puede COMPLETAR la reserva vigente de `c`.
-- Una reserva tomada con la ventana ya cerrada no se extiende nunca.
function ReglasVida.LimiteReserva(v: Vida, c: Caida, cfg: Config): number
	if c.ReservadaEn >= v.Vence then
		return math.min(c.ReservaHasta, v.Vence)
	end
	return math.min(c.ReservaHasta, v.Vence + math.max(0, cfg.EsperaReservaMax))
end

-- Toma una reserva nueva: solo con la ventana abierta (Resucitable) y con
-- las reglas de la caída (una a la vez, tope de reservas, token largo).
function ReglasVida.Reservar(
	v: Vida,
	caida: Caida,
	token: string,
	ejecutor: any,
	ahora: number,
	ttl: number,
	maximo: number?
): boolean
	if not ReglasVida.PuedeReservar(v, caida, ahora) then
		return false
	end
	return ReglasResurreccion.Reservar(caida, token, ejecutor, ahora, ttl, maximo)
end

-- ¿Hay una resurrección que todavía puede terminar? (posterga el
-- vencimiento, como mucho `EsperaReservaMax`).
local function enEspera(v: Vida, ahora: number, cfg: Config): boolean
	local c = v.Caida
	if not c or not v.Revivible then
		return false -- Arena, Guerra, mazmorra caída: nada posterga la reaparición
	end
	if c.Estado == "Reviviendo" then
		return ahora < v.Vence + math.max(0, cfg.EsperaReservaMax)
	end
	return c.Estado == "Reservado" and ahora < ReglasVida.LimiteReserva(v, c, cfg)
end

-- nil = el vencimiento ya puede reaparecer al jugador.
function ReglasVida.Vencida(v: Vida, ahora: number, cfg: Config): boolean
	if v.Estado ~= "Caido" or v.Carga ~= nil or ahora < v.Vence then
		return false
	end
	if enEspera(v, ahora, cfg) then
		return false -- una resurrección en curso, con espera acotada
	end
	return true
end

-- Motivo por el que no se puede tomar la carga (nil = se puede).
function ReglasVida.Motivo(v: Vida, tipo: TipoCarga, ahora: number, cfg: Config, token: string?): string?
	local carga = v.Carga
	if carga and carga.Hasta > ahora then
		return "Ocupado"
	end
	if tipo == "Primera" then
		return if v.Estado == "SinPersonaje" then nil else "YaTienePersonaje"
	elseif tipo == "Revivir" then
		local c = v.Caida
		if v.Estado ~= "Caido" or not c or not v.Revivible then
			return "NoCaido"
		end
		-- Completar una reserva: el token es el de la reserva vigente y la
		-- hora está antes de su límite (LimiteReserva). Sin reserva no hay
		-- resurrección, ni antes ni después de `Vence`.
		if c.Estado ~= "Reservado" or token == nil or c.Token ~= token then
			return if ahora >= v.Vence then "Vencida" else "SinReserva"
		end
		if ahora >= ReglasVida.LimiteReserva(v, c, cfg) then
			return if ahora >= v.Vence then "Vencida" else "SinReserva"
		end
		return nil
	elseif tipo == "Voluntaria" then
		if v.Estado ~= "Caido" then
			return if v.Estado == "Vivo" then "Vivo" else "NoCaido"
		end
		if ahora < v.Voluntaria then
			return "Pronto"
		end
		if reservada(v.Caida, ahora) then
			return "Rescate"
		end
		return nil
	elseif tipo == "Vencimiento" then
		if v.Estado ~= "Caido" then
			return "NoCaido"
		end
		if carga then
			-- Una carga vencida (colgada) no bloquea el vencimiento.
			return nil
		end
		return if ReglasVida.Vencida(v, ahora, cfg) then nil else "Pronto"
	else -- Forzada
		if v.Estado == "Vivo" or v.Estado == "Caido" or v.Estado == "SinPersonaje" then
			return nil
		end
		-- Apareciendo/Reviviendo/Reapareciendo con la carga vencida.
		return if carga then nil else "Ocupado"
	end
end

-- Toma el permiso exclusivo de cargar el personaje. Revivir pasa la caída a
-- Reviviendo en el mismo paso (con su token). Cualquier otra carga anula la
-- caída: después no se la puede resucitar.
function ReglasVida.TomarCarga(
	v: Vida,
	tipo: TipoCarga,
	ahora: number,
	cfg: Config,
	token: string?
): (Operacion?, string?)
	local motivo = ReglasVida.Motivo(v, tipo, ahora, cfg, token)
	if motivo then
		return nil, motivo
	end
	local caida = v.Caida
	local hacia: EstadoVida = if tipo == "Primera"
		then "Apareciendo"
		elseif tipo == "Revivir" then "Reviviendo"
		else "Reapareciendo"
	if not ReglasVida.TransicionValida(v.Estado, hacia) then
		return nil, "Transicion"
	end
	if tipo == "Revivir" then
		if not caida or not ReglasResurreccion.Iniciar(caida, token :: string, ahora) then
			return nil, "SinReserva"
		end
	elseif caida then
		ReglasResurreccion.Invalidar(caida)
	end
	v.Generacion += 1
	local op: Operacion = {
		Id = v.Generacion,
		Tipo = tipo,
		Desde = ahora,
		Hasta = ahora + cfg.TimeoutCarga,
		Caida = if tipo == "Revivir" then caida else nil,
		DeathId = if tipo == "Revivir" and caida then caida.DeathId else nil,
		GeneracionMuerte = if tipo == "Revivir" and caida then caida.Generacion else nil,
	}
	v.Carga = op
	cambiar(v, hacia)
	return op, nil
end

-- ¿Sigue siendo esta la operación vigente?
function ReglasVida.Vigente(v: Vida, op: Operacion): boolean
	return v.Carga == op and v.Generacion == op.Id
end

-- Validación final, después de esperar al combatiente nuevo. nil = válida.
function ReglasVida.Validar(v: Vida, op: Operacion, ch: Chequeo): string?
	if not ReglasVida.Vigente(v, op) then
		return "Obsoleta"
	end
	if not ch.Conectado then
		return "Desconectado"
	end
	if not ch.PersonajeEsperado then
		return "OtroPersonaje"
	end
	if not ch.Combatiente or not ch.Humanoid then
		return "SinCombatiente"
	end
	if not ch.DelPersonaje then
		return "OtroPersonaje"
	end
	if not ch.HumanoidVivo then
		return "Muerto"
	end
	if ch.SinCompetidora == false then
		return "Competidora"
	end
	if op.Tipo == "Revivir" then
		local c = op.Caida
		if
			not c
			or v.Caida ~= c
			or c.Estado ~= "Reviviendo"
			or c.DeathId ~= op.DeathId
			or c.Generacion ~= op.GeneracionMuerte
		then
			return "OtraMuerte"
		end
		if ch.InstanciaCorrecta == false then
			return "OtraInstancia"
		end
	end
	return nil
end

function ReglasVida.Confirmar(v: Vida, op: Operacion): boolean
	if not ReglasVida.Vigente(v, op) then
		return false
	end
	local c = op.Caida
	if not ReglasVida.TransicionValida(v.Estado, "Vivo") then
		return false
	end
	if op.Tipo == "Revivir" then
		if not c or v.Caida ~= c or c.Estado ~= "Reviviendo" or c.DeathId ~= op.DeathId then
			return false
		end
		ReglasResurreccion.Consumir(c)
	end
	cambiar(v, "Vivo")
	v.Carga = nil
	v.Caida = nil
	v.Revivible = false
	return true
end

-- La carga falló (error, tiempo, chequeo): se suelta el permiso y nadie
-- queda atrapado. Una resurrección fallida no deja la muerte resucitable
-- (la carga pudo haber cambiado al personaje): reaparece en `Recuperacion`.
function ReglasVida.Fallar(v: Vida, op: Operacion, ahora: number, cfg: Config): boolean
	if not ReglasVida.Vigente(v, op) then
		return false
	end
	v.Carga = nil
	local c = op.Caida
	if c and c.Estado == "Reviviendo" then
		ReglasResurreccion.Invalidar(c)
	end
	if op.Tipo == "Primera" then
		cambiar(v, "SinPersonaje")
		v.Reintento = ahora + cfg.Recuperacion
		return true
	end
	cambiar(v, "Caido")
	v.Revivible = false
	local caida = v.Caida
	if caida and caida.Estado ~= "Invalida" and caida.Estado ~= "Consumida" then
		ReglasResurreccion.Invalidar(caida)
	end
	v.Vence = ahora + cfg.Recuperacion
	v.Voluntaria = ahora
	return true
end

-- Apareció un personaje que no cargó el coordinador (no debería pasar con
-- CharacterAutoLoads apagado; un registro tardío tras un fallo, por ejemplo).
-- Sin carga en curso, la caída deja de servir; si el personaje está vivo
-- cuenta como vivo, y si llegó ya muerto queda caído y se recupera (nunca
-- «vivo» con el cuerpo muerto, que no vencería nunca).
function ReglasVida.AparicionExterna(v: Vida, vivo: boolean, ahora: number, cfg: Config): boolean
	if v.Carga ~= nil then
		return false
	end
	local c = v.Caida
	if c and c.Estado ~= "Consumida" then
		ReglasResurreccion.Invalidar(c)
	end
	v.Caida = nil
	v.Revivible = false
	if vivo then
		cambiar(v, "Vivo")
	elseif v.Estado ~= "Caido" then
		cambiar(v, "Caido")
		v.Muerte = ahora
		v.Vence = ahora + cfg.Recuperacion
		v.Voluntaria = ahora
	end
	return true
end

-- Lo que se anuló de una caída (para avisar a quien la estaba resucitando).
export type Anulacion = {
	DeathId: string,
	Token: string?, -- la reserva que tenía (nil = no había)
	Ejecutor: any?,
	EnCurso: boolean, -- ya había una resurrección cargando el personaje
}

-- Cancela la reserva de la caída vigente (el reanimador ya no puede
-- terminarla). La muerte sigue siendo resucitable por otro. nil si no había.
function ReglasVida.CancelarReserva(v: Vida): Anulacion?
	local c = v.Caida
	if v.Estado ~= "Caido" or not c then
		return nil
	end
	local token, ejecutor = ReglasResurreccion.Cancelar(c)
	if token == nil then
		return nil
	end
	v.Version += 1
	return { DeathId = c.DeathId, Token = token, Ejecutor = ejecutor, EnCurso = false }
end

-- La instancia donde cayó quedó derrotada: esa muerte deja de ser
-- resucitable (Invalida, mismo DeathId), se cancela su reserva y reaparece
-- en `segundos`. Solo si la caída es de `instancia`; nunca toca una caída
-- consumida ni una de otra instancia. Si ya había una resurrección cargando
-- el personaje, NO se lanza otra carga: queda invalidada lógicamente y su
-- validación final la rechaza (OtraMuerte); la carga física sigue su curso
-- con el single-flight de siempre.
function ReglasVida.AnularResurreccion(v: Vida, instancia: string, ahora: number, segundos: number): Anulacion?
	local c = v.Caida
	if not c or c.Instancia ~= instancia or c.Estado == "Consumida" then
		return nil
	end
	if v.Estado ~= "Caido" and v.Estado ~= "Reviviendo" then
		return nil
	end
	local anulacion: Anulacion = {
		DeathId = c.DeathId,
		Token = c.Token,
		Ejecutor = c.Ejecutor,
		EnCurso = c.Estado == "Reviviendo",
	}
	ReglasResurreccion.Invalidar(c)
	v.Revivible = false
	v.Version += 1
	ReglasVida.Acortar(v, ahora, segundos)
	return anulacion
end

-- Adelanta la reaparición automática (mazmorra caída entera, etc.).
function ReglasVida.Acortar(v: Vida, ahora: number, segundos: number)
	if v.Estado ~= "Caido" or not finito(segundos) then
		return
	end
	v.Vence = math.min(v.Vence, ahora + math.max(0, segundos))
	v.Voluntaria = math.min(v.Voluntaria, v.Vence)
end

return ReglasVida
