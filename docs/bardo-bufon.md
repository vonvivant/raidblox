# Bardo y Bufón

Clase jugable de 30 habilidades: *Juglar del Caos / Maestro de las Artes
Escénicas*. Canta para proteger a su Party, baila para potenciarla, debilita
al enemigo como Bufón y pega con daño físico o mágico según el arma.

**BARDO Y BUFÓN — REGLA DEFINITIVA DE RECEPTORES (13/12).** Los 14
Cantos/Bailes se pueden ejecutar SOLO o en cualquier composición de Party.
Siempre benefician al propio Bardo y a todos los compañeros válidos cercanos,
sin filtro por raza, clase, arma, profesión ni afinidad. El tipo de estadística
(física/mágica) determina el efecto, nunca los destinatarios. Los 14 buffs
siguen durando exactamente 120 s; las posturas SONG/DANCE están eliminadas.
30/30 habilidades: IMPLEMENTADO SIN VERIFICAR · Roblox Studio: PENDIENTE ·
Multijugador: PENDIENTE · Producción: NO-GO. Nada de esto se probó en Roblox
Studio ni con dos clientes. Ver §6 (estado por habilidad), §7 (límites que
siguen) y §8 (guion de Studio, sin ejecutar).

Fuente: `RAIDBLOX_BARDO_BUFON_PROMPT_MAESTRO_INTEGRADO_V2.md` (12/12). Su
tabla I.3A (Cantos DEFENSIVOS, Bailes OFENSIVOS, mixtos físico/mágico)
reemplaza los nombres y efectos de los 14 Cantos/Bailes del catálogo
original; las otras 16 habilidades conservan los del original.

## 1. Reglas que no se negocian

- **Los 14 Cantos y Bailes son buffs de Party de exactamente 120 s**
  (`BardoBufonConfig.Balance.DuracionBuff`). No son auras permanentes ni se
  renuevan por estar cerca, por alternar Cantos y Bailes, por cambiar de
  barra o de arma.
- **Sin posturas (hito L).** Todos los Cantos y Bailes se usan directo desde
  sus ranuras, sin cambiar de modo: un Canto e inmediatamente un Baile (con
  el GCD de siempre), sin bloqueo entre pilares ni recarga artificial. El
  pilar (Canto/Baile) no es una postura: decide efectos, iconos y
  qué bloquea el silencio selectivo.
- **La duración no es la recarga.** Cat I 2–3 s; Cat II 120 s; Cat III
  600 s; Cat IV 1200 s, exactas (`RecargaExacta`: ni talentos ni prisa).
- Cantos = defensa (4 orientados a estadísticas mágicas + 3 físicas);
  Bailes = ataque (3 mágicos + 4 físicos). La orientación del buff describe
  QUÉ estadística mejora, **no a quién se le permite recibirlo**. Por ejemplo,
  una Party solo de Magos puede recibir un Canto/Baile físico y una Party
  solo de Guerreros puede recibir los mágicos. Ninguna habilidad exige Party.
- El cliente no elige receptores, porcentajes, duración, escuela del arma,
  daño ni crítico. Pide habilidad y objetivo; el servidor decide.

## 2. Catálogo

Orden fijo: `Numero` = número del SkillId (`BARDO_001`…`BARDO_030`) y es el
índice que viaja por la red. Los ids internos están en
`BardoBufonConfig.luau`; la prueba `tests/bardo-catalogo.spec.luau` los
compara con el documento.

| N.º | Id | Pilar | Cat. | Recarga | Qué hace (valores iniciales) |
| ---: | --- | --- | ---: | ---: | --- |
| 1 | `BaladaBastionArcano` | Canto · mágico | I | 3 s | +20 % defensa mágica, 120 s |
| 2 | `HimnoMuroBronce` | Canto · físico | I | 3 s | +20 % defensa física, 120 s |
| 3 | `DanzaFilo` | Baile · físico | I | 3 s | +15 % ataque físico, 120 s |
| 4 | `ZapateoChispas` | Baile · mágico | I | 3 s | +15 % ataque mágico, 120 s |
| 5 | `BurlaDesconcertante` | Bufón | I | 3 s | −15 % precisión efectiva, 6 s |
| 6 | `ZancadillaGrotesca` | Bufón | I | 3 s | −30 % movimiento, 4 s |
| 7 | `AcordeAsalto` | Daño | I | 2 s | golpe directo adaptativo |
| 8 | `MalabarismoOfensivo` | Daño | I | 2,5 s | tres objetos rápidos adaptativos |
| 9 | `AriaRefugioAstral` | Canto · mágico | II | 120 s | +30 % defensa mágica, 120 s |
| 10 | `SinfoniaGuardianHierro` | Canto · físico | II | 120 s | +35 % defensa física, +20 % resistencia al empuje, 120 s |
| 11 | `DanzaBerserker` | Baile · físico | II | 120 s | +30 % ataque físico, +20 % velocidad de ataque, 120 s |
| 12 | `BalletConjuroAcelerado` | Baile · mágico | II | 120 s | +30 % ataque mágico, +20 % velocidad de casteo, 120 s |
| 13 | `RisaSardonica` | Bufón | II | 120 s | +20 % daño recibido (élite, jefe o jugador), 8 s |
| 14 | `ImitacionBurlesca` | Bufón | II | 120 s | silencio de habilidades mágicas/verbales, 4 s |
| 15 | `OndasChoqueSonicas` | Daño | II | 120 s | cono adaptativo |
| 16 | `CorteArmonico` | Daño | II | 120 s | golpe adaptativo, crítico seguro si hay debuff del Bufón |
| 17 | `CantoArchimagoProtector` | Canto · mágico | III | 600 s | ×2 regeneración de maná, −15 % daño mágico recibido, 120 s |
| 18 | `DanzaDiosGuerra` | Baile · físico | III | 600 s | ×2 cadencia física, +15 pp crítico físico, 120 s |
| 19 | `BromaMacabra` | Bufón | III | 600 s | defensas al 50 %, 10 s |
| 20 | `FintaHumillante` | Bufón | III | 600 s | anula el próximo crítico garantizado |
| 21 | `ConciertoRuina` | Daño | III | 600 s | área adaptativa de 12 studs |
| 22 | `DanzaCuchillosAcordes` | Daño | III | 600 s | cinco golpes rápidos adaptativos |
| 23 | `OdaCorazonMontana` | Canto · físico | III | 600 s | escudo SOLO físico (25 % vida máx.) + 1 % vida cada 5 s, 120 s |
| 24 | `ZapateoArcanista` | Baile · mágico | III | 600 s | +15 pp crítico mágico, −20 % maná, −10 % recarga de hechizos no exactos, 120 s |
| 25 | `SinfoniaCelestialGranJuglar` | Canto · mágico | IV | 1200 s | +20 % vida máx. y escudo SOLO mágico (25 %), 120 s |
| 26 | `BalletEpicoHorda` | Baile · físico | IV | 1200 s | +50 % daño físico infligido, 120 s |
| 27 | `BanqueteBufon` | Bufón | IV | 1200 s | bloquea acciones, defensas y curas 6 s (matriz por rango) |
| 28 | `CaosAbsolutoJuglar` | Bufón · área | IV | 1200 s | zona de 25 studs, 8 s |
| 29 | `GranFinale` | Daño | IV | 1200 s | descarga lineal x4 adaptativa |
| 30 | `DanzaMuerteAcordes` | Daño | IV | 1200 s | canal de 6 s + vulnerabilidad posterior |

