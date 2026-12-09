# Sincronización con Rojo: riesgos y configuración propuesta

**Nada de esto está aplicado.** Es la presentación de la Fase B: los riesgos documentados y la configuración que
propongo, para que la apruebes o la discutas antes de que toque `default.project.json`.

---

## La regla que gobierna todo

Rojo decide si borra lo que hay en Studio y no está en el repo con el campo `$ignoreUnknownInstances`, y su valor
por omisión depende de una sola cosa: **es `false` cuando el nodo tiene `$path`, y `true` cuando no lo tiene.**
Es decir: todo nodo que apunta a una carpeta del repo es un nodo donde Rojo manda y borra lo demás.

## Qué se sincroniza hoy

| Nodo del proyecto | Carpeta local | ¿Rojo borra lo que agregues ahí? |
| --- | --- | --- |
| `ReplicatedStorage` | `src/ReplicatedStorage` | **sí** (tiene `$path`) |
| `ReplicatedStorage.CustomizableItems.Armas` | — | no (`$ignoreUnknownInstances: true`) |
| `ReplicatedStorage.CustomizableItems.Armaduras` | — | no |
| `ServerScriptService` | `src/ServerScriptService` | **sí** |
| `StarterPlayer` | — | no (sin `$path`) |
| `StarterPlayer.StarterPlayerScripts` | `src/StarterPlayer/StarterPlayerScripts` | **sí** |
| `StarterPlayer.StarterCharacterScripts` | `src/StarterPlayer/StarterCharacterScripts` | **sí** ← riesgo |
| `ReplicatedFirst` | `src/ReplicatedFirst` | **sí** |
| `Teams` | — | no, y está vacío |
| `VoiceChatService` | — | no; solo fija dos propiedades |

### Lo que Rojo no toca, en absoluto

`Workspace`, `Terrain`, `Lighting`, `MaterialService`, `SoundService`, `StarterGui`, `StarterPack`,
`ServerStorage`, `Players`. No figuran en el proyecto, así que están fuera de su alcance.

**Tu mapa, tu terreno, tus modelos, tus materiales y tus MaterialVariant están seguros hoy.** No hay un problema de
sincronización activo sobre el contenido visual, y eso vale decirlo claro antes de hablar de riesgos.

---

## Los dos riesgos reales

### R1 — `StarterCharacterScripts` se sincroniza con borrado

Hoy contiene un solo archivo, nuestro: `Health.server.luau`, vacío a propósito (la regeneración de vida la maneja
`CombatManager` según la clase, y este archivo existe para desplazar al `Health` que Roblox inyecta solo).

El problema es lo que viene después: poner un `Animate` propio ahí es el camino estándar para animaciones
personalizadas de personaje, y las animaciones son tuyas. Si lo agregás en Studio, **el próximo sync lo borra sin
decir nada.**

### R2 — No hay `servePlaceIds`, y hay dos places en la cuenta

`servePlaceIds` es la lista de places a los que este proyecto puede sincronizar. No está. Con la "Experiencia sin
título" duplicada en la cuenta, nada impide abrir el place equivocado, conectar Rojo y sincronizar el software ahí.

### Riesgo menor — `emitLegacyScripts` sin declarar

Toma su valor por omisión (`true`), así que los `.client.luau` y `.server.luau` se emiten como LocalScript y Script
con RunContext legacy. **Funciona bien hoy.** Conviene declararlo explícito para que una versión futura de Rojo no
cambie el comportamiento por abajo sin que nadie lo note.

---

## Configuración propuesta

Tres cambios sobre lo que hay, más los tres `Team` que dependen de la Fase C
([plan-migracion-neutral.md](plan-migracion-neutral.md)) y por eso van comentados acá.

