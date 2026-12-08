# Asesino — matriz, integración y estado

La clase Asesino según el documento maestro
(`RAIDBLOX_PROMPT_MAESTRO_ASESINO.md`), integrada al motor real de RaidBlox.
Este documento es la referencia: qué hace cada habilidad, con qué pieza del
motor, en qué estado está, y qué decisiones de integración se tomaron y por
qué.

**Regla de los estados.** Ninguna habilidad figura como terminada por tener
datos, un efecto visual o un placeholder. Los estados son los del documento:

| Estado | Qué quiere decir |
| --- | --- |
| Pendiente | no empezó |
| En desarrollo | hay código, pero no cumple todavía lo que pide el documento |
| Implementado sin verificar | cumple en el código y pasa las pruebas automáticas; **no se probó en Studio** |
| Probado | hay evidencia de una ejecución real en Studio |
| Integrado y validado | probado con otras clases, en grupo, en mazmorra y en PvP |
| Bloqueado | depende de una decisión o de algo que no existe |

Hoy ninguna pasa de *Implementado sin verificar*, porque nada se ejecutó en
Studio todavía. Las pruebas de Studio están en `tareas-studio.md`.

---

## 1. Decisiones de integración (las tuyas, del 07/12)

| # | Decisión | Cómo quedó |
| --- | --- | --- |
| 1 | Clase persistida `Asesino` | se conserva; no hay `ASSASSIN` ni migración de clase |
| 2 | Ids descriptivos con `Numero` 1–30 | ids en PascalCase desde el nombre, `Numero` en el orden del documento, nombres completos tal cual |
| 3 | Las cuatro viejas no reemplazan a las nuevas | `Punalada`, `Veneno`, `Sombras` y `Ejecucion` salen del catálogo; los nueve talentos se reapuntan (sección 4) |
| 4 | Sigilo básico propio, distinto de Vanish, sin habilidad 31 | acción de clase fuera del catálogo (sección 5) |
| 5 | Cooldowns, calidades y duraciones del documento | exactos; los costos de maná son iniciales y configurables |
| 6 | UNLOCK y UNTRAP reales, opcionales para las demás clases | registros de servidor; nada obligatorio pasa por una cerradura |
| 7 | Loadouts de clases distintas no se mezclan | barras guardadas por clase; era un bug real (sección 3) |
| 8 | Motor compartido, sin tocar el trabajo visual | extensiones al motor, no un motor paralelo; todo lo que se crea en el mundo es temporal de la partida |

---

## 2. Matriz de las 30 habilidades

**Clasificación** (pedida por el prompt de adaptación):
**S** ya soportada por el motor · **P** parcialmente soportada ·
**E** requiere extensión del motor · **N** requiere mecánica nueva ·
**B** bloqueada por una decisión de diseño.

La columna **Mecanismo** dice con qué pieza se implementa. «Efecto» es un tipo
de `HabilidadTipos.Efecto`; «especial» es una mecánica registrada con
`CombatManager.RegistrarEspecial` desde `AsesinoManager`.

| N.º | Id | Nombre | Calidad | Cat | CD | Clas. | Mecanismo | Estado |
| ---: | --- | --- | --- | :-: | --- | :-: | --- | --- |
| 1 | `EstocadaRapida` | Estocada Rápida | Común | I | 2,5 s | N | especial: golpe con daga + 1 punto de combo, espalda | ver §9 |
| 2 | `GolpeBajo` | Golpe Bajo (Slow) | Común | I | 3 s | E | efecto nuevo `Ralentizar` (−35 %, 3 s) | ver §9 |
| 3 | `PasoSombra` | Paso Sombra (Micro-Teleport) | Inusual | I | 3 s | N | especial: 6 studs detrás del objetivo, suelo y paredes validados | ver §9 |
| 4 | `CorteVenenoso` | Corte Venenoso (DoT) | Inusual | I | 3 s | P | golpe + veneno tipado de 6 s | ver §9 |
| 5 | `PosturaEvasiva` | Postura Evasiva | Común | I | 3 s | E | efecto nuevo `Bono` (+20 pp esquiva física, 4 s) | ver §9 |
| 6 | `ArrojadizaDaga` | Arrojadiza de Daga | Común | I | 3 s | P | golpe a distancia con línea de visión + `Interrumpir` | ver §9 |
| 7 | `GolpePuntosVitales` | Golpe en los Puntos Vitales | Inusual | I | 3 s | N | especial: consume los combos, crítico forzado | ver §9 |
| 8 | `ReflejoVeloz` | Reflejo Veloz | Común | I | 3 s | E | limpieza filtrada: solo ralentizaciones | ver §9 |
| 9 | `DesbloqueoMaestro` | UNLOCK (Desbloqueo Maestro de Mazmorra) | Rara | II | 120 s | N | `CerradurasManager` + `DesafiosGanzua` (minijuego validado en servidor) + `CobroDiferido` | ver §9 |
| 10 | `DesarmeTactico` | UNTRAP (Desarme Táctico de Trampas) | Rara | II | 120 s | N | `TrampasManager`: detección, ventana de 30 s, desarme con reserva y el mismo minijuego | ver §9 |
| 11 | `ToxinaParalizante` | Inyección de Toxina Paralizante | Rara | II | 120 s | P | `Aturdir` 3 s, rechazado contra jefes y élites | ver §9 |
| 12 | `CorteTendon` | Corte de Tendón (Inmovilización) | Rara | II | 120 s | S | `Inmovilizar` 4 s (los jefes ya son inmunes) | ver §9 |
| 13 | `BombaHumoTactica` | Bomba de Humo Táctica (Ceguera AoE) | Rara | II | 120 s | E | efecto nuevo `Cegar` en 8 studs: los golpes del cegado fallan | ver §9 |
| 14 | `DobleDagaGiratoria` | Doble Daga Giratoria (AoE Menor) | Rara | II | 120 s | S | área centrada en uno mismo | ver §9 |
| 15 | `PozoAcidoCorrosivo` | Pozo de Ácido Corrosivo | Rara | II | 120 s | N | zona temporal que debilita la defensa de quien está adentro | ver §9 |
| 16 | `InstintoAsesino` | Instinto Asesino | Rara | II | 120 s | E | efecto nuevo `Bono` (+30 pp crítico, 8 s, tope 100 %) | ver §9 |
| 17 | `Vanish` | VANISH (Invisibilidad de Combate) | Épica | III | 600 s | P | `Invisible` 6 s con opciones (modo, amenaza de jefes, indetectable); los Raid Bosses con `TrueSight` lo ven | ver §9 |
| 18 | `EjecucionSombria` | Ejecución Sombría (Daño Crítico Masivo) | Épica | III | 600 s | E | multiplicador de espalda por habilidad: x3 exacto | ver §9 |
| 19 | `TormentaCuchillasVenenosas` | Tormenta de Cuchillas Venenosas | Épica | III | 600 s | P | cono + daño + veneno tipado | ver §9 |
| 20 | `MantoSombras` | Manto de Sombras (Inmunidad Parcial) | Épica | III | 600 s | S | `Reduccion` 50 %, 8 s | ver §9 |
| 21 | `AsesinatoCadena` | Asesinato en Cadena (Dash Letal) | Épica | III | 600 s | N | especial `Cadena`: `EfectosCombate.RecorridoCadena` + revalidación por salto + `AntiCheat.Mover` | ver §9 |
| 22 | `SifonVidaOscuro` | Sifón de Vida Oscuro (Robo de Vida) | Épica | III | 600 s | E | 6 s; 50 % del daño real de los **ataques básicos** (`AtaqueBasico`), vía `GolpeResuelto` y `CombatManager.Curar` | ver §9 |
| 23 | `CriptoAnalisis` | Cripto-Análisis (Desarme de Élite) | Épica | III | 600 s | N | `CerradurasManager.Descifrar`: mismo registro y autorizaciones, sin minijuego | ver §9 |
| 24 | `SombraPersistente` | Sombra Persistente (Clon Distractor) | Épica | III | 600 s | N | `CombatManager.RegistrarSenuelo` + `Provocar` de los monstruos de la instancia; uno por Asesino | ver §9 |
| 25 | `DanzaSombrasSuprema` | DANZA DE SOMBRAS SUPREMA (Transformación Letal) | Legendaria | IV | 1200 s | E | estados por tiempo del motor (25 s): ataques acelerados con piso, crítico garantizado, inmunidad a control | ver §9 |
| 26 | `AsesinatoEclipse` | ASESINATO ECLIPSE (El Fin del Objetivo) | Legendaria | IV | 1200 s | E | `CombatManager.DanioDirecto` con fracción de vida máxima por categoría (PvE, élite, jefe, Raid Boss, PvP) | ver §9 |
| 27 | `CampoEjecucionOculto` | CAMPO DE EJECUCIÓN OCULTO | Legendaria | IV | 1200 s | N | cúpula de `ZonasCombate` (10 s): `Cegar` renovado + cortes, solo en la instancia | ver §9 |
| 28 | `FestinMilVenenos` | El Festín de los Mil Venenos | Legendaria | IV | 1200 s | N | `CombatManager.ConsumirVenenos` (todo primero) + `DanioDirecto`; política de fuentes configurable | ver §9 |
| 29 | `DominioSilencioAbsoluto` | Dominio del Silencio Absoluto | Legendaria | IV | 1200 s | P | `Silenciar` con opciones (`ReduccionJefes`, `Rendimientos`) + `Interrumpir`; área `MismaInstancia` | ver §9 |
| 30 | `LegadoAsesino` | El Legado del Asesino (Resurgimiento Umbrío) | Legendaria | IV | 1200 s | N | `CombatManager.RegistrarPrevencionMuerte`: dentro de `aplicarDanio`, antes de bajar la vida | ver §9 |

