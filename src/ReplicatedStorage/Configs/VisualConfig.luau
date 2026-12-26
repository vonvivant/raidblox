--!strict
-- VisualConfig: cómo se ve cada habilidad (animación y efectos). Solo visual:
-- el daño, el alcance y los tiempos los decide el servidor con ClassConfig.
--
-- Anim:        animación del que la usa (ver VisualesCombate: Tajo, Golpe,
--              Estocada, Pesado, Giro, Grito, Pisoton, Guardia, Lanzar,
--              Bendecir, Disparo, Zarpazo).
-- AnimCasteo:  animación en bucle mientras castea (Conjurar, Apuntar, Rezo).
-- AnimacionId: opcional. Si subís una animación hecha en el Animation Editor
--              ("rbxassetid://..."), se usa esa en lugar de la de código.
-- Arma:        color de la estela del arma durante el golpe.
-- Proyectil:   Orbe | Flecha | Espina, con color y velocidad (studs/s).
-- Impacto:     efecto sobre cada alcanzado: Chispas | Explosion | Veneno |
--              Hielo | Raices | Curacion | Escudo.
-- Area:        efecto en el centro del área: Onda | Meteoro | Lluvia |
--              Torbellino | Aura | Humo.
-- Haz:         rayo de luz del que la usa al objetivo (curas, provocación).
-- Casteo:      color del círculo mágico mientras castea.
-- Balistico:   color de la flecha que simula el servidor (ProyectilesManager).
--              El cliente dibuja la misma parábola que el servidor: no lleva
--              `Proyectil`, porque el impacto no se conoce al lanzar.

export type Visual = {
	Anim: string?,
	AnimCasteo: string?,
	AnimacionId: string?,
	Arma: Color3?,
	Proyectil: { Estilo: "Orbe" | "Flecha" | "Espina", Color: Color3, Velocidad: number, Tamano: number? }?,
	Impacto: { Estilo: string, Color: Color3 }?,
	Area: { Estilo: string, Color: Color3 }?,
	Haz: Color3?,
	Casteo: Color3?,
	Balistico: Color3?,
}

local BLANCO = Color3.fromRGB(240, 245, 255)
local ORO = Color3.fromRGB(255, 205, 80)
local FUEGO = Color3.fromRGB(255, 120, 30)
local ARCANO = Color3.fromRGB(170, 100, 255)
local HIELO = Color3.fromRGB(150, 220, 255)
local VERDE = Color3.fromRGB(90, 230, 110)
local VENENO = Color3.fromRGB(120, 220, 60)
local ROJO = Color3.fromRGB(235, 50, 60)
local AZUL = Color3.fromRGB(80, 150, 255)
local DAGA = Color3.fromRGB(200, 200, 210)
local SOMBRA = Color3.fromRGB(60, 50, 80)
local TIERRA = Color3.fromRGB(150, 110, 70)
local CIAN = Color3.fromRGB(80, 230, 230)
local ROSA = Color3.fromRGB(255, 140, 200)

