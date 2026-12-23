# Plan maestro de RaidBlox

Planificación actualizada con las decisiones del 05/12/2026. **Nada de las etapas B a J está ejecutado.** Este
documento es para aprobar, discutir o reordenar; no se toca un sistema existente antes de eso.

---

## Estado real, sin adornos

El estado de git **no se escribe acá**: se genera. Corré `./tools/estado.sh` y lo tenés al día en `docs/estado-git.md` — rama, último commit, si el remoto está al día, el estado de los dos PR y el sello
de versión. Un commit copiado a mano en un documento queda viejo en la sesión siguiente, y después nadie sabe si
lo que lee es el estado actual o una foto vieja. (Eso ya pasó en este documento: decía un commit que dejó de ser
el último en cuanto se hizo el siguiente.)

Lo que sí es estable y vale escribir:

| | |
| --- | --- |
| Rama de trabajo | `fase-4-economia` |
| PR #2 | `fase-4-economia` → `fase-3-combate`, **abierto, sin fusionar** |
| PR #1 | `fase-3-combate` → `main`, **abierto, sin fusionar** |
| En `main` | las fases 1 y 2 nada más |
| Nada publicado | la última publicación fue antes de la sesión de pruebas del 08/11 |
| Verificación | `./tools/verificar.sh` → `RESULTADO: APROBADO` |
| Probado en Roblox | la persistencia de la Fase 1, el 08/11. **Nada más** |

Esa última línea es el riesgo más grande del proyecto y conviene no perderla de vista: **hay unas 57.700 líneas de
Luau que nunca corrieron.** Pasan tipos, linter y 147 pruebas de reglas puras, lo que descarta una clase de errores
pero no la clase que aparece cuando algo se ejecuta. Por eso el plan prioriza lo que desbloquea probar en Studio,
como pediste en tu punto 12.

---

## Dos estados distintos, y conviene no mezclarlos

Un entregable pasa por dos validaciones que no se sustituyen entre sí:

| Estado | Qué significa | Quién lo puede afirmar |
| --- | --- | --- |
| **Implementado y validado localmente** | compila con tipos estrictos, pasa el linter, las reglas estáticas y las pruebas de reglas puras. O sea: no tiene errores de los que una máquina pueda encontrar sin ejecutar el juego | yo, con `./tools/verificar.sh` |
| **Probado funcionalmente en Roblox Studio** | alguien lo corrió, miró lo que pasó y lo informó | **vos**, o una línea del log |

El primero **no implica** el segundo, y la mayor parte de este proyecto está en esa brecha: ~57.700 líneas
validadas localmente y nunca ejecutadas. Un sistema en el primer estado puede fallar de todas las maneras que
aparecen cuando algo corre de verdad: una propiedad que el motor reescribe, un orden de carga, dos jugadores a la
vez.

**Nunca voy a escribir que algo está probado por haber pasado la verificación local.** Y cuando me pases un log,
lo primero que voy a mirar es el sello de versión, porque un log de una versión que no contiene la implementación
no prueba nada sobre ella.

### Estado hoy de cada etapa

| Etapa | Validado localmente | Probado en Studio |
| --- | --- | --- |
| A — herramientas, documentación, respaldos | ✅ | — (no hay nada que probar en el juego) |
| C — auditoría del Workspace | ✅ | **✅ aprobada** (05/12, T-010 + T-011): corre en modo edición, detecta objetos, informa etiquetas y atributos, propone nombres y marca los problemas. Los seis criterios cubiertos |
| C — protección de `ServerStorage` | — | **a medias** (05/12): la carpeta sobrevive al sync ✅; que no se tocara nada visual, sin verificar → T-012 |
| C — `ValidadorModelo` | ✅ 25 pruebas | **no**, y además **ningún sistema de gameplay lo llama**: eso es etapa F |
| Fases 1 a 7 y todo lo posterior | ✅ | **no**, salvo la persistencia de la Fase 1 (08/11) |
| D — Violeta → Neutral (datos v6) | ✅ 19/12: hostilidad congelada, migración probada, regla 23 | **en el motor, por suite** (19/12, `FAC-02`, `05`, `07`, `09`); falta mirarlo una persona |
| E — equipos de facción | ✅ 19/12: `FaccionesManager`, préstamo a la Guerra, regla 24 | **en el motor, por suite** (19/12, `FAC-01`, `03`, `04`, `06`, `08`); falta la lista de jugadores vista por una persona |
| B, F, G, H, I, J | — sin ejecutar | — |

