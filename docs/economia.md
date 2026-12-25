# Economía: inventario, profesiones, subastas y comercio

Todas las operaciones que mueven ítems u oro las decide el servidor y son **todo o nada**: o se aplican completas o
no se aplican. Las que tocan un solo servidor son síncronas (sin pausas entre validar y aplicar). Las que cruzan
servidores (subastas) usan `UpdateAsync` como árbitro y el buzón de ProfileStore para entregar.

## Módulos

| Módulo | Lado | Responsabilidad |
| --- | --- | --- |
| `DataManager` (sección de ranuras) | Servidor | Mover, combinar, dividir, quitar y agregar instancias; profesiones |
| `InventarioManager` | Servidor | Remotes de inventario, pociones, destruir, kit inicial |
| `CraftingManager` | Servidor | Estaciones, recetas, transacción atómica, Masterpiece |
| `RecoleccionManager` | Servidor | Nodos, herramienta requerida, minijuego validado |
| `AuctionManager` | Servidor | Casa de Subastas entre servidores |
| `TradeManager` | Servidor | Comercio directo 1v1 |
| `EstadoCliente` | Cliente | Espejo único de los datos del jugador para todas las interfaces |
| `UIKit` / `ItemInfo` | Cliente | Piezas de interfaz y descripción de ítems |
| `InventarioUI`, `CrafteoUI`, `SubastaUI`, `ComercioUI` | Cliente | Interfaces |

## Inventario

| Acción | Remote | Regla |
| --- | --- | --- |
| Mover / combinar / intercambiar | `MoverItem(desde, hacia)` | Destino vacío → mueve. Mismo ítem apilable sin metadatos → combina hasta el máximo. Otro caso → intercambia |
| Dividir | `DividirPila(desde, cantidad)` | Necesita una ranura libre |
| Usar | `UsarItem(ranura)` | Pociones: 35% de vida o maná, cooldown compartido de 10 s; se consume solo si tuvo efecto |
| Destruir | `DestruirItem(ranura)` | El cliente pide una segunda confirmación |
| Equipar / desequipar | `EquiparItem(uid)` / `DesequiparItem(slot)` | Recalcula las estadísticas de combate al instante |

**Controles de la mochila**

| | PC | Móvil | Consola |
| --- | --- | --- | --- |
| Abrir | I | Botón "Mochila" | Select |
| Mover | Arrastrar y soltar | Menú → "Mover…" → tocar destino | Menú (A) → "Mover…" → destino |
| Equipar | Arrastrar al slot o menú | Menú → "Equipar" | Menú → "Equipar" |
| Ver detalles | Pasar el mouse | Tocar | Seleccionar |

Los equipos y herramientas llevan sus metadatos en `Meta` (multiplicador, efectos, pasiva, Masterpiece). Los slots
de equipo son 18 desde el 25/12 (`RanurasEquipo`): **armadura** (casco, pechera, pantalón, cinturón, botas y guantes,
suma defensa física), **joyería** (4 anillos, 2 aros, collar y 2 brazaletes, suma defensa mágica), arma, secundaria y
**Herramienta** (pico, hoz o caña, sin stats de combate). Los perfiles viejos pasan Accesorio 1 y 2 a Anillo 1 y 2
(migración v6 → v7). Ver [Gemas y joyería](gemas-joyeria.md).

**Usos que tardan.** Un pergamino o un libro de stencils registra su uso con `InventarioManager.RegistrarUso`, y
esos usos **ceden el hilo** (el rezo de un pergamino dura segundos). Por eso el consumo va por `Uid` y no por
ranura: durante la pausa el jugador puede mover el ítem con `MoverItem`, y mirar solo "¿hay algo en la ranura?" se
comía lo que hubiera quedado ahí — poner Madera en la ranura del pergamino durante el rezo daba el buff gratis y
gastaba la Madera. Además el `Uid` queda tomado mientras el uso está en vuelo, así que dos `UsarItem` seguidos no
aplican el efecto dos veces con un solo ítem. Si al terminar el `Uid` ya no está (lo destruyó, lo vendió), no se
consume nada: el ítem se fue por otro lado. Las pociones y los consumibles con efecto no pasan por esto porque
`BuffManager.Usar` y `RecuperarJugador` no ceden el hilo.

