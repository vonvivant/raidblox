# Plan de migración: Violeta → Neutral

> **Ejecutado el 19/12** con tus tres decisiones (Neutral en blanco; renombre, migración v6 y equipos en la misma
> tanda; un solo tipo `Types.Faccion`), en tres commits: la prueba de hostilidad sola, después el renombre con la
> migración, después los equipos. **Ejecutado en el motor de Roblox** por la suite de QA (`ejecutar.ps1 -Solo
> Facciones`, 11 de 11, 0 errores del servidor); falta que lo mire una persona (tarea T-019). Lo que sigue es el plan tal como se aprobó; las
> diferencias con lo ejecutado están en «Lo que cambió al ejecutarlo», al final.

Decisión de diseño, tomada y definitiva: las tres facciones son **Azul**, **Rojo** y **Neutral**. Neutral se
identifica con el color blanco, pero **nunca se llama "Blanco"**. `Violeta` deja de existir como facción vigente.

---

## 0. La buena noticia: no estamos inventando un nombre, estamos unificando dos

Antes de hablar de riesgos conviene esto, porque cambia la naturaleza del trabajo.

**El código ya usa "Neutral" para este mismo concepto, en la capa de NPC.** Verificado:

- `NpcArquetiposConfig.luau:29` — `export type Faccion = "Rojo" | "Azul" | "Neutral"`, y 29 de los 38 NPC están
  declarados con `Faccion = "Neutral"`.
- `NpcArquetiposConfig.luau:6`, comentario que ya estaba escrito: *"Facciones: Rojo, Azul y Neutral. Un jugador
  Violeta cuenta como Neutral."*
- `NpcManager.FaccionDe` es, literalmente, un traductor entre los dos vocabularios:
  ```lua
  return if bando == "Rojo" then "Rojo" elseif bando == "Azul" then "Azul" else "Neutral"
  ```

O sea: hoy hay **dos vocabularios para lo mismo** (`Bando` con Violeta para jugadores, `Faccion` con Neutral para
NPC) y una función que los traduce. Renombrar no agrega un nombre nuevo: **borra el duplicado y deja el que la
propia base de código ya había elegido.**

Consecuencia directa y verificable: toda la lógica de interacción con NPC **no cambia de comportamiento**, porque
`FaccionDe` ya mapeaba Violeta→Neutral. Después del cambio esa función pasa a ser la identidad.

## 0b. La otra buena noticia: la superficie persistida es un solo campo

Revisé todos los almacenes para ver dónde queda escrito un valor de facción:

| Dónde | ¿Guarda una facción? |
| --- | --- |
| Perfil del jugador (`DatosJugador.Faccion`) | **sí** — este es el único |
| DataStore de parcelas | no. Hay un `actual.Bando = nil` de limpieza defensiva, pero nada escribe ese campo |
| DataStore de hermandades | no |
| DataStore de subastas | no |
| MemoryStore de mazmorras / asedios | no |
| Atributo `Bando` del Player y del modelo | sí, pero **derivado**: se reescribe en cada carga de perfil |

**La migración de datos toca un campo, en un almacén.** Eso hace que sea de las migraciones más seguras posibles.

---

## 1. Archivos que se crearán o modificarán

Hay **111 apariciones de "Violeta"**: 61 en 20 archivos de `src/`, 2 en `tests/` y 48 en 11 documentos. Clasificadas
por tipo de cambio, no por archivo, porque el tipo es lo que determina el riesgo.

### A. El cambio que hace trabajar al compilador (1 archivo)

| Archivo | Qué |
| --- | --- |
| `src/ReplicatedStorage/Shared/Types.luau:83` | `export type Bando = "Violeta" \| "Rojo" \| "Azul"` → `"Neutral" \| "Rojo" \| "Azul"` |

Esto es la palanca de todo el plan. En cuanto cambie, **cada comparación contra `"Violeta"` se vuelve un error de
tipo** y `luau-lsp` enumera la lista exacta. No buscamos con grep y rezamos: el compilador nos da el trabajo
pendiente, y la migración termina cuando `./tools/verificar.sh` vuelve a estar en verde.

### B. Configuración y valores por omisión (3 archivos)

| Archivo | Qué |
| --- | --- |
| `GameConfig.luau:64` | la clave `Colores.Violeta` pasa a `Colores.Neutral`, y su valor de morado (170,110,255) a blanco |
| `DataManager.luau:96` | `PLANTILLA.Faccion = "Violeta"` → `"Neutral"` |
| `ProductosManager.luau:41` | la tabla `BANDOS` que mapea el producto de cambio de bando |

