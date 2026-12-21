# Geómetra — «Arquitecto Arcano / Maestro de Vectores» (20/12)

Clase `Geometra`, 30 técnicas `GEOMETER_001` … `GEOMETER_030`. Construye nodos, los une
con conexiones y, con figuras cerradas (triángulo, cuadrilátero, hexágono), levanta
campos, muros, controles, escudos y una resurrección. Todo está en la rama
`fase-4-economia`, **sin fusionar y sin publicar**.

> **GEÓMETRA — VALIDACIÓN AUTOMÁTICA EN STUDIO CASI COMPLETA / VALIDACIÓN FUNCIONAL
> PENDIENTE. Producción: NO-GO.** Las 30 corrieron en el motor de Roblox (cierre funcional
> del 20/12, §9): un jugador (`ejecutar.ps1 -Solo Geometra`, las dos runas con efecto
> observable) y cinco jugadores (`ejecutar-multi.ps1 -Solo Geometra -SinMenu`: 007 en PvP,
> 023 y 027, 38 de 38). **No es «validado en Studio»:** queda la carrera mágica (003, ver
> §10), la velocidad de casteo de la Aceleración mágica (024, sin lectura en el motor) y todo
> lo que necesita una persona: vista previa con mouse, táctil y mando, escala de la interfaz,
> VFX y reconexión con DataStore (T-020).

## 1. Archivos

| Archivo | Qué hace |
|---|---|
| `Configs/GeometraConfig.luau` | Catálogo de 30 en orden fijo (índices de `UsarHabilidad` 1…30), categorías, manejador por técnica. |
| `Configs/GeometraBalanceConfig.luau` | Todos los números: límites, tolerancias, construcción rápida, nodos móviles y una ficha por técnica (física y mágica). Valores **provisionales**. |
| `Modules/ReglasGeometria.luau` | Matemática pura, la misma en el cliente y el servidor: validación de polígonos, contención, ciclos, paralelas, cruces, runas y estados. |
| `Systems/Combate/PlanoGeometra.luau` | Registro autoritativo (puro) de nodos, aristas y figuras por jugador. |
| `Systems/Combate/GeometraManager.luau` | Los 30 manejadores `GE_*`, colocación en el mundo, campos, muros, desvío de proyectiles, Ascensión, construcción rápida y limpieza. |
| `Systems/Combate/CombatManager.luau` | `CobrarCompuesto` (cobro transaccional de la construcción rápida). |
| `Systems/Combate/ProyectilesManager.luau` | `RegistrarDesvio` (la Refracción frena proyectiles). |
| `StarterPlayerScripts/GeometraUI.client.luau` | Panel y vista previa de la construcción rápida. |
| `Configs/ControlesGamepad.luau` | `AccionesClase.Geometra` (R1 + ↓ / R1 + →). |

No hay un segundo motor de combate ni un segundo coordinador de resurrecciones: el daño,
los controles, los escudos y la amenaza van por `CombatManager.AplicarEfecto`/`DarEscudo`,
y la resurrección por `Resurrecciones` (§7). El Geómetra no llama a `LoadCharacterAsync`, no
fija la vida ni persiste nada (regla estática 25).

## 2. Disponibilidad, barras y recargas

- Las 30 están disponibles sin equipar (4 barras, clave `Geometra`). El servidor decide:
  runa, maná, recarga, objetivo, figura y límites.
- Recargas: I entre 2 y 3 s; II 120 s, III 600 s y IV 1200 s **exactas** (`RecargaExacta`:
  ni talentos ni prisa las acortan) y persistidas por SkillId con el mecanismo vigente
  (`DataManager.SetCooldownLargo`). Una sola recarga por SkillId, sea cual sea la runa.
- Talentos: solo costo y alcance (8, ninguno toca recargas, límites ni potencia).

## 3. Runas duales

El modo lo decide el servidor con el arma **del perfil** (`Equipamiento.ArmaPrincipal`),
nunca con una Tool ni con lo que mande el cliente (`ReglasGeometria.ModoDeArma`):

| Arma | Runa | Escala con |
|---|---|---|
| sin arma, espada, daga, dagas dobles | `PHYSICAL` | Ataque |
| báculo | `MAGICAL` | Poder |
| arco, ballesta, escudo, arma rota | ninguna: no se puede usar ninguna técnica | — |

Las técnicas que activan algo usan la runa del momento. Las de figura usan la runa con la
que **se construyó** la figura (snapshot), aunque después se cambie de arma. El atributo
`GeoModo` la publica para la interfaz.

## 4. Nodos, conexiones y figuras