## Profesiones

| Profesión | Tipo | Estación / herramienta | Produce |
| --- | --- | --- | --- |
| Minería | Recolección | Pico | Mineral de hierro y de plata |
| Herboristería | Recolección | Hoz | Hierba sanadora, flor lunar, lino |
| Pesca | Recolección | Caña | Carpa, trucha, anguila, salmón plateado, pez lunar |
| Herrería | Producción | Yunque | Lingotes, pico, hoz, espada, casco, anillo |
| Alquimia | Producción | Mesa de Alquimia | Pociones de vida y maná |
| Sastrería | Producción | Telar | Tela de lino, túnica, capa de seda |
| Cocina | Producción | Fogón | Comidas con mejoras de 20 minutos |

Niveles 1–50, XP para subir `50 × nivel^1.4`. Cada jugador nuevo recibe pico, hoz y caña (kit inicial); al apretar la
E en un nodo el servidor equipa sola la que haga falta. El Maestro de Pesca igual vende cañas por 30 de oro, para
reemplazar la que se pierda o romperse.

Las hierbas de cocina y la flor lunar también se pueden plantar en la [huerta de tu parcela](parcelas.md).

### Pesca (NPC-035) y cocina (NPC-034)

Las orillas son nodos como las vetas, con tag `NodoRecoleccion` y atributo `Nodo`, pero piden **caña** equipada y
tienen **botín variable**: el campo `Botin` de la definición lista capturas con un `Peso` (cuanto más alto, más
seguido sale) y un `NivelMinimo` opcional de profesión. La Orilla del Río (nivel 1) da carpa, trucha, anguila desde
nivel 3 y alguna bota vieja; el Lago Profundo (nivel 5) da salmón plateado y, desde nivel 12, el pez lunar. El nivel
de profesión también suma cantidad, igual que en minería.

El **Chef** atiende en un **fogón** (`EstacionCrafteo` con `Estacion = "Fogon"`; la fogata de tu
[parcela](parcelas.md) también lo es) y vende lo que no se pesca: sal,
hierbas de cocina y agua de manantial. Sus cinco recetas convierten pescado en **comidas** de 20 minutos:

| Comida | Nivel | Efecto |
| --- | --- | --- |
| Pescado Asado | 1 | +8% de defensa |
| Sopa de Pescado | 3 | +10% de defensa y 2% de vida cada 5 s |
| Brocheta de Especias | 6 | +12% de ataque |
| Guiso del Pescador | 10 | +8% de ataque, +8% de poder y 2% de vida cada 5 s |
| Tarta Lunar | 16 | +15% de poder y 4% del maná cada 5 s |

"Comida" es una **categoría nueva** de [consumibles](consumibles.md): hay una comida activa a la vez y conviven con
elixires, tónicos, infusiones y filos. El Maestro de Pesca paga un 20% más que el Comerciante por los materiales
(ahí se venden los peces) y su servicio "¿Dónde pican hoy?" dice qué orillas hay cerca y qué nivel piden.

### Crafteo

```mermaid
sequenceDiagram
    autonumber
    actor J as Jugador
    participant C as CrafteoUI
    participant S as CraftingManager
    participant D as DataManager

    J->>S: activa la estación (ProximityPrompt)
    S-->>C: CrafteoAbrir(estación)
    C->>S: CraftearIniciar(recetaId)
    S->>S: ¿receta? ¿estación del tipo a ≤ 12 studs?<br/>¿nivel de profesión?
    S->>D: HasItem de TODOS los materiales
    alt falta algo
        S-->>C: Fail (y aviso)
    else tiene todo
        S->>D: RemoveItem de todos (síncrono)
        S-->>C: Ok(Fin) y barra de progreso
        Note over S: task.delay(Tiempo)
        alt se alejó de la estación
            S->>D: devolver materiales
        else sigue cerca
            S->>S: tirada Masterpiece (5% + 1%/nivel extra, máx 25%)
            S->>D: AddItem (o buzón si no entra)
            S->>D: AddXpProfesion
        end
    end
```