La clave de `Colores` y el valor persistido **tienen que cambiar juntos**: `AuraBando.client.luau:166` lee
`COLORES[bando]` con el string del atributo. Si uno cambia y el otro no, el aura queda sin color.

### C. La migración de datos (1 archivo, 6 líneas)

`DataManager.luau`, nueva entrada en `MIGRACIONES` y `GameConfig.Datos.VersionEsquema` de 5 a 6:

```lua
-- v5 -> v6: la facción Violeta pasa a llamarse Neutral. Idempotente por
-- construcción: todo lo que no es Rojo ni Azul queda Neutral, así que correrla
-- dos veces da lo mismo y además arregla un valor corrupto o ausente.
[5] = function(datos)
    if datos.Faccion ~= "Rojo" and datos.Faccion ~= "Azul" then
        datos.Faccion = "Neutral"
    end
    return datos
end,
```

Tiene la misma forma que la migración v3→v4 que ya existe, que es la que creó los bandos. Ese paso viejo
**no se toca**: sigue escribiendo "Violeta", y el paso nuevo lo normaliza después. Las migraciones son un registro
histórico; reescribir un paso pasado es cambiar lo que le pasó a datos que ya se migraron.

### D. Comparaciones funcionales — servidor (6 archivos, 27 apariciones)

`BandoManager.luau` (17), `CombatManager.luau` (6), `ArchitectWarManager.luau` (4: incluye `equipoDe` y el
neutral que toma bando al aportar), `MisionManager.luau` (2), `ProgresionSocialManager.luau` (1),
`NpcManager.luau` (1).

Todas son comparaciones de string (`== "Violeta"`, `~= "Violeta"`). El renombre es mecánico y el compilador las
señala una por una. La que más atención pide es `BandoManager`, porque ahí vive la tabla de hostilidad.

### E. Comparaciones y presentación — cliente (6 archivos, 15 apariciones)

`CombatClient.client.luau` (6), `PersonajeUI.client.luau` (4), `AuraBando.client.luau` (2),
`MiraUI.client.luau` (1), `TiendaUI.client.luau` (1), `EmisarioUI.client.luau` (1).

Dos subtipos con riesgos distintos:

- **Comparaciones** (`CombatClient:108,164`, `MiraUI:217`): mismo caso que D, las marca el compilador.
- **Valores por omisión y texto visible** (`PersonajeUI:104,113,123`, `EmisarioUI:37`, `TiendaUI:276`): acá hay
  literales que el compilador **no** necesariamente marca, porque son strings sueltos en tablas de opciones y
  valores de respaldo. Son los que hay que revisar a mano, y los enumero en §4 como criterio de aceptación.

Detalle que vale notar: `CombatClient:111` ya usa la palabra "Neutral" como **etiqueta de la relación** entre dos
jugadores ("ni aliado ni enemigo"). Después del cambio, el nombre de la facción y esa etiqueta son la misma palabra.
No rompe nada —son dos textos distintos en dos lugares distintos— pero conviene saberlo para no confundirse leyendo
el código.

### F. Texto visible al jugador (2 lugares)

| Dónde | Hoy dice |
| --- | --- |
| `BandoManager.luau:256` | `"ARENA PvP — Rojo vs Azul (el Violeta es intocable)"` |
| `PersonajeUI.client.luau:113` | la ayuda del panel: *"Violeta: neutral, nadie te puede atacar…"* |

Pasan a decir "Neutral". Son los dos únicos textos donde el jugador lee el nombre de la facción además del selector.

### G. Comentarios y documentación en el código (9 archivos, ~16 apariciones)

`NetworkBridge.luau:160`, `ProgresionSocialConfig.luau:109`, `MisionesConfig.luau:31`,
`NpcArquetiposConfig.luau:6,485`, `GameConfig.luau:57,115`, `Types.luau:81`, cabeceras de `BandoManager` y
`CombatManager`, `tests/datos.spec.luau:502`, `tests/subastas.spec.luau:28`.

Sin riesgo funcional, pero van en el mismo commit: un comentario que habla de Violeta después del cambio es una
mentira que alguien va a creer.

### H. Archivos nuevos

| Archivo | Qué |
| --- | --- |
| `src/ServerScriptService/Systems/FaccionesManager.luau` | garantiza los tres `Team`, sincroniza `Faccion` → `player.Team`, y expone `Restaurar(player)` |
| `tests/facciones.spec.luau` | la tabla de hostilidad congelada (ver §4) |

---

## 2. Qué problema resuelve cada cambio

