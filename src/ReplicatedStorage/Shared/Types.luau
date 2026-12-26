--!strict
-- Types: tipos compartidos entre cliente y servidor.
-- Todo lo que cruza la red o se guarda en el perfil se define acá, así ambos lados coinciden.

export type Rareza = "Comun" | "Raro" | "Epico" | "Mistico" | "Unico"

export type Clase =
	"SinClase"
	| "Tanque"
	| "Guerrero"
	| "Mago" -- legado: los perfiles viejos; la migración v7→v8 lo pasa a Archimago
	| "Archimago"
	| "Arquero"
	| "Asesino"
	| "Healer"
	| "Druida"
	| "Buffer" -- legado: la migración v8→v9 lo pasa a Profeta
	| "Profeta"
	| "Chatarrero"
	| "Summoner"
	| "BardoBufon"
	| "MagoElemental"
	| "Paladin"
	| "Geometra"

export type SkinEstructura = "Ninguna" | "Gotica" | "Hielo" | "Jade"

-- Ranuras de equipo (desde el 25/12: 6 de armadura y 9 de joyería; antes había
-- Accesorio1/2, que pasaron a Anillo1/2). Orden y grupos: RanurasEquipo.
export type SlotEquipo =
	"Casco"
	| "Pechera"
	| "Pantalon"
	| "Cinturon"
	| "Botas"
	| "Guantes"
	| "Anillo1"
	| "Anillo2"
	| "Anillo3"
	| "Anillo4"
	| "Aro1"
	| "Aro2"
	| "Collar"
	| "Brazalete1"
	| "Brazalete2"
	| "ArmaPrincipal"
	| "ArmaSecundaria"
	| "Herramienta"

export type Profesion =
	"Herreria"
	| "Alquimia"
	| "Sastreria"
	| "Cocina"
	| "Joyeria"
	| "Mineria"
	| "Herboristeria"
	| "Pesca"

export type ProgresoProfesion = { Nivel: number, Xp: number }

-- Metadatos de un ítem único (durabilidad, encantamientos, stats rolleados...).
-- Solo valores JSON simples: nada de Instances, Vector3 o Color3.
export type ItemMeta = { [string]: string | number | boolean }

-- Una instancia concreta de un ítem en el inventario o equipada.
export type ItemInstancia = {
	Uid: string, -- identificador único de esta copia (GUID)
	ItemId: string, -- referencia al ItemCatalog
	Cantidad: number,
	Rareza: Rareza, -- la rareza vive en el ítem, no en el jugador
	Meta: ItemMeta?,
}

export type Estadisticas = {
	VidaActual: number,
	ManaActual: number,
	Fuerza: number,
	Agilidad: number,
	Inteligencia: number,
}

export type Inventario = {
	MaxSlots: number,
	-- Las ranuras se indexan con texto ("1".."MaxSlots") para que no haya
	-- huecos de array: JSON corta un array en el primer nil.
	Slots: { [string]: ItemInstancia },
}

-- Bóveda global: pestañas "1".."8", cada una con ranuras "1".."30".
export type PestanaVault = { Nombre: string, Icono: string, Slots: { [string]: ItemInstancia } }
export type Vault = { Compradas: number, Pestanas: { [string]: PestanaVault } }

export type Equipamiento = {
	Casco: ItemInstancia?,
	Pechera: ItemInstancia?,
	Pantalon: ItemInstancia?,
	Cinturon: ItemInstancia?,
	Botas: ItemInstancia?,
	Guantes: ItemInstancia?,
	Anillo1: ItemInstancia?,
	Anillo2: ItemInstancia?,
	Anillo3: ItemInstancia?,
	Anillo4: ItemInstancia?,
	Aro1: ItemInstancia?,
	Aro2: ItemInstancia?,
	Collar: ItemInstancia?,
	Brazalete1: ItemInstancia?,
	Brazalete2: ItemInstancia?,
	ArmaPrincipal: ItemInstancia?,
	ArmaSecundaria: ItemInstancia?,
	Herramienta: ItemInstancia?, -- pico, hoz... (no suma stats de combate)
}

export type ProgresoMision = {
	AceptadaEn: number, -- os.time() al aceptarla
	Objetivos: { [string]: number }, -- objetivoId -> progreso actual
}

