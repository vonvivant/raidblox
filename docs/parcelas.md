# Parcelas

Terrenos que el jugador gana en un remate, mantiene, comparte y fusiona. Los atiende el **Arquitecto de Viviendas**
(NPC-033). Reglas en `Configs/ParcelasConfig.luau`, servidor en `Systems/Economia/ParcelaManager.luau`, ventana
en `ParcelasUI`.

## Por qué no vive en el perfil

Una parcela es de un jugador **en todos los servidores a la vez**. Si el dueño viviera en el perfil, dos
jugadores en dos servidores distintos podrían comprar la misma parcela y los dos tendrían razón. Así que la
verdad está en un **DataStore global** (`Parcelas_v1`), una clave por parcela, y toda operación pasa por
`UpdateAsync`, que es lo único que garantiza "o la gano yo, o la ganó otro". La única clave que no es una parcela
es `Ganados_<userId>`: parcelas ganadas en un remate por alguien que estaba desconectado, que se le anotan en el
perfil cuando entra y se borran ahí mismo.

El perfil guarda igual la lista de parcelas del jugador (`DatosJugador.Parcelas`, sección sincronizada
`Parcelas`), pero solo como copia para el límite y la interfaz. Ante una diferencia, manda el DataStore.

**Orden de las operaciones que cobran:** se cobra primero y después se escribe; si la escritura no entra (otro
servidor ganó la parcela, o el DataStore falla), se devuelve el oro. Al revés sería peor: una parcela marcada
como vendida y sin cobrar quedaría trabada para todos, mientras que un cobro con devolución es un problema de
un jugador y de un segundo.

**Una escritura que falla no siempre es una escritura que no entró.** Un `UpdateAsync` puede escribir y devolver
error igual (un timeout después del commit). Devolver el oro sin más regalaba la cosa: la puja quedaba registrada y
el jugador recuperaba lo pagado, o entraba de inquilino gratis con nivel Socio. Así que antes de devolver se relee
la parcela y se busca la **prueba** de que la operación entró: en una puja, que sea la puja más alta o que el
reembolso ya esté anotado; en el alquiler al barrio, que la fecha pagada haya avanzado; al tomar un alquiler, que el
inquilino sea quien pagó. Solo si no hay prueba se devuelve.

**La devolución no se da por hecha.** `DataManager.AddGold` devuelve `false` si el perfil ya no está activo (el
jugador se fue mientras el `UpdateAsync` gastaba sus reintentos con backoff) o si el monto pasa el tope de oro.
Ignorar ese `false` destruía el oro en silencio, sin buzón y sin un aviso en el log. Toda devolución pasa por
`devolverOro`: intento directo y, si no entra, buzón con id fijo.

**En Studio el store es otro** (`Parcelas_v1_Studio`), igual que los perfiles, las subastas y los castillos. Sin
eso, probar con "Enable Studio Access to API Services" prendido escribía sobre las parcelas **reales**.

## Los barrios

Las parcelas viven en una grilla por barrio, así que se sabe cuáles son vecinas sin consultar nada. El id de
una parcela es `Barrio:Numero` (por ejemplo `CiudadNorte:7`).

| Barrio | Zona | Grilla | Lado | Precio |
| --- | --- | --- | --- | --- |
| Barrio Norte | Ciudad Principal | 3 × 4 | 48 studs | 12.000 |
| La Ribera | Ciudad Principal | 3 × 4 | 48 studs | 7.000 |
| Claro del Bosque | Bosque | 2 × 3 | 64 studs | 4.500 |

Cada servidor arma solo los barrios de su zona (en el servidor de pruebas arma todos, para poder verlos). De
cada parcela se generan el piso, cuatro postes que marcan el límite, un **cartel** que dice si está en remate
(con la puja más alta, quién va ganando y cuánto falta), de quién es y si el alquiler está vencido, y un **cofre
de bóveda**.

## Conseguir una parcela: el remate

Una parcela libre **no se compra directo: se remata**. Con 30 parcelas para todo el juego, la que dos jugadores
quieren tiene que ir al que más la valora, no al que hizo clic primero.

