# Interfaz y administración (Fase 7)

## HUD (`CombatClient`, `Modules/Hud.luau`)

```mermaid
flowchart TB
  subgraph Pantalla
    J[Marco del jugador<br/>arriba izquierda] --- O[Marco del objetivo<br/>arriba centro] --- M[Minimapa<br/>arriba derecha]
    ML[Menú lateral<br/>izquierda] 
    C[Barra de casteo] --- A[Barra de acción<br/>abajo centro]
  end
```

- **Marco del jugador:** retrato del avatar (borde del color del bando),
  nivel, clase, vida (verde), maná (azul) y experiencia (púrpura).
- **Marco del objetivo:** nombre, nivel y vida (rojo enemigo, verde aliado,
  amarillo neutral: un Violeta de por medio). Debajo, hasta 4 **buffs y
  debuffs** con cuenta regresiva (Aturdido, Provocado, Invisible, +X% de un
  stat, Regeneración, Quemadura, Sangrado). El servidor los publica en el
  atributo `Efectos` del modelo (`Nombre|Hasta|B/D;...`), solo cuando cambian.
- **Barra de acción (8 ranuras):** habilidades 1–4, parry (F), poción de vida
  (5), poción de maná (6) y montura (G). Cada una con su tecla, el costo de
  maná o la cantidad de pociones y un **barrido circular** de recarga (dos
  mitades con UIGradient, sin imágenes). En mando: ver «Mando (gamepad)».
- **Barras expandibles (hasta 6):** ver la sección propia, más abajo.
- **Asesino (`AsesinoUI`, provisional):** cinco marcas de combo, estado del
  sigilo con su cuenta regresiva (B; mando R1 + ↓), marcas locales de las
  trampas detectadas (N para desarmar; mando R1 + →). **Minijuego de cerraduras y trampas (`GanzuaUI`):** barra
  con un indicador y ventanas; Espacio, clic o A. Solo dibuja y mide: el
  resultado lo decide el servidor. Ver [asesino.md](asesino.md).
- **Escala:** todo el HUD está diseñado en píxeles para 1280×720 y lleva un
  `UIScale` = tamaño de pantalla × ajuste del jugador.

## Barras expandibles (13/12, `CombatClient`, `Modules/BarrasVisuales.luau`)

La barra de siempre no cambia: 16 habilidades en cuatro bloques (teclas `1 2
3 4`, `Z X C V`, `7 8 9 0`, `Y U H J`) o 4 en las clases básicas, y al final
parry, pociones y montura. Al costado izquierdo (al derecho con «Zurdo»)
hay una columna chica:

| Control | Qué hace |
| --- | --- |
| **+** | Muestra una barra más encima (hasta 6 en total, contando la de siempre). |
| **−** | Oculta la última barra extra **sin borrar sus tarjetas**: con + vuelve igual. |
| **n/6** | Cuántas barras se ven. |
| **✎** | Abre el editor de tarjetas (solo aspecto). |

- **Filas 2 a 6:** 16 tarjetas cada una, en el orden que quieras y de
  cualquier categoría; una habilidad se puede repetir. No tienen teclas: se
  usan con clic o toque. Cada tarjeta lanza la habilidad por la vía de
  siempre (`UsarHabilidad`); la recarga es de la habilidad, así que una
  tarjeta repetida muestra el mismo contador y nunca cobra dos veces.
- **Equipar ≠ acomodar.** ⚙ Habilidades (K) sigue siendo lo que **equipa**
  (lo que el servidor deja lanzar). El editor ✎ solo decide **dónde se ve**
  cada tarjeta. Una tarjeta de algo no equipado se ve apagada y dice «No
  equipada»: no se pide al servidor y, si se pidiera, se rechaza. Al volver
  a equiparla, vuelve a funcionar en el mismo lugar.
- **La fila 1** también recuerda posiciones: se puede **reordenar dentro de
  cada bloque** (un bloque solo admite su categoría) y quitar una tarjeta que
  ya no esté equipada. Lo equipado siempre aparece en su bloque: lo nuevo
  ocupa el primer lugar libre (o el de una tarjeta no equipada).
- **Editor ✎:** tocar una tarjeta la elige; tocar otra las intercambia; con
  una tarjeta de una fila extra elegida, tocar una habilidad de la lista la
  pone ahí, o «Vaciar». La lista (siempre visible en el editor) muestra cada
  habilidad de la clase con su estado: equipada / no equipada, categoría y
  recarga. Editando, tocar o arrastrar una tarjeta **nunca** la lanza.
