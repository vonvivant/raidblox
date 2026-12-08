# Consumibles con efecto y mejoras temporales

Las pociones simples de vida y maná siguen como antes (`ItemCatalog.Consumo`). Este sistema agrega los consumibles
con efecto propio y las mejoras temporales que dan los NPC. Módulos: `Configs/ConsumiblesConfig.luau` (datos) y
`Systems/Combate/BuffManager.luau` (servidor). Se usan igual que una poción: desde la mochila.

## Dos clases

| Clase | Ejemplos | Regla |
|---|---|---|
| **Instantáneos** | Poción de Regeneración, Poción de Vitalidad, Antídoto | Hacen su efecto en el momento y comparten la recarga de las pociones (10 s) |
| **Temporales** | Elixires, tónicos, infusiones, comidas, arma afilada | Quedan activos por su duración |

## Reglas de acumulación (temporales)

- **Uno solo activo por categoría.** Tomar otro de la misma categoría lo reemplaza (el juego avisa cuál reemplazó).
- **Categorías distintas se suman**: se puede tener a la vez un elixir, un tónico, una infusión, una comida, el
  pergamino de fortaleza y el arma afilada.
- La reducción de recargas sumada nunca pasa de 30% (`PrisaMaxima`).
- **No se pierden** al morir, cambiar de zona o desconectarse: se guardan en el perfil (`Buffs`) con su hora de
  vencimiento y se vuelven a aplicar al reaparecer con el tiempo que les queda. El tiempo corre aunque el jugador
  esté desconectado.
- El ítem se gasta **solo si el efecto se aplicó** (un Antídoto sin nada que curar no se consume).

## Catálogo

| Ítem | Categoría | Efecto | Lo vende | Receta (Alquimia) |
|---|---|---|---|---|
| Poción de Regeneración | Instantáneo | Cura 4% de la vida cada 2 s por 20 s | Boticario | Nivel 2 |
| Antídoto | Instantáneo | Quita debilitamientos, sangrados y quemaduras | Boticario | Nivel 3 |
| Poción de Vitalidad | Instantáneo | Escudo por 20% de la vida máxima, 60 s | Boticario | Nivel 4 |
| Tónico de Energía | Tónico | +3% de maná o stamina cada 5 s, 5 min | Boticario Espiritual | Nivel 3 |
| Tónico de Enfoque | Tónico | -10% a las recargas, 2 min | Boticario Espiritual | Nivel 5 |
| Elixir de Fuerza | Elixir | +15% de ataque, 10 min | Alquimista | Nivel 5 |
| Elixir de Resistencia | Elixir | +15% de defensa, 10 min | Alquimista | Nivel 5 |
| Elixir de Agilidad | Elixir | -10% a las recargas, 10 min | Alquimista | Nivel 6 |
| Poción Experimental | Elixir | 5 min. 65%: +25% de ataque y poder. 35%: -15% de defensa | Alquimista | Nivel 6 |
| Mezcla Inestable | Elixir | +30% de ataque y -20% de defensa, 5 min | Alquimista | Nivel 8 |
| Té de Manantial | Infusión | +2% de maná o stamina cada 5 s, 15 min | Barista de Tés | Nivel 1 |
| Té de Raíces | Infusión | +10% de defensa, 15 min | Barista de Tés | Nivel 2 |
| Té de Jazmín Lunar | Infusión | -6% a las recargas, 15 min | Barista de Tés | Nivel 4 |
| Pescado Asado | Comida | +8% de defensa, 20 min | — (lo cocinás) | Cocina nivel 1 |
| Sopa de Pescado | Comida | +10% de defensa y 2% de vida cada 5 s, 20 min | — | Cocina nivel 3 |
| Brocheta de Especias | Comida | +12% de ataque, 20 min | — | Cocina nivel 6 |
| Guiso del Pescador | Comida | +8% de ataque, +8% de poder y 2% de vida cada 5 s, 20 min | — | Cocina nivel 10 |
| Tarta Lunar | Comida | +15% de poder y 4% del maná cada 5 s, 20 min | — | Cocina nivel 16 |
| (Afilar el arma) | Filo | +10% de ataque, 10 min | Servicio del Afilador | — |

### Pergaminos (Inscriptor, NPC-005)

Tres pergaminos que se usan desde la mochila, no son pociones y tienen su propia recarga:

| Pergamino | Qué hace | Rezo | Recarga |
| --- | --- | --- | --- |
| Regreso | Te devuelve a la capital de tu bando (a la ciudad, si sos neutral) | 4 s | 5 min |
| Reunión | Te lleva junto al líder de tu grupo, en la misma zona | 6 s | 3 min |
| Fortaleza | +10% de defensa a tu grupo cercano, 10 min | — | 1 min |

Ninguno anda **en combate, en la Guerra, en una arena ni en una mazmorra**. Los dos que te mueven tienen un
rezo: hay que quedarse quieto, y si te pegan o te movés más de 6 studs se corta y **el pergamino no se gasta**.
Al terminar el rezo se vuelve a revisar todo, porque en esos segundos pudo empezar una pelea.

Los dos que te mueven dentro de la misma zona van por **`AntiCheat.Mover`**. Movían el personaje a mano, y el
chequeo de velocidad leía el salto como imposible: te **devolvía al punto de partida** y te anotaba una infracción.
A Reunión le pasaba siempre, porque es el salto más largo del juego dentro de una zona. Era el mismo bug que las
piedras teleport, encontrado al arreglarlas.

El de Fortaleza es su propia categoría de buff, así que no pisa al elixir ni al tónico, y lo reparte el servidor
a cada miembro del grupo que esté a menos de 60 studs. El buff no existe como ítem (está marcado `SinItem`).

Los vende el Inscriptor y también se fabrican en el Telar con tela de lino y flor lunar.

Material nuevo: **Agua de Manantial** (lo vende el Barista; va en tés, tónicos y comidas).

Las comidas se cocinan en el **fogón** del Chef con lo que pesques; los números y las recetas están en
[economía](economia.md).

## Riesgo

La Poción Experimental se sortea **en el servidor** al tomarla, y sus probabilidades están escritas en la
descripción del ítem. El resultado se guarda con el buff, así que reaparecer no lo vuelve a sortear.

## Aproximaciones (para no inventar sistemas que no existen)

- "Vitalidad temporal" es un escudo que absorbe daño, no vida máxima extra.
- "Agilidad" y "velocidad de lanzamiento" son reducción de recargas (el combate no tiene velocidad de casteo ni
  agilidad modificable por buffs).
- "Resistencia a estados negativos" del té es +defensa; quitar estados lo hace el Antídoto.

## Agregar un consumible nuevo

1. El ítem en `ItemCatalog` (Tipo `Consumible`, con `Descripcion`).
2. Su definición en `ConsumiblesConfig.Definiciones` con la **misma clave**.
3. Opcional: receta en `ProfesionesConfig.Recetas` y oferta en el `Vende` de un NPC.
4. `python3 tests/run.py` revisa que todo cierre.

## En el combate

`CombatManager` no conoce a `BuffManager` (evita dependencia circular); este le registra dos ganchos:
`SetPrisa` (fracción que se descuenta de las recargas) y `SetEfectosExtra` (efectos que se muestran con los buffs
del marco del jugador). Además se agregaron `CombatManager.JugadorListo`, `QuitarAuras` y `Purificar`.
