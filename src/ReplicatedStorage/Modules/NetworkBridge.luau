--!strict
-- NetworkBridge: única puerta de entrada/salida de red del juego.
--
-- * El servidor crea todos los remotes (el cliente nunca los crea).
-- * Cada petición del cliente pasa por rate limiting por jugador y por remote.
-- * Las RemoteFunctions devuelven siempre una Respuesta { Success, ErrorCode, Data }
--   y cortan a los 5 segundos con ErrorCode = "TIMEOUT".
-- * Guard trae validadores para tratar todo argumento del cliente como hostil.
--
-- Uso en servidor:
--   NetworkBridge.Server.Init()
--   NetworkBridge.Server.OnEvent("UsarItem", function(player, slot) ... end)
--   NetworkBridge.Server.OnInvoke("SolicitarDatos", function(player) return NetworkBridge.Ok(datos) end)
-- Uso en cliente:
--   NetworkBridge.Client.Fire("UsarItem", 3)
--   local respuesta = NetworkBridge.Client.Invoke("SolicitarDatos")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Types = require(script.Parent.Parent.Shared.Types)
local GameConfig = require(script.Parent.Parent.Configs.GameConfig)

type Respuesta = Types.Respuesta
type CodigoError = Types.CodigoError

type TipoRemote = "Event" | "Function"
type Definicion = {
	Tipo: TipoRemote,
	Critico: boolean, -- críticos: 10 req/s; normales: límite más bajo
	SoloServidorACliente: boolean?, -- el cliente nunca debería dispararlo
	Timeout: number?, -- RemoteFunctions lentas (DataStore): segundos; por defecto GameConfig.Red.TimeoutInvoke
}

