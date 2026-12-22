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
| T-010 auditoría | 🟢 corre y no modifica; identifica la versión | la detección: se cerró con T-011 |
| T-011 detección | ✅ **aprobada** (05/12) | — |
| T-012 contenido visual | 🔵 pendiente | todo |
| T-013 qué experiencia es | 🔵 pendiente | todo |
| T-014 autodiagnóstico de NPC | 🔵 pendiente | las tres combinaciones (necesita Play) |
| T-015 Etapa F hito 1 | 🔵 pendiente | tres NPC visibles y el reemplazo de apariencia (necesita Play) |
| T-017 spawn neutral | 🔵 pendiente | si el place publicado tiene uno (lo encontró la QA del 19/12) |
| T-018 Paladín con una persona | 🔵 pendiente | interfaz, mando, táctil, efectos y persistencia (lo automático ya corrió) |
| T-019 facciones | 🔵 pendiente | lo visual con tus ojos: la lista de jugadores, el aura y el chat (la suite ya comprobó equipos, colores y la Guerra en el motor) |
| T-021 ventanas con una persona | 🔵 pendiente | mouse, dedo y mando reales, y el menú ⋮ (lo automático ya corrió: 26 de 29 el 21/12) |
| T-020 Geómetra con una persona | 🔵 pendiente | vista previa con mouse, táctil y mando; escala; VFX; reconexión con DataStore (lo automático ya corrió el 20/12 a la noche: un jugador con las 30 en las dos runas y su efecto, y 38 de 38 con cinco jugadores) |

