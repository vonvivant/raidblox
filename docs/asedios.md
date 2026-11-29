# Castillos de hermandad y asedios

Tres castillos en el mundo, cada uno de **una hermandad a la vez**. Los atiende el **Estratega de Asedio**
(NPC-039). Reglas puras en `Configs/AsedioConfig.luau`, servidor en `Systems/Guerra/AsedioManager.luau`, ventana
en `AsediosUI`.

Estado: **la propiedad, la declaración con horario y la renta están hechas; la pelea del asedio (el núcleo con
vida y la captura) todavía no.** Por eso el NPC-039 figura como *Parcial* en la [matriz](npcs-matriz.md).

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

Una **renta diaria al banco de la hermandad**, el estandarte de la hermandad en el castillo y el título *Señor
del Castillo* para sus miembros.

A propósito **no da poder de combate**. Un castillo lo gana la hermandad más organizada; si además pegara más
fuerte, nadie se lo podría sacar nunca y el sistema se cerraría sobre el primero que llegó. Es la misma razón por
la que los [cosméticos](cosmeticos.md) no tienen estadísticas.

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

## Cuando termina la ventana

Hoy, si la ventana pasa, el asedio se cierra y empieza a correr la espera de 24 h. El cierre lo dispara el
primero que toca el castillo: alguien que abre el panel, o el repaso que corre cada 60 segundos en cada
servidor. No hay un proceso global que recorra los castillos, igual que con los vencimientos de las
[subastas](economia.md).

**Lo que falta** es el medio: el núcleo con vida, que solo los atacantes puedan romperlo durante la ventana, y
que al caer cambie el dueño. `AsedioManager` ya expone `AsedioEnCurso(id)` y `DuenoDe(id)` justamente para que
esa parte se enganche sin tocar nada de lo que ya está.

## Seguridad

- El cliente manda solo el id del castillo. El permiso de hermandad, la cantidad de miembros, el oro, las esperas
  y que el castillo esté libre los verifica el servidor, y dos veces: antes de cobrar y dentro del `UpdateAsync`.
- Declarar tiene candado por jugador (`enCurso`), así dos clics seguidos no cobran dos veces.
- La ventana muestra los botones que tienen sentido, pero no decide nada: si se equivoca, el servidor rechaza.
  Pide **dos clics** para declarar, porque son 25.000 de oro y una guerra.

## Pruebas

`python3 tests/run.py` (ver `tests/asedios.spec.luau`) cubre: que los castillos estén en zonas que existen y no
se repitan; que la renta de un día no pague el asedio; que el aviso exista y en Studio sea más corto; la ventana
(antes no, durante sí, después no); que declarar pida hermandad grande, oro y castillo libre; las dos esperas; y
que el permiso con el que se declara sea uno de los permisos de hermandad de verdad.

Lo que falta probar en Studio: el DataStore andando, la renta cayendo en el banco de la hermandad y el anuncio
global.