## Principios que gobiernan todo el plan

Las decisiones nuevas, destiladas a reglas que se pueden verificar:

1. **El software descubre, no coloca.** Ningún sistema crea, mueve, redimensiona ni reorienta un objeto del
   Workspace. Si falta algo, lo avisa en el log.
2. **El software identifica por ID, atributos y etiquetas, nunca por `Instance.Name`.** Ya es así; la convención de
   nombres existe para que vos navegues el Explorador, no para que el código busque.
   ([convenciones-nombres.md](convenciones-nombres.md))
3. **Tus modelos definitivos tienen prioridad y son intocables.** Viven en una carpeta que el proyecto de Rojo no
   conoce. ([placeholders.md](placeholders.md))
4. **Un dato, un lugar.** Si el nivel de un enemigo está en la config y en el nombre del objeto, uno de los dos va a
   mentir. Las herramientas de documentación se generan del código, nunca a mano.
5. **Las pruebas van antes del cambio que podrían atrapar**, no después. Vale sobre todo para PvP.
6. **Una tarea manual no está hecha hasta que vos lo confirmes** o lo demuestre el log.
   ([tareas-studio.md](tareas-studio.md))
7. **Nada se publica ni se toca en datos reales sin tu autorización.**

---

## Las etapas

### A ✅ Herramientas, validaciones, documentación y respaldos — *hecha*

`./tools/verificar.sh` (6 pasos), `rokit.toml` con las versiones fijadas, 4 reglas estáticas,
`tests/inventario.py`, y los documentos de contratos, respaldos, registro de places y planes. Sin tocar `src/`.

---

### B 🔵 Protección de Rojo — *el número llegó, falta saber de qué place es*

**Qué.** `servePlaceIds` con el PlaceId real; `$ignoreUnknownInstances: true` en `StarterCharacterScripts`;
`emitLegacyScripts` explícito. La configuración completa está escrita en
[rojo-sincronizacion.md](rojo-sincronizacion.md).

