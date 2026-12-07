# Auditoría funcional antes de implementar el Asesino

> **Superada el 07/12 por [asesino.md](asesino.md)**, cuando llegó el documento
> maestro con las 30 habilidades. Esta auditoría es la que se hizo sin él, y se
> conserva porque explica de dónde salió cada decisión. Dos cosas que dice acá
> ya no valen: la recomendación de conservar las cuatro habilidades viejas
> (decidiste lo contrario) y la de ids descriptivos (decidiste que sí, con
> `Numero`). La matriz, el estado y las decisiones vigentes están en
> asesino.md.

Pedida por el punto 3 del prompt maestro: clasificar cada habilidad antes de
escribir código, y separar la implementación real de la existencia de datos.

> **Falta el insumo principal.** El prompt dice que «el documento adjunto define
> la identidad, las 30 habilidades y las mecánicas requeridas», pero lo único que
> llegó fue la adaptación. Busqué el catálogo en los documentos del proyecto y no
> está. **Sin la lista de las 30 habilidades no se puede hacer la matriz**, que es
> lo que el punto 3 pide y lo que condiciona los hitos 2 a 6.
>
> Lo que sí se puede hacer sin él, y es lo que hay acá: el inventario de lo que
> el motor compartido ya sabe hacer —las columnas de la matriz—, el plan de
> migración de las cuatro habilidades actuales, la comprobación de colisión de
> ids, y la generalización de barras del punto 2, que ya está implementada.

---

## 1. El dato que más ahorra trabajo: el Chatarrero es el precedente

El proyecto **ya tiene una clase de 30 habilidades funcionando**. El Chatarrero
es la novena clase y trae, ya escrito y en producción:

| Lo que el prompt pide para el Asesino | Dónde ya existe |
| --- | --- |
| 30 habilidades en archivo propio | `ChatarreroConfig.Habilidades` |
| Recurso distinto del maná | `Recurso = "Stamina"`, `ColorRecurso` en `ClassConfig` |
| Cuatro barras de cuatro botones | `Barras = 4` + `Habilidad.Categoria` |
| Calidades (común a legendaria) | `HabilidadTipos.Calidades` |
| Manager propio con mecánicas propias | `ChatarreroManager` + `CombatManager.RegistrarEspecial` |
| Persistencia de las equipadas | `datos.Barras` + `DataManager.Barras` |

**La conclusión práctica: el Asesino de 30 habilidades no necesita un motor
nuevo.** Necesita un `AsesinoConfig`, un `AsesinoManager` para lo que no se
pueda expresar con efectos, y la generalización de los pocos lugares que
estaban atados al Chatarrero por nombre. Eso último ya está hecho (sección 5).

## 2. Lo que el motor ya sabe hacer (las columnas de la matriz)

Diecisiete tipos de efecto, todos aplicados por `CombatManager` del lado del
servidor:

`Danio` · `Cura` · `CuraTiempo` · `DanioTiempo` · `Aturdir` · `Provocar` ·
`Aura` · `Invisible` · `Empujar` · `Interrumpir` · `Recurso` · `Escudo` ·
`IgnorarArmadura` · `Reduccion` · `Silenciar` · `PerderAgro` · `Inmovilizar`

Y la habilidad tiene además estos campos, que resuelven mucho sin tocar el
motor: `Objetivo` (cinco formas, incluidas áreas con `Centro` y `Radio`),
`Cono` (áreas frontales), `EfectosPropios` (lo que se aplica a quien lanza),
`ObjetivoOpcional`, `TiempoCasteo`, `Calidad`, `Categoria`.

Dos campos merecen atención porque cambian la clasificación de muchas
habilidades:

- **`Especial`** es un gancho para mecánicas propias
  (`CombatManager.RegistrarEspecial`, con `Puede` y `Hacer`). Está vivo: el
  Chatarrero lo usa para su trampa y su yunque. Una habilidad que necesite
  lógica propia **no requiere extender el motor**: requiere un especial
  registrado, que es trabajo acotado y testeable.
- **`Pendiente`** marca una habilidad cuyo efecto real todavía no existe y que
  hoy usa uno parecido. Es la convención del proyecto para no mentir sobre lo
  que está implementado, y es exactamente la distinción que pide el punto 3.

Esto significa que, cuando llegue el catálogo, la mayoría de las 30 va a caer
en «ya soportada» o «especial registrado», y la discusión real va a ser sobre
las cuatro o cinco mecánicas nuevas de la sección 4.

## 3. Continuidad del sigilo: el riesgo que el punto 4 señala, confirmado

El sigilo **existe y es autoritativo**, pero vive entero dentro de una sola
habilidad:

- `Sombras` es su único portador: `Efectos = { { Tipo = "Invisible", Duracion = 6 } }`.
- El servidor manda: `CombatManager.EsInvisible`, y `EnemyManager` ignora al
  invisible al elegir objetivo (dos lugares).
- Atacar revela (`CombatManager`, en el camino del daño).
- Hay señal `InvisibilidadIniciada` para que otros sistemas reaccionen.

**Entonces el riesgo es real y concreto:** si el catálogo nuevo reemplaza las
cuatro habilidades y ninguna de las 30 lleva `Tipo = "Invisible"`, el Asesino
**pierde el sigilo** —su mecánica de identidad— sin que falle ninguna prueba,
porque hoy no hay ninguna que lo exija. Propongo cerrarlo con una regla o
prueba que exija que la clase Asesino tenga al menos una habilidad con efecto
`Invisible`; es barato y convierte un descuido silencioso en un error ruidoso.

Lo que el sigilo **no** tiene hoy, y el punto 4 pide: **detección**. Un enemigo
no «nota» a un invisible que se le pega demasiado; simplemente lo ignora
mientras dure. Revelar por proximidad, por un enemigo que detecta, o por daño
recibido, es una extensión del motor, no una mecánica desde cero.

## 4. Lo que no existe y hay que construir

| Mecánica del punto 4 | Estado verificado |
| --- | --- |
| Sigilo autoritativo | **ya existe** (sección 3) |
| Backstab | **ya existe a medias**: `MultiplicadorEspalda` es un campo de la clase y el Asesino lo tiene en 1.5, con crítico seguro por la espalda |
| Venenos | **ya existe a medias**: `DanioTiempo` cubre un veneno; acumular dosis o varios venenos distintos es extensión |
| Movilidad | **parcial**: hay `Empujar` e `Inmovilizar`, no hay desplazamiento propio (dash, salto a la espalda) |
| Puntos de combo | **no existe**. `Recurso` es un recurso con nombre por clase; los combos son un contador aparte, con su propio ciclo de ganar y gastar |
| Dagas | **no existe** como requisito: el catálogo de ítems tiene `Tipo`, pero no hay compuerta de tipo de arma por habilidad |
| Detección y revelación | **extensión** (sección 3) |
| UNLOCK / UNTRAP | **no existe nada**: ver abajo |

### UNLOCK y UNTRAP no tienen sobre qué operar

El punto 4 pide que operen «sobre registros legítimos de cerraduras y trampas,
con validación de instancia, permisos, distancia, concurrencia y estado».
Verificado: **en `MazmorrasConfig` no hay cofres, ni cerraduras, ni trampas**.
La única `Trampa` del proyecto es la que el Chatarrero despliega, que es suya y
no algo que se desarme.

O sea que estas dos habilidades no son «una habilidad»: son **una habilidad más
el registro de objetos del mundo sobre el que actúa**, con su estado, su
concurrencia entre jugadores y su persistencia. Es el trabajo más grande de
todo el pedido y conviene que eso esté claro antes de prometer un hito.

**Y la trampa de diseño que el punto 4 anticipa, confirmada:** como hoy las
mazmorras no tienen puertas cerradas, si los mecanismos obligatorios pasaran a
exigir UNLOCK, las otras ocho clases no podrían terminarlas. La salida es que
las cerraduras sean **atajos o botín extra**, nunca el camino único, salvo que
decidas lo contrario de forma explícita.

## 5. Punto 2: la generalización ya está hecha, y tapaba un bug

El prompt pide generalizar lo que dependía de `ChatarreroConfig`,
«especialmente barras predeterminadas, categorías y persistencia de habilidades
equipadas». Eran cinco lugares, y el verificador de tipos los encontró todos
al mover las tablas:

| Antes | Ahora |
| --- | --- |
| `DataManager:226` → `ChatarreroConfig.BarrasPorDefecto` | `ClassConfig.BarrasPorDefecto(datos.Clase)` |
| `CombatClient:871` y `:948` → el mismo default | una sola función `barrasActuales()` |
| `CombatClient:959` → `ChatarreroConfig.Categorias[b]` | `ClassConfig.Categorias(claseId)[b]` |
| `CombatClient:879` y `:984` → `ChatarreroConfig.Calidades` | `HabilidadTipos.Calidades` |

La regla de las barras por defecto —las primeras cuatro de cada categoría— **se
deriva de la lista de habilidades de la clase**, así que una clase nueva con 30
funciona sin agregar un solo dato.

