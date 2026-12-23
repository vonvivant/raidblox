# Contratos de integración con Roblox Studio

Este es el documento que va abierto al lado de Studio. Dice **qué poner en el mundo, cómo etiquetarlo y qué
atributos necesita** para que el software lo encuentre y lo haga funcionar.

La regla que gobierna todo: **el software no coloca nada, descubre lo que vos colocás.** Ningún sistema crea,
mueve, redimensiona ni reorienta un objeto del Workspace. Si falta un atributo o un objeto, el servidor lo **avisa
en el log** y sigue; nunca lo corrige por su cuenta ni lo inventa.

Qué documento usar para qué:

- **Este**: qué poner y cómo etiquetarlo.
- [inventario-contenido.md](inventario-contenido.md): qué contenido existe y con qué números (generado desde las configs).
- [npcs-matriz.md](npcs-matriz.md): los 40 NPC, su oficio y su estado (generado desde la config).
- [registro-places.md](registro-places.md): qué place existe, está configurado, sincronizado y probado.

---

## Cómo leer una fila

Cada contrato tiene cuatro partes: **qué clase de objeto** tiene que ser, **qué etiqueta** lleva (en Studio:
ventana *Ver → Editor de etiquetas*, o el panel de propiedades de CollectionService), **qué atributos** necesita
(panel de propiedades, abajo, sección *Atributos*) y **qué pasa si falta algo**.

Un detalle que ahorra dolores de cabeza: para un `Model`, el software busca su posición en `PrimaryPart` o en un
hijo llamado `HumanoidRootPart`. Un Model sin ninguno de los dos **no se registra**, y el log lo dice.

---

## 1. NPC con oficio

Los 39 arquetipos de [npcs-matriz.md](npcs-matriz.md).

| | |
| --- | --- |
| **Objeto** | `Model`, con `PrimaryPart` o `HumanoidRootPart` |
| **Etiqueta** | `NpcArquetipo` |
| **Atributos** | `Arquetipo` (string): la clave del arquetipo, p. ej. `Herrero`. `Faccion` (string): `Rojo`, `Azul` o `Neutral` |
| **Si falta** | `[Npc] <ruta> necesita los atributos Arquetipo y Faccion válidos y una parte raíz` |
| **Si la facción no corresponde** | `[Npc] <ruta>: <arquetipo> no tiene versión <faccion>` — no todos los oficios existen en las tres facciones; la columna "Versiones" de la matriz dice cuáles |
| **Qué pone el software** | el atributo `NpcId`, que además sirve de marca de "ya adoptado": un Model que ya lo tiene no se vuelve a registrar |

El servidor valida por su cuenta la distancia (14 studs), la facción y el perfil del jugador antes de atender
cualquier pedido, así que el Model no necesita colliders ni prompts especiales.

## 2. NPC de misión

| | |
| --- | --- |
| **Objeto** | `Model` |
| **Etiqueta** | `NpcMision` |
| **Atributos** | ninguno obligatorio |

## 3. NPC personalizador (barbero / probador)

| | |
| --- | --- |
| **Objeto** | `Model`, con `PrimaryPart` o `HumanoidRootPart` |
| **Etiqueta** | `NpcPersonalizador` |
| **Atributos** | `Arquetipo` (string) |
| **Si falta la raíz** | `[Personalizador] El NPC <ruta> necesita HumanoidRootPart o PrimaryPart` |

## 4. Nodo de recolección

