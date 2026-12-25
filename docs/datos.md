# Datos del jugador

`DataManager` es el único módulo que toca DataStores. Usa [ProfileStore](https://github.com/MadStudioRoblox/ProfileStore)
para tener **session locking**: un perfil solo puede estar abierto en un servidor a la vez, así nadie duplica ítems
entrando rápido a otro servidor.

## Esquema del perfil (versión 5)

```mermaid
classDiagram
    class DatosJugador {
        number Version
        number Nivel
        number Experiencia
        Clase Clase
        Bando Faccion
        number Oro
        number MonedasPremium
        number PuntosHonor
        string[] Titulos
        SkinEstructura[] SkinsEstructura
        boolean KitInicialEntregado
        number SecuenciaGuardado
    }
    class Inventario {
        number MaxSlots
        map~string, ItemInstancia~ Slots
    }
    class Equipamiento {
        ItemInstancia? Casco
        ItemInstancia? Pechera
        ItemInstancia? Pantalon
        ItemInstancia? Cinturon
        ItemInstancia? Botas
        ItemInstancia? Guantes
        ItemInstancia? Anillo1..Anillo4
        ItemInstancia? Aro1..Aro2
        ItemInstancia? Collar
        ItemInstancia? Brazalete1..Brazalete2
        ItemInstancia? ArmaPrincipal
        ItemInstancia? ArmaSecundaria
        ItemInstancia? Herramienta
    }
    class ItemInstancia {
        string Uid
        string ItemId
        number Cantidad
        Rareza Rareza
        ItemMeta? Meta
    }
    class Ajustes {
        Genero Genero
        boolean ChatVisible
        number? ChatX, ChatY, ChatAncho, ChatAlto
        CanalVoz? CanalVoz
        boolean? Zurdo
        number? EscalaUI
        boolean? TextosCombate
        boolean? Minimapa
        boolean? IgnorarGuerra
    }
    class Pendientes {
        map Subastas
        map Compras
        map? Banco
    }
    class Opcionales {
        string? TituloPersonalizado
        number? BoosterXpHasta
        map? Fichas
        boolean? PackInicio
        PaseBatalla? PaseBatalla
        string[]? Mascotas
        string? MascotaEquipada
        string[]? Apariencias
        map? Transmog
        map? CodigosCanjeados
        string[]? Barras
        map? BarrasPorClase
        map? CooldownsLargos
        Vault? Vault
        map? Buffs
        map? ComprasRotativas
        map? ComprasPersonalizador
        map? Apariencia
        number? Descanso
        map? Reputacion
        map? ReputacionHoy
        map? Diarias
        map? Semanales
        map? PvpHoy
        map? Talentos
        number? TalentosResets
        list? Waypoints
        list? Interes
        list? MonturasCompradas
        map? MonturaAlquiler
        number? MonturaVelocidad
        map? Pvp
        map? Juegos
        list? Parcelas
        string? Raza
        list? Stencils
        number? CosmeticosDeshechos
        map? CosmeticosAnterior
    }

    DatosJugador *-- Inventario
    DatosJugador *-- Equipamiento
    DatosJugador *-- Ajustes
    DatosJugador *-- Pendientes
    DatosJugador *-- Opcionales
    DatosJugador *-- "0..*" ProgresoMision : MisionesActivas
    DatosJugador *-- "0..5" ProgresoProfesion : Profesiones
    Inventario *-- "0..*" ItemInstancia
    Equipamiento o-- "0..7" ItemInstancia
```

La definición exacta está en `Shared/Types.luau` (`DatosJugador`). "Opcionales" no es una tabla aparte: son campos del
perfil que pueden faltar en perfiles viejos, y el código los trata como vacíos.

| Versión | Qué agregó |
| --- | --- |
| 1 | Nivel, oro, inventario, equipamiento, misiones, recibos |
| 2 | Honor, títulos y skins de estructura (Guerra de Arquitectos) |
| 3 | Profesiones y kit inicial |
| 4 | Bando (`Faccion`) y `Ajustes` |
| 5 | `Pendientes` (diario de subastas y compras), `MensajesSubasta`, `SecuenciaGuardado` |
| 6 | La facción `Violeta` pasa a llamarse `Neutral` (19/12); todo lo que no sea Rojo ni Azul queda Neutral |
| 7 | Equipo de 18 ranuras (25/12): `Accesorio1`/`Accesorio2` pasan a `Anillo1`/`Anillo2` (si la nueva ya está ocupada, el accesorio va a la mochila) |
| — | Opcionales, sin subir la versión: banco de hermandad en el diario, voz y chat en ajustes, monetización (título, booster, fichas, pack), pase de batalla, mascotas, apariencias y transmog, códigos, ajustes de interfaz, barras y recargas largas (habilidades del Chatarrero y la espera de la reparación de campo) |

Notas de diseño:

- **La rareza es de cada ítem**, no del jugador.
- **Las ranuras se indexan con texto** (`"1"`..`"MaxSlots"`): JSON corta un array en el primer `nil`, así que un
  inventario con huecos perdería ítems.
- **`MonedasPremium`** existe en el perfil pero hoy no se usa: los pases y productos se compran directo con Robux.
- **Campos nuevos = opcionales.** Si un campo puede faltar sin romper nada, se agrega como opcional y no se sube la
  versión (así no hay que republicar para migrar). La versión sube solo cuando hay que transformar datos viejos.
- **`DataManager.AntesDeLiberar`:** se dispara cuando el jugador se va, con el perfil **todavía activo**. Es la
  última ventana para escribir algo que tenga que persistir, y hace falta porque el `PlayerRemoving` de
  `DataManager` corre antes que el de cualquier otro sistema: después de `EndSession`, `Mutar` devuelve false sin
  hacer nada y sin un aviso. Lo usa la arena para cobrarle la derrota a quien abandona. Nada de ceder el hilo
  adentro de un oyente.
- **Diarios:** lo que sale del perfil hacia otro DataStore (subasta, banco de hermandad) se anota en `Pendientes` en
  el mismo paso; al entrar se reconcilia. Una entrada de `Compras` marcada con `Puja = true` se reconcilia distinto:
  una puja que entra deja la publicación **Activa**, no "Vendida", así que sin la marca se la confundía con una
  compra que no se concretó y se devolvía el oro de una puja que seguía en pie.
- `RecibosProcesados` y `MensajesProcesados` son listas acotadas (50 y 100) para la idempotencia de compras y del buzón.

## Ciclo de vida de una sesión

```mermaid
sequenceDiagram
    autonumber
    actor J as Jugador
    participant S as Servidor (DataManager)
    participant PS as ProfileStore
    participant C as Cliente

    J->>S: PlayerAdded
    S->>PS: StartSessionAsync(UserId, Cancel)
    alt otro servidor tiene la sesión
        PS-->>PS: espera a que se libere (session lock)
    end
    alt no carga en 60 s o falla
        PS-->>S: nil
        S->>J: Kick("No pudimos cargar tus datos")
    else carga
        PS-->>S: Perfil
        S->>S: migrar(copia) y Reconcile()
        S->>C: DatosIniciales(snapshot)
        loop mientras juega
            S->>S: cambios vía API (AddGold, AddItem...)
            S->>C: DataSync(sección, valor)
            PS-->>PS: autoguardado periódico
        end
        J->>S: PlayerRemoving
        S->>PS: EndSession() guarda y libera el lock
    end
```

Reglas clave:

- **Si el perfil no carga, el jugador es expulsado.** Nunca juega con un perfil vacío, porque al guardar pisaría sus
  datos reales.
- Si otro servidor toma la sesión (`OnLastSave` con motivo `External`), este servidor expulsa al jugador con un
  mensaje claro.
- ProfileStore guarda todos los perfiles en `game:BindToClose` cuando el servidor se apaga.

## Migraciones de esquema

```mermaid
flowchart TD
    A[Perfil cargado] --> B{Version del perfil}
    B -- mayor que la del servidor --> X[Error: expulsar sin tocar los datos]
    B -- igual --> R[Reconcile: completar campos nuevos]
    B -- menor --> C[Copia profunda de los datos]
    C --> D[Aplicar MIGRACIONES n → n+1 sobre la copia]
    D -- falla --> Y[EndSession con datos originales + expulsar]
    D -- ok --> E[Reemplazar los datos por la copia migrada]
    E --> R
    R --> F[Perfil listo]
```

- Para agregar un campo nuevo con valor por defecto alcanza con sumarlo a `PLANTILLA`: `Reconcile` lo completa.
- Para **transformar** datos existentes, subí `GameConfig.Datos.VersionEsquema` y agregá `MIGRACIONES[n]` en
  `Systems/MigracionesDatos.luau` (módulo puro, probado en `tests/migraciones.spec.luau`; una prueba exige que la
  config y los pasos lleguen a la misma versión).
- Migraciones actuales: `[1]` honor, títulos y skins; `[2]` profesiones y kit inicial; `[3]` bando y ajustes;
  `[4]` diario de subastas, mensajes de subasta y contador de guardados; `[5]` Violeta → Neutral; `[6]` accesorios → anillos. Los pasos viejos no
  se reescriben: son un registro de lo que les pasó a datos ya migrados.
- **Cada vez que sube la versión hay que republicar el juego**: un servidor viejo expulsa a quien tenga datos más
  nuevos, para no pisarlos.

## Buzón offline

Sirve para pagar a jugadores que no están conectados (por ejemplo, ventas de la Casa de Subastas). Usa
`ProfileStore:MessageAsync`, que funciona entre servidores.

```mermaid
sequenceDiagram
    participant A as Servidor A (vende)
    participant PS as ProfileStore
    participant B as Servidor B (donde está o entrará el jugador)

    A->>PS: MessageAsync(UserId, {Id, Tipo="Oro", Cantidad, Motivo})
    Note over PS: El mensaje queda en cola en el perfil
    B->>PS: MessageHandler (al cargar o en vivo)
    PS-->>B: mensaje
    alt Id ya está en MensajesProcesados
        B->>B: descartar (evita pagar dos veces)
    else Tipo conocido
        B->>B: sumar oro, guardar Id
        B->>PS: procesado()
    else Tipo desconocido (versión más nueva)
        B->>B: dejar en cola para otro servidor
    end
```

## API del servidor

| Función | Devuelve | Notas |
| --- | --- | --- |
| `GetData(player)` | `DatosJugador?` | Solo lectura |
| `WaitForData(player, timeout?)` | `DatosJugador?` | Espera la carga |
| `SaveNowAsync(player, timeout?)` | `boolean` | Espera a que se escriba |
| `AddGold` / `SpendGold` | `boolean` | Todo o nada |
| `AddExperience(player, n)` | niveles ganados | Curva `100 · nivel^1.5` |
| `AddItem(player, id, n, rareza?, meta?)` | `boolean, CodigoError?` | Atómico: si no entra todo, no agrega nada |
| `RemoveItem` / `RemoveItemByUid` / `HasItem` / `CountItem` | — | `RemoveItem` gasta primero pilas sin metadatos |
| `SetMaxSlots` | `boolean` | No reduce por debajo de una ranura ocupada |
| `EnviarOroOffline(userId, n, motivo)` | `boolean` | Buzón entre servidores |
| `AddHonor`, `AddTitulo`, `UnlockSkinEstructura`, `SetSkinEstructura` | `boolean` | Fase 2 |
| `AddPremium`, `SpendPremium`, `ReciboYaProcesado`, `MarcarRecibo` | — | Solo para monetización |
| `SetClase`, `EquiparItem`, `DesequiparItem` | `boolean` | Fase 3 |
| `EnviarItemOffline(userId, itemId, n, rareza, meta, motivo)` | `boolean` | Buzón de ítems |
| `MoverRanura`, `DividirPila`, `QuitarDeRanura`, `AgregarInstancia`, `BuscarPorUid`, `RanurasLibres`, `RanurasNecesarias` | — | Fase 4: síncronas, todo o nada |
| `NivelProfesion`, `AddXpProfesion`, `MarcarKitInicial` | — | Profesiones |
| `SetFaccion`, `SetAjuste` | `boolean` | Bando y ajustes (valores validados contra listas y rangos) |
| `RegistrarPendiente*`, `QuitarPendiente*`, `PendientesBanco` | — | Diarios de subasta y banco de hermandad |
| `SetTituloPersonalizado`, `ExtenderBoosterXp`, `Fichas`, `AgregarFicha`, `UsarFicha`, `MarcarPackInicio` | — | Monetización |
| `SetMetaRanura` | `boolean` | Cambia los metadatos de un ítem (re-roll) |
| `Barras(datos)`, `SetBarras(player, clase, lista)` | — | Barras **de la clase actual** (`BarrasPorClase[clase]`; `Barras` es el formato viejo, se lee solo si todas sus habilidades son de esa clase): el Asesino y el Chatarrero no se mezclan |
| `SetCooldownLargo` | — | Recargas de 60 s o más que sobreviven a morir, reconectar y cambiar de servidor: habilidades del Asesino (Cat II a IV) y del Chatarrero, y la espera de la reparación de campo (`forja:campo`) |
| `Mutar(player, seccion, fn)` | `boolean` | Cambio genérico sin pausas; avisa la sección al cliente |

Señales: `PerfilCargado(player, datos)` y `DatosCambiados(player, seccion)`.

## Mago Elemental (campo opcional, sin subir la versión)

`MagoElemental: { Elemento: string?, Generacion: number }?` — elemento
consagrado (`"FIRE"` … `"POISON"`) y generación. Opcional como
`SummonerSkins`: un perfil sin el campo es «sin consagración». Se sanea al
leer (`ReglasElementales.Sanear`) y solo lo escribe `DataManager.Consagrar`
(lo llama `TemplosElementales` al confirmar en un altar), atómico contra la
generación. No se toca al cambiar de clase. Las barras de cada elemento van
en `BarrasVisualesPorClase` con la clave `MagoElemental/<ELEMENTO>`. Las
recargas de Cat II–IV usan `CooldownsLargos` como las de todas las clases.

## Paladín (sin campos nuevos)

El Paladín no agrega campos al perfil ni sube la versión. Sus barras van en
`BarrasVisualesPorClase` con la clave `Paladin`; sus recargas de Cat II–IV, en
`CooldownsLargos` por SkillId. Las Cargas de Fe, escudos, vínculos, protecciones, zonas y
reservas de resurrección viven solo en la memoria del servidor (nunca se guardan). El escudo
inicial `EscudoRoble` es un ítem normal del inventario.
