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
| Mutaciones | `tools/mutaciones-geometra.py` | 15 mutantes: 14 muertos (incluidos «Simetría ajena borrada» y «Simetría sin tope»); «reembolso doble» es equivalente (ver §10) |
| Motor de Roblox | `tools/qa-studio/ejecutar.ps1 -Solo Geometra` | ver abajo |

`CombatManager.CobrarCompuesto` no tiene prueba pura (el motor no carga fuera de Roblox):
la cubre la QA en el motor (GEO-RAP-01…04).

### Motor de Roblox — cierre funcional (Studio, 20/12, noche)

Dos suites automáticas por los remotes reales del jugador (`UsarHabilidad`, `AccionClase`).
Son ejecuciones reales en el motor; **no** reemplazan a una persona con mouse, dedo o mando.

**Un jugador** (`ejecutar.ps1 -Solo Geometra`, última corrida 23:16 con el código final
`de2163d`: **140 aprobados, 0 fallas, 1 pendiente, 5 observados, 0 errores del servidor**;
informe `raidblox-qa\informe-paladin-20261220-231650.txt` en la PC de QA). El objetivo ya no es un muñeco: es un
enemigo **real** de `EnemyManager.Crear` (R15 con Humanoid, `HumanoidRootPart` colisionable,
sin anclar, red del servidor; sin agro y con WalkSpeed 1 para que la ralentización se vea).
Cada técnica corre **dos veces** (espada → runa física, báculo → runa mágica) y se mide:

- maná descontado (mínimo frame a frame) y recarga puesta contra la ficha;
- el **efecto observable**: daño (mayor caída de vida vista), Sangrado/Inmóvil/Aturdido/
  Silenciado/Descomposición en los `Efectos` del objetivo, ralentización en su `WalkSpeed`,
  reducción del daño recibido (golpe de 100 por escuela contra una base), escudo, potencia
  (daño de 100 infligido contra una base), desplazamiento del Geómetra o del objetivo,
  nodos/conexiones/figuras/muros, Lectura publicada, flechas reales frenadas por la Refracción
  y la Aceleración física en el motor.

| Resultado | Casos |
|---|---|
| Las 30 × 2 runas: costo y recarga | 60 aprobados: 56 con maná y recarga = ficha (2/3/120/600/1200 s, a −0,05/+0,6 s) y 023/027 que rechazan sin cobro sin otro jugador (su activación va en la suite multijugador) |
| Efecto observable por SkillId y variante | 55 aprobados (las 28 activables × 2, menos 024 mágica) |
| 024 mágica (casteo más rápido) | **PENDIENTE**: el motor no expone la velocidad de casteo; la cubre la prueba pura |
| GEOMETER_007 con el enemigo real | empuje físico 8,0 studs (ficha 8), atracción mágica 5,0 (= distancia − 2), pared detrás (rechazo «No hay lugar», sin cobro, no atraviesa), plataforma alta de 4×4 (rechazo, sigue arriba), inmune al empuje y jefe (rechazo «No se lo puede mover», sin cobro), otra instancia (rechazo sin cobro), sin maná y en recarga (nada se mueve ni se cobra), limpieza (quieto, sin anclar, sigue desplazable): 10 de 10 |
| Construcción rápida | costo 84 = 6 × (8 + 6); solicitud repetida, cargas hostiles (forma inexistente, NaN, basura, giro infinito, fuera del mapa) y sin maná: nada se construye ni se cobra |
| Seguridad | NodeId/ShapeId falsificados en la selección: sin efecto; dos pedidos del Colapso en el mismo instante: un cobro, una figura consumida |
| Recargas largas | 600/1200 s siguen tras morir y tras cambiar de clase y volver |
| Limpieza | morir y cambiar de clase: 0 nodos, 0 conexiones, 0 figuras, 0 piezas en el mundo |
| Arma y panel | arco: sin runa; báculo: runa mágica; panel visible con conteos |

**Cinco jugadores** (`ejecutar-multi.ps1 -Solo Geometra -SinMenu`; A Paladín, B Chatarrero
fuera de la Party, C aliado que cae, D Geómetra, E compañero y por momentos segundo
Geómetra): **38 de 38 aprobados** en tres corridas; la última con el código final `de2163d`
(`raidblox-qa\informe-multi-20261220-232108.txt`). Regresión del motor compartido: la suite del Paladín
con cinco jugadores (la que ejercita Alas de Custodia, que usa `Desplazamiento`) dio 37/0
con el código final; la completa de un jugador también dio 156/0 con el código final (`bcf3e07`,
`raidblox-qa\informe-paladin-20261220-233034.txt`). Una corrida intermedia tuvo una falla
intermitente en PALADIN_022-Inevitable que no se repitió.