-- Registro central de remotes. Agregar acá cada remote nuevo de las próximas fases.
local DEFINICIONES: { [string]: Definicion } = {
	-- Servidor -> cliente
	DatosIniciales = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (snapshot completo)
	DataSync = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (seccion, valor)
	Notificacion = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (texto, tipo)
	TeleportEstado = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (estado, nombreZona, mensaje?)
	GuerraEstado = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (snapshot de la partida)
	GuerraCarga = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (recursos que lleva el jugador)
	-- Cliente -> servidor
	SolicitarDatos = { Tipo = "Function", Critico = false },
	-- Fase 4: inventario
	MoverItem = { Tipo = "Event", Critico = true }, -- (desde, hacia)
	UsarItem = { Tipo = "Event", Critico = true }, -- (ranura)
	DividirPila = { Tipo = "Event", Critico = true }, -- (desde, cantidad)
	DestruirItem = { Tipo = "Function", Critico = false }, -- (ranura)
	-- Fase 4: crafteo y recolección
	CraftearIniciar = { Tipo = "Function", Critico = false }, -- (recetaId)
	CrafteoAbrir = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (estacion)
	CrafteoEstado = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (estado)
	MinijuegoRecoleccion = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (datos)
	RecoleccionGolpe = { Tipo = "Event", Critico = true }, -- (token, horaServidorVistaPorElCliente)
	-- Fase 5: grupos
	GrupoEstado = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (estado|nil)
	GrupoCaida = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (grupoId, userId, hasta?)
	GrupoInvitacion = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (deUserId, nombre)
	GrupoInvitar = { Tipo = "Function", Critico = false }, -- (userId)
	GrupoResponder = { Tipo = "Function", Critico = false }, -- (deUserId, acepta)
	GrupoSalir = { Tipo = "Function", Critico = false },
	GrupoExpulsar = { Tipo = "Function", Critico = false }, -- (userId)
	GrupoLider = { Tipo = "Function", Critico = false }, -- (userId)
	-- Pruebas: editor de la piedra del castillo
	EditorPiedraAbrir = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- ({Actual, Original})
	EditorPiedraGuardar = { Tipo = "Function", Critico = false, Timeout = 20 }, -- (valores)
	-- Fase 6: tienda, pases y monturas
	TiendaInfo = { Tipo = "Function", Critico = false, Timeout = 15 },
	TiendaComprarPase = { Tipo = "Function", Critico = false }, -- (clave)
	TiendaGuardarTitulo = { Tipo = "Function", Critico = false, Timeout = 15 }, -- (texto)
	MonturaAlternar = { Tipo = "Function", Critico = false }, -- (id)
	TiendaProductos = { Tipo = "Function", Critico = false, Timeout = 15 },
	TiendaComprarProducto = { Tipo = "Function", Critico = false, Timeout = 15 }, -- (clave)
	TiendaUsarReroll = { Tipo = "Function", Critico = false }, -- (ranura)
	TiendaUsarBando = { Tipo = "Function", Critico = false }, -- (bando)
	TiendaCajaAbierta = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (nombre, items)
	PaseInfo = { Tipo = "Function", Critico = false },
	PaseReclamar = { Tipo = "Function", Critico = false }, -- (nivel, via)
	CanjearCodigo = { Tipo = "Function", Critico = false }, -- (texto)
	EquiparSkinCastillo = { Tipo = "Function", Critico = false }, -- (skin)
	EquiparTransmog = { Tipo = "Function", Critico = false }, -- (slot, apariencia|"")
	EquiparMascota = { Tipo = "Function", Critico = false }, -- (mascota|"")
	-- Chatarrero
	-- Barras expandibles: solo presentación (qué tarjeta va en qué fila/botón).
	BarraVisualEditar = { Tipo = "Function", Critico = false }, -- (claseEsperada, accion, a, b, c, d, e, f)
	-- Muerte (Resurrecciones): sin argumentos; el servidor decide todo.
	Reaparecer = { Tipo = "Function", Critico = false }, -- () -> { Ok, Motivo }
	EstadoVida = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- ({ Estado, Vence, Voluntaria, Revivible, Rescate }) solo al dueño
	EspectarLista = { Tipo = "Function", Critico = false }, -- () -> { UserId }
	EspectarObjetivo = { Tipo = "Function", Critico = false }, -- (UserId?) mueve el foco de replicación
	-- Mago Elemental: consagración en el altar de un templo. El servidor
	-- ofrece (tras el ProximityPrompt validado) y el cliente solo confirma o
	-- rechaza esa oferta con su token de un solo uso. No hay remote para
	-- elegir un elemento.
	ConsagracionOferta = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- ({ Token, TempleId, Elemento, Nombre, Hasta } | { Cerrar = true })
	ConsagracionResponder = { Tipo = "Event", Critico = true }, -- (token, aceptar)
	ChatarreroDesmantelar = { Tipo = "Function", Critico = false }, -- (ranura), cerca de tu Yunque Portátil
	ChatarreroOlfato = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (segundos, radio)
	-- Fase 7.4: panel de administración (el servidor valida que seas admin)
	AdminAccion = { Tipo = "Function", Critico = false, Timeout = 20 }, -- (accion, a, b, c)
	AdminInfo = { Tipo = "Function", Critico = false },
	-- Fase 5: mazmorras
	MazmorraEstado = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (estado|nil)
	-- Arenas clasificatorias (NPC-038)
	ArenaEstado = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (estado|nil)
	ArenaSalirCola = { Tipo = "Event", Critico = false }, -- ()
	-- Juegos del Crupier (NPC-036)
	JuegoEstado = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (estado|nil)
	JuegoJugar = { Tipo = "Function", Critico = false, Timeout = 10 }, -- (runa|carta)
	JuegoSalir = { Tipo = "Event", Critico = false }, -- ()
	-- Parcelas (NPC-033)
	ParcelaPanel = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (abrir)
	ParcelaListar = { Tipo = "Function", Critico = false, Timeout = 15 }, -- (barrioId?)
	ParcelaAccion = { Tipo = "Function", Critico = true, Timeout = 20 }, -- (accion, parcelaId, extra?)
	ConstruirPanel = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (abrir)
	ParcelaConstruir = { Tipo = "Function", Critico = true, Timeout = 20 }, -- (parcelaId, accion, datos)
	RazaElegir = { Tipo = "Function", Critico = true, Timeout = 10 }, -- (razaId)
	StencilsMios = { Tipo = "Function", Critico = false, Timeout = 10 }, -- ()
	-- NPC Cosméticos
	CosmeticosAbrir = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (estado)
	CosmeticosEstado = { Tipo = "Function", Critico = false, Timeout = 10 }, -- ()
	CosmeticosAplicar = { Tipo = "Function", Critico = true, Timeout = 15 }, -- (pestaña, slot, datos)
	CosmeticosDeshacer = { Tipo = "Function", Critico = true, Timeout = 15 }, -- (slot)
	CosmeticosCerrar = { Tipo = "Event", Critico = false }, -- ()
	-- Rutas del Navegante (NPC-022)
	RutasPanel = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (abrir)
	RutasEstado = { Tipo = "Function", Critico = false }, -- () -> rutas de esta zona
	RutasSubir = { Tipo = "Function", Critico = true, Timeout = 15 }, -- (rutaId)
	RutasBajar = { Tipo = "Function", Critico = true, Timeout = 15 }, -- (rutaId)
	-- Castillos de hermandad y asedios (NPC-039 Estratega de Asedio)
	AsedioPanel = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (abrir)
	AsedioListar = { Tipo = "Function", Critico = false, Timeout = 20 }, -- () -> castillos
	AsedioDeclarar = { Tipo = "Function", Critico = true, Timeout = 30 }, -- (castilloId)
	-- Talentos (NPC-028 Entrenador de Clase y NPC-004 Borrador de Recuerdos)
	TalentosPanel = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (abrir)
	TalentosEstado = { Tipo = "Function", Critico = false }, -- () -> estado del árbol
	TalentosSubir = { Tipo = "Function", Critico = true, Timeout = 15 }, -- (talentoId)
	TalentosResetear = { Tipo = "Function", Critico = true, Timeout = 15 }, -- (npcId)
	-- Reparación de campo: arreglar lo puesto sin ir hasta el Reparador, caro.
	ForjaCampoCotizar = { Tipo = "Function", Critico = false }, -- () -> {Costo, Piezas, Espera}
	ForjaCampoReparar = { Tipo = "Function", Critico = true, Timeout = 15 }, -- ()
	MazmorraSalir = { Tipo = "Function", Critico = false, Timeout = 15 },
	-- Fase 5: voz
	VozEstado = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- ({Canal, Grupo, Hermandad, Oyentes})
	VozCanal = { Tipo = "Function", Critico = false }, -- (canal)
	-- Fase 5: hermandades (DataStore: timeouts largos)
	HermandadCambio = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- ({Id, Nombre}|nil, queCambio)
	HermandadInvitacion = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (id, nombre, deNombre)
	HermandadCrear = { Tipo = "Function", Critico = false, Timeout = 40 }, -- (nombre)
	HermandadInfo = { Tipo = "Function", Critico = false, Timeout = 20 },
	HermandadInvitar = { Tipo = "Function", Critico = false, Timeout = 20 }, -- (userId)
	HermandadResponder = { Tipo = "Function", Critico = false, Timeout = 30 }, -- (id, acepta)
	HermandadSalir = { Tipo = "Function", Critico = false, Timeout = 30 },
	HermandadDisolver = { Tipo = "Function", Critico = false, Timeout = 40 },
	HermandadExpulsar = { Tipo = "Function", Critico = false, Timeout = 30 }, -- (userId)
	HermandadRango = { Tipo = "Function", Critico = false, Timeout = 30 }, -- (userId, rango)
	HermandadTransferir = { Tipo = "Function", Critico = false, Timeout = 30 }, -- (userId)
	HermandadPermiso = { Tipo = "Function", Critico = false, Timeout = 30 }, -- (rango, permiso, valor)
	HermandadBanco = { Tipo = "Function", Critico = false, Timeout = 20 },
	HermandadDepositarItem = { Tipo = "Function", Critico = false, Timeout = 40 }, -- (ranura, cantidad, pestana)
	HermandadRetirarItem = { Tipo = "Function", Critico = false, Timeout = 40 }, -- (pestana, ranura, uid)
	HermandadDepositarOro = { Tipo = "Function", Critico = false, Timeout = 40 }, -- (cantidad)
	HermandadRetirarOro = { Tipo = "Function", Critico = false, Timeout = 40 }, -- (cantidad)
	-- Fase 5: misiones
	MisionDialogo = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (npcId)
	MisionAceptar = { Tipo = "Function", Critico = false }, -- (misionId)
	MisionEntregar = { Tipo = "Function", Critico = false }, -- (misionId)
	MisionAbandonar = { Tipo = "Function", Critico = false }, -- (misionId)
	-- Bandos y ajustes del jugador
	BandoElegir = { Tipo = "Function", Critico = false }, -- (bando): "Neutral" | "Rojo" | "Azul"
	GuardarAjuste = { Tipo = "Function", Critico = false }, -- (clave, valor)
	-- Gestor de ventanas (20/12): (perfilPantalla, id, {X,Y,W,H,Max?}|nil) o
	-- ("*Restablecer*") para borrar toda la geometría de ventanas.
	GuardarVentana = { Tipo = "Function", Critico = false },
	-- Pruebas: NPCs de oro y materiales (solo con Pruebas.Activas())
	TiendaPruebaAbrir = { Tipo = "Event", Critico = false, SoloServidorACliente = true },
	TiendaPruebaComprar = { Tipo = "Function", Critico = false }, -- (itemId, cantidad)
	-- NPCs por arquetipo (NpcManager)
	NpcAbrir = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (npcId, arquetipo, faccion, datos)
	NpcVentana = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (nombre): abre otra ventana del cliente
	NpcComprar = { Tipo = "Function", Critico = false }, -- (npcId, indiceOferta, cantidad)
	NpcVender = { Tipo = "Function", Critico = false }, -- (npcId, ranura, cantidad)
	NpcServicio = { Tipo = "Function", Critico = false }, -- (npcId, servicioId)
	NpcFabricar = { Tipo = "Function", Critico = false }, -- (npcId): abre las recetas de su estación
	NpcSobreItem = { Tipo = "Function", Critico = false }, -- (npcId, operacion, ranura, extra?): desencantar, reforjar, engarzar
	NpcViajar = { Tipo = "Function", Critico = false, Timeout = 20 }, -- (npcId, zonaId)

	-- Barbero (AparienciaManager)
	BarberoAplicar = { Tipo = "Function", Critico = false, Timeout = 15 }, -- (npcId, piel?, peinado?, marca?)

	-- Progresión social (ProgresionSocialManager)
	EmisarioComprar = { Tipo = "Function", Critico = false }, -- (npcId, indiceOferta)

	-- Exploración: piedras de teletransporte y puntos de interés
	PiedraAbrir = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (piedraId, nombre, destinos)
	PiedraViajar = { Tipo = "Function", Critico = false, Timeout = 20 }, -- (destinoId)

	-- NPC vendedor y personalizador (PersonalizadorManager)
	PersonalizadorAbrir = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (posicionNpc, categoria?)
	PersonalizadorCerrar = { Tipo = "Event", Critico = false }, -- el cliente cerró el probador
	PersonalizadorPresupuesto = { Tipo = "Function", Critico = false }, -- (itemId, personalizacion)
	PersonalizadorComprar = { Tipo = "Function", Critico = false, Timeout = 15 }, -- (itemId, requestId, personalizacion, precioVisto)
	PersonalizadorRetocar = { Tipo = "Function", Critico = false, Timeout = 15 }, -- (uid, requestId, personalizacion, precioVisto)

	-- Bóveda global (VaultManager)
	VaultAbrir = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (pestañas disponibles)
	VaultDepositar = { Tipo = "Function", Critico = false }, -- (ranuraMochila, pestana, cantidad)
	VaultRetirar = { Tipo = "Function", Critico = false }, -- (pestana, ranura, cantidad)
	VaultMover = { Tipo = "Function", Critico = false }, -- (pestanaA, ranuraA, pestanaB, ranuraB | 0 = primera libre)
	VaultExpandir = { Tipo = "Function", Critico = false }, -- compra la próxima pestaña
	VaultPersonalizar = { Tipo = "Function", Critico = false, Timeout = 10 }, -- (pestana, nombre, icono)

	-- Fase 4: Casa de Subastas
	SubastaAbrir = { Tipo = "Event", Critico = false, SoloServidorACliente = true },
	SubastaBuscar = { Tipo = "Function", Critico = false, Timeout = 10 }, -- (texto, rareza, categoria?, precioMaximo?)
	SubastaPublicar = { Tipo = "Function", Critico = false, Timeout = 40 }, -- (uid, precio, tipo?)
	SubastaPujar = { Tipo = "Function", Critico = true, Timeout = 50 }, -- (id, monto)
	SubastaComprar = { Tipo = "Function", Critico = false, Timeout = 50 }, -- (id)
	SubastaCancelar = { Tipo = "Function", Critico = false, Timeout = 20 }, -- (id)
	SubastaMias = { Tipo = "Function", Critico = false, Timeout = 30 },
	-- Fase 4: comercio 1v1
	ComercioSolicitar = { Tipo = "Event", Critico = false }, -- (jugador)
	ComercioResponder = { Tipo = "Event", Critico = false }, -- (jugador, acepta)
	ComercioOfertar = { Tipo = "Event", Critico = false }, -- (uids, oro)
	ComercioBloquear = { Tipo = "Event", Critico = false },
	ComercioConfirmar = { Tipo = "Event", Critico = false },
	ComercioCancelar = { Tipo = "Event", Critico = false },
	ComercioInvitacion = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (jugador)
	ComercioEstado = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (estado)
	-- Fase 3: combate y botín
	UsarHabilidad = { Tipo = "Event", Critico = true }, -- (indice del catálogo, modeloObjetivo?, punto?, userIdCaido?)
	Parry = { Tipo = "Event", Critico = true },
	-- Acciones de clase que no son habilidades del catálogo (el sigilo básico
	-- del Asesino). Genérico a propósito: la próxima clase que necesite una
	-- acción propia la registra en AccionesClase sin agregar otro remote.
	AccionClase = { Tipo = "Event", Critico = true }, -- (accion, dato?)
	-- Minijuego de precisión de UNLOCK y UNTRAP (DesafiosGanzua). El servidor
	-- manda el desafío y su final; el cliente responde solo instantes.
	CerraduraDesafio = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (desafio | { Id, Fin, Motivo })
	CerraduraRespuesta = { Tipo = "Event", Critico = true }, -- (idDesafio, { instantes })
	-- Trampas que vio UNTRAP: solo a quien las detectó y a su grupo en la instancia.
	TrampasDetectadas = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- ({ { Id, Posicion, Radio, Hasta } })
	RecogerBotin = { Tipo = "Event", Critico = true }, -- (idBotin)
	ElegirClase = { Tipo = "Function", Critico = false }, -- (clase)
	EquiparItem = { Tipo = "Function", Critico = false }, -- (uid, ranura?)
	DesequiparItem = { Tipo = "Function", Critico = false }, -- (slot)
	CombateEvento = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (tipo, modelo, valor, extra)
	HabilidadEstado = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (estado de cooldown/casteo)
	-- Panel del Summoner (hito K.3): estado de SU entidad, solo a su dueño.
	EstadoInvocacion = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (EstadoInvocacion.Paquete)
	RaidBloxEstado = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (barra del jefe)
	AnuncioGlobal = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (texto, color)
	BotinSoltado = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (id, posicion, info)
	BotinRetirado = { Tipo = "Event", Critico = false, SoloServidorACliente = true }, -- (id)
}

