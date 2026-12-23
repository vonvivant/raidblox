# Plan para que puedas diseñar las interfaces

La división de responsabilidades te da "la apariencia de las interfaces". El código actual no la respeta: las 40
pantallas están escritas en Luau, con posiciones, colores, tamaños y tipografías dentro del código. Hoy la interfaz
es software de hecho.

Este documento es el plan para cerrar esa brecha **sin perder la lógica** y **sin reconstruir nada**. No se ejecuta
hasta que elijas una de las tres opciones.

---

## Qué hay hoy

40 archivos en `src/StarterPlayer/StarterPlayerScripts/`, unas 15.600 líneas. Cada uno mezcla tres cosas:

1. **Estructura y estilo** — qué frames hay, dónde, de qué color y tamaño.
2. **Datos** — qué muestra, leído de lo que publica el servidor.
3. **Comportamiento** — qué pasa al apretar, qué remote dispara, qué valida.

Hay un módulo compartido que ya concentra parte del estilo: `ReplicatedStorage/Modules/UIKit.luau`. Ahí viven los
colores, los botones y los paneles que reusan casi todas las pantallas. **Ese módulo es la palanca más corta de
todas** y es el centro de la opción A.

`StarterGui` no figura en `default.project.json`, así que Rojo no lo mira: hoy es enteramente tuyo, y está vacío.

---

## Las tres opciones, de la más barata a la más completa

### Opción A — Dirección de arte sobre `UIKit` (días)

Vos decidís la paleta, las tipografías, los radios de esquina, los grosores de borde, las sombras y los espaciados;
yo los aplico en `UIKit.luau` y en los pocos lugares que hoy se saltean el módulo.

- **Qué ganás:** el aspecto de todo el juego cambia de una vez, de forma consistente, con una lista de valores que
  me pasás por escrito o como imagen de referencia.
- **Qué no ganás:** no podés mover un botón ni cambiar la composición de una pantalla sin pedírmelo.
- **Costo:** bajo. Días, no semanas. Cero riesgo para la lógica.
- **Requisito tuyo:** una guía de estilo, aunque sea una imagen con los colores y dos capturas de referencia.

### Opción B — Pantallas elegidas, diseñadas por vos en `StarterGui` (semanas, incremental)

Para una pantalla concreta, vos la armás visualmente en `StarterGui` con los nombres de instancia que acordemos, y
el código deja de construirla: solo la busca, la llena de datos y le conecta el comportamiento.

Cómo funcionaría, con el contrato igual que el de los objetos del mundo:

```
StarterGui/
└── PanelPersonaje            ← ScreenGui que armás vos
    ├── Marco
    │   ├── Titulo            ← TextLabel; el código escribe su .Text
    │   ├── ListaClases       ← Frame; el código clona ahí una plantilla por clase
    │   │   └── Plantilla     ← el ítem de la lista, diseñado por vos, Visible = false
    │   ├── SelectorBando     ← Frame con tres botones: Azul, Rojo, Neutral
    │   └── BotonCerrar       ← TextButton; el código conecta su .Activated
```

El código validaría la presencia de cada nombre al arrancar y avisaría en el log lo que falte, igual que hace con
los nodos y las estaciones. Si una pantalla no está en `StarterGui`, el código la construye como hoy: así se puede
migrar **de a una** sin que nada deje de funcionar.

- **Qué ganás:** control real de composición sobre las pantallas que elijas.
- **Costo:** una o dos semanas por pantalla grande, contando el contrato, la refactorización y las pruebas. Las 40
  no se hacen: se eligen las que importan.
- **Cuáles elegiría yo, en este orden:** `TiendaUI` (es lo que ve un jugador que va a gastar dinero),
  `PersonajeUI` (la primera pantalla que abre cualquiera), `InventarioUI` (la que más se usa). El HUD de combate
  **no**: está en píxeles con `UIScale` y lógica de barrido circular de recargas; ahí la opción A rinde mucho más.
- **Requisito nuevo:** agregar `StarterGui` a `default.project.json` con `$ignoreUnknownInstances: true`, para que
  Rojo nunca borre tus pantallas. Sin eso, esta opción es peligrosa.

### Opción C — Reconstruir las 40 pantallas en `StarterGui` (meses)

Lo menciono para descartarlo con razones, no por completitud. Son 15.600 líneas donde estructura, datos y
comportamiento están entrelazados; separarlos todos de una vez significa tocar cada pantalla del juego antes de
haber probado una sola en Studio. Es el momento menos indicado: **nada de la interfaz se probó todavía con un
jugador real.** Rediseñar lo que no sabemos si funciona es trabajo que se tira dos veces.

---

## Mi recomendación

**A ahora, B después de las pruebas en Studio, C nunca.**

El orden importa por un motivo concreto: hasta que juegues el juego, ninguno de los dos sabe qué pantallas molestan,
cuáles están bien y cuáles sobran. La opción A mejora todo sin comprometerte a nada. Después de la sesión de
pruebas vas a tener una lista de tres o cuatro pantallas que querés en tus manos, y esa lista va a ser mucho mejor
que cualquiera que armemos hoy.

Mientras tanto, lo que sí conviene hacer ya: **no agregar `StarterGui` al proyecto de Rojo** (no hace falta hasta
la opción B) y **no borrar las pantallas actuales**, como pediste. Siguen siendo la referencia funcional de qué
tiene que mostrar cada cosa.

---

## Lo que necesito de vos si elegís A

Una guía de estilo mínima, que entra en una página:

| Qué | Hoy en `UIKit` | Lo tuyo |
| --- | --- | --- |
| Color de fondo de panel | gris oscuro | |
| Color de acento / botón primario | | |
| Color de texto principal y secundario | | |
| Colores de estado (éxito, error, aviso, oro) | | |
| Tipografía de títulos y de cuerpo | la de Roblox por omisión | |
| Radio de esquina | | |
| Grosor y color de borde | | |
| Espaciado base (el múltiplo de todo) | | |
| Colores de facción | morado / rojo / azul | blanco / rojo / azul ([plan-migracion-neutral.md](plan-migracion-neutral.md)) |
| Colores de rareza de ítem | en `ItemRarityConfig` | |

Con esa tabla llena, la opción A es un cambio contenido y verificable. Sin ella no hay nada que aplicar, porque
"que se vea mejor" no es un valor que pueda escribir en un archivo.
