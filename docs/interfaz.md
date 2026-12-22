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
  amarillo neutral: un Neutral de por medio). Debajo, hasta 4 **buffs y
  debuffs** con cuenta regresiva (Aturdido, Provocado, Invisible, +X% de un
  stat, Regeneración, Quemadura, Sangrado). El servidor los publica en el
  atributo `Efectos` del modelo (`Nombre|Hasta|B/D;...`), solo cuando cambian.
- **Barra principal centrada:** tiene 16 casillas (4 categorías de 4) o 4 en clases básicas. Admite tarjetas de **skills y pociones arrastradas desde la mochila**. No agrega botones fijos de Parry (F), vida (5), maná (6) ni montura (G). Las habilidades conservan teclas, costos y cooldowns; las pociones muestran `xN` (cantidad total en inventario) y usan el cooldown de consumibles. F/L1, 5/6, G/L3 siguen funcionando como atajos independientes; la montura mantiene su botón lateral. En mando: ver «Mando (gamepad)».
- **Barras expandibles (hasta 6):** ver la sección propia, más abajo.
- **Asesino (`AsesinoUI`, provisional):** cinco marcas de combo, estado del
  sigilo con su cuenta regresiva (B; mando R1 + ↓), marcas locales de las
  trampas detectadas (N para desarmar; mando R1 + →). **Minijuego de cerraduras y trampas (`GanzuaUI`):** barra
  con un indicador y ventanas; Espacio, clic o A. Solo dibuja y mide: el
  resultado lo decide el servidor. Ver [asesino.md](asesino.md).
- **Escala:** todo el HUD está diseñado en píxeles para 1280×720 y lleva un
  `UIScale` = tamaño de pantalla × ajuste del jugador.

## Barras expandibles — edición directa (13/12, revisión v2)

**Disposición vigente:** barra principal horizontal centrada (PC) y cuadrícula de 4 columnas centrada (táctil). Muestra habilidades y las pociones que el jugador coloque manualmente desde su inventario; se retiraron los cuatro botones **fijos** de utilidades. No se altera el catálogo de habilidades ni los controles del candado.

**Regla vigente:** **todas las habilidades válidas del catálogo de cada clase están disponibles automáticamente, sin botón «Equipar» ni máximo de 4 por categoría**. Las tarjetas de habilidades se pueden mover entre cualquier casilla válida de las barras visibles (1 a 6); mover solo cambia la posición visual. La barra principal conserva las teclas de cada posición y no autocompleta espacios que el jugador vacía voluntariamente. Un movimiento a una casilla ocupada intercambia las tarjetas. En clases con barra 1 derivada (Summoner), esa barra sigue controlada por la invocación.