**Lo que esto arregló no era cosmético.** `CombatManager` no deja lanzar una
habilidad que no esté en las barras del jugador. Con el default saliendo del
Chatarrero, el día que el Asesino tuviera 30 habilidades, un jugador nuevo de
esa clase habría recibido ids del Chatarrero y **no habría podido lanzar nada
propio, ni el ataque básico**. Era un bug latente que este mismo pedido iba a
activar. Hay seis pruebas nuevas que recorren todas las clases; verificado que
fallan si se restaura el comportamiento viejo.

## 6. Punto 1: cómo migrar `Punalada`, `Veneno`, `Sombras` y `Ejecucion`

Hay un acoplamiento que obliga a migrar y no solo a reemplazar: **los nueve
talentos del Asesino referencian las cuatro habilidades por id.**

```
HojaFina -> Punalada     DosisJusta    -> Veneno
PasoSilencioso -> Sombras  GolpeDeGracia -> Ejecucion
```

Si las cuatro desaparecen, el árbol de talentos del Asesino queda apuntando a
habilidades que no existen. Y por otro lado, `datos.Barras` guarda **ids de
habilidad en el perfil**, así que cualquier jugador que haya equipado barras se
queda con ids colgados.

El vehículo existe y está probado: `DataManager` tiene `MIGRACIONES[n]` y
`VersionEsquema`. La migración tiene que hacer tres cosas, en el mismo paso:

1. **Mapear las cuatro viejas a sus equivalentes nuevas** en `datos.Barras`
   (y descartar las que no tengan equivalente, en vez de dejar el id colgado).
2. **Reapuntar los talentos** del Asesino a los ids nuevos, o devolver los
   puntos gastados si una habilidad deja de existir. Devolver puntos es más
   honesto que reapuntar a una habilidad que el jugador no eligió.
3. **Conservar los cooldowns largos** que el perfil tenga anotados por id.

Mi recomendación sobre las cuatro: **que las cuatro sobrevivan con su id**,
como las cuatro primeras del catálogo nuevo. `Punalada`, `Veneno`, `Sombras` y
`Ejecucion` son el ataque básico, el veneno, el sigilo y el remate — las cuatro
cosas que cualquier catálogo de asesino va a tener de todos modos. Conservarlas
hace que los talentos sigan funcionando, que ningún perfil quede colgado, y que
la migración sea agregar 26 en vez de reemplazar 30. Si el catálogo que falta
las contradice, lo vemos contra el documento.

## 7. Punto 1: los ids `ASSASSIN_001` a `ASSASSIN_030`

El prefijo **está libre**: no hay una sola aparición de `ASSASSIN` en el código,
así que el pedido se puede cumplir sin colisiones.

Pero hay dos cosas que conviene que sepas antes de confirmarlo:

- **El Chatarrero, la única otra clase de 30, usa ids descriptivos**:
  `GolpePalanca`, `MarcaSaqueador`, `ExtraccionRapida`, `VarapaloDefensivo`. No
  hay un solo id numerado en el proyecto.
- **`convenciones-nombres.md` lo pide así**: «descriptivo del qué». Y hace dos
  días la regla 7 me hizo corregir ids generados que habían dejado de ser
  buscables, por el mismo motivo: un id aparece en logs, viaja por la red y es
  lo que uno busca en el repo cuando algo falla. `ASSASSIN_017` no dice nada en
  un log de error.

**Mi recomendación:** ids descriptivos (`PunaladaTraicion`, `DanzaSombras`), y
el número del catálogo en el campo `Numero`, que ya existe para eso y que el
Chatarrero ya usa. Así se conserva «la habilidad 17» como concepto sin perder
la legibilidad. Si preferís los numerados, se hace: es tu decisión y no tiene
costo técnico, solo de legibilidad.

## 8. La matriz, lista para llenar

Cuando llegue el catálogo, cada habilidad va a caer en una de estas cinco, con
este criterio:

| Clasificación | Criterio |
| --- | --- |
| **Ya soportada** | se expresa con los 17 efectos y los campos existentes, sin código nuevo |
| **Parcialmente soportada** | se expresa con un efecto parecido y queda con `Pendiente` anotado |
| **Requiere extensión del motor** | necesita un tipo de efecto nuevo en `HabilidadTipos` + su rama en `CombatManager` |
| **Requiere mecánica nueva** | necesita un `Especial` registrado, o un sistema aparte (combos, cerraduras) |
| **Bloqueada por diseño** | choca con una regla compartida (balance de PvP, agro, mazmorras obligatorias) y hay que decidir antes |

Lo que necesito para llenarla es el documento que falta: las 30 con nombre,
efecto, costo, recarga, rango, objetivo y qué hace exactamente.
