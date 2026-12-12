# Arquero — auditoría, plan e implementación

Fuente: `RAIDBLOX_ARQUERO_PROMPT_MAESTRO_INTEGRADO.md` (instrucciones de
integración + especificación original de 30 habilidades). Este documento es la
salida del **Hito A** (auditoría y compatibilidad) y se actualiza en cada hito.

Estados posibles de cada habilidad: «Pendiente» (el servidor la rechaza antes
de cobrar), «Implementado sin verificar» (código y pruebas puras, sin evidencia
de Roblox Studio), «Probado» (con evidencia real de Studio) e «Integrado y
validado» (con evidencia multijugador). **Ninguna habilidad del Arquero está
probada en Studio.**

## 1. Punto de partida (auditoría del 08/12)

HEAD remoto y local de `fase-4-economia` al empezar: `8df1f9c`. Lo que había:

| Pieza | Estado | Qué significa para el Arquero |
| --- | --- | --- |
| `ClassConfig.Clases.Arquero` | 4 habilidades viejas (`Disparo`, `DisparoCertero`, `FlechaVenenosa`, `LluviaFlechas`), sin `Barras`, sin `Categorias` | Las cuatro resuelven el impacto **al lanzar** (hitscan); no hay vuelo real |
| `ItemCatalog` | `TipoArma` = Daga, DagaDoble, Espada, Baculo | No existe ningún arco, ballesta, flecha ni virote |
| `CombatManager` | daño, crítico, invulnerabilidad, casteo, aturdir, silenciar, inmovilizar, ralentizar (factor), venenos con nombre, escudos, prevención de muerte, áreas con cono, `MismaInstancia`, jefes por `Rango` | Todo el daño y los estados del Arquero pasan por acá; no se escribe un segundo motor |
| Recarga | `cobrar` multiplica por talentos de recarga y por prisa (consumibles) | Incumple 120/600/1200 s **exactos**: se agrega `RecargaExacta` (sección 5.1) |
| Casteo y movimiento | Moverse más de `MovimientoMaxCasteo` cancela cualquier casteo | La tensión del arco **no** es un casteo: tiene política propia por habilidad (5.4) |
| `Apuntado` (cliente) | punto de mira por raycast desde la cámara | Es una intención: el servidor valida dirección y origen |
| `VisualesCombate` | flecha visual que viaja al destino ya resuelto | Arte reutilizable; no prueba ningún impacto |
| `TrampasManager` | registro de trampas de jugador (Trampa de Oso del Chatarrero), detección y UNTRAP del Asesino | Trampa de Red Raíz se registra ahí (`RegistrarJugador`) |
| `ZonasCombate` | zonas con pulsos, forma disco/cúpula, expiración, limpieza | Lluvia (017) y Gran Bombardeo (025) son zonas, no miles de flechas |
| `AntiCheat.Mover`, `Gracia` | desplazamiento autorizado | Voltereta, gancho, empuje y Legado mueven por acá |
| `GrupoManager.MismoGrupo` | grupos | Baliza (023): +15 % solo para el mismo grupo |
| `TalentosConfig.Arbol.Arquero` | nueve talentos apuntando a las cuatro viejas | Se reapuntan conservando los ids (sección 4) |
| `BarrasPorClase` | barras persistidas por clase | Se reutiliza tal cual (4 barras × 4) |
| `HabilidadTipos` | tipo `Habilidad` | Se agregan `Ref`, `RecargaExacta` y `Balistica` (mínimo) |

No había: proyectiles simulados en el servidor, munición, tensión, desarme,
campos que repelen, cadenas entre objetivos, barricadas temporales ni tipo
elemental separado de la escuela de daño.

## 2. Matriz de las 30 habilidades

`S` soportada por el motor (solo falta habilitarla) · `P` parcial (el efecto
existe; falta la pieza balística) · `E` extensión de una pieza existente ·
`N` pieza nueva · `B` bloqueada (falta una decisión del propietario).

| N.º | Ref | Id | Clase | Hito | Motivo |
| ---: | --- | --- | :---: | :---: | --- |
| 1 | ARCHER_001 | `DisparoRapido` | N | B | Primer disparo balístico: necesita ProyectilesManager, munición y arma |
| 2 | ARCHER_002 | `VolteretaEvasiva` | E | C | 5 studs hacia atrás: validación de suelo/pared como Paso Sombra + `AntiCheat.Mover` |
| 3 | ARCHER_003 | `FlechaConmocion` | P | C | `Ralentizar` 40 % 3 s existe; falta solo el vuelo |
| 4 | ARCHER_004 | `DisparoPreciso` | N | B | Tensión real de 0,8 s medida por el servidor |
| 5 | ARCHER_005 | `FlechaPerforanteMenor` | P | C | Penetración deduplicada en la capa de proyectiles (máx. 2 enemigos) |
| 6 | ARCHER_006 | `DisparoRetroceso` | E | C | `Empujar.Fuerza` es física; hace falta un desplazamiento validado de 4 studs que no cruce paredes |
| 7 | ARCHER_007 | `AbanicoTresFlechas` | P | C | Tres trayectorias, una por proyectil, con presupuesto |
| 8 | ARCHER_008 | `InstintoCazador` | E | C | Modificador de alcance del básico ×1,2 (6 s); la «visión» es de cliente (cámara) |
| 9 | ARCHER_009 | `FlechaFuegoExplosiva` | E | D | Área de 6 studs existe; falta el tipo elemental y la quemadura tipada |
| 10 | ARCHER_010 | `TrampaRedRaiz` | E | D | `TrampasManager.RegistrarJugador` + inmovilizar 4 s; detectable y desarmable por UNTRAP |
| 11 | ARCHER_011 | `FlechaHieloCongelante` | P | D | `Inmovilizar` 3 s existe |
| 12 | ARCHER_012 | `DisparoMultitudinario` | P | D | Ráfaga de 5 proyectiles espaciados |
| 13 | ARCHER_013 | `FlechaVenenoPersistente` | P | D | Veneno con nombre de 8 s existe (sucesora de `FlechaVenenosa`) |
| 14 | ARCHER_014 | `SaltoPendulo` | N | D | Gancho a superficie válida + destino seguro |
| 15 | ARCHER_015 | `OjoHalcon` | S | D | `Bono Critico` +35 pp 10 s existe; se habilita con su categoría |
| 16 | ARCHER_016 | `FlechaSilenciadora` | P | D | `Interrumpir` + `Silenciar` 3 s existen |
| 17 | ARCHER_017 | `LluviaFlechas` | E | E | `ZonasCombate`, salvas durante 6 s (conserva el id viejo) |
| 18 | ARCHER_018 | `DisparoPerforanteSupremo` | E | E | Penetración alta; los obstáculos atravesables necesitan una lista explícita (nunca paredes de encuentro) |
| 19 | ARCHER_019 | `FlechaElectricaCadena` | N | E | Saltos entre hasta 5 enemigos distintos |
| 20 | ARCHER_020 | `MuroEstacas` | N | E | Barricada temporal creada en juego (instancia temporal, nunca el mapa) |
| 21 | ARCHER_021 | `ConcentracionZen` | E | E | `AcelerarAtaques` existe; falta inmunidad al empuje y raíz propia 4 s |
| 22 | ARCHER_022 | `FlechaSombraPerseguidora` | E | E | Guiado con giro limitado en la capa de proyectiles |
| 23 | ARCHER_023 | `BalizaMarcaje` | E | E | `RegistrarModificadorGolpe` + `GrupoManager.MismoGrupo`: +15 % 12 s solo al grupo |
| 24 | ARCHER_024 | `DisparoDesarme` | N | E | No hay estado «desarmado»: bloqueo temporal de acciones de arma/escudo sin tocar el ítem |
| 25 | ARCHER_025 | `GranBombardeo` | E | F | Zona grande de 20 s con presupuesto |
| 26 | ARCHER_026 | `FlechaJuicioCelestial` | E | F | Ejecución por umbral sobre élites (por `Rango`); el umbral es provisional |
| 27 | ARCHER_027 | `DominioDistancia` | N | F | Campo de 12 s que repele cuerpo a cuerpo, sin sacar jefes de su arena |
| 28 | ARCHER_028 | `RafagaMilSoles` | E | F | Cono existe; fuego/hielo/electricidad tipados |
| 29 | ARCHER_029 | `OjoCazaDioses` | E | F | Crítico forzado e `IgnorarArmadura` existen; guiado limitado; nunca salta escudos ni invulnerabilidad |
| 30 | ARCHER_030 | `LegadoBosqueEterno` | E | F | `RegistrarPrevencionMuerte` + destino seguro ~30 studs misma sala + 100 % vida + sigilo 5 s |

Ninguna está bloqueada hoy. Las que dependen de un valor que el documento no
fija (daños, maná, umbral de ejecución, materiales atravesables) usan valores
de `ArqueroConfig.Balance` marcados como provisionales.

## 3. Estado actual

La regla estática 11 compara esta tabla con `ArqueroConfig.Pendientes`: una
habilidad que el servidor rechaza no puede figurar como implementada.