- **Nodo** (`PlanoGeometra.Nodo`): dueño, habilidad de origen, runa, posición, creación,
  vencimiento (45 s), tipo (estático o móvil), generación, instancia, estado, conexiones y
  política de movimiento. Estados con transiciones explícitas: Colocándose, Activo, Móvil,
  Conectado, Consumido, Expirado, Destruido.
- **Colocación** (`lugarNodo`, servidor): punto válido (Vector3 finito, dentro del mapa),
  alcance (35 + extras), suelo debajo (raycast), no agua, no zonas `SinConstruccion` /
  `SinBarreras`, desnivel ≤ 20 con el Geómetra, no dentro de una pieza (caja de 0,8),
  sin pared en el medio, lejos de puertas. Las construcciones y los personajes no cuentan
  como pared.
- **Conexión** (004): dos nodos propios, vivos, misma instancia y generación, distintos, no
  repetidos, a ≤ 40 studs, sin pared entre ellos.
- **Figura**: al cerrar un ciclo de 3, 4 o 6 nodos se valida (`ReglasGeometria.ValidarPoligono`):
  sin cruces (moño), sin vértices repetidos ni aristas < 3, aristas ≤ 40, desnivel ≤ 6,
  sin tres vértices alineados (seno mínimo 0,12), área entre 12 y 1400 studs² y, si la
  técnica lo pide, convexa. Un ciclo inválido deja la conexión pero no forma figura (aviso
  con el motivo). La contención es real (rayo en el plano XZ más una banda de altura), no
  una caja.
- **Estados de figura**: Válida, Suspendida (un nodo móvil la deformó), En uso (la ocupa un
  campo o una Ascensión en casteo), Consumida, Destruida, Expirada. Una figura se consume
  **una sola vez**; una ocupada no la toma otra técnica.
- **Límites**: 12 nodos, 18 conexiones, 2 figuras, 3 muros y 2 campos por Geómetra
  (Arquitecto del Infinito y el Legado los suben ×1,5, con tope 18/27/3).
- **Nodos móviles** (015): siguen al Geómetra (16 studs/s, a 6 detrás) sin atravesar
  paredes. Si deforman una figura, queda Suspendida y sus campos no pulsan; si vuelve a ser
  válida, se restaura; si una arista se estira de más, se rompe.

## 5. Construcción rápida

`AccionClase("GeoRapida", {Forma, Centro, Giro, Solicitud})`. El servidor:

1. valida la carga (forma conocida, centro finito y en el mapa, giro finito, id de
   solicitud de 1–40 caracteres) y descarta una solicitud ya vista en los últimos 30 s;
2. arma el polígono regular (radio 7/7/8) y valida **cada vértice con las mismas reglas
   que un anclaje manual**;
3. comprueba en seco que la figura entra (`PuedeConstruirRapida`);
4. cobra con `CombatManager.CobrarCompuesto`: exactamente **n × 001 + n × 004** (maná y
   recarga de las dos, con los mismos talentos que un uso suelto; nunca más barato);
5. construye todo de una vez (`ConstruirRapida`, todo o nada). Si algo fallara después
   del cobro (no debería: no se cede el hilo), reembolsa cada uso.

## 6. Las 30 técnicas

