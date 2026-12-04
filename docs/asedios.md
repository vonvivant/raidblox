# Castillos de hermandad y asedios

Tres castillos en el mundo, cada uno de **una hermandad a la vez**. Los atiende el **Estratega de Asedio**
(NPC-039). Reglas puras en `Configs/AsedioConfig.luau`, servidor en `Systems/Guerra/AsedioManager.luau`, ventana
en `AsediosUI`.

Están la propiedad, la declaración con horario, el **núcleo** y la captura. Nada de esto se probó en Studio.

## Por qué un DataStore global

Un castillo es de una hermandad **en todos los servidores a la vez**. Es el mismo problema que las
[parcelas](parcelas.md) y la misma solución: la verdad vive en un DataStore global (`Castillos_v1`), una clave
por castillo, y toda transición pasa por `UpdateAsync`, que es lo único que garantiza "o lo gano yo, o lo ganó
otro". En caché quedan 60 segundos de lectura, para no pedir el mismo dato en cada clic.

## Los castillos

| Castillo | Zona | Renta diaria | Vida del núcleo |
|---|---|---|---|
| Fortaleza de Acero | Ciudad Principal | 2.500 | 60.000 |
| Bastión del Pinar | Bosque | 1.800 | 45.000 |
| Atalaya del Risco | Bosque | 1.200 | 30.000 |

## Lo que da tener un castillo

**Acceso exclusivo** hasta el próximo asedio, una **renta diaria al banco de la hermandad**, el estandarte de la
hermandad y el título *Señor del Castillo* para sus miembros.

El exclusivo es lo que hace que valga la pena pelear por uno: dentro del recinto (34 studs del centro) **solo
entran los miembros de la hermandad dueña**; al resto el castillo los deja justo afuera, mirando para donde
venían. Un empujón y no un teleport a la ciudad: menos brusco y no se puede abusar de él para viajar.

El exclusivo **se cae durante la ventana del asedio**: esos 30 minutos entra cualquiera, porque de eso se trata
un asedio. Y un castillo **sin dueño** es de todos.

El recinto se mira dos veces por segundo, lo que alcanza para que no se pueda cruzar corriendo, y solo sobre los
jugadores que están cerca de un castillo de esta zona.

A propósito **no da poder de combate**. Un castillo lo gana la hermandad más organizada; si además pegara más
fuerte, nadie se lo podría sacar nunca y el sistema se cerraría sobre el primero que llegó. Es la misma razón por
la que los [cosméticos](cosmeticos.md) no tienen estadísticas. El exclusivo y la renta son premios que no tocan
el combate.

La renta se paga **una vez por día y por castillo**: el id de la operación lleva el día
(`asedio:<castillo>:<día>`), así que dos servidores que la paguen a la vez pagan una sola. Entra por el mismo
diario de operaciones del banco de hermandad que el resto de los movimientos, así que se ve en su registro.
El día se marca **antes** de depositar: si el depósito falla, se reintenta mañana. Al revés podría pagar dos
veces, y es oro que se crea de la nada.

Hay una prueba que falla si algún castillo rinde en un día más de lo que cuesta declarar un asedio: eso lo
volvería una máquina de hacer oro.

## Declarar un asedio

- Lo declara **el líder o un oficial** (el permiso de hermandad `Rangos`), de una hermandad de **4 miembros o
  más**. Una hermandad de dos no puede quedarse con un castillo.
- Cuesta **25.000 de oro del bolsillo de quien lo declara**, no del banco de la hermandad. Es a propósito: el
  banco es de todos y una guerra la decide quien manda, así que la paga quien la decide.
- Se **cobra primero y después se escribe**, con devolución si la escritura no entra (otro servidor declaró
  primero), igual que en las parcelas.
- **Se agenda con 12 horas de aviso** (3 minutos en Studio, para poder probarlo) y la ventana dura **30 minutos**
  (5 en Studio). El aviso es lo que separa un asedio de un robo: sin él, se tomarían castillos a las cuatro de la
  mañana.
- Al declararse, **se anuncia a todo el servidor**: un asedio es un evento del mundo, no una nota privada entre
  dos hermandades.

Las esperas que impiden que un castillo sea una puerta giratoria:

| Espera | Cuánto |
|---|---|
| Entre dos asedios al mismo castillo | 24 h |
| Después de que una hermandad lo toma | 48 h |
| Asedios declarados a la vez por hermandad | 1 |

`AsedioConfig.MotivoNoDeclarar` devuelve el **motivo** y no un booleano: es lo que permite decirle al jugador que
le faltan miembros, o cuántas horas faltan, en lugar de un "no se puede" seco. La misma función se vuelve a
llamar **dentro del `UpdateAsync`**, porque entre la lectura y la escritura otro servidor pudo declarar.

### El tope de un asedio por hermandad tiene su propia clave

