# Guerra de Arquitectos

Mapa pasivo **Team vs Team sin PvP directo**. Dos equipos (Reino Azul y Reino Rojo) recolectan recursos y construyen
su castillo en 5 etapas. Gana el primero que coloca el Estandarte.

## Ciclo de partida

```mermaid
stateDiagram-v2
    [*] --> Esperando
    Esperando --> Cuenta: hay jugadores suficientes<br/>(2, o 1 en Studio)<br/>y alcanzan para los dos equipos
    Cuenta --> Esperando: se fueron jugadores
    Cuenta --> EnCurso: termina la cuenta (5 s)<br/>reparto de equipos y respawn
    EnCurso --> Terminada: un equipo coloca el Estandarte
    EnCurso --> Terminada: se acaba el tiempo (20 min)<br/>gana el que más avanzó
    EnCurso --> Terminada: un equipo queda vacío<br/>(cancelada, sin recompensas)
    EnCurso --> Esperando: no queda nadie
    Terminada --> Esperando: pausa de 15 s y reinicio del mapa
```

**Solo cuentan los que van a jugar.** Quien apagó la Guerra en sus ajustes no entra en la cuenta para arrancar, y
no se le respawnea el personaje cada vez que empieza una partida. Fuera de Studio además hacen falta jugadores para
los **dos** equipos: si no, la partida arrancaba y `algunEquipoVacio` la cancelaba en el acto, en un ciclo de
respawn forzado y "Partida cancelada" del que no se salía. Con todos los conectados del mismo bando pasaba siempre.

**El estado se difunde solo cuando cambia.** Antes salía un `FireAll` por segundo incluso en "Esperando", sin
novedades. Quien entra fuerza una difusión, porque necesita el estado aunque no haya cambiado.

## Etapas del castillo

| # | Etapa | Madera | Piedra | Hierro |
| --- | --- | --- | --- | --- |
| 1 | Fundación | 20 | 40 | — |
| 2 | Muros | 30 | 60 | — |
| 3 | Torres | 40 | 40 | 10 |
| 4 | Gran Salón | 60 | 30 | 20 |
| 5 | Estandarte | 10 | — | 20 |

En Studio los requisitos se dividen por 5 (`DivisorRequisitosEnStudio`) para poder jugar una partida completa en pocos minutos.

## Recursos

| Recurso | Por recolección | Mantener presionado | Reaparece |
| --- | --- | --- | --- |
| Madera (árboles) | 5 | 1.0 s | 8 s |
| Piedra (rocas) | 4 | 1.5 s | 10 s |
| Hierro (vetas) | 2 | 2.0 s | 15 s |

Cada jugador lleva hasta **30 unidades** en total.

## Recolección y depósito

```mermaid
flowchart TD
    subgraph Recoleccion[Recolección en un nodo]
        H[PromptButtonHoldBegan] --> HV{¿nodo disponible<br/>y jugador cerca?}
        HV -- no --> HX[avisar el motivo]
        HV -- sí --> HT[guardar hora de inicio]
        HT --> TR[Triggered]
        TR --> TV{¿pasó entre 80% de la duración<br/>y duración + 1.5 s?}
        TV -- no --> HX
        TV -- sí --> PP{¿partida en curso<br/>y jugador en un equipo?}
        PP -- no --> LIB{¿pasó su espera personal<br/>y entra en la mochila?}
        LIB -- no --> HX
        LIB -- sí --> MOCH[material a la mochila<br/>y espera personal del nodo]
        PP -- sí --> CAP{¿hay espacio en la carga?}
        CAP -- no --> AV[avisar: carga completa]
        CAP -- sí --> ADD[sumar a la carga<br/>y agotar el nodo]
    end

    subgraph Deposito[Depósito en la base]
        DP[Triggered en el depósito] --> DV{¿partida en curso, su equipo<br/>y jugador cerca?}
        DV -- no --> DX[ignorar / avisar]
        DV -- sí --> ALM[toda la carga pasa al almacén del equipo<br/>y suma a los aportes del jugador]
        ALM --> AP[el almacén completa lo que falta de la etapa actual]
        AP --> CMP{¿etapa completa?}
        CMP -- no --> FIN[actualizar UI]
        CMP -- sí --> BLD[construir la etapa]
        BLD --> AP
    end

    ADD -.-> DP
```

**Almacén del equipo.** Todo lo depositado va al almacén, que completa sola la etapa actual y las siguientes. Así
ningún recurso es inútil (por ejemplo, el Hierro juntado temprano se usa en las Torres) y nadie queda trabado con la
carga llena de algo que todavía no se necesita. Un solo depósito puede completar varias etapas seguidas.

## Construcción de una etapa

1. Se sacan del espacio de las piezas a los jugadores que estén dentro y se los lleva al spawn de la base.
2. Se busca **quien más depositó** desde la etapa anterior y sigue en el equipo; se usa su skin de estructura equipada.
3. Las piezas pasan de holograma a sólido con el material y el color de esa skin, con una ráfaga de partículas y un sonido
   opcional (`GuerraConfig.SonidoEtapa`).
4. La bandera del Estandarte siempre usa el color del equipo.

| Skin | Material | Color |
| --- | --- | --- |
| Ninguna | Cobblestone | Piedra gris |
| Gótica | Slate | Gris muy oscuro |
| Hielo | Glacier | Celeste |
| Jade | Marble | Verde jade |

## Recompensas

| Resultado | Oro | Honor | Extra |
| --- | --- | --- | --- |
| Ganador | 500 | 100 | Título "Gran Arquitecto" |
| Perdedor o empate | 100 | 20 | — |
| Cancelada (equipo vacío) | — | — | — |