local VisualConfig: { [string]: Visual } = {
	-- Tanque
	GolpeDefensivo = { Anim = "Golpe", Arma = BLANCO, Impacto = { Estilo = "Chispas", Color = BLANCO } },
	Provocacion = { Anim = "Grito", Haz = ROJO, Impacto = { Estilo = "Chispas", Color = ROJO } },
	Terremoto = { Anim = "Pisoton", Area = { Estilo = "Onda", Color = TIERRA } },
	Muralla = { Anim = "Guardia", Impacto = { Estilo = "Escudo", Color = AZUL } },
	-- Guerrero
	Tajo = { Anim = "Tajo", Arma = BLANCO, Impacto = { Estilo = "Chispas", Color = BLANCO } },
	GolpeBrutal = { Anim = "Pesado", Arma = FUEGO, Impacto = { Estilo = "Explosion", Color = FUEGO } },
	Torbellino = { Anim = "Giro", Arma = BLANCO, Area = { Estilo = "Torbellino", Color = BLANCO } },
	GritoGuerra = { Anim = "Grito", Area = { Estilo = "Aura", Color = ROJO } },
	-- Mago
	ProyectilArcano = {
		Anim = "Lanzar",
		Proyectil = { Estilo = "Orbe", Color = ARCANO, Velocidad = 90 },
		Impacto = { Estilo = "Chispas", Color = ARCANO },
	},
	BolaFuego = {
		AnimCasteo = "Conjurar",
		Casteo = FUEGO,
		Anim = "Lanzar",
		Proyectil = { Estilo = "Orbe", Color = FUEGO, Velocidad = 70, Tamano = 1.8 },
		Impacto = { Estilo = "Explosion", Color = FUEGO },
	},
	NovaEscarcha = {
		Anim = "Pisoton",
		Area = { Estilo = "Onda", Color = HIELO },
		Impacto = { Estilo = "Hielo", Color = HIELO },
	},
	Meteoro = { AnimCasteo = "Rezo", Casteo = ROJO, Anim = "Lanzar", Area = { Estilo = "Meteoro", Color = FUEGO } },
	-- Arquero: las habilidades balísticas no llevan `Proyectil` (el vuelo lo
	-- dibuja el evento "Proyectil" del servidor, con la física real).
	DisparoRapido = { Anim = "Disparo", Balistico = BLANCO },
	DisparoPreciso = { Anim = "Disparo", Balistico = ORO },
	VolteretaEvasiva = { Anim = "Guardia" },
	FlechaConmocion = { Anim = "Disparo", Balistico = AZUL },
	FlechaPerforanteMenor = { Anim = "Disparo", Balistico = BLANCO },
	DisparoRetroceso = { Anim = "Disparo", Balistico = ORO },
	AbanicoTresFlechas = { Anim = "Disparo", Balistico = BLANCO },
	InstintoCazador = { Anim = "Grito", Impacto = { Estilo = "Chispas", Color = VERDE } },
	FlechaFuegoExplosiva = { Anim = "Disparo", Balistico = FUEGO },
	TrampaRedRaiz = { Anim = "Pisoton" },
	FlechaHieloCongelante = { Anim = "Disparo", Balistico = HIELO },
	DisparoMultitudinario = { Anim = "Disparo", Balistico = BLANCO },
	FlechaVenenoPersistente = { Anim = "Disparo", Balistico = VENENO },
	SaltoPendulo = { Anim = "Lanzar" },
	OjoHalcon = { Anim = "Grito", Impacto = { Estilo = "Chispas", Color = ORO } },
	FlechaSilenciadora = { Anim = "Disparo", Balistico = ARCANO },
	DisparoPerforanteSupremo = { Anim = "Disparo", AnimCasteo = "Apuntar", Casteo = ORO, Balistico = ORO },
	FlechaElectricaCadena = { Anim = "Disparo", Balistico = AZUL },
	FlechaSombraPerseguidora = { Anim = "Disparo", Balistico = SOMBRA },
	GranBombardeo = { Anim = "Disparo" },
	FlechaJuicioCelestial = { Anim = "Disparo", AnimCasteo = "Apuntar", Casteo = ORO, Balistico = ORO },
	DominioDistancia = { Anim = "Grito", Impacto = { Estilo = "Chispas", Color = VERDE } },
	RafagaMilSoles = { Anim = "Disparo" },
	OjoCazaDioses = { Anim = "Grito", Impacto = { Estilo = "Chispas", Color = ORO } },
	LegadoBosqueEterno = { Anim = "Grito", Impacto = { Estilo = "Chispas", Color = VERDE } },
	LluviaFlechas = { Anim = "Disparo", Area = { Estilo = "Lluvia", Color = BLANCO } },
	-- Asesino: las 30 del documento maestro. Solo estilos que ya existen en
	-- VisualesCombate: no hay ningún asset nuevo ni inventado. Cuando subas
	-- animaciones propias, se ponen en AnimacionId y reemplazan a estas.
	EstocadaRapida = { Anim = "Estocada", Arma = DAGA, Impacto = { Estilo = "Chispas", Color = ROJO } },
	GolpeBajo = { Anim = "Tajo", Arma = DAGA, Impacto = { Estilo = "Chispas", Color = HIELO } },
	PasoSombra = { Anim = "Guardia", Area = { Estilo = "Humo", Color = SOMBRA } },
	CorteVenenoso = { Anim = "Estocada", Arma = VENENO, Impacto = { Estilo = "Veneno", Color = VENENO } },
	PosturaEvasiva = { Anim = "Guardia", Impacto = { Estilo = "Escudo", Color = SOMBRA } },
	ArrojadizaDaga = {
		Anim = "Lanzar",
		Proyectil = { Estilo = "Espina", Color = DAGA, Velocidad = 160 },
		Impacto = { Estilo = "Chispas", Color = DAGA },
	},
	GolpePuntosVitales = { Anim = "Pesado", Arma = ROJO, Impacto = { Estilo = "Explosion", Color = ROJO } },
	ReflejoVeloz = { Anim = "Guardia", Impacto = { Estilo = "Curacion", Color = BLANCO } },
	DesbloqueoMaestro = { Anim = "Guardia" },
	DesarmeTactico = { Anim = "Guardia", Area = { Estilo = "Onda", Color = ORO } },
	ToxinaParalizante = { Anim = "Estocada", Arma = VENENO, Impacto = { Estilo = "Veneno", Color = VENENO } },
	CorteTendon = { Anim = "Tajo", Arma = DAGA, Impacto = { Estilo = "Raices", Color = ROJO } },
	BombaHumoTactica = { Anim = "Lanzar", Area = { Estilo = "Humo", Color = SOMBRA } },
	DobleDagaGiratoria = { Anim = "Giro", Arma = DAGA, Area = { Estilo = "Torbellino", Color = DAGA } },
	PozoAcidoCorrosivo = { Anim = "Lanzar", Area = { Estilo = "Aura", Color = VENENO } },
	InstintoAsesino = { Anim = "Grito", Impacto = { Estilo = "Chispas", Color = ROJO } },
	Vanish = { Anim = "Guardia", Area = { Estilo = "Humo", Color = SOMBRA } },
	EjecucionSombria = { Anim = "Pesado", Arma = SOMBRA, Impacto = { Estilo = "Explosion", Color = SOMBRA } },
	TormentaCuchillasVenenosas = {
		Anim = "Lanzar",
		Proyectil = { Estilo = "Espina", Color = VENENO, Velocidad = 150 },
		Impacto = { Estilo = "Veneno", Color = VENENO },
	},
	MantoSombras = { Anim = "Guardia", Impacto = { Estilo = "Escudo", Color = SOMBRA } },
	AsesinatoCadena = { Anim = "Estocada", Arma = SOMBRA, Impacto = { Estilo = "Chispas", Color = SOMBRA } },
	SifonVidaOscuro = { Anim = "Grito", Impacto = { Estilo = "Curacion", Color = ROJO } },
	CriptoAnalisis = { Anim = "Guardia", Area = { Estilo = "Onda", Color = ARCANO } },
	SombraPersistente = { Anim = "Guardia", Area = { Estilo = "Humo", Color = SOMBRA } },
	DanzaSombrasSuprema = { Anim = "Grito", Area = { Estilo = "Torbellino", Color = SOMBRA } },
	AsesinatoEclipse = { Anim = "Pesado", Arma = SOMBRA, Impacto = { Estilo = "Explosion", Color = ARCANO } },
	CampoEjecucionOculto = { Anim = "Pisoton", Area = { Estilo = "Aura", Color = SOMBRA } },
	FestinMilVenenos = { Anim = "Grito", Area = { Estilo = "Onda", Color = VENENO } },
	DominioSilencioAbsoluto = { Anim = "Pisoton", Area = { Estilo = "Onda", Color = ARCANO } },
	LegadoAsesino = { Anim = "Guardia", Impacto = { Estilo = "Escudo", Color = SOMBRA } },
	-- Healer
	Castigo = {
		Anim = "Lanzar",
		Proyectil = { Estilo = "Orbe", Color = ORO, Velocidad = 90 },
		Impacto = { Estilo = "Chispas", Color = ORO },
	},
	Sanar = {
		AnimCasteo = "Conjurar",
		Casteo = VERDE,
		Anim = "Bendecir",
		Haz = VERDE,
		Impacto = { Estilo = "Curacion", Color = VERDE },
	},
	Renovar = { Anim = "Bendecir", Impacto = { Estilo = "Curacion", Color = Color3.fromRGB(160, 255, 170) } },
	Plegaria = {
		AnimCasteo = "Rezo",
		Casteo = ORO,
		Anim = "Grito",
		Area = { Estilo = "Aura", Color = ORO },
		Impacto = { Estilo = "Curacion", Color = ORO },
	},
	-- Druida
	Espinas = {
		Anim = "Lanzar",
		Proyectil = { Estilo = "Espina", Color = Color3.fromRGB(70, 140, 50), Velocidad = 100 },
		Impacto = { Estilo = "Chispas", Color = VERDE },
	},
	Rejuvenecer = { Anim = "Bendecir", Impacto = { Estilo = "Curacion", Color = VERDE } },
	Raices = { Anim = "Lanzar", Impacto = { Estilo = "Raices", Color = TIERRA } },
	Florecer = { Anim = "Bendecir", Haz = ROSA, Impacto = { Estilo = "Curacion", Color = ROSA } },
	-- Buffer
	GolpeRunico = {
		Anim = "Lanzar",
		Proyectil = { Estilo = "Orbe", Color = CIAN, Velocidad = 95 },
		Impacto = { Estilo = "Explosion", Color = CIAN },
	},
	AuraFuerza = { Anim = "Grito", Area = { Estilo = "Aura", Color = ROJO } },
	AuraProteccion = { Anim = "Guardia", Area = { Estilo = "Aura", Color = AZUL } },
	Inspiracion = { Anim = "Grito", Area = { Estilo = "Aura", Color = ORO } },
	-- Chatarrero
	GolpePalanca = { Anim = "Golpe", Arma = BLANCO, Impacto = { Estilo = "Chispas", Color = BLANCO } },
	MarcaSaqueador = { Anim = "Lanzar", Haz = ORO, Impacto = { Estilo = "Chispas", Color = ORO } },
	ExtraccionRapida = { Anim = "Lanzar", Haz = VENENO, Impacto = { Estilo = "Chispas", Color = VENENO } },
	VarapaloDefensivo = { Anim = "Pesado", Arma = AZUL, Impacto = { Estilo = "Escudo", Color = AZUL } },
	OlfatoChatarrero = { Anim = "Grito", Area = { Estilo = "Aura", Color = ORO } },
	CortePreciso = { Anim = "Tajo", Arma = BLANCO, Impacto = { Estilo = "Chispas", Color = ROJO } },
	BebidaEnergetica = { Anim = "Bendecir", Impacto = { Estilo = "Curacion", Color = ORO } },
	LanzamientoTuercas = {
		Anim = "Lanzar",
		Proyectil = { Estilo = "Espina", Color = Color3.fromRGB(170, 170, 180), Velocidad = 130 },
		Impacto = { Estilo = "Chispas", Color = BLANCO },
	},
	BarridoProfundo = { Anim = "Giro", Area = { Estilo = "Torbellino", Color = VENENO } },
	KitRemiendos = { Anim = "Bendecir", Haz = AZUL, Impacto = { Estilo = "Escudo", Color = AZUL } },
	BombaHumo = { Anim = "Lanzar", Area = { Estilo = "Humo", Color = Color3.fromRGB(120, 120, 125) } },
	YunquePortatil = { Anim = "Pisoton" },
	TrampaOso = { Anim = "Pisoton" },
	EstimulanteAdrenalina = { Anim = "Grito", Area = { Estilo = "Aura", Color = ROJO } },
	EscudoChatarra = { Anim = "Guardia", Impacto = { Estilo = "Escudo", Color = TIERRA } },
	NegociacionTurbia = { Anim = "Grito", Haz = ROSA, Impacto = { Estilo = "Chispas", Color = ROSA } },
	OjoTasador = { Anim = "Bendecir", Area = { Estilo = "Aura", Color = ARCANO } },
	GolpeArtesano = { Anim = "Pesado", Arma = ORO, Impacto = { Estilo = "Explosion", Color = ORO } },
	Sobreaceleracion = { Anim = "Grito", Area = { Estilo = "Aura", Color = ORO } },
	LlamadoContrabandista = { Anim = "Bendecir" },
	SobrecargaPolvora = { Anim = "Pisoton", Area = { Estilo = "Onda", Color = FUEGO } },
	ExtraccionQuirurgica = { Anim = "Estocada", Area = { Estilo = "Aura", Color = ORO } },
	CatalizadorVolatil = { Anim = "Guardia", Arma = VENENO, Impacto = { Estilo = "Veneno", Color = VENENO } },
	FortificacionPosicion = { Anim = "Pisoton" },
	GranBotin = { Anim = "Grito", Area = { Estilo = "Aura", Color = ORO } },
	ApagonGeneral = { Anim = "Pisoton", Area = { Estilo = "Onda", Color = CIAN } },
	AvatarTitan = { Anim = "Grito", Area = { Estilo = "Aura", Color = Color3.fromRGB(170, 170, 185) } },
	ResurreccionDesfibrilador = { Anim = "Bendecir", Area = { Estilo = "Aura", Color = CIAN } },
	ReingenieriaEmergencia = { Anim = "Grito", Area = { Estilo = "Aura", Color = AZUL } },
	LegadoReyChatarra = { Anim = "Pisoton", Area = { Estilo = "Onda", Color = FUEGO } },
	-- Enemigos
	AtaqueNpc = { Anim = "Zarpazo", Impacto = { Estilo = "Chispas", Color = BLANCO } },
}