local NOMBRE_CARPETA = "Remotes"

local NetworkBridge = {}

------------------------------------------------------------------------
-- Respuestas estándar
------------------------------------------------------------------------

function NetworkBridge.Ok(data: any?): Respuesta
	return { Success = true, ErrorCode = nil, Data = data }
end

function NetworkBridge.Fail(codigo: CodigoError): Respuesta
	return { Success = false, ErrorCode = codigo, Data = nil }
end

------------------------------------------------------------------------
-- Guard: validación de argumentos del cliente. Devuelven el valor ya
-- tipado o nil si no es válido. Siempre validar antes de usar.
------------------------------------------------------------------------

local Guard = {}
NetworkBridge.Guard = Guard

-- Número finito (rechaza NaN, inf, -inf) dentro de [min, max].
function Guard.Number(valor: unknown, min: number, max: number): number?
	if typeof(valor) ~= "number" then
		return nil
	end
	local n = valor :: number
	if n ~= n or n == math.huge or n == -math.huge then
		return nil
	end
	if n < min or n > max then
		return nil
	end
	return n
end

-- Entero dentro de [min, max].
function Guard.Integer(valor: unknown, min: number, max: number): number?
	local n = Guard.Number(valor, min, max)
	if n == nil or n ~= math.floor(n) then
		return nil
	end
	return n
