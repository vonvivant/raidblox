# Tareas para hacer en Roblox Studio

Acá van las tareas que necesitan tus manos en Studio. Cada una trae los trece datos que pediste, y está escrita
asumiendo que todavía estás aprendiendo la herramienta: si algún paso dice "abrí el Explorador" es porque no doy por
sentado dónde está.

**Ninguna tarea se marca como hecha hasta que vos lo confirmes** o hasta que el log del juego lo demuestre. Si yo
digo "listo" sin eso, estoy adivinando.

Estado: 🔵 pendiente · 🟡 en curso · ✅ confirmada por vos · 🟢 confirmada por el log del juego

---

## T-001 🔵 Pasar el PlaceId real de la experiencia RaidBlox

| | |
| --- | --- |
| **Objetivo** | que yo pueda escribir `servePlaceIds` y el PlaceId en `ZoneConfig` |
| **Motivo** | Rojo hoy puede sincronizar a cualquier place abierto, y tenés dos en la cuenta ("RaidBlox" y una "Experiencia sin título"). Sin esta lista, nada impide sincronizar el software al place equivocado. También lo bloquea todo lo multi-place: con PlaceId 0 no hay viaje entre zonas |
| **Place afectado** | RaidBlox (el publicado) |
| **Ruta del Explorador** | ninguna, esto es en el Creator Hub |
| **Objeto necesario** | ninguno |
| **Nombre técnico** | — |
| **Etiquetas / Atributos** | — |
| **Componentes obligatorios** | — |

**Pasos**

1. Abrí https://create.roblox.com/dashboard/creations en el navegador.
2. Entrá a la experiencia **RaidBlox** (no a la "Experiencia sin título").
3. Fijate en la barra de direcciones. La URL tiene esta forma:
   `create.roblox.com/dashboard/creations/experiences/<NUMERO>/configure`
4. Ese `<NUMERO>` largo es el **ID de la experiencia (universo)**, que no es el que necesito.
5. En el menú de la izquierda, abrí **Places** (o *Lugares*). Vas a ver el place principal, normalmente llamado
   igual que la experiencia.
6. Hacé clic en ese place. Ahora la URL tiene **otro** número, y ése es el **PlaceId**. También aparece en la
   página, como *Place ID*, con un botón para copiarlo.

**Validación:** pegame el número. Si tiene 10 a 12 dígitos y empieza con algo distinto de 0, es el correcto.

**Resultado esperado:** con ese número aplico la Etapa B y tu flujo de `./rojo.exe serve` sigue funcionando igual,
pero solo contra ese place.

> Si en algún momento ves que Rojo se **niega** a conectar después de este cambio, eso es la protección
> funcionando, no un error: significa que el place abierto no es el autorizado.

---

## T-002 🔵 Respaldar el trabajo visual

| | |
| --- | --- |
| **Objetivo** | que mapas, modelos y materiales tengan historial propio, independiente de Roblox |
| **Motivo** | Es el riesgo más grande del proyecto. Todo el software tiene historial completo en git; tu trabajo visual existe en un solo `.rbxl` local que `.gitignore` excluye a propósito (son binarios enormes). Si ese archivo se corrompe o se borra, no hay nada parcial que rescatar |
| **Place afectado** | RaidBlox |
| **Ruta del Explorador** | `Workspace` → lo que tengas construido |
| **Objeto necesario** | ninguno nuevo |

**Pasos** — el detalle completo, con las tres capas, está en [respaldos-visuales.md](respaldos-visuales.md). El
mínimo que ya sirve:

1. En el **Explorador** (pestaña *Vista* → *Explorador* si no lo ves), seleccioná en `Workspace` una zona o un
   conjunto de modelos que esté terminado.