- **Candado cerrado (bloqueado por defecto):** el icono muestra un candado cerrado dibujado con elementos GUI nativos. No se puede agregar, quitar, mover, intercambiar ni reordenar ninguna tarjeta, tampoco desde K. Los `+` desaparecen de las casillas vacías y se ocultan los controles `+`/`−` de barras adicionales. Se pueden seguir usando las habilidades ya colocadas y consultar el catálogo K (solo lectura, sin «Colocar»).
- **Candado abierto (ámbar):** pulsar el candado cerrado lo abre y habilita edición integral: `+` en huecos, «Colocar» desde K, arrastrar, intercambiar, clic derecho para borrar y `+`/`−` de barras adicionales. Pulsar de nuevo lo cierra, cancela selección y arrastre y cierra K si estaba abierto. El icono se dibuja sin depender de glifos Unicode que puedan aparecer como cuadrados.
- **Desde la mochila:** con el candado **abierto**, arrastrar una poción consumible desde cualquier pila del inventario hacia una casilla vacía u ocupada de las barras visibles. El servidor guarda `item:<ItemId>` como acceso rápido, nunca un UID ni ranura de mochila: **no mueve, no consume ni duplica** el ítem al colocarlo. Una casilla ocupada se reemplaza visualmente; la skill desplazada permanece disponible en K. Si hay candado cerrado, no se coloca. Con cantidad 0, la tarjeta permanece gris con `x0` y puede volver a utilizarse al reponer pociones.
- **Uso de la poción:** clic sobre la tarjeta (con candado cerrado), tecla asignada en barra principal o mando usa una unidad a través de `UsarItem` y la validación de inventario; la búsqueda recorre las pilas actuales y los números se refrescan con DataSync. La poción también se puede arrastrar/intercambiar entre barras o quitar con clic derecho/arrastre exterior cuando el candado está abierto. No se convierte en habilidad ni consume maná.
- **Arrastrar y soltar (candado abierto):** cualquier tarjeta ocupada → casilla vacía mueve; ocupada → ocupada intercambia, incluso entre la barra 1 y las barras 2–6 y entre categorías. **Soltar una tarjeta ocupada fuera de todas las barras vacía su casilla de origen**; si el gesto se cancela, no se borra nada.
- **Desde Habilidades (K), arrastrando (22/12):** con el candado abierto, cualquier fila de K se arrastra hasta una casilla visible de las barras: vacía la coloca, ocupada la reemplaza (la desplazada sigue en K). Soltar una tarjeta de la barra **sobre K** la quita de la barra; soltar una fila de K sobre K o fuera de las barras no hace nada. Lo que K tapa no cuenta como casilla: si K está encima de la barra, se mueve K (⋮ → Compacto, por ejemplo). Misma regla pura (`BarrasVisuales.Arrastre`) y mismo pedido validado por el servidor que las tarjetas y las pociones. Con el candado cerrado no empieza ningún arrastre. En Studio (`ejecutar.ps1 -Solo Ventanas`, casos BAR-K-*): 6 de 6 por el camino del código y el servidor reales; falta el mouse y el dedo de verdad.
- **Clic derecho:** solo con el candado abierto puede vaciar una tarjeta; con el candado cerrado no hace nada. La habilidad continúa disponible en el catálogo.
- **Casilla vacía (+):** se muestra y admite clic únicamente con el candado abierto. Al pulsarlo abre K con ese destino seleccionado; elegir una habilidad la coloca y cierra K. Con el candado cerrado la casilla queda visualmente vacía e inactiva. La casilla queda seleccionada. Un solo clic sobre el nombre o la fila de una habilidad coloca su tarjeta en esa casilla y cierra K. No es necesario pulsar «Colocar». Un destino ocupado entretanto es rechazado, jamás se sobrescribe.
- **Habilidades (K) abierto normalmente y candado abierto:** el botón **Colocar** coloca la tarjeta en la **primera casilla vacía de las barras visibles**, recorriendo primero la barra 1 de izquierda a derecha y después las barras 2–6 por orden. Si no existe ninguna, se muestra «No hay casillas vacías disponibles en las barras visibles» y K permanece abierto. No se despliegan automáticamente barras ocultas ni se reemplazan tarjetas existentes.
- **Editar con candado abierto:** tocar dos tarjetas ocupadas las intercambia, y tocar una tarjeta ocupada y después un destino vacío la mueve. El + ahora abre K en lugar de exigir un segundo clic en otra tarjeta.
- Las casillas vacías de todas las barras se ven, pero solo son botones interactivos con el candado abierto; pulsar una tecla asociada a una casilla vacía no abre K. Las habilidades permanecen disponibles aunque no tengan tarjeta. **No existen botones Equipar/Quitar, contador 4/4 ni cupos de habilidades equipadas.**
- **Persistencia:** disposiciones v2 representan explícitamente los huecos de barra 1. Datos anteriores v1 se leen con la disposición antigua y se migran a v2 al editar. Las antiguas listas `Barras` y `BarrasPorClase` no restringen el catálogo; se conservan en perfiles históricos, pero se ignoran para autorizar skills. Las nuevas tarjetas se colocan desde K.
- Toda habilidad propia de la clase puede utilizarse aunque no tenga tarjeta visible. El servidor mantiene recargas, maná, arma, silencio, estados de combate y verificaciones de la invocación activa del Summoner; la recarga es compartida por SkillId.
- Todas las modificaciones requieren confirmación de `BarraVisualEditar`; no hay guardado optimista local.
- **Pendiente en Roblox Studio:** verificar mouse, táctil, mando, escalas, inset del cursor, persistencia, cambios de clase y no duplicación de conexiones. **NO-GO**.

