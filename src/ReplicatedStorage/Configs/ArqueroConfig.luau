--!strict
-- ArqueroConfig: las 30 habilidades del Arquero, sus armas, su munición y su
-- balance.
--
-- Fuente: RAIDBLOX_ARQUERO_PROMPT_MAESTRO_INTEGRADO.md. Se conservan el orden
-- (ARCHER_001..030, en `Numero` y `Ref`), los nombres completos, las
-- calidades, las categorías, las recargas, las duraciones y los porcentajes.
-- Lo que el documento NO fija (maná, daño, alcances, velocidades, precios)
-- está en `Balance` y es **provisional**: valores iniciales para poder jugar,
-- no decisiones del propietario.
--
-- Cuatro barras de cuatro botones, como el Asesino y el Chatarrero. Las
-- flechas son proyectiles balísticos del servidor (ProyectilesManager): una
-- habilidad con `Balistica` no resuelve su impacto al lanzarse.
--
-- Estado de cada una y con qué pieza del motor: docs/arquero.md. Las que
-- todavía no tienen su mecánica llevan `Deshabilitada`: el servidor las
-- rechaza antes de cobrar.

local HabilidadTipos = require(script.Parent.HabilidadTipos)

type Habilidad = HabilidadTipos.Habilidad

-- Los tipos de arma del Arquero (ItemCatalog.TipoArma).
local ARCOS = { "Arco", "Ballesta" }

------------------------------------------------------------------------
-- Armas y munición
------------------------------------------------------------------------

-- Perfil de disparo de cada tipo de arma. Una habilidad multiplica estos
-- valores (`Balistica.FactorVelocidad`, `FactorGravedad`); no los reemplaza.
--
--   Velocidad   studs/s al salir (tensión completa, si el arma se tensa)
--   Gravedad    studs/s² hacia abajo
--   Efectivo    hasta acá, daño completo
--   Maximo      más allá, la flecha se descarta (y el daño cae linealmente
--               entre Efectivo y Maximo hasta `CaidaMinima`)
--   Tension     el arco se tensa (estados de Tension); la ballesta no: dispara
--               con un tiempo de recarga propio entre disparos (`Recarga`)
export type PerfilArma = {
	Velocidad: number,
	Gravedad: number,
	Efectivo: number,
	Maximo: number,
	CaidaMinima: number,
	Tension: boolean,
	TensionMinimaFactor: number, -- velocidad con tensión 0 (fracción de Velocidad)
	Recarga: number, -- solo ballesta: s entre disparos
	Municion: string, -- ItemId de la munición
}

local PERFILES: { [string]: PerfilArma } = {
	Arco = {
		Velocidad = 180,
		Gravedad = 60,
		Efectivo = 60,
		Maximo = 120,
		CaidaMinima = 0.6,
		Tension = true,
		TensionMinimaFactor = 0.55,
		Recarga = 0,
		Municion = "Flecha",
	},
	Ballesta = {
		Velocidad = 230,
		Gravedad = 45,
		Efectivo = 70,
		Maximo = 130,
		CaidaMinima = 0.65,
		Tension = false,
		TensionMinimaFactor = 1,
		Recarga = 0.9,
		Municion = "Virote",
	},
}

------------------------------------------------------------------------
-- Balance (provisional)
------------------------------------------------------------------------

