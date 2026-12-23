# Auditoría de arquitectura y organización (05/12/2026)

Auditoría del repositorio completo pedida antes de cualquier refactor, con la división de responsabilidades
propietario / software como marco. **No se modificó ningún archivo** salvo este documento.

Todo lo que sigue está verificado contra el código, con la ruta y la línea. Donde no pude verificar algo, lo digo.

---

## 0. Resumen ejecutivo

La arquitectura **ya es en lo esencial la que pide el pedido**: el software está separado del contenido visual, se
comunica con el mundo por etiquetas y atributos, no hay dependencias circulares, no hay módulos muertos, y el
servidor es la única autoridad. No propongo una reestructuración grande porque no hace falta y costaría más de lo
que daría.

Los problemas reales están en otro lado, y son cinco:

1. **El portón de calidad no es reproducible.** `chk.sh` no está en el repo: vive en mi máquina y apunta a
   herramientas mías. Hoy no podés verificar un cambio antes de seguir, que es justo la regla 5 de tu sección 8.
2. **El trabajo visual no está en control de versiones.** `.gitignore` excluye `*.rbxl` y `*.rbxlx`. Todo tu mapa,
   terreno, modelos y materiales existen en un solo archivo local y en el historial de versiones de Roblox.
3. **Falta `servePlaceIds`.** Rojo puede sincronizar a cualquier place abierto, y vos tenés dos ("RaidBlox" y una
   "Experiencia sin título"). Es el único mecanismo que impide sincronizar software sobre el place equivocado.
4. **`StarterCharacterScripts` se sincroniza con borrado.** Si poner un `Animate` propio ahí es tu trabajo —y lo
   es, "animaciones" está en tu columna—, Rojo te lo borra en el próximo sync.
5. **Los seis PlaceId son 0 y la zona se deduce del PlaceId.** El día que apagues `ModoPruebas` sin haber puesto
   los PlaceId reales, el mundo queda vacío: sin enemigos, sin jefes, sin mazmorras, sin puntos de exploración. No
   tira error. Solo no hay nada.

Y los equipos no aparecen en `Teams` por un motivo concreto que no es un bug: **nunca existieron**. Detalle en §5.

---

## 1. Diagnóstico del estado actual

### Tamaño y forma

| Área | Archivos | Líneas | Rol |
| --- | --- | --- | --- |
| `src/ReplicatedStorage/Configs` | 38 | 9.475 | Datos puros: catálogos, balanceo, definiciones. Sin lógica. |
| `src/ReplicatedStorage/Modules` | 15 | 2.760 | Compartido cliente/servidor: puente de red, Signal, HUD, UIKit. |
| `src/ReplicatedStorage/Shared` | 1 | 277 | `Types.luau`: el esquema de datos y los tipos que cruzan la red. |
| `src/ReplicatedFirst` | 1 | 34 | Pantalla de llegada de teleport (tiene que cargar antes que todo). |
| `src/ServerScriptService` | 58 + ProfileStore | ~29.500 | Toda la autoridad. 48 sistemas en `Systems/`. |
| `src/StarterPlayer` | 41 | 15.609 | Cliente: 40 pantallas y controladores + 1 script de personaje. |

**155 archivos Luau, ~57.700 líneas**, todos `--!strict`.

### Estado por sistema

- **Implementado y verificado por tipos y reglas puras:** las 7 fases del catálogo más todo lo posterior. 48
  sistemas de servidor, 154 remotes declarados en `NetworkBridge.DEFINICIONES`.
- **Implementado pero nunca ejecutado en Roblox:** *todo*, desde la Fase 2. Lo único probado en Studio es la
  persistencia de la Fase 1 (08/11). Ningún NPC figura como "Probado" en `docs/npcs-matriz.md`.
- **Configurado pero inerte:** la arquitectura multi-place (§6). Existe el código de teleport, la detección de
  zona y la tabla de zonas; los seis `PlaceId` son `0`, así que hoy hay **un solo place**.
- **No implementado:** nada que el diseño declare. No encontré sistemas prometidos en los docs y ausentes del
  código.

### Lo que está bien y conviene no tocar

- **Cero dependencias circulares** (verificado con un detector de ciclos sobre los 155 requires). Se mantienen así
  con un patrón de hooks explícito — `CombatManager.SetPrisa`, `CombatManager.SetTalentos`,
  `AntiCheat.SetVelocidadPermitida`, `CraftingManager.SetDuplicador` y una docena más: el sistema de arriba se
  registra en el de abajo en vez de requerirlo. Es la decisión de arquitectura más valiosa del repo.
- **Cero módulos muertos.** Revisé los 155 archivos contra todos los `require`: no hay ninguno que nadie use.
- **Configuración separada de la lógica.** Los 38 archivos de `Configs/` son datos. El balanceo, los catálogos y
  las definiciones de NPC se cambian sin tocar código, que es exactamente el contrato que pide tu sección 6.
- **Un solo esquema de datos tipado** (`Shared/Types.luau`, v5) con migraciones y `Reconcile`.
- **El cliente no decide nada.** Los remotes llevan `(índice, modelo?, punto?)`; costo, recarga, rango, crítico,
  mitigación y muerte los calcula el servidor.

### Duplicación

No encontré duplicación estructural (misma lógica copiada entre sistemas). Lo que hay es **repetición de patrón**,
que es distinta y en general sana: cada sistema repite la forma "preparar objeto etiquetado → conectar prompt →
validar distancia en el servidor". Esa repetición ya costó dos bugs iguales (`CraftingManager` y `ZoneManager`
resolvieron la doble preparación por separado, y `RecoleccionManager` un tercer modo). Es el único lugar donde una
abstracción compartida se pagaría sola. Ver §9, etapa C.