end

-- Texto no vacío de hasta maxLargo caracteres.
function Guard.String(valor: unknown, maxLargo: number): string?
	if typeof(valor) ~= "string" then
		return nil
	end
	local s = valor :: string
	if #s == 0 or #s > maxLargo then
		return nil
	end
	return s
end

function Guard.Boolean(valor: unknown): boolean?
	if typeof(valor) ~= "boolean" then
		return nil
	end
	return valor :: boolean
end

-- Texto que tiene que ser una de las claves permitidas (ej. ids de catálogo).
function Guard.OneOf<V>(valor: unknown, permitidos: { [string]: V }): string?
	if typeof(valor) ~= "string" then
		return nil
	end
	local s = valor :: string
	if permitidos[s] == nil then
		return nil
	end
	return s
end

-- Instance de la clase indicada que sigue existiendo en el juego.
function Guard.InstanceOf(valor: unknown, clase: string): Instance?
	if typeof(valor) ~= "Instance" then
		return nil
	end
	local inst = valor :: Instance
	if not inst:IsA(clase) or not inst:IsDescendantOf(game) then
		return nil
	end
	return inst
end

------------------------------------------------------------------------
-- Ejecución con timeout
------------------------------------------------------------------------

-- Corre fn en un hilo aparte y espera como mucho `timeout` segundos.
-- Devuelve (true, resultado) si terminó bien, (false, codigo) si falló o se pasó.
-- Ojo: un handler que se pasa del tiempo sigue corriendo en segundo plano;
-- por eso los handlers tienen que volver a validar el estado antes de mutar.
local function ejecutarConTimeout<R>(timeout: number, fn: () -> R): (boolean, R | CodigoError)
	local hilo = coroutine.running()
	local listo = false -- ya hay resultado (éxito, error o timeout)
	local esperando = false -- el hilo que llamó está suspendido esperando
	local exito = false
	local valor: any = nil

	local function terminar(ok: boolean, resultado: any)
		if listo then
			return
		end
		listo = true
		exito = ok
		valor = resultado
		-- Solo se reanuda si el que llamó ya está suspendido. Si fn terminó sin
		-- ceder el control, el que llamó todavía no cedió y lee el resultado directo.
		if esperando and coroutine.status(hilo) == "suspended" then
			task.spawn(hilo)
		end
	end

	task.spawn(function()
		local ok, resultado = pcall(fn)
		if not ok then
			warn(`[NetworkBridge] Error en handler: {resultado}`)
			terminar(false, "INTERNAL_ERROR")
		else
			terminar(true, resultado)
		end
	end)

	if not listo then
		task.delay(timeout, function()
			terminar(false, "TIMEOUT")
		end)
		esperando = true
		coroutine.yield()
	end
	return exito, valor