Las versiones viejas de 017/025/026 (crítico mágico, maná cero, casteo
instantáneo, inmunidad a control, daño maximizado) **no existen** en el
código: la prueba de catálogo exige que cada eje sea uno de la I.3A.

## 3. Reglas de estado (buffs, escudos, debuffs)

El estado vive en `EstadosBardo` (módulo puro, probado con reloj simulado
en `tests/bardo-estados.spec.luau`) y lo administra `BardoBufonManager`.

### 3.1 Snapshot de receptores

Cada lanzamiento exitoso incluye **siempre al propio Bardo vivo una sola vez**,
aunque no tenga Party ni arma equipada. Los demás destinatarios son todos los
jugadores válidos de su grupo (`GrupoManager`), vivos y aliados, en la misma
instancia, a `RadioBuffParty` del Bardo y a la altura `AlturaBuffParty`,
sin paredes entre ellos. Se rechazan enemigos, terceros fuera de la Party,
integrantes muertos o fuera de rango, pero **nunca por afinidad física o
mágica, raza, clase, arma o composición del grupo**. El grupo puede estar
formado enteramente por Magos, Guerreros o Bardos: todos reciben el mismo
buff (mismo SkillId, duración y magnitud, sujetos a topes de estadísticas).
Nadie necesita manejar el tipo de ataque potenciado para conservar el efecto.
No existe error de «Nadie de tu Party cerca tiene afinidad». La
ejecución sigue respetando requisitos normales de maná, recarga, estados,
silencio y GCD del servidor.

### 3.2 Duración, refresco y acumulación

- Cada receptor guarda, por (SkillId, fuente), `Desde` y `Hasta` =
  hora del servidor + 120. El cliente no decide nada de esto.
- Vigente mientras `Hasta > ahora`: a los 120,00 s ya venció.
- La misma habilidad de la misma fuente **refresca** hasta 120 s desde el
  nuevo lanzamiento (con su recarga real), sin copias ni porcentaje doble.
- Varios Bardos con el **mismo SkillId**: cuenta solo el más potente; cada
  fuente conserva su reloj, y al vencer la mayor pasa a contar la siguiente.
  Es la misma idea que las dos auras del Summoner, pero **delimitada** a los 14
  buffs del Bardo (su propio estado); no cambia la política de las auras del
  motor ni la de ninguna otra clase.
- Habilidades distintas **se suman** (001 + 009 = +50 % de defensa mágica),
  y Cantos y Bailes conviven: bailar no borra un Canto.
- El total de cada eje se corta en su tope (`Balance.Topes`). Un eje sin tope
  vale 0. El resultado no depende del orden de aplicación ni de vencimiento.
- Con buffs de otras clases (auras del Summoner, Buffer, consumibles) rige el
  motor: el ataque y la defensa del Bardo se suman a las auras en el mismo
  porcentaje (no se multiplican), dentro del tope de defensa.

### 3.3 Limpieza anticipada

| Evento | Qué pasa con los buffs del Bardo |
| --- | --- |
| El receptor muere | Se pierden todos (como las auras del motor). |
| El receptor se desconecta o reaparece | Se pierden (estado de sesión). |
| El Bardo muere, se va o cambia de clase | Los ya aplicados siguen hasta sus 120 s. |
| Lanzar un Baile con un Canto activo (o al revés), cambiar de barra o de arma | Nada: siguen hasta sus 120 s y conviven. |
| El receptor sale de la Party | Siguen hasta sus 120 s (ya los recibió). |
| Purificación | Quita los debuffs del Bufón, nunca los buffs. |

Rearmar el grupo una y otra vez no multiplica nada: la misma fuente refresca.

### 3.4 Escudos por escuela

La Oda (023) absorbe **solo daño físico** y la Sinfonía Celestial (025)
**solo daño mágico**, con reserva del 25 % de la vida máxima al aplicar (la
025, de la vida máxima original, sin su propio +20 %). Van antes del escudo
común: no se gasta el de otra clase (Velo Protector, `DarEscudo`) mientras
quede uno específico, ni el de la otra escuela. Uno por habilidad: otro
Bardo lo renueva al mayor de los dos, no lo suma.

### 3.5 Debuffs del Bufón

Uno por SkillId en cada objetivo (`EstadosBardo.AplicarDebuff`): otro Bardo
o el mismo lo renueva, no lo suma. La purificación los quita. Todos pasan
por la validación del motor (objetivo atacable, alcance, PvP por bando,
Neutral, instancia) y además por línea de visión real; una fase protegida
(`Invulnerable`) los rechaza antes de cobrar.

| Id | Efecto real en el motor |
| --- | --- |
| `BurlaDesconcertante` | +15 % de probabilidad de fallar cada golpe directo (físico o mágico), 6 s; se resuelve donde el motor resuelve fallo y esquiva. |
| `ZancadillaGrotesca` | `Ralentizar` 30 % del motor, 4 s (pisos e inmunidades de siempre). |
| `RisaSardonica` | +20 % de daño recibido 8 s; solo élites, jefes y jugadores (`RangosVulnerables`). Se suma a la marca final de la Danza de la Muerte hasta `TopeVulnerabilidad`. |
| `ImitacionBurlesca` | Jugador: silencio **selectivo** (hechizos, curas, Cantos y lo verbal; los golpes físicos siguen), interrumpe un casteo mágico y corta el canal; rendimientos decrecientes en PvP. NPC: silencio del motor, jefes a la mitad. |
| `BromaMacabra` | −50 % de defensa 10 s, sumado a los demás debuffs de defensa con el tope global de −80 %. |
| `FintaHumillante` | El próximo crítico **forzado** del objetivo no es crítico. Se consume al resolver el golpe, una sola vez (dos golpes simultáneos: solo el primero). Vence a los 10 s (provisional) si no se usa. Un crítico por tirada normal no lo consume. |

### 3.6 Corte Armónico (016)

Crítico forzado si el objetivo conserva un debuff **del Bufón** al impactar
(la marca final de la Danza de la Muerte no cuenta). No sube la
probabilidad global ni ignora escudos.

### 3.7 El Banquete del Bufón (027): matriz por rango (provisional)

| Rango | Silencio | Desarme | Curas recibidas | Defensa |
| --- | ---: | --- | ---: | ---: |
| Común / Élite | 6 s | sí | ×0 | −50 % |
| Jugador | 6 s (rendimientos en PvP) | sí | ×0 | −40 % |
| Jefe | 3 s | no | ×0,5 | −25 % |
| Raid Boss | 3 s | no | ×0,5 | −20 % |

