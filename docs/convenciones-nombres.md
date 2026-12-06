# Convenciones de nombres e identificadores

**Propuesto, pendiente de tu aprobación.** No se aplicó a nada todavía.

---

## La idea que hace que esto no se rompa: tres nombres distintos, tres trabajos distintos

El error clásico es tener un solo nombre y pedirle que sirva para todo. Acá hay tres, y conviene no mezclarlos:

| | Para qué | Ejemplo | ¿Lo lee el software? | ¿Se persiste? |
| --- | --- | --- | --- | --- |
| **Identificador lógico** | la clave en las configuraciones y en los datos guardados | `Herrero`, `VetaHierro`, `CriptaDelGuardian` | **sí, es lo que usa** | **sí** |
| **Nombre técnico** | `Instance.Name` en el Workspace, para que vos navegues el Explorador | `NPC_NEUTRAL_HERRERO_001` | **no** | no |
| **Nombre visible** | lo que lee el jugador en pantalla | `Herrero`, `Cripta del Guardián` | solo para mostrarlo | no |

Esto responde directo a tu punto 2: **el software identifica los objetos por IDs, atributos y etiquetas, nunca por
`Instance.Name`.** Ya es así hoy —lo verifiqué, las únicas excepciones son `HumanoidRootPart` y `PrimaryPart`, que
son nombres que define Roblox— y el nombre técnico existe para que **vos** puedas encontrar algo entre quinientos
objetos, no para que el código lo busque.

Consecuencia práctica, y es la que importa: **podés renombrar cualquier objeto del Workspace sin romper nada.** El
nombre técnico es una ayuda para humanos. El identificador lógico, en cambio, está escrito en los perfiles de los
jugadores: cambiarlo es una migración de datos.

---

## La regla que verifica esta convención

Desde el 05/12 la regla 7 de `tests/estaticas.py` comprueba que **todo
identificador que la documentación cita exista**. Corre con
`./tools/verificar.sh`, sin depender de GitHub Actions, y hace dos cosas
distintas:

1. **Que el token exista en algún lugar del código.** Todo token PascalCase
   entre backticks en cualquier `.md` tiene que aparecer en `src/`, `tests/` o
   `tools/`. De los 795 tokens que hay en los documentos, 23 no aparecían, y
   dos de esos 23 eran identificadores inventados.
2. **Que un ejemplo de una tabla de configuración sea clave de esa tabla.** Si
   una línea nombra `ProfesionesConfig.Nodos` y después dice `p. ej. X`, la
   regla lee las claves reales de esa tabla y exige que `X` esté entre ellas.
   Este segundo chequeo existe porque el primero no alcanza: `Herrero` existe
   en el código —es un arquetipo de NPC— así que un documento que lo cite como
   nodo de recolección pasaría limpio por el chequeo 1 y le diría a una
   persona que ponga un atributo que el juego va a rechazar.

Los nombres técnicos en mayúsculas (`NODE_VETA_HIERRO_001`, `SPAWN`) no se
chequean: por convención van en mayúsculas y nunca son claves de configuración.

Cuando un documento necesita nombrar algo que el código no tiene —un módulo
planificado, un nombre viejo, un contraejemplo— va en
`tests/identificadores-documentados.txt` **con su motivo**, que la regla exige.
Ese archivo terminó siendo útil por sí solo: es el registro de todo lo que los
documentos prometen y el código todavía no tiene.

## Gramática del nombre técnico

```
<CATEGORIA>_[<FACCION>_]<ID_LOGICO>_<NNN>
```

- **CATEGORIA** — de la tabla de abajo, en mayúsculas.
- **FACCION** — `AZUL`, `ROJO` o `NEUTRAL`. **Solo si el objeto tiene facción.** Un árbol no la tiene.
- **ID_LOGICO** — el identificador lógico pasado a `MAYUSCULA_CON_GUIONES`. La regla de conversión es mecánica:
  cortar el PascalCase en cada mayúscula y unir con `_`. `VetaHierro` → `VETA_HIERRO`;
  `CriptaDelGuardian` → `CRIPTA_DEL_GUARDIAN`. **Esto es lo que hace que la convención se pueda verificar sola**:
  la herramienta de auditoría deriva el nombre esperado desde la config y lo compara.
