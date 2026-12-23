# Red y seguridad

Cualquier cliente de Roblox puede ser modificado por su usuario: puede disparar cualquier remote con cualquier
argumento, leer todo el código del cliente y mover su personaje como quiera. La seguridad existe **solo en el servidor**.

## NetworkBridge

Es la única puerta de red del juego.

- **El servidor crea todos los remotes** a partir de la tabla `DEFINICIONES`. Los remotes que estén en Studio de antes se borran.
- **Rate limiting por jugador y por remote** con token bucket: 10 peticiones por segundo en canales críticos
  (ataques, uso de ítems) y 5 por segundo en los normales.
- **RemoteFunctions con timeout de 5 s**: siempre responden `{ Success, ErrorCode, Data }`.
- Los remotes que solo van de servidor a cliente tienen un listener vacío en el servidor, para que los `FireServer`
  de un exploit no se acumulen en cola.
- **Ningún rechazo es mudo.** Solo 6 de las 40 pantallas miran el `ErrorCode`, así que un handler que devolvía
  `Fail(...)` sin avisar dejaba al jugador sin ninguna señal: apretó un botón y no pasó nada. Es el síntoma que se
  reportó dos veces, y no se arregla handler por handler: si el handler no mandó ninguna notificación durante el
  pedido, el puente manda una él, con el texto del código. Compara un contador de avisos antes y después, no un
  booleano, porque los handlers ceden el hilo y dos pedidos del mismo jugador pueden solaparse.
  - Avisan los códigos que significan "tu acción fue rechazada": `NOT_ALLOWED`, `INSUFFICIENT_FUNDS`,
    `INVENTORY_FULL`, `RATE_LIMITED`, `TIMEOUT` e `INTERNAL_ERROR`.
  - No avisan `NOT_FOUND` (respuesta normal de una consulta), `DATA_NOT_LOADED` (la pantalla ya muestra que está
    cargando) ni `INVALID_ARGS` (pedido mal armado: bug nuestro o exploit, no algo que el jugador pueda resolver).
    Están declarados en `CODIGOS_SILENCIOSOS` para que se vea que es una decisión, y
    `python3 tests/estaticas.py` falla si alguien agrega un código y no lo clasifica.
  - El aviso automático tiene un freno de 3 s por jugador: un cliente que martilla un remote recibiría un aviso por
    rechazo, o sea el doble del tráfico que provocó.
  - El rate limit, que antes solo dejaba un `warn` en el log del servidor, ahora también le dice al jugador.
  - Hay un caso que el servidor no puede cubrir: el fallo que **el cliente arma solo** porque el servidor no
    contestó, o contestó algo que no es una respuesta. Pasa cuando un sistema falló al arrancar y su remote quedó
    sin handler. Ahí avisa el cliente, por un hook (`Client.SetAvisador`) que registra el script que ya atiende
    "Notificacion": requerir `Avisos` desde el puente cerraría el ciclo
    NetworkBridge → Avisos → Hud → EstadoCliente → NetworkBridge. Además queda un `warn` que nombra el remote, que
    es la pista para ir a buscar el sistema que no arrancó en el informe `[RaidBlox]`.

### Recorrido de una petición

```mermaid
sequenceDiagram
    autonumber
    participant C as Cliente
    participant NB as NetworkBridge (servidor)
    participant H as Handler del sistema
    participant DM as DataManager

    C->>NB: InvokeServer("SolicitarDatos", ...args)
    NB->>NB: ¿tokens disponibles? (rate limit)
    alt sin tokens
        NB-->>C: {Success=false, ErrorCode="RATE_LIMITED"}
    else permitido
        NB->>H: handler(player, ...args) en hilo aparte
        par timeout de 5 s
            NB-->>NB: task.delay(5)
        and handler
            H->>H: Guard: tipo → rango → permiso → plausibilidad
            H->>DM: leer o modificar estado del servidor
            H-->>NB: Ok(data) o Fail(código)
        end
        alt el handler terminó primero
            NB-->>C: respuesta del handler
        else se pasó del tiempo
            NB-->>C: {Success=false, ErrorCode="TIMEOUT"}
        else el handler tiró error
            NB-->>C: {Success=false, ErrorCode="INTERNAL_ERROR"}
        end
    end
```