Nunca deja a un Raid Boss sin curas ni sin defensa, y respeta las fases
protegidas. Los valores viven en `Balance.Banquete`.

### 3.8 Caos Absoluto del Juglar (028)

Zona de 25 studs centrada en el Bardo al lanzar, 8 s, pulsos de 1 s, como
mucho 10 objetivos por pulso (los más cercanos), con línea de visión desde
el centro y sin pasar de piso. A cada uno: daño leve de la escuela del arma
al lanzar, defensa al suelo (−80 %, el tope global; los jefes −30 %) y
lentitud del 35 %, renovados en cada pulso por 1,5 s.

**Inversión de controles (hito K.3).** Reparto de responsabilidades:

- **Servidor (autoritativo):** decide a quién afecta (solo si el control
  entra: `CombatManager.ResultadoControl` respeta la inmunidad a control y las
  fases protegidas), y hasta cuándo, con el atributo `CaosBardoHasta` del
  personaje en hora del servidor. Cada pulso lo renueva 1,5 s y nunca pasa
  del final de la zona más 1,5 s. Lo borra al morir, al purificar y al
  entrar en fase `Invulnerable`; un personaje nuevo nace sin él. Ningún
  remote nuevo: el cliente no puede pedir, prolongar ni quitar el estado.
- **Cliente (el del afectado):** mientras la marca esté vigente
  (`ControlCaos.Activo`, con tope de 10 s contra marcas corruptas) envuelve
  la `moveFunction` del `ControlModule` estándar de Roblox e invierte el
  vector de movimiento (adelante ↔ atrás, izquierda ↔ derecha). Lo revisa
  cada cuadro: al vencer, morir o cambiar de personaje restaura en el mismo
  cuadro, y solo si la función puesta sigue siendo la suya.
- **No se invierten:** la cámara, el salto, las habilidades, las pociones,
  el chat ni la navegación de interfaces (solo cambia el vector de
  movimiento; quieto sigue quieto). El aviso de pantalla no captura toques.

Plataformas:

| Entrada | Estado |
| --- | --- |
| Teclado (WASD y flechas) | Invertida por `moveFunction`. Sin verificar en Studio. |
| Mando (stick izquierdo) | Invertida por `moveFunction`. Sin verificar con un mando real. |
| Táctil (joystick virtual y dinámico) | Invertida por `moveFunction`. Sin verificar en un dispositivo. |
| Clic para moverse (`ClickToMove`) | **No invertida:** mueve con `MoveTo`, fuera del vector. Queda la penalización del servidor. |
| `PlayerModule` reemplazado o sin `moveFunction` | **No invertida:** el cliente lo detecta y muestra «Lento y sin defensa». |

**Límite de seguridad, dicho tal cual:** el servidor de Roblox no ve qué
tecla apretó el jugador ni puede comprobar que el cliente invierta. Un
cliente modificado puede ignorar la inversión. Por eso la penalización de
combate que sí se garantiza sigue siendo la del servidor (lentitud del 35 %,
defensa al suelo y daño), y el anticheat de movimiento no cambió.

### 3.9 Daño adaptativo al arma

La escuela sale del perfil del servidor en cada golpe: el arma principal de
`Equipamiento` y su `TipoArma` en `ItemCatalog` (nunca una Tool ni un
atributo). Espada, daga y dagas dobles → físico (escala con Ataque); báculo
→ mágico (con Poder); sin arma → físico (puños). Arco, ballesta, un ítem que
no es arma o un arma rota → la habilidad se rechaza antes de cobrar. Los
instrumentos propios (laúd, tambor) no existen como ítems: §7.

- Series (008 ×3, 022 ×5) y la Danza de la Muerte revalidan en **cada**
  golpe: vivo y sin control, desarme, arma (si cambió, la siguiente usa la
  escuela nueva; si ya no sirve, la serie corta), objetivo atacable, alcance
  y pared. Lo ya pegado queda.
- 015: cono de 30° a cada lado, 20 studs, línea de visión, 8 objetivos.
  021: 12 studs alrededor del Bardo. 029: cuatro descargas en línea recta
  hacia donde mira al lanzar, cortada por la primera pared, con línea de
  visión desde el Bardo.
- 030: canal de 6 s con un pulso por segundo en 10 studs. Se corta si el
  Bardo se mueve más de 3 studs, queda controlado, se desarma, su arma deja
  de servir, lo silencian con arma mágica, lo imitan, recibe el Banquete,
  muere, cambia de clase o lo cancela (acción `CancelarCanal`). Mientras
  canaliza no puede lanzar otra habilidad. Cancelado antes del primer
  pulso, devuelve maná y recarga; después, no devuelve nada. Completo, marca
  a los golpeados vivos con +15 % de daño recibido 8 s (provisional).
- 016: ver §3.6. Todo pasa por la tubería del motor: esquiva, fallo,
  crítico, defensa por escuela, escudos, invulnerabilidad, amenaza, PvP y
  regla del Neutral.

## 4. Integración con el motor

`CombatManager.RegistrarModificadores` (genérico: el motor no sabe de qué
clase viene) agrega puntos de consulta acotados. Un modificador que falla o
devuelve NaN no cambia nada (`numeroMod`). Sin modificadores, el motor es el
de antes. Lo que cambió del motor:

- `statEfectivo` recibe la escuela del golpe: la defensa por escuela se suma
  después del tope de reducción.
- `calcularDanio` conoce la escuela: crítico por escuela antes del tope
  global (75 %), y la Finta anula solo críticos **forzados**.
- `aplicarDanio`: daño infligido y recibido por escuela, y escudos por
  escuela, después de la invulnerabilidad y antes del escudo común.
- Costo (hasta −50 %), recarga (nunca en `RecargaExacta`), cadencia de
  ataques (vale la más rápida entre la Danza y el Bardo; piso `GCDMinimo`),
  velocidad de casteo, regeneración de maná, vida máxima
  (`RecalcularJugador` conserva el porcentaje), curas recibidas, empuje,
  restricciones antes de cobrar, estados del marco de objetivo y
  purificación.
- `CombatManager.AplicarEfecto` acepta la habilidad (opcional).
- `CombatManager.Reembolsar` devuelve lo que se cobró de verdad en UNA
  ejecución, una sola vez, y nunca al recurso de otra clase (hito L.11,
  §7.5).

Contratos estáticos (`tests/estaticas.py`, regla 12) atan el orden de estas
garantías.

### 4.1 Interfaz

`BardoBufonUI.client.luau` es complementaria: las 4 barras × 4 ranuras y el
editor de carga son los de siempre (`CombatClient`, `BarrasManager`), con
recarga por SkillId.

- **Panel del Bardo** (solo su clase), informativo desde el hito L: «♪
  Cantos: defensa y protección», «✦ Bailes: ataque y potenciación» y
  «Siempre disponibles: a vos y a toda tu Party, solo o en grupo.» No son botones ni
  cambian nada. Además, la escuela del arma que decide el servidor
  (`EscuelaBardo`) y la Danza de la Muerte en curso con «Cancelar» (lo único
  accionable).
