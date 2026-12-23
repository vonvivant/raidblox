# Arquitectura

## Principios

1. **El servidor es la autoridad.** Oro, inventario, daño, progreso y compras se calculan y guardan solo en el servidor.
   El cliente pide acciones y muestra el resultado.
2. **Todo argumento del cliente es hostil.** Cada remote valida tipo, rango, permiso y plausibilidad antes de actuar.
3. **Un solo dueño por responsabilidad.** Solo `DataManager` toca el perfil del jugador; solo `NetworkBridge` crea
   remotes; cada sistema expone una API y el resto la usa.
4. **ModuleScripts, no `_G`.** Un único `Script` de servidor (`Main`) inicializa los sistemas en orden.
5. **`--!strict` en todos los archivos**, con tipos compartidos en `Shared/Types`.
6. **Los números viven en `Configs/`.** Balance, precios, recargas y textos se cambian ahí, sin tocar la lógica.
7. **Lo que cruza DataStores lleva diario.** Subastas, banco de hermandad y compras anotan la operación en el perfil
   antes de escribir en otro lado, y la reconcilian al entrar.

## Estructura de carpetas

```text
src/
├── ReplicatedFirst/
│   └── LlegadaTeleport.client.luau   Pantalla de carga al llegar por teleport
├── ReplicatedStorage/
│   ├── Shared/Types.luau             Tipos compartidos (perfil, respuestas, secciones)
│   ├── Configs/
│   │   ├── GameConfig.luau           Constantes globales (datos, red, anti-cheat, progresión, bandos)
│   │   ├── ItemCatalog.luau          Definición de ítems
│   │   ├── ItemRarityConfig.luau     Rarezas, efectos secundarios y pasivas
│   │   ├── ZoneConfig.luau           Zonas/places, nivel mínimo, temas de carga y mapas
│   │   ├── GuerraConfig.luau         Balance de la Guerra de Arquitectos y skins del castillo
│   │   ├── HabilidadTipos.luau       Tipos de habilidad y efecto (los comparten todas las clases)
│   │   ├── ClassConfig.luau          Clases, stats por nivel y habilidades
│   │   ├── ChatarreroConfig.luau     Las 30 habilidades del Chatarrero, Spoil y construcciones
│   │   ├── AsesinoConfig.luau        Las 30 habilidades del Asesino y su balance
│   │   ├── ArqueroConfig.luau        Las 30 habilidades del Arquero, armas, munición y presupuestos
│   │   ├── SummonerConfig.luau       Las 30 del Summoner, arquetipos, skins, barras derivadas y balance
│   │   ├── BardoBufonConfig.luau     Las 30 del Bardo y Bufón, fichas (tabla I.3A), afinidades y balance
│   │   ├── ControlesGamepad.luau     Acciones de clase del mando (R1 + ↓/→) por clase
│   │   ├── MecanismosConfig.luau     Cerraduras, cofres y trampas: minijuego, detección, fallos
│   │   ├── NpcArquetiposConfig.luau  Los 40 arquetipos de NPC y sus facciones
│   │   ├── ConsumiblesConfig.luau    Consumibles con efecto y mejoras temporales
│   │   ├── ForjaConfig.luau          Durabilidad, reparación, desencantar, reforjar y gemas (reglas puras)
│   │   ├── PersonalizadorConfig.luau NPC personalizador: formato, validadores y precio (reglas puras)
│   │   ├── ExploracionConfig.luau    Piedras de viaje rápido y puntos de interés
│   │   ├── ArenasConfig.luau         Arenas clasificatorias: modos, emparejamiento, Elo y premios (reglas puras)
│   │   ├── JuegosConfig.luau         Juegos del Crupier: récords, títulos y tiempos (reglas puras)
│   │   ├── ParcelasConfig.luau       Parcelas: grilla, precios, alquiler, permisos y fusión (reglas puras)
│   │   ├── ConstruccionConfig.luau   Piezas, encaje, superposición y cultivos de la huerta (reglas puras)
│   │   ├── PergaminosConfig.luau     Pergaminos del Inscriptor: efectos, rezo y recargas (reglas puras)
│   │   ├── RazasConfig.luau          Razas: bonos de oficio y firma de autoría (reglas puras)
│   │   ├── StencilsConfig.luau       Stencils: libros, límites de escala y opacidad (reglas puras)
│   │   ├── CosmeticosConfig.luau     NPC Cosméticos: pestañas, cámara y precio de deshacer (reglas puras)
│   │   ├── SubastaConfig.luau        Subastas: tipo, paso de puja, extensión y permisos (reglas puras)
│   │   ├── TalentosConfig.luau       Talentos: árbol por clase, puntos, costos y modificadores (reglas puras)
│   │   ├── AsedioConfig.luau         Castillos: renta, horarios, esperas y permisos del asedio (reglas puras)
│   │   ├── NavegacionConfig.luau     Rutas del Navegante: horarios sobre el reloj y precios (reglas puras)
│   │   ├── ProgresionSocialConfig.luau Descanso, contratos diarios y reputación de facción
│   │   ├── VaultConfig.luau          Bóveda global: pestañas, precios y puntos de acceso
│   │   ├── VisualConfig.luau         Animación y efectos de cada habilidad
│   │   ├── EnemigosConfig.luau       Enemigos, spawns y botín
│   │   ├── RaidBloxConfig.luau       Jefes de mundo
│   │   ├── MazmorrasConfig.luau      Mazmorras: salas, jefe y recompensas
│   │   ├── MisionesConfig.luau       Misiones y sus NPCs
│   │   ├── ProfesionesConfig.luau    Profesiones, recetas, estaciones y nodos
│   │   ├── MonetizacionConfig.luau   Pases, productos, cajas y monturas
│   │   ├── PaseBatallaConfig.luau    Pase de batalla (50 niveles) y códigos de creador
│   │   ├── MascotasConfig.luau       Mascotas coleccionistas
│   │   ├── AparienciaConfig.luau     Género del personaje
│   │   └── AparienciaEquipoConfig.luau  Modelos del equipo visible y apariencias (transmog)
│   └── Modules/
│       ├── NetworkBridge.luau        Remotes, rate limiting, timeout, validadores (Guard) y el aviso
│       │                              automático cuando un handler rechaza sin decir nada
│       ├── Signal.luau               Eventos tipados entre módulos del mismo lado
│       ├── Pruebas.luau              ¿Hay que crear el contenido de prueba?
│       ├── AspectoPiedra.luau        Material y color de la piedra del castillo
│       ├── EstadoCliente.luau        Espejo local de los datos (cliente)
│       ├── BarrasVisuales.luau       Barras expandibles: tarjetas por fila y botón (puro)
│       ├── LibroCobros.luau          Cobros por ejecución y si se pueden reembolsar (puro)
│       ├── EventosCliente.luau       Señales entre scripts del cliente
│       ├── Hud.luau                  Escala del HUD y ajustes de interfaz (cliente)
│       ├── UIKit.luau                Piezas de interfaz compartidas (cliente)
│       ├── MenuLateral.luau          Columna de botones (cliente)
│       ├── Avisos.luau               Mensajes cortos en pantalla (cliente)
│       ├── Radar.luau                Entidades del minimapa y del mapa (cliente)
│       ├── Apuntado.luau             Modo mira (cliente)
│       ├── ModificadorGamepad.luau   Máquina de estados pura del modificador R1 (barras del mando)
│       ├── AccionesClaseCliente.luau Qué acción de clase tiene algo que hacer (cliente)
│       ├── MedidorRendimiento.luau   Contadores del diagnóstico opcional, una línea por ventana
│       ├── CicloInvocacion.luau      Ciclo de vida de la invocación del Summoner (puro, generaciones)
│       ├── IAInvocacion.luau         Órdenes y decisión de la IA de la invocación (puro)
│       ├── NavegacionInvocacion.luau Directo o ruta, presupuesto, backoff y cancelación (puro)
│       ├── EstadoInvocacion.luau     Estado de la invocación para el panel: foto y cambios (puro)
│       ├── ReglasInvocacion.luau     Dónde se puede invocar y dónde aparece la entidad (puro)
│       ├── AcumulacionAuras.luau     Suma de auras de porcentaje y su política (puro)
│       ├── PanelGamepad.luau         Navegación con el mando de los paneles del Summoner (puro)
│       ├── EstadosBardo.luau         Buffs de 120 s, escudos por escuela, regen y debuffs del Bardo (puro)
│       ├── ReglasBardo.luau          Qué le dice cada buff/debuff del Bardo al motor (puro)
│       ├── ControlCaos.luau          Decisión de la inversión de controles del Caos (puro, cliente)
│       ├── InterfazModal.luau        Qué interfaz tiene el mando ahora (cliente)
│       ├── ItemInfo.luau             Descripción de ítems (cliente)
│       └── PantallaCarga.luau        Pantalla de carga temática (cliente)
├── ServerScriptService/
│   ├── Main.server.luau              Arranque del servidor
│   ├── Packages/ProfileStore.luau    Librería de persistencia (Apache 2.0)
│   └── Systems/
│       ├── Autodiagnostico.luau     Al final del arranque: ¿quedó algo sin enganchar?
│       ├── DataManager.luau          Perfiles: oro, ítems, XP, ajustes, diarios, buzón
│       ├── MigracionesDatos.luau     pasos v1→v6 del esquema del perfil (puro, probado)
│       ├── Buzon.luau                Envíos durables al buzón (ids fijos, reintentos) y `DarOro`/`DarItem`,
│       │                              que intentan entregar en mano y caen al buzón si no entra
│       ├── ConfigServidor.luau       Permisos y secretos que el cliente no ve (admins, webhook)
│       ├── AntiCheat.luau            Speedhack y vuelo
│       ├── ZoneManager.luau          Portales y TeleportService
│       ├── BandoManager.luau         Neutral / Rojo / Azul y reglas de PvP
│       ├── FaccionesManager.luau     los tres Team de facción; la Guerra los toma prestados
│       ├── AparienciaManager.luau    Género del personaje y ajustes del jugador
│       ├── EquipoVisible.luau        Dibuja el equipo puesto y el transmog
│       ├── NpcFactory.luau           Modelos de NPC
│       ├── NpcManager.luau           NPCs por arquetipo: facciones, vendedores, servicios y Guardián de Portales
│       ├── ExploracionManager.luau   Piedras de teletransporte y puntos de interés
│       ├── ProgresionSocialManager.luau Descanso, rumores y reputación de facción
│       ├── JuegosManager.luau       Minijuegos del Crupier (memoria de runas y pares)
│       ├── RazaManager.luau         Raza del jugador; se engancha en NPC, crafteo y forja
│       ├── MisionManager.luau        Misiones
│       ├── GrupoManager.luau         Grupos (party) de hasta 5
│       ├── HermandadManager.luau     Hermandades, rangos y banco
│       ├── VozManager.luau           Canales de voz
│       ├── MazmorraManager.luau      Mazmorras instanciadas
│       ├── Mecanismos/
│       │   ├── MecanismosComun.luau    Instancias, fallos y receptores (grupo)
│       │   ├── DesafiosGanzua.luau     Desafíos del minijuego, de un solo uso
│       │   ├── CerradurasManager.luau  Puertas, cofres y mecanismos; UNLOCK y Cripto
│       │   └── TrampasManager.luau     Trampas ocultas y de jugador; UNTRAP
│       ├── AdminManager.luau         Panel de administración, baneos y webhook
│       ├── DebugStudio.luau          Comandos de prueba (solo Studio)
│       ├── JuegosManager.luau        Juegos del Crupier (el tablero vive en el servidor)
│       ├── RazaManager.luau          Razas: elección, espera y bonos (por gancho, sin tocar otros sistemas)
│       ├── NavegacionManager.luau    Rutas con horario: muelles, pasajes y salidas
│       ├── TalentoManager.luau       Talentos: subir, resetear y los modificadores que aplica el combate
│       ├── Guerra/
│       │   ├── ArenaGuerra.luau          Mapa, planos holográficos y construcción
│       │   ├── ArchitectWarManager.luau  Lógica de la partida
│       │   ├── ArenaManager.luau          Arenas clasificatorias 1v1/2v2/3v3: cola, Elo y rondas
│       │   └── AsedioManager.luau         Castillos: propiedad, asedios agendados, el núcleo y la renta
│       ├── Combate/
│       │   ├── Estadisticas.luau      Stats por clase, nivel y equipo
│       │   ├── CombatManager.luau     Máquina de estados, habilidades, efectos, parry
│       │   ├── EnemyManager.luau      IA por amenaza y recompensas
│       │   ├── RaidBloxManager.luau   Jefes de mundo
│       │   ├── LootManager.luau       Rarezas y botín personal
│       │   ├── ChatarreroManager.luau Spoil y construcciones del Chatarrero
│       │   ├── AsesinoManager.luau    Sigilo, combos y las especiales del Asesino
│       │   ├── ArqueroManager.luau    Arma, munición, tensión y las especiales del Arquero
│       │   ├── SummonerManager.luau   Invocación, IA, navegación, órdenes, panel, skins y personales del Summoner
│       │   ├── SummonerHabilidades.luau Mecánicas propias de las habilidades de las entidades
│       │   ├── BardoBufonManager.luau Party, buffs, debuffs, daño adaptativo, canal y Caos del Bardo (sin posturas)
│       │   ├── ProyectilesManager.luau Proyectiles simulados en el servidor (gravedad, guiado, penetración)
│       │   ├── Desplazamiento.luau    Destino seguro y movimiento por tipo (voltereta, retroceso, gancho)
│       │   ├── AccionesClase.luau     Acciones de clase fuera de las barras (sigilo, desarmar)
│       │   ├── BarrasManager.luau     Barras por clase (equipar) y barras visuales (dónde se ve cada tarjeta)
│       │   ├── ZonasCombate.luau      Áreas que pulsan (Pozo de Ácido, Campo de Ejecución)
│       │   └── BuffManager.luau       Elixires, tónicos, infusiones y mejoras temporales de NPC
│       ├── Economia/
│       │   ├── InventarioManager.luau   Acciones de inventario y pociones
│       │   ├── CraftingManager.luau     Estaciones y recetas
│       │   ├── ParcelaManager.luau   Dueños de parcelas en DataStore global, alquiler y permisos
│       │   ├── ConstruccionManager.luau Muebles, huerta y patio dentro de la parcela
│       │   ├── PergaminoManager.luau Regreso, reunión y fortaleza de grupo
│       │   ├── StencilManager.luau   Libros de stencils: leerlos desbloquea el libro entero
│       │   ├── VaultManager.luau        Bóveda global: depósito, retiro, pestañas y puntos de acceso
│       │   ├── ForjaManager.luau        Desgaste del equipo y servicios de herrería de los NPC
│       │   ├── PersonalizadorManager.luau NPC vendedor y personalizador: catálogo, presupuesto y compra
│       │   ├── RecoleccionManager.luau  Nodos y minijuego
│       │   ├── CosmeticosManager.luau Estética del equipo puesto: visual, colores, decals y marcas
│       │   ├── AuctionManager.luau      Casa de Subastas: precio fijo y pujas
│       │   └── TradeManager.luau        Comercio 1v1
│       ├── Monetizacion/
│       │   ├── Bonos.luau               Multiplicadores de XP y oro (VIP, booster)
│       │   ├── PasesManager.luau        Pases permanentes
│       │   ├── ProductosManager.luau    Compras repetibles y cajas (ProcessReceipt)
│       │   ├── MonturaManager.luau      Monturas
│       │   ├── PaseBatallaManager.luau  Pase de batalla y códigos
│       │   ├── Recompensas.luau         Entrega de recompensas
│       │   └── MascotaManager.luau      Mascotas coleccionistas
│       └── Pruebas/
│           ├── NpcsPrueba.luau          Banquero y Mercader de prueba
│           └── EditorPiedra.luau        NPC Cantero
└── StarterPlayer/
    ├── StarterCharacterScripts/Health.server.luau  Reemplaza la regeneración por defecto de Roblox
    └── StarterPlayerScripts/
        ├── ClientMain.client.luau        Arranca el espejo local de los datos
        ├── TeleportClient.client.luau    Pantalla de carga y avisos
        ├── CombatClient.client.luau      Targeting, HUD, barras de acción, selector de clase
        ├── CombatEffectsClient.client.luau  Números flotantes, barra del jefe, botín
        ├── VisualesCombate.client.luau   Animaciones y efectos de las habilidades
        ├── MiraUI.client.luau            Modo mira
        ├── AuraBando.client.luau         Anillo del color del bando
        ├── MinimapaUI.client.luau        Minimapa circular
        ├── MapaMundoUI.client.luau       Mapa del mundo (M)
        ├── PersonajeUI.client.luau       Clase, bando, género y ajustes de interfaz
        ├── ChatUI.client.luau            Chat propio, movible
        ├── InventarioUI.client.luau      Mochila, equipo y detalles
        ├── CrafteoUI.client.luau         Recetas y minijuego de recolección
        ├── NpcUI.client.luau             Ventana de los NPCs por arquetipo (venta, servicios, viajes)
        ├── VaultUI.client.luau           Bóveda global: pestañas, buscador, filtros y mochila
        ├── PersonalizadorUI.client.luau  Tienda y probador del NPC personalizador
        ├── PiedrasUI.client.luau         Viaje rápido entre piedras activadas
        ├── EmisarioUI.client.luau        Recompensas de facción por reputación
        ├── BarberoUI.client.luau         Color de piel, peinado y marcas
        ├── TalentosUI.client.luau        Árbol de talentos, agrupado por habilidad
        ├── AsediosUI.client.luau         Castillos: dueños, renta y declarar asedio
        ├── RutasUI.client.luau           Rutas del Navegante: horarios y pasajes
        ├── CosmeticosUI.client.luau      NPC Cosméticos: 4 pestañas, decals por grupo y cámara de preview
        ├── ParcelasUI.client.luau        Parcelas: comprar, alquilar, permisos y fusión
        ├── ConstruccionUI.client.luau    Piezas, huerta y patio dentro de la parcela
        ├── ArenaUI.client.luau           Arenas clasificatorias: cola, rating y marcador
        ├── JuegosUI.client.luau          Juegos del Crupier
        ├── SubastaUI.client.luau         Casa de Subastas (buscar, pujar, vender)
        ├── ComercioUI.client.luau        Comercio 1v1
        ├── MisionesUI.client.luau        Diálogos, seguimiento y marcadores
        ├── GrupoUI.client.luau           Grupo
        ├── HermandadUI.client.luau       Hermandad y su banco
        ├── VozUI.client.luau             Canales de voz
        ├── MazmorraUI.client.luau        Estado de la mazmorra
        ├── GuerraUI.client.luau          Guerra de Arquitectos
        ├── TiendaUI.client.luau          Tienda, pase de batalla, colección y códigos
        ├── MonturaChatUI.client.luau     Montura y etiqueta VIP del chat
        ├── AdminUI.client.luau           Panel de administración
        ├── TiendaPruebaUI.client.luau    Mercader de prueba
        └── EditorPiedraUI.client.luau    Ventana del Cantero
```