### Guion actualizado de regresión (sin ejecutar en Studio)

1. Mover barra 1 casilla 4 a barra 2 casilla 4 vacía. Verificar hueco persistente en barra 1.
2. Devolver la tarjeta de barra 2 a barra 1; verificar su tecla.
3. Intercambiar tarjetas de diferentes categorías y entre barra 1 y barra 6.
4. Con el candado abierto, seleccionar tarjeta ocupada y después otra ocupada: intercambio. Seleccionar tarjeta ocupada y después un hueco vacío: movimiento. El + inicia selección desde catálogo en vez del anterior flujo de dos clics.
5. Con el candado abierto, pulsar + en la barra 2, casilla 4: se abre K; hacer clic en el nombre de una habilidad y comprobar que la tarjeta aparece exactamente en 2.4, y K se cierra sin pulsar Colocar.
6. Comprobar que el modal «Barras: dónde va cada tarjeta» no existe.
7. Confirmar que no hay ejecución de skills ni gastos de maná en edición.
8. Salir, reconectar y cambiar de clase; comprobar posiciones exactas.
9. Probar Summoner (barra derivada), Bardo/Bufón, Arquero, Asesino y una clase básica.
10. Repetir 50 arrastres, 20 activaciones del editor, escalas diferentes y dos clientes sin filtración de DataSync.
11. Con candado cerrado, clic derecho sobre habilidades de las barras 1 y 3: no cambia ninguna casilla. Abrir el candado, repetir y comprobar que desaparece únicamente la tarjeta seleccionada, sin gastar recursos ni bloquear el uso de la habilidad.
12. Con candado abierto, arrastrar una tarjeta de la barra 1 fuera de todas las barras y soltar: se vacía la casilla. Repetir desde una barra extra.
13. Soltar fuera con cancelación del toque, Alt+Tab o cierre del editor: **no** se vacía la casilla. Un clic corto y arrastrar desde una casilla vacía tampoco la vacían.
14. Enviar un Quitar obsoleto y confirmar rechazo DESACTUALIZADO; reconectar y verificar persistencia.
15. Con el Bardo, Asesino, Arquero y Chatarrero, ubicar una habilidad quinta/sexta de su categoría desde K; comprobar que se ejecuta, aunque nunca figurara en el antiguo loadout 4/4.
16. Verificar que las habilidades del Summoner dependientes de una invocación diferente continúan bloqueadas y que los pedidos `BarraAlternar` ya no existen en la red.
17. Abrir K con su botón o la tecla K (sin pulsar ningún +); elegir «Colocar» para una habilidad y verificar que ocupa el primer hueco visible en barra 1, o si está llena, en la primera barra adicional visible con espacio.
18. Llenar todas las casillas visibles y pulsar «Colocar» desde K: mostrar aviso «No hay casillas vacías disponibles en las barras visibles», conservar las tarjetas existentes y mantener K abierto.
19. Pulsar +, abrir K y cerrar con X o K: comprobar que se cancela la selección, no hay cambios de datos ni tarjetas fantasma.
20. Enviar «AsignarVacia» contra una casilla que otro pedido ya ocupó: el servidor debe devolver OCUPADA y no reemplazar el SkillId.
21. Probar clic sobre fila/nombre con mouse y táctil, HUD escalado y barras con scrolling; un atajo de teclado hacia una casilla vacía no debe abrir K.
22. Probar K con Guerrero/Tanque y Summoner: las clases básicas pueden reponer tarjetas vacías, y la barra derivada del Summoner conserva sus reglas.
23. Comprobar que el botón muestra un **candado dibujado cerrado** al iniciar y **abierto** al pulsarlo; no debe mostrar FIJA/LIBRE, cuadrados por glifos ausentes ni texto sustitutivo.
24. Con candado cerrado, tocar, arrastrar, intercambiar y hacer clic derecho sobre tarjetas ocupadas no modifica sus posiciones; pulsarlas utiliza habilidades normalmente (sin bloquear maná ni cooldown).
25. Con candado abierto, arrastrar entre barras, intercambiar, usar + y clic derecho para quitar funcionan; pulsar habilidades no las ejecuta en modo edición.
26. Bloquear la barra en medio de un arrastre o selección de dos clics: cancela el gesto, limpia los resaltados y no modifica el perfil.
27. Con candado cerrado, los + de cada casilla desaparecen y no son clicables, los controles +/- de filas tampoco aparecen, K sigue mostrando habilidades sin botón Colocar y el clic en filas del catálogo no modifica nada. Abrir candado y repetir: +→K y Colocar vuelven a funcionar.
28. En PC verificar que el centro geométrico del conjunto de habilidades coincide con el centro horizontal de la pantalla, sin separador final ni tarjetas Parry, pociones o montura al extremo derecho. Repetir con barras adicionales (filas 2–6) y UIScale diferente.
29. En pantalla táctil verificar cuadrícula 4 columnas centrada, con barras adicionales y candado sin tapar las habilidades. Repetir con ajustes Zurdo y Derecho.
30. F/L1 parry, 5/6 (cruceta izquierda/derecha) pociones y G/L3 montura siguen funcionando con las tarjetas retiradas; el menú lateral de montura conserva su botón y los cooldowns siguen siendo autoritativos.
31. Tras cambio de clase y reconexión, confirmar que las 16 tarjetas o las 4 de clase básica permanecen centradas, sin perder el orden ni la persistencia visual.
32. Con candado abierto, arrastrar Poción de Vida desde la mochila a barra 2 casilla 4; comprobar referencia visual, `xN` actualizado y que el inventario no pierde ninguna unidad al colocarla.
33. Arrastrar Poción de Maná a una casilla ocupada de barra 1, usar su tecla; debe consumir solo una unidad del inventario y actualizar `xN`. Intercambiar la tarjeta con otra skill y reconectar: ambas conservan las posiciones.
34. Con candado cerrado intentar arrastrar una poción desde mochila: no cambia ningún slot. Abrir candado: sí. Probar objetos no consumibles, poción inexistente y pedidos falsificados: servidor los rechaza.
35. Dividir, combinar, mover y agotar las pilas de pociones después de colocar la tarjeta: sigue apuntando al ItemId, muestra `x0` al agotarse y se reactiva al reponer; no queda vinculada a la ranura antigua.
36. Verificar mouse y táctil con UIScale y barra superior de Roblox visible, incluyendo barras superiores desplazables; al soltar sobre una casilla debe acertar exactamente en ella, no en una adyacente.
37. Probar cooldown de pociones en barras 1–6, teclado, clic y mando, cancelación de arrastre y reconexión/clase; la validación de consumo siempre depende del servidor.