- **La primera puja abre el remate** y es el precio del barrio. Desde ahí el remate dura **6 horas** (10 minutos
  en Studio, para poder verlo cerrar): `ParcelasConfig.Remate`, que es la perilla si en la práctica se siente
  lento.
- **Las reglas de puja son las mismas de la [Casa de Subastas](economia.md)**, literalmente: `ParcelaManager`
  mira el remate a través de `SubastaConfig`, así que el paso mínimo (5% con piso de 5 de oro), los montos
  válidos y la extensión del cierre no están escritos dos veces.
- **El oro se cobra al pujar.** Reservarlo dejaría pujar por cinco parcelas con el oro de una. Al quedar
  superada, la puja vuelve por el buzón.
- **El reembolso del superado se anota en el registro de la parcela** (`Remate.Reembolsos`, con el número de
  puja) y se borra recién cuando el buzón confirmó, con el id fijo `parcela:<id>:puja:<n>`: un reintento nunca
  devuelve dos veces, y lo reintenta cualquier servidor que toque la parcela.
- **Pujar sobre el final corre el cierre**, hasta el tope de extensiones: no se gana apareciendo un segundo antes.
- **Al cerrar gana el que ofreció más**, sin necesidad de estar conectado: su oro ya está cobrado. Si estaba
  desconectado, la parcela queda anotada en `Ganados_<userId>` y se le suma al perfil cuando entra (el dueño de
  verdad es el DataStore; el perfil es la copia).
- **Si el ganador llenó su cupo** entre que pujó y que cerró, la parcela vuelve al mercado y su oro se le
  devuelve: el cupo de 2 es la regla que impide acaparar y el remate no la saltea.
- No se puja teniendo ya la oferta más alta.

El cierre lo dispara el primero que toca la parcela: alguien que abre el panel, el refresco de los carteles cada
45 s, u otra puja. No hay un proceso global que recorra todas las parcelas, igual que con los vencimientos de las
subastas.

## Mantener la parcela

- **La parcela ganada** viene con **7 días de alquiler pagos**. Hasta **2 parcelas** por jugador.
- **Alquiler:** 150 de oro por día. Se puede pagar hasta 30 días adelantados.
- **Vencimiento:** pasado el plazo hay **3 días de gracia** en los que la parcela sigue siendo tuya (podés
  ponerte al día y el alquiler cuenta desde ese momento, no desde el vencimiento), pero los permisos que les
  diste a otros no valen. Pasada la gracia, la parcela **vuelve al mercado** y cualquiera puede abrir un remate.
- **Abandonar:** la suelta en el momento, sin devolución.

## Alquilar tu parcela a otro jugador

El dueño puede **ofrecer su parcela en alquiler** y otro jugador tomarla por unos días. Es distinto del alquiler
que se le paga al barrio: acá el oro va de un jugador a otro.

- **La oferta** la publica el dueño: oro por día (entre 50 y 2.000), cuántos días como máximo (hasta 14) y con
  qué nivel entra el inquilino: **Invitado** (usa lo que esté puesto) o **Socio** (además construye y abre el
  cofre de bóveda). Que Socio pueda construir en tu parcela es la decisión que estás tomando al ofrecerlo.
- **Nunca por más días de los que el dueño tiene pagos al barrio.** Si no, la parcela podría vencer con el
  inquilino adentro y la perderían los dos. Ese tope lo calcula `DiasSubalquilables` y se vuelve a comprobar
  dentro del `UpdateAsync`, por si el dueño perdió días en el medio.
- **Una parcela, un inquilino.** Al tomarla, la oferta se retira. Mientras hay inquilino el dueño no puede
  cambiar la oferta, **abandonar** ni **fusionar**: le cobró por unos días y eso vale hasta que se le termine.
- **Comisión del 10% que se quema.** Es oro entre jugadores, así que el circuito pierde algo, igual que con el
  impuesto de las subastas. Los bonos de VIP o booster no la tocan: nunca multiplican oro entre jugadores.
