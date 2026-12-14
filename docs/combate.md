# Combate, clases, RaidBlox y rarezas

Combate **tab-targeting** 100% decidido en el servidor. El cliente solo pide "usar la habilidad N sobre este
objetivo" o "parry"; el servidor valida estado, cooldown, maná, rango y aplica los efectos.

## Módulos

| Módulo | Lado | Responsabilidad |
| --- | --- | --- |
| `ClassConfig` | Compartido | 7 clases con 4 habilidades cada una, más dos de 30 en cuatro barras: el [Asesino](asesino.md) (`AsesinoConfig`) y el [Chatarrero](chatarrero.md) |
| `ItemRarityConfig` | Compartido | Rarezas, efectos secundarios y pasivas |
| `EnemigosConfig` / `RaidBloxConfig` | Compartido | Enemigos, spawns, jefes y tablas de botín |
| `Estadisticas` | Servidor | Stats de combate: clase + nivel + equipo |
| `CombatManager` | Servidor | Máquina de estados, habilidades, daño, parry, efectos |
| `EnemyManager` | Servidor | IA de enemigos por amenaza, correa, recompensas |
| `RaidBloxManager` | Servidor | Jefes de mundo: escalado, furia, zonas rojas, barra |
| `LootManager` | Servidor | Generación con rareza, botín personal, recogida validada |
| `CombatClient` | Cliente | Targeting multiplataforma, barra de acción, selector de clase |
| `CombatEffectsClient` | Cliente | Números flotantes, barra del jefe, bolsas de botín, anuncios |

```mermaid
flowchart LR
    CC[CombatClient] -- UsarHabilidad / Parry --> CM[CombatManager]
    CM -- HabilidadEstado --> CC
    CM -- CombateEvento --> CE[CombatEffectsClient]
    CM -- DanioAplicado / CuraAplicada<br/>Provocado / Murio --> EM[EnemyManager]
    EM -- AtaqueNpc --> CM
    RB[RaidBloxManager] -- Crear jefe + AlTick/AlMorir --> EM
    RB -- DanioArea --> CM
    RB -- RaidBloxEstado / AnuncioGlobal --> CE
    EM -- Recompensar --> LM[LootManager]
    LM -- BotinSoltado --> CE
    CE -- RecogerBotin --> LM
    LM --> DM[(DataManager)]
    EM --> DM
    CM -- Estadisticas --> ST[Estadisticas]
    ST --> DM
```

## Máquina de estados

Cada combatiente (jugador o NPC) tiene un estado. Solo se puede lanzar una habilidad en `Idle`.

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Casting: habilidad con tiempo de casteo
    Idle --> Attacking: habilidad instantánea
    Casting --> Attacking: termina el casteo<br/>(sin moverse y con objetivo válido)
    Casting --> Idle: se movió o el objetivo dejó de ser válido
    Attacking --> Idle: termina el bloqueo global (0.8 s)
    Idle --> Stunned: aturdido
    Casting --> Stunned: aturdido (interrumpe el casteo)
    Attacking --> Stunned: aturdido
    Stunned --> Idle: termina el aturdimiento
    Idle --> Dead
    Casting --> Dead
    Attacking --> Dead
    Stunned --> Dead
    Dead --> [*]
```

Las transiciones por tiempo (fin del bloqueo y del aturdimiento) se resuelven al consultar el estado, comparando
contra `workspace:GetServerTimeNow()`. No hay `task.wait` para los cooldowns.

## Uso de una habilidad

```mermaid
sequenceDiagram
    autonumber
    participant C as CombatClient
    participant S as CombatManager
    participant O as Objetivo

    C->>S: UsarHabilidad(indice, modeloObjetivo)
    S->>S: rate limit (10/s) y Guard del índice
    S->>S: ¿estado Idle? ¿cooldown listo? ¿maná suficiente?
    S->>S: resolver objetivo: bando, vivo, visible,<br/>distancia ≤ rango + 4 studs
    alt algo no se cumple
        S-->>C: Notificacion (motivo) o se ignora
    else tiene casteo
        S-->>C: HabilidadEstado(CasteoHasta)
        Note over S: task.delay(TiempoCasteo)
        S->>S: ¿sigue en Casting? ¿se movió < 2.5 studs?<br/>¿el objetivo sigue siendo válido?
        S->>O: aplicar efectos
        S-->>C: HabilidadEstado(ListoEn, GcdHasta)
    else instantánea
        S->>O: aplicar efectos
        S-->>C: HabilidadEstado(ListoEn, GcdHasta)
    end
    S-->>C: CombateEvento (números flotantes a jugadores cercanos)