**Histórico:** los pasos de la guía original de 33 pruebas (anteriores a la revisión v2) describían restricciones de categoría y la antigua ventana. Se reemplazan por este guion y no deben usarse como criterios actuales.

## Ajustes de interfaz (panel Personaje)

| Ajuste | Opciones | Campo del perfil |
|---|---|---|
| Mano | Diestro / **Zurdo** | `Ajustes.Zurdo` |
| Tamaño | Chico 0,85 · Normal · Grande 1,15 · Enorme 1,3 | `Ajustes.EscalaUI` (0,75–1,3) |
| Números de daño y cura | Mostrar / Ocultar | `Ajustes.TextosCombate` |
| Minimapa | Mostrar / Ocultar | `Ajustes.Minimapa` |
| Guerra de Arquitectos | Participar / **Ignorar** | `Ajustes.IgnorarGuerra` |
| Interfaz: ventanas | **Restablecer posiciones y tamaños de ventanas** (pide un segundo toque en 5 s) | borra solo `Ajustes.Ventanas` |

Con **Ignorar**, el jugador no entra a ningún equipo de la Guerra, no ve el panel de la partida ni recibe sus
avisos. Al volver a "Participar" se lo asigna a un equipo de nuevo. En el mismo panel se elige el **bando**
(Neutral, Rojo o Azul; ver [bandos](bandos.md)).

