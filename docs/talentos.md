# Talentos

Puntos que afinan tus habilidades. Los atienden dos NPC: el **Entrenador de Clase** (NPC-028) abre el árbol y
sube talentos, y el **Borrador de Recuerdos** (NPC-004) te devuelve todos los puntos. Reglas puras en
`Configs/TalentosConfig.luau`, servidor en `Systems/TalentoManager.luau`, ventana en `TalentosUI`.

## Qué hace un talento

**Modifica una habilidad concreta**, no tus estadísticas: menos recarga, menos costo, más potencia, más alcance,
más radio. Fue una decisión, y vale explicar por qué: las pasivas de porcentaje (+% de daño, +% de vida) hacen
que un personaje con el árbol lleno le pegue mucho más fuerte a uno nuevo, y eso rompe el PvP y obliga a
rebalancear todo. Un talento que le quita dos segundos de recarga a *tu* Bola de Fuego se siente al jugar sin
inflar los números.

"Potencia" vale igual para el daño y para la cura: una rama del Healer sube lo que cura `Sanar` con el mismo
campo con el que el Mago sube lo que pega `BolaFuego`.

| Modificador | Qué toca |
|---|---|
| `Recarga` | Segundos de recarga de esa habilidad |
| `Costo` | Maná o stamina que gasta |
| `Danio` | Daño **y** cura (lo que la ventana llama "potencia") |
| `Rango` | Studs hasta el objetivo |
| `Radio` | Radio del área, para las que son de área |

Son **multiplicadores**: el servidor los aplica tal cual al usar la habilidad. Nunca bajan de 0,25 — una recarga
de 0 sería una habilidad sin límite y un alcance de 0 la volvería inusable.

## Los puntos

- **1 por nivel desde el nivel 10.** Antes de eso no hay nada que elegir: a esa altura ya conocés tu clase. Al
  nivel máximo (60) son **51 puntos**.
- **El árbol tiene capacidad para 64**, así que no se puede tener todo. Eso es el punto: si entrara entero, no
  habría nada que decidir y el Borrador de Recuerdos no tendría oficio. Hay una prueba que falla si alguna clase
  queda con un árbol que entra completo.
- **Subir no se deshace de a uno.** O seguís para adelante, o reseteás todo con el Borrador.

## El árbol

Cada clase tiene **9 talentos** en tres niveles de profundidad, hasta **4 rangos** cada uno. Lo profundo cuesta
más por rango y pide puntos ya gastados, que es lo que hace que una decisión temprana valga algo:

| Profundidad | Cuesta por rango | Pide gastados |
|---|---|---|
| 1 | 1 punto | 0 |
| 2 | 2 puntos | 10 |
| 3 | 3 puntos | 25 |

En las siete clases de cuatro habilidades, los talentos de profundidad 1 son uno por habilidad, y los profundos
suelen combinar dos modificadores. El **Chatarrero** tiene 30 habilidades en cuatro barras, así
que sus talentos usan `Habilidad = "*"` y valen para todas. El **Asesino** también tiene 30, pero conserva sus nueve
talentos de antes, reapuntados a las habilidades nuevas con el mismo id (el progreso no se pierde); ningún talento
acorta las recargas exactas de las Categorías III y IV ([asesino.md](asesino.md#4-los-nueve-talentos-reapuntados)).

Las descripciones no están escritas a mano: `TalentosConfig.TextoTalento` las arma desde el mismo campo del que
sale el efecto, así que un talento no puede decir una cosa y hacer otra.

## Olvidar los talentos (NPC-004)

El **Borrador de Recuerdos** devuelve todos los puntos. El primero es **gratis** y después cada uno cuesta el
**doble** del anterior: 3.000, 6.000, 12.000… hasta un tope de 192.000. Es el mismo criterio que el deshacer del
NPC de [Cosméticos](cosmeticos.md): arrepentirse una vez es parte del juego, hacerlo todo el tiempo no.

El reseteo exige estar **al lado del Borrador**: es su oficio, no algo que se haga desde cualquier lado. El panel
se puede abrir desde los dos NPC, pero si lo abrió el Entrenador, el servidor rechaza el pedido de olvidar.

Se cobra **primero** y después se borra: si el cobro falla, nada cambió.

## Cómo se conecta con el combate

`CombatManager` **no sabe de talentos**. `TalentoManager` le registra un gancho (`CombatManager.SetTalentos`) y
el combate pregunta cuando hace falta, igual que con los consumibles. Así ninguno de los dos módulos requiere al
otro y no hay `require` cruzado.

El modificador se aplica en un solo lugar por cosa:

| Dónde | Qué aplica |
|---|---|
| `ejecutar` | el costo y la recarga, y el radio del área |
| `rangoDe` | el alcance, que lo usan todas las validaciones de distancia |
| `aplicarEfecto` | la potencia, sobre daño, cura, daño periódico y cura periódica |

Los NPC no tienen talentos: el gancho solo se consulta cuando el combatiente es un jugador.

## Dónde se guarda

| Clave del perfil | Qué guarda |
|---|---|
| `Talentos = { [id] = rangos }` | lo que tiene puesto |
| `TalentosResets` | cuántas veces reseteó (es lo que encarece el próximo) |

Las dos son opcionales y están en la sección sincronizada `Talentos`, así que la ventana las ve al instante.

## Seguridad

- El cliente manda solo el id del talento. **Toda** la validación es del servidor, y vive en el config como
  funciones puras: que el talento sea de tu clase, que no pase el tope de rangos, que la profundidad esté abierta
  y que los puntos alcancen.
- `MotivoNoSubir` devuelve el **motivo** y no un booleano: es lo que permite decirle al jugador qué le falta en
  lugar de un "no se puede" seco.
- La ventana calcula lo mismo con el mismo módulo, solo para mostrar. Si alguna vez difieren, manda el servidor.

## Pruebas

`python3 tests/run.py` (ver `tests/talentos.spec.luau`) cubre: que todas las clases tengan árbol y que cada
talento apunte a una habilidad que existe; que los puntos arranquen en el nivel 10 y sumen uno por nivel; que el
árbol **no** entre completo al nivel máximo; que subir valide clase, tope, profundidad y puntos; que los
modificadores multipliquen, solo toquen su habilidad y tengan piso; que el reseteo se duplique con tope; y que el
texto de un talento coincida con su efecto.

Lo que falta probar en Studio: que la recarga, el costo, el alcance y el radio cambien de verdad al usar la
habilidad, y que el panel se refresque al subir de nivel.