-- Mago Elemental (80 habilidades): visual procedural por elemento y por tipo
-- de efecto de su ficha (MagoElementalConfig). Son placeholders de código,
-- no el arte final: zonas, rayos, muros, meteorito, ola y sombras además
-- tienen piezas temporales del servidor (MagoElementalManager).
local MagoElementalConfig = require(script.Parent.MagoElementalConfig)
local VfxElementalConfig = require(script.Parent.VfxElementalConfig)

local IMPACTO_ELEMENTO: { [string]: string } = {
	FIRE = "Explosion",
	AIR = "Chispas",
	EARTH = "Raices",
	WATER = "Hielo",
	LIGHTNING = "Chispas",
	LIFE = "Curacion",
	DEATH = "Chispas",
	POISON = "Veneno",
}

for _, h in MagoElementalConfig.Habilidades do
	local ficha = MagoElementalConfig.Fichas[h.Id]
	local info = if h.ElementId then MagoElementalConfig.Elementos[h.ElementId] else nil
	if not ficha or not info then
		continue
	end
	local color = info.Color
	local impacto = { Estilo = IMPACTO_ELEMENTO[info.Id] or "Chispas", Color = color }
	local v: Visual = {
		AnimCasteo = if h.TiempoCasteo > 0 then "Conjurar" else nil,
		Casteo = if h.TiempoCasteo > 0 then color else nil,
	}
	-- Con efecto propio (VfxElementalConfig + VfxMagoElemental, 25/12): acá
	-- queda solo la animación del cuerpo; los efectos los dibuja ese script.
	if VfxElementalConfig.Recetas[h.Id] then
		local tipoVfx = ficha.Vfx
		v.Casteo = nil
		v.Anim = if tipoVfx == "Propio"
			then "Guardia"
			elseif tipoVfx == "Haz" then "Bendecir"
			elseif tipoVfx == "Area" and h.Centro == "Propio" then "Pisoton"
			else "Lanzar"
		VisualConfig[h.Id] = v
		continue
	end
	local tipo = ficha.Vfx
	if tipo == "Proyectil" then
		v.Anim = "Lanzar"
		v.Proyectil = { Estilo = "Orbe", Color = color, Velocidad = if info.Id == "AIR" then 140 else 95 }
		v.Impacto = impacto
	elseif tipo == "Area" then
		v.Anim = if h.Centro == "Propio" then "Pisoton" else "Lanzar"
		v.Area = { Estilo = if info.Id == "LIFE" or info.Id == "EARTH" then "Aura" else "Onda", Color = color }
	elseif tipo == "Impacto" then
		v.Anim = "Lanzar"
		v.Impacto = impacto
	elseif tipo == "Propio" then
		v.Anim = "Guardia"
		v.Impacto = { Estilo = "Escudo", Color = color }
	elseif tipo == "Haz" then
		v.Anim = "Bendecir"
		v.Haz = color
		v.Impacto = impacto
	else -- Zona, Linea, Cadena: las piezas las pone el servidor
		v.Anim = "Lanzar"
	end
	VisualConfig[h.Id] = v