```

El costo, la recarga, el alcance, el radio y la potencia que se usan en ese camino **no son los de la ficha de la
habilidad**: salen de multiplicarlos por los [talentos](talentos.md) del jugador. `CombatManager` no sabe de
talentos — `TalentoManager` le registra un gancho (`SetTalentos`) y el combate pregunta, igual que con la prisa
de los consumibles (`SetPrisa`). Los NPC no tienen talentos, así que el gancho solo se consulta cuando el
combatiente es un jugador.

**Reembolsos (hito L.11).** Cuando una mecánica no llega a ocurrir después de cobrar (un disparo que no sale, una
invocación que no aparece, la Danza del Bardo cancelada antes del primer pulso), `CombatManager.Reembolsar`
devuelve **exactamente lo cobrado en esa ejecución**, una sola vez: cada cobro queda anotado en `LibroCobros` con
su costo efectivo, la clase y la generación de clase del pagador y la recarga que puso. Sin cobro anotado no se
devuelve nada; si el pagador cambió de clase (aunque haya vuelto), murió o se fue, tampoco; y la recarga solo se
borra si sigue siendo la de esa ejecución. `ElegirClase` cierra la clase anterior **antes** de cambiarla (casteo
cortado, cobros olvidados, ganchos de clase como el del Bardo) sin ceder el hilo. Detalle y orden de eventos en
[bardo-bufon.md](bardo-bufon.md) §7.5.

Un combatiente puede además poner **su propia condición de quién lo puede atacar** (`SoloLoAtaca`). Hoy lo usa
una sola cosa: el núcleo de un castillo, que durante un asedio solo acepta golpes de la hermandad atacante (ver
[asedios](asedios.md)). Si no está, valen las reglas normales de bando.

## Fórmulas

| Concepto | Fórmula |
| --- | --- |
| Stat por nivel | `Base + PorNivel × (nivel − 1)` |
| Daño de habilidad | `(Base + Ataque o Poder × Factor) × multiplicadores × (1 − mitigación)` |
| Mitigación | `Defensa / (Defensa + 100)` |
| Crítico | ×1.5. El Asesino por la espalda: crítico seguro ×1.5 extra (×2.25), salvo las habilidades con multiplicador propio (Ejecución Sombría ×3, sin crítico forzado). Ver [asesino.md](asesino.md) |
| Curación | `Base + Poder × Factor` (puede ser crítica) |
| Amenaza | daño × multiplicador de clase (Tanque ×3); curas: 0.5 por punto curado |
| Buffs (auras) | `stat × (1 + suma de % activos)`; la misma habilidad renueva, no acumula |
| Regeneración | maná por segundo según clase; vida 2%/s tras 6 s fuera de combate |
| Elemento (opcional) | un daño con `Elemento` (Fuego, Hielo, Electrico, Veneno) se multiplica por `1 − Resistencia<Elemento>` del objetivo (atributo del modelo, 0..1; 1 = inmune). Sin el atributo, no cambia nada |
| Recarga exacta | las habilidades con `RecargaExacta` (Arquero Cat II–IV) cobran su recarga sin talentos ni prisa |

Equipamiento: cada ítem suma sus atributos multiplicados por su rareza (Fuerza → Ataque, Inteligencia → Poder,
Agilidad → +0.5% crítico por punto), más sus efectos secundarios y su pasiva.

## Parry

Ventana de **0.5 s** (tecla F, L1 o botón). Antes de cada golpe cuerpo a cuerpo, el enemigo muestra un **"¡!"**
y pega 0.45 s después: esa es la señal para hacer parry. Si el golpe llega dentro de la ventana, se anula, el daño
vuelve al agresor (mitigado por su propia defensa) y queda aturdido 1.5 s. Cooldown de 3 s. Los ataques de área de
los jefes no se pueden parar con parry: hay que salir de la zona roja.

## Aturdimientos

Tras terminar un aturdimiento, el combatiente queda **inmune 3 s** a nuevos aturdimientos (aparece "Inmune"). Los
RaidBlox además resisten la mitad de la duración (`ReduccionAturdir = 0.5`, una resistencia numérica). Así nadie (ni
un jefe) puede quedar aturdido para siempre.

## Quién es jefe

Lo dice el atributo **`Rango`** del modelo (`Comun`, `Elite`, `Jefe`, `RaidBoss`), que pone quien lo crea:
`MazmorraManager` a su jefe y `RaidBloxManager` a los RaidBlox. Un modelo sin `Rango` se clasifica por los atributos
viejos (`RaidBlox`, `JefeMazmorra`, `Elite`). Antes del hito 6 del Asesino se deducía de `ReduccionAturdir < 1`, que
solo tenían los RaidBlox, así que **los jefes de mazmorra no recibían ninguna regla de jefe**. Ahora sí:

| Regla de jefe | Antes, jefe de mazmorra | Ahora |
| --- | --- | --- |
| Inmune a inmovilizar y a empujar | no | sí |
| Ceguera y silencio con regla de jefe | completos | la mitad (`ReduccionControlJefe`) |
| Conserva la amenaza cuando alguien se oculta | no (la perdía) | sí; Vanish la deja en la mitad |
| Detección de ocultos | radio de élite | radio y ángulo de jefe |
| Aturdimiento | completo | **completo, sin cambios** (`ReduccionAturdir` sigue siendo solo de los RaidBlox) |

Una **fase protegida** de un encuentro se marca con el atributo `Invulnerable`: anula el daño y rechaza todo efecto
hostil (controles incluidos). Hoy ningún encuentro lo usa.

## Las 8 clases

| Clase | Rol | Habilidades (1 · 2 · 3 · 4) | Mecánica propia |
| --- | --- | --- | --- |
| Tanque | Defensor | Golpe Defensivo · Provocación · Terremoto · Muralla | Amenaza ×3, provoca |
| Guerrero | Daño cuerpo a cuerpo | Tajo · Golpe Brutal · Torbellino · Grito de Guerra | Aura de ataque al grupo |
| Mago | Daño mágico a distancia | Proyectil Arcano · Bola de Fuego · Nova de Escarcha · Meteoro | Casteos largos, área |
| Arquero | Daño físico a distancia | **30 habilidades en cuatro barras**, las 30 habilitadas e «Implementado sin verificar» (Disparo Preciso, Trampa de Red Raíz, Lluvia de Flechas, Gran Bombardeo, Legado del Bosque Eterno…): [arquero.md](arquero.md) | Flechas balísticas del servidor, munición, tensión del arco |
| Asesino | Sigilo y ejecución | **30 habilidades en cuatro barras** (Estocada Rápida, Paso Sombra, Vanish, UNLOCK, UNTRAP, Danza de Sombras, Legado…): [asesino.md](asesino.md) | Sigilo básico (B), combos, espalda, cerraduras y trampas |
| Healer | Sanador | Castigo · Sanar · Renovar · Plegaria | Cura directa y en el tiempo |
| Druida | Sanador natural | Espinas · Rejuvenecer · Raíces · Florecer | Curas sostenidas, inmoviliza |
| Buffer | Apoyo | Golpe Rúnico · Aura de Fuerza · Aura de Protección · Inspiración | Auras de grupo |
| Summoner | Invocador | **30 habilidades**: 6 personales y 6 por cada una de sus cuatro entidades; no ataca en persona; las barras las arma la entidad invocada: [summoner.md](summoner.md) | Una invocación a la vez, órdenes, IA con rutas del servidor |

**Cambios del motor por el Summoner que valen para todas las clases**
([summoner.md](summoner.md)): las invocaciones son combatientes propios del
dueño (`RegistrarInvocacion`: PvP, recompensas, combate y recargas del
dueño; la amenaza queda en la entidad); ninguna suma de debuffs baja la
Defensa más del 80 % (`ReduccionDefensaMaxima`); hay velocidad de casteo
(`AcelerarCasteo`) y lentitud de ataque (`RalentizarAtaques`, que también
estira la cadencia de los NPC); la suma de auras pasa por
`AcumulacionAuras` con la política `PoliticaAurasRepetidas`
(«MayorPorEfecto», aprobada el 12/12): entre el Pulso de Vigor o el Aura de
Égida de varios Summoners cuenta solo el mayor; **todas las demás auras de
todas las clases se suman como siempre** (delimitación explícita en
`SummonerConfig.AurasNoAcumulables`).

El **Bardo y Bufón** ([bardo-bufon.md](bardo-bufon.md)) agregó al motor un
punto de enganche genérico, `CombatManager.RegistrarModificadores`: defensa y
crítico **por escuela** del golpe (física/mágica), daño infligido y recibido
por escuela, escudos que solo absorben su escuela (antes del escudo común),
fallo extra, anulación de críticos forzados, cadencia (vale la más rápida
entre la Danza y el Bardo, piso `GCDMinimo`), casteo, costo, recarga **nunca**
en `RecargaExacta`, regeneración de maná, vida máxima, curas recibidas,
empuje y restricciones antes de cobrar. Todo acotado por `numeroMod`; sin
modificadores registrados el motor es el de antes. Sus 14 buffs de Party
(120 s) viven en su propio estado (`EstadosBardo`) y no pasan por
`AcumulacionAuras`: la política de las auras del Summoner no cambió.

**Hito K del Bardo (13/12), cambios del motor que valen para todas las
clases:** el maná se valida con el **costo efectivo** (`costoDe` →
`EfectosCombate.CostoEfectivo` / `PuedePagar`) en la validación previa, al
ejecutar (fin del casteo) y en el cobro diferido; antes la validación previa
usaba el costo de la ficha y rechazaba a quien tenía un descuento y sí podía
pagar. `CombatManager.ResultadoControl` dice, sin aplicar nada, si un control
entraría («Invalido», «Fase», «Inmune», «Aplicable»), y `Silenciar` devuelve
si entró. `CombatManager.FactorEmpuje` es la única consulta de resistencia al
empuje (la usa `Empujar`).

**Regla vigente del Bardo (13/12):** los 14 Cantos/Bailes afectan al propio Bardo (incluso sin Party) y a todos los miembros elegibles del grupo, sin filtro por raza, clase, profesión, arma ni afinidad. Un buff físico beneficia a Magos y uno mágico beneficia a Guerreros. Se mantienen maná, GCD, cooldowns, silencio, alcance, instancia y estados. Ver [bardo-bufon.md](bardo-bufon.md#31-snapshot-de-receptores).

**Hito L del Bardo (13/12):** sin posturas. Los Cantos y Bailes pasan por la
misma validación que cualquier habilidad (barra, maná efectivo, recarga, GCD,
casteo, silencio, controles) más los receptores elegibles; no hay modo previo
ni bloqueo entre pilares.

Los números exactos (costos, cooldowns, rangos, fórmulas) están en `ClassConfig.luau` (el Asesino, en `AsesinoConfig.luau`; el
Chatarrero, en `ChatarreroConfig.luau`). Las cuatro habilidades viejas del Asesino (Puñalada, Hoja Envenenada, Sombras, Ejecución)
ya no existen: sus talentos se reapuntaron sin perder progreso ([asesino.md](asesino.md#4-los-nueve-talentos-reapuntados)).

**Elegir clase:** la primera vez es gratis (selector al entrar). En Studio se puede cambiar libremente con el botón
"Clase [Studio]" para probar todas.

## Controles

| Acción | PC | Consola | Móvil |
| --- | --- | --- | --- |
| Siguiente enemigo | Tab | R2 | — |
| Enemigo anterior | — | L2 | — |
| Seleccionar | Clic | — | Tocar al enemigo o aliado |
| Limpiar objetivo | Clic en el vacío | — | Tocar el vacío |
| Habilidades 1–4 | 1 2 3 4 | X Y B ↑ | Botones de la barra |
| Barras II a IV (Asesino y Chatarrero) | Z X C V · 7 8 9 0 · Y U H J | en pantalla | Botones de la barra |
| Catálogo completo y colocación visual de habilidades | K | — | Botón |
| Barras extra (2 a 6) | Clic en la tarjeta · + / − / ✎ al costado | Foco de interfaz y A | Tocar la tarjeta |
| Sigilo básico (Asesino) | B | — (sin botón libre) | Botón en pantalla |
| Desarmar trampa detectada (Asesino) | N | — | Botón en pantalla |
| Minijuego de cerradura o trampa | Espacio o clic en la barra | A | Tocar la barra |
| Parry | F | L1 | Atajo independiente; sin tarjeta en la barra |

**Barras expandibles (13/12):** barra principal centrada, sin las cuatro tarjetas **fijas** de utilidades (Parry, pociones y montura). Las pociones se pueden agregar a cualquier hueco como accesos rápidos arrastrados desde la mochila con el candado abierto: muestran `xN`, se consumen a través de `UsarItem` y no alteran habilidades ni inventario al colocarlas. Hasta 5 filas adicionales encima de la barra
(ver [interfaz](interfaz.md)).
Las barras son solo presentación: **no existe equipamiento manual ni límite de
4 habilidades por categoría**. Todas las habilidades de la clase están
accesibles, aunque no estén colocadas en una tarjeta. La primera fila conserva
sus 16 teclas, y las barras adicionales aceptan cualquier skill de la clase.
Un clic en el `+` de una casilla vacía abre automáticamente Habilidades (K), incluso sin activar ✎. Un clic sobre la fila/nombre de una skill la coloca en ese hueco y cierra K. Si K se abre normalmente, el botón «Colocar» busca la primera casilla vacía de las barras visibles (1 a 6) o muestra un aviso si no hay ninguna; no reemplaza tarjetas ocupadas ni despliega barras ocultas.
El botón lateral muestra un **candado cerrado** cuando las barras están bloqueadas: se ocultan todos los +, también los controles de filas; no se permite agregar, quitar, intercambiar ni desplazar tarjetas. **Habilidades (K) queda en modo consulta**, sin botón Colocar. Al pulsar el candado se muestra **abierto** (ámbar) y se habilitan todas las operaciones de edición desde +, K, clic derecho y arrastre. Bloquear de nuevo cancela ediciones en curso. Las habilidades colocadas siguen pudiendo ejecutarse cuando está cerrado; editar nunca lanza habilidades. Una tarjeta pide
`UsarHabilidad` como cualquier botón, y `CombatManager` sigue validando maná,
recarga, requisitos, estado y clase. Para el Summoner, la entidad invocada
sigue determinando las habilidades de su barra derivada. La recarga es por
SkillId, así que repetir una tarjeta no concede usos adicionales.

Si una habilidad de aliado se lanza sin aliado seleccionado, se lanza sobre uno mismo. Para que Tab funcione como
tecla de objetivo, la lista de jugadores de Roblox (que también usa Tab) se oculta. Moverse más de 2.5 studs durante un
casteo lo cancela en el momento.

## Enemigos e IA

```mermaid
flowchart TD
    T[Cada 0.25 s] --> V{¿vivo y puede actuar?}
    V -- aturdido --> STOP[Detenerse]
    V -- sí --> R{¿volviendo al spawn?}
    R -- sí --> HOME[Caminar al spawn]
    R -- no --> L{¿más lejos del spawn<br/>que la correa?}
    L -- sí --> RESET[Olvidar amenaza, curarse<br/>y volver]
    L -- no --> CL[Limpiar amenaza: muertos,<br/>invisibles y lejanos]
    CL --> E{¿tabla vacía?}
    E -- sí --> AG[Buscar al jugador visible<br/>más cercano en radio de agro]
    E -- no --> OBJ
    AG --> OBJ{Objetivo: provocador<br/>o más amenaza}
    OBJ -- ninguno --> IDLE[Volver si está lejos]
    OBJ -- hay --> D{¿en rango de ataque?}
    D -- no --> MOVE[Perseguir]
    D -- sí --> ATK[Mirar y atacar si la<br/>cadencia lo permite]