**Zurdo** espeja el HUD: el menú lateral pasa al borde derecho, el minimapa a
la izquierda y el marco del jugador a la derecha. En pantallas táctiles la
barra principal de habilidades conserva el diseño de 4 columnas, pero está
**centrada horizontalmente** igual que en PC; las barras adicionales se
alinean con ella. El ajuste Zurdo sigue invirtiendo el lado del candado y otros
controles laterales, no la posición central de las habilidades. Son campos
opcionales: no cambia la versión de datos.

## Gestor de ventanas (`VentanaManager`, `ReglasVentanas`, 20/12)

Toda ventana de contenido es **flotante, movible, redimensionable, persistente y queda dentro de la pantalla**.
`UIKit.Ventana` registra sola cada ventana que construye; no hace falta escribir lógica de arrastre en ninguna
pantalla.

### Qué puede hacer el jugador

| Acción | Mouse (PC) | Táctil (tablet, móvil) | Mando / teclado |
|---|---|---|---|
| Mover | arrastrar la barra de título (franja de 44) | mantener y arrastrar la barra de título | ⋮ → «Mover y ajustar» → stick/✚ o flechas/WASD |
| Cambiar el tamaño | arrastrar cualquiera de los 4 bordes o 4 esquinas | igual, con zonas de 22 px y la esquina ◢ visible | en el ajuste: Y/Tab (modo tamaño) → stick/✚/flechas |
| Posiciones rápidas | ⋮ → Izquierda · Centro · Derecha · Original | ⋮ (en el teléfono: Centro y Original) | ⋮, o en el ajuste LT/RT (Z/C) recorre los presets |
| Tamaños rápidos | ⋮ → Compacto · Mediano · Pantalla completa | ⋮ (en el teléfono: Mediano y Pantalla completa) | igual |
| Pantalla completa / volver | doble clic en el título, o ⋮ | doble toque en el título, o ⋮ | ⋮ |
| Confirmar / cancelar | soltar | soltar | A/Enter · B/Esc (vuelve a como estaba) |
| Otra ventana abierta | clic | tocarla | en el ajuste: LB/RB (Q/E) |
| Original | ⋮ → ⟲ Original | igual | ⋮, o X/R en el ajuste |
| Restablecer todas | Personaje → Interfaz: ventanas | igual | igual |

**Organización rápida (21/12).** Un solo botón **⋮** junto a la X (reemplazó a ✥ ▢ ⟲) abre un menú corto.
Qué ofrece lo decide `ReglasVentanas.PresetsDisponibles` con la clase de pantalla: sin táctil, escritorio
(también la consola); táctil con el lado corto ≥ 520 unidades, tablet; si no, teléfono. Izquierda y Derecha
(media pantalla cada una, para tener **dos ventanas lado a lado**) solo aparecen si cada mitad queda legible
(≥ 360 unidades) y sobre el mínimo de esa ventana; en el teléfono nunca, ni Compacto. «Mover y ajustar» dice
«con el mando» o «con el teclado» según lo último que se usó, y en táctil no aparece (se arrastra directo).
Con el mando, la selección entra al menú y B lo cierra; tocar o hacer clic afuera también.