<!-- estado-arquero:inicio -->
| N.º | Id | Estado | Nota |
| ---: | --- | --- | --- |
| 1 | `DisparoRapido` | Implementado sin verificar | flecha balística del servidor, 1 de munición, sin tensión; arco o ballesta |
| 2 | `VolteretaEvasiva` | Implementado sin verificar | exactamente 5 studs atrás; pared, suelo, caída y espacio validados antes de cobrar; mueve por el anti-cheat; inmovilizado no puede |
| 3 | `FlechaConmocion` | Implementado sin verificar | flecha balística; -40 % de velocidad 3 s solo al impactar (`Ralentizar` del motor, con su expiración y la regla de jefes) |
| 4 | `DisparoPreciso` | Implementado sin verificar | 0,8 s de tensión medidos por el servidor; quieto mientras tensa; con ballesta, la recarga de la ballesta |
| 5 | `FlechaPerforanteMenor` | Implementado sin verificar | hasta dos enemigos distintos por flecha; la pared la para; un enemigo no recibe dos veces |
| 6 | `DisparoRetroceso` | Implementado sin verificar | 4 studs pretendidos en la dirección de la flecha a un lugar seguro (más corto si no hay lugar, nada si no hay ninguno); jefes, anclados, invulnerables e inmunes no se mueven |
| 7 | `AbanicoTresFlechas` | Implementado sin verificar | tres flechas reales a la vez (30° total, configurable); cobra 3; salen las tres o ninguna; golpeados por flecha |
| 8 | `InstintoCazador` | Implementado sin verificar | 6 s: ×1,2 al alcance del ataque básico (servidor) y a la distancia de cámara (cliente); no toca otras habilidades |
| 9 | `FlechaFuegoExplosiva` | Implementado sin verificar | explota al tocar superficie o enemigo (no en el aire): radio 6, daño de fuego + quemadura 4 s a cada enemigo con línea de visión; resistencia `ResistenciaFuego`; instancia y PvP por el motor |
| 10 | `TrampaRedRaiz` | Implementado sin verificar | oculta, sin pieza, bajo los pies del Arquero; la ve su dueño; un Asesino enemigo la detecta y desarma; inmoviliza 4 s al primer enemigo; máx. 2, vence a los 90 s, de la instancia donde se puso |
| 11 | `FlechaHieloCongelante` | Implementado sin verificar | `Inmovilizar` 3 s del motor solo al impactar (no aturde); daño de hielo con `ResistenciaHielo` |
| 12 | `DisparoMultitudinario` | Implementado sin verificar | 5 flechas cada 0,2 s al objetivo elegido, revalidando cada una; cobra 5 y devuelve las no disparadas una vez; maná y recarga una sola vez |
| 13 | `FlechaVenenoPersistente` | Implementado sin verificar | veneno con nombre `ToxinaArquero` 8 s, hasta 2 dosis por Arquero; `ResistenciaVeneno` |
| 14 | `SaltoPendulo` | Implementado sin verificar | gancho a pared o suelo al alcance (35), nunca techo ni personaje; destino seguro con hasta 14 de subida; rechazo antes de cobrar; gracia anclada |
| 15 | `OjoHalcon` | Implementado sin verificar | `Bono Critico` +35 pp 10 s con el tope de crítico del motor; se va al morir o cambiar de clase |
| 16 | `FlechaSilenciadora` | Implementado sin verificar | al impactar: interrumpe y silencia 3 s (reglas de jefes del motor); fallar no hace nada |
| 17 | `LluviaFlechas` | Implementado sin verificar | zona lógica de 6 s (`ZonasCombate`): un pulso por segundo, como mucho 6 golpes por enemigo, revalidando en cada pulso; 6 flechas por activación; sin proyectiles físicos; talentos Arco alto y Lluvia cerrada |
| 18 | `DisparoPerforanteSupremo` | Implementado sin verificar | 1,2 s de casteo quieto; línea recta al doble de velocidad; hasta 9 enemigos distintos; solo atraviesa piezas `AtravesablePorFlechas` |
| 19 | `FlechaElectricaCadena` | Implementado sin verificar | flecha real; salta a 5 enemigos distintos en total (12 studs, línea de visión, instancia); daño eléctrico y aturdir 0,75 s del motor |
| 20 | `MuroEstacas` | Implementado sin verificar | barricada temporal real (pieza temporal en `Workspace.BarrerasTemporales`, 10 s, 1 por Arquero); lugar del servidor con suelo, sin meterse en nada ni atrapar a nadie, lejos de puertas y de zonas `SinBarreras`, sin cornisa encima; frena la línea de visión y el golpe cuerpo a cuerpo de los NPC |
| 21 | `ConcentracionZen` | Implementado sin verificar | 4 s: inmovilidad voluntaria (factor propio, no purificable ni hostil), inmune al empuje, recargas de los ataques a la mitad con el piso del motor; se termina al cambiar de clase o desconectarse |
| 22 | `FlechaSombraPerseguidora` | Implementado sin verificar | `Balistica.Guiado` real: gira como mucho 240°/s hacia el objetivo mientras sea elegible; sin teletransporte; trayectoria sincronizada al cliente cada 0,1 s |
| 23 | `BalizaMarcaje` | Implementado sin verificar | solo a un jefe (antes de cobrar) y solo si la flecha pega; marca 12 s; +15 % al grupo del Arquero en la misma instancia, revalidado en cada golpe; una marca por jefe, no suman |
| 24 | `DisparoDesarme` | Implementado sin verificar | estado de desarme del motor 3 s al impactar: el servidor rechaza habilidades con arma, ataques básicos y parry; un NPC no golpea cuerpo a cuerpo; jefes e inmunes no; el equipo no se toca |
| 25 | `GranBombardeo` | Implementado sin verificar | zona lógica de 20 s y 30 studs (`ZonasCombate`): oleada cada 2 s, máx. 25 enemigos por oleada y 10 golpes a cada uno; línea de visión, franja de altura e instancia en cada oleada; 20 flechas por activación (provisional); sin flechas físicas |
| 26 | `FlechaJuicioCelestial` | Implementado sin verificar | 1,5 s de casteo quieto; flecha real de 100 studs; daño supremo por el motor; al impactar ejecuta a un élite con ≤10 % de vida (umbral provisional) por la tubería de muerte normal; nunca jefes, Raid Bosses ni jugadores |
| 27 | `DominioDistancia` | Implementado sin verificar | 12 s, 8 studs: rechaza golpes cuerpo a cuerpo de atacantes dentro del radio y empuja afuera a los enemigos desplazables con destinos seguros; nunca jefes ni Raid Bosses; no frena hechizos, flechas ni daño ambiental |
| 28 | `RafagaMilSoles` | Implementado sin verificar | cono de 25 studs y 50° a cada lado; fuego (daño + quemadura), hielo (daño + inmovilizar 2 s), electricidad (daño + aturdir 0,75 s), cada uno con su resistencia; línea de visión, altura, instancia; una vez por enemigo |
| 29 | `OjoCazaDioses` | Implementado sin verificar | 15 s: las flechas lanzadas llevan crítico forzado, defensa ignorada (solo la mitigación) y guiado; la potencia se fija al lanzar y viaja con la flecha |
| 30 | `LegadoBosqueEterno` | Implementado sin verificar | protección de 15 s (aprobada como balance inicial) por `RegistrarPrevencionMuerte`: ante un golpe letal, una sola vez, ~30 studs a un lugar seguro de la misma sala (o se queda si no hay: registrado), 100 % de vida, invisible 5 s |
<!-- estado-arquero:fin -->

## 4. Migración de las cuatro habilidades viejas y de los talentos

El catálogo final tiene 30: las cuatro viejas no quedan como extras.

| Vieja | Sucesora | Cambio |
| --- | --- | --- |
| `Disparo` | 001 `DisparoRapido` | De hitscan a flecha balística con munición |
| `DisparoCertero` | 004 `DisparoPreciso` | El casteo de 1 s se reemplaza por 0,8 s de tensión real |
| `FlechaVenenosa` | 013 `FlechaVenenoPersistente` | Veneno con nombre de 8 s (no los 6 s viejos); 120 s exactos |
| `LluviaFlechas` | 017 `LluviaFlechas` (mismo id) | 600 s exactos, salvas durante 6 s en zona |

El Arquero no tenía `Barras`, así que no hay barras por clase guardadas que
migrar. Una lista vieja (`Barras` de antes de las barras por clase) con ids que
ya no existen se descarta sola (`ClassConfig.BarrasDe`) y se usan las barras por
defecto: las primeras cuatro de cada categoría, así que la barra I ya trae
Disparo Rápido y Disparo Preciso. No hay migración de datos.

Talentos: el progreso se guarda **por id de talento**, así que los nueve ids
se conservan y solo cambia a qué habilidad apuntan.

| Talento | Antes | Después | Por qué |
| --- | --- | --- | --- |
| `CuerdaTensa` (recarga) | `Disparo` | `DisparoPreciso` | Disparo Rápido ya está en 2 s, el piso de la Cat I; Disparo Preciso (3 s) baja a 2,16 s con el árbol lleno |
| `OjoFirme` (daño) | `DisparoCertero` | `DisparoPreciso` | Sucesora directa |
| `PonzonaEspesa` (daño) | `FlechaVenenosa` | `FlechaVenenoPersistente` | Sucesora directa |
| `ArcoAlto` (alcance) | `LluviaFlechas` | `LluviaFlechas` | Mismo id |
| `TiroLargo` (alcance) | `Disparo` | `DisparoRapido` | Sucesora directa |
| `PunteriaFria` (daño y recarga) | `DisparoCertero` | `DisparoPreciso` | Sucesora directa (Cat I: la recarga sí puede bajar) |
| `VenenoPersistente` (daño) | `FlechaVenenosa` | `FlechaVenenoPersistente` | Sucesora directa |
| `LluviaCerrada` (radio y daño) | `LluviaFlechas` | `LluviaFlechas` | Mismo id |
| `AljabaLigera` (costo) | `*` | `*` | Sin cambio |

El reapuntado se hace junto con el cambio de catálogo en `ClassConfig` (hito
B), porque una prueba exige que todo talento apunte a una habilidad existente.

## 5. Políticas

### 5.1 Recarga exacta (Cat II–IV)