end

-- Profeta (25/12, antes Buffer): runas y círculos dorados y azules. El golpe
-- es el del Buffer; las bendiciones, animación de bendecir con su color.
do
	local ORO_P = Color3.fromRGB(255, 215, 120)
	local AZUL_P = Color3.fromRGB(120, 190, 255)
	local ProfetaConfig = require(script.Parent.ProfetaConfig)
	for i, h in ProfetaConfig.Habilidades do
		if i == 1 then
			VisualConfig[h.Id] = VisualConfig.GolpeRunico
		elseif i <= 8 then
			VisualConfig[h.Id] =
				{ Anim = "Bendecir", Impacto = { Estilo = "Curacion", Color = if i % 2 == 0 then ORO_P else AZUL_P } }
		else
			VisualConfig[h.Id] =
				{ Anim = "Grito", Area = { Estilo = "Aura", Color = if h.Categoria == 4 then ORO_P else AZUL_P } }
		end
	end
end

-- Guerrero (25/12): las cuatro de siempre con su visual, y el resto con las
-- animaciones y efectos de cuerpo a cuerpo que ya existen. Provisional.
do
	local ACERO = Color3.fromRGB(235, 235, 245)
	local SANGRE = Color3.fromRGB(200, 30, 40)
	local FURIA = Color3.fromRGB(255, 110, 40)
	local GuerreroConfig = require(script.Parent.GuerreroConfig)
	local estilos: { [string]: Visual } = {
		GUERRERO_005 = { Anim = "Estocada", Arma = ACERO, Impacto = { Estilo = "Chispas", Color = ACERO } },
		GUERRERO_006 = { Anim = "Tajo", Arma = SANGRE, Impacto = { Estilo = "Veneno", Color = SANGRE } },
		GUERRERO_007 = { Anim = "Estocada", Arma = ACERO },
		GUERRERO_008 = { Anim = "Golpe", Arma = ACERO, Impacto = { Estilo = "Chispas", Color = FURIA } },
		GUERRERO_009 = { Anim = "Pesado", Arma = SANGRE, Impacto = { Estilo = "Veneno", Color = SANGRE } },
		GUERRERO_010 = { Anim = "Grito", Area = { Estilo = "Aura", Color = FURIA } },
		GUERRERO_011 = { Anim = "Giro", Arma = ACERO, Area = { Estilo = "Torbellino", Color = ACERO } },
		GUERRERO_012 = { Anim = "Pesado", Arma = ACERO, Impacto = { Estilo = "Explosion", Color = ACERO } },
		GUERRERO_013 = { Anim = "Estocada", Arma = FURIA, Impacto = { Estilo = "Explosion", Color = FURIA } },
		GUERRERO_014 = { Anim = "Pesado", Arma = SANGRE, Impacto = { Estilo = "Explosion", Color = SANGRE } },
		GUERRERO_015 = { Anim = "Tajo", Arma = ACERO, Impacto = { Estilo = "Chispas", Color = ACERO } },
		GUERRERO_016 = { Anim = "Golpe", Arma = ACERO, Impacto = { Estilo = "Chispas", Color = ACERO } },
		GUERRERO_017 = { Anim = "Giro", Arma = ACERO, Area = { Estilo = "Torbellino", Color = ACERO } },
		GUERRERO_018 = { Anim = "Grito", Area = { Estilo = "Aura", Color = FURIA } },
		GUERRERO_019 = { Anim = "Giro", Arma = SANGRE, Area = { Estilo = "Torbellino", Color = SANGRE } },
		GUERRERO_020 = { Anim = "Pesado", Arma = FURIA, Impacto = { Estilo = "Explosion", Color = FURIA } },
		GUERRERO_021 = { Anim = "Guardia", Area = { Estilo = "Aura", Color = ACERO } },
		GUERRERO_022 = { Anim = "Giro", Arma = FURIA, Area = { Estilo = "Torbellino", Color = FURIA } },
		GUERRERO_023 = { Anim = "Pesado", Arma = ACERO, Impacto = { Estilo = "Explosion", Color = ACERO } },
		GUERRERO_024 = { Anim = "Grito", Area = { Estilo = "Aura", Color = ACERO } },
		GUERRERO_025 = { Anim = "Grito", Area = { Estilo = "Aura", Color = FURIA } },
		GUERRERO_026 = { Anim = "Pesado", Arma = FURIA, Impacto = { Estilo = "Explosion", Color = FURIA } },
		GUERRERO_027 = { Anim = "Giro", Arma = SANGRE, Area = { Estilo = "Torbellino", Color = SANGRE } },
		GUERRERO_028 = { Anim = "Grito", Impacto = { Estilo = "Raices", Color = FURIA } },
		GUERRERO_029 = { Anim = "Pisoton", Area = { Estilo = "Onda", Color = SANGRE } },
		GUERRERO_030 = { Anim = "Grito", Area = { Estilo = "Aura", Color = FURIA } },
	}
	for _, h in GuerreroConfig.Habilidades do
		local legado = nil
		for viejo, nuevo in GuerreroConfig.Legado do
			if nuevo == h.Id then
				legado = viejo
			end
		end
		VisualConfig[h.Id] = estilos[h.Id] or (if legado then VisualConfig[legado] else nil) or { Anim = "Tajo" }
	end