- **El reembolso de una puja superada lleva la generación del remate en su id**
  (`parcela:{id}:{abierto}:puja:{n}`). Sin ella, `parcela:{id}:puja:1` era el mismo id en todos los remates de esa
  parcela: el primer superado de un segundo remate veía su reembolso descartado como repetido y **perdía la puja
  entera en silencio**. Los reembolsos pendientes son campo del registro de la parcela, no del remate: se siguen
  debiendo cuando el remate termina, y el dueño que abandona la parcela no se los lleva.
- **Una parcela que cambia de manos no hereda nada del dueño anterior**: se limpian lo construido, las fusiones, la
  oferta de alquiler, el inquilino, la foto de las mascotas y el bando. Y al soltarla (abandonada o rematada), las
  vecinas que la tenían de compañera dejan de apuntarle: si no, quedaban fusionadas con la parcela de otro.
- **El permiso del inquilino pisa** cualquier permiso suelto que tuviera de antes, y se cae solo al vencer: no
  hay nada que revocar. Si el dueño deja vencer el alquiler al barrio, el inquilino también pierde el acceso —
  por eso el tope de días.
- **Al dueño le llega el neto** en el momento si está conectado, y por el **buzón** si no, con un id fijo para
  que un reintento no pague dos veces.
- El cartel de la parcela dice "SE ALQUILA" con el precio, o quién la está alquilando y cuántos días le quedan.
- **Avisa antes de caerse.** Al inquilino le llega un aviso cuando le queda menos de **un día** y menos de **una
  hora**, y al vencer se les avisa a los dos. Perder el acceso (y el cofre de bóveda, si era Socio) de un momento a
  otro sin enterarse se sentía como un bug. Los avisos salen del mismo ciclo de 45 s que refresca los carteles del
  barrio y llegan solo a quien esté en ese servidor: renovar el alquiler habilita los avisos otra vez.

## Permisos

El dueño puede dar hasta 12 permisos, por nombre de alguien que esté en el servidor:

| Permiso | Qué puede |
| --- | --- |
| Visita | Entrar y nada más |
| Invitado | Entrar y usar lo que esté puesto |
| Socio | Construir y abrir el cofre de bóveda |

El cofre de la parcela usa el tag `CofreVault` de la [bóveda](vault.md) más un atributo `Parcela` con el id.
`VaultManager` consulta a `ParcelaManager` (gancho `SetPermisoParcela`) antes de abrirlo: si no sos el dueño ni
socio, el cofre no te responde aunque estés al lado.

## El nombre

El dueño puede ponerle nombre a su parcela y sale en el cartel, que se lee a 220 studs. Es texto de un jugador
mostrado a otros, así que pasa por **`TextService:FilterStringAsync`** igual que el nombre de una hermandad o de una
pestaña de bóveda; `ParcelasConfig.NombreValido` solo limita el juego de caracteres y el largo, que no alcanza. El
filtro cede el hilo, por eso corre antes del `UpdateAsync`.

## Fusionar

Dos parcelas **vecinas por un lado** (no en diagonal), del **mismo barrio** y las dos tuyas y al día se pueden
fusionar: comparten nombre y cofre, y el área de construcción pasa a ser la suma. Siguen contando como dos
parcelas para el límite. Si una de las dos escrituras no entra, se deshace la otra, así no queda una fusión a
medias.

## Construir

Reglas en `Configs/ConstruccionConfig.luau`, servidor en `Systems/Economia/ConstruccionManager.luau`, ventana en
`ConstruccionUI`. Lo construido se guarda en el mismo registro de la parcela, con las posiciones **relativas al
centro**, así vale igual en todos los servidores.

Se abre con el Arquitecto ("Construir en mi parcela"): se elige una pieza y aparece una vista fantasma que sigue
al mouse sobre el terreno; **clic** la pone, **R** la gira, **Q** la sube, **E** la baja, **clic derecho**
cancela. En modo sacar, el clic sobre algo puesto lo saca y devuelve **la mitad** de lo que costó.