```

Si pierde a todos sus objetivos (murieron o se volvieron invisibles) estando herido, se **reinicia por completo**:
vuelve al spawn con vida completa y olvida los aportes. Los muñecos de práctica no generan amenaza.

Al morir, cada jugador que aportó recibe XP, oro y su propia tirada de botín — **si su aporte llega al piso**:
`EnemigosConfig.AporteMinimo`, hoy el 1% de la vida máxima del enemigo. Cuenta tanto el daño como las curas a
quienes peleaban. Sin ese piso, un golpe de 1 de daño pagaba la recompensa entera y diez alts tagueando a cada
jefe de mundo cobraban como el grupo que lo mató.

El reparto **no** es proporcional y **no** se pide estar cerca cuando el enemigo muere; las dos cosas están
decididas así a propósito y el motivo está en `docs/deuda-tecnica.md`.

Si un enemigo desaparece sin morir (una mazmorra que se limpia, un cambio de zona), su `AlDesaparecer` vuelve a
encolar la reaparición de su puesto: antes el modelo destruido se quedaba en la tabla de la IA para siempre y el
spawn quedaba vacío por el resto de la vida del servidor.

Elegir clase es gratis la primera vez. Cambiarla después solo lo pueden los probadores anotados en
`ConfigServidor`, no cualquiera con `Pruebas.Activas()`: ese flag es true para todos en el servidor publicado, y
el cambio de clase cura a tope y resetea los talentos. La cura completa queda solo para la primera elección.

## RaidBlox (jefes de mundo)

```mermaid
stateDiagram-v2
    [*] --> Activo: aparece y se anuncia<br/>a todo el servidor
    state Activo {
        [*] --> Normal
        Normal --> Furia: vida ≤ 20%
        Furia --> Normal: wipe o correa<br/>(se cura por completo)
    }
    Activo --> Derrotado: vida = 0
    Derrotado --> Esperando: botín para quienes<br/>aportaron ≥ 1%
    Esperando --> Activo: tiempo de reaparición<br/>(15 min, 45 s en Studio)