| Cambio | Problema que resuelve |
| --- | --- |
| Renombrar el tipo | Dos vocabularios para un mismo concepto, con una función traduciendo entre ellos. Cualquiera que lea el código tiene que aprender los dos y recordar cuál va en qué capa |
| Color a blanco | El morado no corresponde a ninguna identidad de facción del diseño |
| Migración v5→v6 | Los perfiles existentes tienen `"Violeta"` escrito: sin migración, un perfil viejo entra con una facción que el código ya no conoce |
| `FaccionesManager` | El servicio `Teams` está vacío, la facción lógica y `Player.Team` son dos cosas que nada sincroniza, y los equipos que sí se crean son los de la Guerra, no los de facción |
| `Restaurar(player)` | `ArchitectWarManager` pone `player.Team = nil` al salir de la Guerra. Con equipos de facción, eso te deja sin equipo en vez de devolverte al tuyo |
| `tests/facciones.spec.luau` | Hoy no hay ninguna prueba de la tabla de hostilidad. Es la regla más delicada del juego y es la que estos cambios rozan |

---

## 3. Impacto sobre los sistemas existentes

| Sistema | Impacto | Riesgo |
| --- | --- | --- |
| **Bandos / PvP** | renombre mecánico de 17 comparaciones; la tabla de hostilidad **no cambia de forma** | el más alto del plan: §5 R1 |
| **NPC** | ninguno de comportamiento. `FaccionDe` pasa a ser identidad | nulo, verificado en §0 |
| **Guerra de Arquitectos** | el neutral que aporta a un reino; `equipoDe`; y la restauración de equipo al salir | medio: §5 R2 |
| **Combate** | tres comparaciones en el servidor y tres en el cliente (a quién se puede atacar y a quién curar) | medio |
| **Misiones** | un contrato de PvP no lo puede tomar un neutral: una comparación | bajo |
| **Progresión social** | un neutral no gana reputación de facción: una comparación | bajo |
| **Economía / Subastas** | **ninguno funcional.** La Casa de Subastas es una sola para los tres bandos justamente para no dejar al neutral sin mercado; solo cambian comentarios | nulo |
| **Monetización** | la tabla `BANDOS` de la ficha de cambio de bando (producto retirado el 29/11, el mapa quedó) | bajo |
| **Interfaz** | el selector del panel Personaje, el aura, la mira, el HUD de relación | bajo, pero es lo que se ve: §4 lo cubre a mano |
| **Persistencia** | un campo, un almacén, una migración idempotente | bajo, verificado en §0b |
| **Chat** | el color del nombre sale del atributo `Bando`, que es derivado. Sin cambios propios | nulo |
| **Teletransportes / instancias** | nada hoy. Si alguna vez hay instancias por facción, la clave de reserva usará el nombre nuevo | nulo |

---

## 4. Pruebas y criterios de aceptación

### La prueba que va primero, antes de tocar nada

`tests/facciones.spec.luau`, escrita **contra el comportamiento actual** y pasando con el código actual. Congela la
tabla de hostilidad para que el renombre no pueda moverla sin que la prueba grite:

| atacante | objetivo | en zona PvP | en Guerra, mismo equipo | ¿puede atacar? |
|---|---|---|---|---|
| Rojo | Azul | sí | — | sí |
| Rojo | Azul | no | — | no |
| Rojo | Rojo | sí | — | no |
| Rojo | Neutral | sí | — | no |
| Neutral | Rojo | sí | — | sí (y pasa a Azul) |
| Neutral | Azul | sí | — | sí (y pasa a Rojo) |
| Neutral | Neutral | sí | — | no |
| Rojo | Azul | sí | sí | no |

Más: que `SonHostiles` sea simétrica, y que el neutral que ataca termine en el bando contrario al de su víctima.

### Pruebas de migración

1. **Perfil v5 con `Faccion = "Violeta"`** → queda `"Neutral"`, y **todo lo demás intacto**: nivel, experiencia,
   oro, inventario completo con sus Uid, equipamiento, misiones, honor, títulos, profesiones, talentos, parcelas.
   La comparación es campo por campo, no "parece igual".
2. **Idempotencia**: correr la migración dos veces da el mismo resultado.
3. **Perfil v5 con `Faccion = "Rojo"`** → sigue `"Rojo"`.
4. **Perfil v1** → migra v1→v2→v3→v4→v5→v6 y termina en `"Neutral"`, verificando que el paso v3→v4 (que escribe
   "Violeta") y el nuevo se compongan bien.
5. **Valor corrupto** (`Faccion = nil`, `""`, `"Verde"`) → queda `"Neutral"` en vez de quedar inválido.