**Cuenta por categoría:** I = 8 · II = 8 · III = 8 · IV = 6. Una prueba lo exige.

**Cuenta por clasificación:** S = 3 · P = 6 · E = 9 · N = 12 · B = 0. Ninguna
quedó bloqueada: las cinco decisiones que el documento no fijaba las tomé y
están en la sección 6, todas configurables.

### Dependencias que cruzan varias habilidades

- **Dagas**: 1, 3, 4, 6, 7, 11, 12, 14, 18, 19, 21, 26 exigen un arma de tipo
  `Daga` o `DagaDoble`. El motor no tenía tipo de arma; ver sección 3.
- **Golpe con resultado**: 1, 7, 18, 21, 26 necesitan saber si el golpe pegó,
  si fue crítico y si fue por la espalda, para dar combos o curar. El motor
  aplicaba el daño y no devolvía nada; ver sección 3.
- **Venenos tipados**: 4 y 19 los aplican, 28 los detona. Los daños en el tiempo
  del motor no sabían de qué habilidad venían.
- **Zonas temporales**: 15 y 27 comparten un único ciclo de zonas, no un bucle
  por zona.

---

## 3. Incompatibilidades de integración, y cómo se resolvieron

### 3.1 Barras: un bug real que esta clase iba a disparar al primer cambio

`ChatarreroManager` guardaba las barras en `datos.Barras`, **una sola lista para
todas las clases**. Un jugador que había acomodado sus barras de Chatarrero y se
cambiaba a Asesino conservaba esa lista, y como `CombatManager` no deja lanzar
una habilidad que no esté en las barras, **no habría podido lanzar nada**. La
generalización del 06/12 cubrió el default, no este caso: el default solo se usa
cuando la lista está vacía.

Ahora las barras se guardan **por clase** (`BarrasPorClase[clase]`), y el
handler de `BarraAlternar` salió de `ChatarreroManager` a un módulo compartido.
La lista vieja se sigue leyendo como respaldo **solo si todas sus habilidades
son de la clase actual**, así que un perfil que ya existía conserva su loadout
de Chatarrero y no le contamina el de Asesino. Es un campo opcional nuevo: no
hace falta subir la versión del esquema ni migrar datos.

### 3.2 Talentos: se reapuntan sin tocar el progreso

El progreso de talentos se guarda **por id de talento**
(`Talentos[HojaFina] = 3`), no por habilidad. Entonces reapuntar el campo
`Habilidad` de cada talento en la config conserva los puntos de todos los
Asesinos sin escribir un solo perfil. Ver sección 4.

### 3.3 Las cuatro habilidades viejas no dejan nada colgado

Verificado antes de sacarlas: ninguna tenía recarga de 60 s o más (la mayor era
20 s), así que no hay recargas largas guardadas con esos ids; el Asesino no
tenía barras, así que no hay loadouts con esos ids; y los talentos ya se
resuelven con 3.2. Las entradas de `VisualConfig` se reemplazan por las de las
treinta.

### 3.4 Invisibilidad y jefes: un cambio compartido, a propósito

Hoy la IA **saca de la tabla de amenaza a cualquier invisible, jefes incluidos**,
y un jefe que se queda sin nadie **se reinicia entero**. Con un Asesino solo,
volverse invisible frente a un jefe le devolvía toda la vida. El documento lo
prohíbe («Vanish no debe resetear la pelea», «no reiniciar la salud de Raid
Bosses»).

El cambio va en el motor compartido, porque el documento también pide no tener
invisibilidades incompatibles entre clases: **los jefes ya no pierden a un
invisible**, y Vanish les baja la amenaza a la mitad en vez de borrarla. Afecta
también a la Bomba de Humo del Chatarrero, que es la otra invisibilidad del
juego, y está bien que la afecte: era el mismo agujero.