2. Clic derecho → **Guardar en archivo…** (*Save to File…*).
3. En el desplegable de tipo, elegí **`.rbxmx`** (no `.rbxm`: el XML se versiona en git y el binario no).
4. Guardalo dentro de la carpeta del repo, en `assets/mundo/`, con un nombre en minúsculas y con guiones que diga
   qué es: `ciudad-principal-plaza.rbxmx`.
5. En Git Bash, parado en la carpeta del repo:
   ```bash
   git add assets/mundo/
   git commit -m "Respaldo visual: plaza de la Ciudad Principal"
   git push
   ```

**Validación:** `git log --oneline -1` muestra tu commit, y el archivo aparece en GitHub.

**Resultado esperado:** si mañana borrás esa plaza sin querer, la recuperás arrastrando el `.rbxmx` de vuelta al
Explorador.

> La carpeta `assets/mundo/` ya existe en el repo, con su README. Está vacía esperando esto.

---

## T-003 🔵 Etiquetar lo que ya tengas colocado, y leer el autodiagnóstico

| | |
| --- | --- |
| **Objetivo** | que el software encuentre los objetos que ya pusiste en el mundo |
| **Motivo** | El software no coloca nada: descubre lo que vos colocás, por etiqueta y atributos. Un objeto sin etiqueta es invisible para él, y el jugador ve un árbol que no se puede recolectar |
| **Place afectado** | RaidBlox |
| **Ruta del Explorador** | `Workspace` |
| **Objeto necesario** | los que ya tengas |
| **Etiquetas / Atributos** | según la tabla de [contratos-visuales.md](contratos-visuales.md) |
| **Componentes obligatorios** | para un `Model`: `PrimaryPart` o `HumanoidRootPart` |

**Pasos**

1. Abrí el **Editor de etiquetas**: pestaña *Vista* → *Etiquetas* (*Tags*).
2. Seleccioná un objeto en el Explorador y, en ese panel, agregale la etiqueta que le corresponde según la tabla de
   contratos. Por ejemplo, un árbol: `NodoRecoleccion`.
3. Con el objeto todavía seleccionado, abrí **Propiedades** y bajá hasta la sección **Atributos**. Agregá el
   atributo que pide la tabla. Para el árbol: `Nodo` (texto) con valor `ArbolRoble` — los valores válidos están en
   [inventario-contenido.md](inventario-contenido.md).
4. Dale **Play**.
5. Abrí la consola del servidor: **F9** → pestaña *Server*.

**Validación:** buscá estas líneas:

- `[Autodiagnostico] Todo enganchado` → **nada quedó suelto.** Si en cambio lista algo, eso es exactamente el
  problema y no hace falta reproducir nada.
- `[Recoleccion] N de M nodos listos` → si N es menor que M, hay nodos mal etiquetados y el log dice cuáles.
- `[RaidBlox]` → el resumen con la cuenta de nodos, estaciones, NPC, piedras y bóvedas.

**Resultado esperado:** pegame esas líneas del log. Con eso sé qué encontró el software y qué no, sin tener que
adivinar.

---

## Tareas que todavía no corresponden

Las anoto para que se vea qué viene, pero **no las hagas**: dependen de decisiones o de trabajo mío que no está.

| | Qué | Depende de |
| --- | --- | --- |
| T-004 | Crear la carpeta `ModelosRaidBlox` y reemplazar la apariencia de un placeholder | que apruebes [placeholders.md](placeholders.md) y que yo entregue el primer placeholder |
| T-005 | Crear los tres objetos `Team` | que apruebes la migración de facciones y que estén las pruebas de PvP |
| T-006 | Colocar marcadores de aparición de enemigos | que apruebes la etapa F del [plan-maestro.md](plan-maestro.md) y que yo escriba los contratos |
| T-007 | Llenar la guía de estilo de interfaces | que elijas una de las tres opciones de [plan-interfaces.md](plan-interfaces.md) |
| T-008 | Crear los places de las zonas y pasarme sus PlaceId | T-001 primero, y decidir cómo se mapean tus places a las zonas de la config |