### Problemas de mantenimiento

- **Cuatro archivos arriba de 1.400 líneas** (`CombatManager` 1.990, `HermandadManager` 1.800, `DataManager` 1.693,
  `ParcelaManager` 1.597). No son inmanejables y están bien comentados, pero `CombatManager` ya hace motor de
  estados, cálculo de daño, efectos periódicos, equipamiento y registro de combatientes.
- **`Systems/` tiene 25 archivos planos** junto a cinco subcarpetas (`Combate`, `Economia`, `Guerra`,
  `Monetizacion`, `Pruebas`). Los sistemas sociales y de mundo no están agrupados.
- **El arranque promete algo que no cumple** (ver §4, prioridad alta).

---

## 2. Árbol actual y propuesto

### Actual

```
raidblox/
├── default.project.json          ← único archivo de Rojo
├── selene.toml  stylua.toml
├── assets/                       ← icono-512.png, icono.svg
├── docs/                         ← 35 documentos
├── tests/                        ← 17 .spec.luau + run.py, estaticas.py, matriz.py
└── src/
    ├── ReplicatedFirst/          LlegadaTeleport.client.luau
    ├── ReplicatedStorage/
    │   ├── Configs/              38 archivos de datos
    │   ├── Modules/              15 módulos compartidos
    │   └── Shared/Types.luau
    ├── ServerScriptService/
    │   ├── Main.server.luau      ← arranque
    │   ├── Packages/             ProfileStore (vendored, Apache 2.0)
    │   └── Systems/              25 planos + Combate/ Economia/ Guerra/ Monetizacion/ Pruebas/
    └── StarterPlayer/
        ├── StarterPlayerScripts/ 40 archivos de cliente
        └── StarterCharacterScripts/ Health.server.luau
```

### Propuesto

Los cambios de estructura son **pocos y casi todos agregados**, no movimientos. Lo que falta no es organización de
código: es infraestructura alrededor del código.

```
raidblox/
├── default.project.json          ← + servePlaceIds, + $ignoreUnknownInstances (ver §3)
├── rokit.toml                    ← NUEVO: fija rojo/stylua/selene/luau-lsp
├── tools/                        ← NUEVO
│   ├── chk.sh                    ←   el portón de calidad, versionado y portable
│   └── gensourcemap.py
├── .github/workflows/ci.yml      ← NUEVO: corre tools/chk.sh + los tres tests en cada push
├── assets/
│   └── mundo/                    ← NUEVO (opcional): respaldos .rbxmx de tu trabajo visual
├── docs/  tests/
└── src/
    ├── ServerScriptService/Systems/
    │   ├── Combate/  Economia/  Guerra/  Monetizacion/  Pruebas/   ← como están
    │   ├── Social/     ← OPCIONAL: Grupo, Hermandad, Voz, ProgresionSocial
    │   ├── Mundo/      ← OPCIONAL: Zone, Navegacion, Exploracion, Parcela, Construccion, Asedio
    │   └── Nucleo/     ← OPCIONAL: Data, AntiCheat, Bando, Npc, Mision, Admin, Autodiagnostico
    └── ...                                                          ← todo lo demás igual
```

Las tres carpetas marcadas OPCIONAL son **cosméticas**: mejoran la lectura y cuestan ~25 ediciones de rutas de
`require`, sin ganancia funcional. Las pongo últimas en el plan a propósito. Si hay que elegir dónde gastar
esfuerzo, no es acá.

---

## 3. Sincronización con Roblox Studio

### Qué se sincroniza hoy, y con qué permiso de borrado

La regla de Rojo es: `$ignoreUnknownInstances` decide si Rojo borra lo que hay en Studio y no está en el proyecto,
y <cite index="2-1">su valor por omisión es `false` cuando se especifica `$path`, y `true` cuando no</cite>. Con eso,
el estado de `default.project.json` es:

| Nodo del proyecto | Carpeta local | Servicio en Studio | ¿Rojo borra lo que vos agregues ahí? |
| --- | --- | --- | --- |
| `ReplicatedStorage` | `src/ReplicatedStorage` | ReplicatedStorage | **SÍ** (tiene `$path`) |
| `ReplicatedStorage.CustomizableItems.Armas` | — | ReplicatedStorage | No (`$ignoreUnknownInstances: true`) |
| `ReplicatedStorage.CustomizableItems.Armaduras` | — | ReplicatedStorage | No (ídem) |
| `ServerScriptService` | `src/ServerScriptService` | ServerScriptService | **SÍ** |
| `StarterPlayer` | — | StarterPlayer | No (sin `$path`) |
| `StarterPlayer.StarterPlayerScripts` | `src/StarterPlayer/StarterPlayerScripts` | StarterPlayerScripts | **SÍ** |
| `StarterPlayer.StarterCharacterScripts` | `src/StarterPlayer/StarterCharacterScripts` | StarterCharacterScripts | **SÍ** |
| `ReplicatedFirst` | `src/ReplicatedFirst` | ReplicatedFirst | **SÍ** |
| `Teams` | — | Teams | No (sin `$path`) — y está vacío, ver §5 |
| `VoiceChatService` | — | VoiceChatService | No; solo fija dos propiedades |