### Validadores (`NetworkBridge.Guard`)

| Función | Rechaza |
| --- | --- |
| `Number(v, min, max)` | No números, `NaN`, `±inf`, fuera de rango |
| `Integer(v, min, max)` | Lo anterior y decimales |
| `String(v, maxLargo)` | No strings, vacíos, demasiado largos |
| `Boolean(v)` | No booleanos |
| `OneOf(v, tabla)` | Claves que no existen (ej. ids de catálogo) |
| `InstanceOf(v, clase)` | Otra clase o instancias fuera del juego |

Orden de validación en cada handler: **tipo → rango → permiso → plausibilidad**. Si algo falla, la petición se descarta
en silencio (sin darle información al exploiter).

### Códigos de error

`TIMEOUT`, `RATE_LIMITED`, `INVALID_ARGS`, `NOT_FOUND`, `NOT_ALLOWED`, `INSUFFICIENT_FUNDS`, `INVENTORY_FULL`,
`DATA_NOT_LOADED`, `INTERNAL_ERROR`.

### Red contra el rechazo mudo

Si un handler devuelve `Fail(...)` y no le dijo nada al jugador, el puente manda el aviso por él (texto por
código en `TEXTO_RECHAZO`, o nada si el código está en `CODIGOS_SILENCIOSOS`), con un freno de 3 s por jugador.

Lo que marca "este handler ya avisó" va **por hilo**, no por jugador. Con un contador por jugador, dos pedidos
solapados se tapaban entre sí: si el pedido A avisaba durante su pausa, el B veía el contador cambiado y se
callaba aunque su rechazo fuera por otro motivo — justo el rechazo mudo que el mecanismo existe para evitar.
Límite conocido: un handler que avisa desde un hilo que él mismo lanzó no se ve desde acá y el jugador recibe un
aviso de más. Un aviso repetido es ruido; un rechazo mudo es un bug reportable.

`Server.FireClient` y `Server.FireList` no le mandan nada al jugador que ya se fue. No es solo cortesía: el mapa
de avisos se indexaba por Player antes de ese chequeo, y un aviso emitido en los milisegundos que siguen al
`PlayerRemoving` creaba una entrada con un Player retirado como clave, que mantenía viva esa instancia hasta que
se cerrara el servidor.

Un remote no puede tener dos handlers: `OnInvoke` y `OnEvent` lo asertan. `OnServerInvoke` se sobreescribe y el
primer handler se pierde sin una palabra; `OnEvent` los acumula, con lo que un `UsarItem` se ejecutaría dos veces
por disparo. `python3 tests/estaticas.py` lo ve sin arrancar nada (el assert solo salta si los dos registros
llegan a correr), y el autodiagnóstico cubre la punta contraria: remotes **sin** handler.

## Anti-cheat de movimiento

El cliente simula su propio personaje, así que el speedhack y el vuelo no se pueden impedir del todo: se detectan y se
corrigen. Todo se decide con lo que **el servidor observa** (posiciones muestreadas y raycasts). La velocidad,
`FloorMaterial` y el estado del Humanoid los reporta el cliente, así que no se usan para decidir.

```mermaid
flowchart TD
    T[Cada 1 s, por jugador] --> V{¿vivo y fuera de<br/>período de gracia?}
    V -- no --> T
    V -- sí --> S[Raycast al suelo]

    S --> SP{¿sentado o sobre<br/>plataforma móvil?}
    SP -- sí --> OK1[Guardar posición válida]
    SP -- no --> D{distancia horizontal ><br/>velocidad × dt × 1.5 + 6?}
    D -- sí --> RB[Infracción Velocidad<br/>volver a la última posición válida]
    D -- no --> OK1

    S --> EX{¿montado, volando,<br/>sentado o trepando de verdad?}
    EX -- sí --> R0[Reiniciar tiempo en el aire]
    EX -- no --> AIR{¿a 10+ studs del suelo<br/>y sin bajar?}
    AIR -- no --> R0
    AIR -- sí --> ACC[Sumar tiempo en el aire]
    ACC --> T3{¿más de 3 s?}
    T3 -- no --> T
    T3 -- sí --> STR{¿3 infracciones<br/>en 30 s?}
    STR -- no --> BACK[Infracción Vuelo<br/>volver al último punto apoyado]
    STR -- sí --> RESP[Respawn forzado]
```

