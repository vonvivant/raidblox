--!strict
-- ReglasBardo: lo que cada buff y debuff del Bardo le dice al motor, en
-- funciones PURAS (estado + reloj → factor). BardoBufonManager las usa como
-- modificadores de CombatManager; tests/bardo-reglas.spec.luau las prueba
-- habilidad por habilidad. Sin Roblox.
--
-- Unidades: los factores multiplican (1 = nada); los porcentajes se suman a
-- las auras del motor; las probabilidades van de 0 a 1.

local BardoBufonConfig = require(script.Parent.Parent.Configs.BardoBufonConfig)
local HabilidadTipos = require(script.Parent.Parent.Configs.HabilidadTipos)
local EstadosBardo = require(script.Parent.EstadosBardo)

type Estado = EstadosBardo.Estado
type Habilidad = HabilidadTipos.Habilidad

local B = BardoBufonConfig.Balance
local FICHAS = BardoBufonConfig.Fichas

local ReglasBardo = {}

local EJES: EstadosBardo.Ejes = {}
local BUFON: { [string]: boolean } = {}
for id, f in FICHAS do
	if f.Ejes then
		EJES[id] = f.Ejes
	end
	if f.Pilar == "Bufon" then
		BUFON[id] = true
	end
end
ReglasBardo.Ejes = EJES
ReglasBardo.Bufon = BUFON
-- Vulnerabilidades que se suman (Risa Sardónica + marca final de la Danza).
ReglasBardo.Vulnerabilidades = { RisaSardonica = true, DanzaMuerteAcordes = true } :: { [string]: boolean }
-- Reducciones de defensa del Bufón (Broma, Banquete, Caos).
ReglasBardo.Defensas = { BromaMacabra = true, BanqueteBufon = true, CaosAbsolutoJuglar = true } :: { [string]: boolean }

local function eje(e: Estado?, t: number, nombre: string): number
	if not e then
		return 0
	end
	return EstadosBardo.Eje(e, t, nombre, EJES, B.Topes)
end
ReglasBardo.Eje = eje

------------------------------------------------------------------------
-- Clasificación de habilidades (de cualquier clase)
------------------------------------------------------------------------

-- `escuelaBardo`: la escuela del arma del Bardo ahora (la decide el servidor).
-- Sus ataques adaptativos no tienen efectos fijos: la escuela es la del arma.
function ReglasBardo.TieneEscuela(hab: Habilidad, escuela: string, escuelaBardo: string?): boolean
	local f = FICHAS[hab.Id]
	if f and f.Pilar == "Danio" then
		return escuelaBardo == escuela
	end
	for _, ef in hab.Efectos do
		local tipo: string = ef.Tipo
		if (tipo == "Danio" or tipo == "DanioTiempo") and (ef :: any).Escuela == escuela then
			return true
		end
	end
	return false
end

-- Hechizo: daña con magia o cura. Costo y recarga del Zapateo del Arcanista.
function ReglasBardo.EsHechizo(hab: Habilidad, escuelaBardo: string?): boolean
	if ReglasBardo.TieneEscuela(hab, "Magico", escuelaBardo) then
		return true
	end
	for _, ef in hab.Efectos do
		local tipo: string = ef.Tipo
		if tipo == "Cura" or tipo == "CuraTiempo" then
			return true
		end
	end
	return false
end

-- Mágica o verbal: lo que bloquea la Imitación Burlesca. Los golpes físicos
-- válidos (y los Bailes) siguen permitidos.
function ReglasBardo.EsMagicaOVerbal(hab: Habilidad, escuelaBardo: string?): boolean
	if ReglasBardo.EsHechizo(hab, escuelaBardo) then
		return true
	end
	local f = FICHAS[hab.Id]
	return f ~= nil and (f.Verbal == true or f.Pilar == "Canto")
end

------------------------------------------------------------------------
-- Factores para el motor
------------------------------------------------------------------------

