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

## El place de desarrollo

Existe **un place real**, que es donde se corrieron T-009 y T-010 el 05/12. No está en la tabla de arriba a
propósito: **no corresponde a ninguna de las siete zonas de la config**, y por eso el juego corre ahí como zona
`Pruebas` (ningún `PlaceId` de `ZoneConfig` coincide con el suyo).

```
Nombre:                   a confirmar — ver la pregunta abierta de abajo
PlaceId:                  124089919373231
Tipo de mapa:             place de desarrollo y pruebas
Estado de publicación:    publicado (privado o de evaluadores)
Estado de sincronización: commit 1c78982, por sincronización en vivo de Rojo (sello "sin-sellar")
Sistemas habilitados:     los de la zona "Pruebas", con ModoPruebas = true
Dependencias:             ninguna (no hay viaje entre places: todos los PlaceId de la config son 0)
Versión de software:      sin sellar — no es una versión reproducible, es una copia del disco
Contratos visuales:       ninguno colocado todavía (T-010: 0 objetos con contrato)
Estado de pruebas:        auditoría del Workspace corrida sin errores; sin pruebas funcionales
Responsables:             diseño visual: el propietario · software: Codex
Documentación:            docs/tareas-studio.md (T-009, T-010)
```

**Procedencia del PlaceId:** lo informó el propietario desde la salida del auditor (`game.PlaceId`) el 05/12. No lo
verifiqué por mi cuenta y no tengo forma de hacerlo: no puedo abrir el Creator Hub ni el place.

**Pregunta abierta, y es la razón de que el campo "Nombre" esté vacío.** En la cuenta hay **dos** experiencias: la
que se llama "RaidBlox" y una "Experiencia sin título" duplicada. El auditor informa el `PlaceId` del place que
está abierto en Studio, no su nombre, así que **no sé cuál de las dos es `124089919373231`** y no lo voy a suponer:
una asociación inventada acá es exactamente el error que haría que `servePlaceIds` autorice el place equivocado.
Hace falta confirmarlo mirando el nombre de la experiencia en el Creator Hub para ese id.

**Decisión pendiente:** si este place pasa a *ser* una de las zonas de la config (la candidata natural es
`CiudadPrincipal`) o si queda como place de desarrollo aparte y las zonas se crean nuevas. De eso depende si su
`PlaceId` va a `ZoneConfig` o solo a `servePlaceIds`. No es una decisión de software.

## Lo que sigue sin auditar

- **Los demás places: no existen.** Las siete zonas de la tabla tienen `PlaceId = 0`, o sea que no hay nada que
  auditar todavía. Cuando se creen, cada uno necesita su propia corrida del auditor: una auditoría de un place no
  dice nada de otro, porque el Workspace es por place.
- **El contenido visual de este place.** T-010 informó **0 objetos con contrato**, lo que significa que no hay nada
  etiquetado. No significa que el mundo esté vacío: puede haber geometría, terreno y modelos sin etiquetas, y el
  auditor no los ve porque solo mira lo que tiene un contrato. Ver el alcance real de esa prueba en
  [tareas-studio.md](tareas-studio.md).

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

1. Verificar: `./tools/verificar.sh` tiene que terminar en `RESULTADO: APROBADO`
2. Etiquetar el commit: `git tag -a v1.2.3 -m "..."` y `git push --tags`.
3. Sincronizar y publicar **todos** los places desde ese tag, uno por uno.
4. Anotar el tag en la descripción de cada place y actualizar este registro.

Por qué importa el "todos": los places comparten el DataStore de perfiles. Un place con software viejo leyendo un
perfil escrito por el nuevo es la receta del bug irreproducible. Hay una red puesta —`DataManager` expulsa al
jugador si sus datos son de una versión más nueva que la que el servidor conoce— pero una red es para cuando algo
sale mal, no un plan.

Y la consecuencia directa: **si una tanda sube la versión del esquema de datos, hay que republicar todos los
places de esa tanda.** La migración de facciones del 19/12 subió el esquema a **v6**
([plan-migracion-neutral.md](plan-migracion-neutral.md)): la próxima publicación tiene que incluir todos los places
juntos.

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

## Templos del Mago Elemental (pendientes)

Ningún place tiene templos. Los ocho (`TEMPLE_FIRE` … `TEMPLE_POISON`) están
en `ElementalTempleConfig` como `PendingPlacement`. Al crear el place de cada
ciudad con templo: anotar acá el place, poner su `PlaceId` y `ZoneId` en el
registro del templo, `Enabled = true`, y colocar el altar. Matriz en
`docs/mago-elemental.md` §4.