- **Nunca se banea automáticamente.** El lag de los móviles también genera picos; solo se registra y se corrige.
- Otros sistemas avisan cuando mueven al jugador a propósito: `AntiCheat.Gracia(player, segundos)` para teleports y
  empujones, y `AntiCheat.SetVelocidadPermitida(player, n)` para monturas y buffs.
- **Gracia anclada** (`AntiCheat.MoverAnclado`, regla pura en `Modules/Ancla`, 08/12): la gracia común acepta
  cualquier posición durante la ventana, y un cliente tramposo podía aprovechar ese segundo para aparecer detrás de
  una pared. La anclada recuerda el destino que eligió el servidor y solo acepta lo que se camina desde ahí; si el
  cliente aparece más lejos, se lo devuelve al destino y se anota una infracción. La usan los desplazamientos cortos
  decididos por el servidor: Voltereta y Retroceso del Arquero, Paso Sombra y Asesinato en Cadena del Asesino. Cada
  desplazamiento reemplaza el ancla del anterior; cualquier `Gracia` común (reaparición, viaje) la borra.
- **Montar y desmontar** (`MonturaManager`) usan `AntiCheat.GraciaEnSitio`: conservan el ancla vigente o anclan en
  el lugar. Antes daban una gracia común de 1 s, a pedido del cliente y sin límite: montar justo después de un
  desplazamiento borraba el ancla, y en cualquier momento abría un segundo para aparecer en otro lado.
- **Estados de combate nuevos (Arquero, hito E):** el desarme y la inmunidad al empuje viven en el servidor
  (`CombatManager.Desarmar`/`InmuneEmpuje`); el desarme se aplica antes de cobrar en `intentarHabilidad`, en el parry y
  en el golpe de los NPC, no ocultando botones. Las barricadas (Muro de Estacas) son piezas temporales en
  `Workspace.BarrerasTemporales`: las coloca el servidor, no se meten en paredes ni atrapan a nadie, no van en puertas
  ni en zonas `SinBarreras`, vencen solas y se borran al cambiar de clase o desconectarse.
- **Arquero, hito F:** el campo de Dominio (027) y la protección del Legado (030) viven solo en el servidor
  (`dominios`/`legados` en `ArqueroManager`); los atributos `DominioHasta` y `LegadoBosqueHasta` son informativos y el
  cliente no puede armarlos. El rechazo cuerpo a cuerpo se decide en `aplicarEfecto` y `AtaqueNpc`; el empujón y el
  traslado del Legado usan `Desplazamiento` (lugar seguro + anti-cheat). La protección se consume una vez y no se
  persiste: reconectar no la rearma; la recarga de 1200 s sí se guarda.
- **Arquero, hito G:** las trayectorias de las flechas guiadas (`ProyectilRumbo`) salen como mucho cada
  `IntervaloRumbo` por flecha y `RumbosPorSegundo` en todo el servidor (cubeta de fichas pura,
  `Balistica.Cupo`); sin cupo el cliente sigue la parábola y la simulación del servidor no cambia. Los atributos
  `DominioHasta`, `OjoCazaDiosesHasta` y `LegadoBosqueHasta` solo los dibuja `ArqueroUI`: el servidor no los lee.
- **Sin migrar a propósito:** piedras de viaje y pergaminos (`PergaminoManager`), viajes entre zonas
  (`ExploracionManager`), el empujón de los asedios (`AsedioManager`), el comando de Studio (`DebugStudio`) y la
  reaparición siguen con la gracia común. Necesitan una auditoría propia (destinos lejanos, cargas de zona).
- Los atributos `Montura` (el id de la montura activa) y `Volando` los pone el servidor. Si el cliente los cambia,
  el cambio no se replica, así que no los puede falsear. La exención de vuelo miraba `Montado`, que ningún sistema
  escribe: nunca se activaba, y la montura sube 1,8 studs de cadera, así que sobre un puente o un barranco el
  jugador montado quedaba sin la excepción escrita para él.
- No hay chequeo de atravesar paredes con rayos: da falsos positivos al doblar esquinas. Igual no aporta ventaja,
  porque toda acción valiosa valida la distancia en el servidor.