-- % extra de Ataque / Poder / Defensa (se suma a las auras del motor).
-- `topeDefensa`: cuánto pueden bajar la defensa los debuffs del Bufón en ese
-- objetivo (por rango: un Raid Boss conserva más). Sin él, el tope global.
function ReglasBardo.Stat(e: Estado?, t: number, stat: string, topeDefensa: number?): number
	if not e then
		return 0
	end
	if stat == "Ataque" then
		return eje(e, t, "AtaqueFisico")
	elseif stat == "Poder" then
		return eje(e, t, "AtaqueMagico")
	elseif stat == "Defensa" then
		return -EstadosBardo.SumaDebuffs(e, t, ReglasBardo.Defensas, topeDefensa or 80)
	end
	return 0
end

function ReglasBardo.Defensa(e: Estado?, t: number, escuela: string): number
	return eje(e, t, if escuela == "Magico" then "DefensaMagica" else "DefensaFisica")
end

function ReglasBardo.Critico(e: Estado?, t: number, escuela: string): number
	return eje(e, t, if escuela == "Magico" then "CriticoMagico" else "CriticoFisico") / 100
end

function ReglasBardo.Fallo(e: Estado?, t: number): number
	if not e then
		return 0
	end
	local d = EstadosBardo.Debuff(e, "BurlaDesconcertante", t)
	return if d then d.Magnitud / 100 else 0
end

function ReglasBardo.Infligido(e: Estado?, t: number, escuela: string): number
	if escuela ~= "Fisico" then
		return 1
	end
	return 1 + eje(e, t, "DanioFisico") / 100
end

function ReglasBardo.Recibido(e: Estado?, t: number, escuela: string): number
	if not e then
		return 1
	end
	local f = 1 + EstadosBardo.SumaDebuffs(e, t, ReglasBardo.Vulnerabilidades, B.TopeVulnerabilidad) / 100
	if escuela == "Magico" then
		f *= 1 - eje(e, t, "MitigacionMagica") / 100
	end
	return f
end

-- Cadencia de un ataque: solo los físicos (los que dañan con escuela física).
function ReglasBardo.Cadencia(e: Estado?, t: number, hab: Habilidad, escuelaBardo: string?): number
	if not e or not ReglasBardo.TieneEscuela(hab, "Fisico", escuelaBardo) then
		return 1
	end
	return 1 + eje(e, t, "VelocidadAtaque") / 100
end

function ReglasBardo.Casteo(e: Estado?, t: number): number
	return 1 + eje(e, t, "VelocidadCasteo") / 100
end

function ReglasBardo.Costo(e: Estado?, t: number, hab: Habilidad, escuelaBardo: string?): number
	if not e or not ReglasBardo.EsHechizo(hab, escuelaBardo) then
		return 1
	end
	return 1 - eje(e, t, "CostoMagico") / 100
end

-- Recarga: solo hechizos con recarga NO exacta; nunca 120/600/1200 exactos.
function ReglasBardo.Recarga(e: Estado?, t: number, hab: Habilidad, escuelaBardo: string?): number
	if hab.RecargaExacta or not e or not ReglasBardo.EsHechizo(hab, escuelaBardo) then
		return 1
	end
	return 1 - eje(e, t, "RecargaMagica") / 100
end

function ReglasBardo.RegenMana(e: Estado?, t: number): number
	return 1 + eje(e, t, "RegenMana") / 100
end

function ReglasBardo.VidaMaxima(e: Estado?, t: number): number
	return 1 + eje(e, t, "VidaMaxima") / 100
end

function ReglasBardo.Empuje(e: Estado?, t: number): number
	return 1 - eje(e, t, "ResistenciaEmpuje") / 100
end

function ReglasBardo.CuraRecibida(e: Estado?, t: number): number
	if not e then
		return 1
	end
	local d = EstadosBardo.Debuff(e, "BanqueteBufon", t)
	return if d then math.clamp(d.Extra, 0, 1) else 1