- **Cantos y Bailes en la Party** (todas las clases): uno mismo y los del
  grupo (`GrupoId`), cada buff con nombre, quién lo dio y 120 → 0 s
  contados con el reloj del servidor; escudos con su reserva. Sale del
  atributo `BardoEfectos` que escribe el servidor solo cuando cambia.
- Los debuffs del Bufón y los buffs del Bardo también aparecen en el marco
  de objetivo de siempre (modificador `Efectos`).
- **Mando:** R1 + → corta la Danza de la Muerte. R1 + ↓ del Bardo **no tiene
  acción** desde el hito L (no hay posturas; no asignarle nada sin
  autorización): no lanza otra habilidad y, como cualquier combinación
  con R1, no abre el mapa. El script no enlaza botones del mando y no pisa
  las ranuras del Asesino ni del Summoner. Sin radial en L3.
- **Cliente modificado:** `AccionClase("CambiarPostura", …)` llega a una
  acción obsoleta que no hace nada (sin estado, buffs, recursos ni
  habilidades), con su propio reloj. El atributo de postura ya no existe (era
  de sesión, no se guardaba en el perfil). Sin remotes nuevos.
- Arte: sin animaciones ni instrumentos finales; los efectos usan el visual
  genérico de impacto. Ningún AssetId inventado.

## 5. Balance provisional

Fijo por el maestro: 120 s de buff, recargas 2–3/120/600/1200, 25 % de vida
máxima de los escudos, radios 12 y 25, canal de 6 s, duraciones de los
debuffs. Todo lo demás de `BardoBufonConfig.Balance`, los porcentajes de la
I.3A, los costos de maná, los daños y las estadísticas de la clase son
**provisionales**, a ajustar con pruebas de balance.

- `Balance.RadioBuffParty` = 35 studs: el maestro no da radio; no es un
  valor original.
- **Sin afinidades de recepción:** fueron retiradas `AfinidadClase`,
  `AfinidadArma` y `AfinidadDe` de la configuración y del servidor.
  La propiedad `Orientacion` (física/mágica) es informativa; no interviene
  en la selección de jugadores. Se mantiene `EscuelaArma` exclusivamente
  para los ataques adaptativos de daño, que son una mecánica distinta.

## 6. Estado por habilidad

<!-- estado-bardo:inicio -->
| N.º | Id | Estado | Detalle |
| ---: | --- | --- | --- |
| 1 | `BaladaBastionArcano` | Implementado sin verificar | BARDO_001, hito C |
| 2 | `HimnoMuroBronce` | Implementado sin verificar | BARDO_002, hito C |
| 3 | `DanzaFilo` | Implementado sin verificar | BARDO_003, hito D |
| 4 | `ZapateoChispas` | Implementado sin verificar | BARDO_004, hito D |
| 5 | `BurlaDesconcertante` | Implementado sin verificar | BARDO_005, hito E |
| 6 | `ZancadillaGrotesca` | Implementado sin verificar | BARDO_006, hito E |
| 7 | `AcordeAsalto` | Implementado sin verificar | BARDO_007, hito G |
| 8 | `MalabarismoOfensivo` | Implementado sin verificar | BARDO_008, hito G |
| 9 | `AriaRefugioAstral` | Implementado sin verificar | BARDO_009, hito C |
| 10 | `SinfoniaGuardianHierro` | Implementado sin verificar | BARDO_010, hito C |
| 11 | `DanzaBerserker` | Implementado sin verificar | BARDO_011, hito D |
| 12 | `BalletConjuroAcelerado` | Implementado sin verificar | BARDO_012, hito D |
| 13 | `RisaSardonica` | Implementado sin verificar | BARDO_013, hito E |
| 14 | `ImitacionBurlesca` | Implementado sin verificar | BARDO_014, hito E |
| 15 | `OndasChoqueSonicas` | Implementado sin verificar | BARDO_015, hito G |
| 16 | `CorteArmonico` | Implementado sin verificar | BARDO_016, hito G |
| 17 | `CantoArchimagoProtector` | Implementado sin verificar | BARDO_017, hito C |
| 18 | `DanzaDiosGuerra` | Implementado sin verificar | BARDO_018, hito D |
| 19 | `BromaMacabra` | Implementado sin verificar | BARDO_019, hito E |
| 20 | `FintaHumillante` | Implementado sin verificar | BARDO_020, hito E |
| 21 | `ConciertoRuina` | Implementado sin verificar | BARDO_021, hito G |
| 22 | `DanzaCuchillosAcordes` | Implementado sin verificar | BARDO_022, hito G |
| 23 | `OdaCorazonMontana` | Implementado sin verificar | BARDO_023, hito C |
| 24 | `ZapateoArcanista` | Implementado sin verificar | BARDO_024, hito D |
| 25 | `SinfoniaCelestialGranJuglar` | Implementado sin verificar | BARDO_025, hito C |
| 26 | `BalletEpicoHorda` | Implementado sin verificar | BARDO_026, hito D |
| 27 | `BanqueteBufon` | Implementado sin verificar | BARDO_027, hito F |
| 28 | `CaosAbsolutoJuglar` | Implementado sin verificar | BARDO_028, hito F |
| 29 | `GranFinale` | Implementado sin verificar | BARDO_029, hito G |
| 30 | `DanzaMuerteAcordes` | Implementado sin verificar | BARDO_030, hito G |
<!-- estado-bardo:fin -->

«Pendiente» = el servidor la rechaza con su motivo antes de cobrar maná o
recarga (`Deshabilitada`). Una prueba estática compara esta tabla con
`PENDIENTES` del config.


## 7. Deuda y límites declarados

- **Studio y multijugador: no ejecutados.** Todo es «Implementado sin
  verificar»; la clase es NO-GO para producción hasta el guion de §8.
- **Inversión de controles del Caos (028), hito K.3:** implementada en el
  cliente sobre el `ControlModule` (teclado, mando y táctil), decidida y
  acotada por el servidor (§3.8). Límites que siguen: sin verificar en
  ninguna plataforma; no invierte con clic para moverse ni con un
  `PlayerModule` ajeno; el servidor no puede comprobar que el cliente
  invierta (un cliente modificado puede ignorarla), así que la penalización
  garantizada sigue siendo la del servidor.
- **Instrumentos y arte:** no hay ítems de laúd ni de tambor (sin precio ni
  modelo aprobados), ni animaciones de canto o baile, ni sonidos: el visual
  es el impacto genérico. Cuando existan, `EscuelaArma` podrá usarse
  exclusivamente para determinar la escuela de los ataques adaptativos.