-- Las tres facciones (datos v6; hasta la v5 la neutral tenía otro nombre, ver
-- MigracionesDatos).
-- Un solo tipo para jugadores y NPC: Neutral no se puede atacar y se ve
-- blanco; Rojo y Azul pelean entre sí en zonas PvP y en la Guerra de
-- Arquitectos. No confundir con `Teams.Neutral` (el equipo de Roblox de esta
-- facción), `Player.Neutral` ni `SpawnLocation.Neutral` (propiedades de Roblox).
export type Faccion = "Neutral" | "Rojo" | "Azul"
export type Genero = "Avatar" | "Masculino" | "Femenino"
export type CanalVoz = "Proximidad" | "Grupo" | "Hermandad" | "Zona"

export type Ajustes = {
	Genero: Genero, -- "Avatar" = tal cual el avatar de Roblox del jugador
	ChatPosicion: "Izquierda" | "Derecha",
	ChatTamano: "Chico" | "Normal" | "Grande",
	ChatVisible: boolean,
	CanalVoz: CanalVoz?, -- sin valor = "Proximidad"
	-- Ventana de chat propia: posición y tamaño en fracción de la pantalla.
	ChatX: number?,
	ChatY: number?,
	ChatAncho: number?,
	ChatAlto: number?,
	-- Fase 7: interfaz.
	Zurdo: boolean?, -- espeja el HUD
	EscalaUI: number?, -- 0.75 a 1.3 (sin valor = 1)
	TextosCombate: boolean?, -- números flotantes (sin valor = sí)
	Minimapa: boolean?, -- sin valor = sí
	IgnorarGuerra: boolean?, -- no participa ni ve la Guerra de Arquitectos
	-- Gestor de ventanas (20/12): posición y tamaño de cada ventana,
	-- normalizados, por tipo de pantalla ("Escritorio" | "Movil") y por id
	-- estable de ventana. Opcional: sin valor, todas en su lugar de siempre.
	Ventanas: { [string]: { [string]: VentanaGuardada } }?,
}

-- Ver ReplicatedStorage/Modules/ReglasVentanas (X, Y: centro; W, H: tamaño;
-- todo como fracción del área útil).
export type VentanaGuardada = { X: number, Y: number, W: number, H: number, Max: boolean? }

-- v5: diario de operaciones de subasta en curso. Se escribe en el mismo
-- instante en que sale el ítem o el oro del perfil, así un guardado nunca deja
-- el perfil "sin el ítem" y sin rastro de adónde fue. Al entrar se reconcilia
-- contra la subasta (DataStore) y se cierra o se devuelve.
export type PendienteSubasta = { Item: ItemInstancia, Deposito: number, Creado: number }
-- `Puja = true` distingue una puja de una compra a precio fijo. Importa en la
-- reconciliación: una puja que entró deja la publicación **Activa** (no
-- "Vendida"), así que sin esta marca se la confundía con una compra que no se
-- concretó y se devolvía el oro de una puja que seguía siendo la más alta.
export type PendienteCompra = { Precio: number, Creado: number, Puja: boolean? }
-- Diario del banco de hermandad (opcional: perfiles viejos no lo tienen).
export type PendienteBanco = {
	Gid: string,
	Tipo: "DepositoItem" | "RetiroItem" | "DepositoOro" | "RetiroOro",
	Item: ItemInstancia?, -- DepositoItem: lo que salió de la mochila
	Oro: number?,
	Creado: number,
}
export type Pendientes = {
	Subastas: { [string]: PendienteSubasta },
	Compras: { [string]: PendienteCompra },
	Banco: { [string]: PendienteBanco }?,
}