### 3.5 Detección: hoy el invisible es indetectable

El documento pide que la detección no sea automática pero tampoco imposible. Hoy
es imposible. Se agrega percepción a la IA: un NPC detecta a un oculto que está
**adelante suyo, dentro de su radio y con línea de visión**. Por la espalda no
detecta nunca, que es lo que hace posible el Backstab. Los jefes tienen radio y
ángulo más grandes. Vale para cualquier invisible, de cualquier clase.

### 3.6 Backstab: horizontal y por habilidad

`porLaEspalda` medía en 3D con umbral fijo −0,3. Ahora mide **en el plano
horizontal** (saltar encima de alguien no es estar detrás) con el umbral del
documento, −0,5, configurable. Y una habilidad puede declarar su propio
multiplicador de espalda: Ejecución Sombría usa **x3 exacto** en vez del crítico
forzado general.

### 3.7 Dagas: el motor no tenía tipo de arma

`ItemCatalog` tenía `SlotEquipo = "ArmaPrincipal"` y nada más. Se agrega
`TipoArma` a las armas, dos dagas al catálogo y el chequeo en el servidor antes
de lanzar. Para no dejar sin habilidades a un Asesino que ya existe y tiene una
espada, **el servidor le da una daga inicial** a todo Asesino que no tenga
ninguna, al elegir la clase o al entrar. Es idempotente: mira si ya tiene una.

### 3.8 Cooldowns exactos frente a talentos y consumibles

El documento dice «cooldown exacto» para las categorías II, III y IV. Los
talentos modifican recargas, así que **ningún talento de recarga apunta a una
habilidad de Cat II a IV**, y los de Cat I quedan en 2 s o más con el árbol
lleno. Una prueba lo verifica.

Queda un modificador que no decidí yo: los **consumibles de prisa** acortan la
recarga de cualquier habilidad de cualquier clase, hasta 90 %. Es un sistema
compartido y el Chatarrero lo tiene igual. **Si querés que las Cat II a IV del
Asesino sean inmunes a la prisa, decímelo**: es una línea, pero vuelve especial a
una clase.

### 3.9 Ceguera: la del Chatarrero es un aturdimiento

La Bomba de Humo del Chatarrero «ciega» aplicando `Aturdir`. El documento dice
explícitamente que la ceguera del Asesino no son partículas y que tiene que
penalizar los ataques. Se agrega un efecto real, `Cegar`: los golpes directos
de un cegado fallan con alta probabilidad, en el mismo punto donde hoy se
resuelven el fallo por nivel y la esquiva. **No toqué al Chatarrero**: queda
anotado como deuda, porque cambiar su habilidad es una decisión tuya.

### 3.10 La acción contextual invoca la misma habilidad

Forzar una cerradura con el prompt y lanzar UNLOCK desde la barra son **el mismo
camino**: `CombatManager.IntentarPorId`, con las mismas validaciones de clase,
barra, recarga y maná. Si no está equipada, el prompt lo dice. No hay una ruta
oculta que se saltee la barra o la recarga.

### 3.11 Recarga de UNLOCK: se cobra al abrir, no al intentar

El flujo del documento aplica el cooldown en el paso 15, **después** de abrir.
El motor cobraba siempre al lanzar. Se agrega `CobroDiferido`: la habilidad
valida maná al empezar y cobra maná y recarga solo cuando el servidor confirma
la apertura. Un intento fallido no cobra, pero bloquea un nuevo intento por
unos segundos, para que fallar no sea gratis.

### 3.12 Remotes: cuatro, no doce

El documento sugiere doce remotes `Assassin*`. El proyecto tiene un registro
central de remotes con una regla estática que exige un solo handler por remote.
Se usan los que ya existen (`UsarHabilidad`, `BarraAlternar`) y se agregan
cuatro genéricos: `AccionClase` (el sigilo básico, reutilizable por otras
clases), `CerraduraDesafio`, `CerraduraRespuesta` y `TrampasDetectadas`.

### 3.13 Lo que el documento nombra y el juego no tiene

El documento habla de quince clases y de servicios como `PoisonService` o
`DeathPreventionService`. RaidBlox tiene nueve clases, y esos servicios no
existen con esos nombres. Equivalencias:

| El documento dice | En RaidBlox |
| --- | --- |
| ClassService | `ClassConfig` + `DataManager` |
| CombatService, DamageService, CooldownService, StatusEffectService | `CombatManager` |
| SkillLoadoutService | `BarrasManager` (nuevo, compartido) |
| ThreatService, EnemyAIService | `EnemyManager` |
| PoisonService, CrowdControlService | `CombatManager` (venenos tipados y control, extendidos) |
| DeathPreventionService | `CombatManager.RegistrarPrevencionMuerte` (nuevo) |
| LootService | `LootManager` |
| PartyService | `GrupoManager` |
| DungeonService | `MazmorraManager` |
| LockService, TrapService | `CerradurasManager`, `TrampasManager` (nuevos, compartidos) |
| AsesinoData, AssassinBalanceConfig | `AsesinoConfig` (catálogo y balance juntos, como el Chatarrero) |
| AsesinoServer, Assassin*Service | `AsesinoManager` |

El Chamán y el Summoner que el documento menciona **no existen**. Los registros
de trampas y la detección quedan preparados para ellos, pero no hay nada que
integrar todavía.

---

## 4. Los nueve talentos, reapuntados

| Talento | Nivel | Antes | Ahora | Por qué |
| --- | :-: | --- | --- | --- |
| Hoja fina | 1 | Punalada | Estocada Rápida (1) | sucesora del ataque básico |
| Dosis justa | 1 | Veneno | Corte Venenoso (4) | el mismo veneno de 6 s |
| Paso silencioso | 1 | Sombras | Paso Sombra (3) | recarga en Cat I: 3 s → 2,52 s con 4 rangos |
| Golpe de gracia | 1 | Ejecucion | Golpe en los Puntos Vitales (7) | el golpe de gracia del combo |
| Entre costillas | 2 | Punalada | Estocada Rápida (1) | recarga en Cat I: 2,5 s → 2,2 s con 4 rangos |
| Veneno lento | 2 | Veneno | Corte Venenoso (4) | el mismo veneno |
| Sombra larga | 2 | Sombras | Vanish (17) | **cambia de recarga a costo**, ver abajo |
| Sentencia firme | 3 | Ejecucion | Ejecución Sombría (18) | la ejecución por la espalda |
| Manos limpias | 3 | * | * | sin cambios |

**El único talento que cambia de efecto es Sombra larga.** Su habilidad era
Sombras —invisibilidad de 6 s en combate—, cuya sucesora directa es Vanish. Pero
Vanish tiene recarga exacta de 600 s, y un talento de recarga la rompería. Pasó
de −5 % de recarga por rango a −5 % de costo por rango. Los puntos gastados se
conservan; lo que compran es distinto, y por eso está escrito acá.

