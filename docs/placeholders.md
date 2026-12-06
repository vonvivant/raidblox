# Modelos provisionales y reemplazo visual

**Propuesto, pendiente de tu aprobación. No hay ningún placeholder entregado todavía.**

Esto responde a la excepción que autorizaste: que yo construya modelos funcionales provisionales para poder probar
el software sin esperar el arte. Con dos condiciones que son el eje de todo el diseño: **tenés que poder abrirlos y
editarlos en Studio**, y **tus modelos definitivos tienen prioridad y el software no los puede sobrescribir.**

---

> **Estado: implementado el 06/12 (Etapa F, hito 1).** La opción 2 de la sección 1 —`ServerStorage.ModelosRaidBlox`,
> sin tocar el proyecto de Rojo— es la que quedó. El resolutor vive en `NpcFactory` y lo usan los seis sistemas que
> crean NPC, así que la sustitución vale para todos sin cambiar ninguno.
>
> **Cómo poner un modelo tuyo**, en una línea: creá
> `ServerStorage/ModelosRaidBlox/Npc/` y meté adentro un `Model` llamado como el arquetipo (`HerreroGeneral`), o
> como el arquetipo y la facción si querés una versión por bando (`HerreroGeneral_Rojo`). El orden de búsqueda es
> primero la variante de facción y después la compartida.
>
> **Si tu modelo no sirve, el NPC aparece igual.** Pasa por `ValidadorModelo`, que lo rechaza *antes* de clonarlo si
> trae scripts, si no es archivable o si el rig no sirve; en ese caso se avisa con el motivo y se usa el
> provisional. Un NPC que no se ve es un NPC que nadie puede usar: preferimos uno feo que atienda a uno lindo que no
> exista. Al arrancar, la consola dice cuántos salieron de cada origen y qué modelos se rechazaron y por qué.
>
> Cada NPC lleva el atributo `OrigenApariencia` con `personalizado`, `provisional` o `primitivo`, para que se pueda
> ver en el Explorer de dónde salió cada uno. Falta validarlo en Studio: es **T-015**.

## 0. Lo que ya está resuelto por cómo está escrito el código## 0. Lo que ya está resuelto por cómo está escrito el código

Buena noticia antes del plan, porque cambia el tamaño del trabajo.

**La separación entre lo funcional y lo visual ya existe en los enemigos.** Verificado: `EnemyManager.Crear(modelo,
params)` recibe un modelo y guarda todo lo funcional —estadísticas, IA, amenaza, aportes, facción, botín— en una
tabla del servidor indexada por ese modelo. El modelo es solo el cuerpo. Y lo que el software le toca es poquísimo:
`Humanoid`, `HumanoidRootPart` o `PrimaryPart`, `DisplayName`, `WalkSpeed` y la escala.

Eso significa que **la arquitectura admite reemplazar el rig completo**, no solo cambiar un MeshPart: el software no
mira el interior del modelo. No hay que rediseñar nada; hay que agregar un paso de búsqueda antes de crear el
modelo procedural.

Ojo con la conclusión apresurada, que en la primera versión de este documento saqué de más: que la **arquitectura**
lo admita no significa que cualquier rig con `Humanoid` y raíz **funcione**. Para animarse necesita `Animator` y
`Motor6D`; para caminar, no estar anclado; para pelear, colisiones razonables. Eso es el validador de §2.

Hoy `crearModelo` llama a `Players:CreateHumanoidModelFromDescription` con un color, y si eso falla arma una figura
simple. O sea que ya hay un rig R15 de verdad: el placeholder no arranca de cero.

---

## 1. Dónde viven los modelos

> **Corrección del 05/12.** La primera versión de este documento decía que una carpeta
> `ReplicatedStorage.ModelosRaidBlox` creada a mano quedaba "fuera del alcance de Rojo". **Era falso y el error era
> mío.** `ReplicatedStorage` está declarado con `$path` en `default.project.json`, y en Rojo
> `$ignoreUnknownInstances` vale `false` por omisión cuando hay `$path`: **todo lo que agregues a mano ahí lo borra
> el próximo sync.** Lo verifiqué sobre el proyecto real. Lo que sigue es el diseño corregido.

### El mapa de quién puede borrar qué

Verificado nodo por nodo sobre `default.project.json`:

| Nodo | ¿Tiene `$path`? | ¿Rojo borra lo que agregues? |
| --- | --- | --- |
| `ReplicatedStorage` | sí | **SÍ** |
| `ReplicatedStorage.CustomizableItems` (y sus dos hijos) | no, con `$ignoreUnknownInstances: true` | no |
| `ServerScriptService` | sí | **SÍ** |
| `StarterPlayer.StarterPlayerScripts` | sí | **SÍ** |
| `StarterPlayer.StarterCharacterScripts` | sí | **SÍ** |
| `ReplicatedFirst` | sí | **SÍ** |
| **`ServerStorage`** | **no figura en el proyecto** | **no: Rojo no tiene ninguna ruta ahí** |

### Las tres opciones, con sus riesgos

**Opción 1 — `ReplicatedStorage.ModelosRaidBlox` con `$ignoreUnknownInstances: true`.**
Se agrega un nodo al proyecto de Rojo, igual que ya está hecho con `CustomizableItems`.
*Ventaja:* el cliente puede leerla si alguna vez hace falta, y es el patrón que el proyecto ya usa y que funciona.
*Riesgo:* la protección es **una línea de configuración**. Si alguien la borra en un refactor, o la quita sin
entender para qué estaba, la carpeta vuelve a ser borrable y nadie se entera hasta perder el trabajo. Además
depende de que Rojo mantenga ese comportamiento.
*Y un riesgo que no es obvio:* esa protección impide que Rojo borre lo que **agregás**, pero no impide que
sobrescriba un objeto que **tenga el mismo nombre** que uno del repo.

**Opción 2 — `ServerStorage.ModelosRaidBlox`, sin tocar el proyecto de Rojo.**
*Ventaja:* `ServerStorage` **no figura en `default.project.json`**, así que Rojo no tiene ninguna ruta hacia ahí.
No es una protección configurable que alguien pueda desactivar: es la ausencia de un camino. Es el nivel de
seguridad más alto disponible, y no necesita que se apruebe ningún cambio de Rojo.
*Riesgo:* el cliente no puede leer `ServerStorage`. Sirve para todo lo que **clona el servidor** —enemigos, jefes,
NPC, objetos del mundo— y **no sirve** para los modelos de equipo: verifiqué que `PersonalizadorUI.client.luau:933`
llama a `Personalizador.Catalogo()`, que camina `ReplicatedStorage.CustomizableItems` desde el cliente para
previsualizar armas y armaduras.
*Riesgo:* existe solo en el place, no en el repo, así que hay que respaldarla. Es contenido tuyo, igual que el mapa,
y entra en el mismo procedimiento de [respaldos-visuales.md](respaldos-visuales.md).

**Opción 3 — separar por dueño y por servicio. ← la que recomiendo**

```
ServerStorage/
└── ModelosRaidBlox/        ← TUYO. Rojo no tiene ninguna ruta a ServerStorage.
    ├── NPC/ MOB/ BOSS/ OBJETO/   Modelos definitivos que clona el servidor.

ReplicatedStorage/
├── CustomizableItems/      ← TUYO para equipo. Ya protegido con $ignoreUnknownInstances.
│   ├── Armas/ Armaduras/         El cliente los previsualiza: tienen que estar acá.
│
└── Plantillas/             ← MÍA. Del repo, Rojo la maneja y la sobrescribe.
    └── NPC/ MOB/ BOSS/ OBJETO/   Placeholders. No editar: el sync lo deshace.
```

Orden de búsqueda del software, por id lógico:

1. `ServerStorage/ModelosRaidBlox/<categoria>/<IdLogico>` → **si está, usa ese y no mira más.**
2. `ReplicatedStorage/Plantillas/<categoria>/<IdLogico>` → el placeholder.
3. El modelo procedural de hoy, como último recurso.

*Por qué así:* tus modelos definitivos quedan en un servicio donde Rojo **no puede** llegar, sin depender de una
línea de configuración; mis placeholders quedan en un lugar que Rojo maneja, que es lo correcto porque vienen del
repo; y los dos están en servicios distintos, así que no hay forma de que uno pise al otro ni por nombre.
*Riesgo que queda:* son dos lugares para recordar. Mitigado por la línea del informe de arranque que dice de dónde
salió cada modelo, en cada arranque.

### Antes de poner un solo modelo definitivo: validar la protección