| # | Técnica | Necesita | Física | Mágica |
|---|---|---|---|---|
| 001 | Punto de Anclaje | punto | nodo | nodo |
| 002 | Vector Cortante | enemigo o nodo propio | línea de daño + sangrado (+20 % si termina en nodo) | línea de daño |
| 003 | Desplazamiento Vectorial | dirección | dash + reducción física | dash + reducción mágica |
| 004 | Conexión de Vértices | nodo seleccionado + otro | conexión | conexión |
| 005 | Corte Tangencial | enemigo | daño + sangrado | daño + lentitud |
| 006 | Runa de Estabilidad | — | reducción | reducción + escudo |
| 007 | Impulso de Coordenadas | enemigo desplazable | empuja | atrae hacia un nodo |
| 008 | Lectura del Plano | — | cierres posibles, +10 alcance y +8 arista por 3 usos | ídem |
| 009 | Triángulo de Convergencia | triángulo | daño adentro, consume | daño + inmovilizar, consume |
| 010 | Muralla de Vectores | conexión ≤ 24 | muro sólido 12 s | barrera de energía 10 s (no frena cuerpos) |
| 011 | Cuadrilátero de Protección | cuadrilátero | campo: reducción a la Party de adentro | reducción + escudo |
| 012 | Prisma de Contención | enemigo | control | control |
| 013 | Intersección de Filos | dos conexiones que se crucen | daño en los cruces (una vez por enemigo) | daño + silencio |
| 014 | Runa de Descomposición | enemigo | −20 % defensa física | −20 % defensa mágica |
| 015 | Nodo de Traslación | punto o nodo propio | nodo móvil / traslado + reducción | nodo móvil / traslado (+10 alcance) |
| 016 | Campo de Paralelismo | dos conexiones paralelas | campo de reducción | reducción + lentitud a enemigos |
| 017 | Hexágono de Dominio | hexágono | pulsos de daño | daño + lentitud y debilidad |
| 018 | Ruptura del Plano | punto | área (no atraviesa paredes) | área |
| 019 | Estasis Poligonal | figura | inmovilizar por pulso, tope 4 s por objetivo | lentitud + interrupción |
| 020 | Fortaleza Euclidiana | — | reducción a la Party cercana | escudo |
| 021 | Refracción de Trayectorias | — | frena 6 proyectiles hacia la Party | 8 |
| 022 | Gravedad de los Seis Vértices | hexágono convexo | inmoviliza al entrar + lentitud | atrae (tope 12 studs, nunca jefes) |
| 023 | Simetría de Protección | aliado de la Party | reserva compartida | reserva para los dos |
| 024 | Aceleración del Continuo | — | ataques más rápidos | casteos más rápidos (nunca recargas exactas) |
| 025 | Arquitecto del Infinito | — | límites ×1,5, +8 alcance, +20 % potencia | +10 % y reducción |
| 026 | Colapso de las Dimensiones | cualquier figura | daño ×1,5/×2/×2,8 por forma, consume | ídem + lentitud |
| 027 | Círculo de Ascensión Geométrica | hexágono convexo con caídos | resurrección (§7) | ídem |
| 028 | Dominio Absoluto de las Coordenadas | — | campo circular: daño; control fuerte solo al entrar | ídem |
| 029 | Teorema Final | figuras y conexiones cerca | daño por cada una, tope 3 golpes por objetivo; sin construcción, estalla alrededor | ídem + lentitud |
| 030 | El Legado del Geómetra | — | transformación + reducción a la Party (dos escuelas) | ídem |

Los números exactos están en `GeometraBalanceConfig`. Los campos tienen tope de objetivos
por pulso y de pulsos por objetivo; el control nunca se encadena superponiendo figuras.

## 7. Ascensión (027) por el coordinador

- **Puede** (antes del casteo de 3 s): suelta cualquier intento anterior, elige el hexágono
  convexo, busca caídos de la Party dentro (o a ≤ 4 del borde) con `Resurrecciones.Candidatas`,
  **ocupa** la figura y **reserva** hasta 3 caídas. Si otro (un Paladín) ya reservó, dice
  «Otro ya lo está resucitando» y suelta la figura.
- **Hacer** (al terminar el casteo): revalida la figura (ocupada por la Ascensión, misma
  generación, todos sus nodos vivos). Si se rompió o se deformó, suelta las reservas,
  reembolsa **una vez** y avisa. Si no, llama a `Resurrecciones.Revivir` por cada caída que
  sigue adentro (40 % de vida, 30 % de recurso). Con al menos una resurrección en marcha,
  la figura se consume (una vez). Si ninguna arranca, o terminan todas mal, reembolsa una
  sola vez.
- Un casteo cortado (Hacer nunca llega) suelta sus reservas y la figura al vencer la reserva.

## 8. Interfaz

- **Panel** (`GeometraUI`, a la derecha): runa, nodos/conexiones/figuras con sus límites,
  figuras con estado, runa y segundos que les quedan, Lectura del Plano. Lee los atributos
  `GeoModo`, `GeoConteo`, `GeoFiguras` (vence en hora del servidor), `GeoSeleccion`,
  `GeoCierres` y `GeoLecturaHasta`.
- **Vista previa** de la construcción rápida: fantasmas locales (nunca replican), verde o
  rojo con la misma validación del servidor y el costo.
  - Teclado y mouse: **P** abre/cierra, **L** cambia la forma, **rueda** u **O** gira,
    **clic** confirma, **clic derecho** o **Esc** cancela.
  - Táctil: botones del panel (forma, girar, elegir nodo, construir, cancelar); el centro es
    el medio de la pantalla.
  - Mando: **R1 + ↓** abre/cierra, **A** confirma, **B** cancela, **✚ ←/→** gira, **X**
    cambia la forma, **Y** alterna «elegir nodo»; **R1 + →** suelta la selección.
- Las piezas del mundo (nodos, conexiones doradas si forman figura, grises si están
  suspendidas, muros, campos circulares) viven en `Workspace.GeometraConstrucciones`,
  marcadas `Temporal`, y son un reflejo del plano: nunca la fuente de verdad.

## 9. Pruebas