"Una hermandad, un asedio a la vez" **no se puede validar dentro de la clave de un castillo**: ahí no se ven los
otros dos. Se contaba afuera del `UpdateAsync` (y con la caché de 60 s), así que dos oficiales de la misma
hermandad declarando a la vez, o el mismo oficial en dos servidores, sacaban dos o tres asedios simultáneos y
barrían los castillos. Pagaban cada uno, así que no era un agujero de oro, pero rompía lo que hace que un asedio
sea un evento.

Ahora la hermandad tiene su clave propia (`Declarando_<gid>`) y se **reserva primero**: una sola escritura atómica
decide quién declara. Si después el castillo no se puede escribir, la reserva se suelta. La reserva vence sola
cuando termina la ventana del asedio, así que una hermandad que toma un castillo no puede declarar otro hasta que
su asedio se cierre; una prueba verifica que la reserva cubra el aviso previo más la ventana entera.

**Declarar también releé antes de devolver.** Un `UpdateAsync` puede escribir y fallar igual; si se devolviera el
oro sin mirar, el asedio quedaba declarado y gratis. La prueba de que entró es que el asedio del castillo sea el de
esta hermandad con la misma hora de inicio. Y la devolución pasa por el buzón con id fijo si `AddGold` no entra,
porque devolvía `false` en silencio (jugador desconectado o tope de oro) y 25.000 de oro desaparecían.

## La pelea: el núcleo

Cada castillo tiene un **núcleo** en el mundo (hoy, un bloque de neón sobre una base; cuando existan los mapas
reales se reemplaza por el modelo del castillo y lo único que importa es que el núcleo conserve su tag
`NucleoCastillo` y su atributo `Castillo`).

- **Fuera de la ventana el núcleo no se puede tocar.** No es que resista: directamente no es un combatiente, así
  que no se lo puede ni seleccionar.
- **Al abrirse la ventana** se registra como combatiente con la vida del castillo y **solo la hermandad atacante
  puede golpearlo**. Eso lo hace cumplir `CombatManager` con el campo `SoloLoAtaca` del combatiente: un objetivo
  puede poner su propia condición, y las reglas de bando siguen valiendo para todo lo demás. Fue el único cambio
  que hizo falta en el combate.
- **El núcleo no se defiende**: no pega ni esquiva, solo aguanta. Es un objetivo, no un jefe.
- **Si cae, el castillo cambia de dueño** en el momento, se anuncia a todo el servidor y empieza a correr la
  espera de 48 h. La captura se vuelve a validar dentro del `UpdateAsync`: si el núcleo cayó un segundo después
  de que cerró la ventana, no vale. Si esa escritura no entra, el castillo **no** cambia de manos y el repaso
  reabre el núcleo con vida completa en menos de un minuto: se le avisa a la hermandad atacante que lo tire otra
  vez, porque antes creía que había ganado y se quedaba esperando.
- **Si la ventana termina con el núcleo en pie**, lo conserva quien lo tenía, el núcleo se cura y vuelve a ser
  intocable. Empieza a correr la espera de 24 h.
- La renta del día se **libera** al cambiar de dueño (`RentaDia = nil`): la cobra el dueño nuevo, no el que
  acaba de perderlo.

Dos pruebas cuidan que el núcleo tenga sentido: tiene que aguantar **al menos 100 golpes** del golpe base más
fuerte del juego (si cayera en dos golpes, el aviso de 12 h y las esperas no servirían de nada), y tiene que
poder caer dentro de la ventana con **diez atacantes** pegando una vez por segundo (si no, sería invulnerable en
la práctica).

## Quién abre y cierra las ventanas

El repaso corre **cada 60 segundos en cada servidor**, y solo sobre los castillos de su zona (en pruebas, sobre
todos). Abre la ventana a su hora, la cierra cuando pasa, paga la renta y refresca los carteles. No hay un
proceso global que recorra los castillos, igual que con los vencimientos de las [subastas](economia.md): un
castillo rinde y se asedia aunque nadie abra el panel.

## Seguridad

- El cliente manda solo el id del castillo. El permiso de hermandad, la cantidad de miembros, el oro, las esperas
  y que el castillo esté libre los verifica el servidor, y dos veces: antes de cobrar y dentro del `UpdateAsync`.
- Declarar tiene candado por jugador (`enCurso`), así dos clics seguidos no cobran dos veces.
- La ventana muestra los botones que tienen sentido, pero no decide nada: si se equivoca, el servidor rechaza.
  Pide **dos clics** para declarar, porque son 25.000 de oro y una guerra.

## Pruebas

`python3 tests/run.py` (ver `tests/asedios.spec.luau`) cubre: que los castillos estén en zonas que existen y no
se repitan; el acceso exclusivo (sin dueño entra cualquiera, con dueño solo su hermandad, y durante el asedio
todos); que la renta de un día no pague el asedio; que el aviso exista y en Studio sea más corto; la ventana
(antes no, durante sí, después no); que declarar pida hermandad grande, oro y castillo libre; las dos esperas; y
que el permiso con el que se declara sea uno de los permisos de hermandad de verdad.

Lo que falta probar en Studio: el DataStore andando, la renta cayendo en el banco de la hermandad, el anuncio
global, y que el núcleo solo acepte golpes de la hermandad atacante.