`HabilidadTipos.RecargaExacta`: la recarga cobrada es exactamente `Cooldown`,
sin talentos de recarga ni prisa (`EfectosCombate.Recarga`). Solo las
habilidades del Arquero de Cat II–IV llevan la marca, así que ninguna otra
clase cambia. Además, ningún talento de recarga apunta a Cat II–IV.

### 5.2 Munición

- El costo de cada habilidad está en `Balistica.Municion` (`AmmoCostPerSkill`):
  1 por flecha; el abanico paga 3; la ráfaga, 5. Lluvia y bombardeo, cuando
  lleguen, cobrarán un costo fijo por lanzamiento (no por flecha visual).
- Se cobra al **confirmar** el disparo, después de validar arma, objetivo,
  tensión, recarga y maná. Un disparo confirmado que no le pega a nadie
  consume. Un intento rechazado antes de confirmar no cobra nada.
- El cobro es la quita sincrónica de `DataManager.RemoveItem` (sin yields
  entre verificar y quitar): dos pedidos simultáneos no pueden gastar la misma
  flecha.
- Si después de cobrar el proyectil no se puede crear (presupuesto lleno,
  origen inválido), la munición se devuelve **una sola vez** por id de disparo
  (`Municion.Libro`).
- La munición del arco es `Flecha`; la de la ballesta, `Virote`.

### 5.3 Primer arco y munición inicial

Al entrar con la clase Arquero, un personaje que nunca recibió el kit recibe
`ArcoCorto` + 60 `Flecha`, una sola vez: el recibo `kit:arquero:1` se guarda en
el perfil (`MarcarRecibo`), así que reconectar no repite la entrega. Si no
tenía arma en la mano, el arco se equipa solo. Si el inventario está lleno no
se marca el recibo y se reintenta la próxima vez. Valores provisionales.

