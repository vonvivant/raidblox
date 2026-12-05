# Registro de Places

Un place pasa por cuatro estados, y confundirlos es lo que hace que algo "funcione en Studio y no en el juego".
Este registro existe para que en cualquier momento se sepa en cuál está cada uno.

| Estado | Qué significa | Quién lo cambia |
| --- | --- | --- |
| **Creado** | el place existe en Roblox y tiene un PlaceId propio | el propietario, en el Creator Hub |
| **Configurado** | su PlaceId está escrito en `ZoneConfig` / `MazmorrasConfig`, así que el software lo reconoce | software, con el id que pasa el propietario |
| **Sincronizado** | el software del commit actual está publicado en ese place | los dos, siguiendo el procedimiento de abajo |
| **Probado** | alguien lo jugó y el autodiagnóstico salió limpio | el propietario |

**`PlaceId = 0` no es un identificador: es "place no creado".** Está así en `ZoneConfig` a propósito y el portal se
lo dice al jugador ("esa zona no está disponible"). Ninguna fila de este registro puede declararse creada con
PlaceId 0, y `python3 tests/estaticas.py` falla si alguna lo hace.

---

## Estado hoy

Hay **un solo place real**: el que usás para probar, que corre como zona `Pruebas` porque ningún PlaceId de la
config coincide con el suyo. Todo lo demás existe como configuración y nunca se ejecutó.

<!-- REGISTRO:INICIO -->

| Zona (id de config) | Nombre | PlaceId | Creado | Configurado | Sincronizado | Probado |
|---|---|---|---|---|---|---|
| `CiudadPrincipal` | Ciudad Principal | — | no | no | no | no |
| `CapitalRoja` | Bastión Carmesí | — | no | no | no | no |
| `CapitalAzul` | Ciudadela Azur | — | no | no | no | no |
| `Bosque` | Bosque Susurrante | — | no | no | no | no |
| `ReinoFuego` | Reino de Fuego | — | no | no | no | no |
| `GuerraArquitectos` | Guerra de Arquitectos | — | no | no | no | no |
| `CriptaDelGuardian` | Cripta del Guardián (mazmorra) | — | no | no | no | no |

<!-- REGISTRO:FIN -->

La tabla de arriba es la que lee `python3 tests/estaticas.py`, por eso tiene esas siete columnas y no más. Los
demás datos de cada place viven en su ficha, abajo.

### Ficha por place

Cuando un place exista, se le abre una ficha con estos campos. Es la plantilla; hoy no hay ninguna llena porque no
hay ningún place de zona creado.

```
Nombre:                   el nombre visible de la experiencia o del place
PlaceId:                  el número real. NUNCA 0: cero significa "no creado"
Tipo de mapa:             ciudad | territorio de facción | arena de guerra | mazmorra | isla inicial
Estado de publicación:    no creado | creado | publicado privado | publicado
Estado de sincronización: nunca | commit <sha> del <fecha>
Sistemas habilitados:     qué sistemas corren ahí (los decide la zona y la presencia del contenido)
Dependencias:             otros places a los que viaja o de los que recibe jugadores
Versión de software:      el tag publicado, p. ej. v1.2.3
Contratos visuales:       qué etiquetas y marcadores tiene que haber colocados (de contratos-visuales.md)
Estado de pruebas:        sin probar | autodiagnóstico limpio | probado con 1 cliente | probado con 2 clientes
Responsables:             diseño visual / software
Documentación:            el doc del sistema principal de ese place
```

**Cómo se incorpora un place nuevo.** Cuando me digas que creaste uno: me pasás su PlaceId, verifico que exista y
que sea el que decís, lo agrego a `servePlaceIds` y a la config, le abro la ficha, y recién entonces queda dentro
del alcance del software. No invento PlaceIds ni uso 0 como válido.

Además existe, fuera de esta tabla, **la experiencia publicada "RaidBlox"**, que es donde probás hoy. No tiene fila
porque no es ninguna de las zonas de la config: es el place genérico que corre en modo pruebas. Cuando crees los
places reales, el primero debería *ser* este, renombrado y con su id en `ZoneConfig`.

> **Ojo:** hay una "Experiencia sin título" duplicada en la cuenta. Publicar siempre en **RaidBlox**. Esa
> duplicación es justamente el motivo por el que `servePlaceIds` es importante (ver
> [rojo-sincronizacion.md](rojo-sincronizacion.md)).

## Qué pasa si se apaga `ModoPruebas` antes de tener PlaceIds

Esto es el riesgo más concreto que tiene hoy el lanzamiento, y no da ningún error.

`ZoneManager.ZonaActual()` resuelve así: en Studio devuelve `"Pruebas"`; si no, busca el `game.PlaceId` entre las
zonas de la config; y si no lo encuentra, devuelve `"Pruebas"` **solo mientras `ModoPruebas` esté encendido**. Con
los PlaceId en 0 y `ModoPruebas` apagado devuelve **nil**, y seis sistemas reciben nil: enemigos, jefes de mundo,
mazmorras, exploración, navegación y bandos. Ninguno falla: simplemente no generan nada.

El resultado es un mundo vacío, sin un solo mensaje en el log que lo explique. **El orden correcto es: crear los
places → escribir sus PlaceId → recién entonces apagar `ModoPruebas`.**

## Procedimiento de publicación

La regla es **una tanda, un commit**: nunca un place solo.

1. Verificar: `./tools/verificar.sh` tiene que terminar en `Todo verificado.`
2. Etiquetar el commit: `git tag -a v1.2.3 -m "..."` y `git push --tags`.
3. Sincronizar y publicar **todos** los places desde ese tag, uno por uno.
4. Anotar el tag en la descripción de cada place y actualizar este registro.

Por qué importa el "todos": los places comparten el DataStore de perfiles. Un place con software viejo leyendo un
perfil escrito por el nuevo es la receta del bug irreproducible. Hay una red puesta —`DataManager` expulsa al
jugador si sus datos son de una versión más nueva que la que el servidor conoce— pero una red es para cuando algo
sale mal, no un plan.

Y la consecuencia directa: **si una tanda sube la versión del esquema de datos, hay que republicar todos los
places de esa tanda.** Esto va a pasar con la migración de facciones, que sube el esquema a v6
([plan-migracion-neutral.md](plan-migracion-neutral.md)).

## Instancias: cuándo un place se multiplica

Tres mecanismos distintos, y conviene no mezclarlos:

| Mecanismo | Cómo se arma | Quién lo usa hoy |
| --- | --- | --- |
| **Place público** | `TeleportAsync(placeId, {jugador})`: caen en servidores compartidos, mezclados | todos los portales entre zonas |
| **Servidor reservado** | `ReserveServer` + teleport con la clave: un servidor privado para ese grupo | mazmorras, cuando la mazmorra tiene PlaceId real |
| **Instancia local** | el servidor arma la instancia lejos, en el aire, dentro del mismo servidor | mazmorras, cuando el PlaceId es 0 (hoy) |

La idea de **una isla inicial reutilizada por las tres facciones en instancias separadas** necesita el segundo
mecanismo, con la clave de reserva por facción en vez de por grupo. El patrón ya está escrito en
`MazmorraManager`, así que es copiable; no está hecho porque arrastra una decisión de diseño: con instancias por
facción, Rojo y Azul **nunca se cruzan** en esa isla, y eso cambia qué significan las zonas PvP ahí y qué sentido
tiene la regla del neutral que toma bando al atacar.