end

local function definicionDe(nombre: string): Definicion
	local def = DEFINICIONES[nombre]
	assert(def, `[NetworkBridge] Remote no registrado: {nombre}`)
	return def
end

------------------------------------------------------------------------
-- SERVIDOR
------------------------------------------------------------------------

local Server = {}
NetworkBridge.Server = Server

type Balde = { tokens: number, ultimo: number }
local baldes: { [Player]: { [string]: Balde } } = {}

-- Hilos de handler en vuelo: false = todavía no avisó nada, true = ya avisó.
-- Se mira al terminar el handler para saber si hace falta el aviso automático.
--
-- Va por hilo y no por jugador porque los handlers ceden el hilo y dos pedidos
-- del mismo jugador se solapan: con un contador por jugador, si el pedido A
-- avisaba durante su pausa, el pedido B veía el contador cambiado y se callaba
-- aunque su rechazo fuera por otro motivo — justo el rechazo mudo que esto
-- existe para evitar. La presencia de la clave marca "en vuelo", así que un
-- aviso que llega tarde (handler que siguió después del timeout) no deja basura.
--
-- Límite conocido: si un handler avisa desde un hilo que él mismo lanzó, acá no
-- se ve y el jugador recibe un aviso de más. Un aviso repetido es un ruido; un
-- rechazo mudo es un bug reportable, así que el error se prefiere de este lado.
local avisadoEnHilo: { [thread]: boolean } = {}

local function marcarAviso()
	local hilo = coroutine.running()
	if avisadoEnHilo[hilo] == false then
		avisadoEnHilo[hilo] = true
	end
end