Como pediste, **no se incorpora ningún modelo definitivo hasta comprobar que Rojo no puede sobrescribirlo.** La
comprobación es concreta y lleva cinco minutos; está escrita como tarea T-009 en
[tareas-studio.md](tareas-studio.md): crear una carpeta de prueba con un objeto cualquiera, sincronizar, y
confirmar que sigue ahí. Hasta que esa prueba esté hecha y confirmada por vos, el catálogo de placeholders queda
vacío.

### Qué archivos se van a generar, exactamente

Como pediste, esto queda escrito antes de crear nada. **Hoy no existe ninguno de estos archivos.**

| Archivo | Qué es | Quién lo maneja |
| --- | --- | --- |
| `src/ReplicatedStorage/Plantillas/MOB/Lobo.rbxmx` | placeholder del lobo | yo, del repo |
| `src/ReplicatedStorage/Plantillas/MOB/<IdLogico>.rbxmx` | uno por enemigo | yo |
| `src/ReplicatedStorage/Plantillas/BOSS/<IdLogico>.rbxmx` | uno por jefe | yo |
| `src/ReplicatedStorage/Plantillas/NPC/<IdLogico>.rbxmx` | uno por oficio | yo |
| `src/ReplicatedStorage/Plantillas/OBJETO/<IdLogico>.rbxmx` | nodos, estaciones, cofres | yo |
| `src/ServerScriptService/Systems/ResolucionModelos.luau` | la cadena de búsqueda y el validador de compatibilidad | yo |
| `ServerStorage.ModelosRaidBlox` | **no es un archivo:** lo creás vos en el place | vos |