| Capa | Dónde | Qué |
|---|---|---|
| Reglas puras | `tests/geometra-reglas.spec.luau` | formas válidas y áreas, vértices, degenerados, área mínima y máxima, cruces, cóncavas, alturas, entrada hostil, contención, polígono regular, ciclos, paralelas, cruces, runas, transiciones, paso móvil |
| Registro | `tests/geometra-plano.spec.luau` | límites, nodo ajeno, instancia, generación, consumo único, ocupación, máximo de figuras, vencimientos, construcción rápida todo o nada, nodos móviles, limpieza, ShapeId únicos |
| Catálogo | `tests/geometra-catalogo.spec.luau` | 30 ids en orden, 8/8/8/6, recargas exactas, fichas, manejadores, 027 única resurrección, talentos |
| Servidor real con dobles | `tests/geometra-servidor.spec.luau` | registro, runas, colocación, conexiones, figuras, campos, construcción rápida (costo, solicitud repetida, sin maná, vértice inválido, cargas hostiles, máximo), Ascensión (éxito, fuera, figura rota, nadie vuelve, ninguna arranca, competencia con el Paladín, casteo cortado), limpieza, selección; **matriz con un caso por SkillId** y ninguna técnica con arma inválida |
| Estática | `tests/estaticas.py`, regla 25 | manejadores registrados, sin `LoadCharacter`, sin vida a mano, sin persistencia, perfil solo leído, un caso por SkillId |
| Mutaciones | `tools/mutaciones-geometra.py` | 13 mutantes: 12 muertos; «reembolso doble» es equivalente (la guarda `devuelto` es defensa en profundidad: ningún orden de `AlTerminar` reembolsa dos veces sin ella) |
| Motor de Roblox | `tools/qa-studio/ejecutar.ps1 -Solo Geometra` | ver abajo |

`CombatManager.CobrarCompuesto` no tiene prueba pura (el motor no carga fuera de Roblox):
la cubre la QA en el motor (GEO-RAP-01…04).

### Motor de Roblox (Studio, 20/12, un jugador)

Última corrida: 14:55, **39 aprobados, 1 falla (007, banco de QA), 2 pendientes
(multijugador), 0 errores del servidor**, 76 s. Informe en la PC de QA
(`raidblox-qa\informe-paladin-20261220-145520.txt`).

Por los remotes reales del jugador (`UsarHabilidad`, `AccionClase`), con un muñeco enemigo:
cada técnica se lanzó y se midió el maná descontado (mínimo frame a frame), la recarga
puesta, el daño al muñeco y el plano antes y después.

| Resultado | Técnicas / casos |
|---|---|
| Aprobado: activación real, maná descontado = ficha y recarga puesta = ficha (2/3/120/600/1200 s, a ±0,1 s) | 001–006, 008–022, 024–026, 028–030 (28) |
| Rechazo correcto sin cobro; activación válida pendiente (multijugador) | 023 («Elegí a un aliado de tu Party»), 027 («No hay ningún aliado de tu Party caído dentro de tu hexágono») |
| Pendiente (limitación del banco de QA) | 007: anclado, el muñeco no es desplazable (rechazo correcto «No se lo puede mover»); suelto, su raíz sin colisión atraviesa la plataforma y no hay lugar seguro. Falta contra un cuerpo real |
| Construcción rápida | costo 84 = 6 × (8 + 6), solicitud repetida sin cobro, cargas hostiles sin efecto, sin maná sin construir |
| Arma | arco: sin runa y sin anclar; báculo: runa mágica |
| Limpieza al morir | figura → 0/0/0 y ninguna pieza en el mundo |
| Panel | visible, con runa, conteos y figura |

Hallazgo corregido por la QA: anclar junto a un escalón de 1 stud (el SpawnLocation) daba
«Ese punto está dentro de algo» (la caja de 1×1×1 tocaba el borde); ahora es de 0,8.

## 10. Limitaciones conocidas

- **Muros sin vida estructural:** duran su tiempo y mientras exista su conexión; no se
  rompen a golpes.
- **Selección con el mando:** «elegir nodo» usa el centro de la pantalla.
- **Sin rangos I–V, pasivas ni encantamientos** (fuera del alcance de esta orden).
- **Balance provisional** en `GeometraBalanceConfig`.
- **Aceleración del Continuo (física):** acelera los ataques que el motor reconoce como
  ataques; las técnicas del Geómetra resuelven por su manejador, así que hoy acelera poco
  al propio Geómetra. Decidir con balance real.

## 11. Pendientes (validación funcional)

- 023 y 027 con dos jugadores (`ejecutar-multi.ps1`), incluida la competencia con un
  Paladín por la misma caída.
- 007 contra un enemigo real desplazable (el muñeco de QA no es un cuerpo completo).
- Una persona: vista previa con mouse, táctil y mando; legibilidad del panel; VFX de nodos,
  conexiones, muros y campos; recargas persistidas tras reconectar en el place publicado.