-- Qué remotes tienen handler. Un remote que el cliente puede disparar y que
-- nadie atiende es un sistema que no arrancó: el jugador aprieta y no pasa
-- nada, que es el síntoma que ya nos rompió dos veces. `Server.SinAtender()` lo
-- convierte en una lista para el autodiagnóstico del arranque.
local atendidos: { [string]: boolean } = {}

-- Último aviso automático por jugador. Un cliente que martilla un remote
-- recibiría un aviso por rechazo, o sea el doble de tráfico del que provocó:
-- con el freno, el aviso se ve pero no se multiplica.
local ultimoAvisoAuto: { [Player]: number } = {}
local ESPERA_AVISO_AUTO = 3
local infracciones: { [Player]: { cantidad: number, ultimoAviso: number } } = {}
local remotesServidor: { [string]: RemoteEvent | RemoteFunction } = {}
local inicializado = false

-- Token bucket: rate = tokens recuperados por segundo, burst = máximo acumulable.
local function permitir(player: Player, nombre: string, critico: boolean): boolean
	local rate = if critico then GameConfig.Red.RateCritico else GameConfig.Red.RateNormal
	local burst = if critico then GameConfig.Red.BurstCritico else GameConfig.Red.BurstNormal
	local ahora = os.clock()

	if player.Parent ~= Players then
		return false -- ya se fue: no crear estado que nunca se limpiaría
	end
	local delJugador = baldes[player]
	if not delJugador then
		delJugador = {}
		baldes[player] = delJugador
	end
	local balde = delJugador[nombre]
	if not balde then
		balde = { tokens = burst, ultimo = ahora }
		delJugador[nombre] = balde
	end

	balde.tokens = math.min(burst, balde.tokens + (ahora - balde.ultimo) * rate)
	balde.ultimo = ahora
	if balde.tokens < 1 then
		-- Registro con aviso limitado a uno cada 10s por jugador. No se banea
		-- automáticamente: el lag de móviles también dispara ráfagas.
		local reg = infracciones[player]
		if not reg then
			reg = { cantidad = 0, ultimoAviso = 0 }
			infracciones[player] = reg
		end
		reg.cantidad += 1
		if ahora - reg.ultimoAviso > 10 then
			reg.ultimoAviso = ahora
			warn(`[NetworkBridge] Rate limit: {player.Name} ({player.UserId}) en {nombre}, total {reg.cantidad}`)
		end
		return false
	end
	balde.tokens -= 1
	return true
end

function Server.Init()
	assert(RunService:IsServer(), "NetworkBridge.Server.Init solo en servidor")
	if inicializado then
		return
	end
	inicializado = true

	local carpeta = ReplicatedStorage:FindFirstChild(NOMBRE_CARPETA)
	if carpeta then
		carpeta:Destroy() -- evita remotes viejos o insertados a mano
	end
	local nueva = Instance.new("Folder")
	nueva.Name = NOMBRE_CARPETA

	for nombre, def in DEFINICIONES do
		if def.Tipo == "Event" then
			local remote = Instance.new("RemoteEvent")
			remote.Name = nombre
			remote.Parent = nueva
			remotesServidor[nombre] = remote
			if def.SoloServidorACliente then
				-- Sin un listener, los FireServer de un exploiter se acumulan en cola.
				remote.OnServerEvent:Connect(function() end)
			end
		else
			local remote = Instance.new("RemoteFunction")
			remote.Name = nombre
			remote.Parent = nueva
			remotesServidor[nombre] = remote
		end
	end
	nueva.Parent = ReplicatedStorage

	Players.PlayerRemoving:Connect(function(player: Player)
		baldes[player] = nil
		infracciones[player] = nil
		ultimoAvisoAuto[player] = nil
	end)
end

local function remoteEventServidor(nombre: string): RemoteEvent
	local def = definicionDe(nombre)
	assert(def.Tipo == "Event", `[NetworkBridge] {nombre} no es un RemoteEvent`)
	local remote = remotesServidor[nombre]
	assert(remote and remote:IsA("RemoteEvent"), "NetworkBridge.Server.Init() no se llamó")
	return remote
end

-- Escucha un RemoteEvent. Los argumentos llegan como `unknown`: validalos con Guard.
function Server.OnEvent(nombre: string, handler: (Player, ...unknown) -> ())
	local def = definicionDe(nombre)
	local remote = remoteEventServidor(nombre)
	assert(not atendidos[nombre], `[NetworkBridge] {nombre} ya tiene handler`) -- ver OnInvoke
	atendidos[nombre] = true
	remote.OnServerEvent:Connect(function(player: Player, ...: unknown)
		if not permitir(player, nombre, def.Critico) then
			return
		end
		local ok, err = pcall(function(...: unknown): nil
			handler(player, ...)
			return nil
		end, ...)
		if not ok then
			warn(`[NetworkBridge] Error en {nombre} de {player.Name}: {err}`)
		end
	end)
end