---

## 5. Sigilo básico: diseño antes de implementarlo

Pediste documentarlo antes de escribirlo. Es una **acción de clase, no una
habilidad del catálogo**: no ocupa barra, no tiene número, y las treinta siguen
siendo treinta.

**Cómo se activa.** Tecla `B` en teclado, un botón en pantalla para móvil y, en
gamepad, el **menú radial de L3** (mantener 0,5 s; la pulsación corta sigue
siendo la montura). Elegí con la palanca derecha y soltá L3. Si la centrás antes
de soltar, cancelás. Desarmar Trampa solo se ofrece con una trampa detectada al
alcance y disponible. Las acciones viajan por `AccionClase` y el servidor decide.

**Cuándo se puede.**

- Solo Asesinos, vivos, sin aturdir y sin castear.
- **Fuera de combate**: seis segundos sin pegar ni recibir daño, el mismo umbral
  que ya usa la regeneración. Esta es la diferencia de fondo con Vanish, que se
  usa en medio de la pelea.
- Ocho segundos después de haber salido del sigilo, para que entrar y salir no
  sea gratis.

**Mientras dura.**

- Oculto para el servidor: los enemigos no lo eligen como objetivo y no lo
  detectan salvo por la percepción de 3.5.
- Camina al 70 % de su velocidad.
- **Hasta 60 segundos**, para que no haya sigilo permanente por descuido.
- Puede usar habilidades que no son ataques sin romperlo: Paso Sombra (para
  ponerse detrás), Reflejo Veloz, UNLOCK, UNTRAP.

**Qué lo rompe.** Un ataque (que recibe el multiplicador de apertura), recibir
daño, ser detectado, apretar la tecla otra vez, que se termine el tiempo, morir
y cambiar de clase.

**La recompensa.** El primer golpe desde el sigilo multiplica por 1,5 (apertura),
y se suma al Backstab si además está detrás. Es lo que hace que valga la pena
acercarse despacio.

**En qué se diferencia de Vanish:**

| | Sigilo básico | Vanish (17) |
| --- | --- | --- |
| Cuándo | solo fuera de combate | en combate |
| Duración | hasta 60 s | 6 s |
| Velocidad | 70 % | normal |
| Amenaza | no la toca (no hay pelea) | la borra en NPC comunes, la baja a la mitad en jefes |
| Costo | ninguno, espera de 8 s | maná, recarga de 600 s |
| Ocupa barra | no | sí, Cat III |

---

## 6. Decisiones que el documento no fijaba

Las tomé para que nada quede bloqueado. Todas viven en `AsesinoConfig.Balance` y
se cambian sin tocar código.

| Qué faltaba | Lo que puse | Por qué |
| --- | --- | --- |
| **Postura Evasiva: recarga de 3 s y duración de 4 s** | tras terminar, 6 s de «agotamiento» sin poder volver a ganarla | con recarga más corta que la duración la esquiva sería permanente, y el documento lo prohíbe; así queda 40 % del tiempo |
| Duración de la protección del Legado | 30 s después de lanzarla | el documento dice «mientras la protección está activa» sin decir cuánto |
| Eclipse por categoría | común 25 %, élite 10 %, jefe 4 %, Raid Boss 2 %, jugador 20 % de la vida máxima (`Balance.Eclipse.Fracciones`) | el documento pide un porcentaje elevado con límites para Raid Bosses, sin número; manda la categoría más protegida |
| «Velocidad de ataque x2» en Danza | recarga y bloqueo global a la mitad **solo de los ataques** (Cat I que dañan), con piso de 0,4 s (`ClassConfig.GCDMinimo`); el daño por golpe y las demás recargas no cambian | el motor no tiene ataque automático: el ataque son las habilidades de Cat I que dañan |
| «Ataques básicos» en Sifón | **corregido el 08/12**: solo habilidades marcadas `AtaqueBasico` (hoy, Estocada Rápida, sucesora de la Puñalada). Antes decía «habilidades de daño de Cat I», que no es lo que pide el documento | «ataques básicos», no «cualquier Cat I» |
| «Daño de sombras» en Eclipse | escuela mágica | el motor tiene dos escuelas; la mágica no se esquiva, como corresponde |
| «+30 % de crítico» | +30 puntos porcentuales | el documento aclara «puntos porcentuales» para la esquiva; uso el mismo criterio |
| Duración de la ceguera del humo | 4 s | «configurable», sin valor |
| Radio de la Tormenta, del Campo y del Silencio | 15, 14 y 30 studs | el documento dice «cono», «cúpula» y «área enorme» |
| Costos de maná | entre 0 y 50, ver catálogo | el documento dice que no estaban fijados |
| Tope de esquiva con Postura Evasiva | 50 % (`EsquivaMaximaTemporal`); la esquiva de estadísticas sigue en 30 % | con el tope de 30 % un personaje ágil no ganaría nada con la postura |
| Tope de crítico con Instinto | el mismo 75 % de las estadísticas (`CriticoMaximo`) | +30 no puede llevar a nadie a crítico casi seguro |
| Ceguera contra golpes mágicos | no los afecta: falla el 75 % de los golpes **físicos** directos | apuntar un hechizo no depende de ver el filo; los periódicos tampoco fallan |
| Ceguera y ralentización sobre jefes | ceguera a la mitad (como el aturdimiento); ralentización completa | el documento solo exime a los jefes de la parálisis y la inmovilización |
| Vanish y el daño recibido | no lo rompe; lo rompe atacar | un veneno lo cortaría en el primer tick y la habilidad no serviría de escape |
| Vanish y la detección | indetectable sus 6 s, **salvo para los Raid Bosses con `TrueSight`** (radio 18, 120° a cada lado; configurable en `ClassConfig.DeteccionSigilo.TrueSight`, apagable por jefe en `RaidBloxConfig`) | se usa en plena pelea: con detección por cono sería inútil; los Raid Bosses son la excepción pedida (07/12) |

---

## 7. Matrices adicionales

### Estados del sigilo

| Estado del documento | En el servidor |
| --- | --- |
| Visible | `InvisibleHasta = 0` |
| EnteringStealth | el pedido de `AccionClase` validado; instantáneo |
| Stealthed | `InvisibleHasta > ahora`, `Sigilo = "Basico"` o `"Vanish"` |
| Revealed | detectado por un NPC: se termina y se anuncia «¡Detectado!» |
| StealthBroken | atacó o recibió daño |
| ExitingStealth | apretó la tecla o se terminó el tiempo |

### Puntos de combo