**Por qué.** Hoy Rojo puede sincronizar a cualquier place abierto y tenés dos en la cuenta; y
`StarterCharacterScripts` se sincroniza **con borrado**, así que un `Animate` propio tuyo —que es trabajo de tu
columna— desaparece en el próximo sync. Es la guía de Roblox para este problema exacto:
(cite index="26-1">agregar `servePlaceIds` al archivo de proyecto para que Rojo solo sincronice a los places que
listes</cite>.

**Depende de.** T-013. El PlaceId llegó el 05/12 (`124089919373231`), pero en la cuenta hay dos experiencias y el
auditor informa el id del place abierto, no su nombre: todavía no se sabe si ése es "RaidBlox" o la "Experiencia sin
título". Escribir `servePlaceIds` con el id equivocado autorizaría justo el place que ese campo existe para
excluir, así que falta confirmarlo. Los otros dos cambios (el `$ignoreUnknownInstances` de
`StarterCharacterScripts` y el `emitLegacyScripts` explícito) no dependen de nada.

**Criterios de aceptación.** `./tools/verificar.sh` verde; Rojo conecta al place autorizado y **se niega** a otro;
un script puesto a mano en `StarterCharacterScripts` sobrevive a un sync; el log arranca con
`[Autodiagnostico] Todo enganchado`.

**Riesgo.** Bajo. El modo de falla es que Rojo no conecte, que es molesto y reversible en un commit.

**Reversión.** `git revert` del commit. No toca datos.

---

### C ✅ Herramienta de inventario y validación del Workspace — *validada localmente, sin probar en Studio*

**Qué.** Dos herramientas de **solo lectura** que corren dentro de Studio:

- **Inventario**: recorre el Workspace y exporta, por objeto relevante, los datos de tu punto 8 (ruta, nombre,
  clase, tipo funcional, atributos, etiquetas, identificadores, dependencias, estado de integración, scripts
  detectados, convención incumplida, requisitos faltantes). Sale como CSV por la consola, que copiás y me pegás;
  `tests/importar-inventario.py` lo convierte en un documento del repo.
- **Validación**: detecta IDs duplicados, etiquetas incorrectas, atributos faltantes, modelos incompatibles,
  referencias inválidas, PlaceIds sin configurar, modelos funcionales sin contrato y placeholders pendientes de
  reemplazo. Además **propone** el nombre técnico correcto derivado de la config.

**Ninguna de las dos modifica nada.** No renombran, no etiquetan, no mueven.

**Por qué va primera.** Es la única etapa con riesgo cero que además nos da datos a los dos: hoy yo no sé qué
tenés colocado en el mundo y vos no sabés qué le falta a cada objeto para funcionar. Todo el resto del plan se
ordena mejor sabiéndolo.

**Depende de.** Nada. Es código nuevo que no toca ningún sistema.

**Criterios de aceptación.** Corre en Studio sin errores; el CSV tiene una fila por objeto relevante; la validación
no reporta falsos positivos sobre los objetos que sí están bien; `tests/importar-inventario.py` genera el documento.

**Riesgo.** Nulo: solo lee.

**Tu tarea.** Correrla desde la barra de comandos de Studio —**no hace falta Play**— y pegarme la salida. El paso
a paso está en [auditoria-workspace.md](auditoria-workspace.md), y es la tarea T-010 de
[tareas-studio.md](tareas-studio.md).

**Entregado.** `AuditorWorkspace.luau`, `ValidadorModelo.luau` (con 25 pruebas), el sello de versión (`Version.luau` + `tools/sellar-version.sh`),
`tools/importar-inventario.py`, la quinta regla estática y las instrucciones. La validación de compatibilidad de
rigs quedó incluida acá, aunque pertenecía a la etapa F, porque el auditor ya recorre los modelos y era el lugar
natural: lo que falta de F es la cadena de resolución, no la validación.

---

### D ✅ Migración Violeta → Neutral — *hecha el 19/12, ejecutada en el motor por la suite de QA*

**Qué.** El plan completo, con los ocho entregables, está en
[plan-migracion-neutral.md](plan-migracion-neutral.md). En resumen: una prueba que congela la tabla de hostilidad
de PvP **antes** de tocar nada; después el renombre (111 apariciones, 20 archivos de `src/`); después la migración
de datos v5→v6, seis líneas e idempotente por construcción.

**Lo que hace que esto sea más barato de lo que parece.** El código **ya usa "Neutral"** para este concepto en la
capa de NPC, y `NpcManager.FaccionDe` ya traduce Violeta→Neutral. No estamos inventando un nombre: estamos
borrando un duplicado. Ningún sistema de NPC cambia de comportamiento.

**Depende de.** La prueba de hostilidad. Nada más.

**Criterios de aceptación.** Los de §4 del plan de migración, incluidos los cinco puntos de revisión visual y la
regla estática nueva que impide que "Violeta" reaparezca en `src/` fuera de la migración histórica.

**Riesgo.** Medio, y está en un solo lugar: `BandoManager` decide el fuego amigo con
`atacante.Team ~= nil and atacante.Team == objetivo.Team`, y ese `~= nil` es hoy lo único que impide que
`nil == nil` haga a todos compañeros. El renombre no lo toca; la etapa E sí. Por eso van separadas.

**Reversión.** El renombre, con `git revert`. La migración de datos **no**: volver atrás cuesta otra migración
hacia adelante. Mitigación: todo se prueba en Studio, que usa almacenes separados con sufijo `_Studio`, **sin
tocar un solo perfil real**.

---

### E ✅ Teams y `FaccionesManager` — *hecha el 19/12, ejecutada en el motor por la suite de QA*

**Qué.** Los tres `Team` (`Azul`/Really blue, `Rojo`/Really red, `Neutral`/White, los tres con
`AutoAssignable = false`), declarados en el proyecto de Rojo y garantizados de forma idempotente por un
`FaccionesManager` que además sincroniza `Faccion` → `player.Team` en la carga y en cada cambio, y expone
`Restaurar(player)` para que salir de la Guerra te devuelva a tu equipo en vez de dejarte sin ninguno.

**Por qué los equipos no existen hoy.** No es un bug: nunca existieron. El proyecto declara `Teams` vacío, el único
`Instance.new("Team")` está en la Guerra y crea otra cosa ("Reino Azul"/"Reino Rojo"), y ese código sale antes de
crearlos si no hay mapa de Guerra.

**Depende de.** La etapa D (el renombre) y su prueba de hostilidad.

**Criterios de aceptación.** `Teams` tiene exactamente tres equipos con los colores exactos; la prueba de
hostilidad sigue pasando **sin cambios**; con dos clientes, entrar y salir de la Guerra devuelve al jugador a su
equipo de facción; reconectar y cambiar de zona lo conservan.

**Riesgo.** El de `BandoManager` descrito arriba. La prueba existe para esto.

**Cómo quedó (19/12).** Los equipos no se declaran en el proyecto de Rojo: `FaccionesManager` los busca por nombre
y, si no están, los crea al arrancar (si los hacés a mano, los usa y les corrige color y `AutoAssignable`). En un
place con la Guerra hay cinco equipos: los tres de facción y los dos reinos. La Guerra toma al jugador con
`FaccionesManager.Reclamar` mientras juega y lo devuelve con `Soltar`, que lo pone en su facción **actual** (si
aportó a un reino siendo Neutral, vuelve como Rojo o Azul). La regla estática 24 impide `.Team = nil` y que otro
sistema asigne equipos; el autodiagnóstico avisa si falta alguno de los tres. En el motor (19/12,
`ejecutar.ps1 -Solo Facciones`): 11 de 11 casos. Pendiente: verlo una persona (T-019) y reconectar en el place
publicado.

**Nota de nomenclatura.** `Teams.Neutral` (el equipo), `Player.Neutral` (propiedad de Roblox) y
`SpawnLocation.Neutral` (restricción de aparición) son tres cosas distintas que se escriben igual. El código y la
documentación los van a nombrar siempre con su contenedor adelante para no confundirlos.

---

### F 🔵 Resolución de modelos y placeholders

**Lo primero de esta etapa, y no es negociable:** integrar `ValidadorModelo.ClonarSiAprueba` en **todas** las
rutas de resolución de modelos. No en la principal: en todas. Una ruta que no pase por ahí es un agujero por donde
entra un modelo sin revisar, y es un agujero que nadie ve porque las otras rutas sí funcionan.

**Qué.** El diseño está en [placeholders.md](placeholders.md): la cadena de búsqueda
`ModelosRaidBlox/` (tuya, fuera de Rojo) → `Plantillas/` (mía, del repo) → procedural; el contrato de lo que un
modelo tiene que tener; el rechazo de modelos con scripts adentro; el atributo `EscalaFijada` para que el software
no reescale tu arte; y la línea del log que dice de dónde salió cada modelo.

Después, los primeros placeholders: 3 enemigos, 2 jefes, 3 o 4 NPC, y un puñado de objetos.

**Lo que ya está resuelto.** La separación funcional/visual **existe**: `EnemyManager.Crear(modelo, params)` recibe
un modelo y guarda todo lo funcional en una tabla del servidor indexada por él. El software solo toca `Humanoid`,
la raíz, `DisplayName`, `WalkSpeed` y la escala, así que **reemplazar el rig completo ya funciona**. Lo que falta es
el paso de búsqueda antes de crear el modelo procedural.

**Depende de.** Nada técnico. Depende de tu aprobación del diseño de carpetas.

**Criterios de aceptación.** El log imprime el origen de cada modelo; un modelo tuyo marcado `Definitivo` se usa y
no se reescala; un modelo con un script adentro se rechaza con aviso; borrar `ModelosRaidBlox` hace que vuelva a
usarse el placeholder sin que nada se rompa.

**Riesgo.** Bajo. El sistema actual queda como último recurso, así que si la búsqueda falla, el juego sigue andando
como hoy.

**Tu tarea.** T-004 cuando haya el primer placeholder.

---

### G 🔵 Contratos de marcadores visuales

**Qué.** Las etiquetas y atributos que faltan para que puedas **colocar** en el mundo cosas que hoy el software
genera desde una config: `SpawnEnemigo`, `SpawnJefe`, `PuntoLlegada`, `Cofre`, `ZonaSegura`, `ActivadorMision`,
`Interactuable`. Las que ya existen (nodos, estaciones, portales, piedras, puntos de interés, zonas PvP, núcleos de
castillo) se quedan como están.

Cada contrato: qué clase de objeto, qué etiqueta, qué atributos, qué avisa el log si falta algo. Documentados en
[contratos-visuales.md](contratos-visuales.md) antes de escribir una línea.

**Depende de.** Nada. Es aditivo: una etiqueta nueva que nadie usó todavía no rompe nada.

**Criterios de aceptación.** Colocar una parte etiquetada hace aparecer lo que corresponde, en tu posición, sin que
el software la mueva; no colocar nada deja el comportamiento actual intacto.

**Riesgo.** Bajo, por ser aditivo.

---

### H 🔵 Migración gradual de posiciones: config → marcadores

**Qué.** Hoy estas posiciones son `Vector3` dentro de archivos de configuración, lo que choca con que el
posicionamiento sea tuyo:

| Qué | Dónde está hoy |
| --- | --- |
| Puestos de aparición de enemigos | `EnemigosConfig.Spawns[].Posicion` |
| Jefes de mundo | `RaidBloxConfig.Jefes[].Posicion` |
| Piedras de teleport y puntos de interés | `ExploracionConfig` |
| Origen de cada barrio de parcelas | `ParcelasConfig.Barrios[].Origen` |
| Portal de mazmorra | `MazmorrasConfig.PosicionPortal` |

**Cómo es gradual, y esto es lo importante.** Las dos fuentes funcionan a la vez: **si hay marcador, gana el
marcador; si no, se usa la config.** El informe de arranque dice de dónde salió cada uno
(`[Spawns] Lobo: marcador (3) · config (1)`). Así no hay día de la mudanza: vas colocando marcadores cuando tengas
ganas, y lo que todavía no tiene marcador sigue funcionando.

**Mi recomendación sobre el alcance:** mover enemigos, jefes y piedras —los que querés acomodar mirando el
terreno— y **dejar en config** los barrios de parcelas y el portal de mazmorra, que son uno o dos puntos y cambian
poco. Pero es tu decisión.

**Depende de.** La etapa G (los contratos de marcadores).

**No ejecutar todavía**, como pediste explícitamente.

---

### I 🔵 Interfaces: separación incremental

**Qué.** Las tres opciones están en [plan-interfaces.md](plan-interfaces.md). Tu punto 10 pide además separar siete
capas: presentación, datos, eventos, controladores, validaciones, estados y componentes reutilizables. Cómo se mapea
eso a lo que hay:

| Capa | Dónde vive hoy | A dónde iría |
| --- | --- | --- |
| Presentación | dentro de cada pantalla, en código | `UIKit` (opción A) o `StarterGui` (opción B) |
| Componentes reutilizables | `ReplicatedStorage/Modules/UIKit.luau`, parcialmente | `UIKit`, completo |
| Datos | cada pantalla lee lo que publica el servidor | un módulo de lectura por dominio |
| Estados | variables locales de cada pantalla | estado explícito por pantalla |
| Eventos | handlers mezclados con el armado de la UI | controlador separado |
| Controladores | no existen como capa | un módulo por pantalla |
| Validaciones | mezcladas; las de verdad están en el servidor | las del cliente, en el controlador |

**Las 40 pantallas se preservan.** No se reconstruye ninguna sin un motivo técnico demostrado y tu aprobación, como
pediste.

**Mi recomendación de orden, y el motivo:** **opción A ahora** (dirección de arte sobre `UIKit`, días de trabajo,
cero riesgo), **la separación por capas después de probar en Studio**. El motivo es concreto: hasta que juegues el
juego, ninguno de los dos sabe qué pantallas molestan, cuáles están bien y cuáles sobran. Refactorizar las siete
capas de una pantalla que después vas a querer rediseñar entera es trabajo que se tira dos veces.

**Tu tarea.** T-007: llenar la guía de estilo, que es la tabla de valores al final de `plan-interfaces.md`.

---

### J 🔵 Multi-place

**Qué.** PlaceIds reales en `ZoneConfig` y `MazmorrasConfig`; el registro de places con todos los campos de tu
punto 9; el procedimiento de publicación por tanda; y, si lo decidís, instancias por facción con servidor reservado
—el patrón ya existe en `MazmorraManager`, así que es copiable.

**El riesgo que hay que no pisar.** `ZoneManager.ZonaActual()` deduce la zona del `game.PlaceId`. Con los seis
PlaceId en 0 y `ModoPruebas` apagado devuelve **nil**, y seis sistemas reciben nil: enemigos, jefes, mazmorras,
exploración, navegación y bandos. Ninguno falla: simplemente no generan nada. **El mundo queda vacío sin un solo
error en el log.** El orden correcto es: crear los places → escribir los PlaceId → recién entonces apagar
`ModoPruebas`.

**Depende de.** T-008: que crees los places. Y de una decisión de diseño tuya: cómo se mapean tus places
(`Starter-Island`, `Dungeon-001`, `Main-World`) a las siete zonas de la config, que tienen otros nombres.

**La decisión que arrastra.** Con instancias por facción, Rojo y Azul **nunca se cruzan** en la isla inicial, y eso
cambia qué significan las zonas PvP ahí y qué sentido tiene la regla del neutral que toma bando al atacar. Es
diseño de juego, no de software.

---

## Dependencias y orden recomendado

```
A ✅ ──┬─► B (Rojo)            ← espera T-001: el PlaceId
       │
       ├─► C (inventario)      ← SIN dependencias, riesgo cero
       │
       ├─► D (facciones) ─────► E (Teams)
       │     ↑
       │   prueba de hostilidad PRIMERO
       │
       ├─► F (placeholders)
       │
       ├─► G (marcadores) ────► H (migrar posiciones)   ← no ejecutar
       │
       ├─► I (interfaces: A ahora, capas después de probar)
       │
       └─► J (multi-place)     ← espera T-008: los places
```

**El orden que propongo, y por qué así:**

1. ~~**C — inventario del Workspace.**~~ ✅ **Hecha y aprobada en Studio** (T-010 + T-011, 05/12). Es la primera
   pieza del proyecto que pasó de "validada localmente" a "probada funcionalmente": sabemos que la herramienta
   encuentra lo que hay, porque se le plantaron objetos conocidos y los encontró.
2. **T-012 y T-013**, diez minutos entre las dos. T-012 cierra la mitad que a T-009 le faltó, y conviene hacerla
   **antes** de la próxima sincronización porque después no hay con qué comparar. T-013 destraba la etapa B.
3. **B — Rojo**, en cuanto T-013 diga de qué experiencia es el id. Protege tu trabajo y es barato.
4. **F — placeholders.** Es lo que más desbloquea probar en Studio, que es el riesgo grande del proyecto.
5. **D — facciones**, con la prueba de PvP primero.
6. **E — Teams.**
7. **G — marcadores.**
8. **I — interfaces, opción A.**
8. Después de la primera sesión de pruebas en Studio: **H**, la separación por capas de **I**, y **J**.

Lo pongo así porque **probar es más urgente que ordenar**. Cada etapa de refactor sobre código que nunca corrió es
una apuesta; cada hora de prueba en Studio convierte supuestos en hechos.

---

## Plan de pruebas

Distinguiendo los tres estados que pediste.

### Ejecutadas y verdes

| Qué | Cómo |
| --- | --- |
| Formato, tipos estrictos, lint | `./tools/verificar.sh` |
| 147 reglas puras de configuración | `tests/run.py` |
| 4 reglas estructurales | `tests/estaticas.py` |
| Documentos generados al día | `tests/matriz.py`, `tests/inventario.py` |
| Persistencia entre sesiones | en Studio, 08/11 |

### Pendientes — se pueden escribir acá

| Qué | Cuándo |
| --- | --- |
| Tabla de hostilidad de PvP | **antes** de la etapa D |
| Migración de perfiles v5→v6 (5 casos, incluida la idempotencia) | con la etapa D |
| Resolución de modelos: definitivo > placeholder > procedural | con la etapa F |
| Descubrimiento de marcadores y precedencia sobre config | con las etapas G y H |
| Lógica pura de daño, pagos y pujas extraída a módulos testeables | etapa de deuda técnica, sin fecha |

### Pendientes — solo se pueden hacer en Studio

Esto no es una limitación mía que se pueda sortear: **no tengo Roblox.** Estas pruebas las hacés vos, y lo único
que puedo hacer es dejarte la lista y los criterios.

Inicialización y autodiagnóstico · sincronización de Rojo · los 39 NPC · enemigos y agro · jefes y sus fases ·
las habilidades de las 6 clases · balanceo · PvP entre dos jugadores reales · facciones y Teams · inventario y
equipamiento · economía y subastas · misiones · persistencia entre sesiones · teletransportes entre places ·
instancias de mazmorra · integración de modelos visuales · **multijugador con dos clientes**.

Esa última es la que más errores va a encontrar por hora invertida: casi todo lo que la última auditoría encontró
—pedidos solapados, carreras entre cobro y entrega, dos handlers— solo se manifiesta con dos jugadores.

---

## Riesgos del plan

| | Riesgo | Mitigación |
| --- | --- | --- |
| R1 | **57.700 líneas nunca ejecutadas.** Cada etapa de refactor encima es una apuesta | el orden prioriza lo que desbloquea pruebas (C, F) antes de lo que reordena |
| R2 | **Mover una regla de PvP sin darse cuenta** (el `~= nil` de `BandoManager`) | prueba de hostilidad antes de D, y D separada de E en commits distintos |
| R3 | **Perder trabajo visual** | T-002, las tres capas de [respaldos-visuales.md](respaldos-visuales.md) |
| R4 | **Sincronizar al place equivocado** | etapa B, bloqueada solo por T-001 |
| R5 | **Apagar `ModoPruebas` sin PlaceIds** → mundo vacío y sin error | escrito en tres documentos; el orden correcto es parte de la etapa J |
| R6 | **Publicar una tanda a medias** entre places que comparten DataStore | publicación por tag, todos los places juntos |
| R7 | **El plan crece más rápido que la ejecución.** Diez documentos de planificación y un sistema sin probar es peor que al revés | este documento ordena por valor, no por completitud; C y F son las dos que convierten plan en hechos |

R7 lo escribo en serio: hoy la planificación está más adelantada que la verificación en el mundo real, y eso es una
forma de deuda. La próxima cosa valiosa que puede pasar en este proyecto es que le des Play y me pegues el log.

---

## Deuda técnica que estas decisiones generan

Anotada acá y en [deuda-tecnica.md](deuda-tecnica.md) para que no se pierda:

- **Dos fuentes de posición** mientras dure la etapa H (config y marcadores). Es el precio de que la migración sea
  gradual y no un día de mudanza, pero mientras dure hay que leer el informe de arranque para saber de dónde salió
  cada cosa.
- **Dos carpetas de modelos** (`Plantillas` y `ModelosRaidBlox`) y un orden de precedencia que hay que recordar.
  Mitigado por la línea del log que lo dice en cada arranque.
- **Si se unifican `Types.Bando` y `NpcArquetiposConfig.Faccion`** en un solo tipo, el compilador deja de distinguir
  una facción de jugador de una de NPC. Hoy las distingue porque son uniones distintas. Decisión abierta en el plan
  de migración, §8.4.
- **El nombre técnico y el id lógico pueden separarse** si alguien renombra un objeto en el Explorador. No rompe
  nada (el software no lee el nombre) pero confunde. La herramienta de validación de la etapa C lo detecta.

---

## Lo que necesita tu aprobación

| | Qué | Documento | Mi recomendación |
| --- | --- | --- | --- |
| 1 | Arrancar por la **etapa C** (inventario del Workspace) | este | **sí**: riesgo cero y nos da datos a los dos |
| 2 | El **PlaceId real** para desbloquear la etapa B | [tareas-studio.md](tareas-studio.md) T-001 | urgente, son dos minutos |
| 3 | La **convención de nombres**, con las dos cosas que saqué de tus ejemplos (el nivel y el place) | [convenciones-nombres.md](convenciones-nombres.md) | aprobar con esos dos cambios |
| 4 | El **diseño de carpetas de modelos** y el contrato de placeholders | [placeholders.md](placeholders.md) | aprobar: es lo que más desbloquea pruebas |
| 5 | ~~La **migración a Neutral**: ¿renombre y migración de datos en el mismo commit?~~ | [plan-migracion-neutral.md](plan-migracion-neutral.md) §8 | **decidido el 19/12: sí, y los equipos en la misma tanda** |
| 6 | ~~¿Unificar `Bando` y `Faccion` en un tipo?~~ | ídem §8.4 | **decidido el 19/12: sí** (`Types.Faccion`) |
| 7 | **Alcance de la etapa H**: qué posiciones pasan a marcadores | este, etapa H | enemigos, jefes y piedras; el resto en config |
| 8 | **Interfaces**: cuál de las tres opciones | [plan-interfaces.md](plan-interfaces.md) | A ahora, capas después de probar |
| 9 | **Mapeo de tus places a las zonas** de la config | este, etapa J | hace falta antes de crear places |
| 10 | ¿Instancias por facción en la isla inicial? | este, etapa J | es diseño de juego, no tengo opinión técnica |

Y los nombres visibles de NPC, enemigos, jefes y zonas: hoy son borradores míos en las configs. Cuando quieras, te
paso la lista y cambiás los que no te gusten; eso es gratis y no toca datos.