**Qué NO toca Rojo, en absoluto:** `Workspace`, `Terrain`, `Lighting`, `MaterialService`, `SoundService`,
`StarterGui`, `StarterPack`, `ServerStorage`, `Players`, `SoundService`. No figuran en el proyecto, así que están
fuera de su alcance. **Tu mapa, tu terreno, tus modelos, tus materiales y tus MaterialVariant están seguros hoy.**
Eso contesta la pregunta central de tu sección 3: no hay un problema de sincronización activo sobre el contenido
visual.

### Los dos riesgos reales

1. **`StarterCharacterScripts` se sincroniza con borrado.** Hoy contiene un solo archivo nuestro
   (`Health.server.luau`, vacío a propósito: la regeneración la maneja `CombatManager`). Pero poner un `Animate`
   propio ahí es el camino estándar para animaciones personalizadas, y las animaciones son tuyas. Si lo agregás en
   Studio, el próximo sync lo borra sin avisar.
2. **Falta `servePlaceIds`.** Es el campo que limita a qué places puede sincronizar este proyecto. No está, y vos
   tenés dos places en la cuenta. La documentación de Roblox lo dice como remedio directo:
   <cite index="14-1">agregá `servePlaceIds` para que Rojo solo sincronice a los places que listes, y poné
   `$ignoreUnknownInstances` en true en los servicios que comparten Rojo y los artistas</cite>.

Riesgo adicional, menor: `emitLegacyScripts` no está declarado, así que toma el valor por omisión `true` y los
`.client.luau` / `.server.luau` se emiten como LocalScript y Script con RunContext legacy. Funciona; conviene
declararlo explícito para que un Rojo futuro no cambie el comportamiento por abajo.

### Configuración de sincronización parcial propuesta

```jsonc
{
  "name": "RaidBlox",
  // Rojo se niega a sincronizar a cualquier place que no esté acá.
  // Poné el PlaceId real de RaidBlox (y de cada place nuevo) antes de usar serve.
  "servePlaceIds": [0],
  "emitLegacyScripts": true,
  "tree": {
    "$className": "DataModel",

    // Software. Rojo manda acá y borra lo que no esté en el repo: es lo correcto.
    "ServerScriptService":          { "$path": "src/ServerScriptService" },
    "ReplicatedFirst":              { "$path": "src/ReplicatedFirst" },

    "ReplicatedStorage": {
      "$path": "src/ReplicatedStorage",
      "CustomizableItems": {
        "$className": "Folder", "$ignoreUnknownInstances": true,
        "Armas":     { "$className": "Folder", "$ignoreUnknownInstances": true },
        "Armaduras": { "$className": "Folder", "$ignoreUnknownInstances": true }
      }
    },

    "StarterPlayer": {
      "$className": "StarterPlayer",
      "StarterPlayerScripts": { "$path": "src/StarterPlayer/StarterPlayerScripts" },
      // CAMBIO: tus scripts de personaje (Animate y demás) sobreviven al sync.
      "StarterCharacterScripts": {
        "$path": "src/StarterPlayer/StarterCharacterScripts",
        "$ignoreUnknownInstances": true
      }
    },

    // CAMBIO: los tres equipos dejan de depender del arranque. Ver §5.
    "Teams": {
      "$className": "Teams",
      "$ignoreUnknownInstances": true,
      "Azul":    { "$className": "Team", "$properties": { "TeamColor": "Really blue", "AutoAssignable": false } },
      "Rojo":    { "$className": "Team", "$properties": { "TeamColor": "Really red",  "AutoAssignable": false } },
      "Neutral": { "$className": "Team", "$properties": { "TeamColor": "White",       "AutoAssignable": false } }
    },

    "VoiceChatService": {
      "$className": "VoiceChatService",
      "$properties": { "EnableDefaultVoice": false, "UseAudioApi": "Enabled" }
    }
  }
}
```

No agrego `StarterGui` al proyecto: hoy toda la interfaz se construye por código en `StarterPlayerScripts`, así que
`StarterGui` queda enteramente tuyo. Eso abre una pregunta de diseño que no me corresponde cerrar y que marco en
§10: tu columna dice "diseño visual de interfaces", pero las 40 pantallas están escritas en Luau. O la interfaz
pasa a ser contenido (ScreenGuis en StarterGui que el código solo llena), o ese punto de la división se acepta como
compartido. Hoy, de hecho, es mío.

---

## 4. Errores y problemas, por prioridad

### Alta

| # | Problema | Evidencia |
| --- | --- | --- |
| A1 | **El portón de calidad no está en el repo.** `chk.sh` referencia `~/tools/stylua`, `~/tools/luau-lsp`, `/home/claude/gensourcemap.py` y `$HOME/tools/globalTypes.d.luau`. No podés correrlo. | `chk.sh` ausente de `git ls-files`; contenido depende de rutas externas |
| A2 | **El trabajo visual no está versionado.** Un `.rbxl` corrupto o un borrado accidental pierde mapa, terreno, modelos y MaterialVariant. | `.gitignore` líneas 2–3: `*.rbxl`, `*.rbxlx` |
| A3 | **Sin `servePlaceIds`**, con dos places en la cuenta. | `default.project.json` completo |
| A4 | **Apagar `ModoPruebas` sin PlaceId reales deja el mundo vacío.** `ZonaActual()` devuelve `"Pruebas"` en Studio, el PlaceId del place si coincide, y `"Pruebas"` si `Pruebas.Activas()`. Con los seis PlaceId en 0 y `ModoPruebas` apagado devuelve **nil**, y seis sistemas reciben nil: Enemy, RaidBlox, Mazmorra, Exploracion, Navegacion, Bando. No tiran error; simplemente no generan nada. | `ZoneManager.luau:ZonaActual`; `ZoneConfig.luau:47,55,63,71,79,87`; `Main.server.luau:103,106,119,134,146` |
| A5 | **El arranque no cumple lo que su propio comentario promete.** Dice "cada sistema arranca aislado", y seis `Init` se llaman sin `pcall`: `DataManager`, `AntiCheat`, `ZoneManager`, `BandoManager`, `RaidBloxManager`, `TradeManager`. Para los tres primeros es defendible (sin datos no hay juego) pero no está escrito; que `BandoManager` o `TradeManager` corten el arranque de todo lo que viene después es un descuido. | `Main.server.luau:63–68` vs. `:86, 89, 92, 96, 106, 113` |
| A6 | **`StarterCharacterScripts` se sincroniza con borrado** y las animaciones son tu responsabilidad. | §3 |