-- Responde una RemoteFunction. El handler devuelve una Respuesta (usar Ok/Fail).
-- Red de seguridad contra el rechazo mudo. Solo 6 de las 40 pantallas miran el
-- `ErrorCode` de la respuesta, así que un handler que devuelve `Fail(...)` sin
-- avisar deja al jugador sin ninguna señal: apretó un botón y no pasó nada. Es
-- el mismo síntoma que se reportó dos veces (los nodos de recolección, el
-- minijuego tapado), y no se arregla call site por call site: se arregla acá.
--
-- Solo se avisa por los códigos que significan "tu acción fue rechazada". Los
-- que son respuesta normal de una consulta (`NOT_FOUND`), ruido de carga
-- (`DATA_NOT_LOADED`) o un pedido mal armado por el cliente (`INVALID_ARGS`, que
-- es un bug nuestro o un exploit) no generan nada: el objetivo es que no haya
-- silencio, no llenar la pantalla de carteles.
local TEXTO_RECHAZO: { [string]: string } = {
	NOT_ALLOWED = "No podés hacer eso ahora.",
	INSUFFICIENT_FUNDS = "No te alcanza el oro.",
	INVENTORY_FULL = "No tenés lugar en la mochila.",
	RATE_LIMITED = "Vas demasiado rápido: probá de nuevo en un momento.",
	TIMEOUT = "El servidor tardó demasiado. Probá de nuevo.",
	INTERNAL_ERROR = "Algo falló de nuestro lado. Probá de nuevo.",
}

-- Los que no avisan, y por qué. Está escrito para que se vea que es una
-- decisión: `python3 tests/estaticas.py` falla si se agrega un código a
-- `Types.CodigoError` y no queda en una de las dos listas, para que un código
-- nuevo no vuelva a ser un rechazo mudo por olvido.
local CODIGOS_SILENCIOSOS: { [string]: boolean } = {
	NOT_FOUND = true, -- respuesta normal de una consulta: "no hay nada"
	DATA_NOT_LOADED = true, -- todavía cargando; la pantalla ya muestra su estado
	INVALID_ARGS = true, -- pedido mal armado: bug nuestro o exploit, no del jugador
}

local function avisarRechazo(player: Player, codigo: CodigoError?)
	local texto = if codigo then TEXTO_RECHAZO[codigo] else nil
	if not texto then
		if codigo and not CODIGOS_SILENCIOSOS[codigo] then
			-- Código nuevo sin clasificar: el rechazo queda mudo, que es
			-- justamente lo que hay que evitar. Sale en el log del servidor.
			warn(`[NetworkBridge] el código de error {codigo} no está clasificado en TEXTO_RECHAZO`)
		end
		return
	end
	if player.Parent == nil then
		return
	end
	local ahora = os.clock()
	if ahora - (ultimoAvisoAuto[player] or -math.huge) < ESPERA_AVISO_AUTO then
		return
	end
	ultimoAvisoAuto[player] = ahora
	Server.FireClient("Notificacion", player, texto, "Rojo")
end

function Server.OnInvoke(nombre: string, handler: (Player, ...unknown) -> Respuesta)
	local def = definicionDe(nombre)
	assert(def.Tipo == "Function", `[NetworkBridge] {nombre} no es una RemoteFunction`)
	local remote = remotesServidor[nombre]
	assert(remote and remote:IsA("RemoteFunction"), "NetworkBridge.Server.Init() no se llamó")

	-- Registrar dos veces el mismo remote: `OnServerInvoke` se sobreescribe y el
	-- primer handler se pierde en silencio, y en `OnEvent` los handlers se
	-- acumulan (un `UsarItem` consumiría dos veces por disparo). `SinAtender`
	-- solo ve los remotes SIN handler, así que esta punta queda acá.
	assert(not atendidos[nombre], `[NetworkBridge] {nombre} ya tiene handler`)
	atendidos[nombre] = true
	remote.OnServerInvoke = function(player: Player, ...: unknown): Respuesta
		if not permitir(player, nombre, def.Critico) then
			return NetworkBridge.Fail("RATE_LIMITED")
		end
		local args = table.pack(...)
		local hiloHandler: thread? = nil
		local ok, resultado = ejecutarConTimeout(def.Timeout or GameConfig.Red.TimeoutInvoke, function(): Respuesta
			local hilo = coroutine.running()
			hiloHandler = hilo
			avisadoEnHilo[hilo] = false
			return handler(player, table.unpack(args, 1, args.n))
		end)
		local respuesta: Respuesta = if ok then resultado :: Respuesta else NetworkBridge.Fail(resultado :: CodigoError)
		local aviso = false
		local hilo = hiloHandler
		if hilo then
			aviso = avisadoEnHilo[hilo] == true
			avisadoEnHilo[hilo] = nil
		end
		-- Si el handler rechazó sin decir nada, lo dice el puente.
		if not respuesta.Success and not aviso then
			avisarRechazo(player, respuesta.ErrorCode)
		end
		return respuesta
	end
end

-- Remotes que el cliente puede disparar y que nadie atiende. Se llama al final
-- del arranque: si devuelve algo, hay un sistema que no llegó a registrar sus
-- handlers (casi siempre porque su `Init` tiró error y el `pcall` de
-- `Main.server` lo contuvo). Del lado del jugador eso se ve como "apreté y no
-- pasó nada", así que conviene enterarse por el log y no por un reporte.
function Server.SinAtender(): { string }
	local faltan: { string } = {}
	for nombre, def in DEFINICIONES do
		if not def.SoloServidorACliente and not atendidos[nombre] then
			table.insert(faltan, nombre)
		end
	end
	table.sort(faltan)
	return faltan