- **Casillas:** las 16 de cada barra desplegada se ven siempre (fondo oscuro
  semitransparente, borde gris tenue, esquinas redondeadas). Fuera del
  editor, las vacías no toman clics (se puede elegir objetivo detrás);
  editando muestran un «+».
- **Arrastrar y soltar (editor ✎):**

  | Arrastre | Resultado |
  | --- | --- |
  | Tarjeta → casilla vacía | La mueve. |
  | Tarjeta → casilla ocupada | Las intercambia. |
  | Tarjeta → la misma casilla | Nada. |
  | Barra 1 → barra 1, mismo bloque | Reordena (sin cambiar lo equipado). |
  | Barra 1 → otro bloque, o barra 1 ↔ barras 2–6 | No permitido (rojo, aviso). |
  | Barras 2–6 entre sí | Libre, cualquier categoría. |
  | Lista → casilla de las barras 2–6 | La pone (reemplaza lo que había; se puede repetir). |
  | Lista → barra 1 | No permitido: lo equipado se elige en ⚙. |
  | Soltar fuera de toda casilla | Se cancela. |

  Mientras se arrastra: una tarjeta flotante con el nombre y el color de la
  rareza sigue al cursor o al dedo; la casilla de origen queda marcada en
  amarillo; los destinos válidos se iluminan en verde y la casilla de abajo
  se pone verde (válida) o roja (no permitida). Hace falta moverse 8 píxeles
  para que un clic sea arrastre. Al acercarse al borde del contenedor de las
  barras, se desplaza solo. Lo cancelan: cerrar el editor, cambiar de clase,
  morir, perder el foco de la ventana, un toque interrumpido o que lleguen
  barras nuevas del servidor. La validez es la misma regla que aplica el
  servidor (`BarrasVisuales.Arrastre` usa `Aplicar`); soltar pide por
  `BarraVisualEditar` y la tarjeta cambia de lugar cuando llega lo guardado.
  Si el servidor lo rechaza, todo queda como estaba. Las tarjetas no
  equipadas se pueden acomodar pero siguen sin poder usarse.
- **Summoner:** su fila 1 la arma la entidad invocada (no se edita). En las
  filas extra no entran las invocaciones (van por su selector), y las
  tarjetas de un arquetipo que no está invocado se ven apagadas.
- **Guardado:** cada cambio lo valida y guarda el servidor en tu perfil, por
  clase (`BarraVisualEditar`; ver [red-y-seguridad](red-y-seguridad.md)).
  Cambiar de clase conserva el diseño de cada una. La pantalla cambia
  cuando llega lo guardado, sin adelantarse.
- **Ubicación:** las filas extra crecen hacia arriba, alineadas con el
  bloque de habilidades (no con las utilidades); el botón ⚙, el aviso del
  mando y la barra de casteo suben con ellas. Si no entran (pantalla chica,
  escala grande), el contenedor tiene alto máximo y se desplaza. En táctil
  van como una grilla de 4 columnas encima del bloque de botones, con el
  mismo tope y desplazamiento.
- **Mando:** no hay teclas nuevas ni se pisan R1, L3, las barras I–IV, el
  mapa, el sigilo, las acciones del Summoner o del Bardo, el parry, las
  pociones ni el chat. Con el editor abierto, el foco va por
  `GuiService.SelectedObject`, A elige y B suelta la selección o cierra.
  No hay arrastre con mando (no hay cursor): A en una tarjeta y A en otra
  las intercambia; A en una casilla de las barras 2–6 y A en la lista la pone.
- **Sin animación** al desplegar (era opcional; queda anotado).

### Guion de Studio de las barras expandibles (pendiente: nada de esto se ejecutó)

Preparar: dos cuentas de prueba (A con Chatarrero o Asesino, B con una clase
básica), Studio a 1280×720 y otra prueba en ultrawide.