Árboles, vetas, matas, orillas de pesca. Los ids están en [inventario-contenido.md](inventario-contenido.md#nodos-de-recolección).

| | |
| --- | --- |
| **Objeto** | `BasePart` |
| **Etiqueta** | `NodoRecoleccion` |
| **Atributos** | `Nodo` (string): la clave del nodo en `ProfesionesConfig.Nodos`, p. ej. `VetaHierro`. **Los siete valores válidos están en [inventario-contenido.md](inventario-contenido.md#nodos-de-recolección)** — no inventes uno |
| **Si no es Part** | `[Recoleccion] <ruta> tiene la etiqueta de nodo pero no es una Part` |
| **Si falta el atributo** | aviso en el log con la ruta y la lista de claves válidas |
| **Verificación al arrancar** | `[Recoleccion] N de M nodos listos`. Si N < M, hay nodos mal etiquetados y el log dice cuáles |
| **Qué pone el software** | el `ProximityPrompt` con la tecla, el alcance (14 studs) y el minijuego |

> **No existe ningún nodo de árbol ni de madera**, y conviene saberlo antes de buscarlo. Las profesiones de
> recolección son tres —Minería (pico), Herboristería (hoz) y Pesca (caña)— y sus siete nodos son vetas, hierbas,
> lino y orillas. La `Madera` como material existe, pero sale del botín de enemigos y de los nodos de recurso de la
> **arena de la Guerra**, que es otro sistema con su propio atributo `Recurso` y no usa esta etiqueta. Si algún día
> querés una profesión de leñador, hoy no está: es contenido nuevo, no un nodo que falte etiquetar.

## 5. Estación de crafteo

Yunque, mesa de alquimia, telar, fogón. Los tipos están en [inventario-contenido.md](inventario-contenido.md#estaciones-de-crafteo).

| | |
| --- | --- |
| **Objeto** | `BasePart` |
| **Etiqueta** | `EstacionCrafteo` |
| **Atributos** | `Estacion` (string): el tipo, p. ej. `Yunque`. `SinPrompt` (boolean, opcional): `true` para una estación que se abre hablando con un NPC artesano y no con su propio cartel |
| **Si falta el atributo** | `[Crafteo] Estación <ruta> sin atributo Estacion válido` |
| **Alcance** | 14 studs, igual que el de los NPC a propósito ([deuda-tecnica.md](deuda-tecnica.md)) |

## 6. Portal entre zonas

| | |
| --- | --- |
| **Objeto** | `BasePart` (funciona por contacto: `CanCollide` en false y atravesable es lo habitual) |
| **Etiqueta** | `Portal` |
| **Atributos** | `Destino` (string): el id de la zona en `ZoneConfig.Zonas`, p. ej. `Bosque`. **Las seis zonas válidas son `CiudadPrincipal`, `CapitalRoja`, `CapitalAzul`, `Bosque`, `ReinoFuego` y `GuerraArquitectos`**. `Spawn` (string, opcional): a qué punto de llegada va dentro de esa zona |
| **Si falta `Destino`** | `[ZoneManager] Portal <ruta> sin atributo Destino` |
| **Si el place no existe** | el portal avisa al jugador que la zona no está disponible. Un `PlaceId = 0` en `ZoneConfig` es exactamente eso: ver [registro-places.md](registro-places.md) |

## 7. Piedra de teleport y punto de interés

| | | |
| --- | --- | --- |
| | **Piedra** | **Punto de interés** |
| **Objeto** | `BasePart` | `BasePart` |
| **Etiqueta** | `PiedraTeleport` | `PuntoInteres` |
| **Atributos** | `Piedra` (string): clave de `ExploracionConfig.Piedras` | `SinPrompt` (boolean, opcional) |
| **Si falta** | `[Exploracion] <ruta> necesita el atributo Piedra con una clave de ExploracionConfig` | — |
| **Si no la colocás** | el sistema crea una procedural en la posición de la config | ídem |

El descubrimiento de un punto de interés es por proximidad (35 studs), sin prompt.

## 8. Resto de objetos interactivos

| Qué | Objeto | Etiqueta | Atributos |
| --- | --- | --- | --- |
| Casa de Subastas | `BasePart` | `CasaSubastas` | — |
| Bóveda (cofre) | `BasePart` | `CofreVault` | — |
| Muelle de ruta marítima | `BasePart` | `MuelleRuta` | — |
| Núcleo de castillo (asedios) | `Model` | `NucleoCastillo` | — |
| Zona PvP | `BasePart` (el piso del área) | `ZonaPvP` | — |
| Piedra de castillo (Cantero) | `BasePart` | `PiedraCastillo` | — |

`ZonaPvP` merece una nota: es la etiqueta que habilita el combate entre jugadores en ese pedazo de mapa. Fuera de
una parte etiquetada así, y fuera de la Guerra y de las arenas, nadie puede atacar a nadie. Es tu palanca de diseño
más directa sobre el PvP.

## 9. Mapa de la Guerra de Arquitectos

Es el único caso donde **la presencia del contenido enciende un modo de juego**: `ArchitectWarManager` se activa si
el place es el de la Guerra **o** si encuentra la carpeta del mapa en el Workspace (`GuerraConfig.NombreCarpetaMapa`).
La estructura que espera —bases por equipo, nodos de recursos, depósitos— está en
[guerra-arquitectos.md](guerra-arquitectos.md).

Si no encuentra un mapa válido: `[Guerra] No se encontró un mapa válido; la Guerra de Arquitectos queda desactivada`.

---

## Convenciones de nombres e identificadores

- **Claves de configuración**: `PascalCase` sin espacios ni acentos (`VetaHierro`, `CriptaDelGuardian`,
  `CapitalRoja`). Son identificadores internos y **se persisten en los datos del jugador**, así que renombrar
  una clave es una migración, no un cambio de texto.
- **Nombres visibles**: el campo `Nombre` de la config, con acentos y espacios (`Cripta del Guardián`). Cambiarlo es
  gratis y no toca datos.
- **Nombres de instancia en el Workspace**: no los lee nadie, salvo `HumanoidRootPart` y `PrimaryPart`. Poneles lo
  que te sirva para encontrarlos.
- **Nombre técnico vs. identificador lógico**: son dos cosas distintas y conviene no mezclarlas. La convención
  completa está en [convenciones-nombres.md](convenciones-nombres.md). Lo esencial: el software **no lee
  `Instance.Name`**, así que podés renombrar cualquier objeto del Workspace sin romper nada; el identificador lógico
  (la clave de la config) sí está escrito en los perfiles de los jugadores, y cambiarlo es una migración.
- **Facciones**: los tres nombres oficiales son **Azul**, **Rojo** y **Neutral**. Neutral se identifica con el color
  blanco, pero nunca se llama "Blanco". El código usa los mismos tres ids (`Types.Faccion`) desde la migración del
  19/12 ([plan-migracion-neutral.md](plan-migracion-neutral.md)); antes el neutral de los jugadores se llamaba
  `Violeta`.
- **Ids de NPC**: `NpcId` lo asigna el servidor. No lo pongas a mano.

---

## Lo que el software decide y vos no deberías tocar

Para que la frontera quede clara en los dos sentidos. Estos objetos los **crea el servidor** en tiempo de ejecución,
y editarlos en Studio no sirve de nada porque se recrean:

- Los `ProximityPrompt` de nodos, estaciones, piedras y portales (texto, tecla, alcance).
- Los enemigos y los jefes: hoy son modelos procedurales que `EnemyManager` construye con la escala y el color de la
  config. Reemplazarlos por modelos tuyos es trabajo pendiente y necesita un contrato nuevo (ver abajo).
- Las parcelas: `ParcelaManager` dibuja la grilla de cada barrio desde su `Origen`.
- El equipo visible (arma, casco, pechera) sobre el personaje.
- El aura de bando, los números flotantes y todo el HUD.
- Los objetos de la plaza de prueba y los NPC de prueba, que solo existen con `ModoPruebas`.

---

## Contratos de marcadores: planificados, todavía no implementados

Estos son los que faltan para que puedas **colocar** cosas que hoy el software genera desde una configuración. Son
la etapa G del [plan-maestro.md](plan-maestro.md) y **no existen en el código todavía**: poner estas etiquetas hoy
no hace nada.

| Etiqueta | Objeto | Atributos | Qué haría |
| --- | --- | --- | --- |
| `SpawnEnemigo` | `BasePart` | `Enemigo` (id del enemigo), `Cantidad` (opcional), `Dispersion` (opcional) | el puesto de aparición en tu posición, en lugar del `Vector3` de la config |
| `SpawnJefe` | `BasePart` | `Jefe` (id del jefe) | ídem para jefes de mundo |
| `PuntoLlegada` | `BasePart` | `Llegada` (nombre del punto) | a dónde cae quien entra por un portal con ese `Spawn` |
| `Cofre` | `Model` o `BasePart` | `Cofre` (id de la tabla de botín) | un cofre abrible |
| `ZonaSegura` | `BasePart` | — | lo contrario de `ZonaPvP`: nadie puede atacar ahí, ni en Guerra |
| `ActivadorMision` | `BasePart` | `Mision` (id), `Paso` (opcional) | avanzar una misión al entrar en el área |
| `Interactuable` | `Model` o `BasePart` | `Accion` (id de la acción) | un objeto con prompt para cosas sueltas |

**Cómo van a convivir con las configs.** Si hay marcador, gana el marcador; si no hay, se usa la config. Las dos
fuentes funcionan a la vez, así que no hay día de la mudanza: colocás marcadores cuando quieras y lo que todavía no
tiene sigue andando. El informe de arranque va a decir de dónde salió cada cosa:

```
[Spawns] Lobo: marcador (3) · config (1)
```

## Contratos que todavía no existen y hacen falta

Lo anoto acá porque es lo que te va a frenar en cuanto empieces a poner arte, y porque son decisiones que necesitan
las dos firmas.

### Modelos para enemigos y jefes

Diseñado y pendiente de aprobación: está en [placeholders.md](placeholders.md). En resumen, la cadena
`ModelosRaidBlox/` (tuya, fuera del alcance de Rojo) → `Plantillas/` (mía, del repo) → procedural, con el contrato
de lo que un modelo tiene que traer y el rechazo de los que lleven scripts adentro.

Lo bueno: la separación entre lo funcional y lo visual **ya existe** en los enemigos, así que reemplazar el rig
completo ya funciona. Falta solamente el paso de búsqueda.

### <a id="posiciones-en-config-vs-en-el-mundo"></a>Posiciones en config vs. en el mundo

Esta es la tensión más grande entre la división de responsabilidades y el código actual, y conviene decidirla antes
de diseñar mapas de verdad.

**El posicionamiento es tuyo**, pero hoy estas posiciones viven como `Vector3` dentro de archivos de configuración:

| Qué | Dónde está hoy |
| --- | --- |
| Puestos de aparición de enemigos | `EnemigosConfig.Spawns[].Posicion` |
| Jefes de mundo | `RaidBloxConfig.Jefes[].Posicion` |
| Piedras de teleport y puntos de interés | `ExploracionConfig.Piedras / .Interes` |
| Origen de cada barrio de parcelas | `ParcelasConfig.Barrios[].Origen` |
| Portal de mazmorra | `MazmorrasConfig.PosicionPortal` |

Las dos salidas posibles:

1. **Dejarlo en config y aceptar que esas posiciones las editás vos ahí.** Es un archivo de datos, no lógica; lo
   abrís, cambiás tres números y listo. Ventaja: cero trabajo. Desventaja: coordenadas a ciegas, sin ver el mapa.
2. **Mover cada una a un objeto etiquetado en el Workspace**, igual que los nodos y las estaciones: una Part con
   `SpawnEnemigo` y el atributo `Enemigo`, y el servidor la descubre. Ventaja: las colocás mirando el mapa, que es
   como se debería trabajar. Desventaja: es un contrato nuevo por cada caso y hay que escribirlos.

**Mi recomendación: la 2 para enemigos, jefes y piedras** —que son los que querés acomodar mirando el terreno— y la
1 para los barrios de parcelas y el portal de mazmorra, que son uno o dos puntos y cambian poco. No lo implemento
sin tu aprobación: es trabajo de software, pero cambia tu manera de trabajar.

### Puntos de anclaje

Existe el atributo `Anclaje` (4 usos) pero no hay un contrato documentado de `Attachment` para efectos, monturas ni
equipo. Cuando aparezca el arte lo vamos a necesitar; hoy no hay nada que documentar porque no hay arte que anclar.

---

## Tareas pendientes para el diseñador

Lo que hace falta de tu lado, en orden de lo que más desbloquea:

1. **Respaldar el trabajo visual** con un procedimiento verificable. Es la prioridad 1 y está en
   [respaldos-visuales.md](respaldos-visuales.md): hoy el `.rbxl` no está en control de versiones.
2. **Pasarme los PlaceId** de los places que existan, para [registro-places.md](registro-places.md). Un
   `PlaceId = 0` no es un identificador válido: es "place no creado".
3. **Etiquetar lo que ya colocaste** según las tablas de arriba, y mirar el log: `[Autodiagnostico] Todo enganchado`
   es la línea que dice que no quedó nada suelto.
4. **Decidir los dos puntos abiertos**: posiciones en config vs. en el mundo (arriba) y quién es dueño de la
   interfaz ([plan-interfaces.md](plan-interfaces.md)).
5. **Arte que falta**: modelos `.glb` de armas y armaduras, texturas de decals, pares ColorMap+NormalMap de las
   marcas, accesorios de peinado del barbero, y modelos para enemigos y jefes cuando exista su contrato.

## Altar elemental (Mago Elemental)

| Campo | Valor |
|---|---|
| Etiqueta | `AltarElemental` |
| Clase | `BasePart` (el punto de interacción) |
| Atributos | `TempleId` (clave de `ElementalTempleConfig.Templos`), `ElementId` (el del templo), `ZoneId` opcional (si está, igual al del registro) |
| Sistema | `TemplosElementales` |
| Lo agrega el software | un `ProximityPrompt` `PromptConsagracion` en ejecución (marcado `Temporal`) |

La etiqueta sola no legitima nada: el servidor exige que el registro del
templo esté `Enabled`, con `ZoneId` igual a la zona del place y `PlaceId`
igual a `game.PlaceId` (`ElementalTempleConfig.ValidarAltar`), al descubrir
el altar y en cada uso. Un altar inválido se ignora con un aviso
`[Templos] altar ignorado …` en la salida. El software no mueve, crea ni
borra nada del mapa. El AuditorWorkspace conoce la etiqueta.
