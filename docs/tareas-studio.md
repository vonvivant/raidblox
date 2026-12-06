# Tareas para hacer en Roblox Studio

Acá van las tareas que necesitan tus manos en Studio. Cada una trae los trece datos que pediste, y está escrita
asumiendo que todavía estás aprendiendo la herramienta: si algún paso dice "abrí el Explorador" es porque no doy por
sentado dónde está.

**Ninguna tarea se marca como hecha hasta que vos lo confirmes** o hasta que el log del juego lo demuestre. Si yo
digo "listo" sin eso, estoy adivinando.

Estado: 🔵 pendiente · 🟡 en curso · ✅ confirmada por vos · 🟢 confirmada por el log del juego

**Resultados recibidos: T-001, T-009 y T-010, el 05/12.** Ninguna de las tres quedó aprobada por completo, y el
motivo está escrito en cada una: lo que se probó se anotó como probado, y lo que la prueba no llegó a tocar quedó
pendiente en una tarea nueva. La distinción entre los dos estados está en
[plan-maestro.md](plan-maestro.md#dos-estados-distintos-y-conviene-no-mezclarlos).

| Tarea | Estado | Qué quedó sin probar |
| --- | --- | --- |
| T-001 PlaceId | ✅ recibido: `124089919373231` | de qué experiencia es (hay dos en la cuenta) → T-013 |
| T-009 protección | 🟢 **la mitad**: `ServerStorage` sobrevive | que no se tocó nada visual → T-012 |
| T-010 auditoría | 🟢 **corre, no detecta nada todavía**: 0 objetos | que la detección funcione → T-011 |

---

## T-001 ✅ Pasar el PlaceId real — recibido el 05/12

**Resultado: `124089919373231`**, informado desde la salida del auditor (`game.PlaceId`).

Queda una ambigüedad que no voy a resolver suponiendo: en la cuenta hay dos experiencias ("RaidBlox" y una
"Experiencia sin título"), y el auditor informa el id del place abierto, no su nombre. **No sé cuál de las dos es.**
Está anotado como T-013, y hace falta antes de escribir `servePlaceIds`: autorizar el place equivocado es
exactamente el error que ese campo existe para prevenir.

<details>
<summary>La tarea original, para referencia</summary>

### T-001 Pasar el PlaceId real de la experiencia RaidBlox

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

</details>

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

## T-009 🟢 Protección de modelos — **la mitad confirmada** (05/12)

**Lo que quedó demostrado.** `ServerStorage.PRUEBA_PROTECCION` y la `Part` de adentro **sobrevivieron** a una
sincronización de Rojo con el commit `1c78982`. Eso confirma lo que hacía falta confirmar antes de que pongas un
modelo que te importe: **`ServerStorage` está fuera del alcance de Rojo**, y la protección no depende de una línea
de configuración que alguien pueda borrar, sino de que no existe ninguna ruta hacia ahí en el proyecto.

Con eso, el diseño de [placeholders.md](placeholders.md) queda habilitado: los modelos definitivos van a
`ServerStorage.ModelosRaidBlox`.

**Lo que esta prueba NO demostró, y por qué no la doy por aprobada entera:**

- **Que la sincronización no haya modificado contenido visual.** Me dijiste que no hiciste la comparación, y eso es
  mejor que suponerlo: queda como **T-012**. La prueba de arriba confirma que algo *sobrevive*; no dice nada sobre
  si algo *cambió* en el Workspace, el Terrain, el Lighting o el MaterialService.
- **Que la misma carpeta dentro de `ReplicatedStorage` sí desaparezca.** Era la prueba de contraste, opcional, y no
  se hizo. O sea que el lado peligroso del diseño sigue apoyado en la documentación de Rojo y en mi lectura del
  `project.json`, no en una observación tuya. No cambia nada de lo que vamos a hacer —los modelos van a
  `ServerStorage` igual— pero conviene saber de dónde viene cada afirmación.

## T-010 🟢 Auditoría del Workspace — **corre bien, todavía no detecta nada** (05/12)

**Resultado informado:** `Correr()` se ejecutó en modo edición sin errores. Objetos con contrato: **0**. Objetos con
problemas: **0**. El CSV se generó con sus marcas y salió vacío. `ModoPruebas = true`, esquema v5, sello
`sin-sellar` (sincronización en vivo), `PlaceId 124089919373231`.

**Lo que quedó demostrado, y es bastante:**

- El módulo **se sincroniza y es alcanzable** en la ruta documentada: `game.ServerScriptService.Herramientas.AuditorWorkspace`.
- **Corre en modo edición**, sin Play y sin errores.
- **No se cuelga ni explota con un mundo sin objetos etiquetados**, que es un caso borde fácil de olvidar.
- La **sección de versión funciona**: informa rama, commit, PlaceId, modo de pruebas y esquema. Es lo que hace
  interpretable cualquier log de acá en adelante.
- Las **marcas del CSV** se imprimen bien, así que el importador va a poder leerlo cuando haya algo.

**Lo que NO quedó demostrado, y es el punto importante de esta anotación.**

Con **0 objetos no se detectó nada, porque no había nada que detectar.** Y ése es justamente el resultado que daría
también un auditor roto: si `CollectionService:GetTagged` devolviera vacío por un error mío, la salida sería
idéntica a la que recibí. Así que de los seis criterios de verificación de T-010, cuatro siguen **sin probar**:

| Criterio | Estado |
| --- | --- |
| Corre sin modificar nada | ✅ (verificado también en el código: el auditor no tiene ni un `Instance.new`, `:Destroy()`, `:Clone()`, `SetAttribute` ni asignación de `.Parent`) |
| Identifica la versión del software | ✅ |
| Detecta los objetos existentes | ❌ **sin probar**: no había objetos |
| Informa etiquetas y atributos | ❌ **sin probar** |
| Propone nombres técnicos | ❌ **sin probar** |
| Detecta problemas de integración | ❌ **sin probar** |

Eso se cierra con **T-011**, que son diez minutos y no necesita arte: alcanza con dos o tres partes cualquiera.

**Un dato que vale leer de los 0 objetos:** no significa que el mundo esté vacío. Significa que **no hay nada
etiquetado**. Puede haber geometría, terreno y modelos; el auditor solo mira lo que tiene un contrato. Si ya
construiste algo, T-011 también te va a decir cómo engancharlo.

---

## T-011 🔵 Probar que la detección funciona, con objetos plantados a propósito

| | |
| --- | --- |
| **Objetivo** | convertir "el auditor corre" en "el auditor detecta", que es lo que T-010 no pudo probar |
| **Motivo** | Con 0 objetos, una salida vacía es indistinguible de la que daría un auditor roto. Hacen falta objetos conocidos —uno bien puesto y uno mal a propósito— para ver si los encuentra y si dice lo correcto de cada uno |
| **Place afectado** | `124089919373231` |
| **Ruta del Explorador** | `Workspace` |
| **Objeto necesario** | tres `Part` cualesquiera. No hace falta arte: sirven tres cubos |
| **Nombre técnico** | el que quieras; justamente vamos a ver qué nombre propone |
| **Etiquetas / Atributos** | las de abajo |

**Pasos**

1. En `Workspace`, insertá tres `Part` (clic derecho en `Workspace` → *Insertar objeto* → `Part`). Separalas para
   que las veas.
2. Abrí el **Editor de etiquetas** (*Vista* → *Etiquetas*) y el panel de **Propiedades**.
3. **Parte 1, bien puesta:** etiqueta `NodoRecoleccion`; en *Propiedades* → sección **Atributos**, agregá un
   atributo de texto llamado `Nodo` con valor `ArbolRoble`.
4. **Parte 2, con un error a propósito:** etiqueta `NodoRecoleccion` y **ningún atributo**.
5. **Parte 3, con otro error a propósito:** etiqueta `NodoRecoleccion` y atributo `Nodo` con valor `ArbolQueNoExiste`.
6. Corré de nuevo:
   ```lua
   require(game.ServerScriptService.Herramientas.AuditorWorkspace).Correr()
   ```
7. Cuando termines, podés borrar las tres partes: ya cumplieron su función.

**Validación — lo que tendría que decir la salida:**

| | Lo esperado |
| --- | --- |
| Resumen | `objetos con contrato: 3` y `objetos con algo que corregir: 2` |
| Parte 1 | sin problemas, salvo `NOMBRE_NO_CONVENCION` si no la renombraste, y un nombre propuesto `NODE_ARBOL_ROBLE_001` |
| Parte 2 | `SIN_ATRIBUTO:Nodo` |
| Parte 3 | `ID_INVALIDO:ArbolQueNoExiste_no_esta_en_la_config` |
| CSV | tres filas, con las etiquetas y los atributos en sus columnas |

**Si algo de eso no coincide, es un error mío y lo arreglo.** Mandame la salida completa igual, coincida o no: lo
que no coincide es lo que más me sirve.

**Resultado esperado:** con esto, los cuatro criterios que T-010 dejó sin probar quedan cubiertos, y la etapa C se
puede cerrar de verdad.

---

## T-012 🔵 Comparar que la sincronización no tocó tu trabajo visual

| | |
| --- | --- |
| **Objetivo** | cerrar la mitad que a T-009 le faltó |
| **Motivo** | T-009 demostró que una carpeta en `ServerStorage` sobrevive. No demostró que la sincronización no haya cambiado nada del Workspace, el Terrain, el Lighting o el MaterialService. Son dos cosas distintas y conviene no confundirlas |
| **Place afectado** | `124089919373231` |
| **Objeto necesario** | ninguno |

**Pasos** — esto se hace mejor *antes* de la próxima sincronización, no después:

1. **Antes de conectar Rojo:** publicá el place. Eso deja una versión en el historial de Roblox, que es tu punto de
   comparación y de vuelta atrás.
2. Anotá cuatro cosas que puedas mirar rápido después: cuántos hijos tiene `Workspace`, si `Terrain` tiene relleno,
   el valor de `Lighting.Technology`, y cuántos `MaterialVariant` hay en `MaterialService`.
3. Conectá Rojo y sincronizá.
4. Volvé a mirar esas cuatro cosas.

**Validación:** las cuatro tienen que estar igual. Si algo cambió, avisame **antes de guardar el place**: el
historial de versiones de Roblox te permite volver, y yo necesito saber qué nodo del proyecto lo causó.

**Resultado esperado:** ningún cambio. Eso es lo que predice la lectura del `project.json` —`Workspace`, `Terrain`,
`Lighting` y `MaterialService` no figuran ahí, así que están fuera del alcance de Rojo— pero predecir no es
observar.

---

## T-013 🔵 Confirmar de qué experiencia es el PlaceId `124089919373231`

| | |
| --- | --- |
| **Objetivo** | saber si ese place es "RaidBlox" o la "Experiencia sin título" duplicada |
| **Motivo** | Es el id que va a ir en `servePlaceIds`, y ese campo existe precisamente para que Rojo no sincronice al place equivocado. Autorizar el equivocado sería el error que intentamos prevenir. El auditor informa el id del place abierto, no su nombre, así que con la evidencia que tengo **no puedo saber cuál es** y no lo voy a suponer |
| **Place afectado** | el de ese id |

**Pasos**

1. Abrí `https://create.roblox.com/dashboard/creations` en el navegador.
2. Entrá a la experiencia **RaidBlox** → menú izquierdo → **Places**.
3. Mirá el Place ID del place principal.

**Validación:** decime si es `124089919373231` o si es otro. Si es otro, también decime cuál, y de paso qué id tiene
la "Experiencia sin título": saber los dos evita confusiones futuras.

**Resultado esperado:** el id confirmado y con nombre. Con eso puedo escribir `servePlaceIds` en la etapa B.

---

## Tareas que todavía no corresponden

Las anoto para que se vea qué viene, pero **no las hagas**: dependen de decisiones o de trabajo mío que no está.

| | Qué | Depende de |
| --- | --- | --- |
| T-004 | Crear `ServerStorage.ModelosRaidBlox` y reemplazar la apariencia de un placeholder | T-009 ya confirmó que `ServerStorage` está protegido, así que falta solo que yo entregue el primer placeholder |
| T-005 | Crear los tres objetos `Team` | que apruebes la migración de facciones y que estén las pruebas de PvP |
| T-014 | Auditar cada place nuevo cuando exista | que los places existan. Una auditoría de un place no dice nada de otro: el Workspace es por place |
| T-006 | Colocar marcadores de aparición de enemigos | que apruebes la etapa F del [plan-maestro.md](plan-maestro.md) y que yo escriba los contratos |
| T-007 | Llenar la guía de estilo de interfaces | que elijas una de las tres opciones de [plan-interfaces.md](plan-interfaces.md) |
| T-008 | Crear los places de las zonas y pasarme sus PlaceId | T-001 primero, y decidir cómo se mapean tus places a las zonas de la config |