local Balance = {
	Perfiles = PERFILES,
	-- Tensión del arco (Tension.luau). Disparo Preciso pide 0,8 s reales.
	Tension = {
		-- Después de esto con la cuerda tensada sin soltar, se cancela sola
		-- (no hay tensión eterna esperando la ventaja perfecta).
		SostenMaximo = 6,
		-- Tras soltar o cancelar, este tiempo sin poder volver a tensar.
		Recuperacion = 0.15,
	},
	-- Munición: costo por habilidad en `Balistica.Municion`. Política:
	--   * se cobra al CONFIRMAR el disparo (después de validar todo);
	--   * un disparo confirmado que falla por puntería consume;
	--   * un intento rechazado antes de confirmar no cobra;
	--   * si el proyectil no se puede crear después de cobrar, se devuelve
	--     una sola vez (Municion.Libro: reembolso idempotente por id).
	Municion = {
		-- Flechas elementales: infusión sobre flecha estándar (no hay ítems
		-- de munición elemental todavía; ver docs/arquero.md).
		Elemental = "Infusion",
	},
	-- Presupuesto de la simulación (ProyectilesManager).
	Proyectiles = {
		PorJugador = 12,
		PorServidor = 300,
		-- Vida máxima de un proyectil, aunque no haya llegado al alcance.
		VidaMaxima = 4,
		-- Paso máximo de integración (s): a 230 studs/s son ~4 studs por
		-- subpaso, menos que el ancho de un personaje.
		Subpaso = 1 / 60,
		-- Radio con el que una flecha «toca» a un personaje (barrido esférico).
		Radio = 0.6,
		-- Cuánto puede desviarse la dirección pedida de hacia donde mira el
		-- personaje (grados). Más es una dirección imposible.
		DesvioMaximo = 100,
		-- Rendimiento (hito G): subpasos máximos por flecha y frame (con lag
		-- el subpaso crece; el barrido cubre el tramo, sin túnel), y el
		-- tráfico de trayectorias de flechas guiadas: cada `IntervaloRumbo` s
		-- por flecha y, en todo el servidor, `RumbosPorSegundo` (hasta
		-- `RafagaRumbos` acumulados). Sin cupo, el cliente sigue la parábola
		-- y la próxima corrección lo alinea; el servidor simula igual.
		MaxSubpasos = 4,
		IntervaloRumbo = 0.1,
		RumbosPorSegundo = 120,
		RafagaRumbos = 60,
	},
	-- Voltereta Evasiva (002): exactamente 5 studs hacia atrás.
	Voltereta = { Distancia = 5 },
	-- Disparo de Retroceso (006): 4 studs pretendidos. Si el destino completo
	-- no es seguro, se prueba más corto de a `Paso` hasta `Minimo`; si nada
	-- sirve, el enemigo no se mueve (el daño igual entra).
	Retroceso = { Paso = 1, Minimo = 1 },
	-- Trampa de Red Raíz (010): oculta, a los pies del Arquero (el servidor
	-- elige el lugar, no el cliente), dispara una vez sobre el primer enemigo
	-- que la pisa. `Max` por Arquero a la vez; vence a los `Duracion` s.
	Trampa = { Radio = 4, Inmovilizar = 4, Duracion = 90, Max = 2 },
	-- Salto de Péndulo (014): gancho a una superficie (pared o suelo, nunca
	-- techo) dentro del alcance de la habilidad; el destino pasa por
	-- Desplazamiento con más subida que una voltereta.
	Gancho = { Subida = 14, Caida = 8, Separacion = 1.5 },
	-- Muro de Estacas (020): barricada temporal delante del Arquero.
	-- `Tam` = ancho × alto × grosor. `Libre` = studs sobre el muro que tienen
	-- que estar despejados (no sirve de escalón para subir a una cornisa).
	-- `LejosDePuertas` = no se pone a menos de eso de una puerta registrada.
	-- `Paso` = studs libres que tiene que dejar a al menos un costado (no sella
	-- pasillos).
	Muro = {
		Tam = Vector3.new(10, 4.5, 1.2),
		Distancia = 5,
		Duracion = 10,
		Max = 1,
		Libre = 6,
		LejosDePuertas = 8,
		Paso = 3,
	},
	-- Concentración Zen (021): 4 s quieto, inmune al empuje, recargas de los
	-- disparos a la mitad (con el piso de velocidad del motor).
	Zen = { Duracion = 4, FactorRecarga = 0.5 },
	-- El Ojo del Caza-Dioses (029): 15 s; las flechas lanzadas en ese lapso
	-- llevan crítico, defensa ignorada y guiado (fijado al lanzar). Sin
	-- objetivo elegido, se guía al enemigo más cercano a la mira dentro de
	-- `Adquirir` studs.
	OjoCazaDioses = { Duracion = 15, Giro = 180, Adquisicion = 40, Adquirir = 12 },
	-- Dominio de la Distancia (027): campo de 12 s y 8 studs alrededor del
	-- Arquero. Rechaza golpes cuerpo a cuerpo de atacantes dentro del radio
	-- (+`Margen` por latencia) y empuja cada `Intervalo` s a los enemigos
	-- desplazables (no jefes) de esa misma zona hasta `Radio + Margen +
	-- Afuera`, fuera de ella. No frena hechizos, flechas ni daño ambiental.
	-- `MaxEmpujes`: enemigos empujados como mucho por pulso (rendimiento).
	Dominio = { Duracion = 12, Margen = 1, Afuera = 1, Intervalo = 0.25, MaxEmpujes = 8 },
	-- El Legado del Bosque Eterno (030): ventana de protección de 15 s,
	-- aprobada por el dueño (09/12) como balance inicial; puede ajustarse
	-- tras las pruebas de balance en Studio. Ante un golpe letal: ~30 studs a un
	-- lugar seguro de la misma sala (con línea de visión), 100 % de vida e
	-- invisible 5 s. Sin lugar seguro: no se mueve (se registra).
	-- `MaxIntentos`: candidatos revisados como mucho en la búsqueda sincrónica
	-- (cada uno: un raycast + LugarSeguro), una vez por activación.
	Legado = {
		Ventana = 15,
		Distancias = { 30, 24, 18 },
		Direcciones = 12,
		MaxIntentos = 36,
		Invisibilidad = 5,
		Vida = 1,
	},
	-- Instinto de Cazador (008): ×1,2 al alcance del ataque básico y de la
	-- visión (cámara) durante 6 s.
	Instinto = { Duracion = 6, Factor = 1.2 },
	-- Kit inicial: una sola vez por personaje (recibo persistido), para que
	-- reconectar no sea una fuente infinita de flechas. Después, las flechas
	-- se compran (Herrero General) o se fabrican.
	KitInicial = {
		Recibo = "kit:arquero:1",
		Arma = "ArcoCorto",
		Municion = { ItemId = "Flecha", Cantidad = 60 },
	},
}