Solo cobra quien aportó **al menos 5 unidades** (evita quedarse AFK para cobrar). Los aportes se guardan por `UserId`:
si alguien sale y vuelve durante la partida, conserva lo aportado y vuelve a su equipo.

En Studio, con `DarRecompensasEnStudio = false`, la partida se juega sin tocar tu perfil.

## Mapa

Si el place tiene una carpeta `Workspace.GuerraArquitectos`, se usa esa. Si no, y se está probando en Studio,
`ArenaGuerra` genera una arena completa a unos 220 studs del origen (hacia +Z).

```text
Workspace.GuerraArquitectos
├── Base_Azul / Base_Rojo
│   ├── Centro     (Part anclada)   origen del castillo (40×40 studs)
│   ├── Deposito   (Part)           con ProximityPrompt "Depositar"
│   ├── Spawn      (SpawnLocation)  TeamColor del equipo, Neutral = false
│   └── Plano      (Folder, opcional) Parts con atributo Etapa = 1..5
└── Recursos       (Folder)         Parts con atributo Recurso = Madera | Piedra | Hierro
```

Si una base no trae `Plano`, el castillo se genera en código. A los prompts de los nodos siempre se les fija la
duración y la distancia que valida el servidor, aunque se hayan puesto a mano.

### Los nodos entregan siempre (25/12)

Pedido del 25/12: los árboles, rocas y vetas de la arena **entregan materiales haya o no partida, y juegues o no**.

- Con una partida en curso y en un equipo, igual que antes: se carga para el equipo y se deposita en la base.
- En cualquier otro caso (sin partida, espectador, sin equipo, «Ignorar Guerra») el material va a la mochila:
  Madera → `Madera`, Piedra → `Piedra`, Hierro → `MineralHierro` (de una veta sale mineral, no lingote). El
  ítem de cada recurso es `GuerraConfig.Recursos[...].Item`.
- La recolección libre **no agota el nodo para nadie**: cada jugador tiene su propia espera por nodo (el `Respawn`
  del recurso), así no le quita recursos a quien juega la partida. Se mantienen el tiempo de presión validado, la
  distancia y el ritmo mínimo de 0,5 s. Con la mochila llena avisa y no entrega.
- Los carteles de los nodos están siempre encendidos salvo cuando la partida los agota; los **depósitos** siguen
  encendidos solo con la partida en curso. Toda la fase pasa por `setFase()`, que vuelve a calcular los carteles.

En Studio, `ejecutar.ps1 -Solo Recoleccion` lo comprueba con el cliente real: E visible junto a cada recurso,
material en la mochila y espera personal.

### Historia: los carteles seguían la fase (29/11 al 25/12)

Antes quedaban prendidos siempre, y como la arena de prueba se genera al lado de la plaza, cualquiera se cruzaba un
árbol, una roca o una veta con su E, la mantenía presionada y no recibía nada ni un motivo. Era el síntoma que se
reportó como "los árboles tienen la E, los recolectás y no te dan el reward; lo mismo con las piedras y el hierro".
Del 29/11 al 25/12 los nodos se apagaban fuera de la partida. Hoy cada rechazo dice su causa (nodo agotado, estás
lejos, tu espera personal, mochila llena) y el arranque imprime `[Guerra] arena lista: N nodos de recursos (entregan
siempre; en partida, al equipo)`.

## Dónde corre el modo

`ArchitectWarManager.DebeActivarse()` devuelve verdadero si:

- el place es el de la Guerra (`ZoneConfig.Zonas.GuerraArquitectos.PlaceId`), o
- el Workspace tiene la carpeta `GuerraArquitectos`, o
- se está en Studio con `GuerraConfig.ProbarEnStudio = true`.

## Editor de la piedra del castillo (pruebas)

Al lado del castillo azul está el **Cantero** (solo en modo pruebas, y solo
para el creador y `ConfigServidor.Probadores`). Abre una ventana para cambiar la
piedra base del castillo (la skin "Ninguna"):

- **Material** (adoquín, pizarra, ladrillo, granito, mármol, metal…), **color**
  (deslizadores RGB y colores rápidos), **brillo/metálico** (Reflectance),
  **transparencia** y **física** (densidad, fricción, rebote).
- Los cambios se ven al instante solo en tu pantalla, en el castillo y en una
  muestra (muro y torre) junto al NPC. **Guardar** los aplica para todos, a lo
  ya construido y a lo que se construya, y los guarda en el DataStore
  `ConfigMundo` (`_Studio` en Studio): al reiniciar, siguen. Los otros
  servidores los toman al reiniciarse.
- La sección **Código** trae la línea para dejarlo fijo en
  `GuerraConfig.Skins.Ninguna`.
- La metalicidad y la rugosidad "de verdad" son texturas de MaterialVariant que
  solo se cambian en Studio (los scripts del juego no pueden).

- **Tus materiales**: la ventana también lista los materiales propios
  (MaterialVariant) que crees en Studio con el **Gestor de materiales** (Ventana →
  3D → Material). Al elegir uno se usa su material base y su textura, y el
  deslizador **Tamaño del dibujo** cambia sus "studs por mosaico". El color, el
  brillo y la física se siguen aplicando encima. Para que exista en el juego
  publicado, guardá el place (Archivo → Guardar/Publicar en Roblox): los
  materiales viven en MaterialService, que Rojo no toca.

Las partes con esta piedra llevan la etiqueta `PiedraCastillo`.