| Regla | Cómo |
| --- | --- |
| Máximo | 5, configurable |
| Dueño y objetivo | por jugador, atados a un objetivo; cambiar de objetivo los descarta |
| Generación | Estocada Rápida +1, +1 más si fue por la espalda; solo si el golpe pegó |
| Consumo | Golpe en los Puntos Vitales consume todos en el mismo paso en que pega |
| Expiración | 10 s sin generar |
| Muerte del objetivo | se descartan |
| Cliente | solo los ve, en atributos del jugador; no los puede pedir ni mandar |

### Cerraduras

| Campo | Para qué |
| --- | --- |
| Id, Instancia | único, y atado a la instancia de mazmorra |
| Tipo | `Puerta` o `Cofre` |
| Dificultad | Común a Legendaria: más clavijas, ventana más chica, indicador más rápido |
| Estado | `Bloqueada` → `Abriendose` (reservada por un jugador) → `Desbloqueada` |
| ProtegidaPorJefe | no se abre hasta que el jefe muera |

### Cofres

| Regla | Cómo |
| --- | --- |
| Abrir y cobrar son dos pasos | UNLOCK solo desbloquea; el cofre se reclama aparte |
| Una vez por jugador | id de reclamo `cofre:{instancia}:{cerradura}:{usuario}` |
| Solo el grupo de la instancia | quien no está en la instancia no puede reclamar |
| El botín | `LootManager`, nunca el cliente |

### Trampas

| Regla | Cómo |
| --- | --- |
| Ocultas de verdad | una trampa oculta **no tiene ninguna pieza en el Workspace**: existe solo en el registro del servidor, así un cliente modificado no puede leer dónde está |
| Detección acotada | 15 studs, misma instancia, armadas, con chance según dificultad (`MecanismosConfig.Deteccion`); lo detectado lo ven el detector y su grupo en la misma instancia (GrupoManager) |
| Desarme | solo las que detectó quien desarma; reserva; resultado del servidor |
| Si falla | según la trampa: queda armada o se activa sobre quien desarmaba (la «alarma» no está implementada: deuda) |
| De jugadores | la trampa del Chatarrero se registra como trampa de jugador; UNTRAP no desarma las de aliados |

### Prevención de muerte

| Regla | Cómo |
| --- | --- |
| Antes de morir | se intercepta en `aplicarDanio`, antes de poner la vida en cero: el Humanoid nunca llega a 0 y no hay nada que revivir |
| Una vez | la protección se consume en el mismo paso, sin ceder el hilo; un segundo golpe letal del mismo instante ya no la encuentra |
| Qué hace | 50 % de la vida máxima, invisibilidad de 4 s (modo `Legado`), los jefes se quedan con la mitad de la amenaza |
| Fuera del combate | resetear el personaje, caerse del mapa o un `TakeDamage` de otro sistema no pasan por `aplicarDanio` y no se interceptan, a propósito |
| Recarga | 1200 s, cobrada al lanzar; larga, así que sobrevive a morir, reconectar y cambiar de servidor |

---

## 7bis. Hito 2: qué hay y cómo probarlo en Studio

Siete habilidades más el sigilo básico, los combos y la apertura. Todo pasa
por el motor compartido; lo propio del Asesino vive en `AsesinoManager`.

| Pieza | Dónde | Qué hace |
| --- | --- | --- |
| Sigilo básico | `AsesinoManager` + `AccionesClase` | Tecla B / botón táctil (sin gamepad: ver hito 6). Fuera de combate (6 s), espera de 8 s tras salir, 60 s máximo, 70 % de velocidad. Se rompe al atacar, al recibir daño, al ser detectado, con la misma tecla, por tiempo, al morir. |
| Detección | `EnemyManager.detectarOcultos` | Radio 6 / 9 élite / 14 jefe, ×1,5 alertado; cono de 60° (90° jefe) y línea de visión. Revela y suma amenaza. |
| Combos | `Combos` + `GolpeResuelto` | Atados a un objetivo, tope 5, vencen a los 10 s, se pierden si muere el objetivo, el Asesino, o cambia de clase. Solo el objetivo principal, solo si pega. |
| Apertura | modificador de golpe | ×1,5 al primer golpe desde el sigilo. |
| Finalizador | `Combos.Multiplicador` | +40 % por punto y crítico forzado; consume solo si pega. |
| Paso Sombra | especial `PasoSombra` | 4 puntos candidatos detrás; descarta pared en medio, sin suelo o lugar ocupado; mueve vía `AntiCheat.Mover`. Si no hay lugar, no se lanza ni cobra. |
| Daga inicial | `AsesinoManager` | Un Asesino sin daga recibe `DagaHierro` (equipada si la mano está vacía). Idempotente. |
| Interfaz | `AsesinoUI.client` | Cinco marcas de combo y el estado del sigilo. Provisional: el diseño es tuyo. |

**Guion de prueba en Studio** (nada de esto tiene evidencia todavía):

1. Entrar como Asesino sin daga → recibe y equipa la Daga de Hierro.
2. B fuera de combate → "Estás en las sombras", velocidad menor, cuenta regresiva.
3. B en combate → rechazo que menciona Vanish. B de nuevo estando oculto → sale.
4. Salir y volver a apretar antes de 8 s → rechazo con segundos.
5. Acercarse por delante a un enemigo a menos de 6 studs → revelado; por la espalda → no.
6. Estocada desde el sigilo → número mayor (apertura); dos marcas si fue por la espalda.
7. Puntos Vitales sin combos → rechazo; con 5 → golpe grande y crítico; las marcas se vacían.
8. Paso Sombra con el enemigo contra una pared → rechazo sin cobrar maná; en campo abierto → detrás, mirándolo, sin que el anti-cheat lo devuelva.
9. Corte de Tendón a un jefe → sin inmovilizar; a un enemigo común → 4 s quieto.
10. Ejecución Sombría por la espalda → ×3 frente a por delante.

## 7ter. Hito 3: qué hay y cómo probarlo en Studio

Diez habilidades más, todas sobre el motor compartido. Lo nuevo del motor
sirve a cualquier clase:

| Pieza | Dónde | Qué hace |
| --- | --- | --- |
| Ralentizar | `CombatManager` (factor `Ralentizar:<habilidad>`) | Un factor de velocidad más: se combina con otros, cada habilidad renueva el suyo, piso 10 %. |
| Limpiar ralentizaciones | `CombatManager.LimpiarRalentizaciones` | Quita solo los factores `Ralentizar:`. Purificar (consumibles) ahora también las quita, junto con la ceguera. |
| Cegar | `CombatManager.evitado` | El cegado falla el 75 % de sus golpes físicos directos, también los ataques de los NPC. |
| Bonos de probabilidad | `Combatiente.Bonos` + `EfectosCombate.Probabilidad` | Crítico y esquiva en puntos, con tope; los usan habilidades, curas y ataques de NPC. |
| Venenos con nombre | `Periodico.Veneno/Dosis` | Misma fuente y nombre: suma una dosis hasta `MaxStacks`, renueva duración, no regala ticks. |
| Ocultarse con opciones | `CombatManager.EntrarSigilo(c, d, OpcionesSigilo)` | Modo, rompe con daño, velocidad, amenaza de jefes, indetectable. |
| Amenaza al ocultarse | `EnemyManager` | Comunes la pierden; jefes la conservan salvo que la opción diga otra cosa (Vanish: mitad). Antes los jefes la perdían toda con cualquier invisibilidad. |
| Zonas | `ZonasCombate` | Áreas que pulsan; pieza visual temporal en `Workspace.ZonasCombate`, destruida al terminar. |
| Agotamiento de la postura, rechazo de la toxina, Pozo | especiales en `AsesinoManager` | Ver sección 9. |