```

- **Escalado:** cada 3 s, `vida máxima = SaludBase × (1 + jugadores en 100 studs × 0.2)` (mínimo 1 jugador),
  manteniendo el porcentaje.
- **Wipe:** si mueren todos, el jefe vuelve con vida completa y sin Furia; los aportes se reinician.
- **Zonas rojas:** cada ataque de área marca el suelo antes de golpear (1.5–1.8 s). Salir del círculo evita el daño.
- **Furia (≤ 20%):** +30% de daño, ataques de área un 40% más seguidos y con un 25% menos de aviso.
- **Barra gigante** arriba de la pantalla para todos los que estén a menos de 250 studs.

| Jefe | Zona | Vida base | Ataques de área |
| --- | --- | --- | --- |
| Gólem de Obsidiana | Pruebas (Studio) | 4000 | Pisotón (alrededor, r16), Lluvia de Rocas (sobre un jugador, r9) |
| Reina Araña del Bosque | Bosque | 6000 | Nido de Veneno (sobre un jugador, r10) |

## Rarezas

| Rareza | Color | Multiplicador | Efectos secundarios | Extra |
| --- | --- | --- | --- | --- |
| Común | `#808080` | ×1.0 | — | — |
| Raro | `#0070DD` | ×1.3 | 1 | — |
| Épico | `#A335EE` | ×1.6 | 2 | Partículas y haz de luz |
| Místico | `#00F0FF` | ×2.0 | 2 | Pasiva única y haz de luz |
| Único | `#FFD700` | ×2.5 | 2 | Pasiva, aura, haz, anuncio global; solo de RaidBlox |