- **Resistencia al empuje (010), auditada en el hito K.4.** Se consulta en
  un solo lugar, `CombatManager.FactorEmpuje` (−20 %, nunca inmunidad):

  | Mecanismo | ¿Mueve jugadores? | ¿Consulta la resistencia? |
  | --- | --- | --- |
  | Efecto `Empujar` del motor (Chatarrero, Summoner) | No: solo NPC no jefes | Sí |
  | Retroceso 006 y Dominio de la Distancia (Arquero) | Sí, en PvP | **No**: clase congelada |
  | Singularidad (Summoner, atrae) | Sí, en PvP | **No**: clase congelada |
  | Desplazamientos propios (tajo, gancho, legado), teletransportes, portales, monturas, revivir, anticheat y admin | — | No, a propósito (contratos estáticos lo prohíben) |

  Resultado: **sin efecto observable hoy sobre jugadores.** Integrarla en
  los desplazamientos forzados del Arquero y del Summoner exige cambiar su
  distancia y revalidar el lugar de llegada en clases congeladas: queda como
  capacidad preparada, a decidir por el dueño. No se agregó knockback nuevo.
- **Recepción universal:** ni el Druida ni el Bardo ni ninguna otra
  profesión necesitan afinidad ni arma para recibir buffs. Esto no habilita
  armas rotas para habilidades de ataque que sí las requieran.
- **Fast Switch:** no existe en el repo. Cambiar de barra o de arma no toca
  recargas (motor) ni buffs (§3.3).
- Resueltos en el hito K: el costo con descuento (K.1, ahora se valida con
  el costo efectivo) y la Zancadilla contra inmunes (K.2, un debuff
  resistido ya no queda anotado). Ver §7.2.
- **Balance:** todo lo marcado (P) en `BardoBufonConfig.Balance`, los
  porcentajes iniciales de la I.3A, costos, daños y estadísticas de la clase
  son provisionales.

### 7.1 Revisión de seguridad independiente (hito J, solo lectura)

Sin hallazgos críticos. Corregido:

| Hallazgo | Severidad | Arreglo |
| --- | --- | --- |
| La línea de visión paraba en el primer personaje: un enemigo delante de una pared dejaba pegarle al de atrás (áreas, series, debuffs, Finale). | Media | `primeraPared` excluye personajes y sigue buscando; contrato estático. |
| La Imitación no frenaba los ataques mágicos del propio Bardo (su escuela sale del arma); tampoco el Zapateo los abarataba. | Media | `ReglasBardo` recibe la escuela del arma para sus ataques adaptativos; pruebas por habilidad. |
| Broma + Caos podían llevar a un Raid Boss al −80 % aunque la matriz del Banquete le deje −20 %. | Baja | Tope por rango (`TopeDefensaBufon`: jefe −40, Raid Boss −30). |
| Debuffs ya aplicados cruzaban una fase `Invulnerable`. | Baja | El mantenimiento los quita al entrar en fase protegida. |
| Series y zona seguían pegando tras cambiar de clase. | Baja | `escuelaDe` exige que el perfil siga siendo Bardo. |
| Reembolso del canal a un jugador que se fue. | Baja | Sin reembolso si ya salió. |
| Fichas incompletas fallarían después de cobrar. | Baja | Se validan al iniciar. |
| Buffs al piso de arriba (20 studs) y sin línea de visión. | Baja | Altura 12 y línea de visión. |

Quedan, a propósito: varios
Bardos alternando la Imitación pueden encadenar silencios porque los
rendimientos arrancan al terminar uno (misma regla que el silencio del
motor); y el costo de los modificadores en cada golpe (≈10 `pcall`), que es
aceptable hoy y se medirá en Studio.

### 7.2 Hito K: correcciones (13/12)

| Punto | Qué cambió | Cómo se prueba sin Studio |
| --- | --- | --- |
| K.1 Costo efectivo | `intentarHabilidad` comparaba con `CostoMana` de la ficha: con un descuento (talento o Zapateo) rechazaba a quien podía pagar. Ahora validación previa, validación al ejecutar, cobro diferido, cobro y reembolso usan el mismo `costoDe` → `EfectosCombate.CostoEfectivo`. Nada cede el hilo entre validar y cobrar; un casteo en curso bloquea el segundo pedido. | `tests/costo-efectivo.spec.luau` y 5 contratos. |
| K.2 Debuffs resistidos | Antes de anotar, `CombatManager.ResultadoControl` + `ReglasBardo.ClasificarDebuff`: Aplicado, Refrescado, Resistido, Bloqueado o Inválido. Solo lo aplicado vale para el Corte Armónico. `Silenciar` devuelve si entró. | `tests/bardo-debuffs-resistidos.spec.luau` (10 casos) y 2 contratos. |
| K.3 Caos | Inversión real en el cliente, estado decidido por el servidor (§3.8). | `tests/bardo-caos-controles.spec.luau` y 3 contratos. |
| K.4 Empuje | `CombatManager.FactorEmpuje`, auditoría (§7). | Contratos (dónde sí y dónde no). |
| K.5 Regresiones | Invariantes de las 11 clases con todos los buffs del Bardo activos. | `tests/bardo-regresion-k.spec.luau`. |
| K.6 Diagnóstico | `workspace:SetAttribute("DiagnosticoBardo", true)`: una línea cada 5 s en F9 → Server (estados, buffs, debuffs, llamadas a modificadores, resultados de debuffs, pulsos, marcas de inversión). Apagado no cuenta nada. | Para Studio. |

También: la regla de contratos ahora falla si un contrato apunta a un
archivo que no existe (antes lo salteaba en silencio).

### 7.4 Hito L: sin posturas (13/12)

| Punto | Qué cambió |
| --- | --- |
| L.1 Servidor | `puedeBuff` sin postura; fuera el estado y las funciones de postura y su reinicio al reaparecer. `CambiarPostura` es una acción obsoleta que no hace nada (con su propio reloj, para no gastar el turno compartido de `AccionClase`); `CancelarCanal` tiene el suyo. Fuera el atributo de postura. Cambiar de clase sigue cortando la Danza. |
| L.2 Config | Fuera el tipo de postura, sus funciones y exportaciones y la espera de postura. Los pilares siguen. |
| L.3 Buffs | Histórico del hito L: se conservaron las afinidades de recepción. **Superado el 13/12:** eliminadas por decisión posterior; se conservan 120 s, fuente, refresco, mayor por SkillId, suma, topes, escudos, regeneración y modificadores. |
| L.4–L.5 Interfaz y mando | Panel informativo; fuera el selector modal y sus enlaces. El Bardo pierde R1 + ↓. |
| L.6 Silencio | Sin cambios: los Cantos son verbales (los bloquea la Imitación); los Bailes no. |
| L.7 Pruebas | `tests/bardo-sin-posturas.spec.luau` (11), prueba de catálogo sin posturas, regla estática 18 «sin posturas del Bardo» y dos contratos. |

### 7.5 Hito L.11: reembolsos seguros y cambio de clase (13/12)