```jsonc
{
  "name": "RaidBlox",

  // CAMBIO 1 (R2): Rojo se niega a sincronizar a cualquier place que no esté acá.
  // Hay que poner el PlaceId real de RaidBlox. El 0 es un marcador: con 0, Rojo
  // no va a aceptar ningún place, que es más seguro que aceptar cualquiera.
  "servePlaceIds": [0],

  // CAMBIO 2: explícito, para que no cambie solo en una versión futura.
  "emitLegacyScripts": true,

  "tree": {
    "$className": "DataModel",

    // Software: Rojo manda y borra lo que no esté en el repo. Es lo correcto.
    "ServerScriptService": { "$path": "src/ServerScriptService" },
    "ReplicatedFirst":     { "$path": "src/ReplicatedFirst" },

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

      // CAMBIO 3 (R1): tus scripts de personaje sobreviven al sync.
      "StarterCharacterScripts": {
        "$path": "src/StarterPlayer/StarterCharacterScripts",
        "$ignoreUnknownInstances": true
      }
    },

    // FASE C: los tres equipos, para que existan desde que abre el place y no
    // dependan de que un Init corra. Va junto con la migración de facciones.
    // "Teams": {
    //   "$className": "Teams",
    //   "$ignoreUnknownInstances": true,
    //   "Azul":    { "$className": "Team", "$properties": { "TeamColor": "Really blue", "AutoAssignable": false } },
    //   "Rojo":    { "$className": "Team", "$properties": { "TeamColor": "Really red",  "AutoAssignable": false } },
    //   "Neutral": { "$className": "Team", "$properties": { "TeamColor": "White",       "AutoAssignable": false } }
    // },
    "Teams": { "$className": "Teams", "$ignoreUnknownInstances": true },

    "VoiceChatService": {
      "$className": "VoiceChatService",
      "$properties": { "EnableDefaultVoice": false, "UseAudioApi": "Enabled" }
    }
  }
}
```

### Lo que necesito de vos para aplicarlo

**El PlaceId real de la experiencia RaidBlox.** Se saca del Creator Hub (en la experiencia → *Configuración* →
*Básico*, o de la URL: `roblox.com/games/<PlaceId>/...`). Sin ese número, `servePlaceIds` queda en `[0]` y Rojo no
va a sincronizar a ningún lado, lo que rompe tu flujo de trabajo — así que el cambio 1 no se aplica hasta que lo
tengas. Los cambios 2 y 3 se pueden aplicar ya, son inofensivos.

Cuando crees los places de las zonas, cada PlaceId nuevo se agrega a esa lista y a
[registro-places.md](registro-places.md).

---

## Lo que NO propongo cambiar, y por qué

- **Agregar `StarterGui` al proyecto.** Hoy toda la interfaz se construye por código en `StarterPlayerScripts`, así
  que `StarterGui` es enteramente tuyo y Rojo no lo mira. Si decidimos que diseñes las pantallas visualmente, ahí
  sí habría que agregarlo con cuidado: el plan está en [plan-interfaces.md](plan-interfaces.md).
- **Agregar `Workspace` al proyecto.** Jamás. Es la frontera que mantiene tu trabajo a salvo, y lo único que gana
  tenerlo adentro es la posibilidad de que un sync borre un mapa.
- **`syncback` de Rojo** (traer de Studio al repo). Es útil para capturar algo hecho a mano, pero reescribe el
  proyecto y el repo desde el place, que es la dirección peligrosa. Si alguna vez hace falta, se hace en una rama
  aparte y se revisa el diff entero.

---

## Verificación después de aplicar

1. `./tools/verificar.sh` → `RESULTADO: APROBADO`
2. `./rojo.exe serve` + Connect en Studio, y confirmar que **conecta** (si `servePlaceIds` tiene el id equivocado,
   Rojo se niega: ese es el comportamiento buscado, pero hay que distinguirlo de un error).
3. Poner a mano un script cualquiera en `StarterCharacterScripts` dentro de Studio, sincronizar, y confirmar que
   **sigue ahí**. Es la prueba directa de que R1 quedó cerrado.
4. Play, y revisar que el log arranque con `[Autodiagnostico] Todo enganchado`.