1. A nuevo (perfil sin el campo): la barra de siempre, idéntica a antes (16 tarjetas, teclas, recargas circulares, costos, rarezas y las 4 utilidades); «1/6»; sin «−».
2. Pulsar + cinco veces: aparecen las filas 2..6 hacia arriba, «6/6»; el sexto + no hace nada (y si se forzara, el servidor responde «Ya tenés las 6 barras»).
3. La barra 1 no se movió; el botón ⚙ Habilidades (K), el aviso del mando y la barra de casteo quedaron encima de las filas, sin taparse.
4. ✎: los huecos de las filas extra se ven grises con «+». Poner en la fila 2 tres habilidades distintas y una repetida dos veces.
5. Usar la repetida desde la fila 1: las tres tarjetas muestran el mismo contador; usarla desde la fila 2 en recarga: el servidor la rechaza y no cobra.
6. Intercambiar dos tarjetas de la fila 2 con la fila 4; mover una a un hueco; vaciar una: las demás no cambian.
7. Fila 1: intercambiar dos del bloque I (las teclas 1 y 2 ahora lanzan lo intercambiado); intentar llevar una del bloque IV al I: se rechaza con aviso.
8. − de 6 a 1: no se borra nada; + hasta 6: cada tarjeta vuelve a su botón exacto.
9. Salir y volver a entrar: mismo número de barras y cada tarjeta en su botón.
10. ⚙ Habilidades: desequipar una que está en la fila 1 y en la fila 3: queda en su lugar, apagada, «No equipada»; clic: aviso y ningún pedido de combate. Re-equiparla: vuelve a funcionar en el mismo lugar.
11. Cambiar de clase (Studio) a la de B y volver: cada clase conserva su diseño; un pedido en vuelo durante el cambio se descarta con aviso.
12. Summoner: invocar una entidad, poner sus habilidades en la fila 2, invocar otra: las de la primera se ven apagadas; las invocaciones no aparecen para poner en tarjetas.
13. Mando: con el editor cerrado, X Y B ↑, R1 + X/Y/B/↑, R1 + ↓/→, R1 solo (mapa), L1, L3, R3 y la cruceta funcionan como antes. Con el editor abierto: foco con la cruceta, A elige, B suelta/cierra; nada se lanza.
14. Táctil (emulador): las filas extra como grilla de 4 columnas con desplazamiento; + y − al costado; se puede contraer.
15. «Zurdo» y escala 0,85 / 1,3: los controles cambian de lado sin tapar la montura; las filas respetan el alto máximo y se desplazan.
16. 6 filas y 96 tarjetas: abrir y cerrar el editor 20 veces y cambiar de clase 10 veces; en la consola del desarrollador, la memoria de la interfaz no crece y no hay errores; ningún DataSync por frame (solo al confirmar un cambio).
17. Dos clientes: A edita sus barras; B no recibe ningún DataSync de A.
18. Regresión: Bardo (Cantos y Bailes desde las filas 1 y 2), Arquero (tensión del arco desde una tarjeta extra: tensa y suelta), Asesino (sigilo B y N), Chatarrero, Buffer, Druida y una clase básica.

Casillas visibles y arrastrar y soltar (agregados el 13/12, sin ejecutar)

19. Con 3 barras y el editor cerrado: las 16 casillas de cada fila se ven (vacías en gris oscuro); clic sobre una vacía con un enemigo detrás lo selecciona (no se come el clic).
20. Mouse, editor abierto: arrastrar una tarjeta de la barra 2 a una vacía: aparece la tarjeta flotante con nombre y borde de rareza, el origen en amarillo, los destinos en verde; al soltar, la tarjeta aparece en el nuevo lugar al llegar lo guardado.
21. Arrastrar sobre una ocupada: se intercambian. Soltar en la misma casilla: nada. Un clic corto (menos de 8 px) elige, no arrastra.
22. Barra 2 → barra 6 (con 6 barras): funciona; con la 6 oculta no aparece como destino.
23. Barra 1: arrastrar dentro del bloque I reordena (las teclas 1–4 lanzan lo nuevo); hacia el bloque IV o hacia una barra extra: rojo y aviso, nada cambia.
24. Desde la lista: arrastrar una habilidad a una casilla de la barra 3 (la pone), a una ocupada (la reemplaza) y a otras dos casillas (se repite); a la barra 1: rojo y aviso. Las copias muestran la misma recarga al usarla.
25. Una tarjeta no equipada se arrastra y se acomoda, pero sigue apagada y no se lanza.
26. Soltar fuera de las barras: se cancela sin pedido. Durante un arrastre: cerrar con ✎ o la X, cambiar de clase, morir y Alt+Tab cancelan; no queda ninguna tarjeta flotante ni velo verde/rojo.
27. Con el servidor rechazando (p. ej. otra ventana cambió las barras): aviso «Tus barras cambiaron» y todo queda como estaba.
28. Táctil (emulador o tablet): arrastrar con el dedo; la cámara no gira; con 6 barras y escala grande, acercarse al borde del contenedor lo desplaza; levantar el dedo fuera cancela.
29. Mando: con el editor abierto, A en una tarjeta y A en otra intercambia; A en una casilla de la barra 2 y A en la lista la pone. Ningún botón de combate cambió.
30. Editar (tocar, arrastrar, soltar) nunca lanza una habilidad ni gasta maná.
31. Salir y volver a entrar: cada tarjeta en su casilla.
32. Fugas: 50 arrastres seguidos y abrir/cerrar el editor 20 veces; en la consola, `ArrastreTarjetasUI` sin hijos al terminar y la memoria de la interfaz estable.
33. Comprobar que la casilla resaltada coincide con la que está bajo el cursor en PC, con la barra superior de Roblox visible (desfase del inset).

