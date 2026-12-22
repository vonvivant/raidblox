# Combate, clases, RaidBlox y rarezas

Combate **tab-targeting** 100% decidido en el servidor. El cliente solo pide "usar la habilidad N sobre este
objetivo" o "parry"; el servidor valida estado, cooldown, maná, rango y aplica los efectos.

## Módulos

| Módulo | Lado | Responsabilidad |
| --- | --- | --- |
| `ClassConfig` | Compartido | 14 clases. Cinco con cuatro habilidades (Tanque, Guerrero, Mago, Druida y Buffer). Ocho con 30 en cuatro barras: [Asesino](asesino.md), [Arquero](arquero.md), [Chatarrero](chatarrero.md), [Summoner](summoner.md), [Bardo y Bufón](bardo-bufon.md), [Paladín](paladin.md), [Geómetra](geometra.md) y [Sanador](sanador.md). El [Mago Elemental](mago-elemental.md) tiene 80, diez por elemento. |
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
| Healer | Sanador | [30 técnicas](sanador.md) | Cura, maná, purificación, protección y resurrección de Party |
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

## Geómetra: cobro compuesto y desvío de proyectiles (20/12)

Detalle completo en `docs/geometra.md`. Lo que cambió en el motor, y nada más:

- `CombatManager.CobrarCompuesto(c, {{Id, Veces}})`: cobra de una vez varios usos de
  habilidades del propio catálogo (la construcción rápida: n × 001 + n × 004). Todo o nada
  y sin ceder el hilo: el jugador tiene que poder actuar (vivo, en reposo, sin GCD, sin
  silencio ni control), ninguna en recarga y el maná alcanza para la **suma** de los
  costos efectivos. Recién entonces cobra cada uso como si se hubiera lanzado (maná,
  recarga, libro de cobros) y pone el GCD. Nunca más barato que lo manual.
- `ProyectilesManager.RegistrarDesvio(fn)`: antes de aplicar un proyectil que puede
  impactar, cada desviador registrado (bajo `pcall`) puede frenarlo sin aplicar nada (la
  Refracción de Trayectorias).
- Todo lo demás del Geómetra entra por lo que ya existía: `RegistrarEspecial` con
  `ResuelveEspecial`, `AplicarEfecto`, `DarEscudo`, `RegistrarModificadores`,
  `RegistrarBarrera`, `Resurrecciones`.
- Cierre funcional (20/12, noche): `publicarEfectos` muestra como **Sangrado** un daño en
  el tiempo cuyo tipo (`Veneno`) empieza con «Sangrado» (el Sangrado Vectorial del
  Geómetra, el `Sangrado` del Summoner). Antes salía «Veneno» en la lista de efectos. Solo
  cambia la etiqueta: el tipo sigue sirviendo de tope de acumulación y, como todo daño con
  tipo, el Festín de los Mil Venenos del Asesino lo puede detonar (decisión pendiente del
  dueño, `docs/deuda-tecnica.md`).
- La ralentización (`AplicarFactorVelocidad`) no se publica entre los `Efectos`: se ve en
  el `WalkSpeed`. La QA del Geómetra la mide ahí.
- `Desplazamiento.LugarSeguro`: la caja del cuerpo en el destino sigue centrada en la raíz,
  pero se recorta la parte que bajaría del suelo del destino (0,1 studs de holgura). Con un
  cuerpo de 6 studs o más rozaba el piso y rechazaba destinos llanos.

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
| `MazmorraManager` (grupo caído) | Dependía del reaparecer de 5 s | `Resurrecciones.CaidaTotal` (5 s y reservas imposibles canceladas) o `Resurrecciones.DerrotaDeInstancia` (15/12) |
| `CombatManager` (`Murio`, `JugadorListo`) | Señales; registro del combatiente | Sin cambios; el coordinador las escucha |

### Política

| Situación | Tiempo / regla |
|---|---|
| Primera aparición | Al cargar el perfil (`PerfilCargado`); nunca dos aunque se dispare dos veces |
| Ventana de resurrección | 120 s (`Ventana`) |
| Guardia de los Caídos | Hasta +30 s (`ExtraMax`): 150 s |
| «Reaparecer ahora» | Desde los 5 s (`VoluntariaTras`); no con una resurrección reservada o en curso |
| Vencimiento | Reaparece solo; si hay una reserva tomada **antes** del vencimiento que todavía se puede completar, espera como mucho 10 s más (`EsperaReservaMax`); ver «Reservas y vencimiento» |
| Arena (en partida) y Guerra (con equipo) | 5 s (`Rapida`), sin resurrección, como antes |
| Mazmorra con el grupo entero caído | Reaparece a los 5 s en la entrada de la sala, como antes; se cancelan las reservas que ya no se pueden completar (ver «Mazmorras: caída total y derrota») |
| Mazmorra derrotada (sin intentos o sin tiempo) | Ninguna muerte de esa instancia se resucita; reservas canceladas con aviso; reaparece a los 5 s fuera de ella |
| Reset del personaje | Es una muerte más: misma ventana, mismos 5 s; no esquiva nada |
| Desconexión o teleport a otro place | La caída se pierde (no se persiste); toda operación en curso queda obsoleta y quien la pidió recibe el fallo enseguida |
| Reservas sobre una misma muerte | Como mucho 3 (`MaxReservas`): nadie retiene a otro empezando y cortando casteos |
| Posición de la muerte | La última validada por el AntiCheat si la del personaje se aleja más de 12 studs (`DesvioPosicionMax`) |
| Forzada sin perfil cargado | Rechazada: el personaje llega con la primera aparición |
| El coordinador no arranca | `Main` llama a `Resurrecciones.Emergencia()`: vuelve la reaparición automática de Roblox |

### Estados y transiciones (`ReglasVida.Transiciones`)

Todo cambio de estado pasa por una sola función que rechaza lo que no está en la tabla:

| Desde | Hacia |
|---|---|
| SinPersonaje | Apareciendo (primera), Reapareciendo (forzada con perfil), Vivo / Caido (aparición externa) |
| Apareciendo | Vivo, SinPersonaje (falló: reintenta) |
| Vivo | Caido (muerte), Reapareciendo (forzada), Vivo (idempotente) |
| Caido | Reviviendo, Reapareciendo (voluntaria, vencimiento, forzada), Vivo / Caido (aparición externa) |
| Reviviendo | Vivo, Caido (falló) |
| Reapareciendo | Vivo, Caido (falló) |

`Reservado` se deriva de la caída (Caido con reserva vigente). Las caídas terminan en
`Consumida` (resucitada) o `Invalida` (reapareció, salió, venció, falló, modo sin
resurrección); las dos son terminales: nada las saca de ahí. Cada muerte tiene un DeathId del
servidor atado a la generación y al personaje que murió; una operación de resurrección lleva
ese DeathId y esa generación, y se comprueban al reservar, al iniciar, al validar y al
confirmar. Una muerte vieja nunca reemplaza a una nueva.

### Reservas y vencimiento (orden del 15/12, 18:31)

Antes, `ReglasVida.Motivo` rechazaba toda resurrección con `ahora >= Vence`: un Paladín que
empezaba el casteo en el segundo 119 y terminaba en el 121 perdía la resurrección (y el
vencimiento esperaba esa reserva para nada). Ahora hay **dos autorizaciones distintas**:

| Autorización | Regla | Dónde |
|---|---|---|
| **Crear** una reserva nueva | `ahora < Vence` (en el segundo exacto de `Vence` ya no) | `ReglasVida.Resucitable` / `PuedeReservar`, `ReglasVida.Reservar` |
| **Completar** una reserva existente | `ahora < limite`, con `limite = min(ReservaHasta, Vence + EsperaReservaMax)`, solo si `ReservadaEn < Vence` | `ReglasVida.LimiteReserva`, `ReglasVida.Motivo("Revivir")` |

- La reserva guarda cuándo se tomó (`Caida.ReservadaEn`). Una reserva con `ReservadaEn >= Vence`
  (la API no la crea) nunca se extiende: su límite es `min(ReservaHasta, Vence)`.
- Todos los bordes son estrictos y coinciden con el vencimiento del token
  (`ReservaHasta <= ahora` = vencido): con `Vence` = 120 y espera 10, se completa en 129,5 y
  no en 130, aunque el token dure más.
- **Token vencido:** se rechaza antes y después de `Vence` (`SinReserva` antes, `Vencida`
  después); la caída no se consume y el pulso reaparece al jugador en el mismo instante.
- El vencimiento solo espera mientras exista una reserva **completable** (o una resurrección ya
  cargando), como mucho `EsperaReservaMax`. En modos sin resurrección (Arena, Guerra, mazmorra
  caída) nada posterga la reaparición.
- Nada más se alarga: sin reserva, el jugador reaparece justo en `Vence`. No se crean reservas
  nuevas durante la espera, así que nadie encadena reservas para retener a otro.
- Siguen igual: el token del servidor, el DeathId y la generación, la instancia, la distancia
  y el destinatario que revalida el Paladín al terminar el casteo, el tope de 3 reservas, y los
  reembolsos del Paladín (una vez) y del Chatarrero (recarga de 20 min si no vuelve nadie).
- La Guardia de los Caídos (`PALADIN_023`) lleva la ventana a 150 s: reservar en el 149 y
  terminar en el 151 vale; reservar en el 150 no; terminar en el 160 o después no.

Cuando la ventana ya venció y la resurrección todavía está terminando, la pantalla de muerte
muestra «Terminando la resurrección…» en lugar de «0 s».

### Modelo de concurrencia: operación lógica e invocación física

- **Operación lógica** (`Vida.Carga`, `ReglasVida`): qué se pidió (primera, revivir,
  voluntaria, vencimiento, forzada), con su generación, plazo (`TimeoutCarga` = 25 s) y
  resultado. Puede vencer, fallar o quedar obsoleta.
- **Invocación física** (`CoordinadorVida.Fisicas[jugador]`): la llamada real a
  `LoadCharacterAsync`, con id, operación, inicio, pendiente/finalizada, cancelada y personaje
  obtenido. Queda pendiente hasta que Roblox devuelve.

**Garantía (single-flight):** nunca hay más de una invocación física pendiente por jugador.
Ninguna carga nueva (revivir, reaparecer, vencimiento, admin, anticheat, primera aparición)
empieza mientras haya una pendiente, sin excepciones por tiempo. La marca la suelta solo la
invocación dueña, y solo cuando vuelve (también si lanza un error). Contratos de la regla 22
y 15 escenarios en `coordinador-fisica.spec.luau` lo comprueban, con cargas de 26, 49, 51 y
80 s y una que no vuelve nunca: en todos, como mucho una llamada por jugador.

### Timeout de una carga

1. La operación lógica falla (`Tiempo`) y quien la pidió se entera una sola vez (reembolsos).
2. La invocación física sigue identificada como pendiente y cancelada; no se suelta.
3. El jugador queda caído y nada nuevo arranca hasta que la física vuelva.
4. Si la física no vuelve en `CargaIrrecuperable` (90 s), se pide recuperar la sesión una sola
   vez: en Roblox, `Player:Kick` con un aviso para volver a entrar. Roblox no permite cancelar
   una `LoadCharacterAsync` en curso, así que la única recuperación que no rompe la exclusión
   es una sesión nueva (ProfileStore suelta el perfil al salir). Si a la vez hay más de 3
   cargas colgadas en el servidor (`MaxColgadasParaExpulsar`), la que falla es la plataforma:
   no se expulsa a nadie, se abre un único incidente de plataforma (ver «Incidentes de
   plataforma») y se sigue esperando sin superponer.
5. Si una operación vencida todavía no la cerró el pulso y alguien pide otra carga, `Cargar` la
   cierra primero con su resultado (nunca queda sin avisar).

### Incidentes de plataforma

Antes, con más de 3 cargas colgadas, cada pulso (0,5 s) registraba `PlataformaCaida` y sumaba
`ExpulsionesEvitadas` por cada jugador: cientos de eventos y una métrica inflada por episodio.
Ahora el coordinador lleva un registro de incidentes con estado:

| Estado | Cuándo | Qué se registra |
|---|---|---|
| `Normal` | `MaxColgadasParaExpulsar` (3) cargas colgadas o menos, sin episodio | Nada |
| Inicio (pasa a `IncidenteActivo`) | 4 o más colgadas a la vez | `IncidentePlataformaIniciado`, una vez |
| `IncidenteActivo` | Mientras sigan siendo 4 o más | `IncidenteAfectado` una vez por invocación; `IncidentePlataformaPersiste` cada `DiagnosticoIncidente` (30 s) |
| `Estabilizando` (15/12, 19:37) | Bajaron a 3 o menos: observación de `EstabilidadIncidente` (20 s) | `IncidentePlataformaPersiste` cada 30 s (con `Estabilizando=true`); si vuelven a ser 4 o más, **sigue el mismo episodio** (`Reactivaciones` +1, sin otra apertura) y la calma se reinicia |
| Recuperado (vuelve a `Normal`) | 3 o menos durante 20 s seguidos | `IncidentePlataformaResuelto` una vez, con duración, afectados, máximo y reactivaciones; queda en `UltimoIncidente` |

Antes de la orden de las 19:37 el episodio se cerraba apenas bajaba a 3; si el número oscilaba
alrededor del umbral, se abrían y cerraban episodios seguidos.

- Durante el incidente no se expulsa a nadie y cada jugador conserva su bloqueo físico.
- Durante la observación siguen protegidas las cargas que ya eran del episodio. Una carga que
  cumple 90 s recién durante la observación (con 3 o menos colgadas) no es del episodio: recibe
  la política normal (una expulsión con aviso).
- Cerrar un incidente no suelta ningún bloqueo físico; ninguna métrica cuenta dos veces por la
  observación o las reactivaciones.
- Un incidente nuevo, después de uno resuelto, es otro episodio con su propio número.
- El episodio guarda solo números de invocación (ninguna referencia a jugadores); quien sale se
  libera como siempre (`Olvidar`) y eso puede cerrar el episodio.
- Al cerrarse (tras los 20 s de calma), las cargas que sigan colgadas (como mucho 3) vuelven a
  la regla normal: se pide recuperar cada sesión una vez, nunca dos (marca `Avisada`).
- Los inicios, los diagnósticos periódicos y los cierres salen por `warn` en el servidor.
- No cambiaron los tiempos (`CargaIrrecuperable` 90 s, `TimeoutCarga` 25 s) ni la exclusión.

### Mazmorras: caída total y derrota (15/12, 19:37)

Antes, `MazmorraManager` solo llamaba a `Acortar`: una reserva tomada antes podía demorar hasta 10
s la reaparición rápida, y en una derrota la muerte seguía siendo resucitable hasta que el veto la
rechazaba al validar.

| Caso | Qué hace | Dónde |
|---|---|---|
| Queda alguien vivo | Nada cambia: las resurrecciones siguen como siempre | `revisarCaida` sale antes |
| Cae el grupo entero y quedan intentos | Reaparición a los 5 s; se cancelan **solo** las reservas cuyo reanimador ya no puede terminar (muerto, desconectado o fuera de la instancia) y se le avisa. La muerte sigue siendo la misma (DeathId) | `Resurrecciones.CaidaTotal` |
| Derrota definitiva (sin intentos o sin tiempo) | Las muertes de **esa** instancia pasan a `Invalida` (mismo DeathId), se cancelan sus reservas, se avisa una vez a cada reanimador con los nombres, y reaparecen a los 5 s fuera de la instancia | `Resurrecciones.DerrotaDeInstancia` |

- **Resurrección ya cargando** cuando llega la derrota: no se cancela con otra carga. Queda
  invalidada lógicamente; cuando la física vuelve, la validación final la rechaza (`OtraMuerte`),
  quien la pidió recibe su resultado una vez (y su reembolso) y el jugador reaparece por la
  recuperación, de a una carga. Si la física ya había vencido, se reconcilia sin consumir la
  muerte. Nunca se restaura el lugar dentro de la instancia derrotada.
- **Reembolsos:** los hace quien reservó, como siempre y una sola vez: el Paladín al terminar el
  casteo sin poder revivir (`devolverTodo`), el Chatarrero en `AlTerminar(false)`. La derrota no
  reembolsa por su cuenta ni toca recargas (contrato estático).
- No toca caídas consumidas, caídas de otra instancia ni a los vivos; anular dos veces no avisa
  ni mueve el vencimiento de nuevo.
- Reglas puras: `ReglasResurreccion.Cancelar`, `ReglasVida.CancelarReserva`,
  `ReglasVida.AnularResurreccion`; coordinador: `CancelarReserva`, `AnularResurreccion`
  (eventos `ReservaCancelada` y `ResurreccionAnulada`).
- Un cliente que insiste con «Reaparecer ahora» (5 por segundo) mientras su carga está
  pendiente suma en `CargasRechazadas`, pero `CargaRechazada` se registra una vez por invocación
  (el total va en `CargaFisicaFinalizada.Rechazos`): no puede llenar el registro de 200 eventos.

### Métricas del coordinador

`Resurrecciones.Diagnostico()` devuelve `Metricas`, el estado del `Incidente` (`Normal`,
`IncidenteActivo` o `Estabilizando`), `IncidenteAbierto` (con `CalmaDesde` y `Reactivaciones`),
`UltimoIncidente` y los últimos 200 eventos.