Los presets **no son un segundo sistema**: `ReglasVentanas.Preset` devuelve una geometría común, que se ajusta,
se normaliza y se guarda por el mismo camino limitado que un arrastre. Pantalla completa es la misma
maximización de siempre (vuelve a lo anterior) y Original es el restablecimiento de esa ventana.

**Ayudas en pantalla:** en el modo ajuste, una línea arriba de la ventana con solo los controles del
dispositivo en uso (`ReglasVentanas.TextoAjuste`); si se cambia de mando a teclado a mitad, cambia sola. A
un jugador con mando nunca le aparecen teclas.

Durante el ajuste el gestor toma esas entradas con prioridad alta (`InterfazModal` = "Ventanas"): no se
lanzan habilidades, no se toman pociones, LT/RT no eligen objetivo, LB no hace parry, no se mueven tarjetas ni
el personaje. Fuera del ajuste no hay ninguna combinación nueva de mando: se llega al ⋮ con la navegación de
interfaz de Roblox. Mover o redimensionar una ventana nunca empieza el arrastre de una tarjeta de habilidad
(Habilidades, K) ni de un objeto (Mochila): `VentanaManager.Ocupado()`.

**Perfil de consola: evaluado y no agregado.** Una consola no es táctil y guarda en `Escritorio`; la
disposición está normalizada (fracciones del área), así que la de un monitor sirve en un televisor, y un
tercer perfil pediría cambiar la validación del servidor sin beneficio claro. Si hiciera falta, alcanza con
sumar `Consola` a `ReglasVentanas.Perfiles` y a `PerfilPantalla`.

### Reglas

- **Dentro de la pantalla, siempre.** La geometría vive en unidades locales de la ScreenGui (píxeles ÷ el
  UIScale que la afecte) con origen en su área útil: el inset de la barra de Roblox y el área segura ya los
  descuenta la propia ScreenGui según su configuración, y el gestor no los suma otra vez. Al cambiar la
  resolución, la orientación o `EscalaUI`, cada ventana abierta se reubica desde su disposición normalizada.
  Una disposición guardada que no entra se ajusta; datos viejos o rotos se descartan.
- **Tamaños por ventana:** `MinW`/`MinH`/`MaxW`/`MaxH` (por defecto 300×220 y el área). En una pantalla más
  chica que el mínimo, el mínimo se achica al área (modo compacto): título, X y bordes siguen a la vista.
  Proporción fija solo si la ventana la declara.
- **Una operación a la vez.** Se cancela si se pierde el foco de Roblox, se abre el menú, se cierra o se
  destruye la ventana (cancelar = vuelve a como estaba y no guarda nada). Las conexiones se crean una vez al
  registrar; abrir y cerrar no suma ninguna.
- **Orden visual:** banda de `DisplayOrder` 50–89 coordinada (la enfocada arriba). La pantalla de muerte (95),
  la ganzúa (94), el arrastre de tarjetas (96), los avisos (900) y la carga (1000) viven por encima.
- **Persistencia:** `Ajustes.Ventanas[Escritorio | Movil][id] = {X, Y, W, H, Max?}`: centro y tamaño como
  fracción del área. Un móvil no pisa la disposición del monitor. Se guarda **al soltar**, como mucho una vez
  por ventana cada 1,5 s, por el remote `GuardarVentana`; el servidor valida todo con
  `ReglasVentanas.Escribir` (perfil, id, números finitos en rango, solo claves conocidas, tope de 64). Si falla,
  la ventana queda donde el jugador la dejó. Cambiar de clase no toca nada.

### Ventanas integradas

Las 29 de `UIKit.Ventana` y el Mapa. Con id propio: `Habilidades`, `Inventario` (Mochila), `Personaje`,
`Talentos`, `Misiones`, `Comercio`, `Crafteo`, `Subastas`, `Tienda`, `Hermandad`, `Admin`, `Grupo`, `Boveda`,
`Plantar`, `MapaMundo`; las demás toman el id de su título sin espacios, acentos ni símbolos (Castillos,
Chatdevoz, Viajerapido, Barbero...). Cambiar el título de una de esas cambia su id: conviene darle `Id`.