Efectos secundarios posibles: Crítico, Robo de vida, Regeneración de maná, Defensa, Ataque, Poder.
Pasivas: **Ejecutor** (+25% a objetivos con menos de 30% de vida), **Vampirismo** (8% del daño cura),
**Furia** (+15% de daño con menos de 50% de vida).

Los valores sorteados se guardan en el `Meta` del ítem (`Mult`, `Efecto_*`, `Pasiva`, `Aura`), así cada copia es
única y no depende de cambios futuros en la configuración.

## Botín personal

```mermaid
sequenceDiagram
    autonumber
    participant EM as EnemyManager / RaidBlox
    participant LM as LootManager
    participant C as Cliente del dueño
    participant DM as DataManager

    EM->>LM: TirarTabla(botín) por cada participante
    LM->>LM: generar rareza y Meta
    LM->>C: BotinSoltado(id, posición, info)
    Note over C: Solo el dueño ve la bolsa<br/>(con haz si es Épico o más)
    opt Único
        LM->>LM: AnuncioGlobal a todo el servidor
    end
    C->>LM: RecogerBotin(id)
    LM->>LM: ¿es suya? ¿existe? ¿está a ≤ 14 studs?
    LM->>DM: AddItem
    alt inventario lleno
        LM-->>C: "Inventario lleno" (la bolsa sigue)
    else ok
        LM-->>C: BotinRetirado(id)
    end
    Note over LM: A los 120 s se entrega sola.<br/>Si se desconecta, va al buzón<br/>(5 reintentos, el cierre del servidor espera).
```

## Remotes de la fase

| Remote | Tipo | Dirección | Validación |
| --- | --- | --- | --- |
| `UsarHabilidad` | Event (crítico) | C → S | Índice de la habilidad de su clase (1–40; solo si está en sus barras), objetivo `Model` registrado |
| `Parry` | Event (crítico) | C → S | Estado y cooldown |
| `RecogerBotin` | Event (crítico) | C → S | Id propio, distancia |
| `ElegirClase` | Function | C → S | Clase existente; solo si no tiene (salvo Studio) |
| `EquiparItem` / `DesequiparItem` | Function | C → S | Uid en su inventario / slot válido |
| `CombateEvento`, `HabilidadEstado`, `RaidBloxEstado`, `AnuncioGlobal`, `BotinSoltado`, `BotinRetirado` | Event | S → C | — |

## Probar en Studio

Al darle Play se crea el área de práctica hacia −Z del spawn:

- **2 muñecos de práctica** (−20, −110): no atacan, sirven para medir daño.
- **3 lobos** (30, −130) y **2 bandidos** (−40, −150): atacan, sueltan botín común.
- **Gólem de Obsidiana** (60, −200): RaidBlox con zonas rojas y botín Épico, Místico y Único.

Pasos:

1. Elegí una clase en el selector.
2. Tab para seleccionar un enemigo y 1–4 para atacar. Cuando un lobo muestre "¡!", apretá F para hacer parry.
3. Mientras casteás (Mago: Bola de Fuego), moverte cancela el hechizo.
4. Acercate al Gólem: aparece la barra gigante. Salí de las zonas rojas. Al 20% entra en Furia.
5. Recogé las bolsas de botín; las de rareza Épica o mayor tienen un haz de luz.
6. Para equipar un ítem, usá la Mochila (I). Desde la barra de comandos (vista de Servidor):
   `game.ServerStorage.RaidBloxDebug:Invoke("EquiparItem", "<Uid>")` (el Uid sale de `Invoke("Ver")`).