end

-- Motivo por el que `hab` no se puede lanzar (o nil). `canal`: la habilidad
-- que está canalizando quien la quiere lanzar.
function ReglasBardo.Restriccion(e: Estado?, t: number, hab: Habilidad, canal: string?, escuelaBardo: string?): string?
	if canal and canal ~= hab.Id then
		return "Estás canalizando la Danza de la Muerte."
	end
	if e and EstadosBardo.Debuff(e, "ImitacionBurlesca", t) and ReglasBardo.EsMagicaOVerbal(hab, escuelaBardo) then
		return "Te imitaron: no podés usar magia ni la voz."
	end
	return nil
end

-- ¿Corte Armónico fuerza el crítico contra este objetivo?
function ReglasBardo.CriticoCorte(e: Estado?, t: number): boolean
	return e ~= nil and EstadosBardo.TieneAlguno(e, t, BUFON)
end

-- Reservas de los escudos de un buff (en vida): la Oda usa la vida máxima
-- actual; la Sinfonía Celestial, la ORIGINAL (sin su propio +20 %).
function ReglasBardo.Escudos(id: string, vidaMaximaActual: number, vidaMaximaBase: number): (number, number)
	local f = FICHAS[id]
	local ejes = f and f.Ejes
	if not ejes then
		return 0, 0
	end
	local fisico = if ejes.EscudoFisico then vidaMaximaActual * ejes.EscudoFisico / 100 else 0
	local magico = if ejes.EscudoMagico then vidaMaximaBase * ejes.EscudoMagico / 100 else 0
	return fisico, magico
end

------------------------------------------------------------------------
-- Geometría del daño adaptativo (plano XZ + diferencia de altura)
------------------------------------------------------------------------

-- ¿`pos` está en el cono hacia `frente` (medio ángulo en grados) a no más de
-- `alcance` y sin pasar `altura` de desnivel? Muy cerca (2,5) siempre entra.
function ReglasBardo.EnCono(
	origen: Vector3,
	frente: Vector3,
	medioAngulo: number,
	alcance: number,
	altura: number,
	pos: Vector3
): boolean
	local v = pos - origen
	if math.abs(v.Y) > altura then
		return false
	end
	local vp = Vector3.new(v.X, 0, v.Z)
	if vp.Magnitude > alcance then
		return false
	end
	if vp.Magnitude < 2.5 then
		return true
	end
	local fp = Vector3.new(frente.X, 0, frente.Z)
	if fp.Magnitude < 0.01 then
		return false
	end
	return vp.Unit:Dot(fp.Unit) >= math.cos(math.rad(medioAngulo))
end

-- Distancia a lo largo de un pasillo recto (o nil si `pos` no está adentro).
-- `dir` es unitario y horizontal; `largo` ya viene cortado por la pared.
function ReglasBardo.EnPasillo(
	origen: Vector3,
	dir: Vector3,
	largo: number,
	ancho: number,
	altura: number,
	pos: Vector3
): number?
	local v = pos - origen
	if math.abs(v.Y) > altura then
		return nil
	end
	local plano = Vector3.new(v.X, 0, v.Z)
	local a = plano:Dot(dir)
	if a < 0 or a > largo then
		return nil
	end
	if (plano - dir * a).Magnitude > ancho then
		return nil
	end
	return a
end

------------------------------------------------------------------------
-- Resultado de aplicar un debuff (hito K.2)
------------------------------------------------------------------------

-- Debuffs del Bufón que son CONTROL (los resiste la inmunidad a control y
-- la del rango). Los demás (precisión, vulnerabilidad, defensa, finta,
-- banquete como un todo) solo los frena una fase protegida.
ReglasBardo.Controles = {
	ZancadillaGrotesca = "Ralentizar",
	ImitacionBurlesca = "Silenciar",
} :: { [string]: string }