Contenido responsivo propio: **Habilidades** (por debajo de 520 px las filas pasan a columna: nombre, recarga y
costo, descripción y «Colocar» abajo a la derecha, sin textos encimados) y **Mochila** (columnas de la grilla
por ancho, celdas de ~64 px; por debajo de 560 px el detalle baja debajo de la grilla). Las demás ventanas ya
estaban armadas en proporciones (`fromScale`) y listas con scroll: se adaptan solas.

**Excepciones:** la confirmación de consagración del Mago Elemental (fija, `Fija = true`); el probador de
apariencia (`CosmeticosUI`, `PersonalizadorUI`), cuyos paneles enmarcan la cámara del personaje; el chat (ya
movible y redimensionable con lo suyo); y el HUD (barras, vida, maná, minimapa, objetivos, avisos, tooltips,
controles táctiles, paneles de clase), que conserva su comportamiento.

### Registrar una ventana nueva

Con `UIKit.Ventana` no hay nada que hacer; para fijar el id y los límites:

```luau
local ventana, contenido = UIKit.Ventana(gui, "Bestiario", UDim2.fromScale(0.5, 0.7), {
	Id = "Bestiario",       -- estable entre sesiones: letras, números y _
	MinW = 360, MinH = 260, -- mínimos propios (unidades locales)
	MaxW = 900,             -- opcional; sin valor, el área
	AlCambiarTamano = function(ancho, alto) -- opcional: reacomodar el contenido
		lista.Visible = ancho > 400
	end,
})
ventana.Visible = true -- abre en su lugar guardado (o centrada), al frente
ventana.Visible = false -- cierra; si se estaba arrastrando, se cancela sin guardar
```

Una ventana hecha a mano:

```luau
local manejador = VentanaManager.Registrar(marco, {
	Id = "MapaMundo", Titulo = etiquetaTitulo, Cerrar = botonX, MinW = 360, MinH = 360,
})
manejador.Restaurar()   -- tamaño y lugar originales (borra lo guardado)
manejador.Maximizar()   -- alterna maximizada / anterior
manejador.Enfocar()     -- al frente
```

El tamaño inicial es el `Size` que tenga el marco al registrarse (proporciones o píxeles), centrado. Para
ventanas modales o confirmaciones críticas, `Fija = true`.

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

## Mago Elemental (`MagoElementalUI` y la barra de siempre)

- No hay barra propia: usa el HUD compartido. `CombatClient` pide la vista con
  `ClassConfig.ClaveVista(clase, ElementoActivo)` → `MagoElemental/<ELEMENTO>`:
  una disposición por elemento, 4/3/2/1 tarjetas iniciales y seis huecos; K
  muestra solo las diez del elemento. Se redibuja al cambiar `ElementoActivo`
  aunque el candado esté cerrado. Para las demás clases la clave es la clase.
- `MagoElementalUI`: insignia «Consagrado: X» / «Sin consagración» arriba al
  centro y el panel de confirmación de la oferta de un altar (Consagrarme /
  Ahora no; cerrar = rechazar; vence a los 20 s).
- Sin probar en Studio (guion en `docs/mago-elemental.md` §10).

## Paladín (`PaladinUI` y la barra de siempre)

- Sin barra propia: HUD compartido 6×16 con la clave `Paladin`; 16 tarjetas iniciales (4 por
  categoría) y las otras 14 en K.
- `PaladinUI`: cinco segmentos «Fe» arriba al centro (y = 92), solo para la clase Paladín;
  lee el atributo `FeCargas` que publica el servidor. No toma clics.