## Animaciones y efectos visuales

El servidor no anima nada: al resolver una habilidad manda a los jugadores cercanos un `CombateEvento` de tipo
`Accion` (id de la habilidad, objetivo, centro y radio del área, y a quiénes alcanzó). También manda `Casteo` (con la
duración) y `CasteoFin`. Los ataques de los enemigos llegan como la acción `AtaqueNpc`, y su aviso "¡!" hace que
levanten el arma antes de golpear.

`VisualesCombate` (cliente) dibuja todo según `Configs/VisualConfig`:

| Campo | Qué hace |
|---|---|
| `Anim` | Animación por código (Motor6D.C0 de brazos y torso, R15 y R6): Tajo, Golpe, Estocada, Pesado, Giro, Grito, Pisotón, Guardia, Lanzar, Bendecir, Disparo, Zarpazo. |
| `AnimCasteo` | En bucle mientras castea: Conjurar, Apuntar, Rezo. |
| `AnimacionId` | Opcional: una animación subida desde el Animation Editor reemplaza a la de código. |
| `Arma` | Estela del arma durante el golpe. |
| `Proyectil` | Orbe, Flecha o Espina que viaja hasta el objetivo; al llegar, el impacto. |
| `Impacto` | Chispas, Explosión, Veneno, Hielo, Raíces, Curación o Escudo sobre cada alcanzado. |
| `Area` | Onda, Meteoro, Lluvia de flechas, Torbellino, Aura o Humo. |
| `Haz` | Rayo de luz al objetivo (curas, provocación). |
| `Casteo` | Círculo mágico bajo los pies mientras castea. |

Además, quien recibe daño parpadea en blanco. Las partículas usan solo texturas que trae Roblox (`rbxasset://`), y
todos los efectos son locales y se borran solos.

## Modo apuntado (mira)

Hay dos formas de elegir a quién le pegás. Arranca en el modo de siempre y la
mira es optativa: se prende y apaga con el botón **🎯 Mira** o con **Q** (clic
en el stick derecho del joystick).

- **Apuntado**: mira en el centro, cámara sobre el hombro y
  el personaje mira hacia donde mira la cámara. **Clic izquierdo** = ataque
  básico; 1-4 = habilidades. El mouse se suelta solo al abrir una ventana o
  escribir, y mientras tengas apretado **Alt** o **Ctrl** (así también podés tocar
el botón 🎯 Mira para apagarla). La mira se pone roja sobre un
  enemigo (verde sobre un aliado) y muestra una X al pegar.
- **Objetivo** (el de siempre): con Tab o clic.

El cliente solo manda el **punto del mundo bajo la mira**; el servidor decide
(`resolverApuntado` en `CombatManager`):

| Habilidad | En modo apuntado |
| --- | --- |
| Enemigo, cuerpo a cuerpo (rango ≤ 10) | todos los enemigos en un cono de 120° hacia la mira |
| Enemigo, a distancia | el primer enemigo a menos de 4 studs de la línea de la mira y dentro del rango; si no hay nadie, no se lanza (no gasta maná) |
| Aliado | el primer aliado en la línea de la mira; si no hay, sobre vos |
| Área sobre un objetivo | centrada en el punto de la mira, hasta el rango de la habilidad |
| Propio / área alrededor tuyo | igual que siempre |

Los 4 studs de tolerancia (`ClassConfig.ToleranciaMira`) son la ayuda para
apuntar, también para joystick. Con un casteo, al terminar se mantiene el
objetivo del comienzo si sigue valiendo.

## Esquiva y fallo (Fase 7)

Antes de cada golpe directo (habilidad de daño o golpe de un NPC) el servidor
tira dos veces (`CombatManager.evitado`):

- **Fallo:** si el objetivo tiene más nivel, 4% por nivel de diferencia (tope
  25%). Vale para físico y mágico. Se ve "¡FALLO!".
- **Esquiva:** solo golpes físicos. Base 3% (Asesino 8%, Arquero 6%, Druida
  4%; enemigos 2%) + 0,3% por punto de Agilidad del equipo, tope 30%. Se ve
  "¡ESQUIVADO!".

No se esquivan los daños en el tiempo ni las zonas rojas de los jefes (de esas
hay que salir). Los números están en `ClassConfig` (`Esquiva*`, `Fallo*`).

## Mago Elemental: autorización por elemento (13/12)

Detalle completo en `docs/mago-elemental.md`. Lo que cambió en el motor:

- `intentarHabilidad`: si la clase es elemental (`ClassConfig.Clases[x].Elemental`),
  antes de cobrar nada se llama `ReglasElementales.Autoriza` con el elemento
  del **perfil** (`DataManager.EstadoElemental`). Sin consagración o con una
  habilidad de otro elemento, se rechaza con su motivo. Vale para toda vía de
  entrada (`UsarHabilidad`, `IntentarPorId`, mando), porque todas pasan por ahí.
- El casteo guarda `GenElemental`; `completarCasteo` lo revalida y cancela
  («Cambiaste de elemento: se canceló el hechizo.») si la generación cambió.
- Elementos de daño nuevos: `Aire`, `Tierra`, `Agua`, `Vida`, `Muerte`
  (`HabilidadTipos.Elemento`), con la misma resistencia `Resistencia<Elemento>`
  de siempre. Los de las demás clases no cambiaron.