### Media

| # | Problema | Evidencia |
| --- | --- | --- |
| M1 | **Versiones de herramientas sin fijar.** No hay `rokit.toml`/`aftman.toml`. Vos usás Rojo 7.7.1; otro Rojo puede interpretar el proyecto distinto. | raíz del repo |
| M2 | **Sin CI.** No hay `.github/`. Nada impide que entre un commit que no compila. | raíz del repo |
| M3 | **La facción lógica y `Player.Team` son dos cosas distintas** y nada las sincroniza. Ver §5. | `BandoManager.luau`, `ArchitectWarManager.luau:253,273` |
| M4 | **`CombatManager` acumula cinco responsabilidades** en 1.990 líneas. | el archivo |
| M5 | **Cobertura de pruebas despareja.** 17 specs sobre reglas de configuración, y los módulos con más riesgo no tienen ninguna: `DataManager`, `NetworkBridge`, `CombatManager`, `EnemyManager`, `InventarioManager`, `HermandadManager`, `MazmorraManager`, `NpcManager`. No es pereza: no hay costura de inyección que permita ejercitar lógica de servidor fuera de Roblox. Ver §8. | `tests/` vs. 48 sistemas |
| M6 | **El patrón "preparar objeto etiquetado" está reimplementado tres veces** con tres criterios de idempotencia distintos (registro en tabla, atributo, set de preparados). Ya produjo el mismo bug dos veces. | `CraftingManager`, `ZoneManager`, `RecoleccionManager`, `NpcManager` |

### Baja

- `emitLegacyScripts` sin declarar (§3).
- `Health.server.luau` es un script vacío que existe para desplazar al de Roblox, y `CombatManager.alAparecer` lo
  destruye igual. Redundancia inofensiva, pero el archivo no explica que el destroy existe.
- `assets/` tiene solo el icono; no hay convención de dónde van las texturas y modelos que vas a producir.
- Los 35 documentos de `docs/` no tienen índice; `README.md` enlaza algunos.

### Lo que revisé y **no** es un problema

Lo digo porque pediste no declarar errores sin verificar, y también no inventarlos:

- **No hay dependencias circulares.** Cero, verificado.
- **No hay módulos sin uso.** Cero.
- **No hay scripts desconectados.** Es justamente lo que vigila `Systems/Autodiagnostico.luau` al final del
  arranque: remotes sin handler, servicios de NPC sin acción, nodos sin cartel, etiquetas vacías.
- **No hay un problema de sincronización activo** sobre contenido visual (§3).
- **El cliente no tiene autoridad** sobre oro, daño, inventario ni compras.

---

## 5. Por qué los equipos no aparecen en `Teams`

Diagnóstico concreto, con las tres causas en orden:

**1. El proyecto crea el servicio vacío.** `default.project.json` declara `"Teams": { "$className": "Teams" }`, sin
hijos y sin `$path`. Rojo materializa el servicio y nada más. Eso explica exactamente lo que ves: el servicio
aparece, el contenido no.

**2. El único código que crea `Team` es la Guerra de Arquitectos, y crea otra cosa.** El único
`Instance.new("Team")` del repo está en `ArchitectWarManager.luau:800`, dentro de `Init`, iterando
`GuerraConfig.Equipos` — que son dos: `{ Id = "Azul", Nombre = "Reino Azul", Color = BrickColor.new("Bright blue") }`
y `{ Id = "Rojo", Nombre = "Reino Rojo", Color = BrickColor.new("Bright red") }`. No hay un tercer equipo neutral, y
los nombres son "Reino Azul" / "Reino Rojo", no los de las facciones.

**3. Ese código casi nunca corre.** Dos filtros encima:
- `Main.server.luau:156` lo llama solo `if ArchitectWarManager.DebeActivarse()`, que es true si el PlaceId coincide
  con el de la Guerra (hoy 0, nunca coincide), **o** si existe la carpeta del mapa en Workspace, **o** en modo
  prueba con `GuerraConfig.ProbarEnStudio`.
- Y dentro de `Init`, antes de crear los equipos, hay un `if not m then ... return end`: sin mapa válido, la función
  sale **antes** de la creación.

Resultado: en un place sin el mapa de la Guerra, **nunca existe ningún objeto `Team`**. No es que falten los
objetos y haya configuración interna: la configuración interna es de otra cosa.

### Dónde vive de verdad el sistema de facciones

En el perfil del jugador, no en `Teams`:

- `Types.luau:83` — `export type Bando = "Violeta" | "Rojo" | "Azul"`, campo `Faccion` de `DatosJugador` (esquema v4).
- `GameConfig.luau:58–70` — esperas de cambio, colores (`Violeta` 170,110,255; `Rojo` 235,70,70; `Azul` 70,140,255)
  y la etiqueta `ZonaPvP`.