**Masterpiece:** los equipos salen con `Meta.Mult = 1.1` (+10% de atributos) y `Masterpiece = true` (estrella y borde
dorado en la mochila); el resto de los productos da una unidad extra. Hay una ráfaga de partículas doradas en la estación.

### Recolección y minijuego

```mermaid
sequenceDiagram
    autonumber
    actor J as Jugador
    participant C as CrafteoUI
    participant S as RecoleccionManager

    J->>S: activa el nodo
    S->>S: ¿cerca? ¿no agotado? ¿nivel?
    S->>S: si la herramienta correcta está en la mochila, la equipa sola
    S->>S: sortea la zona verde con su reloj
    S-->>C: MinijuegoRecoleccion(token, inicio, zona, fin)
    Note over C: la barra se llena (2.2 s)
    J->>C: golpe (E, A, clic o botón)
    C->>S: RecoleccionGolpe(token, hora que veía el cliente)
    S->>S: ¿la hora del cliente es creíble (entre 0.2 s en el futuro y 0.6 s atrás)?
    S->>S: ¿esa hora cae dentro de la zona? (sin hora: hora del servidor ± 0.15 s)
    S->>S: revalida cercanía, nodo y herramienta equipada
    alt acierta
        S->>S: recursos + bonus por nivel, XP, nodo agotado hasta reaparecer
    else falla o vence
        S-->>C: aviso, el nodo sigue disponible
    end
```

**Un solo slot de herramienta, tres profesiones.** Pedirle al jugador que entre al inventario a cambiar de pico a hoz
en cada nodo era fricción pura y, peor, se leía como un bug: apretabas la E y no pasaba nada entendible. Ahora el
servidor **equipa sola** la herramienta que el nodo pide, si está en la mochila, y avisa cuál equipó. Si no la tiene,
el aviso dice qué le falta y dónde consiguirla. De eso se desprenden dos reglas que las pruebas vigilan:

- El **kit inicial** (`ProfesionesConfig.KitInicial`: pico, hoz y caña) trae una herramienta de cada tipo que pida
  algún nodo de nivel 1, y solo una de cada tipo.
- Las piezas del kit que falten **se reponen al entrar** aunque el kit ya se haya entregado. Así, si el kit crece (le
  faltaba la caña y las orillas quedaban inrecolectables para todo jugador nuevo) o el jugador vendió su pico, nadie
  queda sin forma de recolectar. Reponer una herramienta de 8 de oro vale menos que ese callejón sin salida.

**La barra vive arriba del centro de la pantalla** (y = 0,42), no abajo. La pila de avisos arranca en y = 0,6, crece
hacia abajo y se dibuja por encima de todo (`DisplayOrder` 900): en su lugar anterior (0,68), el cartel
"+Mineral de Hierro x3" del golpe anterior **tapaba la barra** del intento siguiente durante sus 4 segundos. Con la
barra escondida no hay forma de acertar la zona verde, así que recolectar seguido dejaba de pagar sin ningún motivo
visible. Al mover una ventana del HUD conviene mirar esa franja.

**Ningún rechazo es mudo.** Cada motivo por el que un golpe acertado puede no pagar (el nodo se agotó mientras corría
la barra, el jugador se alejó, se quedó sin herramienta) manda su propio aviso. Un golpe que no paga y no explica nada
se lee como un juego roto, y así se reportó este sistema. Además, un intento vencido no bloquea los siguientes: si uno
quedaba colgado, el jugador no podía recolectar nunca más en esa sesión y el cartel seguía ofreciendo la E. El golpe
que llega antes de que la barra arranque (la misma apretada de E que abrió el cartel, o tecleo nervioso) no gasta el
intento. El arranque del servidor imprime `[Recoleccion] N de M nodos listos para recolectar`.