------------------------------------------------------------------------
-- Las 30 habilidades
------------------------------------------------------------------------

-- Daño físico de un disparo (provisional).
local function danio(base: number, factor: number): HabilidadTipos.Efecto
	return { Tipo = "Danio", Escuela = "Fisico", Base = base, Escala = "Ataque", Factor = factor }
end

local Habilidades: { Habilidad } = {
	-- CATEGORÍA I — DISPAROS RÁPIDOS Y MOVILIDAD (2–3 s)
	{
		Numero = 1,
		Ref = "ARCHER_001",
		Id = "DisparoRapido",
		Nombre = "Disparo Rápido (Tiro Básico)",
		Calidad = "Comun",
		Categoria = 1,
		Descripcion = "Dispara una flecha veloz directa al objetivo.",
		CostoMana = 0,
		Cooldown = 2,
		Rango = 60,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		ObjetivoOpcional = true,
		RequiereArma = ARCOS,
		AtaqueBasico = true,
		Balistica = { Municion = 1, MovilEnTension = true },
		Especial = "Disparo",
		Efectos = { danio(11, 0.9) },
	},
	{
		Numero = 2,
		Ref = "ARCHER_002",
		Id = "VolteretaEvasiva",
		Nombre = "Voltereta Evasiva (Kiting)",
		Calidad = "Inusual",
		Categoria = 1,
		Descripcion = "Salta hacia atrás exactamente 5 studs, siempre que haya espacio seguro.",
		CostoMana = 8,
		Cooldown = 3,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Especial = "Voltereta",
		Efectos = {},
	},
	{
		Numero = 3,
		Ref = "ARCHER_003",
		Id = "FlechaConmocion",
		Nombre = "Flecha de Conmoción (Slow)",
		Calidad = "Inusual",
		Categoria = 1,
		Descripcion = "Al impactar, el enemigo camina un 40 % más lento durante 3 s.",
		CostoMana = 10,
		Cooldown = 3,
		Rango = 55,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		ObjetivoOpcional = true,
		RequiereArma = ARCOS,
		Balistica = { Municion = 1, MovilEnTension = true },
		Especial = "Disparo",
		Efectos = {
			danio(8, 0.6),
			{ Tipo = "Ralentizar", Porcentaje = 40, Duracion = 3, Disipacion = { Nivel = 1, Disipable = true } },
		},
	},
	{
		Numero = 4,
		Ref = "ARCHER_004",
		Id = "DisparoPreciso",
		Nombre = "Disparo Preciso (Cargado)",
		Calidad = "Comun",
		Categoria = 1,
		Descripcion = "Requiere 0,8 s de carga. Al disparar inflige daño físico elevado.",
		CostoMana = 12,
		Cooldown = 3,
		Rango = 70,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		ObjetivoOpcional = true,
		RequiereArma = ARCOS,
		-- Tensión real del servidor: sin 0,8 s medidos por el servidor, no
		-- dispara (y no cobra). La ballesta no se tensa: ver docs/arquero.md.
		Balistica = { Municion = 1, Tension = { Minima = 0.8, Requerida = 0.8 }, MovilEnTension = false },
		Especial = "Disparo",
		Efectos = { danio(28, 1.6) },
	},
	{
		Numero = 5,
		Ref = "ARCHER_005",
		Id = "FlechaPerforanteMenor",
		Nombre = "Flecha Perforante Menor",
		Calidad = "Inusual",
		Categoria = 1,
		Descripcion = "Atraviesa al primer enemigo y golpea a un segundo situado detrás.",
		CostoMana = 10,
		Cooldown = 3,
		Rango = 60,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		ObjetivoOpcional = true,
		RequiereArma = ARCOS,
		Balistica = { Municion = 1, Penetracion = 1, MovilEnTension = true },
		Especial = "Disparo",
		Efectos = { danio(12, 0.9) },
	},
	{
		Numero = 6,
		Ref = "ARCHER_006",
		Id = "DisparoRetroceso",
		Nombre = "Disparo de Retroceso (Knockback)",
		Calidad = "Inusual",
		Categoria = 1,
		Descripcion = "Empuja 4 studs al enemigo alcanzado.",
		CostoMana = 10,
		Cooldown = 3,
		Rango = 45,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		ObjetivoOpcional = true,
		RequiereArma = ARCOS,
		Balistica = { Municion = 1, MovilEnTension = true, Empuje = 4 },
		Especial = "Disparo",
		Efectos = { danio(9, 0.7) },
	},
	{
		Numero = 7,
		Ref = "ARCHER_007",
		Id = "AbanicoTresFlechas",
		Nombre = "Abanico de Tres Flechas",
		Calidad = "Comun",
		Categoria = 1,
		Descripcion = "Dispara tres flechas simultáneas en abanico.",
		CostoMana = 12,
		Cooldown = 3,
		Rango = 35,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		ObjetivoOpcional = true,
		RequiereArma = ARCOS,
		Balistica = { Municion = 3, Proyectiles = 3, Abanico = 30, MovilEnTension = true },
		Especial = "Disparo",
		Efectos = { danio(8, 0.6) },
	},
	{
		Numero = 8,
		Ref = "ARCHER_008",
		Id = "InstintoCazador",
		Nombre = "Instinto de Cazador",
		Calidad = "Comun",
		Categoria = 1,
		Descripcion = "Durante 6 s aumenta un 20 % el alcance de visión y el del ataque básico.",
		CostoMana = 10,
		Cooldown = 3,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Especial = "InstintoCazador",
		Efectos = {},
	},

	-- CATEGORÍA II — FLECHAS ELEMENTALES Y TRAMPAS (120 s exactos)
	{
		Numero = 9,
		Ref = "ARCHER_009",
		Id = "FlechaFuegoExplosiva",
		Nombre = "Flecha de Fuego Explosiva (AoE)",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "Al impactar explota en 6 studs: daño de fuego y quemaduras a los enemigos.",
		CostoMana = 25,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 60,
		Radio = 6,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		ObjetivoOpcional = true,
		RequiereArma = ARCOS,
		-- La flecha no daña al tocar: explota (en una superficie o en un
		-- enemigo) y los efectos van a todos los enemigos del radio con línea
		-- de visión desde la explosión. Si se pasa del alcance en el aire, no
		-- explota.
		Balistica = { Municion = 1, MovilEnTension = true, Explosion = { Radio = 6 } },
		Especial = "Disparo",
		Efectos = {
			{ Tipo = "Danio", Escuela = "Fisico", Base = 22, Escala = "Ataque", Factor = 1.1, Elemento = "Fuego" },
			{
				Tipo = "DanioTiempo",
				Escuela = "Magico",
				Base = 4,
				Escala = "Ataque",
				Factor = 0.25,
				Duracion = 4,
				Intervalo = 1,
				Elemento = "Fuego",
			},
		},
	},
	{
		Numero = 10,
		Ref = "ARCHER_010",
		Id = "TrampaRedRaiz",
		Nombre = "Trampa de Red Raíz (Control)",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "Coloca una trampa oculta que inmoviliza al primer enemigo durante 4 s.",
		CostoMana = 25,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		Especial = "TrampaRedRaiz",
		Efectos = {},
	},
	{
		Numero = 11,
		Ref = "ARCHER_011",
		Id = "FlechaHieloCongelante",
		Nombre = "Flecha de Hielo Congelante",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "Congela los pies del enemigo durante 3 s.",
		CostoMana = 25,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 55,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		ObjetivoOpcional = true,
		RequiereArma = ARCOS,
		Balistica = { Municion = 1, MovilEnTension = true },
		Especial = "Disparo",
		-- Congelar = Inmovilizar del motor (no aturde: puede atacar y castear),
		-- con la regla de jefes de siempre.
		Efectos = {
			{ Tipo = "Danio", Escuela = "Fisico", Base = 10, Escala = "Ataque", Factor = 0.7, Elemento = "Hielo" },
			{ Tipo = "Inmovilizar", Duracion = 3 },
		},
	},
	{
		Numero = 12,
		Ref = "ARCHER_012",
		Id = "DisparoMultitudinario",
		Nombre = "Disparo Multitudinario (Ráfaga)",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "Dispara cinco flechas consecutivas sobre un único objetivo.",
		CostoMana = 30,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 55,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		RequiereArma = ARCOS,
		Balistica = { Municion = 5, Rafaga = { Cantidad = 5, Intervalo = 0.2 }, MovilEnTension = true },
		Especial = "Disparo",
		Efectos = { danio(9, 0.65) },
	},
	{
		Numero = 13,
		Ref = "ARCHER_013",
		Id = "FlechaVenenoPersistente",
		Nombre = "Flecha de Veneno Persistente",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "Aplica una toxina que inflige daño periódico durante 8 s.",
		CostoMana = 25,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 55,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		ObjetivoOpcional = true,
		RequiereArma = ARCOS,
		Balistica = { Municion = 1, MovilEnTension = true },
		Especial = "Disparo",
		Efectos = {
			danio(6, 0.4),
			{
				Tipo = "DanioTiempo",
				Escuela = "Fisico",
				Base = 5,
				Escala = "Ataque",
				Factor = 0.3,
				Duracion = 8,
				Intervalo = 1,
				Veneno = "ToxinaArquero",
				MaxStacks = 2,
				Elemento = "Veneno",
			},
		},
	},
	{
		Numero = 14,
		Ref = "ARCHER_014",
		Id = "SaltoPendulo",
		Nombre = "Salto de Péndulo (Gancho de Distancia)",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "Dispara un gancho a una superficie válida y te propulsa a una posición segura.",
		CostoMana = 25,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 35,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		UsaApunte = true,
		Especial = "SaltoPendulo",
		Efectos = {},
	},
	{
		Numero = 15,
		Ref = "ARCHER_015",
		Id = "OjoHalcon",
		Nombre = "Ojo de Halcón (Buff de Precisión)",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "+35 puntos porcentuales de crítico durante 10 s (con el tope de crítico).",
		CostoMana = 20,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Efectos = { { Tipo = "Bono", Stat = "Critico", Puntos = 35, Duracion = 10 } },
	},
	{
		Numero = 16,
		Ref = "ARCHER_016",
		Id = "FlechaSilenciadora",
		Nombre = "Flecha Silenciadora",
		Calidad = "Rara",
		Categoria = 2,
		Descripcion = "Interrumpe el casteo enemigo y aplica Silence durante 3 s.",
		CostoMana = 25,
		Cooldown = 120,
		RecargaExacta = true,
		Rango = 55,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		ObjetivoOpcional = true,
		RequiereArma = ARCOS,
		Balistica = { Municion = 1, MovilEnTension = true },
		Especial = "Disparo",
		Efectos = {
			danio(6, 0.4),
			{ Tipo = "Interrumpir" },
			{ Tipo = "Silenciar", Duracion = 3, Disipacion = { Nivel = 3, Disipable = true } },
		},
	},

	-- CATEGORÍA III — LLUVIAS DE FLECHAS Y PERFORACIÓN MASIVA (600 s exactos)
	-- Conserva el id de la habilidad vieja (talentos ArcoAlto y LluviaCerrada).
	{
		Numero = 17,
		Ref = "ARCHER_017",
		Id = "LluviaFlechas",
		Nombre = "LLUVIA DE FLECHAS (Bombardeo AoE)",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "Lanza una salva de flechas sobre una zona designada durante 6 s.",
		CostoMana = 40,
		Cooldown = 600,
		RecargaExacta = true,
		Rango = 60,
		Radio = 12,
		TiempoCasteo = 0,
		Objetivo = "AreaEnemigos",
		Centro = "Objetivo",
		RequiereArma = ARCOS,
		MismaInstancia = true,
		UsaApunte = true,
		-- Zona lógica de 6 s (ZonasCombate): un pulso por segundo, como mucho
		-- 6 golpes a cada enemigo; cobra 6 flechas por activación (no por
		-- flecha visual). Las flechas que caen son solo visuales.
		Zona = { Duracion = 6, Intervalo = 1, MaxImpactos = 6, Municion = 6 },
		Especial = "LluviaFlechas",
		Efectos = { danio(9, 0.45) },
	},
	{
		Numero = 18,
		Ref = "ARCHER_018",
		Id = "DisparoPerforanteSupremo",
		Nombre = "Disparo Perforante Supremo (Railgun de Flecha)",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "Disparo cargado titánico que atraviesa enemigos y obstáculos elegibles en línea recta.",
		CostoMana = 45,
		Cooldown = 600,
		RecargaExacta = true,
		Rango = 90,
		TiempoCasteo = 1.2,
		Objetivo = "Enemigo",
		ObjetivoOpcional = true,
		RequiereArma = ARCOS,
		-- Línea recta (sin gravedad), el doble de rápida, atraviesa hasta 9
		-- enemigos distintos y solo las piezas marcadas `AtravesablePorFlechas`
		-- (nunca paredes, puertas ni límites sin marca). 1,2 s de preparación
		-- quieto (el casteo del motor: moverse lo cancela).
		Balistica = {
			Municion = 1,
			Penetracion = 8,
			FactorVelocidad = 2,
			FactorGravedad = 0,
			MovilEnTension = false,
			Atravesar = true,
		},
		Especial = "Disparo",
		Efectos = { danio(40, 2.2) },
	},
	{
		Numero = 19,
		Ref = "ARCHER_019",
		Id = "FlechaElectricaCadena",
		Nombre = "Flecha Eléctrica en Cadena",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "Salta entre hasta cinco enemigos diferentes y aplica un aturdimiento breve.",
		CostoMana = 40,
		Cooldown = 600,
		RecargaExacta = true,
		Rango = 55,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		ObjetivoOpcional = true,
		RequiereArma = ARCOS,
		-- Primer golpe: la flecha. Después salta a otros enemigos (5 en total,
		-- 12 studs entre uno y otro, con línea de visión, misma instancia).
		Balistica = { Municion = 1, MovilEnTension = true, Cadena = { Total = 5, Radio = 12 } },
		Especial = "Disparo",
		Efectos = {
			{ Tipo = "Danio", Escuela = "Magico", Base = 18, Escala = "Ataque", Factor = 0.9, Elemento = "Electrico" },
			{ Tipo = "Aturdir", Duracion = 0.75 },
		},
	},
	{
		Numero = 20,
		Ref = "ARCHER_020",
		Id = "MuroEstacas",
		Nombre = "Muro de Estacas Defensivas",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "Coloca una barricada temporal que frena las cargas de enemigos cuerpo a cuerpo.",
		CostoMana = 40,
		Cooldown = 600,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		Especial = "MuroEstacas",
		Efectos = {},
	},
	{
		Numero = 21,
		Ref = "ARCHER_021",
		Id = "ConcentracionZen",
		Nombre = "Concentración Zen (Buff Defensivo/Ofensivo)",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "Durante 4 s: inmóvil, inmune al empuje y con la velocidad de disparo duplicada.",
		CostoMana = 35,
		Cooldown = 600,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Especial = "ConcentracionZen",
		Efectos = {},
	},
	{
		Numero = 22,
		Ref = "ARCHER_022",
		Id = "FlechaSombraPerseguidora",
		Nombre = "Flecha de Sombra Perseguidora",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "Una flecha espectral que sigue a un enemigo en movimiento.",
		CostoMana = 40,
		Cooldown = 600,
		RecargaExacta = true,
		Rango = 70,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		RequiereArma = ARCOS,
		Balistica = { Municion = 1, Guiado = { Giro = 240, Adquisicion = 30 }, MovilEnTension = true },
		Especial = "Disparo",
		Efectos = { danio(30, 1.6) },
	},
	{
		Numero = 23,
		Ref = "ARCHER_023",
		Id = "BalizaMarcaje",
		Nombre = "Baliza de Marcaje (Debuff de Grupo)",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "Marca a un jefe 12 s: los miembros de tu grupo le hacen +15 % de daño.",
		CostoMana = 35,
		Cooldown = 600,
		RecargaExacta = true,
		Rango = 60,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		RequiereArma = ARCOS,
		-- Solo a un jefe (se valida antes de cobrar). Al impactar: marca 12 s;
		-- el grupo del Arquero le hace +15 %. Una marca por jefe, no suman.
		Balistica = { Municion = 1, MovilEnTension = true, SoloJefes = true, Marca = { Duracion = 12, Bono = 0.15 } },
		Especial = "Disparo",
		Efectos = {},
	},
	{
		Numero = 24,
		Ref = "ARCHER_024",
		Id = "DisparoDesarme",
		Nombre = "Disparo de Desarme",
		Calidad = "Epica",
		Categoria = 3,
		Descripcion = "Impide usar temporalmente arma o escudo durante 3 s.",
		CostoMana = 35,
		Cooldown = 600,
		RecargaExacta = true,
		Rango = 55,
		TiempoCasteo = 0,
		Objetivo = "Enemigo",
		RequiereArma = ARCOS,
		Balistica = { Municion = 1, MovilEnTension = true },
		Especial = "Disparo",
		-- Estado de desarme del motor (3 s): solo si la flecha pega.
		Efectos = { danio(12, 0.8), { Tipo = "Desarmar", Duracion = 3 } },
	},

	-- CATEGORÍA IV — ULTIS BALÍSTICAS SUPREMAS (1200 s exactos)
	{
		Numero = 25,
		Ref = "ARCHER_025",
		Id = "GranBombardeo",
		Nombre = "EL GRAN BOMBARDEO BALÍSTICO (Tormenta Definitiva)",
		Calidad = "Legendaria",
		Categoria = 4,
		Descripcion = "Durante 20 s dispara salvas de flechas de energía sobre una zona enorme del encuentro.",
		CostoMana = 60,
		Cooldown = 1200,
		RecargaExacta = true,
		Rango = 80,
		Radio = 30,
		TiempoCasteo = 0,
		Objetivo = "AreaEnemigos",
		Centro = "Objetivo",
		RequiereArma = ARCOS,
		MismaInstancia = true,
		UsaApunte = true,
		-- Zona lógica de 20 s (ZonasCombate): una oleada cada 2 s, como mucho
		-- 25 enemigos por oleada y 10 golpes a cada uno; línea de visión y
		-- franja de altura en cada oleada. Costo por activación: 20 flechas
		-- (provisional). Ninguna flecha física: el cliente dibuja las oleadas.
		Zona = { Duracion = 20, Intervalo = 2, MaxImpactos = 10, Municion = 20, MaxObjetivos = 25 },
		Especial = "GranBombardeo",
		Efectos = { { Tipo = "Danio", Escuela = "Magico", Base = 20, Escala = "Ataque", Factor = 0.8 } },
	},
	{
		Numero = 26,
		Ref = "ARCHER_026",
		Id = "FlechaJuicioCelestial",
		Nombre = "FLECHA DEL JUICIO CELESTIAL (Ejecución a Distancia)",
		Calidad = "Legendaria",
		Categoria = 4,
		Descripcion = "Una flecha colosal de luz: daño catastrófico; puede ejecutar élites debilitados.",
		CostoMana = 60,
		Cooldown = 1200,
		RecargaExacta = true,
		Rango = 100,
		TiempoCasteo = 1.5,
		Objetivo = "Enemigo",
		RequiereArma = ARCOS,
		-- Flecha real (1,5 s de casteo quieto; moverse lo cancela). Daño por el
		-- motor; además, al impactar, ejecuta a un ÉLITE con 10 % de vida o
		-- menos (umbral provisional: el documento no lo fija). Nunca jefes,
		-- Raid Bosses ni jugadores.
		Balistica = {
			Municion = 1,
			FactorVelocidad = 1.5,
			FactorGravedad = 0.3,
			MovilEnTension = false,
			Ejecucion = { Rango = "Elite", Umbral = 0.10 },
		},
		Especial = "Disparo",
		Efectos = { { Tipo = "Danio", Escuela = "Magico", Base = 80, Escala = "Ataque", Factor = 3 } },
	},
	{
		Numero = 27,
		Ref = "ARCHER_027",
		Id = "DominioDistancia",
		Nombre = "DOMINIO DE LA DISTANCIA ABSOLUTA (Inmunidad Cuerpo a Cuerpo)",
		Calidad = "Legendaria",
		Categoria = 4,
		Descripcion = "Durante 12 s un campo repele a los enemigos cuerpo a cuerpo que intentan acercarse.",
		CostoMana = 55,
		Cooldown = 1200,
		RecargaExacta = true,
		Rango = 0,
		Radio = 8,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Especial = "DominioDistancia",
		Efectos = {},
	},
	{
		Numero = 28,
		Ref = "ARCHER_028",
		Id = "RafagaMilSoles",
		Nombre = "Ráfaga de Mil Soles (Daño Elemental Masivo)",
		Calidad = "Legendaria",
		Categoria = 4,
		Descripcion = "Abanico masivo de fuego, hielo y electricidad: quema, congela y electrocuta.",
		CostoMana = 60,
		Cooldown = 1200,
		RecargaExacta = true,
		Rango = 0,
		Radio = 25,
		Cono = 50,
		TiempoCasteo = 0,
		Objetivo = "AreaEnemigos",
		Centro = "Propio",
		RequiereArma = ARCOS,
		MismaInstancia = true,
		-- `Cono` es el MEDIO ángulo (convención del motor): 50° a cada lado del
		-- frente. La mecánica propia elige a quién: cono, línea de visión,
		-- franja de altura, instancia; una vez por enemigo.
		ResuelveEspecial = true,
		Especial = "RafagaMilSoles",
		-- Tres componentes, cada uno con su resistencia e inmunidad propias.
		-- Duraciones y magnitudes: provisionales (el documento no las fija).
		Efectos = {
			{ Tipo = "Danio", Escuela = "Magico", Base = 30, Escala = "Ataque", Factor = 1.2, Elemento = "Fuego" },
			{
				Tipo = "DanioTiempo",
				Escuela = "Magico",
				Base = 6,
				Escala = "Ataque",
				Factor = 0.3,
				Duracion = 5,
				Intervalo = 1,
				Elemento = "Fuego",
			},
			{ Tipo = "Danio", Escuela = "Magico", Base = 25, Escala = "Ataque", Factor = 1, Elemento = "Hielo" },
			{ Tipo = "Inmovilizar", Duracion = 2, Elemento = "Hielo" },
			{ Tipo = "Danio", Escuela = "Magico", Base = 25, Escala = "Ataque", Factor = 1, Elemento = "Electrico" },
			{ Tipo = "Aturdir", Duracion = 0.75, Elemento = "Electrico" },
		},
	},
	{
		Numero = 29,
		Ref = "ARCHER_029",
		Id = "OjoCazaDioses",
		Nombre = "El Ojo del Caza-Dioses (Precisión Absoluta)",
		Calidad = "Legendaria",
		Categoria = 4,
		Descripcion = "Durante 15 s tus disparos son críticos, guiados e ignoran el 100 % de la armadura.",
		CostoMana = 55,
		Cooldown = 1200,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Especial = "OjoCazaDioses",
		Efectos = {},
	},
	{
		Numero = 30,
		Ref = "ARCHER_030",
		Id = "LegadoBosqueEterno",
		Nombre = "El Legado del Bosque Eterno (Resurgimiento y Evasión)",
		Calidad = "Legendaria",
		Categoria = 4,
		Descripcion = "Si recibís daño letal mientras dura: te desplazás ~30 studs, recuperás el 100 % de la vida y quedás invisible 5 s.",
		CostoMana = 50,
		Cooldown = 1200,
		RecargaExacta = true,
		Rango = 0,
		TiempoCasteo = 0,
		Objetivo = "Propio",
		RompeSigilo = false,
		Especial = "LegadoBosque",
		Efectos = {},
	},
}

-- Las que todavía no tienen su mecánica: el servidor las rechaza con el
-- motivo antes de cobrar. Una regla estática compara esta lista con la tabla
-- de estado de docs/arquero.md.
local PENDIENTES: { [string]: string } = {}

for _, h in Habilidades do
	local hito = PENDIENTES[h.Id]
	if hito then
		h.Deshabilitada = `Todavía no está implementada (llega en el {hito}).`
	end
end

return {
	Habilidades = Habilidades,
	Pendientes = PENDIENTES,
	Balance = Balance,
	Arcos = ARCOS,
	Categorias = {
		{ Nombre = "I · Disparos rápidos y movilidad", Recarga = "2-3 s" },
		{ Nombre = "II · Flechas elementales y trampas", Recarga = "2 min" },
		{ Nombre = "III · Lluvias y perforación", Recarga = "10 min" },
		{ Nombre = "IV · Ultis balísticas", Recarga = "20 min" },
	},
}
