# Plan de las tres correcciones de gameplay pendientes

Las tres salieron de la primera sesión de pruebas en Studio (05/12) y están
**verificadas en el código**, no deducidas de un log.

> **Estado: las tres implementadas el 06/12**, con las dos reglas estáticas que
> las acompañan (8 y 9). El documento se deja como estaba porque el
> razonamiento sigue valiendo y porque conviene poder leer después por qué se
> decidió cada cosa. Lo que cambió en el camino está anotado abajo, en
> «[Lo que cambió al implementarlo](#lo-que-cambió-al-implementarlo)»: entre
> otras cosas, una de las pruebas que este plan prometía resultó ser una
> tautología, y lo digo acá porque el plan la prometió.
>
> Falta la validación funcional en Studio, que es **T-014**.

---

## Resumen y orden recomendado

| # | Corrección | Síntoma hoy | Tamaño | Riesgo | Cuándo |
| --- | --- | --- | --- | --- | --- |
| 1 | Cambista: cotizaciones reales | el cliente no recibe el precio calculado | chico (~10 líneas) | bajo | junto con la 3 |
| 2 | MemoryStore de mazmorras | ninguno **todavía** | mínimo (2 líneas) | muy bajo | **antes** de publicar cualquier Place de mazmorra |
| 3 | Autodiagnóstico de NPC | un aviso que no sirve para decidir | chico (~15 líneas) | bajo | junto con la 1 |

El orden que recomiendo es **2 → (1 y 3 juntas)**, por dos razones concretas.

La 2 va primera no por urgencia sino por secuencia: hoy es inalcanzable, y
deja de serlo el día que una mazmorra tenga un PlaceId real. Si se publica
primero y se corrige después, en el medio hay una ventana en la que una prueba
desde Studio escribe en el espacio de nombres de producción. Cuesta dos
líneas; no vale la pena dejarla para después de lo que la vuelve peligrosa.

La 1 y la 3 van juntas porque tocan el mismo subsistema (NPC) y por lo tanto
comparten la prueba en Studio: hacerlas en la misma tanda cuesta una ronda de
verificación en vez de dos. No hay dependencia técnica entre ellas.

---

## 1. Cambista: registrar las cotizaciones reales

### Qué está roto, exactamente

Los tres servicios del arquetipo `Prestamista` (`Cambiar10`, `Cambiar100`,
`Cambiar1000`) declaran `Cotiza = true` con `Accion = "CambiarHonor"`. La
acción **sí** está registrada (`NpcManager.luau:574`) y funciona: valida el
honor, entrega el oro y lo descuenta. Lo que no existe es la **cotización**,
así que en `NpcManager.luau:635` el `cotizar` queda nil, `datos.Costos` sale
sin esos tres servicios y el cliente no recibe el precio calculado. Es lo que
el autodiagnóstico avisa con sus tres entradas en `SinRegistrar`.

Hay un obstáculo de diseño que no es evidente y que determina el arreglo:
`RegistrarCotizacion` recibe `(Player) -> number`. Los tres servicios
comparten una sola acción, así que **una cotización por nombre de acción no
puede devolver tres precios distintos**. El precio depende del `Lote` de cada
servicio (10, 100, 1000), que vive en el servicio y no en el jugador.

### El riesgo que importa no es el visible

Las tres descripciones dicen "Recibís 5 / 50 / 500 de oro" escritas a mano, y
el oro verdadero sale de `NpcArquetiposConfig.Cambio.OroPorHonor`, que hoy
vale `0.5`. Los números **coinciden**: `floor(10 × 0.5) = 5`. O sea que hoy no
se ve nada raro. El día que alguien toque esa constante, las tres
descripciones mienten y nada lo detecta, porque no hay una sola prueba que
compare el texto con la fórmula. Un jugador al que el NPC le promete 5 de oro
y le da 3 no reporta "la constante cambió": reporta que el juego le robó.

### El arreglo

Verificado con el verificador de tipos: Luau acepta guardar una función de un
parámetro donde se espera una de dos, así que **las cinco cotizaciones que ya
existen no hay que tocarlas.** Eso vuelve el cambio chico:

1. Ensanchar el tipo del registro de cotizaciones a `(Player, Servicio) -> number`
   y pasar el servicio en la llamada (`cotizar(player, s)`, línea 636).
2. Registrar la cotización de `CambiarHonor` devolviendo
   `math.floor((servicio.Lote or 0) * NpcArquetiposConfig.Cambio.OroPorHonor)`,
   que es **la misma expresión** que ya usa la acción. Conviene extraerla a una
   función y que la usen las dos, para que no puedan divergir.
3. Las descripciones a mano: hay dos caminos y es una decisión tuya.
   - **Sacarles el número** y dejar que la cotización sea la única fuente. Sin
     duplicación posible, pero el jugador lee "Cambiás 10 de honor" y el monto
     aparece en el costo que muestra la interfaz.
   - **Generarlas** desde la misma constante al cargar el módulo. El texto
     sigue completo y tampoco puede divergir, a costa de que la descripción
     deje de ser un literal legible en la config.

### Qué lo demuestra

Una prueba pura de que la cotización y la acción devuelven el mismo número
para los tres lotes, con dos valores distintos de `OroPorHonor` — eso es lo
que hoy no existe y lo que haría imposible la divergencia.

Y una **regla estática nueva**: todo servicio con `Cotiza = true` tiene una
cotización registrada para su acción. Es la regla que habría encontrado esto
sin necesidad de abrir Studio. La propongo como parte del arreglo, no aparte:
una corrección sin su guardia es una corrección que vuelve.

### Alcance y dependencias

Toca `NpcManager.luau` y `NpcArquetiposConfig.luau`. No depende de las otras
dos ni de T-012 ni de T-013. Requiere una prueba en Studio de que el precio
llega al cliente, que conviene compartir con la corrección 3.

---

## 2. MemoryStore de mazmorras: separar Studio de producción por nombre

### Qué está roto

`MazmorraManager.luau:837` y `:913` usan
`MemoryStoreService:GetHashMap(CFG.NombreMemoria)` sin sufijo, cuando todos
los demás almacenes del proyecto llevan `_Studio` en Studio. Lo verifiqué uno
por uno: perfiles, subastas, hermandades, parcelas, asedios, códigos de uso,
config del mundo y baneos están todos aislados. Este es la única excepción.

Hoy no se puede alcanzar desde Studio, porque `MazmorraManager.luau:812` hace
`local esLocal = def.PlaceId == 0 or RunService:IsStudio()` y el camino local
nunca escribe. Es decir: **la protección está en el comportamiento, no en el
nombre.**

### Por qué igual hay que corregirlo

Porque la condición que protege es justo la que alguien va a querer sacar. El
día que haya que probar servidores reservados desde Studio —que es una prueba
razonable y que en algún momento se va a hacer— ese `or RunService:IsStudio()`
es lo primero que se toca, y en ese momento Studio empieza a escribir en el
espacio de nombres de producción sin que nada avise. Una protección que se
rompe al hacer exactamente la prueba para la que hay que romperla no es una
protección: es una coincidencia.

### El arreglo

Agregar el sufijo en el nombre, igual que el resto del proyecto, en los dos
lugares. En producción el nombre no cambia, así que **el impacto en datos
reales es nulo**; en Studio pasa a apuntar a un espacio propio. Dos líneas.

### Qué lo demuestra

Una **regla estática** que exija que todo nombre de DataStore y de MemoryStore
sea consciente de Studio. Esta es la que más valor tiene de las dos que
propongo, porque convierte en permanente la auditoría que hice a mano: hoy
sé que hay una sola excepción, pero nada impide que mañana haya otra, y
revisar treinta y ocho archivos a mano no es algo que vaya a pasar seguido.

### Alcance y dependencias

Toca `MazmorraManager.luau` y nada más. **Tiene una dependencia de orden con
la etapa de Places**: debe entrar antes de que cualquier mazmorra tenga un
PlaceId real. T-013 (saber a qué experiencia corresponde el PlaceId
`124089919373231`) es lo que empieza a destrabar esa etapa, así que el momento
natural es antes de esa tanda.

---

## 3. Autodiagnóstico de NPC: separar ausencia intencional de falla real

### Qué está roto

`Autodiagnostico.luau:86` espera la etiqueta `NpcArquetipo` y avisa cuando
cuenta cero, con el texto "¿arrancó el sistema que los crea? ¿está el mapa
cargado?". Pero `NpcManager.adoptar()` pone `NpcServicio`, `EstacionCrafteo` y
las etiquetas del arquetipo, y **nunca pone `NpcArquetipo`**: esa etiqueta es
un contrato de **lectura**, para encontrar los NPC que el diseñador coloca a
mano. Los NPC que crea la plaza de prueba se adoptan directo, sin pasar por
ahí.

Entonces en modo de pruebas la cuenta es siempre cero y el aviso aparece
siempre, preguntando algo que ya sabemos que no es el problema: el sistema
arrancó y los NPC existen.

### Por qué importa aunque no rompa nada

Porque el chequeo no puede distinguir *"el diseñador no colocó ninguno"*, que
es lo esperado hoy, de *"la adopción falló"*, que sería una falla real. Un
aviso que aparece siempre enseña a ignorarlo, y el día que signifique algo ya
nadie lo mira. Es peor que no tenerlo, porque ocupa el lugar de un chequeo que
sí serviría.

### El arreglo

Contar lo que el sistema realmente sabe, y separar las dos cosas:

1. Exponer en `NpcManager` un conteo de NPC registrados (hoy no hay un
   accesor; es una función de lectura, sin efectos).
2. Informar los dos números por separado: cuántos objetos etiquetados a mano
   hay y cuántos NPC quedaron registrados.
3. **Avisar solo cuando hay objetos etiquetados que no llegaron a registrarse**,
   que es la falla real. Cero colocados a mano pasa a ser información, no una
   advertencia.

### Qué lo demuestra

Una prueba pura de las tres combinaciones: cero etiquetados y NPC registrados
(informa, no avisa), etiquetados que se registraron (callado), y etiquetados
que no se registraron (avisa). Hoy el chequeo no tiene ninguna prueba.

### Alcance y dependencias

Toca `Autodiagnostico.luau` y agrega un accesor de lectura en
`NpcManager.luau`. Sin dependencias técnicas. Conviene junto con la 1 para
compartir la prueba en Studio del área de NPC.

---

## Las dos reglas estáticas que propongo con ellas

No son un extra: son la diferencia entre corregir tres errores y cerrar tres
clases de error.

| Regla | Qué exigiría | Qué habría atajado |
| --- | --- | --- |
| Cotizaciones completas | todo servicio con `Cotiza = true` tiene cotización registrada para su acción | las tres entradas del Cambista, sin abrir Studio |
| Almacenes conscientes de Studio | todo `GetDataStore` / `GetHashMap` / `GetSortedMap` usa un nombre que depende de `IsStudio()` | el MemoryStore de mazmorras, y cualquier futuro |

Las dos son del mismo tipo que la regla 7 (identificadores documentados), que
se escribió el 05/12 y encontró dos errores el mismo día: una zona inventada
en una tabla de contrato y un agujero de cobertura en su propio lector de
configs. Ese es el rendimiento esperable de una regla bien elegida.

---

## Lo que cambió al implementarlo

Cuatro cosas que el plan no previó, anotadas porque las tres correcciones ya
están hechas y conviene que se sepa qué salió distinto.

**La prueba del Cambista que este plan prometía es una tautología.** El plan
decía que una prueba comparara la descripción con la fórmula, y que eso "habría
encontrado el bug original". Lo implementé, lo muté bajando la tasa de 0.5 a
0.3, y **la prueba no falló**: como las descripciones ahora se generan desde la
misma constante, los dos valores salen de la misma expresión. Lo que arregló el
bug no fue una prueba sino la estructura. La prueba quedó, con su alcance
corregido en el comentario: atrapa a quien vuelva a escribir una descripción a
mano con el número equivocado, que es el único camino que queda para mentir. La
que sí tiene dientes es la de las cinco tasas, porque compara contra valores
calculados a mano; verificado mutando `math.floor` a `math.ceil`.

**Los ids de los servicios casi dejan de ser buscables.** Al armar los tres
servicios con una función escribí `Id = `Cambiar{lote}``, y la regla 7 se quejó:
`Cambiar10` ya no existía como texto en el repo. Tenía razón y el que estaba mal
era yo. Esos ids viajan por la red, son la clave de `Costos` y aparecen en los
logs: un id que ningún archivo escribe es un id que no se puede buscar cuando
algo falla. Quedaron escritos y lo que no se repite es la fórmula, que era la
duplicación peligrosa.

**El Cambista no muestra la cotización, y conviene saberlo.** En el cliente la
`Etiqueta` tiene prioridad sobre el precio cotizado (`NpcUI.client.luau:184`),
así que el botón sigue diciendo "10 honor" —lo que el jugador paga— y el oro que
va a recibir lo lee en la descripción, que ahora sale de la constante. De los
ocho servicios que cotizan, los tres del Cambista son los únicos que combinan
`Cotiza` con `Etiqueta`. Si querés que el botón muestre las dos cosas
("10 honor → 5 oro") es un cambio de una línea, pero es texto de interfaz y no
lo toco sin que lo pidas.

**Las tres combinaciones del autodiagnóstico no se pueden probar acá.** El plan
pedía una prueba pura. El autodiagnóstico vive en `ServerScriptService` y el
arnés solo carga `ReplicatedStorage`; hacerlo cargable obligaría a inlinear unos
cuarenta módulos de servidor. Y aunque se hiciera, la prueba ejercitaría tres
`if` sobre dos enteros, mientras que el riesgo real es si `NpcId` es el marcador
correcto y qué devuelve `GetTagged` en un mapa de verdad: ninguna de esas dos se
puede ver fuera de Roblox. Las tres combinaciones quedaron como criterios de
**T-014** en [tareas-studio.md](tareas-studio.md), que es donde se pueden
verificar de verdad.

## Lo que este plan no decide

Tres cosas quedan a tu criterio y las dejo explícitas para que no se cuelen
como decisión mía:

- ~~Si las descripciones del Cambista pierden el número o se generan.~~ Se
  generan, y mantienen el oro visible.
- ~~Si las dos reglas estáticas entran con sus correcciones o después.~~
  Entraron con ellas (reglas 8 y 9).
- ~~Si la corrección 2 entra ya o se agenda con la etapa de Places.~~ Entró ya.
- Si el botón del Cambista muestra el oro además del honor (ver arriba).