Después del kit, la munición se compra al **Comerciante de Excedentes**
(`ComercianteExcedentes`, #17), con su flujo `IVendor` de siempre: `Flecha` a
2 de oro y `Virote` a 3 (decisión del propietario del 08/12; valores iniciales
de balance, en `NpcArquetiposConfig`). Ver `docs/economia.md`, «Munición del
Arquero». Fabricar flechas en la Herrería queda para más adelante, después de
revisar su efecto en la economía.

### 5.4 Tensión

Estados por jugador en el servidor: `Idle`, `Drawing`, `Charged`, `Releasing`,
`Cancelled`, `Recovering` (`Tension.luau`, puro y probado).

- Empezar a tensar es una intención: `AccionClase("Tensar", indice)` (el
  remote genérico de acciones de clase; no hay remote nuevo). El servidor
  anota la hora **suya**. Soltar la tecla sin disparar manda `Cancelar`. Soltar es usar la habilidad: el servidor
  mide cuánto pasó. Disparo Preciso exige 0,8 s; con menos, se rechaza sin
  cobrar y la tensión se pierde.
- Un solo disparo por tensión: soltar dos veces, o soltar después de cancelar,
  no crea otro proyectil.
- Se cancela por muerte, aturdimiento, silencio, cambio de arma o de clase,
  desconexión y por sostenerla más de `SostenMaximo` (6 s).
- La ballesta no se tensa: tiene `Recarga` (0,9 s) entre disparos, compartida
  por todas sus habilidades (`Tension.SoltarBallesta`). Disparo Preciso con
  ballesta no espera 0,8 s de tensión: la espera es la recarga de la ballesta.
- Movimiento: cada habilidad dice `MovilEnTension`. Disparo Preciso, el
  Railgun y el Juicio exigen quedarse quieto mientras se tensa (moverse más
  de `MovimientoMaxCasteo` cancela la tensión); el resto se tira caminando.
  Los casteos de las demás clases siguen igual.

### 5.5 Proyectiles

`ProyectilesManager` (servidor, genérico para cualquier clase):

- Origen: la raíz del tirador (nunca un punto del cliente). Dirección: la que
  pide el cliente, validada (finita, no nula, desvío ≤ `DesvioMaximo` respecto
  de hacia donde mira el personaje).
- Integración con gravedad en subpasos de ≤ 1/60 s; cada subpaso es un barrido
  (`Spherecast`) contra el mundo; si toca una pieza que no es de personaje, la
  flecha se detiene (las paredes paran flechas).
- Impacto con un combatiente: la hostilidad, la invulnerabilidad, el sigilo y
  la instancia los decide `CombatManager`; el daño pasa por su tubería.
- Penetración con conjunto de ya golpeados por proyectil.
- Vida máxima (`VidaMaxima`), distancia máxima del perfil y daño que cae
  linealmente entre `Efectivo` y `Maximo`.
- Presupuesto: por jugador y por servidor; si no hay lugar, no se crea (y la
  munición se devuelve).
- El cliente recibe un evento visual (origen, velocidad, gravedad) y dibuja la
  parábola; nunca decide nada.

### 5.6 Desplazamientos (Voltereta y Retroceso)

`Combate/Desplazamiento.luau` decide si un destino es seguro: el cuerpo no
puede empezar metido en algo colisionable (un cliente que se arrimó dentro de
una pared no la cruza); el camino se barre con una caja del ancho del cuerpo,
de ida y de vuelta (los rayos finos se escapan por rejas y no ven la pared en
la que empiezan); tiene que haber suelo debajo, a no más de 6 studs de caída
ni 3 de subida; y tiene que entrar el cuerpo con su tamaño real (acotado), a
la altura sobre el suelo que tenía. Las paredes de mazmorra, las rejas, las
puertas cerradas y los límites del mapa son colisionables, así que ningún
desplazamiento los cruza; sin suelo (fuera del mapa, un precipicio) no hay
destino. A un jugador lo mueve `AntiCheat.MoverAnclado`: la gracia queda
anclada al destino, y si en esa ventana el cliente aparece lejos de ahí, se
lo devuelve (la gracia común aceptaba cualquier posición). A un NPC, con
`PivotTo` del servidor.

- **Voltereta Evasiva (002):** exactamente 5 studs hacia atrás de donde mira,
  mirando hacia el mismo lado. Un solo candidato: si no es seguro, se rechaza
  **antes de cobrar** (lo dice `Puede`). Inmovilizado no puede.
- **Disparo de Retroceso (006):** 4 studs **pretendidos** en la dirección
  horizontal de la flecha. Si el destino completo no es seguro se prueba a 3,
  2 y 1; si ninguno sirve, el enemigo no se mueve (el daño entra igual). No
  es el `Empujar.Fuerza` físico de otras clases. No se mueve a jefes (misma
  regla que Empujar), anclados, invulnerables ni inmunes a control
  (`CombatManager.Desplazable`); las reglas de PvP ya las aplicó el impacto.

### 5.7 Decisiones del hito B

- Una flecha **atraviesa** a aliados y a enemigos invisibles (no se los puede
  apuntar, así que tampoco se los descubre de un flechazo perdido), y a las
  piezas no colisionables (zonas, disparadores).
- A un personaje se le pega por geometría (eje vertical de la raíz con
  radio), no por sus piezas: las de R15 no colisionan.
- El alcance de la habilidad (con talentos) es el alcance **efectivo**; la
  flecha sigue hasta `Maximo/Efectivo` veces eso perdiendo daño (el doble con
  el arco). Más allá, cae y se descarta.
- El origen es siempre la raíz del tirador; el cliente solo manda el punto de
  la mira y el servidor calcula el ángulo (tiro tenso que compensa la caída).
- Una flecha no nace del otro lado de una pared pegada al tirador: el tramo
  entre el pecho y el punto de salida se revisa antes de lanzar.
- Si algo falla después de soltar la cuerda, se devuelve lo cobrado una sola
  vez y el arco sale de Releasing; la ballesta solo gasta su recarga si salió
  al menos una flecha.
- Las acciones de clase aceptan un dato y pueden tener su propia espera
  (`AccionesClase.Registrar(clase, accion, fn, espera)`); las del Asesino
  siguen con la espera compartida de siempre.

### 5.8 Decisiones del hito C

- **Abanico (007):** las tres flechas salen juntas o ninguna
  (`ProyectilesManager.LanzarGrupo`): se valida el presupuesto para las tres
  y cada flecha antes de crear la primera. Cobra exactamente 3. Cada flecha
  lleva su propio registro de golpeados: dos flechas del mismo abanico pueden
  pegarle al mismo enemigo (una vez cada una). Si el grupo no sale después de
  cobrar, se devuelve todo una vez.
- **Perforante menor (005):** dos enemigos distintos como máximo; un objetivo
  que el servidor rechaza (aliado, invisible) no gasta la penetración; la
  pared corta antes del segundo (`Balistica.ResolverToques`).
- **Conmoción (003):** el ralentizar es el `Ralentizar` del motor (factor de
  velocidad con expiración, combinable con otros); solo se aplica si la
  flecha pega.
- **Instinto de Cazador (008):** el servidor estira solo el alcance de las
  habilidades marcadas `AtaqueBasico` (hoy, solo Disparo Rápido) durante 6 s
  (`CombatManager.RegistrarModificadorAlcance`). El cliente muestra el tiempo
  y estira la distancia máxima de la cámara ×1,2 (la «visión»); al terminar,
  vuelve a la de antes. No cambia otras habilidades, ultis ni distancias de
  interacción. Se pierde al morir.
- **En movimiento:** todas las de Cat I salvo Disparo Preciso se tiran
  caminando; Disparo Preciso sigue pidiendo quedarse quieto mientras tensa.

### 5.9 Decisiones del hito D

- **Elementos (009, 011, 013):** un daño puede tener `Elemento` (Fuego, Hielo,
  Electrico, Veneno), aparte de la escuela física/mágica. La resistencia la
  pone el modelo del objetivo con el atributo `Resistencia<Elemento>` (0 a 1;
  1 = inmune: no recibe nada, ni el tick). No había resistencias en el motor:
  esto es lo mínimo, sin tablas por raza ni equipo.
- **Fuego (009):** la flecha no daña al tocar; se detiene y **explota** donde
  tocó (superficie o enemigo), 6 studs. Los efectos (daño de fuego y
  quemadura de 4 s) van a cada enemigo del radio que el motor deja impactar
  y que tiene línea de visión desde la explosión. Una flecha que se pasa del
  alcance en el aire no explota. El visual sale después de aplicar.
- **Trampa (010):** oculta de verdad (sin pieza), en el registro de
  `TrampasManager` (`RegistrarOculta`). El lugar es el suelo bajo el Arquero
  (lo elige el servidor). Es de la instancia donde se puso; si el dueño sale
  de esa instancia o se va del juego, la trampa desaparece. La ve solo su
  dueño (ni su grupo). Un Asesino enemigo la detecta con UNTRAP y la desarma;
  un aliado no. Salta una sola vez sobre el primer enemigo atacable (el más
  cercano) e inmoviliza 4 s con el `Inmovilizar` del motor. Máximo 2 por
  Arquero; vence a los 90 s; cambiar de clase las saca.
- **Ráfaga (012):** necesita objetivo (validado como cualquier habilidad).
  Cobra las 5 flechas en una sola quita, marca cada flecha que sale y, al
  terminar o cortarse, devuelve las no disparadas una vez. Cada flecha
  revalida: tirador vivo, sin aturdir ni silenciar, misma clase, misma arma,
  mismo personaje (no reapareció), ráfaga no cancelada, objetivo atacable,
  visible, en la instancia y a 1,5× el alcance. Maná y recarga son de la
  activación: solo vuelven si no sale ni la primera.
- **Veneno (013):** `ToxinaArquero`, 2 dosis por Arquero, aislado por fuente.
  El Festín del Asesino está en «Propios» (decisión del propietario del
  09/12): un Asesino solo detona sus venenos, nunca la toxina del Arquero.
- **Gancho (014):** usa la mira (`UsaApunte`). Raycast a la primera superficie
  colisionable al alcance; pared o suelo, nunca techo ni personaje; destino
  seguro con hasta 14 studs de subida y 8 de caída; todo antes de cobrar.
  Mueve con gracia anclada.
- **Ojo de Halcón (015):** el bono del motor (tope de crítico incluido);
  vence solo, se pierde al morir y se saca al cambiar de clase.
- **Silenciadora (016) y Hielo (011):** efectos del motor, solo al impactar.
- **Disparos con objetivo obligatorio:** las balísticas sin `ObjetivoOpcional`
  validan el objetivo como cualquier habilidad, pero tampoco aplican nada al
  lanzar: todo va por el impacto real.

### 5.10 Decisiones del hito E

- **Propietario (09/12):** la Trampa de Red Raíz la ven su dueño y los
  enemigos que la descubren con UNTRAP, nunca el grupo; el Festín queda en
  «Propios»; los 600 s de la Cat III son exactos.
- **Lluvia (017):** zona lógica en `ZonasCombate`, sin proyectiles: un pulso
  por segundo durante 6 s, como mucho 6 golpes por enemigo, y en cada pulso
  se revalida vida, hostilidad, visibilidad, instancia y posición (la zona
  vuelve a buscar quién está adentro), con línea de visión desde el centro
  y en la misma franja de altura (±8 studs): no pega en la sala de al lado
  ni en el piso de abajo. Apuntar detrás de una pared deja la zona del lado
  de acá. Cobra 6 flechas por activación. El
  cliente dibuja ocho flechas por pulso. Termina al vencer, al morir el
  Arquero, al cambiar de clase o al desconectarse.
- **Railgun (018):** casteo del motor de 1,2 s (moverse lo cancela), flecha
  sin gravedad al doble de velocidad, 9 enemigos distintos. Política de
  obstáculos: solo atraviesa piezas con `AtravesablePorFlechas = true`; una
  pared, puerta o límite sin la marca la para. Hoy ninguna pieza del mapa
  tiene la marca: la pone el diseño de niveles cuando haga falta.
- **Cadena (019):** el primer golpe es la flecha; después, el enemigo más
  cercano no alcanzado a 12 studs, con línea de visión desde el anterior,
  atacable, visible y de la misma instancia; 5 en total. Cada uno recibe
  daño eléctrico (`ResistenciaElectrico`) y aturdir 0,75 s con las reglas de
  aturdimiento del motor.
- **Muro (020):** pieza temporal real (`Workspace.BarrerasTemporales`), 10 s,
  una por Arquero. El servidor la pone 5 studs delante, con suelo; se rechaza
  antes de cobrar si se mete en algo colisionable, si atrapa a alguien, si
  queda a menos de 8 studs de una puerta registrada o en una zona
  `SinBarreras`, si tiene una cornisa encima (no sirve de escalón) o si no
  deja 3 studs de paso a ningún costado (no sella pasillos). Frena la
  línea de visión y el golpe cuerpo a cuerpo de los NPC a través de ella. Se
  borra al vencer, al cambiar de clase o al desconectarse.
- **Zen (021):** inmovilidad voluntaria con un factor de velocidad propio (no
  es el `Inmovilizar` hostil ni una ralentización purificable), inmunidad al
  empuje y recargas de los ataques a la mitad con el piso del motor (solo
  ataques). Se termina sola o al cambiar de clase o desconectarse.
- **Guiado (022):** `Balistica.Girar` corrige el rumbo como mucho 240°/s,
  sin cambiar la rapidez, con gravedad y vida máxima; empieza a corregir
  cuando el objetivo está a 30 studs o menos (`Adquisicion`). Si deja de
  ser elegible, la flecha sigue de largo sin guiado. Las paredes la paran
  igual. El cliente recibe la trayectoria autorizada cada 0,1 s. Las
  legendarias del hito F reutilizan `Guiado` desde las opciones del proyectil.
- **Baliza (023):** solo a un jefe (antes de cobrar) y solo si la flecha le
  pega; ver `docs/grupos.md`.
- **Desarme (024):** estado del motor de 3 s. Bloquea en el servidor las
  habilidades con arma, los ataques básicos y el parry; un NPC desarmado no
  golpea cuerpo a cuerpo. También corta un casteo con arma en curso (el
  Railgun) y una ráfaga a mitad. Los hechizos sin arma siguen. Jefes e inmunes a
  control no se desarman. No toca el equipo, las mejoras ni las gemas.

### 5.11 Decisiones del hito F (legendarias, Cat IV)

- **Recarga:** 1200 s exactos (`RecargaExacta`), sin prisa ni talentos;
  empieza al activar, se guarda en el perfil (≥ `CooldownLargo`) y sobrevive
  a la muerte, la desconexión y el cambio de servidor.
- **Gran Bombardeo (025):** zona lógica de 20 s y 30 studs en
  `ZonasCombate`: una oleada cada 2 s, como mucho 25 enemigos por oleada y
  10 golpes a cada uno; en cada oleada se revalida línea de visión, franja
  de altura e instancia. Cobra 20 flechas (provisional). Sin flechas físicas.
- **Juicio Celestial (026):** casteo quieto de 1,5 s, flecha real de 100
  studs. La ejecución (élite con ≤10 % de vida, umbral provisional) va por
  la tubería de muerte normal; nunca jefes, Raid Bosses ni jugadores.
- **Ráfaga de Mil Soles (028):** cono de 25 studs y 50° a cada lado; cada
  enemigo recibe los tres elementos una sola vez, con su resistencia.
- **Ojo del Caza-Dioses (029):** 15 s; la potencia (crítico forzado, defensa
  ignorada, guiado) se fija al lanzar y viaja con la flecha: una flecha
  lanzada en el segundo 14,9 la conserva; una lanzada después, no. Sin
  objetivo elegido, se guía al enemigo más cercano a la mira que esté al
  alcance de la habilidad y a la vista del arco. El Railgun (018) no se
  curva: recibe el crítico y la defensa ignorada, no el guiado.
- **Dominio de la Distancia (027):** campo de 12 s y 8 studs. Rechaza el
  golpe cuerpo a cuerpo de un atacante que está dentro del radio (+1 de
  margen por latencia): el golpe de un NPC (`AtaqueNpc`) y las habilidades
  sin proyectil ni daño mágico que pegan a un enemigo a ≤
  `RangoCuerpoACuerpo` o giran alrededor del atacante con ese radio
  (Torbellino, Doble Daga Giratoria; `EfectosCombate.EsCuerpoACuerpo`). No
  es inmunidad: hechizos (aunque sean un área alrededor del mago), flechas y
  daño ambiental pegan igual. Cada 0,25 s empuja a los enemigos desplazables
  de esa misma zona (9 studs) hasta 10 studs, fuera de ella, con
  `Desplazamiento.LugarSeguro` (no cruza paredes ni cae por precipicios; un
  paso más corto si no hay lugar, nada si no hay ninguno) y
  `Desplazamiento.Mover` (jugadores por el anti-cheat). **Nunca** rechaza el
  golpe de un jefe o un Raid Boss ni lo empuja: sus golpes cuerpo a cuerpo
  siguen haciendo daño y no salen de su arena (**decisión del dueño,
  09/12**).
  Respeta la inmunidad al empuje y las reglas de PvP (`PuedeImpactar`).
  Termina al vencer, al morir, al cambiar de clase o al desconectarse.
- **El Legado del Bosque Eterno (030):** al activar arma una protección de
  **15 s (aprobada por el dueño el 09/12 como balance inicial; puede
  ajustarse tras las pruebas de balance en Studio)**, con 5 s de
  invisibilidad y el 100 % de la vida. Usa `CombatManager.RegistrarPrevencionMuerte`: el
  motor la consulta dentro del golpe letal, antes de tocar la vida, así que
  el Humanoid nunca llega a 0 (no hay revivir, ni personaje nuevo, ni
  reaparición). Se consume una sola vez (`ConsumirProteccion`): un segundo
  golpe letal en el mismo frame la encuentra usada. El destino se busca sin
  ceder el hilo en anillos de 30, 24 y 18 studs (12 direcciones, primero al
  frente), con línea de visión desde donde está (misma sala, misma
  instancia) y `LugarSeguro`; mueve por el anti-cheat. La protección es por
  jugador y atada al personaje que la activó: si el personaje se reemplaza
  sin morir (reaparición forzada del anti-cheat o de un admin), se pierde. Devuelve el 100 % de
  la vida y deja invisible 5 s (`EntrarSigilo`). Sin lugar seguro: igual
  evita la muerte, cura e invisibiliza, no se mueve y lo registra
  (`warn`). Morir, cambiar de clase o desconectarse desarma la protección;
  reconectar no la vuelve a armar (la recarga sí sigue).
  **Alcance (decisión del dueño, 09/12):** solo cubre muertes por la
  tubería de combate. Caer al vacío, `Reset`, la zona de muerte del mapa y
  la eliminación administrativa del personaje (`Health = 0` de otro sistema)
  no pasan por ahí y no se previenen, a propósito.

## 6. Valores provisionales

Todo lo de `ArqueroConfig.Balance` y los ítems nuevos (`ArcoCorto`,
`BallestaLigera`, `Flecha`, `Virote`) son valores iniciales para poder jugar:
velocidades, gravedad, alcances, precios, daños y maná. No hay AssetIds ni
modelos nuevos: el arco usa el arte que ya existe para las flechas.

## 7. Piezas de los hitos B a F

| Pieza | Qué hace |
| --- | --- |
| `Modules/Balistica.luau` | física pura: posición, subpasos, dirección válida, ángulo hacia un punto, abanico, distancia flecha-personaje, caída de daño |
| `Modules/Tension.luau` | máquina de estados de la cuerda (pura) |
| `Modules/Municion.luau` | costo y libro de cobros con reembolso único (puro) |
| `Combate/ProyectilesManager.luau` | simulación en el servidor, barridos contra el mundo, presupuesto, eventos visuales |
| `Combate/ArqueroManager.luau` | kit inicial, tensión por jugador, cancelaciones, mecánica `Disparo` (Puede/Hacer) |
| `CombatManager` | `ImpactoBalistico`, `Reembolsar`, `AlcanceDe`, `EmitirVisual`; las habilidades con `Balistica` no resuelven objetivo al lanzar |
| `VisualesCombate` | dibuja la parábola del evento `Proyectil` y la borra con `ProyectilFin` |
| `CombatClient` | mantener la tecla tensa, soltarla dispara; en botón táctil tensa y suelta solo |
| `Combate/Desplazamiento.luau` (hito C) | destino seguro y movimiento por tipo (jugador por anti-cheat, NPC por PivotTo) |
| `ProyectilesManager.LanzarGrupo` (hito C) | abanico todo o nada |
| `ArqueroUI.client.luau` (hito C) | tiempo del Instinto y zoom de cámara |
| `TrampasManager.RegistrarOculta` (hito D) | trampas ocultas de jugador, por instancia, con límite y vencimiento |
| `Municion.Usar` / `Cerrar` (hito D) | cobro parcial de la ráfaga, devolución única |
| `EfectosCombate.FactorElemental` (hito D) | resistencia elemental |
| `Modules/Ancla.luau` (hito D.0) | gracia anclada del anti-cheat |
| `Balistica.Girar` / `Cadena` (hito E) | guiado y cadena eléctrica (puros) |
| `CombatManager.Desarmar` / `InmuneEmpuje` / `RegistrarBarrera` (hito E) | estados y barreras compartidos |
| `Balistica.PotenciaAlLanzar`, `EfectosCombate.PuedeEjecutar` (hito F) | potencia del Ojo fijada al lanzar; ejecución del Juicio (puros) |
| `CombatManager.RegistrarRechazoCuerpoACuerpo` (hito F) | campos que rechazan golpes cuerpo a cuerpo (Dominio) |
| `EfectosCombate.RechazaCuerpoACuerpo`, `Geometria.Anillos` (hito F) | regla del rechazo y candidatos de destino del Legado (puros) |

## 8. Guion de Studio (preparado, **sin ejecutar**)

Nada de esta sección se ejecutó. Es el procedimiento para la primera pasada
en Roblox Studio; cada paso se anota con fecha, versión (commit) y quién lo
corrió, y solo entonces una habilidad puede pasar de «Implementado sin
verificar» a «Probado». Una falla se anota con el paso, lo esperado y lo
visto, y se abre un hallazgo; no se corrige «en el momento» sin commit.

### 8.0 Preparación

1. `git checkout` del commit a probar; `./tools/verificar.sh` tiene que dar
   `RESULTADO: APROBADO`. Rojo sincronizado (`rojo serve`).
2. Studio → *File → Studio Settings → Network → Incoming Replication Lag*:
   0 para la primera pasada; repetir los pasos marcados **[L]** con 0,25 s
   (latencia de 250 ms).
3. Multijugador: *Test → Clients and Servers*, **2 clientes** (los pasos
   **[2C]**); para PvP y grupos, los dos con bandos o grupo según el paso.
4. F9 → *Server* abierto todo el tiempo: los avisos `[Arquero]`,
   `[Proyectiles]` y `[Buzon]` son parte del resultado.
5. Ítems y oro con el comando de Studio (`DebugStudio`, vista de Servidor):
   `game.ServerStorage.RaidBloxDebug:Invoke("AddItem", "Flecha", 50)`,
   `("AddItem", "Virote", 50)`, `("AddItem", "BallestaLigera", 1)`,
   `("AddGold", 500)`. **No hay comando para vaciar recargas**: las de
   120/600/1200 s se esperan en tiempo real (paso 50) o se usa otro
   personaje.
6. Dummies: un NPC común, un élite (`Rango = "Elite"`), un jefe de mazmorra
   (`Rango = "Jefe"`) y un Raid Boss (`Rango = "RaidBoss"`), creados desde
   la barra de comandos en tiempo de ejecución; **no** se guardan en el
   mapa.

### 8.1 Controles por plataforma

| Plataforma | Cómo se usan |
| --- | --- |
| Teclado | barra I: 1–4 · II: Z X C V · III: 7 8 9 0 · IV: Y U H J. Las de arco tensas (Disparo Preciso) se **mantienen** y se sueltan; Tab cambia de objetivo; Q mira |
| Móvil | botones de la barra de acción; tocar un enemigo lo elige. Las tensas: tocar **tensa y suelta sola** a los 0,8 s (no hay «mantener») |
| Mando | X Y B ↑ usan la **barra activa**; R1 + X/Y/B/↑ elige la I–IV; R1 solo (soltado) abre el mapa; R2/L2 objetivo; L1 parry; L3 montura. Las tensas: se mantiene el botón y se suelta. Detalle en [interfaz.md](interfaz.md), «Mando» |

### 8.2 Escenarios

| Escenario | Qué cubre | Pasos |
| --- | --- | --- |
| R6, R15 y NPC grandes | barrido de flechas contra cuerpos de distinto tamaño; caja de la Voltereta, el gancho y el Legado | 45 |
| Jefes y Raid Bosses | Retroceso, Dominio, Juicio, Baliza, desarme e inmovilización contra jefes | 13, 34, 38, 40, 46 |
| PvP y aliados | flechas, explosión, cadena, zona y Dominio no tocan aliados ni zonas seguras | 41, 47 |
| Arco, ballesta y munición | tensión solo con arco; recarga de la ballesta; 0, 1, 2, 3, 5 y 6 flechas | 5, 6, 14, 48 |
| Obstáculos, precipicios, espacios chicos | paredes, cornisas, pasillos, puertas | 4, 10, 13, 23, 31, 40, 42 |
| Mazmorras e instancias | trampas, zonas, cadena, guiado y marcas no cruzan instancias | 19, 49 |
| Reconexión y recargas | 120, 600 y 1200 s exactos, también al reconectar y cambiar de servidor | 26, 36, 43, 50 |
| Legado con golpes concurrentes | una sola prevención | 42 |
| Dominio con jefes y comunes | rechazo y empuje solo de elegibles | 40 |
| Saturación | presupuesto de flechas, cupo de trayectorias, Dominio con muchos enemigos | 51, 52 |
| Latencia **[L]** y dos clientes **[2C]** | lo que ve el otro cliente coincide con el servidor | 7, 44, 53 |
| Mando | cuatro barras, modificador R1, mapa, acciones de clase, accidentes | 56–66 |

### 8.3 Índice: cada habilidad y sus pasos

| N.º | Habilidad | Pasos |
| ---: | --- | --- |
| 1 | Disparo Rápido | 1–4, 6, 7, 16 |
| 2 | Voltereta Evasiva | 10, 27, 45 |
| 3 | Flecha de Conmoción | 11 |
| 4 | Disparo Preciso | 5, 16, 48 |
| 5 | Flecha Perforante Menor | 12 |
| 6 | Disparo de Retroceso | 13 |
| 7 | Abanico de Tres Flechas | 14 |
| 8 | Instinto de Cazador | 15 |
| 9 | Flecha de Fuego Explosiva | 17 |
| 10 | Trampa de Red Raíz | 18, 19, 49 |
| 11 | Flecha de Hielo | 20 |
| 12 | Disparo Multitudinario | 21, 54 |
| 13 | Flecha de Veneno | 22 |
| 14 | Salto de Péndulo | 23, 45 |
| 15 | Ojo de Halcón | 24 |
| 16 | Flecha Silenciadora | 25 |
| 17 | Lluvia de Flechas | 28 |
| 18 | Disparo Perforante Supremo | 29 |
| 19 | Flecha Eléctrica en Cadena | 30, 49 |
| 20 | Muro de Estacas | 31 |
| 21 | Concentración Zen | 32 |
| 22 | Flecha de Sombra | 33, 53 |
| 23 | Baliza de Marcaje | 34 |
| 24 | Disparo de Desarme | 35 |
| 25 | Gran Bombardeo | 37, 52 |
| 26 | Flecha del Juicio Celestial | 38, 46 |
| 27 | Dominio de la Distancia | 40, 41, 51 |
| 28 | Ráfaga de Mil Soles | 55 |
| 29 | El Ojo del Caza-Dioses | 39, 53 |
| 30 | El Legado del Bosque Eterno | 42, 43, 44 |

### 8.4 Pasos

1. Personaje nuevo, elegir Arquero: tiene que aparecer el Arco Corto equipado y
   60 flechas. Salir y volver a entrar: **no** tiene que volver a darlas.
2. Ver que la barra I traiga Disparo Rápido (tecla 1) y Disparo Preciso (tecla 4).
3. Disparo Rápido contra un enemigo a 20 studs: la flecha vuela, baja con la
   gravedad, pega, descuenta 1 flecha.
4. Disparar a una pared con un enemigo detrás: la flecha se clava en la pared,
   el enemigo no recibe daño, igual descuenta 1 flecha.
5. Disparo Preciso: tocar y soltar enseguida → «Soltaste antes de tiempo», sin
   gastar maná ni flechas. Mantener ≥ 0,8 s quieto y soltar → dispara.
   Mantener y caminar → se cancela.
6. Quedarse sin flechas: «Te faltan municiones», sin gastar maná.
7. Dos jugadores: la flecha de uno se ve igual en el otro cliente.
8. Regresión: Asesino (sigilo con B, desarmar con N) y Mago (Bola de Fuego)
   siguen igual.

Hito C:

9. Comprar 10 flechas al Comerciante de Excedentes: se descuentan 20 de oro y
   entran 10 flechas. Con menos de 2 de oro: «No te alcanza el oro», sin
   flechas. Con la mochila llena y sin pila de flechas: «No tenés lugar», sin
   cobrar. Hacer clic rápido varias veces: cada compra cobra lo suyo.
10. Voltereta con espacio detrás: 5 studs exactos hacia atrás. De espaldas a
    una pared o al borde de un precipicio: «No hay espacio seguro detrás», sin
    gastar maná ni recarga.
11. Flecha de Conmoción a un enemigo: camina más lento 3 s. Errarle: nada.
12. Flecha Perforante con dos enemigos en fila: pega a los dos; con tres, al
    tercero no. Con una pared entre el primero y el segundo: solo al primero.
13. Disparo de Retroceso a un enemigo común: retrocede ~4 studs; contra una
    pared, menos o nada, nunca del otro lado. A un jefe: «Inmune».
14. Abanico: salen tres flechas a la vez y se descuentan 3. Con 2 flechas en
    la mochila: «Te faltan municiones», sin gastar maná.
15. Instinto: el texto del tiempo aparece, la cámara se puede alejar más y
    Disparo Rápido alcanza un 20 % más lejos durante 6 s; Disparo Preciso no.
16. Disparar Disparo Rápido caminando y montado; Disparo Preciso caminando se
    cancela.

Hito D:

17. Flecha de Fuego a un grupo de enemigos: explota y les pega a todos los del
    radio; uno detrás de una pared, no. Un enemigo con `ResistenciaFuego` = 1
    dice «Inmune». Disparada al cielo: no explota.
18. Trampa: armarla, alejarse; un enemigo que la pisa queda inmóvil 4 s y la
    trampa desaparece. Un aliado la pisa: nada. Una tercera trampa con dos
    armadas: rechazo sin gastar maná.
19. Un Asesino enemigo con UNTRAP la ve y la desarma; uno aliado no la ve.
    Puesta dentro de una mazmorra: alguien de otra instancia no la ve.
20. Flecha de Hielo: inmóvil 3 s, puede seguir atacando.
21. Disparo Multitudinario: salen 5 flechas y se descuentan 5. Morir o
    cambiar de arma a la tercera: vuelven 2.
22. Veneno: tick 8 s; dos flechas suman dosis; una tercera no pasa de 2.
23. Salto de Péndulo a una pared al alcance: aterriza al pie, del lado del
    Arquero. Al techo, a un precipicio o con el destino ocupado: rechazo sin
    gastar maná.
24. Ojo de Halcón: el panel de efectos muestra +35 de crítico 10 s; cambiar
    de clase lo saca.
25. Flecha Silenciadora a un mago casteando: se le corta y queda silenciado
    3 s. Errarle: nada.
26. Las de Cat II quedan 120 s en recarga aunque haya pociones de prisa, y la
    recarga sigue al reconectar.
27. Anti-cheat: después de un Paso Sombra o una Voltereta, un cliente que se
    mueve lejos en ese segundo vuelve al destino.

Hito E:

28. Lluvia sobre un grupo de enemigos: 6 pulsos en 6 s, se descuentan 6
    flechas. Un enemigo que sale de la zona deja de recibir.
29. Railgun quieto 1,2 s contra una fila: pega a todos (hasta 9); moverse
    cancela; una pared sin marca lo para.
30. Flecha Eléctrica en un grupo apretado: salta a 5 distintos; un enemigo
    detrás de una pared o lejos no recibe.
31. Muro delante del Arquero: un enemigo cuerpo a cuerpo no le pega a través
    de él; dura 10 s. En una puerta, contra una pared o encima de alguien:
    rechazo sin gastar maná.
32. Zen: 4 s sin poder caminar, el Disparo Rápido sale el doble de seguido y
    el Retroceso enemigo no lo mueve.
33. Flecha de Sombra contra un enemigo que corre: lo sigue y le pega; si se
    vuelve invisible, la flecha sigue recta.
34. Baliza a un jefe con dos del grupo y uno de afuera: los del grupo le
    hacen +15 %, el de afuera no; una segunda baliza no suma.
35. Desarme a un jugador: 3 s sin habilidades de arma ni parry; sus hechizos
    siguen; el arma sigue equipada.
36. Las de Cat III quedan 600 s, también al reconectar.
37. Gran Bombardeo en una sala con enemigos detrás de una pared y en el piso
    de abajo: solo pegan las oleadas a los de la sala; nadie recibe más de 10.
38. Juicio Celestial a un élite al 9 % y a un jefe al 5 %: el élite muere
    (un botín), el jefe solo recibe daño.
39. Ojo del Caza-Dioses: flechas lanzadas a los 14,9 s siguen críticas y
    guiadas aunque peguen después; las lanzadas a los 15,1 s, no.
40. Dominio rodeado de tres esqueletos y un jefe: los esqueletos no pegan y
    salen empujados sin atravesar paredes ni caer de una cornisa; el jefe pega
    y no se mueve; un mago a distancia sí pega.
41. Dominio en PvP: un jugador que no se puede atacar (zona segura, mismo
    grupo) no se empuja.
42. Legado: activarlo y recibir un golpe letal: queda a ~30 studs en la misma
    sala, con toda la vida e invisible 5 s; un segundo golpe letal después
    sí mata. Probar en un pasillo cerrado (sin lugar: no se mueve, aviso en
    la consola del servidor) y con dos golpes letales en el mismo frame
    (dos jefes): se consume una vez.
43. Legado y reconexión: activarlo, salir y volver: la protección no está y
    la recarga de 1200 s sigue corriendo.
44. Multijugador (dos clientes): el Dominio de uno empuja al NPC sin mover al
    otro jugador del grupo; la invisibilidad del Legado se ve en el otro
    cliente.

Hito G:

45. **R6, R15 y NPC grande** (un NPC de ~2× la altura): Disparo Rápido a la
    cabeza, al torso y a los pies de cada uno; registrar qué impactos
    cuentan. Voltereta y Salto de Péndulo con un personaje R6 y uno R15
    junto a una pared: nunca dentro de ella. Anotar si la caja del
    desplazamiento (80 % del ancho, 60 % del alto) se queda corta o larga.
46. **Jefes:** contra el jefe de mazmorra y el Raid Boss: Retroceso no los
    mueve, Juicio no los ejecuta, Desarme e Inmovilizar respetan sus
    inmunidades, Baliza solo a jefes. Ninguno sale de su arena.
47. **PvP y aliados [2C]:** con los dos clientes del mismo grupo y en zona
    segura, Flecha de Fuego, Flecha Eléctrica, Lluvia y Mil Soles no le pegan
    al otro; en zona PvP y bandos enemigos, sí, con las mismas reglas que
    los hechizos del Mago.
48. **Arco y ballesta:** equipar la Ballesta Ligera: Disparo Preciso no tensa
    y sale a la recarga de la ballesta (0,9 s); con Virotes, no con Flechas.
    Con 0, 1, 2, 3, 5 y 6 flechas: Abanico (3), Multitudinario (5), Lluvia (6)
    y Bombardeo (20) se rechazan sin gastar maná cuando no alcanzan.
49. **Instancias:** dos mazmorras abiertas a la vez (una por cliente): la
    trampa, la cadena eléctrica, el guiado y la marca de una no alcanzan a
    nadie de la otra; cerrar la mazmorra borra trampas y zonas de adentro.
50. **Recargas y reconexión:** usar una de Cat II, III y IV; salir, entrar a
    otro servidor del mismo lugar y comprobar que sigan corriendo 120, 600 y
    1200 s **exactos** (con pociones de prisa y talentos de recarga puestos:
    no cambian). El Legado no vuelve armado.
51. **Saturación del Dominio:** 30 NPC comunes alrededor; activar Dominio:
    como mucho 8 empujados por pulso (0,25 s); anotar los FPS del servidor
    (*View → Performance*) antes y durante. Es una observación, no un
    presupuesto aprobado.
52. **Saturación de flechas [2C]:** los dos clientes con Ojo del Caza-Dioses
    y Disparo Rápido sin parar más un Gran Bombardeo: al llegar a 12 flechas
    por jugador, «Demasiadas flechas en el aire» sin cobrar; con muchas
    guiadas, el otro cliente puede ver correcciones más espaciadas (cupo de
    120 trayectorias por segundo) pero el impacto es el del servidor. Anotar
    los FPS y el tráfico (*View → Performance → Network*).
53. **Latencia [L] [2C]:** Flecha de Sombra y Ojo del Caza-Dioses a 250 ms:
    la flecha dibujada en el otro cliente termina donde pega el servidor.
54. **Ráfaga y munición devuelta:** Disparo Multitudinario y, a la segunda
    flecha, (a) cambiar de clase, (b) desconectarse, (c) con la mochila
    llena: las 3 no disparadas vuelven una sola vez; en (b) y (c), al buzón
    (`Devolución de munición`). Repetir (b) y comprobar que el buzón no las
    trae dos veces.
55. **Ráfaga de Mil Soles:** cono frontal de 25 studs: un enemigo detrás del
    Arquero, uno en el piso de abajo y uno detrás de una columna no reciben;
    los de adelante reciben fuego, hielo y electricidad una sola vez cada uno.

Mando (11/12). Con un mando real conectado a Studio; nada de esto se
ejecutó:

56. **Barras:** R1 + X, R1 + Y, R1 + B y R1 + ↑: la barra activa cambia a
    I, II, III y IV (borde dorado, X Y B ↑ en sus ranuras, la línea de
    arriba dice cuál). Con cada una, X, Y, B y ↑ usan sus cuatro
    posiciones. Ninguna combinación abre el mapa.
57. **Mapa:** R1 tocado y soltado abre el mapa; otra vez, lo cierra. R1
    mantenido 3 s sin nada no abre nada hasta soltarlo. M del teclado
    sigue igual.
58. **Tensión:** Disparo Preciso en la barra I con X: mantener, soltar a los
    0,8 s; un solo disparo. Mantener X, apretar R1 + ↑ (cambia a la IV) y
    soltar X: se suelta el Disparo Preciso, no la habilidad de la IV.
    Soltar antes de 0,8 s: no dispara ni cobra.
59. **Repetidas y simultáneas:** apretar X muchas veces rápido: un uso por
    pulsación, con las recargas del servidor. X y B a la vez: cada una lo
    suyo, una vez.
60. **Sin cambios:** ↓ mochila, ← y → pociones, L1 parry, L2/R2 objetivo, L3
    montura, R3 mira. Con R1 apretado, ← no toma la poción ni ↓ abre la
    mochila.
61. **Modales y chat:** con la mochila abierta (navegando con el mando), B
    la cierra y X/Y no usan habilidades; con el chat escribiendo, nada se
    usa; con el menú de Roblox abierto, tampoco.
62. **Desconexión y foco:** tensar con X y desconectar el mando: la tensión
    se cancela (sin disparo). Mantener R1, salir de la ventana (Alt+Tab) y
    volver: soltar R1 no abre el mapa. Reconectar: todo responde.
63. **Cambio de clase y de equipamiento:** con la barra IV activa, pasar a
    una clase con barras y a una sin barras: la activa vuelve a la I si no
    existe. Cambiar las habilidades de una barra en ⚙: X/Y/B/↑ usan las
    nuevas. Las recargas y lo equipado no cambian por elegir barra.
64. **Asesino:** R1 + ↓ entra y sale del sigilo con las reglas de siempre
    (fuera de combate). R1 + → sin trampa detectada: aviso «no hay nada
    cerca» y nada más; con una detectada, desarma (mismo minijuego que N).
65. **Chatarrero y Arquero:** las cuatro barras con mando; R1 + ↓ y R1 + →
    no hacen nada (no tienen acciones de clase en el mando).
66. **ProximityPrompt:** cerca de un NPC (X para hablar) y de otro jugador
    con el aviso de comerciar (Y): con la posición vacía, el botón abre el
    prompt; con una habilidad puesta, anotar si sale la habilidad, el prompt
    o los dos. El conflicto con la barra I ya existía antes de este cambio.

Hasta que no haya evidencia de esa ejecución, el estado sigue siendo
«Implementado sin verificar».

## 9. Niveles de prueba (resultados separados)

Resultado de la última corrida del hito G (`./tools/verificar.sh` →
`RESULTADO: APROBADO`). Cada nivel se informa aparte; ninguno reemplaza al
siguiente, y un contrato estático **no** es una prueba de ejecución.

| Nivel | Qué hay | Resultado |
| --- | --- | --- |
| 1. Puras (`tests/run.py`) | física, tensión, munición, toques, desplazamientos, guiado, cadena, zonas, elementos, trampas, Dominio, Legado (con fallas controladas), cupos, cargas simuladas que cuentan operaciones, auditoría de las 30, catálogo, economía, regresiones de otras clases, el modificador R1 del mando, la regla del Muro con jefes, el medidor del diagnóstico | ejecutadas: ver la cifra de la última corrida en el CHANGELOG; 0 fallas |
| 2. Estáticas (`tests/estaticas.py`) y autopruebas | 14 reglas (la 14: acciones de clase del mando registradas y R1 solo en CombatClient), contratos de cableado; autoprueba de las reglas y autoprueba del verificador (42 casos con stubs) | ejecutadas, pasan. Fijan que el código siga escrito de cierta forma; no ejecutan el código |
| 3. Tipos y lint | luau-lsp estricto con la API completa de Roblox (`tools/globalTypes.d.luau`); selene con la **biblioteca mínima** (sin red en este entorno: no revisa usos de la API de Roblox) | 0 errores; el lint con la API completa queda pendiente de una máquina con red |
| 4. Integración con managers reales | — | **no hay**: `tests/run.py` carga solo `ReplicatedStorage`; los managers necesitan el motor (Workspace, raycasts, Humanoid, señales). Pendiente, y cubierta por el guion de la sección 8 |
| 5. Roblox Studio | sección 8 | **sin ejecutar** |
| 6. Multijugador | sección 8, pasos [2C] | **sin ejecutar** |
| Mando real | sección 8, pasos 56–66 | **sin ejecutar** |

## 10. Auditoría integral del hito G (09–11/12)

**Contra qué se contrastó.** El documento maestro original no está guardado
en el repo: lo que queda de él es la matriz de la sección 2, la tabla de
estado de la sección 3 y los valores de `ArqueroConfig`. La auditoría
compara esas tres cosas con el código de `ArqueroManager` y los managers
compartidos. `tests/arquero-auditoria.spec.luau` fija, por habilidad, la
categoría, la recarga exacta, el arma, la munición y el número que la
define; si alguien cambia un valor aprobado, la prueba nombra cada
habilidad distinta. Si el dueño agrega el documento maestro al repo
(`docs/arquero-documento-maestro.md`), conviene repetir la auditoría contra
él.

### 10.1 Habilidad por habilidad

Columnas:
- **Mecánica de servidor:** el manejador que la hace.
- **Cobro y reembolso:** se valida en `Puede` antes de cobrar.
- **Limpieza:** al morir (M), al cambiar de clase (C) o al desconectarse (D).
- **Red/UI:** el evento o atributo que llega al cliente.

| N.º | Habilidad | Mecánica de servidor | Cobro y reembolso | Limpieza | Red/UI |
| ---: | --- | --- | --- | --- | --- |
| 1 | Disparo Rápido | `Disparo`: flecha simulada en el servidor | maná, recarga y 1 flecha; si no sale, se devuelve todo una vez (libro) | flechas en vuelo: C, D | `Proyectil`/`ProyectilFin` |
| 2 | Voltereta | `Voltereta`: 5 studs atrás por el anti-cheat | `Puede` exige destino seguro; **G:** sin destino al ejecutar, reembolsa | — | movimiento del personaje |
| 3 | Conmoción | `Disparo` + `Ralentizar` al impactar | como 1 | efecto del motor | idem 1 |
| 4 | Disparo Preciso | `Disparo` + tensión medida en el servidor | soltar antes: sin cobro | tensión: M, C, D, arma, movimiento | idem 1 |
| 5 | Perforante Menor | penetración deduplicada (2) | como 1 | idem 1 | idem 1 |
| 6 | Retroceso | 4 studs validados (sin jefes ni inmunes) | como 1 | — | idem 1 |
| 7 | Abanico | `LanzarGrupo`: tres o ninguna | 3 flechas; todo o nada | idem 1 | idem 1 |
| 8 | Instinto | modificador de alcance del ataque básico (001) | maná y recarga | vence solo; C | atributo `InstintoCazadorHasta` (cámara e indicador) |
| 9 | Flecha de Fuego | explosión al tocar, línea de visión | como 1 | idem 1 | `Explosion` |
| 10 | Red Raíz | trampa oculta (`TrampasManager`), 2 máx., 90 s | sin lugar: reembolso | trampas: C, D, cierre de instancia | aviso al dueño |
| 11 | Hielo | `Inmovilizar` 3 s al impactar | como 1 | efecto del motor | idem 1 |
| 12 | Multitudinario | ráfaga de 5 revalidada | cobra 5; las no disparadas vuelven una vez; **G:** con respaldo al buzón | ráfaga: M, C, D, arma, desarme | idem 1 |
| 13 | Veneno | `ToxinaArquero` 8 s, 2 dosis | como 1 | efecto del motor | idem 1 |
| 14 | Péndulo | gancho a pared o suelo + destino seguro | rechazo antes de cobrar; sin destino al ejecutar, reembolsa | — | movimiento |
| 15 | Ojo de Halcón | `Bono Critico` del motor | maná y recarga | M, C | panel de efectos |
| 16 | Silenciadora | `Interrumpir` + `Silenciar` al impactar | como 1 | efecto del motor | idem 1 |
| 17 | Lluvia | zona lógica (6 pulsos, 6 golpes máx.) | 6 flechas; si la zona no se crea, se devuelven (**G:** con buzón) | zona: M, C, D | `LluviaPulso` |
| 18 | Railgun | casteo 1,2 s; 9 enemigos; solo atraviesa `AtravesablePorFlechas` | como 1 | idem 1 | idem 1 |
| 19 | Eléctrica | cadena de 5 (12 studs, visión, instancia) | como 1 | idem 1 | `Cadena` |
| 20 | Muro | pieza temporal en `BarrerasTemporales`, 10 s; frena el golpe de NPC comunes y élites, no el de jefes (aprobado 11/12) | rechazo antes de cobrar | C, D, vencimiento | la pieza |
| 21 | Zen | factor propio, inmune al empuje, ataques ×0,5; sin Voltereta ni gancho mientras dura (**G**) | maná y recarga | C, D, reaparición, vencimiento | panel de efectos |
| 22 | Sombra | `Guiado` 240°/s | como 1 | idem 1 | `ProyectilRumbo` (cupo de red, **G**) |
| 23 | Baliza | marca de jefe +15 % al grupo, 12 s | solo jefes, antes de cobrar | marcas: vencimiento, D del dueño | idem 1 |
| 24 | Desarme | estado del motor, 3 s | como 1 | efecto del motor | idem 1 |
| 25 | Gran Bombardeo | zona lógica: 10 oleadas, 25 por oleada, 10 golpes | 20 flechas; como 17 | zona: M, C, D | `LluviaPulso` |
| 26 | Juicio | casteo 1,5 s; ejecución de élites ≤10 % | como 1 | idem 1 | idem 1 |
| 27 | Dominio | rechazo cuerpo a cuerpo + empuje (8 máx. por pulso, **G**) | maná y recarga | M, C, D, vencimiento | **G:** atributo `DominioHasta` con indicador |
| 28 | Mil Soles | cono 25 studs/50°, tres elementos, una vez por enemigo | maná y recarga | — | `MilSoles` |
| 29 | Ojo del Caza-Dioses | potencia fijada al lanzar | maná y recarga | M, C | **G:** atributo `OjoCazaDiosesHasta` con indicador |
| 30 | Legado | prevención de muerte una vez (**G:** tolerante a fallas) | maná y recarga de 1200 s persistida | M, C, D, reaparición | **G:** atributo `LegadoBosqueHasta` con indicador |

**Efectos solo visuales:**
- La «visión» del Instinto (008) es solo de cliente: la distancia de cámara. Su efecto de servidor es el alcance del ataque básico, y existe.
- Ninguna otra habilidad depende de un efecto solo visual.
- Ninguna cobra sin hacer su mecánica: las cuatro que podían hacerlo en un caso borde ahora reembolsan (2, 14, 17 y 25).

### 10.2 Defectos corregidos en el hito G

| Defecto | Dónde | Arreglo y prueba |
| --- | --- | --- |
| El verificador daba 0 con pasos salteados y aceptaba «10 fallas» como «0 fallas»; ignoraba códigos de salida | `tools/verificar.sh` | APROBADO/FALLIDO/INCOMPLETO; `tests/autoprueba_verificar.py` (42 casos; el verificador viejo falla 33) |
| Un archivo de pruebas vacío o que fallaba al cargar no se notaba | `tests/run.py` | cada archivo protegido; vacío = falla |
| Commit/push sin portón | — | `tools/publicar.sh` y `tools/hooks/pre-push` |
| El Legado podía consumirse y dejar morir si fallaba un paso secundario | `prevenirMuerte` | `EfectosCombate.ResolverLegado`; pruebas con falla controlada en cada paso |
| Munición devuelta perdida con mochila llena o perfil cerrado | `devolver`, `cerrarRafaga`, `lluvia` | `devolverMunicion` con buzón e id fijo |
| Voltereta sin destino al ejecutar: cobraba sin moverse | `voltereta` | reembolso; contrato |
| Tráfico de trayectorias guiadas sin tope (hasta ~3000 eventos/s con el Ojo) | `ProyectilesManager.paso` | cupo configurable (`Balistica.Cupo`); prueba de carga |
| Dominio sin tope de empujes por pulso | `repeler` | `MaxEmpujes`; prueba de carga |
| Dominio, Ojo y Legado activos sin indicador para el jugador | `ArqueroUI` | líneas con el tiempo que queda (solo visual) |

**Revisión independiente del hito G (11/12):** 0 altos, 4 medios, 6 leves.
Corregidos todos menos parte de M2, cada uno con un contrato estático
comprobado por mutación:

| Hallazgo | Arreglo |
| --- | --- |
| M1 · El tope de empujes del Dominio contaba solo los éxitos: enemigos contra una pared costaban la búsqueda entera cada pulso | cuenta intentos |
| M2 · Cada flecha recorre todos los combatientes en cada frame; los subpasos multiplicaban el costo en un frame lento | `MaxSubpasos` 16 → 4 (el barrido ya evita el túnel). **Queda** el recorrido por flecha: ver 10.3 |
| M3 · El Muro de Estacas anulaba el cuerpo a cuerpo de jefes (sin pathfinding no lo rodean; varios Arqueros encadenaban muros) | un jefe o Raid Boss pega igual a través del muro (la misma regla que el Dominio; **aprobado por el dueño el 11/12**; `EfectosCombate.BarreraFrena`). Solo el golpe: la pieza sigue sólida |
| M4 · El id del buzón (contador por servidor) chocaba entre servidores y el buzón descartaba la segunda devolución | id con GUID; además, la ráfaga se cierra en `DataManager.AntesDeLiberar` y devuelve al perfil antes de soltarlo |
| L1 · Se salía del Zen con Voltereta o gancho conservando sus ventajas | ambas se rechazan durante el Zen |
| L2 · El Instinto seguía en otra clase (alcance del ataque básico y cámara) | se quita al cambiar de clase |
| L3 · La Flecha de Fuego no llevaba la potencia del Ojo a la explosión | la explosión recibe la potencia de la flecha |
| L4 · El Bombardeo gastaba sus 25 lugares antes de filtrar | filtra primero |
| L5 · La limpieza por desconexión buscaba un combatiente ya quitado (sin efecto hoy) | por jugador |
| L6 · Un movimiento fallido del Legado no se registraba | se registra (la muerte se previene igual) |

### 10.3 Riesgos conocidos (sin resolver)

- **Mando:** resuelto el 11/12 con el modificador R1 (las cuatro barras). Sin probar en un mando real (pasos 56–66).
- **Orden de cierre:** la ráfaga abierta se cierra en `DataManager.AntesDeLiberar` (antes de soltar el perfil) y, si algo queda, va al buzón con id único. El orden real no está medido en Studio.
- **Costo de proyectiles (M2, abierto a propósito):** cada flecha pide sus candidatos con `EnemigosEnRadio`, que recorre todos los combatientes, en cada frame. Con 300 flechas y 150 combatientes son ~90.000 iteraciones por frame. La solución (una grilla espacial por frame, compartida por todas las flechas) toca el motor de combate compartido y queda para después de medir. Para medir hay un diagnóstico opcional: en la barra de comandos del servidor de Studio, `workspace:SetAttribute("DiagnosticoProyectiles", true)`. Escribe una línea cada 5 s con proyectiles activos (máximo), consultas de candidatos por segundo, segundos de CPU de Luau en la balística y trayectorias enviadas y recortadas por el cupo; apagado no cuenta ni escribe nada. Las mediciones son de los pasos 51–52, sin ejecutar.
- **Medidas físicas sin medir:** la geometría de personaje del barrido, la caja de los desplazamientos y los NPC grandes (paso 45).
- **Lint:** sin red, el lint corre con la biblioteca mínima de selene. Falta una corrida con la API completa.
- **Integración con managers reales:** no hay (sección 9).
- **Otras clases:** los cambios compartidos del motor (`RegistrarRechazoCuerpoACuerpo`, `EsCuerpoACuerpo`, desarme, barreras, potencia por impacto) tienen pruebas de regresión puras y contratos, pero no se ejecutaron con managers reales.

### 10.4 Valores provisionales pendientes de balance

**Aprobados por el dueño como balance inicial:**
- Legado: 15 s de protección, 5 s de invisibilidad, 100 % de vida.
- Dominio: los jefes no se rechazan ni se empujan.
- Muro de Estacas: los jefes pegan a través (11/12).

**Siguen provisionales:**
- Daños y maná de las 30.
- Umbral de ejecución del Juicio (10 %).
- Las 20 flechas del Bombardeo.
- Velocidades, gravedad y alcances de las armas.
- El precio de la munición.
- Los presupuestos de rendimiento: `MaxSubpasos` 4, `RumbosPorSegundo` 120 (ráfaga 60), `IntervaloRumbo` 0,1 s, `MaxEmpujes` 8, `MaxIntentos` 36, 12 flechas por jugador y 300 por servidor.

Los presupuestos son topes de seguridad, no mediciones. Se ajustan con los FPS y el tráfico que se anoten en los pasos 51 y 52.

### 10.5 Estado

Las 30 habilidades siguen **«Implementado sin verificar»**. El Arquero está completo en código, con controles automáticos confiables y el guion de QA preparado. **NO-GO para producción** hasta ejecutar la sección 8 en Roblox Studio y en multijugador.