end

function Server.FireClient(nombre: string, player: Player, ...: any)
	-- El jugador que ya se fue no recibe nada. Los otros mapas por jugador se
	-- cuidan solos (`permitir` y `avisarRechazo` lo chequean); este no, y un
	-- aviso emitido en los milisegundos que siguen al `PlayerRemoving` —el tick
	-- de combate cancelando un casteo, por ejemplo— creaba una entrada nueva con
	-- un Player retirado como clave, que mantenía viva esa instancia hasta que
	-- se cerrara el servidor.
	if player.Parent ~= Players then
		return
	end
	if nombre == "Notificacion" then
		marcarAviso()
	end
	remoteEventServidor(nombre):FireClient(player, ...)
end

function Server.FireAll(nombre: string, ...: any)
	remoteEventServidor(nombre):FireAllClients(...)
end

function Server.FireList(nombre: string, jugadores: { Player }, ...: any)
	local remote = remoteEventServidor(nombre)
	if nombre == "Notificacion" then
		marcarAviso()
	end
	for _, player in jugadores do
		if player.Parent == Players then
			remote:FireClient(player, ...)
		end
	end
end

------------------------------------------------------------------------
-- CLIENTE
------------------------------------------------------------------------

local Client = {}
NetworkBridge.Client = Client

local remotesCliente: { [string]: RemoteEvent | RemoteFunction } = {}

local function remoteCliente(nombre: string): RemoteEvent | RemoteFunction
	local cache = remotesCliente[nombre]
	if cache then
		return cache
	end
	definicionDe(nombre)
	local carpeta = ReplicatedStorage:WaitForChild(NOMBRE_CARPETA)
	local remote = carpeta:WaitForChild(nombre)
	assert(remote:IsA("RemoteEvent") or remote:IsA("RemoteFunction"), `[NetworkBridge] {nombre} no es un remote`)
	local tipado = remote :: RemoteEvent | RemoteFunction
	remotesCliente[nombre] = tipado
	return tipado
end

function Client.Fire(nombre: string, ...: any)
	local remote = remoteCliente(nombre)
	assert(remote:IsA("RemoteEvent"), `[NetworkBridge] {nombre} no es un RemoteEvent`)
	remote:FireServer(...)
end

function Client.OnEvent(nombre: string, handler: (...any) -> ()): RBXScriptConnection
	local remote = remoteCliente(nombre)
	assert(remote:IsA("RemoteEvent"), `[NetworkBridge] {nombre} no es un RemoteEvent`)
	return remote.OnClientEvent:Connect(handler)
end

-- Pide algo al servidor. Nunca tira error: siempre devuelve una Respuesta.
-- Quién muestra los avisos locales. Va por hook porque requerir `Avisos` desde
-- acá cerraría un ciclo (Avisos → Hud → EstadoCliente → NetworkBridge). Lo
-- registra el script que ya atiende el remote "Notificacion".
local avisador: ((string, string) -> ())? = nil

function Client.SetAvisador(fn: (texto: string, tipo: string) -> ())
	avisador = fn
end

-- Un fallo que el cliente arma solo (el servidor no contestó, o contestó algo
-- que no es una respuesta) **no pasa por el aviso automático del servidor**, que
-- es el que cubre los rechazos. El caso típico es un sistema que falló al
-- arrancar: su remote quedó sin handler, el Invoke se queda sin respuesta y la
-- pantalla no muestra nada. Es la misma forma del bug de la recolección, con el
-- silencio en el otro lado del cable.
local function avisarFalloLocal(codigo: CodigoError)
	local texto = TEXTO_RECHAZO[codigo]
	if texto and avisador then
		avisador(texto, "Rojo")
	end
end

function Client.Invoke(nombre: string, ...: any): Respuesta
	local remote = remoteCliente(nombre)
	assert(remote:IsA("RemoteFunction"), `[NetworkBridge] {nombre} no es una RemoteFunction`)
	local args = table.pack(...)
	-- Margen extra sobre el timeout del servidor para el viaje de ida y vuelta.
	local def = definicionDe(nombre)
	local ok, resultado = ejecutarConTimeout((def.Timeout or GameConfig.Red.TimeoutInvoke) + 2, function(): any
		return remote:InvokeServer(table.unpack(args, 1, args.n))
	end)
	if not ok then
		avisarFalloLocal(resultado :: CodigoError)
		return NetworkBridge.Fail(resultado :: CodigoError)
	end
	if typeof(resultado) ~= "table" then
		warn(`[NetworkBridge] {nombre} no contestó una Respuesta: ¿su sistema arrancó bien?`)
		avisarFalloLocal("INTERNAL_ERROR")
		return NetworkBridge.Fail("INTERNAL_ERROR")
	end
	return resultado :: Respuesta
end

return NetworkBridge