**Causa raíz.** El corte de la Danza por cambio de clase colgaba del atributo
`Clase`, que se escribe **después** de que la clase, las estadísticas y el
maná ya son de la clase nueva. `CombatManager.Reembolsar` sumaba entonces el
costo del Bardo (60) al recurso nuevo y borraba del perfil la recarga de la
Danza (20 min). Además, sin cobro anotado, recalculaba un costo hipotético y
devolvía maná que nunca se cobró (un segundo reembolso de la misma
ejecución, o el de una ejecución pisada por otra de la misma habilidad).

**Orden real de los eventos al elegir otra clase** (remote `ElegirClase`,
un solo hilo; `Signal:Fire` usa `task.spawn`, así que sus manejadores corren
en el acto, y los de un atributo pueden correr al final o en el acto según
`Workspace.SignalBehavior`: el código no depende de ese orden):

1. Permiso (primera vez o probador).
2. **Nuevo:** se cierra la clase anterior: sube la generación de clase del
   jugador, se olvidan sus cobros pendientes, se corta el casteo en curso
   (`CasteoFin` y `HabilidadEstado { Cancelado }` al cliente) y corren los
   ganchos de clase. El del Bardo corta la Danza **sin reembolso** y borra
   `CanalBardo`.
3. `DataManager.SetClase`: escribe la clase; `DatosCambiados("Clase")` →
   CombatManager vuelve a subir la generación y vaciar cobros (red por si
   la clase cambiara por otra vía) y `RecalcularJugador`: estadísticas,
   vida y maná de la clase nueva **en proporción**, y el atributo `Clase`.
4. El atributo dispara la red del Bardo (ya no hay Danza que cortar).
5. `ElegirClase` limpia las recargas cortas, acota vida y maná y restaura las
   largas vigentes desde `cooldownsLargos`: la de la Danza sigue.

**Política.** Cancelación manual (o interrupción) antes del primer pulso,
siguiendo Bardo: se devuelve exactamente lo cobrado por esa ejecución (maná
y recarga). Después del primer pulso: nada. Al cambiar de clase, al morir o
al desconectarse: **nada, ni maná ni recarga** (política conservadora:
como el maná pasa de clase en proporción, devolver antes del cambio también
acreditaría el costo del Bardo en la clase nueva). La regla pura es
`ReglasBardo.ReembolsoCanal`.

**Motor (todas las clases).** `LibroCobros` anota cada cobro con su costo
efectivo real, la clase y la generación del pagador y la recarga que puso.
`Reembolsar(c, hab, seq?)` consume un cobro (el de esa ejecución o, sin
número, el más nuevo vigente, que es el de la ejecución que falla en el
mismo cuadro: hasta 8 por habilidad y 30 s), una sola vez; sin cobro no
devuelve nada; con otra clase o generación, muerto o desconectado, nada; y
la recarga (también la larga del perfil) solo se borra si sigue siendo la de
esa ejecución. La Danza guarda el número de su cobro
(`CombatManager.UltimoCobro`) y un pulso de un jugador que ya no es Bardo
corta sin reembolso.

**Efecto en otras clases.** Arquero, Summoner (también lo que paga la
invocación: la clase es la del dueño) y NPC: el reembolso legítimo sigue
igual. Cambia, a propósito: un segundo reembolso de la misma ejecución ya no
regala el costo; un disparo pisado por otro no borra la recarga del nuevo;
y un muerto o un desconectado no recibe reembolsos.

**Pruebas (puras, sin Studio):** `tests/reembolsos-cambio-clase.spec.luau`
(los 17 escenarios del pedido más vencimiento y tope), contratos de
`cobrar`, `Reembolsar`, `cerrarClaseAnterior`, `ElegirClase`, la Danza, el
gancho del Bardo, la serie y el Gran Finale; mutaciones detectadas.

**Revisión de seguridad independiente (L.11.6, solo lectura).** Sin
críticos ni altos.

| Hallazgo | Severidad | Decisión |
| --- | --- | --- |
| Sin número, el reembolso tomaba el cobro **más viejo**: si la misma habilidad había salido hace menos de 30 s y la siguiente fallaba, se devolvía el costo de la anterior y quedaba la recarga de la que no salió (con un descuento en el medio, ganancia acotada). | Media | Corregido: sin número se toma el **más nuevo** (los llamadores devuelven en el mismo cuadro del cobro). Prueba «sale A, falla B». |
| Elegir la misma clase borraba las recargas cortas sin cerrar nada (solo probadores). | Baja | Corregido: elegir la misma clase no hace nada. |
| Golpes en vuelo del Bardo (series y Gran Finale) seguían si el jugador cambiaba de clase y volvía a Bardo enseguida (solo probadores, sin recursos de por medio). | Baja | Corregido: guardan la generación de clase al lanzar y se cortan si cambió. |

Sin hallazgos en: repetir cancelaciones, orden del cambio de clase (sin
ventana entre cerrar y cambiar), recarga de 20 min de la Danza, estado de un
personaje anterior, recurso equivocado, reembolsos legítimos de Arquero,
Summoner (también lo que paga la invocación) y NPC, `CobrarDiferido` y
`ReiniciarCooldowns`.

**Límite que queda:** un llamador que, por error, pidiera dos veces el
reembolso de la misma ejecución sin número consumiría el cobro anterior de
esa habilidad (si lo hay en los últimos 30 s). El total devuelto nunca supera
lo cobrado; los llamadores actuales devuelven una sola vez por uso.

### 7.3 Revisión de seguridad independiente del hito K (solo lectura)

Sin críticos ni altos. Lo que encontró y qué se hizo:

| Hallazgo | Severidad | Decisión |
| --- | --- | --- |
| Si al terminar un casteo ya no alcanzaba el maná (un descuento que vence a mitad), el casteo quedaba a medias: barra, animación de los demás y `Casteo` sin limpiar. | Media | Corregido en `ejecutar` (contrato estático). |
| El costo efectivo redondea hacia abajo: un −6 % de talento en una habilidad de 3 de maná la deja en 2. | Media | **No cambiado, a propósito:** el motor ya redondeaba así antes del Bardo (`math.floor`); el pedido exige mantener la semántica de talentos. A decidir en balance. El descuento del Bardo tiene tope de −20 %. |
| La marca del Caos vencida quedaba en el personaje y el cliente seguía revisando cada cuadro. | Baja | El servidor la borra al vencer; el cliente apaga el bucle al restaurar. |
| Ganar inmunidad a control después de la marca dejaba hasta 1,5 s invertido. | Baja | El mantenimiento la borra si el control ya no entraría. |
| Si el `ControlModule` no estaba listo, no se reintentaba; el `Humanoid` se buscaba sin esperar. | Baja | Reintento cada 1 s mientras dure; espera del `Humanoid` (5 s). |
| El Banquete se anota aunque su silencio y su desarme fallen (habilita el Corte). | Baja | **Decisión documentada:** el Banquete no es control como un todo; su defensa y sus curas sí entran, así que cuenta como debuff vigente del Bufón. |
| `Reembolsar` sin registro de cobro devuelve el costo de la ficha. | Baja | Sin cambio en el hito K. **Corregido en el hito L.11** (§7.5): sin cobro anotado no se devuelve nada. |
| El diagnóstico armaba un texto por debuff aun apagado. | Baja | Claves fijas. |