**Guion de prueba en Studio** (sin evidencia todavía):

1. Golpe Bajo a un enemigo → camina más lento 3 s. Reflejo Veloz sobre uno mismo ralentizado → vuelve a la velocidad normal; inmovilizado → sigue inmóvil.
2. Corte Venenoso tres veces seguidas → "Veneno x3" y los números del tick crecen; una cuarta no pasa de x3.
3. Postura Evasiva → "+20 Esquiva"; volver a usarla a los 5 s → rechazo "agotado"; a los 11 s → funciona.
4. Toxina a un jefe o élite → rechazo sin gastar maná ni recarga; a un común → aturdido 3 s.
5. Bomba de Humo junto a varios enemigos → "Cegado"; sus golpes muestran "Fallo" casi siempre durante 4 s.
6. Pozo de Ácido → círculo verde 8 s; quien está adentro muestra "-30% Defensa" y lo pierde al salir.
7. Instinto Asesino → "+30 Crítico" 8 s; más números críticos.
8. Vanish en pelea contra comunes → dejan de perseguir; contra un jefe → sigue la pelea pero el tanque recupera el foco. Atacar desde Vanish → sale.
9. Tormenta de Cuchillas → daño y veneno solo a los que están delante, en el cono.
10. Dejar que expire el sigilo durante el "¡!" de un común → el golpe no llega.

## 7quater. Hito 4: cerraduras, cofres y trampas

### Piezas

| Pieza | Dónde | Qué hace |
| --- | --- | --- |
| Reglas | `Modules/Mecanismos` (puro) | Estados, reservas, confirmación, reclamos, fallos, desarme, disparo. Revisan y cambian en el mismo paso: dos jugadores no ganan la misma carrera. |
| Minijuego | `Modules/Ganzua` (puro) + `DesafiosGanzua` | Desafío de un solo uso guardado en el servidor; el cliente manda solo instantes y el servidor recalcula dónde estaba el indicador. |
| Configuración | `MecanismosConfig` | Parámetros por dificultad, métodos (ganzúa hasta épica, Cripto épica y legendaria), detección, fallos, tolerancias, daño de trampas. |
| Instancias | `MecanismosComun` | Miembros por instancia (la misma tabla de `MazmorraManager`), contador de fallos compartido, receptores de lo detectado (detector + grupo en la instancia). |
| Cerraduras y cofres | `CerradurasManager` | Registro, pieza temporal con ProximityPrompt, UNLOCK, Cripto, alternativas sin Asesino, reclamo del botín con `LootManager`. |
| Trampas | `TrampasManager` | Ocultas sin pieza; disparo por proximidad; detección; desarme; registro de la Trampa de Oso del Chatarrero como trampa de jugador. |
| Motor | `CombatManager` | `CobroDiferido`, `CobrarDiferido`, `IntentarPorId` (la habilidad real desde un prompt), `DanioEntorno`. |
| Mazmorra | `MazmorraManager` | Abre/cierra la instancia en los registros, coloca los mecanismos de `MazmorrasConfig`, avisa al morir el jefe y al despejar una sala. |
| Cliente | `GanzuaUI`, `AsesinoUI` | Minijuego; marcas locales de las trampas detectadas y la tecla N para desarmar (G es la montura). |

### UNLOCK paso a paso

1. El jugador lanza UNLOCK desde la barra o desde el prompt del cofre (el prompt
   llama a `IntentarPorId`: barras, arma, recarga y maná valen igual).
2. `Puede` (especial `Desbloqueo`): ¿hay una cerradura de su instancia a 10
   studs que pueda forzar con ganzúa? Si no, se rechaza sin nada que cobrar.
3. `Hacer`: reserva la cerradura (`Abriendose`, con vencimiento) y emite un
   desafío. **No cobra** (`CobroDiferido`).
4. El cliente resuelve y manda los instantes. El servidor consume el desafío,
   lo valida (cantidad exacta, orden, separación mínima, nada en el futuro,
   dentro de cada ventana) y vuelve a comprobar vida, distancia y pertenencia.
5. Acierto: `CobrarDiferido` (maná y recarga de 120 s) y `Confirmar` en el mismo
   paso → `Desbloqueada`. Falla: se libera la reserva y se cuenta un fallo
   (4 s de espera; con 5 fallos en 60 s, bloqueado hasta salir de la ventana).
6. Abrir un cofre **no entrega nada**: aparece «Reclamar».

### Reclamar un cofre

Una vez por jugador de la instancia, a 10 studs. La marca se pone antes de
generar el botín, así un segundo reclamo ya la encuentra; el botín es personal
(`LootManager.Soltar`), con su propia protección contra recoger dos veces.

### Trampas

Las de mazmorra no tienen pieza: un cliente no puede leer dónde están. El
servidor revisa cinco veces por segundo si alguien de la instancia pisó una
(daño del entorno, una fracción de la vida máxima que no puede matar de un
golpe; se dispara una sola vez, incluso si alguien la estaba desarmando).
UNTRAP detecta en 15 studs y abre 30 s para desarmar con N: el servidor elige
la detectada más cercana a 8 studs, la reserva y emite el mismo minijuego.

### Vía sin Asesino

`Mecanismos.Validar` rechaza una cerradura **requerida** sin `Alternativa`
(«Jefe», «Sala», «Llave») salvo que la instancia declare `ExigeClase`. Una
prueba la pasa sobre todas las mazmorras de `MazmorrasConfig`. En la Cripta del
Guardián todo es opcional: las puertas de las salas se siguen abriendo al
despejarlas, las trampas solo lastiman y los cofres se pueden dejar.

### Decisiones