| Técnica | Casos aprobados |
|---|---|
| 023 Simetría | reserva publicada = base + factor × stat (227 física, 182 mágica); la física no toma magia y la mágica sí; el Geómetra comparte la reserva; agotamiento (228 absorbidos de 227, redondeo, y después 0); 8 golpes en el mismo frame: nunca más que la reserva; fuera de la Party y otra instancia: rechazo sin cobro; a más de 40 studs no absorbe; dos Geómetras sobre el mismo aliado (una sola reserva) y muere el primero: sigue la del segundo; muerte del aliado, vencimiento a los 15 s, cambio de clase y desconexión del Geómetra: la reserva se va |
| 027 Ascensión | hexágono válido con un caído y con dos (un personaje cada uno, nunca dos cargas a la vez, la figura se consume, un cobro); ventana del coordinador 120 s; recarga de 1200 s tras morir y cambiar de clase; triángulo, caído fuera del área, otra Party, otra instancia y ventana vencida: rechazo sin cobro; el Paladín y el Chatarrero piden la misma caída durante el casteo: «Otro ya lo está resucitando», un solo personaje; la ventana vence a mitad del casteo y la reserva tomada antes termina; extensión a 150 s (+30, Guardia de los Caídos) con tiempo simulado: sin extensión rechaza, con extensión resucita; figura destruida, Geómetra interrumpido y derrota de la instancia durante el casteo: nadie vuelve, sin cobro neto, ningún reembolso doble (saltos de maná contados frame a frame); dos Geómetras compiten: cobra uno; un caído se desconecta a mitad del casteo: el otro vuelve y se cobra una vez |
| 007 en PvP | Rojo contra Azul fuera de zona PvP: rechazo sin cobro; en zona PvP: empuja 8 studs |

Tiempo simulado: para la ventana de 120/150 s se corrió 125 s hacia atrás la hora de la
caída (no se esperaron dos minutos); el resto corre en tiempo real.

Hallazgos de esta QA, corregidos:

1. **Simetría: la muerte de un Geómetra borraba la reserva de otro.** Si dos Geómetras la
   lanzaban sobre el mismo aliado, al morir o irse el primero se borraba también la del
   segundo. Ahora solo se borra la reserva que sigue siendo la suya. Prueba pura nueva (la
   detecta) y caso multijugador.
2. **El sangrado se veía como «Veneno».** `publicarEfectos` muestra como Sangrado los tipos
   que empiezan con «Sangrado» (`docs/combate.md`).
3. **`Desplazamiento.LugarSeguro` rechazaba destinos llanos con cuerpos de 6 studs o
   más** (el Geómetra con báculo, según la pose): la caja del cuerpo se centraba en la raíz y
   rozaba el piso. Ahora va centrada en la raíz, pero la parte que bajaría del suelo del destino se recorta (subconjunto de la caja anterior: nunca rechaza algo que antes se aceptaba). Un primer intento que la apoyaba en el suelo rompió Alas de Custodia del Paladín en la QA multijugador y se corrigió. Afectaba a todo desplazamiento validado; las suites del Paladín (156/0 y 37/0) pasaron con el arreglo final.

## 10. Limitaciones conocidas (clasificadas, cierre del 20/12)

| Tema | Clase | Detalle |
|---|---|---|
| Muros sin vida estructural | mejora futura | duran su tiempo y mientras exista su conexión; no se rompen a golpes. Funcionan: el físico es sólido, el mágico no frena cuerpos (QA: muro en el mundo en las dos runas) |
| Aceleración del Continuo física | limitación de diseño, decidir con balance | acelera los ataques que el motor reconoce (`AceleracionAtaque` × 0,75 medido en Studio); las técnicas del Geómetra resuelven por su manejador, así que acelera poco al propio Geómetra |
| Aceleración del Continuo mágica | pendiente de observación | `AcelerarCasteo` no tiene lectura pública; en el Geómetra solo la Ascensión (027) tiene casteo. Cubierta por la prueba pura |
| Balance | provisional | `GeometraBalanceConfig`; no se tocó en este cierre |
| VFX | mejora futura | piezas simples en `GeometraConstrucciones` (nodos, conexiones doradas/grises, muros, campos); sin partículas ni sonido. Lo mira una persona (T-020) |
| Festín de los Mil Venenos | interacción entre clases, decide el dueño | el Sangrado Vectorial lleva tipo (para el tope de acumulación) y el Festín de un Asesino de la Party lo puede detonar, igual que el `Sangrado` del Summoner |
| Selección con el mando | mejora futura | «elegir nodo» usa el centro de la pantalla |
| Rangos I–V, pasivas, encantamientos | fuera del alcance | no se implementaron |
| Mutante «reembolso doble» | equivalente, se conserva la defensa | sin la guarda `devuelto`, la Ascensión igual reembolsa una sola vez: el final del lanzamiento reembolsa solo si no quedó ninguna resurrección pendiente (`pendientes == 0`), y `AlTerminar` solo si ya terminó el lanzamiento y es la última; las dos condiciones se excluyen, y un `AlTerminar` repetido deja `pendientes` en −1. La QA multijugador lo confirmó con los saltos de maná (ningún reembolso doble en figura rota, interrupción, derrota y desconexión). La guarda queda por si cambia el contrato del coordinador |

Ningún defecto funcional conocido queda abierto en el código del Geómetra.

## 11. Pendientes (validación funcional)

- **Una persona (T-020):** vista previa con mouse (clic, rueda, cancelar), construcción
  manual y rápida a mano, táctil, mando, escala de la interfaz y resolución, nodos y
  conexiones visibles, figuras suspendidas, muros y campos a la vista, selección y
  cancelación, convivencia con el gestor de ventanas. La suite solo comprueba que el panel
  existe y tiene datos.
- **Persistencia con DataStore:** las recargas de 600 y 1200 s (medidas: 024, 028 y 027) sobreviven a la muerte y al
  cambio de clase en la sesión (Studio). La reconexión y el cambio de servidor necesitan el
  place publicado con DataStore (las suites usan almacenes `_Studio`). Las construcciones no se
  persisten (regla estática 25, y la QA: morir o cambiar de clase deja 0 piezas).
- **024 mágica**: ver §10.