Sin hallazgos en: validación y cobro con el mismo costo, ausencia de yields
entre validar y cobrar, el camino de las invocaciones del Summoner,
`ResultadoControl` contra el motor, `Silenciar` y sus llamadores, el estado
del Caos en el servidor, el restaurar del cliente y las conexiones,
`FactorEmpuje`, y regresiones de las otras diez clases.

## 8. Guion de Studio (sin ejecutar)

Preparado, **no ejecutado**. Dos clientes con latencia simulada (100–200 ms),
un Bardo (B), un aliado mágico (M, Mago), un aliado físico (F, Guerrero) y
un tercero fuera del grupo (X). Activar `workspace:SetAttribute("Pruebas",
true)` solo en Studio si hace falta NPCs de prueba.

Preparación
1. B elige Bardo y Bufón; las barras traen 4 por categoría.
2. B, M y F forman grupo; X queda afuera. B con espada.
3. Al aparecer, B no tiene atributo de postura y su panel muestra los textos informativos, sin botones de postura.

Uso directo (hito L)
4. B lanza la Balada (Canto) e, ni bien termina el GCD, la Danza del Filo (Baile), sin tocar nada más: las dos salen, cada una cobra su maná y arranca su propia recarga.
5. B lanza un Baile y enseguida un Canto: igual. Alternar diez veces seguidas: nunca un rechazo por modo; solo GCD y recargas.
6. Mando: R1 + ↓ no hace nada (ni abre el mapa ni lanza otra habilidad); R1 + → corta la Danza de la Muerte en curso.

Cantos, uno por habilidad
7. 001 Balada: **B, M y F** reciben +20 % defensa mágica 120 s; X no por no ser parte del grupo. Un golpe mágico a M hace menos daño; uno físico, el mismo.
8. 002 Himno: **B, M y F** reciben +20 % de defensa física, aunque B esté sin arma y M sea Mago.
9. 009 Aria: con la Balada activa, B, M y F tienen +50 % defensa mágica (dentro del tope).
10. 010 Sinfonía del Guardián: F +35 % física (empuje: sin efecto observable hoy).
11. 017 Archimago: M regenera el doble de maná y recibe −15 % de daño mágico; su crítico no cambia.
12. 023 Oda: F recibe un escudo físico del 25 %; un hechizo NO lo gasta; un golpe sí. +1 % de vida cada 5 s (24 ticks).
13. 025 Sinfonía Celestial: M sube 20 % de vida máxima conservando el porcentaje; escudo mágico del 25 % de la vida original. A los 120 s la vida máxima vuelve sin matar.

Bailes, uno por habilidad
14. 003 Danza del Filo: F +15 % de ataque.
15. 004 Zapateo de Chispas: M +15 % de poder.
16. 011 Berserker: F +30 % ataque; sus ataques Cat I físicos recargan ×1,2 más rápido.
17. 012 Ballet del Conjuro: M castea 20 % más rápido.
18. 018 Dios de la Guerra: F ataca al doble de cadencia (nunca bajo 0,4 s) y +15 pp de crítico físico.
19. 024 Zapateo del Arcanista: M paga −20 % de maná en hechizos y recarga −10 % los no exactos; un hechizo Cat II–IV de otra clase mantiene su recarga exacta.
20. 026 Ballet Épico: F inflige +50 % de daño físico; su daño mágico no cambia.

Reglas de 120 s
21. Cronometrar uno: 120 s exactos en el marco de Party, que cuenta 120 → 0 también para M y F.
22. Relanzar el mismo buff a los 60 s: vuelve a 120, no se duplica.
23. Dos Bardos (B y B2) con la misma habilidad: cuenta una vez; al vencer la de B sigue la de B2.
24. Alternar Cantos y Bailes, cambiar de barra y de arma con buffs activos: siguen hasta 120 s.
25. M muere: pierde sus buffs del Bardo. B muere: los de M siguen.
26. Salir y volver al grupo con buffs activos: siguen; relanzar no los duplica.
27. Recarga ≠ duración: la 025 dura 120 s pero no se puede relanzar hasta 1200 s, aun reconectando o cambiando de clase.

Bufón, uno por habilidad
28. 005 Burla a un NPC: falla notablemente más sus golpes 6 s.
29. 006 Zancadilla: −30 % de movimiento 4 s.
30. 013 Risa contra un común: se rechaza sin cobrar; contra un élite: +20 % de daño recibido 8 s.
31. 014 Imitación a un jugador (PvP habilitado): no puede castear hechizos ni curas; sí golpes físicos. Si estaba casteando magia, se interrumpe. Repetirla: la segunda dura menos (rendimientos).
32. 019 Broma: el objetivo recibe más daño 10 s; con el Caos encima, la defensa no baja de −80 %.
33. 020 Finta a un Asesino: su próximo crítico por la espalda no es crítico; el siguiente sí.
34. 027 Banquete a un común (silencio, desarme, sin curas), a un jefe (3 s, curas a la mitad) y a un jefe en fase `Invulnerable` (rechazado sin cobrar).
35. 028 Caos: enemigos en 25 studs reciben daño leve, lentitud y defensa baja 8 s; un jefe conserva defensa; uno detrás de una pared, nada. En PvP, aviso de mareo en el afectado.

Daño adaptativo, uno por habilidad
36. 007 Acorde con espada (físico) y con báculo (mágico): cambian el número y el tipo.
37. 008 Malabarismo: tres golpes; con arco equipado se rechaza sin cobrar.
38. 015 Ondas: solo los del cono de adelante; nadie detrás de una pared.
39. 016 Corte: crítico seguro solo si el objetivo tiene un debuff del Bufón.
40. 021 Concierto: 12 studs alrededor, máximo 8.
41. 022 Cuchillos: cinco golpes; cambiar de arma a mitad: los restantes usan la escuela nueva; equipar un arco: se corta.
42. 029 Finale: cuatro descargas en línea; una pared corta la línea.
43. 030 Danza de la Muerte: 6 pulsos; moverse 3 studs la corta; cancelarla antes del primer pulso devuelve maná y recarga; completa marca +15 % de daño recibido 8 s.

Seguridad y cierre
44. Remotes falsificados: `AccionClase("CambiarPostura", "SONG")`, `("CambiarPostura", "DANCE")`, números, NaN o spam: sin efecto (ni estado, ni buffs, ni maná, ni habilidades) y «Cancelar Danza» sigue respondiendo.
45. X intenta recibir un buff estando cerca: nunca.
46. Otra instancia (mazmorra) a menos de 35 studs: no recibe.
47. Regresión: una ronda corta con Asesino, Arquero, Summoner (dos Summoners con Pulso: siguen +15 %), Chatarrero, Buffer y Druida.
48. Métricas opcionales: `MedidorRendimiento` con 5 en Party y el Caos activo.