-- `control`: lo que devuelve CombatManager.ResultadoControl. Resultado:
--   "Aplicado"   entra y queda anotado (vale para el Corte Armónico)
--   "Resistido"  inmunidad a control o del rango: no se anota
--   "Bloqueado"  fase protegida del encuentro: no se anota
--   "Invalido"   objetivo muerto o inexistente: no se anota
-- (El refresco de uno vigente lo informa EstadosBardo.AplicarDebuff.)
function ReglasBardo.ClasificarDebuff(id: string, control: string): string
	if control == "Invalido" then
		return "Invalido"
	elseif control == "Fase" then
		return "Bloqueado"
	elseif control == "Inmune" and ReglasBardo.Controles[id] ~= nil then
		return "Resistido"
	end
	return "Aplicado"
end

-- Vida nueva al cambiar la vida máxima: conserva el porcentaje, nunca mata
-- (piso 1) ni pasa de la máxima. Es la regla de CombatManager.RecalcularJugador.
function ReglasBardo.VidaConservada(vida: number, maxAntes: number, maxDespues: number): number
	local fraccion = if maxAntes > 0 then vida / maxAntes else 1
	return math.clamp(maxDespues * fraccion, 1, maxDespues)
end

-- Por qué se corta la Danza de la Muerte (hito L.11).
--   Manual       «Cancelar Danza» del jugador.
--   Interrumpido moverse, aturdimiento, silencio, arma, Imitación, Banquete.
--   CambioClase  la clase cambia (o ya no es Bardo en un pulso).
--   Muerte, Desconexion.
export type MotivoCorte = "Manual" | "Interrumpido" | "CambioClase" | "Muerte" | "Desconexion"

-- ¿Se devuelve lo cobrado por la Danza? Solo antes del primer pulso y
-- siguiendo Bardo, vivo y conectado. Al cambiar de clase NUNCA: el maná se
-- conserva en proporción al pasar de clase (RecalcularJugador), así que
-- devolver antes o después del cambio acreditaría el costo del Bardo en el
-- recurso de la clase nueva; y la recarga (20 min, persistida) se conserva.
function ReglasBardo.ReembolsoCanal(pulsos: number, motivo: MotivoCorte): boolean
	return pulsos == 0 and (motivo == "Manual" or motivo == "Interrumpido")
end

-- Quién recibe un Canto o un Baile (13/12: sin restricciones de composición).
-- El lanzador siempre (vivo), solo o en grupo, sin necesitar a nadie más; y
-- cada miembro de SU Party (GrupoManager) vivo, aliado, de la misma instancia,
-- dentro del radio y la altura y con línea de visión. No mira clase, arma,
-- raza ni rol: esos datos ni siguiera entran. Cada uno una sola vez, aunque
-- el lanzador figure también como miembro. Puro: el servidor arma los
-- candidatos con lo que él sabe (nada del cliente).
export type CandidatoBuff = {
	Clave: any, -- el combatiente (o lo que identifique al receptor)
	EsLanzador: boolean,
	Miembro: boolean, -- de la Party del lanzador según el servidor
	Vivo: boolean,
	MismaInstancia: boolean,
	Aliado: boolean,
	Distancia: number,
	DeltaAltura: number,
	Visible: boolean, -- línea de visión desde el lanzador
}

function ReglasBardo.Receptores(candidatos: { CandidatoBuff }, radio: number, altura: number): { any }
	local salida: { any } = {}
	local vistos: { [any]: boolean } = {}
	for _, c in candidatos do
		if vistos[c.Clave] or not c.Vivo then
			continue
		end
		local ok = if c.EsLanzador
			then true
			else c.Miembro
				and c.Aliado
				and c.MismaInstancia
				and c.Distancia <= radio
				and math.abs(c.DeltaAltura) <= altura
				and c.Visible
		if ok then
			vistos[c.Clave] = true
			table.insert(salida, c.Clave)
		end
	end
	return salida
end

return ReglasBardo