- La descripción de cada habilidad muestra su costo de Fe y la Fe opcional que la potencia
  (sale del mismo balance). Escudos, vínculos y protecciones se ven en los efectos del marco
  del objetivo; los rechazos llegan como avisos con su motivo.
- Sin probar en Studio (guion en `docs/paladin.md` §10).

## Geómetra (`GeometraUI`, 20/12)

- Barra de siempre (4 barras, clave `Geometra`).
- Panel a la derecha (y = 150): runa (física/mágica/sin runa en rojo), nodos/conexiones/
  figuras con sus límites, figuras con estado y segundos, Lectura del Plano. Lee los
  atributos `Geo*` que publica el servidor; no decide nada.
- Vista previa de la construcción rápida (fantasmas locales verdes o rojos, con el costo):
  **P** / **L** / rueda u **O** / clic / clic derecho o Esc con teclado y mouse; botones del
  panel en táctil; **R1 + ↓**, A, B, ✚, X, Y con mando (`ControlesGamepad.AccionesClase.Geometra`,
  R1 + → suelta la selección). Mientras está abierta toma el clic y los botones del mando
  con prioridad alta (no ataca ni lanza habilidades) y usa `InterfazModal`.
- En el motor (20/12): el panel visible con runa, conteos y figura. Sin mirar por una persona
  (mouse, táctil, mando). Detalle en `docs/geometra.md` §8.

## Pantalla de muerte (`MuerteUI`, 14/12)

- Panel arriba al centro mientras el jugador está caído: «Has muerto», temporizador
  («Pueden resucitarte durante N s» o «Reaparecés en N s» en modos rápidos), estado de
  rescate («Nombre (Clase) está intentando resucitarte») y dos botones. Si la ventana venció
  con una resurrección reservada que todavía puede terminar (hasta 10 s más), el temporizador
  dice «Terminando la resurrección…» en vez de «0 s» (15/12).
- **Reaparecer ahora:** bloqueado con cuenta regresiva los primeros 5 s y mientras hay una
  resurrección reservada o en curso; pide confirmación («Si reaparecés ahora, perderás la
  oportunidad de ser resucitado en el lugar donde caíste.») y manda `Reaparecer` sin
  argumentos. El resultado se ve por el cambio de estado.
- **Espectar Party:** pide `EspectarLista` (compañeros vivos de la Party, misma instancia,
  sin sigilo) y mueve solo la cámara. Con `StreamingEnabled` pide además `EspectarObjetivo`
  para que el servidor lleve su foco de replicación al compañero; si el personaje todavía no
  llegó, muestra «Compañero fuera del alcance de visualización», deja la cámara en el
  personaje propio y prueba con otro (una vuelta como mucho, sin bucles). Las reglas están en
  `Modules/SeleccionEspectador.luau` y probadas en `tests/espectador.spec.luau`. ◀ ▶, Q/E o cruceta ←/→ cambian de compañero mientras
  se espectea (acción de prioridad alta, se suelta al terminar). Si no hay nadie, lo dice.
  Si el observado muere o se va, pasa al siguiente. Al aparecer el personaje propio, la
  cámara vuelve a él.
- Solo muestra lo que el servidor le manda a ese jugador por el remote `EstadoVida`
  (estado, vencimiento, desde cuándo puede reaparecer, si es resucitable y quién lo
  rescata): no va en atributos, que verían todos. Componentes de `UIKit`; con mando, el foco
  arranca en «Espectar Party» y en la confirmación, en «Esperar».
- Sin probar en Studio (guion en `docs/combate.md`).

## Marcos de Party del Sanador

Los marcos muestran profesión, vida y recurso efectivos, estado de caída, estados y caducidad. Clic o toque selecciona un miembro. En mando, R1 + ↓ enfoca los marcos, la cruceta cambia el foco, A selecciona y B cancela. El mismo botón limpia una selección ya activa. Se usa el HUD compartido y la ruta de targeting local de combate. [Controles y verificación del Sanador](sanador.md#marcos-y-controles).