| Métrica | Definición exacta |
|---|---|
| `CargasIniciadas` | Invocaciones físicas lanzadas (llamadas a `LoadCharacterAsync`, envueltas o no) |
| `CargasTerminadas` | Invocaciones físicas que volvieron, bien o mal |
| `CargasFallidas` | De las que volvieron, las que fallaron o lanzaron un error |
| `Pendientes` | Invocaciones físicas pendientes ahora, en todo el servidor |
| `MaxSimultaneasPorJugador` | El máximo visto de invocaciones físicas pendientes de un mismo jugador (debe ser 1) |
| `ViolacionesInvariante` | Veces que se lanzó una física con otra pendiente (debe ser 0) |
| `Vencidas` | Operaciones lógicas cerradas por `TimeoutCarga` |
| `Obsoletas` | Operaciones cerradas como obsoletas (reemplazadas, desconexión) |
| `DuracionTotal` / `DuracionMax` | Suma y máximo de duración de las invocaciones que volvieron |
| `DuracionMaxColgada` | La mayor antigüedad vista de una invocación **todavía pendiente** |
| `ExpulsionesSolicitadas` | Llamadas efectivas a `SesionIrrecuperable` (`Player:Kick`): una por invocación (antes `SesionesIrrecuperables`) |
| `ExpulsionesEvitadas` | Invocaciones colgadas que no se expulsaron por estar en un incidente: una por (episodio, invocación) |
| `IncidentesIniciados` / `IncidentesResueltos` | Episodios de plataforma abiertos y cerrados |
| `JugadoresAfectados` | Invocaciones colgadas dentro de un episodio: una por (episodio, invocación), aunque ya se hubiera pedido su expulsión |
| `CargasRechazadas` | Pedidos de carga rechazados por `Ocupado` (física pendiente o reconciliando) |
| `Reintentos`, `ResurreccionesOk`, `ResurreccionesFallidas`, `AparicionesExternas`, `Reconciliadas`, `RecuperacionesFallidas`, `ErroresPulso`, `ErroresCarga` | Sin cambios |

**Límite real de la plataforma:** en la misma sesión no se puede garantizar a la vez la
recuperación y que nunca haya dos cargas superpuestas. Se eligió la exclusión: un jugador cuya
carga no vuelve no recibe otra encima; en el peor caso se lo expulsa con aviso a los 90 s.

### Respuesta tardía y reconciliación

Cuando una invocación vuelve después de que su operación quedó obsoleta: suelta su marca,
su operación ya no confirma, ni consume la muerte, ni restaura vida o recurso, ni reembolsa
otra vez. Como Roblox pudo haber creado un personaje igual, se reconcilia lo que hay en
`player.Character`: si es ese personaje, con su combatiente y vivo, se incorpora como vivo
(una reaparición más, sin bonus); si no, queda caído y reaparece en `Recuperacion`. Si la
reconciliación misma falla, queda caído con recuperación (sin otra física encima). Mientras una
física está pendiente **o se está reconciliando su resultado**, el jugador está ocupado: ninguna
carga nueva arranca, el pulso no lo toca y un `JugadorListo` suelto no decide nada. La
reconciliación anota la `Version` del estado antes de esperar al combatiente y descarta su
resultado si algo cambió mientras tanto; si el personaje ya no es el del jugador, no informa
nada. Todo lo que sigue a la vuelta de la física corre protegido: un error falla la operación
(`Error`) con su resultado, nunca la deja colgada.

### Secuencia de una carga

TomarCarga → invocación física → la física vuelve (y se suelta) → ¿sigue vigente? (si no,
reconciliación) → esperar al combatiente (≤ 8 s) → validación final (conectado, personaje
esperado, combatiente de ese personaje, Humanoid presente y vivo, instancia correcta en una
resurrección, misma operación, mismo DeathId y generación, sin otra física) → restaurar
(vida, recurso, lugar) sin ceder el hilo → confirmar. El resultado llega exactamente una vez.

### Fallos

- `LoadCharacterAsync` falla o lanza un error, el combatiente no aparece, aparece muerto, es
  otro personaje o está en otra instancia: la operación falla, la muerte deja de ser
  resucitable y reaparece en 3 s (`Recuperacion`).
- Primera aparición fallida: reintenta a los 3 s, de a una (serializado por la física).
- Registro tardío de un personaje sin carga en curso: cuenta como vivo si está vivo; si
  llegó muerto, queda caído y se recupera.
- El pulso del servidor corre protegido: un error no deja a nadie muerto para siempre.

### Recuperación de emergencia (modo degradado)

`Resurrecciones.Init` tiene dos fases: primero prepara todo lo que puede fallar (conexiones,
remotes, enganches) sin cargar a nadie; recién su último paso enciende el coordinador y
registra a los jugadores de a uno, protegido (un error con uno no deja a los demás sin
personaje; el pulso reintenta con quien haya quedado afuera). Si algo
falla antes, `Main` llama a `Resurrecciones.Emergencia()`, que solo se activa si el
coordinador no está activo y no tiene ninguna operación ni invocación propia en curso: entonces
vuelve la reaparición automática de Roblox (sin ventana de resurrección, sin «Reaparecer
ahora», sin revives) y lo avisa fuerte. Si hubiera cargas propias en curso, no se activa (se
registra y hay que reiniciar el servidor). El autodiagnóstico informa el estado del sistema de
personajes (`Activo`, `Degradado`, `SinIniciar`) y cualquier violación de la invariante.

### Lugar de regreso (`PosicionSeguraParaReaparecer`)

Solo posiciones del servidor: la caída se anota con la última posición validada por el
AntiCheat. La regla pura `ReglasPosicion` decide con lo que mide el servidor:

| Comprobación | Fuente real |
|---|---|
| Por encima del vacío | `Workspace.FallenPartsDestroyHeight` + 20 |
| Misma instancia | `CombatManager.InstanciaDe` contra la de la caída |
| Suelo real, firme e inmóvil | raycast; `Anchored` o terreno; velocidad ≤ 0,5 |
| Sin material mortal | `ReaparicionConfig.MaterialesMortales` (`CrackedLava`, `Water`) |
| Sin suelo ni volumen prohibido | etiqueta `SinReaparicion` en la parte, un ancestro o un volumen cercano |
| Espacio para el cuerpo y techo | caja del cuerpo libre; 6 studs libres arriba |
| Sin trampa armada | `TrampasManager.PeligroEn` (registrado con `Resurrecciones.RegistrarPeligro`) |