El formato es **`.rbxmx`, no `.rbxm`**. (cite index="19-1">Rojo soporta modelos binarios (`.rbxm`) y XML
(`.rbxmx`) generados por Roblox Studio u otra herramienta</cite>, pero (cite index="27-1">el soporte de `rbxmx` es
muy bueno, mientras el de `rbxm` todavía es temprano, con fallas y le faltan funciones</cite>. Además `.rbxmx` es
XML, así que git lo versiona y se puede diffear.

---

## 2. Qué tiene que tener un modelo para que el software lo acepte

Acá corrijo otra cosa que dije de más: **no alcanza con que un modelo tenga `Humanoid` y `HumanoidRootPart`.** Eso
es lo mínimo para que no se caiga, no lo suficiente para que camine, se anime, colisione y pelee. Tenías razón.

### Validador de compatibilidad

El validador va a revisar, por capas, y **reportar** sin tocar nada:

| Capa | Qué revisa | Si falla |
| --- | --- | --- |
| **Estructura** | es un `Model`; tiene `PrimaryPart` o `HumanoidRootPart`; la raíz es `BasePart` | rechazo: sin esto no hay posición |
| **Humanoid** | existe un `Humanoid` con un `Animator` hijo. **Solo para NPC, mob y jefe**: a un objeto no se le exige | rechazo: el software maneja vida y movimiento por el `Humanoid`, y sin `Animator` no se reproduce ninguna animación |
| **Tipo de rig** | `Humanoid.RigType` (R6 o R15) y si la estructura de partes coincide con lo que declara | aviso: un R15 declarado con partes de R6 camina mal |
| **Articulaciones** | `Motor6D` **o** `Bone` (los dos sirven, y los rigs híbridos también), y que los `Motor6D` tengan `Part0` y `Part1` | rechazo si no hay ninguno de los dos: el rig no se anima, solo se desliza |
| **Animaciones** | si el modelo trae `Animation` propias, que sus `AnimationId` no estén vacíos | aviso |
| **Escala** | `Humanoid.BodyDepthScale` y familia, más el tamaño de la raíz | aviso si difiere mucho de la escala de la config |
| **Torso** | que existan las partes con los nombres clásicos | **aviso, no rechazo**: un rig personalizado o skinneado puede no tenerlas y funcionar |
| **Clonabilidad** | `Archivable` del modelo y de **cada descendiente** | rechazo: sin el primero `Clone` devuelve nil, y sin el segundo la copia sale incompleta y en silencio |
| **Movimiento** | que **ninguna** parte del rig esté anclada (`Anchored`), no solo la raíz | rechazo: con una sola parte anclada no camina |
| **Canales** | que no traiga `RemoteEvent`, `RemoteFunction` ni `BindableEvent` propios | rechazo: un modelo visual no necesita canales de comunicación |
| **Attachments** | los `Attachment` que la IA y el combate esperen, cuando los haya | aviso con la lista de los que falten |
| ~~Colisiones~~ | **no se revisa, a propósito.** Ver abajo | — |
| **Seguridad** | ningún `Script`, `LocalScript` ni `ModuleScript` adentro | **rechazo**, ver abajo |

**Las colisiones no se revisan, y es deliberado.** La primera versión de esto marcaba la raíz sin `CanCollide`
como un problema, y estaba mal por dos motivos: en un rig lo normal es justamente que `HumanoidRootPart.CanCollide`
sea false y que colisionen las otras partes, y además el motor **reescribe** `CanCollide` en las partes del
personaje en tiempo de ejecución, así que leerlo en modo edición no predice nada. La pregunta "¿colisiona bien?" no
se contesta leyendo propiedades: está en los criterios de la prueba manual, que corrés vos.

**No modifico el rig para hacerlo compatible.** Si algo falla, el informe dice qué y vos decidís: arreglarlo en
Studio, o pedirme que relaje un requisito si resulta que era de más.

### Lo que no puedo verificar yo, y cómo lo resolvemos

**No tengo Roblox.** No puedo abrir Studio, no puedo darle Play, no puedo mirar si una animación se ve bien. Un
validador estático que lea la estructura de un modelo es lo más lejos que llego, y eso **no prueba que el rig
funcione**: prueba que tiene las piezas que debería tener.

Así que la compatibilidad de un rig se declara en dos pasos, y el segundo es tuyo:

1. El validador dice "estructuralmente compatible" o lista qué falta. Eso lo corro yo.
2. Vos lo probás en Studio con una lista de criterios concretos que te entrego, y me pasás el resultado.

**Hasta que llegue tu resultado, el modelo queda como "compatibilidad sin verificar".** No voy a escribir que un
modelo fue probado sin evidencia tuya o del log. Los criterios de la prueba manual van a ser del tipo: aparece sin
caerse al vacío; camina hacia el jugador; la animación de caminar se reproduce; recibe daño y muere; el cadáver
desaparece; el botín cae donde debía.

### Los dos atributos del contrato

| Atributo | Para qué |
| --- | --- |
| `Visual` | `"Placeholder"`, `"Provisional"` o `"Definitivo"`. Lo pone quien hizo el trabajo |
| `EscalaFijada` | `true` = "este modelo ya tiene el tamaño que quiero". Hoy el software hace `modelo:ScaleTo(params.Escala)` con el valor de la config, y sobre un modelo tuyo eso sería modificar tu trabajo |

---

## 2b. Modelos importados de fuentes externas

Política estricta, porque un modelo del Creator Store es código de un desconocido corriendo en tu servidor.

**Qué se inspecciona:** `Script`, `LocalScript`, `ModuleScript` en cualquier descendiente; `RemoteEvent` y
`RemoteFunction` escondidos; `HttpService` o `require(<número>)` en cualquier fuente; `Sound` con ids ajenos;
`Decal` y `Texture` con ids ajenos.

**Cuándo se revisa, que es la parte que importa:** **antes de clonar y antes de parentear.** Detectarle un script
a un modelo después de haberlo puesto en el Workspace no sirve de nada: en ese momento ya corrió.

Eso no queda en una promesa, lo impone la forma de la API. `ValidadorModelo.ClonarSiAprueba(origen)` es el único
camino sancionado para obtener una copia: revisa el **origen** en su carpeta de almacenamiento y, si no aprueba,
devuelve `nil` y la copia **nunca se crea**. Nunca parentea el resultado: eso lo decide quien llama, con un modelo
ya aprobado en la mano. Y entre la revisión y el clon no hay un solo yield, así que nada puede meterle un script en
el medio.

El módulo es `ReplicatedStorage/Modules/ValidadorModelo.luau` y ya está escrito, con 25 pruebas automáticas
(`python3 tests/run.py`) que cubren modelos válidos de los tres tipos de rig, inválidos, no archivables, con
descendientes no archivables, con scripts de cada clase, con canales, y los dos modos de copia fallida.

**Lo que todavía NO pasa:** ningún sistema de gameplay lo llama. Lo usa el auditor, que solo informa. La etapa F
tiene que integrarlo en **todas** las rutas de resolución de modelos — no en una, en todas, porque una ruta que no
pase por ahí es un agujero por donde entra un modelo sin revisar. Hasta entonces la garantía vive en la forma de la
API y no está ejercida por ningún camino del juego.

**Y el límite del validador, que conviene tener presente:** protege el camino que va de una carpeta de
almacenamiento al mundo. **No protege el momento de la importación.** Si arrastrás un modelo del Creator Store
directo al Workspace, sus scripts corren ahí mismo, antes de que el validador exista para esa instancia. Por eso el
procedimiento de §3 importa siempre a `ServerStorage` primero: los scripts no se ejecutan ahí, así que hay tiempo
de revisar.

**Qué pasa si encuentra algo:**

- **Se rechaza el modelo entero**, con un informe que dice qué encontró y dónde.
- **No se borra nada.** Borrarte un script de un modelo tuyo sería modificar tu trabajo sin permiso, y además te
  dejaría sin saber qué había. El informe te dice qué sacar; lo sacás vos.
- **Nunca se ejecuta.** El modelo no llega a existir dentro de un contenedor que ejecuta.

**Qué NO hago:** no voy a intentar decidir si un script externo es malicioso leyendo su código. No tengo forma de
saberlo con certeza y un falso negativo es caro. La regla es más simple y más segura: **un modelo funcional no
lleva scripts adentro.** Toda la lógica vive en el software, que está en el repo y es auditable.

## 3. Cómo reemplazar la apariencia (el procedimiento)

**Todavía no hay ningún placeholder, así que no hay nada que reemplazar.** Lo que sigue es el procedimiento que vas
a recibir cuando lo haya, escrito ahora para que lo revises antes de que exista. El Lobo es un ejemplo.

1. En Studio, con Rojo conectado, abrí el **Explorador** (si no lo ves: pestaña *Vista* → *Explorador*).
2. Buscá `ReplicatedStorage` → `Plantillas` → `MOB` → `Lobo`. Ése sería mi placeholder.
3. **No lo edites ahí.** Clic derecho → *Copiar*. Lo que está en `Plantillas` lo maneja Rojo y lo sobrescribe.
4. Andá a **`ServerStorage`** (está en el Explorador, más abajo que `ReplicatedStorage`). Si no existe la carpeta:
   clic derecho en `ServerStorage` → *Insertar objeto* → `Folder`, nombre exacto `ModelosRaidBlox`. Adentro, otra
   `Folder` llamada `MOB`.
5. Clic derecho en `MOB` → *Pegar en*. Ahora tenés tu copia, en un servicio donde **Rojo no tiene ninguna ruta**.
6. Reemplazá su apariencia: cambiale las partes, el mesh, los colores, o **borrá todo adentro y pegá tu rig
   completo**. El validador te va a decir si le falta algo (§2).
7. Verificá que el `Model` se siga llamando exactamente `Lobo`, y que **no haya ningún script adentro**.
8. En *Propiedades*, abajo, sección **Atributos**: `Visual` = `Definitivo`. Si tu modelo ya tiene el tamaño
   correcto, agregá `EscalaFijada` = `true`.
9. Guardá el place y dale *Play*.
10. **Respaldalo.** `ServerStorage.ModelosRaidBlox` vive en el place, no en el repo: exportá la carpeta como
    `.rbxmx` a `assets/mundo/` según [respaldos-visuales.md](respaldos-visuales.md).

### Cómo verifica el software que lo reconoció

El informe de arranque va a imprimir, por categoría, de dónde salió cada modelo:

```
[Modelos] MOB/Lobo: ServerStorage.ModelosRaidBlox (Definitivo) — compatible
[Modelos] MOB/Goblin: ReplicatedStorage.Plantillas (Placeholder)
[Modelos] BOSS/Guardian: procedural (no hay modelo)
[Modelos] MOB/Oso: RECHAZADO — tiene un Script adentro (Oso.Comportamiento)
[Modelos] NPC/Herrero: RECHAZADO — sin Animator en el Humanoid
```

Esa línea es el "validar que el software reconozca el modelo definitivo" de tu punto 4.7, y no requiere que
confíes en mi palabra: lo dice el juego.

---

## 3c. Los tres orígenes de la apariencia, en orden

| Origen | De dónde sale | Cuándo se usa |
| --- | --- | --- |
| `personalizado` | `ServerStorage.ModelosRaidBlox.Npc.<Arquetipo>` o `<Arquetipo>_<Faccion>` | existe y pasa la validación |
| `provisional` | un R15 armado con `HumanoidDescription`, del color del arquetipo | no hay modelo tuyo, o el que hay fue rechazado |
| `primitivo` | una `Part` sola | falló `CreateHumanoidModelFromDescription` (sin red, por ejemplo) o el modelo no tenía parte raíz |

El provisional se arma **solo si hace falta**: `CreateHumanoidModelFromDescription` es una llamada al motor, y
construirlo para después descartarlo sería trabajo tirado por cada NPC.

Los NPC que vos colocás a mano en el mapa (tag `NpcArquetipo`) **no pasan por este resolutor**: ya son tu modelo,
puesto por vos, en el lugar que elegiste. El software les engancha el prompt y la conducta encima y no les toca la
apariencia.

## 4. Catálogo de placeholders

**Vacío.** No hay ninguno entregado. Cuando apruebes, el orden que propongo —de lo que más desbloquea pruebas a lo
que menos— es:

| Prioridad | Categoría | Qué | Por qué primero |
| --- | --- | --- | --- |
| 1 | MOB | los 3 enemigos del inventario | sin enemigos no se puede probar nada de combate |
| 2 | BOSS | los 2 jefes de mundo | el jefe es lo que más sistemas cruza (amenaza, fases, botín, recompensa) |
| 3 | NPC | 3 o 4 oficios representativos, no los 39 | con cuatro se prueba el patrón entero |
| 4 | OBJETO | nodo, estación, cofre, portal | hoy son partes sueltas; un modelo mínimo hace la prueba más legible |

Cuando haya placeholders, esta tabla pasa a listar cada uno con su id lógico, su estado visual y si ya tiene un
modelo definitivo tuyo. Y se va a generar desde el código y el mundo, no a mano: tu punto 13.

---

## 5. Edición persistente vs. ejecución del juego

Esta distinción la aclaraste vos y es importante tenerla escrita, porque sin ella la regla "el software no toca el
mundo" sería absurda: un juego sin instancias nuevas no es un juego.

**Durante una partida el software SÍ puede** crear, clonar, mover y destruir instancias: enemigos, NPC, jefes,
proyectiles, efectos de habilidades, efectos de combate, botín en el piso, objetos temporales, el equipo visible
sobre el personaje, las parcelas que dibuja `ParcelaManager`, las salas de mazmorra, la arena de la Guerra. Todo eso
es ejecución normal y vive y muere con el servidor: cuando el servidor se apaga, no queda nada.

**Lo que el software no hace, nunca, es edición persistente:** cambiar tu mapa, tu terreno, tu iluminación, tus
materiales, las posiciones que diseñaste, tus modelos definitivos, ni nada que quede guardado en el place.

La prueba práctica para distinguirlas: **¿sobrevive al apagado del servidor?** Si sí, es edición persistente y
necesita tu autorización. Si no, es ejecución.

| Operación | Qué es | ¿Permitido? |
| --- | --- | --- |
| Clonar un lobo y parentarlo a Workspace al empezar la partida | ejecución | **sí** |
| Destruir el cadáver del lobo a los 5 s | ejecución | **sí** |
| Dibujar la grilla de un barrio de parcelas al arrancar el servidor | ejecución | **sí** |
| Mover un `Model` que vos colocaste en el mapa | edición persistente | **no** |
| Reescalar tu modelo definitivo con `ScaleTo` | edición persistente sobre tu arte | **no** (de ahí `EscalaFijada`) |
| Crear la carpeta `ModelosRaidBlox` por su cuenta | edición persistente | **no**: la creás vos |
| Borrar un script de tu modelo | edición persistente | **no**: se rechaza y se informa |
| Guardar algo en el place desde un script | edición persistente | **no** |

## 6. Lo que este diseño NO hace, a propósito

- **No coloca nada en tus mapas.** El software clona modelos cuando un marcador tuyo o una config se lo pide. Nunca
  decide una posición.
- **No crea carpetas en el place publicado.** `ServerStorage.ModelosRaidBlox` la creás vos, en el paso 4. Si no
  existe, el software usa el placeholder y lo dice en el log; no la crea por su cuenta.
- **No modifica un modelo marcado `Definitivo`**, más allá de leer su `Humanoid` y su raíz. Sin escala, sin
  recolorear, sin reemplazar partes.
- **No borra scripts de tus modelos.** Los rechaza y avisa.