- `BandoManager.luau` — decide la hostilidad, cambia de bando al atacar, mantiene el atributo `Bando` del jugador.
- `DataManager.SetFaccion` — persiste.

Es decir: **la facción es lógica y persistente, y `Player.Team` es un detalle de la Guerra.** Fuera de la Guerra,
`player.Team` es `nil` para todos.

### Las tres divergencias que hay que decidir, no arreglar

1. **El neutral no se llama igual.** Tu tabla dice `Neutral` / `White`. El código dice `Violeta` / morado, y está
   así en el esquema de datos v4, en los perfiles ya guardados, en el aura de bando, en el chat, en la Casa de
   Subastas ("una sola casa para no dejar a los Violeta sin mercado") y en nueve documentos. Renombrarlo es una
   migración de datos, no un cambio de texto. **Decisión tuya**, y recomiendo: crear los `Team` con los nombres
   lógicos actuales (`Violeta`, `Rojo`, `Azul`) y, si querés el blanco, cambiarle solo el `TeamColor`.
2. **Convivencia con los equipos de la Guerra.** Si creamos tres `Team` de facción, en el place de la Guerra van a
   coexistir cinco. Y hay un detalle verificado que lo hace delicado: `ArchitectWarManager:253` hace
   `player.Team = estado.Team` al entrar y `:273` hace `player.Team = nil` al salir. Con equipos de facción, salir
   de la Guerra te deja **sin equipo** en vez de devolverte al tuyo.
3. **Crear equipos cambia una regla de PvP.** `BandoManager.luau:143–150` decide no hay fuego amigo con
   `atacante.Team ~= nil and atacante.Team == objetivo.Team`. Hoy ese `~= nil` protege al resto del juego de que la
   comparación `nil == nil` haga a todos compañeros. Está además encerrado tras el atributo `EnGuerra` en los dos
   jugadores, así que **fuera de la Guerra no se dispara**; pero el margen es de una condición. Cualquier cambio
   acá necesita una prueba antes.

### Inicializador propuesto

Un módulo chico, `Systems/Nucleo/FaccionesManager.luau`, con tres trabajos:

```
1. Garantizar los tres Team (idempotente):
   para cada bando de GameConfig.Bandos.Colores:
     team = Teams:FindFirstChild(nombre)  -- NO duplicar: el place puede traerlos del proyecto
     si no existe: crearlo
     fijar TeamColor y AutoAssignable = false   -- la asignación la decide el juego, nunca Roblox
2. Sincronizar player.Team desde el perfil:
   en DataManager.PerfilCargado  → player.Team = equipoDe(datos.Faccion)
   en DataManager.DatosCambiados(seccion == "Faccion") → idem
3. Dar a la Guerra una forma de restaurar:
   FaccionesManager.Restaurar(player)  ← lo llama ArchitectWarManager donde hoy hace `player.Team = nil`
```

Declarar los tres `Team` **también** en `default.project.json` (como en §3) es cinturón y tirantes: existen desde
que abre el place, antes de que corra una línea de Lua, y el paso 1 los encuentra en vez de crearlos. En servidores
reservados e instancias funciona igual, porque es el mismo place y el mismo arranque; la facción viene del perfil,
que es la única fuente, así que una instancia de mazmorra o un servidor de arena reconstruyen el equipo correcto sin
pasarse nada por `TeleportData` (que, por decisión ya tomada, no decide nada).

**Autorización requerida:** es un sistema nuevo y toca `Teams`, que es contenido de Studio. No lo escribo sin tu OK.

---

## 6. Arquitectura multi-Place

### Estado real

Hay **un** place. `ZoneConfig.Zonas` declara seis zonas (Ciudad Principal, Bastión Carmesí, Ciudadela Azur, Bosque
Susurrante, Reino de Fuego, Guerra de Arquitectos) y `MazmorrasConfig` una mazmorra, **todas con `PlaceId = 0`**,
que el propio archivo documenta como "todavía no creado". El código de viaje entre places existe y es serio
(reintentos con espera creciente, watchdog a los 60 s, pantalla de carga, reembolso del pasaje), pero nunca se
ejecutó contra un place real.

Tus places propuestos no coinciden con esa tabla: `Starter-Island`, `Dungeon-001` y `Main-World` contra las seis
zonas del config. Eso es una decisión de diseño pendiente, y la señalo en §10.

### Cómo compartir el software entre places

Con Rojo y un solo repositorio, el modelo correcto es **un proyecto, N places, mismo commit**:

1. **El mismo `default.project.json` se sincroniza a cada place.** `ServerScriptService`, `ReplicatedStorage`,
   `ReplicatedFirst` y `StarterPlayerScripts` quedan idénticos en todos. Cada place difiere solo en lo que Rojo no
   toca: Workspace, Terrain, Lighting, MaterialService. O sea: **el software es uno, el mundo es por place.** Eso ya
   es exactamente la división que pedís.
2. **`servePlaceIds` lista todos los places**, para que Rojo acepte sincronizar a cualquiera de ellos y a ninguno
   más.
3. **Consistencia de versiones por commit, no por place.** La regla: se publica una tanda, nunca un place solo.
   Concretamente: `git tag v1.2.3` → sincronizar y publicar los N places desde ese tag → anotar el tag en la
   descripción de cada place. Un place con software viejo y otro con nuevo compartiendo el mismo DataStore es la
   receta del bug irreproducible.
4. **Puerta de versión en los datos.** El esquema ya expulsa al jugador si sus datos son más nuevos que el código
   que los lee (`DataManager`, decisión de la Fase 1). Esa es la red que te salva si publicás a medias: el place
   viejo rechaza el perfil en vez de pisarlo. Conviene subir la versión al cambiar el esquema justamente por esto.