end

-- Archimago (25/12): solo la animación del cuerpo; los efectos los dibuja
-- VfxMagoElemental con sus recetas (VfxElementalConfig).
local ArchimagoConfig = require(script.Parent.ArchimagoConfig)
for _, h in ArchimagoConfig.Habilidades do
	VisualConfig[h.Id] = {
		AnimCasteo = if h.TiempoCasteo > 0 then "Conjurar" else nil,
		Anim = if h.Objetivo == "Enemigo" or h.UsaApunte then "Lanzar" elseif h.Radio then "Pisoton" else "Guardia",
	}
end

-- Paladín (30): visual dorado provisional por tipo de objetivo. Ninguna lleva
-- proyectil ofensivo. No es arte final.
local PaladinConfig = require(script.Parent.PaladinConfig)
local DORADO_PALADIN = Color3.fromRGB(255, 210, 90)
for _, h in PaladinConfig.Habilidades do
	local v: Visual = {
		AnimCasteo = if h.TiempoCasteo > 0 then "Rezo" else nil,
		Casteo = if h.TiempoCasteo > 0 then DORADO_PALADIN else nil,
	}
	if h.Objetivo == "Aliado" then
		v.Anim = "Bendecir"
		v.Haz = DORADO_PALADIN
		v.Impacto = { Estilo = "Escudo", Color = DORADO_PALADIN }
	elseif h.Objetivo == "Enemigo" then
		v.Anim = "Grito"
	elseif h.Objetivo == "AreaAliados" then
		v.Anim = "Bendecir"
	else
		v.Anim = "Guardia"
		v.Area = { Estilo = "Aura", Color = DORADO_PALADIN }
	end
	VisualConfig[h.Id] = v