Prueba el lugar de la caída y anillos de 4, 8 y 12 studs; un lugar alternativo tiene que verse
desde la caída (sin atravesar puertas, rejas ni paredes) y estar en el mismo piso (desnivel ≤ 4
studs). Si ninguno sirve, el punto de
control de su mazmorra (`RegistrarUbicador`) o el spawn legítimo donde lo dejó la carga. Nunca
otro mapa, nunca una coordenada del cliente. No existe en el juego un sistema de lava ni de daño
por zona además de estos: una parte peligrosa nueva tiene que llevar la etiqueta.

### Simulador de cargas lentas (solo Studio)

`Systems/Pruebas/SimuladorCargas.luau` envuelve la función que llama a `LoadCharacterAsync`
(la llamada sigue estando solo en `Resurrecciones`). Con un escenario programado para un
jugador, **antes** de la llamada real espera (`Retraso`), no vuelve hasta que se lo libera
(`Colgada`), lanza un error (`Excepcion`) o falla sin llamar a Roblox (`Falla`). Para el
coordinador es una invocación física lenta: su marca cubre toda la llamada envuelta.

**Qué no prueba:** la latencia simulada está alrededor de la llamada, no adentro. No reproduce
un bloqueo interno del servicio de avatares de Roblox; sirve para probar el coordinador
(exclusión, timeout lógico, reconciliación, incidentes, interfaz). Un bloqueo real de Roblox
solo se observa si ocurre.

**Aislamiento de producción:** vive en `ServerScriptService` (nunca se replica); no tiene
remotes; se arma solo desde la barra de comandos de Studio por `ServerStorage.RaidBloxDebug`,
que `DebugStudio.Init` crea únicamente con `RunService:IsStudio()`. La envoltura mira
`IsStudio()` en cada llamada: en un servidor publicado llama directo a la función real, sin
esperar ni anotar. `Resurrecciones.SimuladorCargas()` devuelve nil fuera de Studio. Lo
comprueban la regla 22 y `simulador-cargas.spec.luau`.

**Uso** (barra de comandos, vista **Servidor**, durante Test → Clients and Servers; se aplica
al primer jugador, o a otro con `"@Usuario"` delante):

| Comando | Efecto |
|---|---|
| `Invoke("Carga", "10")` · `"26"` · `"49"` · `"51"` · `"80"` · `"95"` | La próxima carga tarda esos segundos (95 supera `CargaIrrecuperable`) |
| `Invoke("Carga", "Tardia")` | Vuelve a los 30 s, después del timeout lógico (25 s) |
| `Invoke("Carga", "Colgada")` / `Invoke("Carga", "Liberar")` | No vuelve hasta liberarla (o hasta que el jugador sale) |
| `Invoke("Carga", "Excepcion")` · `"Falla"` | Error controlado · carga fallida sin llamar a Roblox |
| `Invoke("Carga", "Retraso", 12, 2)` | A mano: segundos y cuántas cargas |
| `Invoke("Carga", "Forzar")` | Pide una reaparición forzada (dispara la carga programada) |
| `Invoke("Carga", "Concurrentes")` | Retraso de 10 s y dos forzadas y una voluntaria seguidas: la 2.ª y la voluntaria dan `Ocupado` |
| `Invoke("Carga", "ColgarTodos")` / `"LiberarTodos"` | Colgada y forzada para todos (con 5 jugadores, incidente de plataforma) |
| `Invoke("Carga", "Informe")` | Registro del jugador con tiempos relativos, máximo de cargas simultáneas y estado final |
| `Invoke("Carga", "Diagnostico")` | Métricas, incidente abierto y último incidente |
| `Invoke("Carga", "Apagar")` | Deja de simular y libera las colgadas |

El informe muestra, en orden: escenario programado, `OperacionLogicaIniciada`,
`CargaFisicaIniciada`, inicio de la invocación, `BloqueoFisicoVigente` (cada 5 s, con
`Pendiente=true`), `TimeoutLogico`, `CargaRechazada`, fin de la invocación,
`CargaFisicaFinalizada`, `Reconciliada` o `CargaConfirmada`, y al final «Máximo de cargas físicas
simultáneas: 1», la física pendiente y el estado. El máximo lo cuenta el simulador por su
cuenta, aparte del coordinador.

### Espectador y StreamingEnabled

El servidor decide a quién se puede mirar (Party, vivo, misma instancia, sin sigilo,
conectado) y, cuando el cliente elige a alguien, mueve su `Player.ReplicationFocus` a ese
compañero y pide una vez `Player:RequestStreamAroundAsync` (remote `EspectarObjetivo`,
validado y con un cambio por segundo). El foco se suelta al dejar de espectar, al revivir o
reaparecer, y si el compañero muere, se va, cambia de instancia o entra en sigilo. Si aun así el
personaje no llegó al cliente, se muestra «Compañero fuera del alcance de visualización», la
cámara queda en el personaje propio, se prueba con otro (una vuelta como mucho) y los controles
siguen andando. No se apaga `StreamingEnabled`.

### Resultados (15/12)

Ejecutados en esta sesión: `tools/verificar.sh` APROBADO, 22 reglas estáticas, 857 pruebas puras
en 70 archivos.

| Grupo | Archivo / contrato | Casos |
|---|---|---|
| Carga física | `coordinador-fisica.spec.luau` | 1–15 de la orden (26/49/51 s y más, nunca vuelve, tardía, encima, revive y reaparición, admin, desconexión, error, aparición real, duplicado, reintento, sesión nueva, falla al reconciliar), masiva con 5 |
| Máquina de estados | `vida-reglas.spec.luau` | transiciones, generación del DeathId, instancia y competidora, idempotencia, terminales, cancelación doble, motivo |
| Streaming y espectador | `espectador.spec.luau` | autorizado, enemigo, otra instancia, tipos, cargado, lejano, entra y sale, sin compañeros, sin bucles, cámara |
| Posiciones peligrosas | `posicion-segura.spec.luau` | lava, junto a lava, agua, vacío, móvil, techo bajo, pared, trampa, restringida, marcada, otra instancia, sin suelo, alternativo, sin alternativo |
| Primera aparición y fallback | `vida-arranque.spec.luau` + contratos de `Init` y `Emergencia` | sin perfil, duplicado, ya cargado, inicio lento, DataStore caído, desconexión, errores serializados |
| Paladín y Chatarrero | `coordinador-*.spec.luau` + contratos de `revivir` y `caidoCerca` | masiva 4 de 5, parcial, dos Paladines, Paladín y Chatarrero, reembolso una vez, Chatarrero sin Party |
| Arena, Guerra, mazmorras | contratos de política y ubicador + pruebas de política rápida y acortar | 5 s sin resurrección, mazmorra caída, no mover al revivido, teleport |
| Seguridad de remotes | `vida-arranque.spec.luau`, `espectador.spec.luau` | vivo, spam, repetido, DeathId ajeno, token falso, enemigo, otra instancia, tipos, física pendiente, callback viejo |