5. **Los datos del jugador ya son globales.** ProfileStore con session locking: el perfil viaja con el jugador
   entre places y un solo servidor lo tiene a la vez. Nada que cambiar.

### Instancias por facción y por grupo

Esto sí falta, y es la parte de tu sección 5 que el código **no** hace hoy:

- Tu idea de *Starter-Island reutilizado por las tres facciones mediante instancias separadas* necesita
  `TeleportService:ReserveServer`. Hoy `ZoneManager.Teleportar` llama a `TeleportAsync(zona.PlaceId, {player},
  opciones)`, o sea al place **público**: todos caen en servidores compartidos, mezclados.
- **El patrón ya existe en el repo**: `MazmorraManager` abre servidor reservado cuando la mazmorra tiene PlaceId
  real, y manda al grupo junto. Instancias por facción serían el mismo mecanismo con la clave de reserva por
  facción en vez de por grupo.
- Decisión de diseño que arrastra: con instancias por facción, los Rojo y los Azul **nunca se cruzan** en la isla
  inicial. Eso cambia qué significa una zona PvP y qué sentido tiene la regla del Violeta que cambia de bando al
  atacar. No es trabajo de programación: es diseño de juego, y es tuyo.

---

## 7. Arquitectura de integración visual

Esta parte **ya está hecha** y es la mejor noticia de la auditoría. El software no coloca nada: descubre lo que vos
colocás. Catálogo completo de los contratos que existen hoy, que es lo que necesitás para saber qué podés poner en
el mundo y qué tiene que tener puesto:

### Etiquetas (CollectionService)

| Etiqueta | Dónde se define | Qué tiene que ser | Atributos que exige | Quién lo consume |
| --- | --- | --- | --- | --- |
| `NpcArquetipo` | `NpcManager` | Model | `Arquetipo` (string), `NpcId` lo pone el servidor | `NpcManager` |
| `NpcServicio` | `NpcManager` | Model | — | `NpcManager` |
| `NpcMision` | `MisionManager` | Model | — | `MisionManager` |
| `NpcPersonalizador` | `PersonalizadorConfig.TagNpc` | Model | — | `PersonalizadorManager` |
| `NodoRecoleccion` | `RecoleccionManager` | BasePart | `Nodo` (id del nodo) | `RecoleccionManager` |
| `EstacionCrafteo` | `CraftingManager` | BasePart | `Estacion` (tipo), `SinPrompt` opcional | `CraftingManager` |
| `Portal` | `ZoneManager` | BasePart | destino | `ZoneManager` |
| `PiedraTeleport` | `ExploracionConfig.TagPiedra` | BasePart | — | `ExploracionManager` |
| `PuntoInteres` | `ExploracionConfig.TagPoi` | BasePart | — | `ExploracionManager` |
| `MuelleRuta` | `NavegacionManager` | BasePart | — | `NavegacionManager` |
| `CasaSubastas` | `AuctionManager` | BasePart | — | `AuctionManager` |
| `CofreVault` | `VaultManager` | BasePart | — | `VaultManager` |
| `NucleoCastillo` | `AsedioManager` | Model | — | `AsedioManager` |
| `ZonaPvP` | `GameConfig.Bandos.TagZonaPvP` | BasePart | — | `BandoManager` |
| `PiedraCastillo` | `AspectoPiedra.Etiqueta` | BasePart | — | Cantero / Guerra |
| `YunquePortatil`, `RestosSpoil` | Forja / Chatarrero | — | los pone el servidor | — |

### Atributos de contrato

Los 30 atributos en uso, por frecuencia: `Bando` (16 sitios), `EnGuerra` (10), `Montura` (5), `Nodo` (4), `GrupoId`
(4), `Elite` (4), `Clase` (4), `Anclaje` (4), `Zona` (3), `Parcela` (3), `NpcId` (3), `Indice` (3), `Dueno` (3),
`VIP`, `SinPrompt`, `Recurso`, `Numero`, `ItemID`, `Estacion`, `EnArena`, `Efectos`, `Arquetipo`, `Volando`,
`Ventana`, `Spawn`, `Solo`, `SlotEquipo`, `Slot`, `RequiredLevel`, `Ranura`.

Los escribe el servidor salvo los de colocación (`Arquetipo`, `Nodo`, `Estacion`), que son **tuyos**: son la forma
de decirle al software qué es el objeto que acabás de poner.

### Lo que ya hace bien y conviene mantener

- **Validación de componentes requeridos con aviso, no con parche.** `RecoleccionManager` imprime
  `[Recoleccion] N de M nodos listos`; `CraftingManager` avisa `Estación <ruta> sin atributo Estacion válido`. No
  corrige el modelo: lo reporta. Exactamente lo que pide tu punto 6.
- **Detección por presencia del contenido.** `ArchitectWarManager.DebeActivarse()` se activa si existe la carpeta
  del mapa en Workspace. El modo de juego se enciende porque vos pusiste el mapa, sin tocar config.
- **El autodiagnóstico de arranque** lista los nodos sin cartel y las etiquetas esperadas que quedaron vacías. Si
  colocaste algo mal, sale en el log sin que haya que reproducir nada.

### Lo que falta

Un solo documento, `docs/contratos-visuales.md`, con la tabla de arriba en formato "qué poner, cómo etiquetarlo, qué
atributos ponerle, qué pasa si falta". Hoy esa información está correcta pero repartida en quince archivos de
código y en los docs de cada sistema. Es el documento que vas a querer abierto al lado de Studio.