end

-- Arcanista (22/12): morado y azul arcano. La intensidad sube con la
-- categoría (I: destello; II: impacto; III–IV: aura u onda). Proyectiles:
-- el orbe que simula el servidor (Balistico). Provisional, no arte final.
local ArcanistaConfig = require(script.Parent.ArcanistaConfig)
local MORADO_ARC = Color3.fromRGB(150, 80, 255)
local AZUL_ARC = Color3.fromRGB(80, 150, 255)
for _, h in ArcanistaConfig.Habilidades do
	local cat = h.Categoria or 1
	local color = if cat % 2 == 0 then AZUL_ARC else MORADO_ARC
	local v: Visual = {
		AnimCasteo = if h.TiempoCasteo > 0 then "Conjurar" else nil,
		Casteo = if h.TiempoCasteo > 0 then color else nil,
	}
	if h.Especial == "ARC_Proyectil" then
		v.Anim = "Lanzar"
		v.Balistico = color
	elseif h.Objetivo == "Enemigo" then
		v.Anim = "Lanzar"
		v.Impacto = { Estilo = if cat >= 3 then "Explosion" else "Chispas", Color = color }
	elseif h.Especial == "ARC_Cura" or h.Especial == "ARC_HoT" or h.Especial == "ARC_Transferir" then
		v.Anim = "Bendecir"
		v.Haz = color
		v.Impacto = { Estilo = "Curacion", Color = color }
	else
		v.Anim = if cat >= 3 then "Grito" else "Guardia"
		v.Area = { Estilo = if cat >= 4 then "Onda" else "Aura", Color = color }
	end
	VisualConfig[h.Id] = v
end

-- Chamán (22/12): verde espiritual y humo oscuro, runas en las áreas. Las
-- áreas grandes (III–IV) son ondas. Provisional, no arte final.
local ChamanConfig = require(script.Parent.ChamanConfig)
local VERDE_CH = Color3.fromRGB(90, 200, 120)
local HUMO_CH = Color3.fromRGB(70, 50, 90)
for _, h in ChamanConfig.Habilidades do
	local cat = h.Categoria or 1
	local color = if cat % 2 == 0 then HUMO_CH else VERDE_CH
	local v: Visual = {
		AnimCasteo = if h.TiempoCasteo > 0 then "Conjurar" else nil,
		Casteo = if h.TiempoCasteo > 0 then color else nil,
	}
	if h.Objetivo == "Enemigo" then
		v.Anim = "Lanzar"
		v.Haz = color
		v.Impacto = { Estilo = if cat >= 3 then "Explosion" else "Chispas", Color = color }
	else
		v.Anim = if cat >= 3 then "Grito" else "Guardia"
		v.Area = { Estilo = if cat >= 3 then "Onda" else "Aura", Color = color }
	end
	VisualConfig[h.Id] = v
end

return VisualConfig