## Casa de Subastas

Compartida por todos los servidores de la experiencia.

La búsqueda filtra por **nombre, rareza, categoría** (Materiales, Consumibles, Equipo, Herramientas,
Cosméticos) y **precio máximo**; los filtros se aplican en el servidor. Se abre desde el tablón o hablando con el
Subastador ([NPCs](npcs.md)).

La casa es **una sola para todos los bandos** (`GameConfig.Subastas.PorBando = false`). Separarla por bando se
pensó y se descartó: los Neutrales son pocos y se habrían quedado sin mercado real.

| Almacenamiento | Clave | Uso |
| --- | --- | --- |
| DataStore (fuente de verdad) | `L_<id>` | Publicación: ítem, precio, tipo, puja, vendedor, estado, vencimiento, reembolsos |
| DataStore | `V_<userId>` | Ids del vendedor: activas (límite de 5) o con entregas pendientes |
| DataStore | `C_<userId>` | Compras y pujas con algo sin confirmar en el buzón (ítem ganado o puja superada) |
| MemoryStore SortedMap | `<id>` | Índice de búsqueda ordenado por precio; vence junto con la publicación |

| Regla | Valor |
| --- | --- |
| Depósito al publicar (se quema) | 5% del precio, mínimo 1 |
| Impuesto al vender (se quema) | 10% del precio |
| Publicaciones simultáneas | 5 (15 con el pase de la Fase 6) |
| Duración | 48 h (30 min en Studio) |
| Paso mínimo de una puja | 5% de la puja actual, nunca menos de 5 de oro |
| Extensión al pujar sobre el final | 5 min, hasta 12 veces (una hora de alargue) |

En la pestaña **Vender**, cada objeto de la mochila tiene su propia casilla de precio (precio total de la pila), con
el depósito y lo que recibirías si se vende. "Publicar" publica esa fila; **"Publicar todo"** publica una tras otra
todas las filas con precio válido, y se frena si se llega al límite de publicaciones o falta oro para un depósito.
Arriba, un botón alterna entre **precio fijo** y **subasta por pujas** para toda la pestaña.

En la pestaña **Buscar**, una publicación por pujas muestra la oferta más alta, quién va ganando y cuánto falta
para que cierre; el botón ofrece directamente el mínimo. Si alguien pujó mientras tanto, el servidor rechaza ese
monto y la lista se recarga: el número del botón es una comodidad, no una promesa.

### Publicaciones por puja

Al publicar se elige **precio fijo** (el de siempre: el primero que paga se lo lleva) o **subasta por pujas**,
donde el precio escrito es el inicial. Las reglas puras están en `Configs/SubastaConfig.luau`, así que la ventana
muestra exactamente lo que el servidor va a validar.

- **El oro se cobra al pujar.** Si solo se reservara, la misma moneda podría pujar en diez subastas a la vez. Al
  quedar superada, la puja vuelve por el buzón.
- **El reembolso del superado vive en la publicación** (lista `Reembolsos`, con el número de puja). Se paga con el
  id fijo `subasta:<id>:puja:<n>`, así que un reintento nunca paga dos veces y lo reintenta cualquier servidor que
  toque la publicación — igual que las entregas pendientes. Pagado, la entrada **se marca, no se borra**: la marca
  es la prueba de que esa puja llegó a la publicación, y la reconciliación la necesita (ver abajo). Se va sola
  cuando se borra la publicación.