- **NNN** — tres dígitos, desde `001`, contando por cada combinación de categoría + facción + id lógico dentro de
  un mismo place.

### Categorías

| CATEGORIA | Para qué | Etiqueta que lleva | ¿Facción? |
| --- | --- | --- | --- |
| `NPC` | NPC con oficio, de misión o personalizador | `NpcArquetipo` / `NpcMision` / `NpcPersonalizador` | sí |
| `MOB` | enemigo común ya colocado | — (lo crea el servidor) | no |
| `BOSS` | jefe de mundo o de mazmorra | — (lo crea el servidor) | no |
| `SPAWN` | marcador de dónde aparece un mob o un jefe | `SpawnEnemigo` / `SpawnJefe` | no |
| `NODE` | nodo de recolección | `NodoRecoleccion` | no |
| `STATION` | estación de crafteo | `EstacionCrafteo` | no |
| `PORTAL` | portal entre zonas | `Portal` | no |
| `ARRIVAL` | punto de llegada dentro de una zona | `PuntoLlegada` | no |
| `STONE` | piedra de teleport | `PiedraTeleport` | no |
| `POI` | punto de interés | `PuntoInteres` | no |
| `CHEST` | cofre | `Cofre` | no |
| `AREA` | zona PvP o zona segura | `ZonaPvP` / `ZonaSegura` | no |
| `TRIGGER` | activador de misión | `ActivadorMision` | no |
| `INTERACT` | interactuable genérico | `Interactuable` | no |
| `PLOT` | parcela | — (las dibuja el servidor) | no |
| `BUILDING` | edificio, decoración, pieza de mapa | — (sin función) | no |
| `CORE` | núcleo de castillo | `NucleoCastillo` | sí |

Las etiquetas marcadas como pendientes (`SpawnEnemigo`, `SpawnJefe`, `PuntoLlegada`, `Cofre`, `ZonaSegura`,
`ActivadorMision`, `Interactuable`) **todavía no existen en el código**. Están en el plan, no implementadas:
ver [plan-maestro.md](plan-maestro.md), etapa F.

### Tus ejemplos, traducidos

| Lo que propusiste | Según esta gramática | Nota |
| --- | --- | --- |
| `NPC_NEUTRAL_HERRERO_001` | ✅ igual | el id lógico `Herrero` ya existe en la config |
| `NPC_AZUL_COMERCIANTE_001` | ✅ igual | |
| `NPC_ROJO_GUARDIA_001` | ✅ igual | |
| `MOB_LOBO_N05_001` | `MOB_LOBO_001` | **ver abajo: el nivel** |
| `BOSS_DUNGEON001_GUARDIAN_001` | `BOSS_GUARDIAN_001` | **ver abajo: el place** |
| `CHEST_COMUN_001` | ✅ `CHEST_COMUN_001` | si existe un id lógico `Comun` de cofre |
| `PORTAL_DUNGEON001_ENTRADA` | `PORTAL_CRIPTA_DEL_GUARDIAN_001` | el destino sale del atributo `Destino`, no del nombre |
| `STATION_HERRERIA_001` | `STATION_YUNQUE_001` | el id lógico de la estación hoy es `Yunque` |
| `PLOT_HERRERIA_001` | `PLOT_<BARRIO>_001` | las parcelas las dibuja el servidor; el nombre lo pone él |
| `BUILDING_HERRERIA_001` | ✅ igual | sin función, el nombre es libre |
| `SPAWN_MOB_LOBO_001` | `SPAWN_LOBO_001` | `SPAWN` ya dice que es un punto de aparición |

### Las dos cosas que saqué de tus ejemplos, y por qué