Convención de Rojo: `.server.luau` → `Script`, `.client.luau` → `LocalScript`, `.luau` → `ModuleScript`.
Toda la interfaz se crea por código en `PlayerGui`: no hay nada que armar en `StarterGui`.

## Dependencias entre sistemas

```mermaid
flowchart TD
    Main --> Base
    Main --> Mundo
    Main --> Combate
    Main --> Economia
    Main --> Social
    Main --> Monetizacion
    Main --> Admin[AdminManager]

    subgraph Base
        NetworkBridge
        DataManager --> ProfileStore
        Buzon --> DataManager
        AntiCheat
    end
    subgraph Mundo
        ZoneManager
        BandoManager
        Guerra[ArchitectWarManager<br/>ArenaGuerra]
        MazmorraManager
    end
    subgraph Combate
        CombatManager --> Estadisticas
        EnemyManager --> CombatManager
        EnemyManager --> LootManager
        RaidBloxManager --> EnemyManager
        ChatarreroManager --> CombatManager
        ChatarreroManager --> EnemyManager
        AsesinoManager --> CombatManager
        AsesinoManager --> ZonasCombate
        AsesinoManager --> CerradurasManager
        AsesinoManager --> TrampasManager
        ArqueroManager --> CombatManager
        ArqueroManager --> ProyectilesManager
        ArqueroManager --> ZonasCombate
        ArqueroManager --> TrampasManager
        ArqueroManager --> CerradurasManager
        ArqueroManager --> GrupoManager
        ArqueroManager --> Desplazamiento
        ArqueroManager --> Buzon
        SummonerManager --> CombatManager
        SummonerManager --> SummonerHabilidades
        SummonerManager --> AccionesClase
        SummonerManager --> NpcManager
        SummonerManager --> BandoManager
        SummonerHabilidades --> CombatManager
        BardoBufonManager --> CombatManager
        BardoBufonManager --> AccionesClase
        BardoBufonManager --> GrupoManager
        BardoBufonManager --> ZonasCombate
        SummonerHabilidades --> ZonasCombate
        SummonerHabilidades --> Desplazamiento
        ProyectilesManager --> CombatManager
        Desplazamiento --> AntiCheat
    end
    subgraph Economia
        InventarioManager
        CraftingManager
        RecoleccionManager
        AuctionManager
        TradeManager
    end
    subgraph Social
        GrupoManager
        HermandadManager
        VozManager
        MisionManager
    end
    subgraph Monetizacion
        PasesManager
        ProductosManager
        MonturaManager
        PaseBatallaManager --> Recompensas
        MascotaManager
        EquipoVisible
    end

    Mundo --> Base
    Combate --> Base
    Combate --> BandoManager
    Economia --> Base
    Social --> Base
    Monetizacion --> Base
    Monetizacion --> Combate
    MazmorraManager --> Combate
    MazmorraManager --> GrupoManager
    ChatarreroManager --> CraftingManager
    Admin --> Base
    Admin --> Combate
```