## Ajustes de interfaz (panel Personaje)

| Ajuste | Opciones | Campo del perfil |
|---|---|---|
| Mano | Diestro / **Zurdo** | `Ajustes.Zurdo` |
| Tamaño | Chico 0,85 · Normal · Grande 1,15 · Enorme 1,3 | `Ajustes.EscalaUI` (0,75–1,3) |
| Números de daño y cura | Mostrar / Ocultar | `Ajustes.TextosCombate` |
| Minimapa | Mostrar / Ocultar | `Ajustes.Minimapa` |
| Guerra de Arquitectos | Participar / **Ignorar** | `Ajustes.IgnorarGuerra` |

Con **Ignorar**, el jugador no entra a ningún equipo de la Guerra, no ve el panel de la partida ni recibe sus
avisos. Al volver a "Participar" se lo asigna a un equipo de nuevo. En el mismo panel se elige el **bando**
(Violeta, Rojo o Azul; ver [bandos](bandos.md)).

**Zurdo** espeja el HUD: el menú lateral pasa al borde derecho, el minimapa a
la izquierda y el marco del jugador a la derecha. En pantallas táctiles la
barra de acción es un bloque de 4×2 del lado de la mano hábil (derecha, o
izquierda con Zurdo). Son campos opcionales: no cambia la versión de datos.

## Números flotantes (`CombatEffectsClient`)

Físico blanco, mágico azul/púrpura, crítico dorado con rebote, cura verde con
"+", estados naranjas y "¡FALLO!" / "¡ESQUIVADO!" en gris (ver esquiva y fallo
en [combate](combate.md)). Todo en el cliente; se apagan con el ajuste.

## Minimapa (`MinimapaUI`, `Modules/Radar.luau`)

**Radar 2D por coordenadas**, no ViewportFrame: un ViewportFrame tendría que
clonar el mapa y dibujarlo en 3D una segunda vez; el radar solo mueve puntos de
interfaz y con muchos jugadores cuesta casi lo mismo.

- Arriba a la derecha (izquierda con Zurdo), con **marco metálico** y remaches.
  El disco es un `CanvasGroup` con `UICorner` al máximo: es lo que de verdad
  recorta en círculo (`ClipsDescendants` solo no recorta esquinas redondeadas).
- **Gira con la cámara**; la flecha del centro es tu personaje. Debajo: zona
  (atributo `Zona` de Workspace), coordenadas X/Z y servidor.
- Se dibuja en cada frame (`RenderStepped`). Buscar entidades es lo caro, así
  que `Radar` rehace la lista cada 0,5 s y por frame solo se leen posiciones.
- Zoom con + y − (radios de 60, 120, 240 y 480 studs). El botón M abre el mapa.

| Punto | Qué es | De dónde sale |
|---|---|---|
| ● azul con borde | Tu grupo (pegado al borde si está lejos) | Jugadores con tu mismo atributo `GrupoId` |
| ● rojo | Enemigos | Modelos de `Workspace.Enemigos` con Humanoid vivo |
| ◆ rojo grande | Élites y jefes | Lo mismo, con el atributo `Elite = true` |
| ! amarillo / ? gris | NPC de misión | Tag `NpcMision` (el signo lo pone `MisionesUI`) |
| ■ amarillo | Recursos (vetas y plantas) | Tag `NodoRecoleccion` |
| ✦ amarillo | Restos del Spoil del Chatarrero | Tag `RestosSpoil` |
| ◈ violeta | Portales | Tag `Portal` |
| · gris | Estaciones y Casa de Subastas | Tags `EstacionCrafteo`, `CasaSubastas` |
| NPC de servicio | Punto celeste con su número (tag `NpcServicio`) |
| Piedra de viaje rápido | Rombo violeta (tag `PiedraTeleport`); en el mapa del mundo, azul si está activada y gris si no |

