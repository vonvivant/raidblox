# Descanso, contratos diarios y reputación

Grupo E de los 39 NPC: Tabernero (025), Tablón de Anuncios (026) y Emisario de Facción (027). Números en
`Configs/ProgresionSocialConfig.luau`; servidor en `Systems/ProgresionSocialManager.luau` (y las diarias en
`MisionManager`).

**Sin probar en Studio.** Pasa el chequeo de tipos, el lint y las pruebas de datos.

## Descanso (NPC-025 Tabernero)

El Tabernero alquila una habitación por 50 de oro: suma 2.000 de **saldo de descanso** (tope 12.000). Mientras
haya saldo, toda la experiencia que gana el jugador rinde un **50% más**, y el extra se descuenta del saldo. No es
experiencia infinita: lo que se gana de más es exactamente lo que se compró. No se puede descansar en combate.

El saldo vive en `DatosJugador.Descanso` y se aplica en un gancho de `DataManager.AddExperience`
(`DataManager.SetBonusXp`), así que vale para cualquier fuente de experiencia: enemigos, misiones, mazmorras.

## Rumores (NPC-025)

Por 10 de oro, el Tabernero dice si hay un jefe de mundo vivo en el servidor y en qué coordenadas
(`RaidBloxManager.JefeActivo()`). Si no hay ninguno, lo dice.

## Contratos (NPC-026 Tablón de Anuncios)

Los contratos se toman en **dos lugares que son el mismo oficio**: el tablón de misiones de la plaza (un NPC de
misiones, como el Capitán o el Herrero) y el **NPC-026** de los 39 arquetipos, que tiene el servicio "Ver los
contratos". Tomar y entregar valen junto a cualquiera de los dos (`cercaDeNpc` acepta el arquetipo equivalente),
así no hay dos tablones con reglas distintas.

Hay tres clases de contrato, con **cupos separados**: tomar el semanal no gasta un contrato del día.

### Diarios — 3 por día, de 6

| Contrato | Objetivo | Nivel |
|---|---|---|
| Manada de lobos | 8 lobos | 1 |
| Mineral de hierro | 10 minerales | 1 |
| Hierbas sanadoras | 8 hierbas | 1 |
| Entrenamiento diario | 10 muñecos | 1 |
| Bandidos del camino | 6 bandidos | 3 |
| Escaramuza (guerra) | 3 rivales | 5 |

El día cambia a las **19:00 UTC** (16:00 en Argentina). El mismo contrato no se puede tomar dos veces el mismo
día; el juego avisa cuántas horas faltan. **Rinden el doble** que una misión normal del mismo tamaño.

### Semanales — 2 por semana, de 3

| Contrato | Objetivo | Nivel |
|---|---|---|
| Caza mayor | 25 lobos y 15 bandidos | 5 |
| Abastecimiento | 40 minerales y 30 hierbas | 3 |
| Ofensiva (guerra) | 15 rivales | 8 |

La semana corta los **lunes** a la misma hora que las diarias. Rinden **seis veces** lo que una misión normal, que
es más que un diario: si no, nadie los tomaría. Un contrato **no puede ser diario y semanal a la vez** (hay una
prueba que lo verifica): el cupo que gasta y el reinicio que lo libera serían dos distintos.

### De guerra (PvP)

Llevan `Pvp = true` y su objetivo es del tipo **`Rival`**: se cumple derrotando jugadores del **bando rival**.

- **Piden bando.** Un Violeta no tiene rivales, así que no podría completarlo nunca: el servidor no lo deja
  tomarlo en lugar de dejarlo trabado.
- **Tres frenos para que no se arreglen entre dos cuentas:** la víctima tiene que **haber peleado** (haberle
  hecho daño a quien la derrotó en los últimos 30 s), la misma víctima no vuelve a contar hasta que pasan
  **10 minutos**, y cada contrato cuenta como máximo **10 rivales por día** (`ProgresionSocialConfig.Pvp`). Los
  dos últimos se guardan en el perfil, así que reconectarse no los reinicia. Lo mismo vale para la **reputación**
  por derrotar rivales: una cuenta que se deja matar quieta no paga nada. El costo asumido es que una víctima que
  no llega a acertar ningún golpe tampoco paga.
- El conteo no mira el combate por su cuenta: `ProgresionSocialManager` ya tiene el gancho de muertes y la
  comprobación de rivalidad, así que le avisa al Tablón por un registro (`RegistrarRivalDerrotado`). Un sistema
  no toca al otro, y no hay `require` cruzado.

### Dónde se guarda

| Clave del perfil | Qué guarda |
|---|---|
| `Diarias = { Dia, Tomadas }` | contratos diarios tomados hoy |
| `Semanales = { Semana, Tomadas }` | contratos semanales tomados esta semana |
| `PvpHoy = { Dia, Cuenta, Ultima }` | cuánto contó cada contrato de guerra hoy y cuándo contó cada víctima |

Las tres listas se reinician solas al cambiar el día o la semana: no hay nada que limpiar. El multiplicador de
recompensa lo calcula `ProgresionSocialConfig.FactorContrato`, que usan el servidor para pagar y la ventana para
mostrar, así que lo que se ve es lo que se cobra.

## Reputación de facción (NPC-027 Emisario)

Cada bando tiene su propia reputación (`DatosJugador.Reputacion`). Los jugadores Violeta no ganan reputación: hay
que elegir Rojo o Azul en el panel Personaje.

| Cómo se gana | Puntos |
|---|---|
| Ganar una partida de la Guerra de Arquitectos | 150 |
| Perderla (habiendo aportado) | 50 |
| Derrotar a un jugador del bando rival | 10 |

Hay un **tope de 1.500 por día** (`ReputacionHoy`) para que no se farmee sin límite, y un máximo de 50.000.

| Rango | Desde |
|---|---|
| Neutral | 0 |
| Amistoso | 1.000 |
| Honorable | 5.000 |
| Reverenciado | 15.000 |
| Exaltado | 35.000 |

El Emisario (uno Rojo y uno Azul) cambia **puntos de honor** por títulos y materiales, con reputación mínima:

| Recompensa | Rango | Honor |
|---|---|---|
| Título "Soldado" | Amistoso | 200 |
| Título "Veterano" | Honorable | 800 |
| Título "Campeón del Bando" | Reverenciado | 2.500 |
| Núcleo de Obsidiana | Honorable | 400 |
| Diamante de Guerra | Reverenciado | 900 |

La ventana (`EmisarioUI`) muestra tu rango, cuánto falta para el siguiente y qué podés canjear. El servidor
valida cercanía al NPC (`NpcManager.Cerca`), reputación y honor en cada compra, y entrega antes de cobrar sin
ceder el hilo.

## Lo que falta de este grupo

- **NPC-028 Entrenador de Clase:** pendiente, y necesita una decisión. Hoy las habilidades vienen con la clase y
  no hay puntos que gastar. Las dos opciones son que el entrenador venda habilidades extra por oro (acotado) o
  armar un sistema de talentos con puntos por nivel (mucho más grande, y también lo necesita el NPC-004 Borrador
  de Recuerdos).
- Contratos de **hermandad** (los de PvP y semanales ya están); monturas y equipo exclusivo por reputación;
  experiencia de descanso que se acumule sola con el tiempo desconectado.