---

## 8. Plan de pruebas

### Automáticas, lo que hay

| Qué | Cómo | Cubre |
| --- | --- | --- |
| Tipos estrictos, formato, lint | `chk.sh` (StyLua + luau-lsp `--!strict` + selene) | los 155 archivos |
| Reglas puras de configuración | `python3 tests/run.py` — 147 pruebas, 17 specs | coherencia de catálogos y reglas de 16 sistemas |
| Reglas estructurales | `python3 tests/estaticas.py` — 3 reglas | movimiento sin anti-cheat, códigos de error sin clasificar, remotes con dos handlers |
| Matriz de NPCs | `python3 tests/matriz.py` | regenera `docs/npcs-matriz.md` |
| Enganche de sistemas | `Autodiagnostico` **dentro del juego** | remotes sin handler, servicios sin acción, nodos sin cartel |

### Automáticas, lo que falta y en qué orden

1. **Hacer corribles las que ya hay** (A1). Sin esto el resto es teoría.
2. **CI** que corra las cuatro en cada push (M2).
3. **Dos reglas estáticas nuevas**, baratas y de alto rendimiento dado el historial:
   - Todo `Init` de `Main.server.luau` pasa por `arrancar` (cierra A5 para siempre).
   - Toda etiqueta de `CollectionService` que un sistema consume está documentada en `contratos-visuales.md`
     (mantiene el documento vivo en vez de dejarlo envejecer).
4. **Una costura de pruebas para lógica de servidor** (M5). Es el trabajo grande y no hace falta hacerlo entero:
   alcanza con extraer las funciones puras de los módulos de riesgo (cálculo de daño y mitigación de
   `CombatManager`, cálculo de pago y tope de pila de `InventarioManager`, resolución de pujas de `AuctionManager`)
   a módulos sin dependencias de Roblox, y testearlas con el arnés que ya existe. No es un rediseño: es mover
   aritmética a donde se la pueda mirar.

### Manuales en Studio

La lista paso a paso está en `docs/instalacion.md` y no la repito. El orden importa y hoy no está dicho:

1. **Primero** `[Autodiagnostico] Todo enganchado` en F9 → Server. Si lista algo, ése es el problema; no sigas.
2. Después el resumen `[RaidBlox]`: modo, cuenta de nodos, estaciones, NPC, piedras, bóvedas, y sistemas caídos.
3. Después `[Recoleccion] N de M nodos listos` y `[Guerra] arena lista: N nodos`: si N < M, hay objetos mal
   etiquetados y el log dice cuáles.
4. Recién entonces, probar funcionalidad.

Y una prueba manual que no existe y es la que más riesgo cubre: **dos clientes a la vez**. Casi todo lo que la
auditoría del núcleo encontró (pedidos solapados, dos handlers, carreras entre cobro y entrega) solo se manifiesta
con dos jugadores.

---

## 9. Plan de refactorización por etapas

Incremental, verificable, de mayor a menor rendimiento. Cada etapa es independiente: podés aprobar una y parar.

### Etapa 0 — Hacer el proyecto verificable (sin tocar `src/`)
*Nada de esto modifica una línea de juego.*
- `tools/chk.sh` + `tools/gensourcemap.py` en el repo, con rutas relativas y detección de herramientas.
- `rokit.toml` fijando rojo, stylua, selene, luau-lsp.
- `.github/workflows/ci.yml` corriendo chk + los tres scripts de test.
- `docs/contratos-visuales.md` (§7).
- Procedimiento de respaldo de tu trabajo visual, escrito (§10, R2).

**Verificación:** CI verde en un commit que no cambia `src/`. **Riesgo: nulo.**

### Etapa 1 — Cerrar los riesgos de sincronización y arranque
- `default.project.json`: `servePlaceIds`, `emitLegacyScripts`, `$ignoreUnknownInstances` en
  `StarterCharacterScripts`.
- `Main.server.luau`: los seis `Init` sueltos pasan por `arrancar`, salvo los que decidamos fatales a propósito —
  y ésos con un comentario que diga por qué.
- Regla estática que lo mantenga.

**Verificación:** chk + tests + Play en Studio, confirmando que el resumen de arranque sigue igual.
**Riesgo: bajo.** `servePlaceIds` con el PlaceId equivocado hace que Rojo se niegue a sincronizar: molesto,
inofensivo, y es el punto.

### Etapa 2 — Facciones y `Teams` (requiere tus decisiones de §5)
- `FaccionesManager` idempotente + los tres `Team` declarados en el proyecto.
- Sincronización `Faccion` → `player.Team` en carga y en cambio.
- `ArchitectWarManager` restaura el equipo de facción al salir de la Guerra en vez de poner `nil`.
- **Antes de tocar nada**: una prueba que fije la tabla de hostilidad de `BandoManager` (quién puede pegarle a
  quién, dentro y fuera de la Guerra, con y sin equipo), para que el cambio no mueva una regla de PvP sin que se
  note.

**Verificación:** la prueba nueva + dos clientes en Studio, dentro y fuera de la Guerra.
**Riesgo: medio.** Toca PvP. Por eso la prueba va primero.

### Etapa 3 — Preparar el multi-place (requiere places creados por vos)
- PlaceIds reales en `ZoneConfig` y `MazmorrasConfig`.
- Procedimiento de publicación por tag, escrito y seguido.
- Si decidís instancias por facción: `ZoneManager` gana reserva de servidor por clave, copiando lo que ya hace
  `MazmorraManager`.