- La señal `AntiCheat.Infraccion(player, tipo, detalle)` queda disponible para logs.

## Superficies de ataque cubiertas

| Ataque | Mitigación |
| --- | --- |
| Disparar remotes en masa | Token bucket por jugador y remote |
| Argumentos `NaN` / `inf` / tipos raros | `Guard` en cada handler |
| Duplicar ítems saltando de servidor | Session locking (ProfileStore) |
| Jugar con un perfil vacío y pisar el real | Expulsar si no carga |
| Pagos duplicados del buzón | `Id` por mensaje + `MensajesProcesados` |
| Hilos colgados por RemoteFunctions | Timeout de 5 s y nunca `InvokeClient` |
| Tocar portales o prompts a distancia | Distancia validada en el servidor |
| Saltear el tiempo de mantener presionado | Inicio y duración verificados en el servidor |
| Golpear el minijuego de recolección antes de que empiece la barra | Se ignora sin gastar el intento; la zona verde la sortea el servidor con su reloj |
| Recolectar en la arena de la Guerra fuera de partida o de espectador | La fase y el equipo se revalidan en el servidor; el prompt además se apaga |
| Teletransportarse a una zona de mayor nivel | Nivel validado también al llegar |
| Speedhack / vuelo | AntiCheat (rubberbanding y respawn) |
| Cobrar una compra dos veces o no entregarla | `ProcessReceipt` idempotente: `PurchaseGranted` solo tras guardar |
| Duplicar con subastas o el banco de hermandad | Diario en el perfil + reconciliación al entrar |
| Usar el panel de admin sin serlo | Permiso decidido solo en el servidor y revalidado en cada acción |
| Poner un texto ofensivo donde lo lean otros | Todo texto de un jugador que ven otros pasa por `TextService:FilterStringAsync`: nombre de hermandad, de parcela, de pestaña de bóveda y título personalizado |
| Saltear una recarga larga muriendo o reconectando | Recargas de 60 s o más guardadas en el perfil |
| Usar una ulti y cambiarla por otra lista | No se puede mover de barra una habilidad en recarga |
| Mandar «acerté» en el minijuego de una cerradura | El cliente solo manda instantes (`CerraduraRespuesta`); el servidor recalcula, y el desafío es de un solo uso, atado al jugador y con vencimiento |
| Leer dónde están las trampas ocultas | No tienen pieza en el Workspace; `TrampasDetectadas` va solo a quien las detectó y a su grupo en la misma instancia |
| Reclamar un cofre dos veces, o el de otro grupo | Marca por jugador antes de generar el botín; solo miembros de la instancia |
| Elegir qué trampa o cerradura forzar desde el cliente | `AccionClase` no lleva ids: el servidor elige la más cercana que corresponde |
| Prolongar, quitarse o fingir la inversión de controles del Caos | No hay remote: el servidor escribe `CaosBardoHasta` (hora del servidor, tope al fin de la zona) y lo borra al morir, purificar o en fase protegida. Un cliente modificado puede no invertir: el servidor no ve las teclas, por eso la lentitud, la defensa y el daño siguen siendo del servidor ([bardo-bufon.md](bardo-bufon.md) §3.8) |
| Lanzar con menos maná del necesario o pagar dos veces | Se valida y se cobra con el mismo costo efectivo, sin ceder el hilo entre los dos; un casteo en curso bloquea el segundo pedido |
| Elegir receptores, porcentaje, duración o escuela de un buff del Bardo | El Bardo no manda listas de destinatarios; `CambiarPostura` (obsoleta) se descarta. El servidor incluye al Bardo vivo una vez y a todos los miembros válidos de su Party, sin filtro por clase, raza, profesión, arma o afinidad; conserva alianza, misma instancia, alcance, altura y visión. El efecto, fuente, magnitud y los 120 s los determina el servidor ([bardo-bufon.md](bardo-bufon.md)) |
| Ordenarle a una invocación atacar algo prohibido | La orden manda un `Model`; el servidor exige que sea un combatiente registrado del Workspace, atacable (bando, PvP por el dueño, misma instancia) y a ≤ 60 studs del dueño; «Def. aliado», alguien de su grupo |
| Ver el estado de la invocación de otro | `EstadoInvocacion` va solo al dueño; el cliente descarta paquetes de otra entidad o de una generación vieja |
| Forzar una skin bloqueada o de otro arquetipo | `ElegirSkin` valida clase, cercanía al NPC-040, arquetipo y skin habilitada (`SummonerConfig.ResolverEleccion`); el perfil manda solo las skins efectivas |
| Hacer que la entidad atraviese una pared o aparezca del otro lado | Camino directo con rayos que respetan la colisión, rutas de `PathfindingService` y aparición con línea libre desde el dueño (hitos K.1 y K.5) |
| Cambiar de clase para cobrar en otra el reembolso de una habilidad, o para saltear una recarga | `ElegirClase` cierra la clase anterior antes de cambiarla (generación nueva, cobros olvidados, casteo cortado, Danza cortada sin reembolso); `Reembolsar` exige misma clase y generación, vivo y conectado, y nunca borra una recarga que no puso esa ejecución ([bardo-bufon.md](bardo-bufon.md) §7.5) |
| Reembolsar dos veces lo mismo o sin haber pagado (cancelar repetido, callbacks tardías) | Cada cobro se consume una vez (`LibroCobros`); sin cobro anotado no hay reembolso; la Danza ata el reembolso a su propio cobro |
| Lanzar una habilidad de otra clase, falsificar índices o eludir requisitos | Todas las habilidades válidas de la clase están disponibles automáticamente, sin `BarraAlternar` ni equipamiento manual; `CombatManager` obtiene la habilidad desde el catálogo de la clase real del jugador y valida maná, recarga, estados, armas y autorizaciones específicas. La barra derivada del Summoner sigue limitada a la invocación activa. Una tarjeta no concede permisos de otra clase. |
| Falsificar un arrastre de poción desde la mochila o intentar colocar objetos arbitrarios | Las tarjetas de pociones usan referencias `item:<ItemId>` aceptadas únicamente si el `ItemCatalog` define una `Pocion*` de tipo `Consumible`. `BarrasManager.EditarVisual` valida que el perfil real contenga al menos una unidad al asignarla; `BarrasVisuales.Aplicar` controla clase, casilla, operaciones y visibilidad. No se guarda Uid, ranura ni cantidad. Consumir usa siempre el remoto existente `UsarItem`, revalidado por `InventarioManager` con stock y cooldown compartido. El candado es UX local, no una política servidor persistida. |
| Colocar tarjetas mediante + o el botón Colocar de K con cambios concurrentes | `AsignarVacia` incluye fila, slot e ID válido de la clase, y el servidor rechaza OCUPADA si otro pedido llenó ese hueco. `ColocarPrimera` solo recibe SkillId y busca en el servidor la primera casilla vacía de las barras visibles, en orden 1–6, con rechazo SIN_ESPACIO si todas están ocupadas. La barra derivada del Summoner queda excluida y no existe autorización adicional de combate. |
| Vaciar una casilla con clic derecho o arrastre exterior justo cuando cambió el servidor | Ambas acciones emiten `BarraVisualEditar("Quitar", fila, slot, skillIdEsperado)`; `LeerPedido` valida el formato y `Aplicar` compara el SkillId esperado con la tarjeta actual. Si difieren, devuelve `DESACTUALIZADO`; no modifica la disponibilidad de las habilidades ni guarda en el cliente. Los pedidos antiguos sin esperado se siguen interpretando por compatibilidad. |
| Arrastrar y soltar para mover tarjetas que no le corresponden o guardar algo solo del lado del cliente | El arrastre solo arma pedidos de `BarraVisualEditar` (Mover con lo que se ve en cada casilla, o Asignar); el servidor los valida igual que antes y un movimiento obsoleto se rechaza (DESACTUALIZADO). Nada se guarda en el cliente; editar nunca pide `UsarHabilidad` |
| Guardar barras en otra clase, otro jugador o con datos basura | `BarraVisualEditar` toma jugador y clase de la sesión (rechaza si la clase cambió con el pedido en vuelo); `BarrasVisuales.LeerPedido` y `Aplicar` validan filas 1–6, botones 1–16, SkillId de la clase y fuera del selector, casillas 1–16 en cada barra válida, clases y SkillIds autorizados (sin restricción visual de categoría), y Visibles 1–6; pedidos repetidos no suman dos veces; frecuencia limitada; se guarda en el perfil (ProfileStore) y se replica solo al dueño |
| Farmear materiales con muñecos de práctica | El Spoil no funciona en muñecos |
| Leer el webhook o la lista de admins | Viven en `ConfigServidor` (ServerScriptService): no se replican |