**Con T-011 aprobada, la auditoría del Workspace queda validada funcionalmente en Studio.** Los seis criterios de
T-010 están cubiertos: los dos que ya estaban más los cuatro que dependían de que hubiera objetos.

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
   atributo que pide la tabla. Para una veta de hierro: `Nodo` (texto) con valor `VetaHierro` — los siete valores
   válidos están en [inventario-contenido.md](inventario-contenido.md#nodos-de-recolección), y son los únicos.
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

Eso se cerró con **T-011**, aprobada el 05/12: los cuatro criterios quedaron cubiertos. La tabla de arriba está
actualizada.

**Un dato que vale leer de los 0 objetos:** no significa que el mundo esté vacío. Significa que **no hay nada
etiquetado**. Puede haber geometría, terreno y modelos; el auditor solo mira lo que tiene un contrato. Si ya
construiste algo, T-011 también te va a decir cómo engancharlo.

---

## T-011 ✅ La detección funciona — **aprobada** (05/12)

Corrida con `Correr()`, sin Play, Rojo sincronizado, en el PlaceId `124089919373231`.

| Lo esperado | Lo que pasó |
| --- | --- |
| `objetos con contrato: 3` | ✅ 3 |
| `objetos con algo que corregir: 2` | ✅ 2 |
| la parte bien puesta, sin problemas | ✅ `NODE_VETA_HIERRO_001`, limpia |
| la parte sin atributo → `SIN_ATRIBUTO:Nodo` | ✅ `PruebaNodo2`, más `NOMBRE_NO_CONVENCION` |
| la parte con id falso → `ID_INVALIDO` | ✅ `PruebaNodo3`: `ID_INVALIDO:ArbolQueNoExiste_no_esta_en_la_config` |
| CSV con tres filas, etiquetas, atributos y nombres propuestos | ✅ |
| la sección de versión | ✅ `sin-sellar`, esquema v5, `ModoPruebas = true` |

Con esto quedan cubiertos **los seis criterios de verificación** de T-010, incluidos los cuatro que con un mundo
vacío no se podían probar: detecta los objetos, informa etiquetas y atributos, propone nombres técnicos y detecta
problemas de integración. La carpeta temporal `Workspace.PRUEBA_AUDITOR` se borró al terminar.

Y el nombre propuesto salió exactamente como predecía la regla de derivación: `VetaHierro` → `NODE_VETA_HIERRO_001`.
O sea que la conversión de PascalCase a `MAYUSCULA_CON_GUIONES` anda, que era la parte de la convención que no se
había ejercido nunca.

### El error que encontró esta prueba, y era mío

La documentación usaba **`ArbolRoble`** como ejemplo de nodo válido, en siete lugares. **Ese id no existe**, así que
la primera corrida lo marcó `ID_INVALIDO` — y el auditor tenía razón. Peor: tampoco existe **ningún nodo de árbol
ni de madera**. Las profesiones de recolección son tres (Minería con pico, Herboristería con hoz, Pesca con caña) y
sus siete nodos son `VetaHierro`, `VetaPlata`, `HierbaSanadora`, `FlorLunar`, `Lino`, `OrillaRio` y `LagoProfundo`.
La `Madera` existe como material, pero sale del botín de enemigos y de los nodos de la **arena de la Guerra**, que
es otro sistema con su propio atributo `Recurso`.

Las siete referencias están corregidas. Y hay una lección más general en esto que la de cambiar un nombre: **un
ejemplo en la documentación es una afirmación sobre el código, y nadie la estaba verificando.** La propuesta para
que no vuelva a pasar está en la deuda técnica; es una regla estática que compruebe que todo id citado en los
documentos existe en las configs, y no la escribí todavía porque esta tanda es solo documental.

## T-014 🔵 Que el autodiagnóstico distinga las tres situaciones

**Para qué.** El autodiagnóstico ahora separa los NPC que vos colocás a mano en
el mapa de los que registra el sistema. Las tres combinaciones son lógica de
tres líneas, pero lo que no se puede probar fuera de Roblox es si `NpcId` es el
marcador correcto y qué devuelve `GetTagged` en un mapa de verdad. Esto se
prueba acá o no se prueba.

**Place.** Cualquiera con el juego corriendo. **Necesita Play**, no modo edición.

**Antes de empezar:** nada. No hay que colocar nada todavía.

**Paso 1 — el caso de hoy (ningún NPC colocado a mano).** Apretá Play y mirá la
consola del servidor. Tiene que aparecer una línea así:

```
[Autodiagnostico] NPC: 0 colocado(s) en el mapa, N registrado(s) y andando.
```

con N mayor que cero, porque la plaza de pruebas crea los suyos. **No tiene que
haber ninguna advertencia sobre `NpcArquetipo`.** Antes aparecía siempre, y era
la que no servía para decidir nada.

**Paso 2 — un NPC colocado y bien puesto.** Pará el Play. En `Workspace`, creá
un `Model` con una `Part` adentro, ponele el tag `NpcArquetipo` y los atributos
`Arquetipo` (texto) = `Herrero` y `Faccion` (texto) = `Neutral`. Apretá Play.
Ahora la línea tiene que decir `1 colocado(s)` y el número de registrados tiene
que haber subido en uno. Sigue sin haber advertencia.

**Paso 3 — un NPC colocado que el sistema no puede tomar.** Pará el Play. Al
mismo modelo, cambiale el atributo `Arquetipo` a `HerreroQueNoExiste`. Apretá
Play. Ahora sí tiene que aparecer una advertencia, diciendo que 1 NPC colocado
no llegó a registrarse y nombrando el modelo. **Esa es la falla real que antes
quedaba tapada.**

**Al terminar:** borrá el modelo de prueba. No hace falta que lo guardes.

**Qué informarme.** Las tres líneas de la consola, una por paso, y si la
advertencia del paso 3 nombra el modelo. Si el paso 1 ya trae una advertencia,
copiámela: significa que algo más no arrancó.

**Hasta que me pases eso**, la corrección del autodiagnóstico queda como
«implementada y validada localmente», no como probada.

## T-015 🔵 Tres NPC visibles e interactivos, y tu modelo reemplazando a uno

**Para qué.** Es el primer hito de la Etapa F. Demuestra cuatro cosas de una:
que los NPC se ven y atienden, que podés sustituir la apariencia por un modelo
tuyo sin tocar código, que el sistema funciona igual con cualquiera de los dos,
y que un modelo que no sirve no deja al NPC sin aparecer.

**Place.** `124089919373231`. **Necesita Play.** No hace falta arte: para el
paso 3 alcanza con cualquier modelo, aunque sea una caja.

**Paso 1 — que los tres se vean y atiendan.** Apretá Play. En la consola del
servidor va a aparecer dónde está la plaza de NPC de prueba, con un comando
para ir. Copialo y pegalo en la barra de comandos. Buscá tres de ellos:

| NPC | Qué tiene que pasar al apretar E |
| --- | --- |
| **Herrero** (`HerreroGeneral`, neutral) | se abre su ventana con las recetas de la estación de herrería |
| **Comerciante** (`ComercianteExcedentes`, neutral) | se abre su ventana de compra y venta |
| **Cambista** (`Prestamista`, neutral) | se abren los tres lotes de cambio, cada uno diciendo cuánto oro recibís |

En el Cambista, fijate que las tres descripciones digan **5, 50 y 500 de oro**.
Ese número ahora se calcula; si dice otra cosa, la tasa cambió y quiero saberlo.

**Paso 2 — de dónde salió cada apariencia.** En la consola, al lado del aviso
de la plaza, tiene que estar esta línea:

```
[Npc] Apariencias: 0 con tu modelo, N provisional(es)
```

Y si seleccionás cualquier NPC en el Explorer, tiene que tener el atributo
`OrigenApariencia` con el valor `provisional`.

**Paso 3 — poner un modelo tuyo.** Pará el Play. En el Explorer:

1. Click derecho en `ServerStorage` → Insert Object → `Folder`, y llamala
   `ModelosRaidBlox`.
2. Dentro de esa, otra `Folder` llamada `Npc`.
3. Dentro de `Npc`, poné un `Model` llamado exactamente `HerreroGeneral`.
   Puede ser cualquier cosa: insertá un `Model`, metele una `Part` adentro y
   listo. Si querés algo que se vea como un personaje, duplicá un NPC de los
   que ya hay en el Workspace y arrastrá la copia ahí.

Apretá Play. Ahora la línea tiene que decir `1 con tu modelo`, el herrero tiene
que tener `OrigenApariencia = personalizado`, **y tiene que seguir atendiendo
igual**: apretale E y fijate que se abran las recetas como en el paso 1. Eso es
lo que quiere decir que el sistema está desacoplado de la apariencia.

**Paso 4 — un modelo que no sirve.** Pará el Play. Metele un `Script` adentro
de tu `HerreroGeneral` (click derecho → Insert Object → Script; no importa qué
diga). Apretá Play. Ahora tiene que pasar esto:

* un aviso naranja diciendo que no se pudo usar tu modelo, **con el motivo**
  (`SCRIPT_ADENTRO`);
* la línea de apariencias vuelve a decir `0 con tu modelo`;
* **y el herrero aparece y atiende igual**, con el provisional.

Ese paso es el que importa más de los cuatro. Un modelo con un script adentro
es el caso del modelo bajado de la Toolbox, y lo que no puede pasar es que el
software lo ejecute o que el NPC desaparezca.

**Al terminar:** si querés, borrá el `Script` y dejá el modelo; o borrá toda la
carpeta `ModelosRaidBlox`. Las dos cosas están bien.

**Qué informarme.** Si los tres NPC abrieron su ventana (paso 1), los números
de la línea de apariencias en los pasos 2, 3 y 4, el valor de
`OrigenApariencia` en cada caso, y el texto exacto del aviso del paso 4. Si
algún NPC **no apareció** en alguno de los pasos, eso es lo más importante que
me podés decir.

**Hasta que me pases eso**, el hito 1 de la Etapa F queda como «implementado y
validado localmente», no como probado.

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

## T-017 🔵 Confirmar que el place publicado tiene un `SpawnLocation` neutral

| | |
| --- | --- |
| **Objetivo** | que quien no está en un equipo reaparezca sobre suelo firme |
| **Motivo** | La QA del Paladín en Studio (19/12, defecto QA-ENT-01) encontró que, sin un `SpawnLocation` con `Neutral` y `Enabled`, Roblox pone a quien no tiene equipo sobre el origen del mapa; si ahí no hay suelo, cae y muere al reaparecer. El place de QA no tenía ninguno. No sé si el tuyo lo tiene: no lo puedo ver desde el repo |
| **Place afectado** | el place publicado de RaidBlox (y cada place de zona cuando exista) |

**Pasos**

1. Abrí el place en Studio y apretá **Play**.
2. Abrí la consola (F9) → **Server**.
3. Buscá la línea `[Autodiagnostico]`.

**Validación:** si dice `Todo enganchado`, o si lista problemas y ninguno es «no hay ningún SpawnLocation neutral
habilitado», está bien. Si aparece esa línea: en el Explorador, seleccioná el `SpawnLocation` del punto de llegada
(o insertá uno desde Model → Spawn) y en Propiedades marcá **Neutral** y **Enabled**. Guardá y republicá.

**Resultado esperado:** la línea del autodiagnóstico sin ese problema, en una copia o captura.

---

## T-018 🔵 Paladín: lo que solo puede mirar una persona

| | |
| --- | --- |
| **Objetivo** | pasar el Paladín de «cerrado técnicamente» a «validado en Studio» |
| **Motivo** | Las 30 habilidades ya corrieron en el motor con suites automáticas (19/12, [qa-paladin-studio.md](qa-paladin-studio.md)), pero una suite no ve si la interfaz se entiende, si el mando y el táctil responden o si los efectos se ven. Eso decide el estado `STUDIO_APROBADA` de la matriz de [paladin.md](paladin.md) §8 bis |
| **Place afectado** | cualquiera sincronizado con la rama `fase-4-economia` |

**Pasos:** los de la sección 6, «Pendiente», de [qa-paladin-studio.md](qa-paladin-studio.md): barras y tarjetas, los cinco
segmentos de Fe, el marco del objetivo con escudos y vínculos, los avisos de rechazo, la pantalla de muerte con el
temporizador y el rescate, mando y táctil, y que al volver a entrar se conserven las recargas largas.

**Validación:** por cada punto, una captura o la línea del log que lo muestre, o una nota tuya de qué viste.

**Resultado esperado:** la matriz del Paladín actualizada habilidad por habilidad. Sin evidencia, ninguna pasa a
`STUDIO_APROBADA`.

---

## T-019 🔵 Facciones: Neutral en blanco y los equipos de Roblox

| | |
| --- | --- |
| **Objetivo** | confirmar en el juego la migración de facciones del 19/12 |
| **Motivo** | El renombre Violeta → Neutral, la migración de datos a v6 y los tres `Team` pasaron todas las pruebas fuera de Roblox, pero lo que se ve (colores, lista de jugadores) y el paso por la Guerra solo se confirman con Play. Detalle en [plan-migracion-neutral.md](plan-migracion-neutral.md) |
| **Place afectado** | cualquiera sincronizado con la rama `fase-4-economia` (Studio usa perfiles aparte: no toca a ningún jugador real) |

**Pasos**

1. Play. En F9 → Server, la línea `[Autodiagnostico]` no tiene que listar «falta el equipo de facción».
2. Arriba a la derecha, la lista de jugadores muestra tu nombre bajo un equipo **Neutral**. Si tu perfil de Studio
   era Violeta de antes, también: la migración lo pasa solo.
3. Mirá el piso: el aura es **blanca**. El nombre sobre la cabeza lleva ⚪ y en el chat tu nombre sale blanco.
4. Panel Personaje → Bando: dice Neutral, Rojo y Azul. Elegí Rojo: la lista te pasa al equipo Rojo y el aura se
   pone roja. Volvé a Neutral (hay una espera de 60 s entre cambios).
5. Con la Guerra activa en la zona de pruebas, entrás a un reino. En Personaje, activá «Ignorar Guerra»: tenés que
   volver a tu equipo de facción, no quedar sin equipo.

**Validación:** capturas de la lista de jugadores en los pasos 2, 4 y 5, y del aura blanca.

**Resultado esperado:** las cinco cosas como se describen. Cualquier violeta que veas en algo que no sea un portal
o una piedra de viaje es un resto: decime dónde.

---

## Tareas que todavía no corresponden

Las anoto para que se vea qué viene, pero **no las hagas**: dependen de decisiones o de trabajo mío que no está.

| | Qué | Depende de |
| --- | --- | --- |
| T-004 | Crear `ServerStorage.ModelosRaidBlox` y reemplazar la apariencia de un placeholder | T-009 ya confirmó que `ServerStorage` está protegido, así que falta solo que yo entregue el primer placeholder |
| T-014 | Auditar cada place nuevo cuando exista | que los places existan. Una auditoría de un place no dice nada de otro: el Workspace es por place |
| T-006 | Colocar marcadores de aparición de enemigos | que apruebes la etapa F del [plan-maestro.md](plan-maestro.md) y que yo escriba los contratos |
| T-007 | Llenar la guía de estilo de interfaces | que elijas una de las tres opciones de [plan-interfaces.md](plan-interfaces.md) |
| T-008 | Crear los places de las zonas y pasarme sus PlaceId | T-001 primero, y decidir cómo se mapean tus places a las zonas de la config |
| T-016 | Validar el Asesino: las 30 habilidades, cerraduras, trampas y multijugador, con el procedimiento de [qa-asesino.md](qa-asesino.md) | **postergada por vos** (08/12). Es independiente de la validación visual del `HerreroGeneral` (T-015), que sigue siendo su propia tarea |

## T-020 🔵 Geómetra: lo que solo puede mirar una persona

| | |
| --- | --- |
| **Objetivo** | pasar el Geómetra de «código completo» a «validado en Studio» |
| **Motivo** | Las 30 técnicas ya corrieron en el motor en las dos runas con su efecto medido (`ejecutar.ps1 -Solo Geometra`), y la Simetría, la Ascensión y el Impulso en PvP con cinco jugadores (`ejecutar-multi.ps1 -Solo Geometra -SinMenu`, 38 de 38). Una suite no ve si la vista previa se entiende, si el mando y el táctil responden ni cómo se ven los muros y campos, y no reconecta contra un DataStore real |
| **Place afectado** | cualquiera sincronizado con la rama `fase-4-economia` |

**Pasos**

1. Play. Personaje → Clase → Geómetra. Arriba a la derecha aparece el panel «Geómetra» con la runa física.
2. **P**: aparece un triángulo fantasma verde frente al cursor. **L** cambia a cuadrilátero y hexágono; la rueda
   gira. Apuntá a una pared o al agua: se pone rojo. Clic: queda la figura dorada y el panel la lista con sus
   segundos.
3. Con mando: R1 + ↓ abre la vista previa, A confirma, B cancela, ✚ ←/→ gira, X cambia la forma.
4. En táctil (emulador de Studio): los botones del panel (Triángulo, Girar, Construir, Cancelar).
5. Lanzá Convergencia (barra II) sobre un enemigo dentro del triángulo y Muralla de Vectores sobre una conexión.
6. Construí a mano: 001 en tres puntos y 004 entre ellos (el nodo de partida se elige con «elegir nodo» del panel, o Y en el mando); mirá que la
   conexión se vuelve dorada al cerrar el triángulo. Lanzá Traslación (015) y caminá: el nodo te sigue y, si
   deforma una figura, la figura se pone gris (suspendida).
7. Personaje → «Interfaz: tamaño» al mínimo y al máximo, y cambiá el tamaño de la ventana de Studio: el panel
   del Geómetra se lee y no tapa las ventanas; abrí Habilidades y la Mochila encima y movelas.
8. En el place publicado: usá Fortaleza (020) o Dominio Absoluto (028), salí, volvé a entrar (y, si se puede, a
   otro servidor): la recarga sigue corriendo. Las construcciones no vuelven.

**Validación:** capturas de los pasos 2, 3, 6 y 7 y una línea por paso: funcionó o qué viste.

**Resultado esperado:** todo como se describe. Sin esa evidencia, ninguna técnica pasa a validada.

## T-021 🔵 Ventanas flotantes: mover, redimensionar, organizar y recordar

| | |
| --- | --- |
| **Objetivo** | confirmar con una persona el gestor universal de ventanas y su organización rápida |
| **Motivo** | La suite (`ejecutar.ps1 -Solo Ventanas`, 26 de 29 el 21/12) ya movió, redimensionó, maximizó, aplicó los 7 presets en 4 resoluciones, abrió el menú ⋮, probó el doble clic y el modo ajuste por el mismo código que la entrada. No puede usar un mouse, un dedo ni un mando de verdad, ni juzgar si se lee bien |
| **Place afectado** | cualquiera sincronizado con la rama `fase-4-economia` |

**Pasos**

1. **PC.** Play. Abrí Habilidades (K). Arrastrá la barra de título (también la parte vacía a la derecha del
   nombre): sigue al mouse sin saltar. Llevala contra cada borde: no sale. Doble clic en el título: pantalla
   completa; otro doble clic: vuelve.
2. Arrastrá cada borde y cada esquina. Achicala hasta el mínimo: las filas pasan a columna y se leen. Con el
   candado abierto, «Colocar» sigue funcionando; mover la ventana nunca arrastra una tarjeta.
3. Tocá **⋮**: aparece un menú corto con Posición (Izquierda, Centro, Derecha, Original) y Tamaño (Compacto,
   Mediano, Pantalla completa). Probá cada uno. Abrí la Mochila, ponela a la Derecha y Habilidades a la
   Izquierda: quedan lado a lado. Clic afuera del menú: se cierra.
4. Salí y volvé a entrar: cada ventana está donde la dejaste.
5. Cambiá el tamaño de la ventana de Studio y, en Personaje, «Interfaz: tamaño»: nada queda afuera y la X
   siempre se ve.
6. **Tablet** (emulador de dispositivos, iPad horizontal): arrastrá con el «dedo» el título y la esquina ◢
   (amarilla, abajo a la derecha). ⋮ → Izquierda en una y Derecha en otra.
7. **Teléfono** (emulador, horizontal y vertical): ⋮ ofrece Centro, Original, Mediano y Pantalla completa (sin
   mitades ni compacto). Las ventanas se leen.
8. **Mando.** Con Select entrá a la interfaz, elegí ⋮ y «Mover y ajustar con el mando». La línea de ayuda
   habla solo de botones del mando. Stick: mueve; Y: tamaño; LT/RT: posiciones; LB/RB: otra ventana abierta;
   A: listo; B: cancelar; X: original. Mientras tanto, ningún botón lanza habilidades ni elige objetivo.
9. Personaje → «Restablecer posiciones y tamaños de ventanas» (dos toques): todas vuelven, la escala no
   cambia.

**Validación:** una línea por paso (funcionó o qué viste) y capturas de los pasos 3, 6, 7 y 8.

**Resultado esperado:** todo como se describe.

## Sanador

Ejecutar la suite de humo con `tools/qa-studio/ejecutar.ps1 -Solo Sanador` en un place local. Completar la matriz funcional con dos a cinco clientes según [criterios del Sanador](sanador.md#verificación). Probar selección de Party con mouse, táctil y mando, los límites en distintas resoluciones, recuperación y pérdida de recursos, protección letal compartida y las reservas concurrentes del coordinador.