Para que algo aparezca en los mapas alcanza con respetar esa carpeta, esos
tags (CollectionService) y esos atributos. Toda la interfaz se crea por código
dentro de `PlayerGui`: no hay que armar nada en `StarterGui`.

## Mando (gamepad)

Desde el 11/12 las cuatro barras se usan con mando, con **R1 como
modificador**. No es el menú radial de L3 (que no se restaura): L3 sigue
siendo la montura.

| Botón | Sin R1 | Con R1 apretado |
| --- | --- | --- |
| X · Y · B · ↑ | posiciones 1–4 de la **barra activa** | elegir la barra **I · II · III · IV** |
| ↓ | mochila | acción de clase 1 (Asesino: Sigilo · Summoner: abre/cierra el selector · Bardo: nada desde el hito L) |
| → | poción de maná | acción de clase 2 (Asesino: desarmar trampa/UNTRAP, solo con una detectada · Summoner: abre/cierra las órdenes · Bardo: corta la Danza de la Muerte) |
| ← | poción de vida | nada (tampoco toma la poción) |
| R1 solo | — | **mapa**, al **soltar**, y solo si no se usó ninguna combinación |
| L1 · L2/R2 · L3 · R3 | parry · objetivo · montura · mira (sin cambios) | sin cambios |

- La barra activa es **solo de este cliente**: no cambia el equipamiento ni
  las recargas guardadas, y cada uso sigue siendo `UsarHabilidad`, que valida
  el servidor. El editor de habilidades (⚙ / K) es el mismo: 4 por barra,
  elegidas entre las habilidades de esa barra.
- La barra activa se marca con un borde dorado y los botones X Y B ↑ en sus
  ranuras; arriba de la barra, una línea dice cuál es y cómo cambiarla. Solo
  se muestra si lo último que se usó fue el mando. Las demás barras quedan
  visibles como referencia.
- Las habilidades del arco que se tensan se tensan al apretar y se sueltan al
  soltar el **mismo** botón, aunque en el medio se cambie de barra.
- Con el chat escribiendo, una interfaz navegándose con el mando o el menú de
  Roblox abierto, los botones son de la interfaz. Si el mando se desconecta o
  la ventana pierde el foco, se cancela lo que estaba apretado y soltar R1
  después no abre el mapa.
- Las interfaces que toman botones a prioridad alta siguen ganando: B cierra
  la mochila, X golpea en el minijuego de recolección. Una posición vacía de
  la barra activa deja pasar el botón (no se lo come a un ProximityPrompt
  cercano); una posición con habilidad lo toma, como antes tomaba X/Y/B/↑ la
  barra I. Si un prompt y una habilidad compiten por el mismo botón es algo
  a comprobar en Studio (paso 66).
- Piezas: `ModificadorGamepad` (máquina de estados pura, con pruebas en
  `tests/gamepad-barras.spec.luau`), `ControlesGamepad` (acciones de clase por
  clase; la regla estática 14 exige que existan en el servidor y que solo
  CombatClient enlace R1), `AccionesClaseCliente` (disponibilidad local, la
  marca la interfaz de la clase) y la sección «Mando» de `CombatClient`.
- **Sin probar en un mando real**: pasos 56 a 66 de
  [arquero.md](arquero.md) §8.

## Bardo y Bufón (`BardoBufonUI`, hito H)

Panel del Bardo (informativo: Cantos = defensa, Bailes = ataque, ambos sin
cambiar de postura desde el hito L; escuela del arma según el servidor,
Danza de la Muerte en curso) y marco «Cantos y Bailes en la Party» visible
para todas las clases, con 120 → 0 s. Dentro del Caos Absoluto (hito K.3) se
invierte el movimiento (teclado, stick del mando, joystick táctil) envolviendo
la `moveFunction` del `ControlModule`; cámara, salto, habilidades, pociones,
chat y menús no cambian; el aviso no captura toques. Detalle en
[bardo-bufon.md](bardo-bufon.md) §4.1 y §3.8. **Sin verificar en Studio.**