## Consagración del Mago Elemental

- `ConsagracionOferta` (servidor → cliente): la oferta tras el
  `ProximityPrompt` validado en el servidor (o `{ Cerrar = true }`).
- `ConsagracionResponder` (cliente → servidor, `Critico`): `(token, aceptar)`.
  Token string ≤ 64; `aceptar` boolean; si el token no es el de la oferta
  vigente del jugador, se ignora. Al aceptar se revalida todo (clase, vida,
  perfil, altar legítimo, distancia real, visión, combate, viaje, token,
  vencimiento, generación) y se escribe sin ceder el hilo.
- No existe un remote para elegir o cambiar el elemento (regla estática 20).
  El atributo `ElementoActivo` es solo visual: el servidor autoriza con el
  perfil.

## Paladín

- Ningún remote nuevo: las 30 van por `UsarHabilidad` (índice 1…30) y la barra por
  `BarraVisualEditar`, como todas las clases.
- La Fe no viaja del cliente: el atributo `FeCargas` es solo para dibujar y el servidor no lo
  lee (regla estática 21). Se gana solo con impactos hostiles resueltos por el motor.
- Objetivos, Party, instancia, distancia, visión y caídas se validan en el servidor, al pedir
  y otra vez al terminar el casteo. Un DeathId no viaja nunca: el cliente solo apunta un
  punto, que se acota al alcance.