Las flechas van de quien usa a quien es usado. No hay dependencias circulares: cuando un sistema de abajo necesita
avisarle a uno de arriba, usa una señal (`Signal`) o un gancho (`CraftingManager.SetDuplicador`,
`CombatManager.RegistrarEspecial`, `BandoManager.SetEnCombate`).

## Arranque del servidor

`Main.server.luau` inicializa los sistemas en un orden fijo, porque cada uno depende de los anteriores:

1. **Red:** `NetworkBridge.Server.Init()` crea la carpeta `Remotes` con todos los remotes registrados.
2. **Datos:** `DataManager.Init()` abre el ProfileStore y empieza a cargar perfiles.
3. **Seguridad:** `AntiCheat.Init()`.
4. **Mundo:** `ZoneManager.Init()` (portales y llegadas). La zona del place queda en el atributo `Zona` de Workspace.
5. **Bandos, apariencia y combate:** `BandoManager`, `AparienciaManager`, `CombatManager`, `LootManager`,
   `EnemyManager` y `RaidBloxManager` (enemigos y jefes de la zona).
6. **Economía:** inventario, crafteo, recolección, subastas y comercio.
7. **Social, mazmorras, monetización y clases:** `GrupoManager`, `HermandadManager`, `VozManager`,
   `MazmorraManager`, `PasesManager`, `MonturaManager`, `ProductosManager`, `PaseBatallaManager`, `MascotaManager`,
   `EquipoVisible`, `AdminManager`, `ChatarreroManager`, `BuffManager`, `NpcManager`, `VaultManager`, `ForjaManager`, `ExploracionManager`, `ProgresionSocialManager`, `ArenaManager`, `JuegosManager` y `MisionManager`.