### Criterios de aceptación

- `./tools/verificar.sh` → `RESULTADO: APROBADO`
- `grep -rn "Violeta" src/` devuelve **solo** la migración v3→v4 y su comentario. Nada más.
- Una regla estática nueva que lo mantenga: si "Violeta" aparece en `src/` fuera de `MIGRACIONES`, falla.
- `Teams` tiene exactamente tres equipos: `Azul` (Really blue), `Rojo` (Really red), `Neutral` (White), los tres
  con `AutoAssignable = false`.
- Revisión manual en Studio de los cinco lugares visibles: el selector del panel Personaje muestra "Neutral"; su
  texto de ayuda dice Neutral; el aura de un neutral es blanca; el cartel de la arena dice Neutral; el HUD muestra
  la relación correcta frente a un jugador de cada facción.
- Dos clientes: entrar a la Guerra y salir, y confirmar que el jugador **vuelve a su equipo de facción** y no queda
  sin equipo.
- Reconectar y cambiar de zona: la facción y el equipo se conservan.

---

## 5. Riesgos y reversión

| | Riesgo | Mitigación |
| --- | --- | --- |
| **R1** | **Mover una regla de PvP sin darse cuenta.** `BandoManager:143-150` decide el fuego amigo con `atacante.Team ~= nil and atacante.Team == objetivo.Team`. Hoy `Team` es `nil` para todos fuera de la Guerra, y ese `~= nil` es lo único que impide que `nil == nil` haga a todos compañeros. Crear equipos de facción hace que `Team` deje de ser nil **siempre** | La prueba de hostilidad va **antes** del cambio. Y el renombre (§1 A-G) se hace en un commit, los Teams (§1 H) en otro: si algo se mueve, se sabe cuál de los dos fue |
| **R2** | **Salir de la Guerra sin equipo.** `ArchitectWarManager:273` hace `player.Team = nil` | `FaccionesManager.Restaurar(player)` en ese punto, cubierto por la prueba de dos clientes |
| **R3** | **Perfiles a medio migrar entre places.** Si se publica la v6 en un place y no en otro, un jugador que toque el nuevo y vuelva al viejo es **expulsado** por la puerta de versión de `DataManager` | Publicar todos los places de la misma tanda, como exige [registro-places.md](registro-places.md). La expulsión es la red funcionando, no el fallo |
| **R4** | **Perder el valor del color.** La clave de `Colores` y el valor persistido tienen que cambiar juntos o el aura queda sin color | Están en el mismo commit y la revisión manual del aura es criterio de aceptación |
| **R5** | **Perder la distinción de tipos.** Hoy `Types.Bando` y `NpcArquetiposConfig.Faccion` son uniones distintas, así que el compilador atrapa si se mezclan. Después del renombre son idénticas y deja de atraparlo | Decisión en §8: unificarlas en un tipo con nombre, o dejar los dos alias y aceptar que el compilador ya no distingue |

### Reversión

El renombre es **totalmente reversible con `git revert`**: es código, y el repo tiene el historial.

La migración de datos **no se revierte con git**, porque los perfiles ya escritos quedan en v6. El procedimiento si
hay que volver atrás:

1. No desplegar el revert sin más: un servidor v5 leyendo un perfil v6 **expulsa al jugador**.
2. La vuelta se hace con una migración nueva (v6→v7) que reescriba `"Neutral"` a `"Violeta"`, más el revert del
   código. O sea: volver atrás cuesta otra migración hacia adelante.
3. Por eso la decisión se toma una vez y se ejecuta con las pruebas hechas. Es también por eso que **no voy a
   correr esto sobre datos reales sin tu autorización explícita**, como pediste.

Mitigación previa, y es barata: los perfiles de Studio usan almacenes separados (`_Studio`), así que **toda la
prueba de migración se puede hacer en Studio sin tocar un solo perfil real.**

---

## 6. Documentación que se genera o actualiza

| Documento | Qué cambia |
| --- | --- |
| `docs/bandos.md` | reescrito: 17 apariciones, es el documento del sistema |
| `docs/arenas.md`, `docs/interfaz.md`, `docs/progresion-social.md`, `docs/npcs.md` | 2-3 apariciones cada uno |
| `docs/economia.md`, `docs/arquitectura.md`, `docs/instalacion.md`, `docs/roadmap.md`, `README.md` | una aparición cada uno |
| `docs/contratos-visuales.md` | la sección de convenciones de nombres deja de advertir que el código usa Violeta |
| `docs/deuda-tecnica.md` | el invariante nuevo (`FaccionDe` pasa a ser identidad) y el riesgo R5 si queda abierto |
| `docs/npcs-matriz.md` | se regenera solo (`python3 tests/matriz.py`) |
| `docs/registro-places.md` | nota de que la tanda sube el esquema a v6 y hay que republicar todo |
| `docs/datos.md` | la migración v5→v6 en la tabla de versiones |