## Muerte y reaparición

- `Reaparecer` y `EspectarLista` son RemoteFunctions sin argumentos (regla estática 22), con
  el límite de frecuencia del puente. El cliente no manda DeathId, tokens, estados, horas ni
  coordenadas: todo eso es del servidor.
- Cinco pedidos seguidos de «Reaparecer ahora» cargan una sola vez (permiso exclusivo); un
  pedido estando vivo, antes de los 5 s o con un rescate en curso se rechaza con su motivo.
- `EspectarLista` solo devuelve compañeros de la Party, vivos, en la misma instancia y sin
  sigilo: ni enemigos ni ocultos.
- El estado de muerte va por `EstadoVida`, solo al dueño: un rival no sabe quién está
  caído, hasta cuándo ni quién lo está reviviendo.
- La posición de la muerte no es la que informa el cliente cuando se aleja de la última
  validada por el AntiCheat (teleport más reset para que lo revivan del otro lado de una
  reja).
- Solo `Resurrecciones` carga personajes; `CharacterAutoLoads` queda apagado. Un reset no
  esquiva la espera ni las reglas de PvP: es una muerte más.

- `EspectarObjetivo` (15/12): un UserId o nada. El servidor lo acepta solo si el que pide
  está caído y el compañero está en su lista autorizada; mueve su `ReplicationFocus` y pide
  `RequestStreamAroundAsync` una vez, con un cambio por segundo como mucho. Ni enemigos, ni
  otra instancia, ni ocultos; tipos, NaN, negativos, fracciones y tablas se rechazan.
- Una carga de personaje que no vuelve en 90 s termina en una expulsión con aviso (sesión
  nueva): es la única recuperación que no permite dos cargas superpuestas.
- Reservas (15/12): el cliente nunca recibe el token ni la hora de la reserva. Una reserva
  nueva exige la ventana abierta; una tomada antes del vencimiento se completa como mucho 10 s
  después, con el mismo token, DeathId, generación e instancia. Después del vencimiento no se
  crean reservas: nadie encadena reservas para retener a otro.
- «Reaparecer ahora» insistente con una carga pendiente: se cuenta cada rechazo, pero el
  evento se registra una vez por invocación (no llena el registro de diagnóstico).
- **Simulador de cargas (Studio):** sin remotes; vive en `ServerScriptService`; se arma solo
  por `ServerStorage.RaidBloxDebug`, que existe solo con `RunService:IsStudio()`; fuera de
  Studio la envoltura es la llamada real. Regla estática 22 y `simulador-cargas.spec.luau`.