| Qué | Lo que puse | Por qué |
| --- | --- | --- |
| Qué abre cada método | ganzúa: común a épica; Cripto: épica y legendaria | el documento dice «mecanismos complejos (épico o legendario)» para Cripto |
| Desarmar sin remote nuevo | acción de clase `Desarmar`; el servidor elige la trampa | el cliente no manda ids; los cuatro remotes de 3.12 alcanzan |
| Quién ve lo detectado | el detector y su grupo dentro de la instancia | sirve al grupo y no sale de los autorizados |
| Cripto sobre trampas | no | el documento la describe sobre cofres y mecanismos |
| Límite del minijuego | un cliente modificado puede calcular instantes perfectos | la barra es determinista porque hay que dibujarla; lo que no puede es apurar la espera, reusar, ni saltarse costo, recarga y distancia |

### Guion de prueba en Studio (sin evidencia todavía)

1. Entrar a la Cripta en modo local con un Asesino que tenga UNLOCK, UNTRAP y Cripto en las barras.
2. Prompt del Cofre de la Antesala con otra clase → «Un Asesino podría abrirlo», sin nada más.
3. Con el Asesino: prompt → minijuego. Fallar a propósito → sin cobro de maná ni recarga; reintentar antes de 4 s → rechazo.
4. Acertar → maná y recarga de 120 s cobrados recién ahí; el cofre muestra «Reclamar».
5. Reclamar → bolsas personales; reclamar de nuevo → «Ya tomaste tu parte». Otro miembro del grupo reclama la suya.
6. Dos Asesinos sobre el mismo cofre a la vez → el segundo recibe «Otro jugador la está forzando».
7. UNTRAP en la Antesala → círculo rojo local; un amigo del grupo también lo ve; alguien fuera del grupo, no. N a menos de 8 studs → minijuego; acertar la desarma.
8. Caminar sobre una trampa no detectada → daño y «¡Trampa!»; ya no vuelve a saltar.
9. Arca del Guardián con el jefe vivo → «Un poder la sella…»; muerto → Cripto la abre al instante; UNLOCK la rechaza (legendaria).
10. Un Raid Boss con TrueSight ve al Asesino en Vanish de frente y cerca; un común, no.

## 7quinto. Hito 5: Categorías III y IV

### Motor (sirve a cualquier clase; ninguna regla vieja cambió)

| Pieza | Qué hace |
| --- | --- |
| `RegistrarPrevencionMuerte` | Corre dentro de `aplicarDanio` ante un golpe letal, antes de bajar la vida. Una sola actúa. |
| `OtorgarEstado` / `AcelerarAtaques` | Crítico garantizado, inmunidad a control y aceleración de ataques, **por tiempo**: vencen solos, se limpian al morir y al cambiar de clase; no tocan estadísticas base. |
| `Silenciar(c, d, opciones)` | Jefes a la mitad y rendimientos decrecientes en PvP **solo si se piden**; el efecto sin opciones (Chatarrero) queda igual. |
| `Curar`, `DanioDirecto` | Cura con tope; daño ya calculado que pasa por escudos, reducciones, invulnerabilidad y prevención de muerte. |
| `ConsumirVenenos` | Saca y cuenta en el mismo paso los venenos con nombre que pide un filtro. |
| `RegistrarSenuelo` / `QuitarSenuelo` | Combatiente temporal del bando de su dueño; al quitarlo, los monstruos lo olvidan. Sin recompensas. |
| `MismaInstancia` / `SetInstanciaDe` | De qué mazmorra es cada combatiente (jugadores por `MecanismosComun`, NPC por su atributo `Instancia`). `MismaInstancia = true` en una habilidad filtra su área. |
| Atributo `Invulnerable` | Protección de encuentro (fases de jefe): anula todo daño. Hoy nadie lo pone; queda para los encuentros. |

### Guion de prueba en Studio (sin evidencia todavía)

1. **Cadena** en una sala con tres monstruos → tres golpes, uno por monstruo, apareciendo detrás de cada uno. Con uno detrás de una puerta cerrada → lo saltea. Aturdido a mitad → se corta.
2. **Sifón** y después Estocadas → cura la mitad del daño; con Golpe Bajo (no es básico) → no cura; contra un escudo → no cura.
3. **Sombra Persistente** cerca de tres monstruos → la atacan 5 s y la sombra desaparece; matarla no da experiencia ni botín. Un Raid Boss con TrueSight no la mira.
4. **Danza** → durante 25 s todas las Estocadas son críticas y salen el doble de seguido (nunca más rápido que cada 0,4 s); Golpe Bajo de un enemigo dice «Inmune». A los 25 s todo vuelve.
5. **Eclipse** a un común (−25 % de su vida máxima), a un jefe de mazmorra (−4 %) y a un Raid Boss (−2 %).
6. **Campo** → cúpula oscura 10 s; los monstruos adentro quedan «Cegado» y reciben cortes cada segundo; al salir, dejan de recibirlos.
7. **Festín** tras Corte Venenoso x3 en dos monstruos → detona; un veneno de otro Asesino no detona; volver a lanzar no detona nada (ya se consumieron).
8. **Dominio del Silencio** → monstruos y jefes silenciados (el jefe, 6 s); un jugador enemigo silenciado dos veces seguidas recibe «Inmune» la segunda.
9. **Legado** y dejarse matar → no aparece la pantalla de muerte: queda en 50 % e invisible 4 s. El siguiente golpe letal sí mata. La recarga de 1200 s sigue al reconectar.
10. **Cambio de clase** con Danza activa y una sombra en pie → la sombra desaparece y la Danza termina.

## 7sexto. Hito 6: consolidación

Auditoría de las 30 habilidades y de su integración; los defectos que se podían
verificar se corrigieron sin tocar ninguna especificación:

| Defecto | Corrección |
| --- | --- |
| Los jefes de mazmorra no recibían reglas de jefe (se deducía de `ReduccionAturdir`) | atributo `Rango` y `CombatManager.EsJefe`; ver [combate.md](combate.md#quién-es-jefe) |
| `Invulnerable` no rechazaba controles | rechaza todo efecto hostil (`EfectosCombate.EsHostil`) |
| UNLOCK/UNTRAP a medias tras morir o cambiar de clase | `DesafiosGanzua.Cancelar` en ambos casos |
| Sigilo en `ButtonL3` y desarme en `G`/`ButtonX`, ya usados | B y N; en gamepad, menú radial de L3 (decisión del 08/12) |
| Lógica del motor sin prueba directa (venenos, golpe letal) | extraída a `EfectosCombate` y probada |

La matriz de QA (pruebas puras, estáticas, integración ejecutada, Studio y
multijugador) y el procedimiento paso a paso están en [qa-asesino.md](qa-asesino.md).

## 8. Lo que este documento todavía no puede afirmar

Que algo de esto funcione en Studio. Las 30 habilidades están implementadas en
el servidor y figuran como *Implementado sin verificar*: pasaron las pruebas
automáticas (reglas puras, contratos estáticos, tipos estrictos) y nada más.
**El Asesino no está validado ni listo para producción** hasta correr los
procedimiento de [qa-asesino.md](qa-asesino.md) en Studio y registrar la evidencia.

## 9. Estado por habilidad

Se actualiza en cada hito. **Una regla estática compara esta tabla con
`AsesinoConfig.Pendientes`**: si una habilidad sigue rechazada por el servidor,
acá no puede figurar como implementada, y al revés.

<!-- estado-asesino:inicio -->
| N.º | Id | Estado | Nota |
| ---: | --- | --- | --- |
| 1 | `EstocadaRapida` | Implementado sin verificar | golpe con daga, 1 combo (2 por la espalda), crítico seguro por la espalda |
| 2 | `GolpeBajo` | Implementado sin verificar | -35 % de velocidad 3 s como factor del motor (se combina con otros, piso 10 %); Reflejo Veloz la quita |
| 3 | `PasoSombra` | Implementado sin verificar | 6 studs detrás con pared, suelo y espacio validados; mueve por el anti-cheat; no rompe el sigilo |
| 4 | `CorteVenenoso` | Implementado sin verificar | veneno con nombre: hasta 3 dosis por Asesino, cada dosis renueva la duración y suma daño por tick |
| 5 | `PosturaEvasiva` | Implementado sin verificar | +20 pp de esquiva física 4 s (tope temporal 50 %); después 6 s de agotamiento |
| 6 | `ArrojadizaDaga` | Implementado sin verificar | daño ligero + interrupción, alcance y paredes registradas validados en servidor; el proyectil es visual y el impacto se resuelve al lanzar |
| 7 | `GolpePuntosVitales` | Implementado sin verificar | exige combos sobre el objetivo; +40 % por punto y crítico forzado; consume solo si pega |
| 8 | `ReflejoVeloz` | Implementado sin verificar | quita solo ralentizaciones: ni inmovilización, ni aturdimiento, ni el sigilo |
| 9 | `DesbloqueoMaestro` | Implementado sin verificar | minijuego de precisión validado por el servidor (desafío de un solo uso, solo instantes); reserva la cerradura; cobra maná y recarga al confirmar; fallos con espera y tope; hasta épica |
| 10 | `DesarmeTactico` | Implementado sin verificar | detecta trampas a 15 studs (chance por dificultad) y abre 30 s para desarmar con el minijuego (tecla N); posiciones solo al detector y su grupo; las de aliados no se tocan |
| 11 | `ToxinaParalizante` | Implementado sin verificar | aturde 3 s (con los rendimientos decrecientes del motor); élites, jefes y Raid Bosses (atributo `Rango`) la rechazan sin cobrar |
| 12 | `CorteTendon` | Implementado sin verificar | inmoviliza 4 s con el sistema de factores de velocidad; los jefes son inmunes |
| 13 | `BombaHumoTactica` | Implementado sin verificar | ceguera 4 s en 8 studs: golpes físicos directos fallan 75 %; jefes la mitad |
| 14 | `DobleDagaGiratoria` | Implementado sin verificar | área de 8 studs centrada en el Asesino; cada enemigo una vez |
| 15 | `PozoAcidoCorrosivo` | Implementado sin verificar | zona de 8 studs y 8 s (ZonasCombate): -30 % de defensa renovado cada 0,5 s a quien está adentro |
| 16 | `InstintoAsesino` | Implementado sin verificar | +30 pp de crítico 8 s, sin saltar el tope de 75 % |
| 17 | `Vanish` | Implementado sin verificar | invisibilidad indetectable 6 s: comunes pierden la amenaza, jefes la reducen a la mitad; la rompe atacar, no el daño |
| 18 | `EjecucionSombria` | Implementado sin verificar | x3 exacto por la espalda (plano horizontal, orientación del servidor); crítico se tira normal |
| 19 | `TormentaCuchillasVenenosas` | Implementado sin verificar | cono de 45° y 15 studs: daño y veneno a todos; el veneno no se acumula (1 dosis) |
| 20 | `MantoSombras` | Implementado sin verificar | `Reduccion` 50 % durante 8 s, efecto que ya existía en el motor |
| 21 | `AsesinatoCadena` | Implementado sin verificar | hasta 3 enemigos distintos (el más cercano no golpeado, 20 studs por salto); cada salto revalida vida, instancia, lugar seguro, paredes y puertas cerradas, y no se aleja del origen; mueve por el anti-cheat; un golpe por enemigo |
| 22 | `SifonVidaOscuro` | Implementado sin verificar | 6 s: cura el 50 % del daño real de los ataques básicos (`AtaqueBasico`: Estocada Rápida); nada por fallos, absorciones, parry, venenos ni daño devuelto; tope en la vida máxima |
| 23 | `CriptoAnalisis` | Implementado sin verificar | abre al instante cerraduras épicas y legendarias con el mismo registro y autorizaciones de UNLOCK; el jefe vivo la sella |
| 24 | `SombraPersistente` | Implementado sin verificar | señuelo temporal de 5 s (combatiente del bando del Asesino, 30 % de su vida) que provoca a los monstruos de su instancia a 25 studs; máx. 1; sin recompensas; se elimina por tiempo, muerte, cambio de clase o desconexión; los Raid Bosses con TrueSight no caen |
| 25 | `DanzaSombrasSuprema` | Implementado sin verificar | 25 s: ataques (Cat I con daño) con recarga y bloqueo global a la mitad, piso 0,4 s; críticos garantizados; inmune a aturdir, inmovilizar, silenciar, interrumpir, ralentizar y cegar; estados por tiempo del motor |
| 26 | `AsesinatoEclipse` | Implementado sin verificar | fracción de la vida máxima por categoría (común 25 %, élite 10 %, jefe 4 %, Raid Boss 2 %, jugador 20 %); escuela mágica; pasa por escudos, invulnerabilidad de encuentros y prevención de muerte |
| 27 | `CampoEjecucionOculto` | Implementado sin verificar | cúpula de ZonasCombate, 14 studs y 10 s: cada segundo ciega y corta a los enemigos de la misma instancia que están adentro; se termina sola, al morir o al cambiar de clase |
| 28 | `FestinMilVenenos` | Implementado sin verificar | detona los venenos con nombre propios (política configurable: "Grupo") de enemigos de la misma instancia a 40 studs: 1,5 × lo que les faltaba; primero consume todo, después daña; sin recursión |
| 29 | `DominioSilencioAbsoluto` | Implementado sin verificar | interrumpe y silencia 12 s en 30 studs, solo en la misma instancia; jefes a la mitad; rendimientos decrecientes en PvP; inmunidad de Danza respetada |
| 30 | `LegadoAsesino` | Implementado sin verificar | 30 s de protección; el primer golpe letal se intercepta antes de que el Humanoid muera: 50 % de vida e invisibilidad 4 s; un solo uso, aun con daño simultáneo; recarga de 1200 s |
<!-- estado-asesino:fin -->
