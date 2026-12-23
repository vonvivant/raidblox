# Rutas del Navegante

Transporte entre zonas con **horario**, más barato que el portal. Lo atiende el **Navegante** (NPC-022). Reglas
puras en `Configs/NavegacionConfig.luau`, servidor en `Systems/NavegacionManager.luau`, ventana en `RutasUI`.

## Qué lo diferencia del Guardián de Portales

El [Guardián](exploracion.md) te lleva **al instante** y cobra según el nivel de la zona de llegada. El Navegante
cobra **bastante menos**, pero su vehículo **sale cada tanto** y hay que estar en el muelle a esa hora. Es el
canje clásico del transporte: barato con horario, o caro en el momento.

Hay una prueba que falla si algún pasaje cuesta igual o más que el portal **al mismo destino**: si costara lo
mismo, nadie esperaría la salida y el NPC no tendría sentido. Ojo con esto al agregar rutas: el Guardián cobra
por el nivel de la zona de **llegada**, así que volver a la Ciudad Principal es barato y el pasaje de vuelta
tiene que ser más barato todavía.

| Ruta | Vehículo | Sale cada | Pasaje | Portal al mismo destino |
|---|---|---|---|---|
| Ciudad Principal → Bosque Susurrante | Carro | 5 min | 15 | 30 |
| Bosque Susurrante → Ciudad Principal | Carro | 5 min | 15 | 30 |
| Ciudad Principal → Reino de Fuego | Barco | 10 min | 60 | 125 |
| Reino de Fuego → Ciudad Principal | Barco | 10 min | 18 | 30 |

Toda ruta tiene su vuelta, y hay una prueba que lo exige: una ruta sin vuelta deja al jugador tirado en el
destino.

## El horario

Las salidas caen en **múltiplos del intervalo sobre el reloj** (`os.time()`), no sobre el momento en que arrancó
cada servidor. Eso significa que "sale cada 5 minutos" es lo mismo para todos: dos jugadores en dos servidores
distintos ven la misma cuenta regresiva.

- **Se sube en el último minuto** antes de la salida (`VentanaAbordaje`). Fuera de esa ventana el pasaje no se
  vende: si no, se pagaría con diez minutos de anticipación y el jugador se iría a otra parte.
- Hay que estar **en el muelle** (25 studs de la plataforma) para subir, y **seguir ahí** a la hora de la salida.
- **No se embarca en combate**: subirse a un carro sería una forma de escaparse de una pelea perdida.

## Un viaje, paso a paso

1. En la ventana de abordaje, el jugador sube: se le **cobra el pasaje ahí mismo** y queda en la lista.
2. A la hora de la salida, el servidor teleporta a los que siguen en el muelle, con el teleport que ya existe
   (que valida el nivel y maneja la pantalla de carga).
3. Quien se bajó del muelle antes de la salida **pierde el viaje y recupera el pasaje**: no viajó. Lo mismo si el
   teleport falla.

El pasaje **no se guarda en el perfil**, a propósito: se paga al subir y se usa en el mismo minuto, así que no hay
nada que reconciliar si se corta el servidor. Lo peor que puede pasar es perder un pasaje de 15 de oro, y para eso
está la devolución. Es la diferencia con una subasta o una parcela, donde lo que está en juego justifica el
diario en el perfil.

Si el jugador **se desconecta** estando a bordo, el pasaje se olvida y no se devuelve: el oro ya salió de un
perfil que se está guardando, y devolverlo en ese momento sería pelearle al guardado.

## El muelle en el mundo

Cada servidor arma los muelles de **las rutas que salen de su zona** (en pruebas, todas, para poder verlas). Hoy
un muelle es una plataforma, un vehículo y un cartel con el horario; cuando existan los mapas reales se reemplaza
por el muelle de verdad, y lo único que el código necesita es que la plataforma conserve su tag `MuelleRuta` y su
atributo `Ruta`.

El cartel muestra el nombre de la ruta, cuánto falta, el precio y cuántos hay a bordo. Se refresca cada 5
segundos; el reloj de las salidas se mira **cada segundo**, porque una salida es un instante y no un rango.

## Seguridad

- El cliente manda solo el id de la ruta. El nivel del destino, el oro, la ventana de abordaje, la distancia al
  muelle y el combate los verifica el servidor.
- `MotivoNoSubir` devuelve el **motivo** y no un booleano: así la ventana puede decir "sale en 4 min" o "te falta
  nivel 20" en lugar de un "no se puede" seco.
- La cuenta regresiva la dibuja el cliente a partir de la hora de salida que mandó el servidor, así que no hace
  falta preguntar cada segundo. El estado completo se pide cada 10 s, que es cuando pueden cambiar las cosas que
  no son el reloj.

## Pruebas

`python3 tests/run.py` (ver `tests/navegacion.spec.luau`) cubre: que las rutas vayan entre zonas que existen y no
se repitan; que toda ruta tenga vuelta; que **cada pasaje sea más barato que el portal al mismo destino**; que las
salidas caigan en múltiplos del intervalo sobre el reloj; que la ventana de abordaje exista y no sea todo el
intervalo; que subir pida nivel, oro y estar en hora; y que ningún arquetipo de NPC quede esperando un sistema.

Lo que falta probar en Studio: el muelle, el teleport al salir y la devolución al bajarse.
