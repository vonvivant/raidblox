# Tareas para hacer en Roblox Studio

Acá van las tareas que necesitan tus manos en Studio. Cada una trae los trece datos que pediste, y está escrita
asumiendo que todavía estás aprendiendo la herramienta: si algún paso dice "abrí el Explorador" es porque no doy por
sentado dónde está.

**Ninguna tarea se marca como hecha hasta que vos lo confirmes** o hasta que el log del juego lo demuestre. Si yo
digo "listo" sin eso, estoy adivinando.

Estado: 🔵 pendiente · 🟡 en curso · ✅ confirmada por vos · 🟢 confirmada por el log del juego

**Resultados recibidos hasta ahora: ninguno.** Las dos tareas que validan la etapa C —T-009 (protección de
`ServerStorage`) y T-010 (correr la auditoría)— siguen **pendientes**, y la etapa C queda como *implementada y
validada localmente*, sin probar en Roblox Studio. Esa distinción está explicada en
[plan-maestro.md](plan-maestro.md#dos-estados-distintos-y-conviene-no-mezclarlos).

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

## T-009 🔵 Comprobar que Rojo no puede borrar tus modelos definitivos

| | |
| --- | --- |
| **Objetivo** | confirmar, con evidencia, que una carpeta en `ServerStorage` sobrevive a una sincronización |
| **Motivo** | Escribí que `ReplicatedStorage.ModelosRaidBlox` quedaba fuera del alcance de Rojo y **era falso**: ese nodo tiene `$path`, así que Rojo borra lo que se le agregue a mano. El diseño corregido usa `ServerStorage`, donde Rojo no tiene ninguna ruta. Pero no voy a pedirte que pongas un modelo ahí confiando en mi análisis: comprobémoslo con una carpeta de prueba que no cueste nada perder |
| **Place afectado** | RaidBlox |
| **Ruta del Explorador** | `ServerStorage` |
| **Objeto necesario** | una `Folder` y una `Part` de prueba |
| **Nombre técnico** | `PRUEBA_PROTECCION` |
| **Etiquetas / Atributos** | ninguno |
| **Componentes obligatorios** | ninguno |

**Pasos**

1. Con Rojo **desconectado**, en el **Explorador**, buscá `ServerStorage` (está más abajo que
   `ReplicatedStorage`; si no lo ves, bajá en la lista).
2. Clic derecho en `ServerStorage` → *Insertar objeto* → `Folder`. Renombrala `PRUEBA_PROTECCION`.
3. Clic derecho en esa carpeta → *Insertar objeto* → `Part`. Dejale el nombre que venga.
4. **Guardá el place** (Ctrl+S).
5. Ahora sí: `./rojo.exe serve` y *Connect* en Studio. Esperá a que termine de sincronizar.
6. Mirá el Explorador de nuevo.

**Validación:** si `ServerStorage.PRUEBA_PROTECCION` con su `Part` adentro **sigue ahí**, la protección es real y
podés poner modelos definitivos en `ServerStorage` con tranquilidad. Si desapareció, avisame y rediseño: no pongas
nada importante ahí.

**Resultado esperado:** la carpeta sobrevive. Después podés borrarla, ya cumplió su función.

> Hacé la prueba contraria si querés verlo con tus ojos: la misma carpeta dentro de `ReplicatedStorage` **sí**
> debería desaparecer al sincronizar. Eso es lo que detectaste y es correcto.

---

## T-010 🔵 Correr la auditoría del Workspace y pasarme la salida

| | |
| --- | --- |
| **Objetivo** | saber qué hay colocado en el mundo y qué le falta a cada objeto |
| **Motivo** | Hoy yo no sé qué tenés construido ni etiquetado, y vos no sabés qué le falta a cada objeto para que el software lo reconozca. Todo el resto del plan se ordena mejor con esos datos que con mis supuestos |
| **Place afectado** | RaidBlox |
| **Ruta del Explorador** | ninguna: se corre desde la barra de comandos |
| **Objeto necesario** | ninguno |
| **Etiquetas / Atributos** | ninguno |
| **Componentes obligatorios** | ninguno |

**Pasos** — el detalle, con el glosario de cada hallazgo, está en [auditoria-workspace.md](auditoria-workspace.md).
El resumen:

1. Abrí el place con Rojo conectado (la herramienta viene del repositorio: sin sincronizar, no está).
2. *Vista* → **Barra de comandos**. Pegá y Enter:
   ```lua
   require(game.ServerScriptService.Herramientas.AuditorWorkspace).Correr()
   ```
3. *Vista* → **Salida**. Copiá todo y pegámelo, o guardalo en un archivo y corré
   `python3 tools/importar-inventario.py <archivo>`.

**No hace falta darle Play.** Corre en modo edición, que es más seguro: el juego no está andando, así que no hay
nada que pueda cambiar mientras mira.

**Validación:** la salida arranca con `--- Versión que está corriendo ---`. Esa sección es la que me dice qué
código produjo el informe, y sin ella no puedo interpretar nada.

**Resultado esperado:** la lista de objetos con contrato y los hallazgos. Si el mundo está vacío todavía, va a
decir `objetos con contrato: 0`, y eso también es información útil.

---

## Tareas que todavía no corresponden

Las anoto para que se vea qué viene, pero **no las hagas**: dependen de decisiones o de trabajo mío que no está.

| | Qué | Depende de |
| --- | --- | --- |
| T-004 | Crear `ServerStorage.ModelosRaidBlox` y reemplazar la apariencia de un placeholder | **T-009 primero**, más que apruebes [placeholders.md](placeholders.md) y que yo entregue el primer placeholder |
| T-005 | Crear los tres objetos `Team` | que apruebes la migración de facciones y que estén las pruebas de PvP |
| T-006 | Colocar marcadores de aparición de enemigos | que apruebes la etapa F del [plan-maestro.md](plan-maestro.md) y que yo escriba los contratos |
| T-007 | Llenar la guía de estilo de interfaces | que elijas una de las tres opciones de [plan-interfaces.md](plan-interfaces.md) |
| T-008 | Crear los places de las zonas y pasarme sus PlaceId | T-001 primero, y decidir cómo se mapean tus places a las zonas de la config |