export type DatosJugador = {
	Version: number,
	Nivel: number,
	Experiencia: number,
	Clase: Clase,
	Raza: string?, -- RazasConfig (Humano por defecto)
	Stencils: { string }?, -- libros de stencils desbloqueados (StencilsConfig)
	RazaCambio: number?, -- os.time() del último cambio de raza
	Faccion: Faccion,
	Estadisticas: Estadisticas,
	Oro: number,
	-- Moneda premium comprada con Robux. Solo la modifica MonetizationManager
	-- desde ProcessReceipt o un gasto validado por el servidor.
	MonedasPremium: number,
	Inventario: Inventario,
	Equipamiento: Equipamiento,
	MisionesActivas: { [string]: ProgresoMision },
	MisionesCompletadas: { [string]: number }, -- questId -> os.time() de entrega
	-- Últimos PurchaseId procesados (idempotencia de DevProducts). Lista acotada.
	RecibosProcesados: { string },
	-- Últimos Id de mensajes del buzón ya entregados (evita pagar dos veces).
	MensajesProcesados: { string },
	-- v2: Guerra de Arquitectos y cosméticos
	PuntosHonor: number,
	Titulos: { string },
	TituloEquipado: string?,
	TituloPersonalizado: string?, -- pase "Título Personalizado" (texto ya filtrado)
	-- Fase 6.2 (opcionales: perfiles viejos no los tienen)
	BoosterXpHasta: number?, -- os.time() hasta cuando dura el 2× de experiencia
	Fichas: { [string]: number }?, -- "Reroll", "Bando"
	PackInicio: boolean?, -- ya compró el Pack de Inicio
	-- Regalos de clase ya entregados (15/12, opcional): el Escudo de Roble del
	-- Paladín se da una sola vez por cuenta, aunque cambie de clase.
	RegalosClase: { [string]: boolean }?,
	-- Fase 6.3 (opcionales)
	PaseBatalla: { Temporada: string, Xp: number, Gratis: { [string]: boolean }, Premium: { [string]: boolean } }?,
	Mascotas: { string }?, -- mascotas obtenidas
	MascotaEquipada: string?,
	Apariencias: { string }?, -- apariencias (transmog) obtenidas
	-- NPC Cosméticos: cuántas veces deshizo (el precio sube con cada uno) y
	-- qué tenía puesto antes en cada slot, para poder volver atrás.
	CosmeticosDeshechos: number?,
	CosmeticosAnterior: { [string]: { Pers: string?, Transmog: string? } }?,
	Transmog: { [string]: string }?, -- slot de equipo -> apariencia que se muestra
	-- Chatarrero: ids de las habilidades equipadas en sus barras (hasta 16) y
	-- recargas largas en curso (id -> hora del servidor en que quedan listas).
	Barras: { string }?, -- legado: una sola lista para todas las clases; ver BarrasPorClase
	-- Las habilidades equipadas en las barras, por clase. Campo opcional: no
	-- hace falta subir la versión del esquema.
	BarrasPorClase: { [string]: { string } }?,
	-- Barras expandibles (13/12): en qué fila (1-6) y botón (1-16) se ve cada
	-- tarjeta, por clase. Solo presentación: no equipa ni autoriza nada (eso
	-- es BarrasPorClase). Campo opcional, sin subir la versión del esquema.
	-- Se valida con BarrasVisuales.Sanear al leerlo.
	BarrasVisualesPorClase: {
		[string]: {
			Version: number,
			Visibles: number,
			Barras: { [string]: { [string]: string } },
		},
	}?,
	CooldownsLargos: { [string]: number }?,
	CodigosCanjeados: { [string]: number }?, -- código -> os.time()
	Vault: Vault?, -- bóveda global (se crea al usarla por primera vez)
	-- Mejoras temporales de consumibles y NPCs: categoría -> definición de
	-- ConsumiblesConfig, vencimiento (os.time()) y si salió el efecto malo.
	Buffs: { [string]: { Id: string, Hasta: number, Malo: boolean? } }?,
	-- Compras de ofertas rotativas de NPC: arquetipo -> ciclo y cantidad por ítem.
	-- Últimas compras al NPC personalizador, por id de pedido: un reintento del
	-- mismo pedido devuelve el mismo resultado sin cobrar ni entregar de nuevo.
	ComprasPersonalizador: { [string]: { Uid: string, ItemId: string, Precio: number, Firma: string, T: number } }?,
	-- Exploración: piedras de teletransporte activadas y puntos de interés
	-- descubiertos (claves de ExploracionConfig).
	-- Establo: monturas compradas, alquiler en curso y entrenamiento (% extra).
	-- Progresión social: descanso del Tabernero, reputación por bando y
	-- misiones diarias tomadas hoy.
	-- Barbero: estilo del personaje (claves de AparienciaConfig.Barbero).
	Apariencia: { Piel: string?, Peinado: string?, Marca: string? }?,
	Descanso: number?,
	Reputacion: { [string]: number }?,
	ReputacionHoy: { Dia: number, Puntos: number }?,
	Diarias: { Dia: number, Tomadas: { string } }?,
	-- Contratos semanales tomados esta semana, y lo que ya contó cada contrato
	-- de PvP hoy (con la última víctima, para que no se arreglen entre dos).
	Semanales: { Semana: number, Tomadas: { string } }?,
	PvpHoy: { Dia: number, Cuenta: { [string]: number }, Ultima: { [string]: number } }?,
	MonturasCompradas: { string }?,
	MonturaAlquiler: { Id: string, Hasta: number }?,
	MonturaVelocidad: number?,
	-- Talentos: rangos puestos por talento y cuántas veces los reseteó (el
	-- reseteo se encarece, ver TalentosConfig).
	Talentos: { [string]: number }?,
	TalentosResets: number?,
	Waypoints: { string }?,
	-- Arenas clasificatorias: rating y récord por modo ("1v1", "2v2", "3v3")
	-- y honor ya cobrado hoy (tope diario).
	-- Parcelas del jugador (copia; la verdad está en el DataStore global).
	Parcelas: { string }?,
	-- Juegos del Crupier: récord y partidas jugadas por juego.
	Juegos: { [string]: { Mejor: number, Partidas: number } }?,
	Pvp: {
		Modos: { [string]: { Rating: number, Ganadas: number, Perdidas: number, Racha: number, Mejor: number } }?,
		Dia: number?,
		HonorHoy: number?,
	}?,
	Interes: { string }?,
	ComprasRotativas: { [string]: { Ciclo: number, Items: { [string]: number } } }?,
	-- Summoner: la skin elegida por arquetipo (opcional; sin DataStore nuevo).
	-- Se valida al leer (SummonerConfig.SkinDe): lo inválido vuelve al default.
	SummonerSkins: { [string]: string }?,
	-- Mago Elemental: elemento consagrado ("FIRE"…"POISON", nil = ninguno) y
	-- generación (crece con cada consagración). Opcional, sin subir la versión
	-- del esquema (como SummonerSkins): un perfil sin el campo es «sin
	-- consagración». Se sanea al leer (ReglasElementales.Sanear) y solo lo
	-- escribe TemplosElementales al confirmar en un altar. No se toca al
	-- cambiar de clase: vuelve a valer si el jugador vuelve a la clase.
	-- Las barras de cada elemento se guardan aparte en BarrasVisualesPorClase
	-- con la clave "MagoElemental/<ELEMENTO>".
	MagoElemental: { Elemento: string?, Generacion: number }?,
	SkinsEstructura: { SkinEstructura }, -- desbloqueadas
	SkinEstructuraEquipada: SkinEstructura,
	-- v3: profesiones y economía
	Profesiones: { [string]: ProgresoProfesion },
	KitInicialEntregado: boolean,
	-- v4: bando y ajustes del jugador
	Ajustes: Ajustes,
	-- v5: diario de subastas, ids de mensajes de subasta ya entregados (con su
	-- os.time(), se podan a los 30 días) y contador de guardados.
	Pendientes: Pendientes,
	MensajesSubasta: { [string]: number },
	SecuenciaGuardado: number,
}

-- Secciones del perfil que se sincronizan al cliente.
export type SeccionDatos =
	"Nivel"
	| "Oro"
	| "MonedasPremium"
	| "Estadisticas"
	| "Inventario"
	| "Equipamiento"
	| "Misiones"
	| "Honor"
	| "Cosmeticos"
	| "Clase"
	| "Raza"
	| "Stencils"
	| "Profesiones"
	| "Faccion"
	| "Ajustes"
	| "Exploracion"
	| "Social"
	| "Vault"
	| "Pvp"
	| "Juegos"
	| "Parcelas"
	| "Talentos"

-- Respuesta estándar de todas las RemoteFunctions.
export type CodigoError =
	"TIMEOUT"
	| "RATE_LIMITED"
	| "INVALID_ARGS"
	| "NOT_FOUND"
	| "NOT_ALLOWED"
	| "INSUFFICIENT_FUNDS"
	| "INVENTORY_FULL"
	| "DATA_NOT_LOADED"
	| "INTERNAL_ERROR"

export type Respuesta = {
	Success: boolean,
	ErrorCode: CodigoError?,
	Data: any,
}

return nil