Hay diez piezas en cuatro grupos: estructura (piso, pared, techo, marco de puerta), muebles (mesa, silla,
fogata, estandarte), huerta (cantero) y mascotas (patio). Hasta **40 piezas por parcela**, con límites propios:
seis canteros y un solo patio.

Tres muebles hacen algo además de estar:

- **Silla:** es un asiento de verdad, el jugador se sienta.
- **Fogata:** es un **fogón** como el del Chef, con su propio cartel: las recetas de [cocina](economia.md) se
  hacen ahí mismo, sin volver a la ciudad. Cocina cualquiera que llegue hasta ella, no solo el dueño.
- **Estandarte:** toma el color del bando del dueño (rojo, azul o blanco para el Neutral). El bando se guarda en la parcela
  junto con la lista de mascotas, por lo mismo: para que se vea igual aunque el dueño no esté.

El servidor revalida todo en cada pieza: que seas dueño o socio, que estés cerca, que la pieza exista, que no te
hayas pasado de los topes, que **entre adentro del terreno** (con dos studs de margen y sin pasar los 24 de
alto) y que **no se pise** con otra ya puesta. Las posiciones se acomodan a una grilla de 2 studs *antes* de
validar, así lo que se valida es exactamente lo que se guarda. Se cobra y después se escribe; si la escritura no
entra, se devuelve el oro.

## Huerta

Un **cantero** se planta con una semilla del inventario (las vende el Arquitecto) y se cosecha cuando está
lista. El cartel del cantero dice cuánto falta.

| Semilla | Da | Tarda | Cosecha |
| --- | --- | --- | --- |
| Hierba sanadora | Hierba Sanadora | 1 h | 3–5 |
| Hierbas de cocina | Hierbas de Cocina | 2 h | 3–6 |
| Lino | Lino | 4 h | 4–7 |
| Flor lunar | Flor Lunar | 6 h | 2–4 |

El tiempo se mide con la hora guardada en la pieza, así que **corre con el servidor apagado** y no se puede
acelerar desde el cliente. Si al cosechar no entra en la mochila, el cantero queda plantado y se puede volver;
si la cosecha se entrega pero el registro no se puede limpiar, se saca lo entregado, para que un cantero no se
coseche dos veces.

Esto conecta la casa con las profesiones: la huerta da ingredientes de [cocina](economia.md) y de alquimia sin
salir a buscarlos.

## Patio de mascotas

Una pieza, única por parcela. Una vez puesta, **las mascotas del dueño se pasean solas adentro**: cada una va
flotando de un punto al azar a otro del patio, con tiempos y pausas distintas, así que no se mueven todas
igual. Nunca salen del borde (hay dos studs de margen) y son solo decoración: no juntan botín ni dan nada.

La lista de mascotas se guarda como una **foto en el registro de la parcela**, no se lee del perfil al
dibujarlas. Por eso el patio se ve igual aunque el dueño no esté en ese servidor, o no esté jugando. La foto se
actualiza sola cuando el dueño está presente (al poner el patio y después cada minuto), y solo se escribe al
DataStore si la lista cambió.

Se muestran hasta cinco, que es todo lo que hay hoy en `MascotasConfig`.

## Lo que falta

El NPC-033 ya figura como **Listo** en la [matriz](npcs-matriz.md): hace todo lo que el diseño le pide. Lo que
queda es contenido, no sistema: **barrios nuevos** cuando existan los mapas reales.

Nada de esto se probó en Studio: las pruebas de `python3 tests/run.py` cubren la grilla, la vecindad, la fusión,
los plazos del alquiler, los permisos, el encaje y la superposición de piezas, los tiempos de la huerta, que las
mascotas no se escapen del patio, que el remate use las mismas reglas que las subastas (incluido que el paso de
puja nunca supere el precio del barrio) y los límites del alquiler entre jugadores (que no se pueda alquilar más
días de los que hay pagos, que la comisión siempre descuente y que Visita no se pueda ofrecer) — no el DataStore
andando.