- API nueva (retrocompatible): `CombatManager.CancelarCasteo`,
  `PurificarUno`, `ProbabilidadCritico`, `DosisVeneno`, y `ConsumirVenenos`
  con un nombre de veneno opcional (`EfectosCombate.ExtraerVenenos` igual).

## Paladín: impacto resuelto, bloqueo, redirección y resurrecciones (13–14/12)

Detalle completo en `docs/paladin.md` (§3 tiene el orden efectivo). Lo que cambió en el motor,
retrocompatible para las demás clases:

- `aplicarDanio` recibe un 8.º parámetro opcional `origen` (id del golpe original) y emite
  `CombatManager.ImpactoResuelto` **una vez por golpe**, también en las salidas tempranas
  (Invulnerable, Parry, bloqueo o absorción total), con daño a vida, bloqueado, absorbido,
  redirigido, parry, prevenido e inmune. `DanioAplicado` sigue igual.
- Modificador nuevo `Bloqueo` (después de `Recibido`, antes de `Absorber`; solo con fuente).
- `RegistrarRedireccion(fn)`: una parte del golpe va a otro combatiente antes de las
  mitigaciones; la porción lleva `origen` y no se vuelve a redirigir.
- `FijarRecurso(c, fraccion)`: fija el maná a una fracción del máximo (revive).
- Resurrecciones: coordinador único `Systems/Combate/Resurrecciones.luau` (DeathId,
  reserva con token, `LoadCharacterAsync`). El Chatarrero lo usa; no hay otro registro.

## Muerte, resurrección y reaparición (14/12)

Una sola autoridad: `Systems/Combate/Resurrecciones.luau`, sobre la máquina de estados pura
`Modules/ReglasVida.luau` y el orquestador puro `Modules/CoordinadorVida.luau`. Es el único
código del juego que llama a `LoadCharacterAsync` (regla estática 22). Los tiempos están en
`Configs/ReaparicionConfig.luau`.

### Inventario de la auditoría (antes de este cambio)

| Ruta | Qué hacía | Ahora |
|---|---|---|
| Roblox (`CharacterAutoLoads`, `RespawnTime` 5 s) | Aparición y reaparición automáticas | Apagado en `Main` antes de requerir sistemas |
| `Resurrecciones.Revivir` | `LoadCharacterAsync` del Paladín y el Chatarrero | Por el coordinador, con validación final |
| `AntiCheat` (vuelo reiterado) | `LoadCharacterAsync` suelto | `Resurrecciones.Forzar` (enganche `SetReaparecer`) |
| `AdminManager` «Revivir» | `LoadCharacterAsync` suelto | `Resurrecciones.Forzar` |
| `ArchitectWarManager` (inicio y entrada) | `LoadCharacterAsync` suelto | `Resurrecciones.Forzar` + política rápida |
| `ArenaManager` | Dependía del reaparecer de 5 s | Política rápida en partida |
| `MazmorraManager` (grupo caído) | Dependía del reaparecer de 5 s | `Resurrecciones.Acortar` a 5 s |
| `CombatManager` (`Murio`, `JugadorListo`) | Señales; registro del combatiente | Sin cambios; el coordinador las escucha |

### Política

| Situación | Tiempo / regla |
|---|---|
| Primera aparición | Al cargar el perfil (`PerfilCargado`); nunca dos aunque se dispare dos veces |
| Ventana de resurrección | 120 s (`Ventana`) |
| Guardia de los Caídos | Hasta +30 s (`ExtraMax`): 150 s |
| «Reaparecer ahora» | Desde los 5 s (`VoluntariaTras`); no con una resurrección reservada o en curso |
| Vencimiento | Reaparece solo; si hay una reserva vigente espera como mucho 10 s más (`EsperaReservaMax`) |
| Arena (en partida) y Guerra (con equipo) | 5 s (`Rapida`), sin resurrección, como antes |
| Mazmorra con el grupo entero caído | Reaparece a los 5 s en la entrada de la sala, como antes |
| Reset del personaje | Es una muerte más: misma ventana, mismos 5 s; no esquiva nada |
| Desconexión o teleport a otro place | La caída se pierde (no se persiste); toda operación en curso queda obsoleta y quien la pidió recibe el fallo enseguida |
| Reservas sobre una misma muerte | Como mucho 3 (`MaxReservas`): nadie retiene a otro empezando y cortando casteos |
| Posición de la muerte | La última validada por el AntiCheat si la del personaje se aleja más de 12 studs (`DesvioPosicionMax`) |
| Forzada sin perfil cargado | Rechazada: el personaje llega con la primera aparición |
| El coordinador no arranca | `Main` llama a `Resurrecciones.Emergencia()`: vuelve la reaparición automática de Roblox |

### Estados y transiciones

`SinPersonaje → Apareciendo → Vivo → Caido → (Reviviendo | Reapareciendo) → Vivo`.
`Reservado` se deriva de la caída (Caido con reserva vigente). Las caídas terminan en
`Consumida` (resucitada) o `Invalida` (reapareció, salió, venció, falló, modo sin resurrección).
Forzada (admin, anticheat, inicio de partida) sale de Vivo, Caido o SinPersonaje.

### Exclusión mutua

Cada jugador tiene un solo permiso de carga (`Carga`) y una `Generacion` que sube en cada
operación. Además, nunca hay dos `LoadCharacterAsync` en vuelo para el mismo jugador: una
carga nueva espera a que vuelva la anterior, aunque esta haya perdido el turno (con un techo
de 50 s para una llamada que no vuelve nunca). Solo la operación vigente confirma o falla: el resultado de una vieja (otra la
reemplazó tras `TimeoutCarga` = 25 s, el jugador salió) se descarta. Revivir toma el permiso
y pasa la caída a Reviviendo en el mismo paso; cualquier otra carga invalida la caída, así
que después de reaparecer no se puede resucitar esa muerte. El permiso se suelta en éxito,
error, tiempo agotado y salida.