**El nivel (`N05`).** El nivel del lobo vive en `EnemigosConfig.Enemigos.Lobo.Nivel`. Si además está en el nombre,
hay dos fuentes para el mismo dato y van a separarse: el día que subas el lobo a nivel 7, los nombres en el mapa
siguen diciendo `N05` y mienten. Si querés el nivel visible en el Explorador, lo correcto es que el **id lógico** lo
tenga (`LoboN5` en la config), y entonces aparece solo: `MOB_LOBO_N5_001`. Así hay una sola fuente.

**El place (`DUNGEON001`).** Un objeto está dentro de un place: el place no necesita estar en el nombre, igual que
no escribís la ciudad en el nombre de cada casa. Y si lo ponés, el día que muevas el jefe a otra mazmorra el nombre
miente. La mazmorra a la que pertenece un jefe es el place donde está colocado, y el registro de places
([registro-places.md](registro-places.md)) dice qué sistemas vive en cada uno.

En los dos casos la regla es la misma: **un dato, un lugar.** Si está en dos, uno de los dos va a estar
desactualizado y nadie va a saber cuál.

---

## Identificadores lógicos: cómo se eligen

Los que ya existen se quedan como están: están escritos en los perfiles de los jugadores. Para los nuevos:

- `PascalCase`, sin espacios, **sin acentos ni ñ**. `CriptaDelGuardian`, no `CriptaDelGuardián`.
- Descriptivo del qué, no del dónde ni del cuándo. `VetaHierro`, no `VetaDelCerroNorte`.
- **Estable para siempre.** Renombrar uno es una migración de datos con su versión de esquema, como la de
  facciones ([plan-migracion-neutral.md](plan-migracion-neutral.md)). No se hace por gusto.
- Único dentro de su categoría. Dos nodos no pueden llamarse igual; un nodo y un NPC sí.

## Nombres visibles: los propongo, los aprobás vos

Como pediste en tu punto 2, los nombres que lee el jugador van a propuesta. Hoy los 39 NPC, los 3 enemigos, los 2
jefes y las 7 zonas ya tienen un nombre visible en las configs (están en
[inventario-contenido.md](inventario-contenido.md) y [npcs-matriz.md](npcs-matriz.md)): **son borradores míos, no
decisiones**. Cuando quieras revisarlos, los paso en una lista y cambiás los que no te gusten; cambiar un nombre
visible es gratis y no toca datos.

---

## Ficha de objeto funcional

Cada objeto funcional tiene los diez datos que pediste. Ocho de los diez **ya los puede sacar la herramienta de
auditoría del propio mundo y del código**, sin lista a mano:

| Dato | De dónde sale |
| --- | --- |
| Nombre técnico | `Instance.Name` en el Workspace |
| Identificador lógico | el atributo (`Arquetipo`, `Nodo`, `Estacion`, `Destino`…) |
| Nombre visible | el campo `Nombre` de la config |
| Categoría | de la etiqueta que lleva |
| Facción | el atributo `Faccion`, si corresponde |
| Atributos | los que tenga puestos |
| Etiquetas | las de CollectionService |
| Sistema responsable | tabla fija: etiqueta → sistema |
| Estado de implementación | de la matriz de NPC y del inventario |
| Estado de integración visual | **el único que hay que anotar a mano**: placeholder, provisional o definitivo |

Ese último se resuelve con un atributo en el modelo: `Visual = "Placeholder" | "Provisional" | "Definitivo"`. Lo
pone quien hace el trabajo —yo al entregar un placeholder, vos al poner el modelo final— y la herramienta de
validación puede listar lo que falta reemplazar. Es lo que pediste como "placeholders pendientes de reemplazo" en
el punto 8.

---

## Qué pasa con lo que ya está nombrado de otra forma

Nada, y a propósito. El software no lee `Instance.Name`, así que un objeto mal nombrado **funciona igual**. La
convención es para que el Explorador sea navegable, no un requisito de funcionamiento.

El plan es: la herramienta de auditoría (etapa E de [plan-maestro.md](plan-maestro.md)) lista lo que no cumple y
**propone** el nombre correcto derivado de la config; vos renombrás lo que te parezca, cuando te parezca. La
herramienta **no renombra nada**, como pediste en el punto 8.