### Resultados (15/12, orden de las 18:31)

Ejecutados en esa sesión: `tools/verificar.sh` APROBADO (formato, tipos estrictos, lint, 22
reglas estáticas y sus autopruebas, 899 pruebas puras en 73 archivos).

| Grupo | Archivo | Casos |
|---|---|---|
| Reservas y vencimiento | `reserva-vencimiento.spec.luau` (22) | 119→121, reservar en 121, bordes 120 y 119,99, token vencido (antes y después de `Vence`), dentro y fuera del margen (129,5 / 130 / 131), pulso en el límite, espera solo mientras se puede completar, sin reserva no se alarga, reserva tardía, token falso, DeathId viejo, reaparecido, desconectado, dos a la vez, Arena/Guerra, cancelada durante el casteo, Guardia 150 s, tope de la ventana, crear ≠ completar, `Confirmar` sola |
| Incidentes | `incidentes-plataforma.spec.luau` (8) | 5 colgadas 3 min = 1 episodio (≤ 22 eventos en 360 pulsos), cierre y segundo episodio, salida sin referencias, umbral sin episodio, frecuencia del diagnóstico, invocación tardía, rechazo registrado, cliente insistente |
| Simulador | `simulador-cargas.spec.luau` (12) | fuera de Studio, validación, 10/26/49/51/80 s, orden del registro, 95 s, colgada, excepción y falla, concurrentes, veces, desconexión, Apagar, contador independiente |

**Mutaciones (orden de las 18:31):** 35 aplicadas y revertidas, **35 detectadas**; el código quedó
igual que antes. Las 15 de la orden (rechazar la reserva válida después del 120, reservar después
del vencimiento, completar fuera del margen, ignorar el vencimiento del token, sin DeathId,
revivir después de reaparecer, consumir dos veces, métricas en cada pulso, incidente sin cerrar,
dos físicas a la vez, soltar la física por timeout, simulador fuera de Studio, doble reembolso de
maná y Fe, perder la recarga larga, revivir en un modo que lo prohíbe) más 20 variantes y bordes:
`Resucitable` ampliado, `Iniciar` con token vencido, DeathId al confirmar, `Confirmar` sin
`Reviviendo`, diagnóstico en cada pulso, simulador programable y armado sin `IsStudio`, doble
reembolso del desfibrilador, recargas borradas al reaparecer, espera en modos sin resurrección,
reserva tardía extendida, `<` contra `<=` en los dos bordes, expulsar durante un incidente,
`Apagar` sin liberar, contador del simulador, reservar sin la regla de la ventana,
`CargaFisicaFinalizada` sin jugador, incidente con referencias a jugadores y registrar cada
rechazo. Al principio escaparon dos (`Confirmar` sin `Reviviendo`, contador del simulador): se
agregó una prueba directa para cada una.

### Resultados (15/12, orden de las 19:37)

`tools/verificar.sh` APROBADO: 22 reglas estáticas (con contratos nuevos de `derrota`,
`revisarCaida`, `DerrotaDeInstancia`, `CaidaTotal` y el reanimador capaz), 916 pruebas puras en 74
archivos (17 nuevas).

| Grupo | Archivo | Casos |
|---|---|---|
| Estabilidad | `incidentes-plataforma.spec.luau` (+6) | oscilación 4 → 3 → 4 → 3, recuperación interrumpida, cierre a los 20 s exactos, carga protegida que termina tarde, colgada nueva durante la observación, protección mixta |
| Mazmorras | `mazmorra-reservas.spec.luau` (11) | derrota con una y con varias reservas, otras instancias, consumidas y vivos, caída total con intentos, mazmorra activa, resurrección cargando, carga colgada tras el timeout, dos Paladines, Paladín y Chatarrero, idempotencia, `Cancelar` sobre estados terminales |

Las pruebas previas que asumían el cierre inmediato del incidente se actualizaron: ahora exigen
que **no** cierre antes de los 20 s y que cierre después.

**Mutaciones:** 29 nuevas, **29 detectadas** (9 de estabilidad, 20 de mazmorras y exclusión), y
las 35 de la orden anterior siguen detectadas. Una escapó al principio (tocar las reservas con
alguien vivo en `revisarCaida`): se reforzó su contrato. El código quedó igual que antes de mutar.

**Seguridad (revisión propia):** la anulación se acota a la clave de la instancia
(`mazmorra:<id>`) guardada en la caída; los avisos van solo al jugador del reanimador; la derrota
no lanza cargas, no reembolsa ni toca recargas; cancelar no cambia el DeathId ni toca una
resurrección en curso. Sin hallazgos nuevos.

### Paladín sobre el coordinador (15/12, 19:37 en adelante)

El banco del servidor del Paladín (`tests/paladin-servidor.spec.luau`) ejecuta sus manejadores
reales contra dobles del motor y de `Resurrecciones`: `PALADIN_013` revive una sola caída (la
más cercana al apunte) con la vida y el recurso de la ficha; `PALADIN_026` reserva hasta 4, admite
éxito parcial sin reembolso y devuelve una sola vez si no vuelve nadie; las reservas de quien deja
la Party durante el casteo se sueltan. Lo que hace el coordinador (DeathId, ventana, single-flight)
lo prueban sus propios specs; este banco no lo duplica. Sin probar en Studio.

### Revisión de seguridad (15/12, orden de las 18:31)

Revisión propia de esta sesión (no independiente): autorizaciones, DeathId, tokens,
concurrencia y aislamiento de la herramienta.
- Corregido (bajo): un cliente podía llenar el registro de eventos con «Reaparecer ahora»
  mientras su carga estaba pendiente.