---

## 7. Tareas manuales en Roblox Studio

Lo que hace falta de tu lado, y no puedo hacer yo:

1. **Nada para el renombre.** Es todo código y datos.
2. **Para los Teams:** si aprobás declararlos en `default.project.json`, aparecen solos al sincronizar y no tenés
   que crear nada. Si preferís crearlos a mano en el Explorador (`Teams` → insertar tres `Team`), los nombres y
   colores tienen que ser exactamente `Azul`/Really blue, `Rojo`/Really red, `Neutral`/White, y los tres con
   `AutoAssignable` en false. `FaccionesManager` los encuentra en vez de crearlos, así que las dos vías funcionan.
3. **Revisión visual** de los cinco puntos de §4: selector, texto de ayuda, aura, cartel de arena, HUD.
4. **Si hay `SpawnLocation` en el mapa**: ojo con su propiedad `Neutral`, que **no tiene nada que ver** con la
   facción. `SpawnLocation.Neutral = true` significa "cualquier equipo puede aparecer acá". Si querés aparición por
   facción, eso se configura con `TeamColor` y `Neutral = false` en cada SpawnLocation, y es decisión de diseño de
   mapa. Hoy no hay ninguno en el proyecto de Rojo, así que son tuyos si los pones.

---

## 8. Decisiones que necesitan tu aprobación

1. **¿Ejecuto el renombre (Fase C, pasos A-G) ahora?** Es código y documentación, reversible con `git revert`, y
   deja los datos intactos hasta que se publique.
2. **¿Subo el esquema a v6 y agrego la migración de datos en el mismo commit, o en uno aparte?**
   Mi recomendación: **en el mismo**. Un código que solo conoce "Neutral" con perfiles que todavía dicen "Violeta"
   es una ventana donde cualquier jugador viejo entra con una facción que el código no entiende. Van juntos.
3. **¿Creo los tres `Team` y el `FaccionesManager` en este plan o en uno posterior?** Mi recomendación: **posterior,
   y con la prueba de hostilidad hecha primero** (R1). El renombre no los necesita.
4. **R5: ¿unifico `Types.Bando` y `NpcArquetiposConfig.Faccion` en un solo tipo?** Mi recomendación: **sí**, un solo
   `Faccion` exportado desde `Types.luau`, y que `NpcArquetiposConfig` lo importe. Es un concepto, un tipo. Pero
   toca 38 archivos de config y prefiero preguntarlo.
5. **¿Cuándo se publica?** No publico nada. Cuando el renombre esté verde y probado en Studio, te aviso y publicás
   vos, con la regla de la tanda completa.

---

## Lo que cambió al ejecutarlo (19/12)

- **La tabla de hostilidad se prueba contra el `BandoManager` real** (con dobles), no contra una copia de sus reglas:
  `tests/facciones.spec.luau`, 10 pruebas, 8 de 8 mutaciones detectadas. Agrega dos filas que el plan no tenía: en
  la Guerra con equipos distintos se pueden atacar, y sin equipo (`nil == nil`) no son compañeros.
- **Las migraciones salieron de `DataManager`** a `Systems/MigracionesDatos.luau` (puro), para poder ejecutarlas en
  `tests/migraciones.spec.luau`. El paso `[5]` es el del plan.
- **Un solo tipo**: `Types.Faccion`; `Types.Bando` dejó de existir y `NpcArquetiposConfig` importa el de `Types`.
- **Colores**: además de los del plan, el nombre en el chat (`#C9A6FF` → `#E6E6EB`), el emoji del nombre (🟣 → ⚪),
  el estandarte de parcela y el botón de la ficha de bando de la tienda eran violetas sin decir «Violeta».
- **Equipos**: no se declaran en `default.project.json` (los crea o adopta `FaccionesManager`), y en vez de
  `Restaurar` suelto la Guerra usa `Reclamar`/`Soltar`, así ningún otro evento le saca el equipo mientras juega.
  `GuerraUI` comparaba el equipo también por Id (`"Azul"`), que ahora es el nombre del equipo de facción: se corrigió.
- **Reglas estáticas 23 y 24** (sin Violeta en `src/`; un solo dueño de `Player.Team`).

