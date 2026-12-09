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
| 2 | `VolteretaEvasiva` | Pendiente | hito C |
| 3 | `FlechaConmocion` | Pendiente | hito C |
| 4 | `DisparoPreciso` | Implementado sin verificar | 0,8 s de tensión medidos por el servidor; quieto mientras tensa; con ballesta, la recarga de la ballesta |
| 5 | `FlechaPerforanteMenor` | Pendiente | hito C |
| 6 | `DisparoRetroceso` | Pendiente | hito C |
| 7 | `AbanicoTresFlechas` | Pendiente | hito C |
| 8 | `InstintoCazador` | Pendiente | hito C |
| 9 | `FlechaFuegoExplosiva` | Pendiente | hito D |
| 10 | `TrampaRedRaiz` | Pendiente | hito D |
| 11 | `FlechaHieloCongelante` | Pendiente | hito D |
| 12 | `DisparoMultitudinario` | Pendiente | hito D |
| 13 | `FlechaVenenoPersistente` | Pendiente | hito D |
| 14 | `SaltoPendulo` | Pendiente | hito D |
| 15 | `OjoHalcon` | Pendiente | hito D |
| 16 | `FlechaSilenciadora` | Pendiente | hito D |
| 17 | `LluviaFlechas` | Pendiente | hito E |
| 18 | `DisparoPerforanteSupremo` | Pendiente | hito E |
| 19 | `FlechaElectricaCadena` | Pendiente | hito E |
| 20 | `MuroEstacas` | Pendiente | hito E |
| 21 | `ConcentracionZen` | Pendiente | hito E |
| 22 | `FlechaSombraPerseguidora` | Pendiente | hito E |
| 23 | `BalizaMarcaje` | Pendiente | hito E |
| 24 | `DisparoDesarme` | Pendiente | hito E |
| 25 | `GranBombardeo` | Pendiente | hito F |
| 26 | `FlechaJuicioCelestial` | Pendiente | hito F |
| 27 | `DominioDistancia` | Pendiente | hito F |
| 28 | `RafagaMilSoles` | Pendiente | hito F |
| 29 | `OjoCazaDioses` | Pendiente | hito F |
| 30 | `LegadoBosqueEterno` | Pendiente | hito F |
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

**Pendiente de decisión del propietario:** de dónde salen las flechas después
del kit (qué comerciante las vende y a qué precio, o qué receta las fabrica).
No se tocó ningún comerciante: el Herrero General está en validación (T-015).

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

### 5.6 Empuje

El retroceso de 4 studs (006) es una **distancia pretendida**: el servidor
calcula el destino, lo recorta contra paredes con un raycast y mueve por
`AntiCheat.Mover` (hito C). No es el `Empujar.Fuerza` físico de otras clases.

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

## 6. Valores provisionales

Todo lo de `ArqueroConfig.Balance` y los ítems nuevos (`ArcoCorto`,
`BallestaLigera`, `Flecha`, `Virote`) son valores iniciales para poder jugar:
velocidades, gravedad, alcances, precios, daños y maná. No hay AssetIds ni
modelos nuevos: el arco usa el arte que ya existe para las flechas.

## 7. Piezas del hito B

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

## 8. Cómo probarlo en Studio (pendiente, nada de esto está hecho)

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

Hasta que no haya evidencia de esa ejecución, el estado sigue siendo
«Implementado sin verificar».