- **El diario distingue una puja de una compra.** Una compra a precio fijo deja la publicación "Vendida"; una puja
  que entra la deja **"Activa"**. Sin esa distinción, un diario de puja que sobrevivía a una desconexión se leía
  como una compra que no se concretó: se devolvía el oro de una puja que seguía siendo la más alta, el jugador
  ganaba el ítem gratis y el vendedor cobraba un neto que nadie había pagado. Ahora la reconciliación acepta dos
  pruebas de que el oro llegó a destino — la puja sigue siendo la más alta, o ya la superaron y el reembolso está
  anotado — y solo devuelve si no encuentra ninguna.
- **Paso mínimo:** hay que superar la puja actual por el 5%, y nunca por menos de 5 de oro. Sin piso, una subasta
  de un millón se ganaría por una moneda de diferencia.
- **Pujar sobre el final corre el cierre** 5 minutos, hasta 12 veces: no se gana apareciendo un segundo antes,
  y tampoco se puede estirar una subasta para siempre.
- **No se puja en la propia subasta**, ni se vuelve a pujar si ya tenés la oferta más alta.
- **Una subasta con pujas no se puede retirar.** Si se pudiera, el vendedor miraría la oferta y la cancelaría
  cuando no le gusta. La condición se revisa dentro del `UpdateAsync`: si alguien puja mientras se cancela, la
  cancelación no entra.
- **Al vencer** gana el que ofreció más: el ítem va para él y el neto para el vendedor. No hace falta que esté
  conectado, porque su oro ya está cobrado; el cierre lo dispara el primero que toca la publicación (el vendedor
  al entrar, el ganador al entrar, o cualquiera que intente pujar o comprar después de la hora).
- Sin pujas, vence como siempre: el ítem vuelve al vendedor y el depósito no se devuelve.

El depósito se cobra sobre el **precio inicial**, que es lo único que se conoce al publicar. El impuesto del 10%
se calcula sobre la **puja ganadora**.

Las mismas reglas las usan los **remates de parcelas** ([parcelas](parcelas.md)): `ParcelaManager` mira su remate
a través de `SubastaConfig`, así que el paso mínimo, los montos válidos y la extensión del cierre existen una
sola vez en el código.

### Estados de una publicación

```mermaid
stateDiagram-v2
    [*] --> Activa: publicar por Uid<br/>(ítem retenido + depósito)
    Activa --> Activa: pujar<br/>cobra el oro, devuelve al superado,<br/>puede correr el cierre
    Activa --> Vendida: comprar (precio fijo) o<br/>vencer con pujas (gana la más alta)
    Activa --> Cancelada: el vendedor cancela<br/>(solo si no hay pujas)
    Activa --> Expirada: vence sin ofertas (se procesa al entrar<br/>o al abrir "Mis publicaciones")
    Vendida --> [*]
    Cancelada --> [*]
    Expirada --> [*]: el ítem vuelve por el buzón
```

Cada transición se hace con `UpdateAsync` sobre `L_<id>`: el cambio solo se escribe si el estado actual lo permite, y
lleva un token único para que el servidor sepa si **su** llamada fue la que ganó (incluso si el `UpdateAsync` se
reintentó y un intento anterior ya se había escrito).

Publicar sigue este orden, pensado para que ninguna caída pierda ni duplique nada:

1. Se reserva el id en `V_<vendedor>` con `UpdateAsync` (el límite de 5 se comprueba ahí, de forma atómica).
2. Se busca el ítem por su **Uid** y se retienen el ítem y el depósito, sin pausas en el medio.
3. Se guarda el perfil (`SaveNowAsync`). Si falla, se devuelve todo.
4. Se crea `L_<id>` con `UpdateAsync` + token. Si no se sabe si se escribió, se verifica en segundo plano antes de
   devolver nada.
5. Se indexa en el MemoryStore.

Comprar y pujar también retienen el oro y guardan el perfil **antes** de la transición.

### Entregas pendientes