## Summoner (`SummonerUI`, hitos H y K)

Columna abajo a la izquierda (a la derecha con «Zurdo»; más arriba en
táctil para no tapar la barra), solo con la clase Summoner. Escala con el
HUD (`Hud.Registrar`). **Implementado sin verificar en Studio.**

- **Estado de la entidad (K.3):** nombre, nivel, skin, vida y maná con
  barras, lo que está haciendo la IA (y si va por ruta), la orden, el
  objetivo, la distancia al dueño, hasta 6 efectos con su cuenta regresiva
  y el ciclo («Invocando…», «Reemplazando…», «Sin entidad»). Todo viene del
  servidor por `EstadoInvocacion` (foto al crear o reemplazar, cambios cada
  0,5 s como mucho, fin al retirar o morir); el panel descarta lo que sea de
  otra entidad o de una generación vieja, así que una respuesta tardía de la
  anterior no vuelve a aparecer. Al abrirse pide la foto (`PedirEstado`).
- **Selector** de invocaciones (Física, Mágica, Buffer, Debuffer), fuera de
  las barras: `UsarHabilidad` con el índice 1–4 del catálogo.
- **Órdenes** por `AccionClase`. «Atacar» y «Def. aliado» usan el objetivo
  seleccionado; el clic con mira (`CombatClient`) da «Atacar» a lo que esté
  bajo la mira y nunca usa la habilidad 1.
- **Transferencia Vital:** botón del modo (dar vida / sacrificar).
- **Apariencias (K.4):** ventana con la skin efectiva de cada entidad y las
  demás (las de arte pendiente, bloqueadas). Elegir manda `ElegirSkin`; el
  servidor valida la cercanía al Gran Maestro, la clase y la skin.
- **Barras:** las arma la entidad invocada (`SummonerConfig.BarrasDerivadas`);
  sin botón ni ventana de edición (K).
- **Mando (K.2):** R1 + ↓ abre o cierra el selector y R1 + → las órdenes
  (ranuras de tipo `Interfaz` en `ControlesGamepad`; abrir no ejecuta
  nada). Con un panel abierto: cruceta o stick mueven el foco (borde
  dorado), **A** confirma (una vez por pulsación), **B** cierra; arriba se ve
  qué hace cada botón. R1 + ↓ / → alternan entre los dos paneles. Mientras
  hay uno abierto, `InterfazModal` hace que `CombatClient` no use
  habilidades, no cambie de barra y no abra el mapa al soltar R1; X e Y no
  hacen nada. Se cierra solo al desconectar el mando, perder la ventana el
  foco, abrirse el menú de Roblox, otra interfaz tomar el mando o dejar de
  ser Summoner. La navegación la decide `PanelGamepad` (puro, con pruebas).
  El servidor valida y limita igual cada pedido. El menú radial de L3 no se
  restauró y el Asesino no cambió.

## Mapa del mundo (`MapaMundoUI`)

- **M** (en el mando, R1 tocado y soltado sin combinación) o el botón M del
  minimapa lo abren y lo cierran; el
  botón **X** de arriba a la derecha lo cierra. Empieza cerrado.
- `ScreenGui "MapaMundoUI"` (`ResetOnSpawn = false`, `DisplayOrder = 50`) →
  `Frame "MarcoMapa"` (pergamino con borde de metal, 70% × 70%, centrado) →
  `TextLabel "Titulo"`, `TextButton "BotonCerrar"`, `ImageLabel "Lienzo"`
  (el mapa, siempre cuadrado) con `TextLabel "Pin"`, y `TextLabel "Pie"`.
- El pin muestra tu posición y hacia dónde mirás en tiempo real. También se
  ven portales, NPCs de misión, estaciones, élites, restos y tu grupo.
- **Cuenta mundo → mapa** (`aMapa`), con el norte (−Z) arriba:
  `u = (x − Centro.X) / Tamano + 0,5` y `v = (z − Centro.Z) / Tamano + 0,5`.
  `u` y `v` van de 0 a 1 y son la posición en escala dentro del Lienzo.
- `ZoneConfig.Mapas[zona] = { Centro, Tamano, Imagen }` define el cuadrado del
  mundo que entra en el mapa. `Imagen` es opcional (`rbxassetid://...` de una
  vista cenital cuadrada); sin imagen se dibuja un pergamino con cuadrícula.
  Hoy solo está cargada la zona de pruebas: sumá una entrada por zona real.