**Verificación:** viaje real entre dos places con el perfil intacto a los dos lados.
**Riesgo: medio-alto**, y no es de código: es el primer momento en que el session locking de ProfileStore se
ejercita de verdad entre places.

### Etapa 4 — Costura de pruebas para la lógica de riesgo
Extraer a módulos puros y testear: daño y mitigación, pago y pilas, resolución de pujas. Sin cambiar
comportamiento: el test se escribe contra el comportamiento actual **antes** de mover el código.

**Riesgo: bajo** si se hace en ese orden; **alto** si se hace al revés.

### Etapa 5 — Cosmética (último, y opcional)
`Systems/Social/`, `Systems/Mundo/`, `Systems/Nucleo/`; partir `CombatManager`. Mejora la lectura, no cambia nada.
Si nunca llega, no pasa nada.

---

## 10. Riesgos y lo que necesita tu autorización

### Riesgos

| | Riesgo | Mitigación propuesta |
| --- | --- | --- |
| R1 | **Publicar un place con software viejo** mientras otro tiene el nuevo, compartiendo DataStore. | Publicación por tag, los N places de una tanda (§6.3). La puerta de versión del esquema ya actúa de red. |
| R2 | **Perder el trabajo visual.** Vive en un `.rbxl` local no versionado. | Antes de cualquier otra cosa: exportar las áreas terminadas como `.rbxmx` a `assets/mundo/` (lo hacés vos, en Studio), más el historial de versiones del place. Yo no puedo respaldarlo: no tengo acceso al archivo. |
| R3 | **Sincronizar al place equivocado.** Dos places en la cuenta, sin `servePlaceIds`. | Etapa 1. |
| R4 | **Que Rojo borre un script de personaje tuyo.** | Etapa 1. |
| R5 | **Apagar `ModoPruebas` antes de tener PlaceIds** y encontrarse con un mundo vacío sin un solo error en el log. | Etapa 3 antes de apagar nada. Vale la pena una regla estática que falle si `ModoPruebas = false` y hay PlaceIds en 0. |
| R6 | **Que un cambio en `Teams` mueva una regla de PvP** por el `nil == nil` de `BandoManager`. | Prueba primero, cambio después (Etapa 2). |

### Cambios que no hago sin tu OK expreso

1. **Crear los tres objetos `Team`** — es contenido de Studio y servicio del mundo (Etapa 2).
2. **Renombrar `Violeta` a `Neutral`** — migración del esquema de datos, toca perfiles ya guardados, nueve
   documentos y la Casa de Subastas. Mi recomendación: no renombrar; cambiar solo el color si querés el blanco.
3. **Tocar `Workspace`, `Terrain`, `Lighting`, `MaterialService` o cualquier modelo** — nunca, salvo pedido explícito.
4. **Poner PlaceIds reales o crear places** — los places los creás vos; yo pego los ids cuando me los pases.
5. **Agregar `StarterGui` al proyecto de Rojo** — depende de la decisión de abajo.
6. **Mover archivos de `Systems/`** (Etapa 5) — cambia rutas de `require`; cosmético, no lo hago si no lo pedís.

### Dos decisiones de diseño que la auditoría no puede tomar

1. **¿Quién es dueño de la interfaz?** Tu columna dice "diseño visual de interfaces"; las 40 pantallas están
   escritas en Luau en `StarterPlayerScripts` y hoy son mías de hecho. Las opciones son: (a) aceptar que la
   interfaz es software y tu parte es dirección de arte sobre ella; (b) mover la estructura visual a ScreenGuis en
   `StarterGui` que vos diseñás y el código solo llena — es un trabajo grande y cambia 40 archivos. No hay una
   tercera.
2. **¿Cómo se mapean tus places a las zonas?** `ZoneConfig` tiene seis zonas con nombres propios; tu pedido habla
   de `Starter-Island`, `Dungeon-001` y `Main-World`. Y "la isla inicial reutilizada por las tres facciones en
   instancias separadas" implica que Rojo y Azul no se cruzan ahí, lo que cambia qué significan las zonas PvP y la
   regla del Violeta que cambia de bando al atacar. Eso es diseño de juego.

---

## Apéndice: tabla de correspondencia carpeta ↔ servicio

| Carpeta local | Servicio de Roblox | Contenido | Dueño |
| --- | --- | --- | --- |
| `src/ServerScriptService/` | ServerScriptService | 48 sistemas + `Main.server.luau` + ProfileStore | software |
| `src/ReplicatedStorage/Configs/` | ReplicatedStorage.Configs | 38 archivos de datos | software (valores ajustables entre los dos) |
| `src/ReplicatedStorage/Modules/` | ReplicatedStorage.Modules | puente de red, Signal, HUD, UIKit | software |
| `src/ReplicatedStorage/Shared/` | ReplicatedStorage.Shared | `Types.luau` | software |
| `src/ReplicatedFirst/` | ReplicatedFirst | pantalla de llegada de teleport | software |
| `src/StarterPlayer/StarterPlayerScripts/` | StarterPlayer.StarterPlayerScripts | 40 pantallas y controladores | software (ver decisión 1) |
| `src/StarterPlayer/StarterCharacterScripts/` | StarterPlayer.StarterCharacterScripts | `Health` vacío | compartido — por eso el `$ignoreUnknownInstances` |
| — | ReplicatedStorage.CustomizableItems | modelos de armas y armaduras | **propietario** |
| — | Teams | tres equipos de facción (propuesto) | software, contenido de Studio |
| — | **Workspace, Terrain, Lighting, MaterialService, SoundService, StarterGui** | mapa, modelos, materiales, luces, sonido | **propietario, fuera del alcance de Rojo** |