Al vender, cancelar o vencer, la publicación queda marcada con `PendienteItem` y/o `PendienteOro`. Cada marca se borra
recién cuando el buzón confirmó la entrega. Los mensajes usan ids fijos (`subasta:<id>:item`, `subasta:<id>:oro`), así
que reintentar nunca entrega dos veces. Si algo falla o el servidor se apaga, la entrega se reintenta cuando el
vendedor o el comprador vuelven a entrar, o al abrir "Mis publicaciones". La búsqueda lee hasta 1000 publicaciones
(5 páginas de 200) y las lecturas de `L_`, `V_` y `C_` no usan la caché del DataStore.

### Diario de operaciones (datos v5)

Guardar el perfil antes de escribir en la subasta no alcanza si el perfil no recuerda **qué** salió. Por eso, en el
mismo bloque sin pausas en que se retienen el ítem y el depósito (publicar) o el oro (comprar), se anota la operación
en `DatosJugador.Pendientes` (`Subastas[id]` o `Compras[id]`, con la hora). Ese diario se guarda junto con el resto.

- Si la operación se confirma, la entrada se borra.
- Si se sabe que no se hizo, se devuelve todo (directo al perfil, o por el buzón con id fijo) y se borra.
- Si no se sabe (el DataStore no respondió), **no se devuelve nada**: al volver a entrar, o 95 s después, se
  reconcilia contra `L_<id>`. Si la publicación existe, el ítem está ahí; si la compra figura a tu nombre, el ítem
  llega por `C_`; si no, se devuelve. Antes de 90 s no se da nada por perdido, porque la operación podría seguir en
  vuelo en otro servidor.

Las transiciones devuelven **tres** resultados: ganó, perdió o desconocido. Solo "perdió" permite devolver oro. Los ids
de los mensajes de subasta se recuerdan 30 días (`MensajesSubasta`), así un reintento tardío nunca entrega dos veces, y
`SaveNowAsync` solo confirma un guardado que incluye el último cambio (contador `SecuenciaGuardado`).

### Compra simultánea (dos jugadores, dos servidores)

```mermaid
sequenceDiagram
    autonumber
    participant A as Servidor A (comprador 1)
    participant DS as DataStore L_id
    participant B as Servidor B (comprador 2)
    participant MB as Buzones

    A->>A: SpendGold(precio) (retenido)
    B->>B: SpendGold(precio) (retenido)
    A->>DS: UpdateAsync: ¿Activa? → Vendida + token A
    B->>DS: UpdateAsync: ¿Activa? → ya está Vendida → abortar
    DS-->>A: token A ✔ (ganó)
    DS-->>B: sin cambios ✘
    B->>B: AddGold(precio) (devolución)
    A->>DS: agrega id a C_comprador1
    A->>MB: ítem al comprador 1 (id fijo)
    A->>DS: borra PendienteItem
    A->>MB: 90% del precio al vendedor (id fijo)
    A->>DS: borra PendienteOro
    A->>A: quitar del índice, de V_vendedor y de C_comprador1
```

El ítem comprado, el pago al vendedor y los ítems cancelados o vencidos viajan por el **buzón** (módulo `Buzon`:
ProfileStore `MessageAsync` con reintentos y el mismo Id en todos ellos). Llegan aunque el destinatario esté
desconectado o en otro servidor, y `DataManager` descarta los Ids ya procesados. Botín, crafteo y comercio usan el
mismo módulo, y el cierre del servidor espera hasta 25 s a que terminen los envíos en curso.

## Comercio 1v1

```mermaid
stateDiagram-v2
    [*] --> Invitado: A solicita (≤ 15 studs)
    Invitado --> [*]: B rechaza o vence (20 s)
    Invitado --> Editando: B acepta
    Editando --> Editando: cualquier cambio de oferta<br/>(quita todos los bloqueos)
    Editando --> UnoBloqueado: uno bloquea
    UnoBloqueado --> Editando: alguien cambia su oferta
    UnoBloqueado --> Espera: el otro bloquea
    Espera --> Confirmable: pasan 3 s
    Confirmable --> Ejecutado: ambos confirman<br/>(revalidación + intercambio síncrono)
    Editando --> Cancelado: se alejan > 15 studs,<br/>cancelan o se desconectan
    UnoBloqueado --> Cancelado
    Espera --> Cancelado
    Confirmable --> Cancelado
    Ejecutado --> [*]
    Cancelado --> [*]
```

