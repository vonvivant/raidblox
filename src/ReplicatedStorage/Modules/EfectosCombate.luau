--!strict
-- EfectosCombate: las cuentas de los efectos del hito 3, sin Roblox.
--
-- CombatManager las usa al aplicar ralentizaciones, bonos de crítico y
-- esquiva, ceguera y venenos acumulables. Están acá, puras, para poder
-- probarlas sin instancias (tests/efectos-combate.spec.luau).

local HabilidadTipos = require(script.Parent.Parent.Configs.HabilidadTipos)

local EfectosCombate = {}

-- Prefijo de los factores de velocidad que son ralentizaciones. Reflejo Veloz
-- quita estos y nada más: ni la inmovilización ("Inmovil") ni el sigilo.
EfectosCombate.PrefijoRalentizar = "Ralentizar:"

-- Una ralentización nunca deja a nadie quieto (eso es inmovilizar): el piso es
-- 10 % de la velocidad.
function EfectosCombate.FactorRalentizar(porcentaje: number): number
	return math.clamp(1 - porcentaje / 100, 0.1, 1)
end

function EfectosCombate.EsRalentizacion(nombreFactor: string): boolean
	local p = EfectosCombate.PrefijoRalentizar
	return string.sub(nombreFactor, 1, #p) == p
end

export type Bono = { Fuente: string, Stat: string, Puntos: number, Hasta: number }

-- Probabilidad efectiva (0..1) de una estadística de probabilidad (Critico,
-- Esquiva): la base más los bonos vigentes en puntos porcentuales, con tope.
-- Los bonos no saltan el tope de la estadística: +30 de Instinto a alguien con
-- 60 % de crítico lo deja en el tope, no en 90 %.
function EfectosCombate.Probabilidad(base: number, bonos: { Bono }, stat: string, ahora: number, tope: number): number
	local extra = 0
	for _, b in bonos do
		if b.Stat == stat and b.Hasta > ahora then
			extra += b.Puntos
		end
	end
	return math.clamp(base + extra / 100, 0, tope)
end

-- Duración real de un control: por un factor de resistencia (1 normal; a los
-- jefes, `FactorControlPorRango`).
function EfectosCombate.DuracionControl(duracion: number, reduccion: number): number
	return duracion * math.clamp(reduccion, 0, 1)
end

-- Venenos acumulables: una dosis más sube el daño por tick, renueva la
-- duración y nunca pasa del máximo. Cada dosis vale lo que valía al aplicarse
-- la última (el ataque del Asesino puede haber cambiado).
function EfectosCombate.SumarDosis(dosisActuales: number, maximo: number): number
	return math.clamp(dosisActuales + 1, 1, math.max(1, maximo))
end

export type PerfilDeteccion = {
	Jefe: boolean,
	Elite: boolean,
	Alerta: boolean, -- ya está peleando
	TrueSight: boolean,
}

-- Radio y medio ángulo con los que un NPC detecta a un oculto, o nil si no
-- puede verlo. Lo indetectable (Vanish) solo lo ve un TrueSight. `D` es
-- ClassConfig.DeteccionSigilo.
function EfectosCombate.ParametrosDeteccion(D: any, perfil: PerfilDeteccion, indetectable: boolean): (number?, number?)
	if perfil.TrueSight then
		local ts = D.TrueSight
		local radio = math.max(ts.Radio, D.RadioJefe)
		if perfil.Alerta then
			radio *= D.FactorAlerta
		end
		return radio, math.max(ts.MedioAngulo, D.MedioAnguloJefe)
	end
	if indetectable then
		return nil, nil
	end
	local radio = if perfil.Jefe then D.RadioJefe elseif perfil.Elite then D.RadioElite else D.Radio
	if perfil.Alerta then
		radio *= D.FactorAlerta
	end
	return radio, if perfil.Jefe then D.MedioAnguloJefe else D.MedioAngulo
end

------------------------------------------------------------------------
-- Hito 5
------------------------------------------------------------------------

-- Ticks que le quedan a un periódico: los que caen en `siguiente`,
-- `siguiente + intervalo`, ... sin pasar de `hasta`.
function EfectosCombate.TicksRestantes(siguiente: number, hasta: number, intervalo: number): number
	if intervalo <= 0 or siguiente > hasta then
		return 0
	end
	return math.floor((hasta - siguiente) / intervalo) + 1
end

-- Festín: lo que le faltaba hacer a un veneno, multiplicado. Un veneno ya
-- vencido no detona nada.
function EfectosCombate.DanioDetonacion(porTick: number, ticks: number, factor: number): number
	if porTick <= 0 or ticks <= 0 or factor <= 0 then
		return 0
	end
	return porTick * ticks * factor
end

export type PerfilObjetivo = { Jugador: boolean, RaidBoss: boolean, Jefe: boolean, Elite: boolean }

-- La categoría que decide el porcentaje de Eclipse. El orden importa: un Raid
-- Boss también es élite y jefe, y manda lo más protegido.
function EfectosCombate.CategoriaEclipse(p: PerfilObjetivo): string
	if p.Jugador then
		return "Jugador"
	elseif p.RaidBoss then
		return "RaidBoss"
	elseif p.Jefe then
		return "Jefe"
	elseif p.Elite then
		return "Elite"
	end
	return "Comun"
end

-- Daño de Eclipse: una fracción de la vida MÁXIMA según la categoría. Una
-- categoría sin fracción configurada no recibe daño de vida máxima (0): nunca
-- se cae al porcentaje de los comunes por descuido.
function EfectosCombate.DanioEclipse(vidaMaxima: number, fracciones: { [string]: number }, categoria: string): number
	local f = fracciones[categoria]
	if not f or f <= 0 or vidaMaxima <= 0 then
		return 0
	end
	return vidaMaxima * math.min(f, 1)
end

-- Sifón: la cura de un golpe. Solo daño real (> 0), nunca por encima de la
-- vida que falta.
function EfectosCombate.CuraSifon(danioReal: number, fraccion: number, vida: number, vidaMaxima: number): number
	if danioReal <= 0 or fraccion <= 0 then
		return 0
	end
	return math.max(0, math.min(danioReal * fraccion, vidaMaxima - vida))
end

-- Duración real de un control con rendimientos decrecientes: si el objetivo
-- está en su ventana de inmunidad (y no bajo ese mismo control), 0.
function EfectosCombate.DuracionConRendimientos(
	duracion: number,
	ahora: number,
	activoHasta: number,
	inmuneHasta: number
): number
	if ahora < inmuneHasta and ahora >= activoHasta then
		return 0
	end
	return duracion
end

-- Recarga o bloqueo global acelerados (Danza): por el factor, con un piso.
-- El piso es el límite de golpes por segundo: nada baja de ahí.
function EfectosCombate.Acelerado(segundos: number, factor: number, piso: number): number
	return math.max(math.min(segundos, piso), segundos * math.clamp(factor, 0, 1))
end

-- Factor de daño por resistencia elemental (atributo `Resistencia<Elemento>`
-- del objetivo, 0..1; 1 = inmune). Valores raros (NaN, negativos, de más)
-- se acotan: una resistencia mal escrita no cura ni multiplica.
function EfectosCombate.FactorElemental(resistencia: any): number
	if typeof(resistencia) ~= "number" or resistencia ~= resistencia then
		return 1
	end
	return 1 - math.clamp(resistencia, 0, 1)
end

-- ¿Una habilidad depende del arma o del escudo (y el desarme la bloquea)?
-- Las que piden un tipo de arma y los ataques básicos. Las demás (hechizos,
-- buffs, movilidad sin arma) siguen.
function EfectosCombate.BloqueadaPorDesarme(hab: { RequiereArma: any?, AtaqueBasico: boolean? }): boolean
	return hab.RequiereArma ~= nil or hab.AtaqueBasico == true
end

-- Baliza de Marcaje: multiplicador de daño contra un jefe marcado. Solo si
-- la marca sigue vigente, el atacante es del grupo del que marcó (o él
-- mismo) y está en la misma instancia. Una marca por jefe: nunca más de
-- `1 + bono`, aunque haya varias balizas.
function EfectosCombate.MultiplicadorMarca(
	vigente: boolean,
	esDelGrupo: boolean,
	mismaInstancia: boolean,
	bono: number
): number
	if not vigente or not esDelGrupo or not mismaInstancia then
		return 1
	end
	return 1 + math.clamp(if bono == bono then bono else 0, 0, 1)
end

-- Efectos que respetan la resistencia elemental: los daños (la reducen) y los
-- controles elementales (congelar, electrocutar: solo la inmunidad total los
-- frena; una resistencia parcial no acorta el control).
local ADMITEN_ELEMENTO: { [string]: boolean } = { Danio = true, DanioTiempo = true, Inmovilizar = true, Aturdir = true }

function EfectosCombate.AdmiteElemento(tipo: string): boolean
	return ADMITEN_ELEMENTO[tipo] == true
end

-- Flecha del Juicio Celestial: ¿se puede ejecutar a este objetivo ahora?
-- Solo élites (nunca jefes de mazmorra, Raid Bosses, comunes ni jugadores),
-- vivos y con la vida en `umbral` o menos (fracción de la máxima). Se revisa
-- al impactar, no al disparar.
function EfectosCombate.PuedeEjecutar(
	rango: string,
	esJugador: boolean,
	vida: number,
	vidaMax: number,
	umbral: number
): boolean
	if esJugador or rango ~= "Elite" then
		return false
	end
	if vida ~= vida or vidaMax ~= vidaMax or vidaMax <= 0 or vida <= 0 then
		return false
	end
	return vida <= vidaMax * math.clamp(umbral, 0, 1)
end

-- Dominio de la Distancia: ¿el campo rechaza este ataque? Solo ataques
-- cuerpo a cuerpo (no mágicos a distancia, proyectiles ni daño ambiental),
-- de un atacante dentro del radio (con margen), y nunca los de un jefe o un
-- Raid Boss: el campo no los saca de su arena ni anula sus golpes.
function EfectosCombate.RechazaCuerpoACuerpo(
	rangoAtacante: Rango,
	esCuerpoACuerpo: boolean,
	distancia: number,
	radio: number,
	margen: number
): boolean
	if not esCuerpoACuerpo or EfectosCombate.EsJefe(rangoAtacante) then
		return false
	end
	-- NaN compara falso: no rechaza.
	return distancia <= radio + margen
end

-- El Legado del Bosque Eterno (030), paso a paso y tolerante a fallas: la
-- protección se consume UNA vez y la vida nueva se calcula antes de
-- cualquier paso secundario. Buscar destino, mover, invisibilizar y anunciar
-- corren cada uno protegido: si uno falla, se registra y los demás siguen, y
-- la muerte se previene igual (una falla secundaria nunca deja morir a quien
-- tenía la protección). Nada cede el hilo: todo corre dentro del golpe.
export type PasosLegado = {
	Buscar: () -> any,
	Mover: (destino: any) -> (),
	Invisibilizar: () -> (),
	Anunciar: () -> (),
	Registrar: (mensaje: string) -> (),
}

function EfectosCombate.ResolverLegado(
	p: Proteccion?,
	ahora: number,
	vidaMax: number,
	fraccion: number,
	pasos: PasosLegado
): (number?, { string })
	if not EfectosCombate.ConsumirProteccion(p, ahora) then
		return nil, {}
	end
	local vida = vidaMax * fraccion
	if vida ~= vida or vida < 1 then
		vida = 1 -- el motor la limita igual a [1, VidaMax]
	end
	local informe: { string } = {}
	local okBuscar, destino = pcall(pasos.Buscar)
	if not okBuscar then
		table.insert(informe, `buscar destino: {destino}`)
		destino = nil
	elseif destino == nil then
		table.insert(informe, "sin lugar seguro: se queda donde está")
	end
	if destino ~= nil then
		local ok, err = pcall(function(): nil
			pasos.Mover(destino)
			return nil
		end)
		if not ok then
			table.insert(informe, `mover: {err}`)
		end
	end
	local okInv, errInv = pcall(function(): nil
		pasos.Invisibilizar()
		return nil
	end)
	if not okInv then
		table.insert(informe, `invisibilidad: {errInv}`)
	end
	local okAn, errAn = pcall(function(): nil
		pasos.Anunciar()
		return nil
	end)
	if not okAn then
		table.insert(informe, `anuncio: {errAn}`)
	end
	for _, m in informe do
		pcall(pasos.Registrar, m)
	end
	return vida, informe
end

-- ¿La habilidad es un golpe cuerpo a cuerpo (para el Dominio)? Sin
-- proyectil, y o bien a un enemigo al alcance corto, o bien un área
-- alrededor del que la lanza (Torbellino, Doble Daga Giratoria) de radio
-- corto. Un hechizo (su daño es mágico) no es un golpe cuerpo a cuerpo,
-- aunque sea un área alrededor del mago.
function EfectosCombate.EsCuerpoACuerpo(hab: HabilidadTipos.Habilidad, alcance: number): boolean
	if hab.Balistica then
		return false
	end
	local fisico, magico = false, false
	for _, e in hab.Efectos do
		if e.Tipo == "Danio" then
			if e.Escuela == "Magico" then
				magico = true
			else
				fisico = true
			end
		end
	end
	if magico and not fisico then
		return false
	end
	if hab.Objetivo == "Enemigo" then
		return hab.Rango <= alcance
	end
	if hab.Objetivo == "AreaEnemigos" and hab.Centro == "Propio" and fisico then
		return (hab.Radio or math.huge) <= alcance
	end
	return false
end

-- Costo efectivo de maná (hito K del Bardo): base × factor, entero hacia
-- abajo, nunca negativo. El factor junta talentos y modificadores (ya
-- acotados por el motor); uno que no es un número finito y positivo vale 1.
-- Es lo ÚNICO que se compara y se cobra: validar con un número y cobrar
-- otro es lo que rechazaba a quien sí podía pagar.
function EfectosCombate.CostoEfectivo(base: number, factor: number): number
	if base ~= base or base <= 0 then
		return 0
	end
	if base == math.huge then
		return math.huge
	end
	local f = if factor == factor and factor > 0 and factor < math.huge then factor else 1
	return math.max(0, math.floor(base * f))
end

-- ¿Alcanza el maná para ese costo efectivo? Igual alcanza; NaN no alcanza.
function EfectosCombate.PuedePagar(mana: number, costo: number): boolean
	return mana == mana and costo == costo and mana >= costo
end

-- Recarga que cobra una habilidad. `exacta` (HabilidadTipos.RecargaExacta,
-- Arquero Cat II–IV: 120/600/1200 s del documento) ignora talentos de recarga
-- y prisa; el resto de las clases no lleva la marca y sigue igual.
function EfectosCombate.Recarga(base: number, factorTalento: number, prisa: number, exacta: boolean?): number
	if exacta then
		return base
	end
	return base * factorTalento * (1 - math.clamp(prisa, 0, 0.9))
end

-- Una protección de un solo uso (el Legado): la consume quien la encuentra
-- vigente y sin usar; el segundo golpe en el mismo instante ya no.
export type Proteccion = { Hasta: number, Usada: boolean }
function EfectosCombate.ConsumirProteccion(p: Proteccion?, ahora: number): boolean
	if not p or p.Usada or p.Hasta <= ahora then
		return false
	end
	p.Usada = true
	return true
end

export type Candidato = { Id: string, Posicion: Vector3, Valido: boolean }

-- Asesinato en Cadena: el recorrido. Empieza en `primero`, salta cada vez al
-- candidato válido más cercano todavía no golpeado, a no más de `alcance` del
-- anterior. Devuelve los ids en orden, sin repetidos, hasta `maximo`.
function EfectosCombate.RecorridoCadena(
	candidatos: { Candidato },
	primero: string,
	maximo: number,
	alcance: number
): { string }
	local porId: { [string]: Candidato } = {}
	for _, c in candidatos do
		porId[c.Id] = c
	end
	local inicio = porId[primero]
	if not inicio or not inicio.Valido then
		return {}
	end
	local camino = { primero }
	local usados = { [primero] = true }
	local actual = inicio
	while #camino < maximo do
		local mejor: Candidato? = nil
		local mejorD = alcance
		for _, c in candidatos do
			if c.Valido and not usados[c.Id] then
				local d = (c.Posicion - actual.Posicion).Magnitude
				if d <= mejorD then
					mejor, mejorD = c, d
				end
			end
		end
		if not mejor then
			break
		end
		local m = mejor :: Candidato
		table.insert(camino, m.Id)
		usados[m.Id] = true
		actual = m
	end
	return camino
end

------------------------------------------------------------------------
-- Piezas del motor extraídas para poder probarlas (hito 6)
------------------------------------------------------------------------

export type VenenoExtraido = { Restante: number, Escuela: any, Veneno: string, Dosis: number }

-- Saca de `periodicos` (la lista de un combatiente, se modifica) los venenos
-- con nombre, vigentes, cuya fuente acepta `filtro`, y devuelve lo que les
-- faltaba hacer. Sacar y contar es un solo paso: una segunda detonación no
-- encuentra nada. Lo usa CombatManager.ConsumirVenenos.
-- `nombre` (opcional): solo los venenos con ese nombre (la Reacción Química
-- del Mago Elemental consume su Toxina y deja la Quemadura). Sin él, todos.
function EfectosCombate.ExtraerVenenos(
	periodicos: { any },
	filtro: (any) -> boolean,
	ahora: number,
	nombre: string?
): { VenenoExtraido }
	local salida: { VenenoExtraido } = {}
	for i = #periodicos, 1, -1 do
		local p = periodicos[i]
		local veneno = p.Veneno
		local fuente = p.Fuente
		if
			p.Tipo == "Danio"
			and veneno
			and fuente
			and p.Hasta > ahora
			and (nombre == nil or veneno == nombre)
			and filtro(fuente)
		then
			table.remove(periodicos, i)
			-- Un tick ya vencido que el bucle todavía no cobró también cuenta.
			local ticks = EfectosCombate.TicksRestantes(p.Siguiente, p.Hasta, p.Intervalo)
			table.insert(
				salida,
				{ Restante = p.Cantidad * ticks, Escuela = p.Escuela, Veneno = veneno, Dosis = p.Dosis }
			)
		end
	end
	return salida
end

-- Política de fuentes del Festín: "Propios" detona solo lo de quien la lanza;
-- "Grupo", también lo de su grupo. Cualquier otro valor, solo lo propio.
function EfectosCombate.VenenoDetonable(politica: string, esPropio: boolean, mismoGrupo: boolean): boolean
	return esPropio or (politica == "Grupo" and mismoGrupo)
end

-- Golpe letal: si alguno de `prevenciones` (en orden) devuelve una vida > 0,
-- el golpe no mata y la vida queda en esa (entre 1 y la máxima); el resto ya
-- no corre. Si no, la vida baja normalmente. Devuelve (vida nueva, prevenido).
-- Lo usa aplicarDanio, antes de tocar el Humanoid.
function EfectosCombate.ResolverGolpe(
	vida: number,
	vidaMax: number,
	danio: number,
	prevenciones: { () -> number? }
): (number, boolean)
	if danio >= vida then
		for _, prevenir in prevenciones do
			local ok, nueva = pcall(prevenir)
			if ok and type(nueva) == "number" and nueva > 0 then
				return math.clamp(nueva, 1, vidaMax), true
			end
		end
	end
	return math.max(0, vida - danio), false
end

------------------------------------------------------------------------
-- Rango de un combatiente: metadatos explícitos (hito 6)
------------------------------------------------------------------------

-- Quién es jefe ya no se deduce de `ReduccionAturdir` (que es una resistencia
-- numérica al aturdimiento y solo tienen los Raid Bosses): lo dice el atributo
-- `Rango` del modelo, que pone quien lo crea. Para modelos viejos sin `Rango`
-- se mira lo que ya marcaban: `RaidBlox`, `JefeMazmorra`, `Elite`.
export type Rango = "Comun" | "Elite" | "Jefe" | "RaidBoss"

function EfectosCombate.RangoDe(rango: unknown, raidBlox: unknown, jefeMazmorra: unknown, elite: unknown): Rango
	if rango == "Comun" or rango == "Elite" or rango == "Jefe" or rango == "RaidBoss" then
		return rango :: Rango
	end
	if raidBlox == true then
		return "RaidBoss"
	elseif jefeMazmorra == true then
		return "Jefe"
	elseif elite == true then
		return "Elite"
	end
	return "Comun"
end

function EfectosCombate.EsJefe(rango: Rango): boolean
	return rango == "Jefe" or rango == "RaidBoss"
end

-- ¿Una barricada temporal (Muro de Estacas) frena el golpe cuerpo a cuerpo de
-- un NPC de este rango? Sí a comunes y élites; no a jefes ni Raid Bosses, que
-- pegan igual (decisión del dueño, 11/12: misma regla que el Dominio). Es
-- solo el golpe: la pieza sigue siendo sólida y nadie la atraviesa.
function EfectosCombate.BarreraFrena(rango: Rango): boolean
	return not EfectosCombate.EsJefe(rango)
end

-- Controles a los que un jefe es inmune (los jefes no se dejan mover).
-- Desarmar (Arquero, hito E): un jefe no suelta el arma.
local INMUNES_JEFE: { [string]: boolean } = { Inmovilizar = true, Empujar = true, Desarmar = true }

function EfectosCombate.InmunePorRango(rango: Rango, control: string): boolean
	return EfectosCombate.EsJefe(rango) and INMUNES_JEFE[control] == true
end

-- Factor de duración de los controles con regla de jefe (ceguera, silencio con
-- `ReduccionJefes`): `reduccionJefe` a jefes y Raid Bosses, 1 al resto.
function EfectosCombate.FactorControlPorRango(rango: Rango, reduccionJefe: number): number
	return if EfectosCombate.EsJefe(rango) then math.clamp(reduccionJefe, 0, 1) else 1
end

-- Efectos que una fase protegida (atributo `Invulnerable`) rechaza: los que
-- dañan o controlan. Curas y buffs de su propio bando no se tocan.
local HOSTILES: { [string]: boolean } = {
	Danio = true,
	DanioTiempo = true,
	Aturdir = true,
	Dormir = true,
	Miedo = true,
	Silenciar = true,
	Interrumpir = true,
	Inmovilizar = true,
	Ralentizar = true,
	Cegar = true,
	Provocar = true,
	Empujar = true,
	Desarmar = true,
}

function EfectosCombate.EsHostil(tipo: string): boolean
	return HOSTILES[tipo] == true
end

return EfectosCombate