Hito K (agregados el 13/12, sin ejecutar)
49. K.1: M con 90 de maná y el Zapateo activo lanza un hechizo de 100: sale y cobra 80. Con 79, se rechaza sin cobrar.
50. K.1: Zapateo que vence a mitad de un casteo de 100 con 90 de maná: al terminar se rechaza sin cobrar.
51. K.1: spamear una habilidad desde dos ventanas (macro): un solo cobro y una sola recarga.
52. K.1: una clase con un talento de costo (`Costo` en su árbol) lanza con el maná justo del costo rebajado (regresión de talentos).
53. K.2: Zancadilla a un jugador con la Danza de Sombras (inmune a control): «Resistido»; un Corte Armónico inmediato NO es crítico seguro.
54. K.2: Zancadilla a un común y Corte: crítico seguro. A un jefe en fase `Invulnerable`: «Protegido», se devuelve el costo.
55. K.2: Imitación a un NPC inmune: no queda anotada; purificar una Zancadilla vigente: el Corte vuelve a la tirada normal.
56. K.3 teclado: dentro del Caos, W va hacia atrás y A hacia la derecha; la cámara no se invierte; el salto, las habilidades 1–4, las pociones y el chat funcionan.
57. K.3 mando: el stick izquierdo invertido; R1+combinaciones, la mochila y los menús, normales.
58. K.3 táctil: joystick virtual y dinámico invertidos; los botones y paneles, normales.
59. K.3: al salir de la zona, a los ≤ 1,5 s vuelve el movimiento normal; morir dentro: reaparece normal; purificar: vuelve al instante.
60. K.3: un jugador inmune a control (Danza de Sombras) no queda invertido; con 200 ms de latencia la duración no se alarga.
61. K.3: con clic para moverse activado, el Caos no invierte (limitación declarada) y la lentitud sí está.
62. K.4: un Guerrero con la Sinfonía del Guardián recibe el Retroceso de un Arquero: se mueve igual (no integrado, documentado). El `Empujar` del motor solo mueve NPC, que nunca reciben buffs del Bardo: sin efecto observable.
63. K.6: `DiagnosticoBardo` encendido con 5 en Party y el Caos: anotar las cifras; apagado, ninguna línea.

Hito L (agregados el 13/12, sin ejecutar; B Bardo y M Mago bastan también para probar efectos físicos, F Guerrero es opcional)
64. B lanza la Balada del Bastión Arcano (Canto defensivo, mágico) a la Party.
65. Sin cambiar de modo, ni bien su GCD lo permite, lanza el Zapateo de Chispas (Baile ofensivo, mágico).
66. M recibe ambos: +20 % de defensa mágica y +15 % de poder a la vez.
67. El marco de Party de M muestra los dos buffs con su tiempo restante, cada uno desde su propio lanzamiento.
68. Cada uno vence exactamente 120 s después de su aplicación individual (el segundo, un GCD más tarde que el primero).
69. Las recargas son independientes: relanzar la Balada a los 3 s no toca la recarga del Zapateo, y viceversa.
70. Repetir con F (Himno del Muro de Bronce + Danza del Filo): mismos resultados con los buffs físicos.
71. Imitación Burlesca sobre B (PvP): no puede cantar (verbal) ni usar ataques con báculo; sí puede bailar y pegar con espada.
72. B aturdido: no puede lanzar ni Cantos ni Bailes; muerto, sus buffs ya aplicados en M siguen; reaparecido, usa los dos pilares sin elegir nada.
73. B cambia de clase y vuelve a Bardo: sus barras y las recargas largas (120/600/1200 s) siguen; ninguna postura aparece.

Hito L.11 (agregados el 13/12, sin ejecutar; B Bardo probador con el cambio de clase de Studio, M Mago en Party)
74. B lanza la Danza de la Muerte y la cancela antes del primer pulso: vuelve el maná exacto (anotarlo antes y después) y la recarga queda libre.
75. Con el Zapateo del Arcanista activo (descuento), B lanza la Danza, espera que el Zapateo venza y cancela antes del primer pulso: vuelve lo descontado, no el costo lleno.
76. B lanza la Danza, deja pasar un pulso y cancela: no vuelve nada; la recarga de 20 min sigue.
77. B lanza la Danza y antes del primer pulso cambia a Mago: el maná del Mago es la proporción que tenía el Bardo ya cobrado (no +60); la barra de canal desaparece; ningún pulso pega después.
78. Repetir el 77 cambiando a Guerrero, y otra vez en el segundo y en el tercer pulso.
79. B cambia a Mago y vuelve a Bardo enseguida: la Danza no vuelve a pulsar y su recarga de 20 min sigue (también después de reconectar).
80. B pulsa «Cancelar Danza» dos veces seguidas (y con spam): una sola devolución.
81. B pulsa «Cancelar Danza» y cambia de clase en el mismo instante: o se devolvió al Bardo (antes del cambio) o nada; nunca al Mago.
82. B muere durante la Danza: no vuelve nada; reaparece con la recarga intacta. B se desconecta durante la Danza: al volver, la recarga sigue.
83. Un Mago con un casteo largo cambia a Guerrero a mitad: el casteo se corta (desaparece la barra), no se cobra nada y no sale el hechizo.
84. Regresión de reembolsos: un Arquero con un disparo que no puede salir recupera maná y munición una vez; un Summoner cuya invocación no aparece recupera el costo; con la consola, ningún reembolso duplicado.

Recepción universal (revisión 13/12, sin ejecutar en Studio):
85. B sin Party, sin arma: cantar 001 (Balada) y bailar 003 (Danza del Filo); ambos se ejecutan, cobran los recursos normales y aplican buffs a B (120 s) sin mensaje de afinidad ni rechazo por Party.
86. B en Party solo con Mago(s): aplicar 002 Himno de defensa física y 003 Danza del Filo (ataque físico). B y todos los Magos válidos reciben ambos buffs sin diferencia de magnitud ni duración, aunque usen magia.
87. B en Party solo con Guerreros: aplicar 001 Balada mágica y 004 Zapateo mágico; todos reciben ambos buffs, incluido B.
88. Party mixta de Bardo, Druida sin arma, Mago, Guerrero, Healer y Summoner: lanzar los 14 Cantos/Bailes respetando cooldowns. Todos los miembros vivos y en radio reciben cada buff sin filtro de clase, raza ni tipo de arma.
89. Dos Bardos: cada Bardo recibe su propio buff una vez; el buff idéntico de dos fuentes conserva la política de acumulación existente.
90. X ajeno a Party, jugador enemigo, fuera de alcance, en otra instancia o detrás de pared: no recibe el buff. No cambiar ni el radio ni la altura.
91. Buff físico/mágico contra receptores con arma rota o sin arma: reciben el efecto si son miembros elegibles, pero los ataques que exijan arma conservan sus restricciones.
92. Verificar con 100–200 ms de latencia, dos clientes y reingresos de Party: no duplicar el buff ni filtrar por clase. La salida/reentrada no elimina retroactivamente un buff ya aplicado.