- **Nada sale del inventario hasta el final.** Al confirmar ambos se vuelve a validar todo (que los ítems y el oro
  sigan ahí y que haya espacio) y el intercambio se ejecuta sin pausas.
- Cada ítem ofrecido se guarda como "foto" (ítem, cantidad, rareza y metadatos). Si el inventario o el oro de alguien
  cambia y su oferta ya no coincide (por ejemplo, usó parte de una pila), el ítem sale de la oferta, el oro se ajusta y
  se quitan los bloqueos de ambos. Nadie puede confirmar viendo algo distinto de lo que se entrega.
- Hasta 8 ítems y oro por lado. Para empezar, activá "Comerciar" (tecla T o Y en el gamepad) sobre otro jugador.
- Cada comercio queda registrado en la consola del servidor (quién dio qué).

## Munición del Arquero

Decisión del propietario del 08/12 (Arquero, hito C): el **Comerciante de
Excedentes** (`ComercianteExcedentes`, #17) vende la munición común, por su
flujo `IVendor` de siempre (`NpcManager.comprar`):

| Ítem | Precio | `PrecioVenta` (lo que paga un NPC) |
| --- | ---: | ---: |
| `Flecha` | 2 de oro | 1 |
| `Virote` | 3 de oro | 1 |

Son valores iniciales de balance (en `NpcArquetiposConfig`). La compra es la
de cualquier NPC: de 1 a 99 por pedido, verifica el oro, entrega todo o nada
(con la mochila llena no cobra) y cobra sin ceder el hilo, así que dos clics
seguidos no se pisan; si el cobro fallara, saca lo entregado. Comprar y
revender no da ganancia, ni con el bonus de venta de raza (prueba en
`tests/arquero-economia.spec.luau`).

Cada disparo confirmado gasta munición (docs/arquero.md §5.2). La munición
cobrada que no se usa (un disparo que no sale, las flechas no disparadas de
una ráfaga, una zona que no se crea) vuelve una sola vez por disparo: al
inventario o, si no hay lugar o el perfil ya se cerró, al **buzón** con un id
fijo (`arquero:municion:<id>`), así un reintento no la duplica (hito G).
Fabricarla en
la Herrería queda para más adelante, después de revisar su efecto en la
economía.

## Probar en Studio

Al darle Play se crean, cerca del spawn:

- **Estaciones** (70, −40): Yunque, Mesa de Alquimia, Telar y Fogón.
- **Nodos de recolección** (100, −60): vetas de hierro y plata, hierbas, flor lunar, lino y, al oeste, dos orillas
  de río y un lago profundo (placas de agua).
- **Casa de Subastas** (40, −30).

Pasos:

1. Abrí la mochila (I): tenés pico, hoz y caña. No hace falta equipar nada a mano.
2. Andá a las vetas y recolectá: golpeá en la zona verde. Pasá a las hierbas y a la orilla sin tocar el inventario; el
   aviso "Equipaste …" confirma el cambio de herramienta.
3. En el Yunque fundí lingotes y fabricá; en la Mesa de Alquimia, pociones. Usá una poción desde la mochila.
4. Publicá algo en la Casa de Subastas y cancelalo desde "Mis publicaciones": vuelve por el buzón.
5. Con 2 jugadores (*Test > Clients and Servers*), comerciá: ofrecé, bloqueá, esperá 3 s y confirmá. Alejate durante
   el comercio para ver la cancelación.

La Casa de Subastas necesita *Enable Studio Access to API Services* (DataStore y MemoryStore). Para probar una compra
real hacen falta dos cuentas, porque no se puede comprar la publicación propia.