8. **Modo de juego del place:** `ArchitectWarManager.Init()` si corresponde.
9. **Herramientas de prueba:** `DebugStudio` (solo Studio), `NpcsPrueba` y `EditorPiedra`.

Al terminar imprime `[RaidBlox] Servidor iniciado (zona: ...)`.

## Comunicación cliente ↔ servidor

Todos los remotes se declaran en la tabla `DEFINICIONES` de `NetworkBridge` (esta lista sale de ahí). Los `Function`
devuelven siempre `{ Success, ErrorCode, Data }`.

| Grupo | Remotes | Tipo | Dirección |
| --- | --- | --- | --- |
| Servidor -> cliente | `DatosIniciales`, `DataSync`, `Notificacion`, `TeleportEstado`, `GuerraEstado`, `GuerraCarga` | Event | S → C |
| Cliente -> servidor | `SolicitarDatos` | Function | C → S |
| Fase 4: inventario | `MoverItem`, `UsarItem`, `DividirPila` | Event | C → S |
| Fase 4: inventario | `DestruirItem` | Function | C → S |
| Fase 4: crafteo y recolección | `CraftearIniciar` | Function | C → S |
| Fase 4: crafteo y recolección | `CrafteoAbrir`, `CrafteoEstado`, `MinijuegoRecoleccion` | Event | S → C |
| Fase 4: crafteo y recolección | `RecoleccionGolpe` | Event | C → S |
| Fase 5: grupos | `GrupoEstado`, `GrupoInvitacion` | Event | S → C |
| Fase 5: grupos | `GrupoInvitar`, `GrupoResponder`, `GrupoSalir`, `GrupoExpulsar`, `GrupoLider` | Function | C → S |
| Pruebas: editor de la piedra del castillo | `EditorPiedraAbrir` | Event | S → C |
| Pruebas: editor de la piedra del castillo | `EditorPiedraGuardar` | Function | C → S |
| Fase 6: tienda, pases y monturas | `TiendaInfo`, `TiendaComprarPase`, `TiendaGuardarTitulo`, `MonturaAlternar`, `TiendaProductos`, `TiendaComprarProducto`, `TiendaUsarReroll`, `TiendaUsarBando`, `PaseInfo`, `PaseReclamar`, `CanjearCodigo`, `EquiparSkinCastillo`, `EquiparTransmog`, `EquiparMascota` | Function | C → S |
| Fase 6: tienda, pases y monturas | `TiendaCajaAbierta` | Event | S → C |
| Chatarrero | `BarraAlternar`, `ChatarreroDesmantelar` | Function | C → S |
| Barras expandibles | `BarraVisualEditar` | Function | C → S |
| Chatarrero | `ChatarreroOlfato` | Event | S → C |
| Fase 7.4: panel de administración (el servidor valida que seas admin) | `AdminAccion`, `AdminInfo` | Function | C → S |
| Fase 5: mazmorras | `MazmorraEstado` | Event | S → C |
| Fase 5: mazmorras | `MazmorraSalir` | Function | C → S |
| Fase 5: voz | `VozEstado` | Event | S → C |
| Fase 5: voz | `VozCanal` | Function | C → S |
| Fase 5: hermandades (DataStore: timeouts largos) | `HermandadCambio`, `HermandadInvitacion` | Event | S → C |
| Fase 5: hermandades (DataStore: timeouts largos) | `HermandadCrear`, `HermandadInfo`, `HermandadInvitar`, `HermandadResponder`, `HermandadSalir`, `HermandadDisolver`, `HermandadExpulsar`, `HermandadRango`, `HermandadTransferir`, `HermandadPermiso`, `HermandadBanco`, `HermandadDepositarItem`, `HermandadRetirarItem`, `HermandadDepositarOro`, `HermandadRetirarOro` | Function | C → S |
| Fase 5: misiones | `MisionDialogo` | Event | S → C |
| Fase 5: misiones | `MisionAceptar`, `MisionEntregar`, `MisionAbandonar` | Function | C → S |
| Bandos y ajustes del jugador | `BandoElegir`, `GuardarAjuste` | Function | C → S |
| Pruebas: NPCs de oro y materiales (solo con Pruebas.Activas()) | `TiendaPruebaAbrir` | Event | S → C |
| Pruebas: NPCs de oro y materiales (solo con Pruebas.Activas()) | `TiendaPruebaComprar` | Function | C → S |
| NPCs por arquetipo | `NpcAbrir` | Event | S → C |
| NPCs por arquetipo | `NpcComprar`, `NpcVender`, `NpcServicio`, `NpcSobreItem`, `NpcFabricar`, `NpcViajar` | Function | C → S |
| Barbero | `BarberoAplicar` | Function | C → S |
| Progresión social | `EmisarioComprar` | Function | C → S |
| Exploración | `PiedraAbrir` | Event | S → C |
| Exploración | `PiedraViajar` | Function | C → S |
| NPC personalizador | `PersonalizadorAbrir` | Event | S → C |
| NPC personalizador | `PersonalizadorCerrar` | Event | C → S |
| NPC personalizador | `PersonalizadorPresupuesto`, `PersonalizadorComprar` | Function | C → S |
| Bóveda global | `VaultAbrir` | Event | S → C |
| Bóveda global | `VaultDepositar`, `VaultRetirar`, `VaultMover`, `VaultExpandir`, `VaultPersonalizar` | Function | C → S |
| Fase 4: Casa de Subastas | `SubastaAbrir` | Event | S → C |
| Fase 4: Casa de Subastas | `SubastaBuscar`, `SubastaPublicar`, `SubastaComprar`, `SubastaPujar`, `SubastaCancelar`, `SubastaMias` | Function | C → S |
| Forja | `ForjaCampoCotizar`, `ForjaCampoReparar` | Function | C → S |
| Talentos | `TalentosPanel` | Event | S → C |
| Talentos | `TalentosEstado`, `TalentosSubir`, `TalentosResetear` | Function | C → S |
| Asedios | `AsedioPanel` | Event | S → C |
| Asedios | `AsedioListar`, `AsedioDeclarar` | Function | C → S |
| Rutas | `RutasPanel` | Event | S → C |
| Rutas | `RutasEstado`, `RutasSubir`, `RutasBajar` | Function | C → S |
| NPC Cosméticos | `CosmeticosAbrir` | Event | S → C |
| NPC Cosméticos | `CosmeticosCerrar` | Event | C → S |
| NPC Cosméticos | `CosmeticosEstado`, `CosmeticosAplicar`, `CosmeticosDeshacer` | Function | C → S |
| Fase 4: comercio 1v1 | `ComercioSolicitar`, `ComercioResponder`, `ComercioOfertar`, `ComercioBloquear`, `ComercioConfirmar`, `ComercioCancelar` | Event | C → S |
| Fase 4: comercio 1v1 | `ComercioInvitacion`, `ComercioEstado` | Event | S → C |
| Fase 3: combate y botín | `UsarHabilidad`, `Parry`, `RecogerBotin` | Event | C → S |
| Fase 3: combate y botín | `ElegirClase`, `EquiparItem`, `DesequiparItem` | Function | C → S |
| Fase 3: combate y botín | `CombateEvento`, `HabilidadEstado`, `RaidBloxEstado`, `AnuncioGlobal`, `BotinSoltado`, `BotinRetirado` | Event | S → C |

La recolección, las estaciones, los NPCs y el depósito de la Guerra no usan remotes para empezar: van por
`ProximityPrompt`, cuyos eventos se reciben en el servidor.

Ver [red y seguridad](red-y-seguridad.md) para el detalle de validación.