### Secuencia de una carga

TomarCarga → `LoadCharacterAsync` → ¿sigue vigente? → esperar al combatiente (≤ 8 s) →
validación final (conectado, personaje esperado, combatiente de ese personaje, Humanoid
presente y vivo, misma operación, mismo DeathId) → restaurar (vida, recurso, lugar) sin ceder
el hilo → confirmar. El resultado llega exactamente una vez (`AlTerminar`).

### Fallos

- `LoadCharacterAsync` falla, el combatiente no aparece, aparece muerto o es otro personaje:
  la operación falla, la muerte deja de ser resucitable y reaparece en 3 s (`Recuperacion`).
- Primera aparición fallida: reintenta a los 3 s.
- Carga colgada más de 25 s: pierde el turno en el siguiente pulso y quien la pidió recibe
  el fallo en ese momento (reembolsos); su resultado tardío se descarta.
- Registro tardío de un personaje sin carga en curso: cuenta como vivo si está vivo; si
  llegó muerto, queda caído y reaparece en 3 s (nunca «vivo» con el cuerpo muerto).
- El pulso del servidor corre protegido: un error no deja a nadie muerto para siempre.

### Lugar de regreso

Solo la posición anotada por el servidor al morir. Vuelve ahí si está por encima del límite
del mapa, hay suelo sólido (no agua ni etiqueta `SinReaparicion`), hay 6 studs libres arriba y
es la misma instancia; si no, queda en el punto de reaparición del mundo.

### Resultados (14/12)

`vida-reglas.spec.luau` (11 pruebas) y `coordinador-vida.spec.luau` (20, con un
planificador falso que reproduce las carreras) cubren los casos 1–26 y 29–30 de la orden.
El 24 (recargas largas) lo garantizan el contrato de `cobrar` y la regla 22 (el coordinador
no toca recargas); el 25 (cambio de clase) depende de `LibroCobros`, que no devuelve a otra
clase. El 27 (cámara) y el 28 (espectador sin compañeros) son de cliente y quedan para
Studio. Regla 22 y contratos de `Revivir`, `comprobar`, `alMorir` y `revivir` del Paladín.
22 mutaciones detectadas, entre ellas: guarda del DeathId, exclusión mutua, una sola
`LoadCharacterAsync` en vuelo, éxito con el combatiente muerto, doble devolución, reaparecer
estando vivo, pérdida de la extensión, resucitar después de reaparecer y dos cargas sobre
una misma muerte.

### Revisión de seguridad independiente (14/12)

Sobre `44a4845`: ningún camino a dos cargas confirmadas, a resucitar dos veces una muerte ni
a revivir a un vivo. 13 hallazgos en los bordes, corregidos 12: posición de la muerte tomada
del cliente (ahora la validada por el AntiCheat); punto único de falla en el arranque
(`Emergencia`); llegada por teleport que no esperaba la carga del perfil; mazmorra que
reubicaba a un revivido; forzada sin perfil; aparición externa muerta marcada viva; carga
colgada sin aviso y con riesgo de dos llamadas en vuelo; estado de muerte público (ahora por
el remote `EstadoVida`, solo al dueño); reembolso del Paladín con resultados en el mismo
hilo; reservas sin tope y la del Chatarrero colgada; pulso sin protección; forzada del
AntiCheat rechazada en silencio; interfaz (sigilo, foco del mando, «Has muerto» a un vivo
forzado); conexiones `Died` de personajes viejos. Queda abierto: espectar con
`StreamingEnabled` (ver deuda técnica).

### Guion de Roblox Studio (PENDIENTE, no ejecutado)

Con Test → Clients and Servers, 3 jugadores (A Paladín, B Chatarrero, C el que muere) y otra
corrida con una Party de 5:

1. Entrar: ninguno queda en negro; F9 sin errores de `Resurrecciones`.
2. C muere por un enemigo: pantalla «Has muerto», temporizador 120, «Reaparecer ahora» con
   cuenta de 5.
3. C muere por caída al vacío y por reset: misma pantalla, una sola muerte.
4. A castea `PALADIN_013` sobre C: «A (Paladín) está intentando resucitarte», «Reaparecer
   ahora» bloqueado; C vuelve con 40 % de vida y maná, en el lugar de la caída.
5. A y B a la vez sobre C: solo uno lo revive; al otro se le devuelve el costo.
6. C pulsa «Reaparecer ahora» mientras A castea: rechazado; al cancelar A, habilitado.
7. C deja vencer los 120 s: reaparece solo en el spawn.
8. Guardia de los Caídos sobre C y C muere: temporizador 150.
9. Party de 5, cuatro caídos: `PALADIN_026` revive a los 4; con uno desconectado, revive 3.
10. «Espectar Party»: cambia entre compañeros vivos con ◀ ▶ / Q E / cruceta; sin compañeros,
    el botón lo dice; al revivir, la cámara vuelve al propio personaje.
11. Arena y Guerra: reaparece a los 5 s como antes; mazmorra con el grupo caído: reaparecen
    en la entrada.
12. Recargas largas del revivido y del Paladín intactas tras revivir y reconectar.
13. Mouse, táctil y mando; resoluciones y `UIScale`.