- Corregido (bajo): `CargaFisicaFinalizada` se registraba sin jugador y no se podía atribuir.
- Corregido (bajo): el simulador retenía al jugador que salía con una carga colgada.
- Corregido (defensa): una reserva no posterga la reaparición en modos sin resurrección.
- Verificado sin cambios: el token y `ReservadaEn` no llegan al cliente (`EstadoVida` lleva
  estado, vencimiento y nombre del reanimador); después de `Vence` no se crean reservas, así que
  la espera no se puede encadenar; la herramienta no tiene remotes ni se replica.

**Mutaciones (15/12, primera orden):** 39 aplicadas y revertidas, 39 detectadas; ninguna quedó en la rama. Las
20 de la orden: carga física tras el timeout (y un techo por tiempo), sin generación, callback
viejo que confirma, soltar el mutex ajeno, ignorar el DeathId, Humanoid muerto, dos
resurrecciones de una muerte, doble reembolso, revivir a un vivo (reglas y servidor), reaparecer
antes de 5 s, perder la extensión, revivir después de reaparecer, espectar a otra Party, cámara
sin restaurar (reglas y cliente), superficie mortal, doble autoridad en el fallback, recargas
borradas, forzar sin perfil, mover a un revivido en mazmorra, revive en Arena (política y reglas).
Más: una consumida que pasa a inválida, el vencimiento que suelta la física, arrancar con la física
pendiente, otra instancia aceptada, trampa ignorada, alternativo a través de una pared, mazmorra
derrotada que admite revivir, y las de la revisión (reconciliar sin exclusión, sin versión o con
un personaje ajeno; error sin proteger; vencida sin cerrar; expulsiones en masa; física retenida
al salir; pulso sin aislar). Dos no se detectaban al principio: revivir a un vivo en `Motivo` (la
tapaba la tabla de transiciones) y la mazmorra derrotada (código de servidor); se agregaron una
prueba directa y un contrato.

### Revisión de seguridad independiente (15/12)

Sobre `05bb704`: la exclusión física aguanta. Un hallazgo alto, corregido: una reconciliación
tardía podía pisar un estado más nuevo (una reaparición que la reemplazaba mientras esperaba al
combatiente dejaba al jugador vivo marcado como caído). Medios, corregidos: error en el hilo de
carga sin resultado; expulsiones en masa si la plataforma se cae; alternativos a través de
puertas o con desnivel; error en la fase 2 de `Init` que dejaba jugadores sin registrar. Bajos,
corregidos: marca física retenida al salir; un error de un jugador cortaba el pulso de todos;
mazmorra derrotada sin destino (ahora veto de revive); diagnóstico sin jugador y fácil de
llenar; foco de espectador que tardaba hasta 0,5 s en soltarse; configuración sin tipar.
Evaluado y aceptado: reembolso por vencimiento seguido de reconciliación (no hay doble
beneficio: vuelve como una reaparición). Pruebas nuevas de cada uno en
`coordinador-fisica.spec.luau` («revisión A…G»).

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

### Guion de Roblox Studio (19/12: parte ejecutada en el motor; el resto PENDIENTE)

**Cómo ejecutarlo:**
1. Abrir el place con `StreamingEnabled` encendido (Workspace).
2. Pestaña Test → Clients and Servers, con 5 jugadores: A Paladín, B Chatarrero, C el que muere, D
   y E en la Party de A. Para los casos de incidente hacen falta los 5.
3. En la ventana del servidor, abrir la barra de comandos (View → Command Bar) y la Output.
4. Para cada caso: preparar con los comandos de la columna, mirar lo indicado, y anotar resultado,
   error, corrección y nuevo resultado. `Invoke` es `game.ServerStorage.RaidBloxDebug:Invoke`.
5. Al terminar cada caso con carga simulada: `Invoke("@C", "Carga", "Informe")` y guardar la salida.

**19/12, ejecutado en el motor de Roblox** por las suites de `tools/qa-studio` (servidor y
remotes reales; nadie miró la pantalla), sin fallas: **1** (primera aparición por el
coordinador), **3** (muerte por combate: revivible, ventana 120 s, «Reaparecer ahora» desde
los 5 s), **7**, **8** (del lado del servidor), **9** (vencimiento: reaparece solo, una vez),
**10**, **11** (desfibrilador fuera de la Party), **12** y **44** (Paladín y Chatarrero a la
vez: un solo regreso), **13** (masiva con 2 caídos, y con uno desconectado vuelve el otro),
**14** (ventana de 150 s con la Guardia), **31** (nunca dos personajes), **36** (reservada con
la ventana abierta, terminada después), **38** (después del vencimiento no se reserva), **41**
(`Concurrentes`: `Ocupado`, máximo 1). Además: «Reaparecer ahora» durante un rescate se
rechaza (`Rescate`) y el rescate termina; una muerte vieja no se resucita ni cobra.
Detalle y evidencia: `docs/qa-paladin-studio.md`.

**Siguen PENDIENTES** los demás casos, y en todos los anteriores la parte visual (pantalla
de muerte, cuenta regresiva, confirmación, avisos). Para probar resurrecciones en la zona de
pruebas hay que activar «Ignorar Guerra»: ahí todos entran a un equipo de la Guerra, y en la
Guerra la muerte es rápida.