- El seguimiento de misiones y el panel de mazmorra están en y = 0,37 para no
  tapar el minimapa.

## Panel de administración (`AdminManager`, `AdminUI`)

- **Quién es admin** lo decide solo el servidor: el creador (o el dueño del
  grupo dueño del juego), `ConfigServidor.Admins` y, en Studio, quien prueba.
  El atributo `Admin` solo muestra el botón "🛡 Admin"; cada acción se vuelve
  a validar, con límite de 5 acciones cada 2 s.
- **Moderación:** ir hacia un jugador, traerlo (con gracia del anti-cheat),
  expulsar con motivo, **banear para siempre** y desbanear por UserId. El
  baneo usa `Players:BanAsync` (todo el juego, incluye cuentas alternativas) y
  además queda en el DataStore `Baneos` (`Baneos_Studio` en Studio), que se
  revisa al entrar. No se puede banear ni expulsar a otro admin.
- **Diseño de juego:** dar oro, dar ítem por id (cantidad o rareza fija),
  ver inventario y equipo, revivir, e invocar un RaidBlox de prueba 30 studs
  adelante (no reaparece al morir; falla si ya está vivo).
- **Registro:** cada acción se escribe en la consola del servidor y, si
  `ConfigServidor.WebhookAdmin` tiene una URL, se manda a Discord (cola de 50,
  una cada 2 s, sin menciones).

### Webhook de Discord

Discord bloquea los pedidos que salen de Roblox, así que hace falta un
**proxy de webhooks**: creá el webhook en tu canal privado (Configuración del
canal → Integraciones → Webhooks), tomá su URL y cambiá el dominio
`discord.com` por el del proxy que uses. Pegala en
`ConfigServidor.WebhookAdmin` (vive en el servidor: los clientes no la ven) y
activá **Permitir solicitudes HTTP** en Configuración del juego → Seguridad.

## Avisos y Guerra (estilo HUD)

- **Avisos** (`Modules/Avisos.luau`): pastillas con franja e ícono del color
  del tipo (Info, Error, Oro, Zona, Guerra), debajo del centro de la pantalla.
  Máximo 4 a la vez; un mensaje repetido se junta en uno con "×N". Escalan con
  el HUD. **Ocupan la franja desde y = 0,6 hacia abajo, 520 px de ancho, y se
  dibujan por encima de todo** (`DisplayOrder` 900): ninguna ventana con la que
  el jugador tenga que interactuar va ahí. Ya pasó con la barra del minijuego de
  recolección, que estaba en 0,68 y quedaba tapada por el aviso del golpe
  anterior; se movió a 0,42.
- **Barras de RaidBlox:** debajo del marco del objetivo.
- **Construcción** (`ConstruccionUI`): lista de piezas, vista fantasma que
  sigue al mouse (R gira, Q/E suben y bajan), modo sacar y el menú de semillas
  de los canteros ([parcelas](parcelas.md)).
- **Personaje**: además de clase, bando y género, ahí se elige la
  [raza](razas.md) (la primera vez gratis).
- **Parcelas** (`ParcelasUI`): pestañas por barrio, lista con el estado de cada
  parcela y panel para comprar, pagar el alquiler, dar permisos, renombrar,
  fusionar y abandonar ([parcelas](parcelas.md)).
- **Juegos del Crupier** (`JuegosUI`): ventana con el tablero de runas o de
  cartas; cerrarla termina la partida ([juegos](juegos.md)).
- **Arena** (`ArenaUI`): cartel arriba al centro. En cola muestra el modo, el
  rango con el rating y cuánto llevás esperando, con un botón para salir. En
  partida muestra la ronda, el marcador de rondas, cuántos quedan en pie de
  cada lado y el tiempo de la fase. Detalles en [arenas](arenas.md).
- **Guerra de Arquitectos** (`GuerraUI`): panel debajo del minimapa (mismo
  lado) con la fase y el reloj (rojo en el último minuto) y una tarjeta por
  reino: etapa, barra, lo que falta de cada recurso (🪵 🪨 ⛓) y el almacén.
  Tu reino lleva borde dorado. Lo que cargás va en una pastilla arriba de la
  barra de acción (naranja si está lleno).