| # | Caso | Qué mirar |
|---|---|---|
| 1 | Entrar con personaje nuevo | Aparece una vez; nada de negro; `[Autodiagnostico]` sin el sistema de personajes |
| 2 | Entrar con perfil existente | Ídem; recargas largas intactas |
| 3 | C muere por combate | Pantalla de muerte, 120 s, «Reaparecer ahora (5)» |
| 4 | C muere por caída | Ídem; una sola muerte |
| 5 | C se resetea | Ídem; no esquiva los 5 s |
| 6 | Pantalla de muerte | Texto, temporizador, botones, en distintas resoluciones y `UIScale` |
| 7 | Reaparecer antes de 5 s | Bloqueado con cuenta regresiva |
| 8 | Reaparecer después de 5 s | Confirmación con el aviso; vuelve al spawn |
| 9 | Esperar el vencimiento | A los 120 s reaparece solo |
| 10 | A revive a C (`PALADIN_013`) | «A (Paladín) está intentando resucitarte»; vuelve con 40 % en el lugar |
| 11 | B revive a C (desfibrilador) | Aun sin estar en su Party; no rival |
| 12 | A y B a la vez | Uno solo; al otro se le devuelve el costo |
| 13 | Masiva con C, D y E caídos | Los tres vuelven; con uno desconectado, dos |
| 14 | Guardia de los Caídos | Temporizador 150 |
| 15 | Morir durante una carga | Una sola muerte, sin carga doble |
| 16 | C se desconecta mientras A castea | A recupera Fe, maná y recarga |
| 17 | Espectar compañero cercano | Cámara en él; ◀ ▶, Q/E, cruceta |
| 18 | Espectar compañero lejano | Llega por streaming o «Compañero fuera del alcance de visualización»; la cámara nunca en el vacío |
| 19 | Espectar sin compañeros | El botón lo dice; nada se rompe |
| 20 | Revivir mientras espectea | La cámara vuelve al propio personaje |
| 21 | Morir sobre lava (`CrackedLava`) | Revivido en un lugar seguro cercano o en el spawn |
| 22 | Morir en el vacío | Ídem |
| 23 | Morir en una trampa armada | No vuelve encima de la trampa |
| 24 | Sin lugar seguro cerca | Spawn legítimo; en mazmorra, su punto de control |
| 25 | Morir en la Arena | 5 s, sin resurrección, sin cambios de puntaje |
| 26 | Morir en la Guerra | 5 s en la base del equipo |
| 27 | Mazmorra: cae todo el grupo | Reaparecen a los 5 s en la entrada de la sala |
| 28 | Teleport a otro place caído | La muerte se pierde; en el destino aparece de cero |
| 29 | Admin «Revivir» | Por el coordinador; no pisa una resurrección en curso |
| 30 | Carga lenta o fallida | `Invoke("@C", "Carga", "26")` y `Invoke("@C", "Carga", "Forzar")`; repetir con 10, 49, 51, 80, `Excepcion`, `Falla`. Informe: máximo 1, `TimeoutLogico` solo desde 26 s, sin pantalla negra |
| 31 | Personajes duplicados | Nunca dos para el mismo jugador (F9: `Resurrecciones.Diagnostico()`) |
| 32 | Recargas largas | Siguen tras morir, revivir y reconectar |
| 33 | Teclado y mouse | Todo lo anterior |
| 34 | Táctil | Botones y espectador |
| 35 | Mando | Foco en «Espectar Party», «Esperar» en la confirmación, cruceta |
| 36 | A empieza a revivir a C en el segundo 119 y termina en el 121 | C vuelve; la pantalla pasa a «Terminando la resurrección…» a los 120 s |
| 37 | La reserva vence durante el casteo (cortarlo y retomarlo tarde, o un casteo largo) | No vuelve; reaparece en el spawn al vencer la reserva; A recupera Fe, maná y recarga |
| 38 | Resurrección que supera el margen de 10 s | Reaparece a los 130 s exactos; un revive posterior se rechaza |
| 39 | Carga colgada de más de 90 s | `Invoke("@C", "Carga", "95")` + `Forzar`: expulsión con aviso a los 90 s; nunca otra carga encima |
| 40 | Recuperación de una carga tardía | `Invoke("@C", "Carga", "Tardia")` + `Forzar`: `TimeoutLogico` a los 25 s, vuelve a los 30 como vivo, `Reconciliada` |
| 41 | Dos pedidos concurrentes | `Invoke("@C", "Carga", "Concurrentes")`: el segundo y la voluntaria dan `Ocupado`; informe con máximo 1 |
| 42 | Cinco cargas colgadas a la vez | `Invoke("Carga", "ColgarTodos")`, esperar 2 min: un solo `IncidentePlataformaIniciado`, nadie expulsado, `ExpulsionesEvitadas` = 5 (`Invoke("Carga", "Diagnostico")`) |
| 43 | Recuperación del incidente | `Invoke("Carga", "LiberarTodos")`: `IncidentePlataformaResuelto` una vez; todos con personaje |
| 44 | A (Paladín) y B (Chatarrero) a la vez sobre C | Uno solo consume la muerte; al otro se le devuelve el costo o la recarga |
| 45 | Espectar con `StreamingEnabled` y restaurar la cámara | Igual que 17, 18 y 20, con la ventana del cliente lejos del compañero |
| 46 | Reaparición en spawn seguro | Morir en lava o en el vacío y esperar el vencimiento: spawn legítimo, nunca sobre el peligro |
| 47 | Oscilación del incidente | `ColgarTodos` con 5; `@D` y `@E` `Liberar`; antes de 20 s volver a colgar uno: un solo `IncidentePlataformaIniciado`, `Diagnostico` con `Reactivaciones` 1 |
| 48 | Recuperación estable | Tras 47, liberar hasta 3 y esperar 20 s: un `IncidentePlataformaResuelto`; las 3 colgadas se expulsan una vez cada una |
| 49 | Derrota con una reserva activa | A empieza a revivir a C y se acaba el tiempo de la mazmorra: aviso a A, devolución una vez, C reaparece a los 5 s fuera |
| 50 | Grupo entero caído con intentos | A reserva a C y muere: C reaparece a los 5 s en la entrada de la sala, sin esperar la reserva |
| 51 | Derrota con la resurrección cargando | `Invoke("@C", "Carga", "10")`, A revive a C y la mazmorra cae durante la carga: sin otra carga, C no aparece adentro, A recupera el costo una vez |

## Soporte del Sanador

La curación del Sanador usa `CombatManager.Curar` y `CuraAplicada` en el motor compartido. Los campos reutilizan `ZonasCombate`, y las resurrecciones adquieren tokens en `Resurrecciones` antes de terminar por sus callbacks. El catálogo y los criterios por técnica están en [Sanador](sanador.md).
