# Gemas, Joyería y equipo de 18 ranuras

Pedido del 25/12. Las 100 piedras se extraen con pico, se tallan y se engarzan en joyas. El equipo pasa a tener 6
piezas de armadura (defensa física) y 9 de joyería (defensa mágica).

| Archivo | Qué tiene |
| --- | --- |
| `ReplicatedStorage/Configs/GemasConfig.luau` | Las 100 gemas, la curva de extracción, respawn, XP, precios y la defensa mágica (provisional) |
| `ReplicatedStorage/Configs/RanurasEquipo.luau` | Las 18 ranuras, sus grupos y adónde cae cada ítem |
| `ProfesionesConfig` / `ItemCatalog` | Generan las vetas, recetas e ítems a partir de `GemasConfig` |
| `Systems/Economia/RecoleccionManager.luau` | La tirada de extracción y los nodos que son Model |
| `tests/gemas-joyeria.spec.luau` | Pruebas puras · Studio: `ejecutar.ps1 -Solo Gemas` |

## Las piedras

La lista va en orden de valor de mercado. El **nivel** de la piedra es al revés: la Piedra pómez es nivel 1 y el
Diamante nivel 100. Hay 10 grupos de 10 (Grupo 1 = alta joyería).

Con **Minería nivel N** se extrae hasta la piedra de nivel **N×2**. Con 50 (el máximo) se extrae todo; con 40, hasta la
80. Tallar y engarzar piden el mismo nivel, pero de **Joyería**.

| Piedra | Nivel | Minería / Joyería | Chance de extracción |
| --- | --- | --- | --- |
| Piedra pómez | 1 | 1 | 100% |
| Granito | 10 | 5 | ~100% |
| Amatista | 70 | 35 | ~59% |
| Peridoto | 81 | 41 | ~38% |
| Crisoberilo | 91 | 46 | ~22% |
| Esmeralda | 97 | 49 | ~10% |
| Diamante | 100 | 50 | 2% (el piso) |

**Extracción.** Primero hay que acertar el minijuego de la barra, como en toda veta. Después se sortea la chance de la
piedra. Si sale, da **una** piedra en bruto (sin el extra por nivel de las vetas de metal). Si falla, **la veta se
agota igual**, da la mitad de la XP y avisa: «La extracción falló y la veta se deshizo (chance de 2%)». El tiempo de
respawn va de 30 s (Grupo 10) a 10 minutos (Grupo 1).

Rubí, Amatista, Zafiro, Esmeralda y Diamante ya existían como gemas de la Forja (engarces en el equipo, cajas,
tiendas). Su versión tallada es ese mismo ítem, así que siguen sirviendo para lo de antes.

## Poner vetas en el mapa

Igual que las de hierro y plata:

1. Una Part, MeshPart o **Model** (desde el 25/12) con la forma de la roca.
2. Etiqueta `NodoRecoleccion`.
3. Atributo de texto `Nodo` = `Veta` + el id de la gema: `VetaDiamante`, `VetaRubi`, `VetaPiedraPomez`…

Si es un Model, la etiqueta y el atributo van en el Model; el cartel se pone en su PrimaryPart o en su pieza más grande,
y al agotarse se aclara entero. Conviene dejar **12 studs o más** entre vetas: Roblox muestra una sola E por tecla (la
más cercana) y con vetas más juntas la vecina tapa a la propia.

La lista completa de ids está en `GemasConfig` (columna 1 de `LISTA`) y en el [inventario de contenido](inventario-contenido.md).

En Studio, sin nodos en el mapa, el área de prueba pone una veta por grupo y el diamante (dos filas al norte de las
vetas de metal) y una **Mesa de Joyero** junto al Fogón.

## Joyería

Profesión nueva de producción. Su estación es la **Mesa de Joyero**: una Part con la etiqueta `EstacionCrafteo` y el
atributo `Estacion = "MesaJoyero"`.

- **Tallar**: 1 piedra en bruto → 1 gema tallada (3 s).
- **Engarzar** (5 s), con lingotes de **hierro** hasta la piedra 50 y de **plata** desde la 51:

| Pieza | Gemas | Lingotes | Defensa mágica (provisional) |
| --- | --- | --- | --- |
| Anillo | 1 | 1 | nivel × 0,087 |
| Aro | 1 | 1 | nivel × 0,087 |
| Brazalete | 2 | 2 | nivel × 0,13 |
| Collar | 3 | 3 | nivel × 0,22 |

Con las 9 piezas de diamante se suman unos 100 de defensa mágica. Son números provisionales, mientras se definen los
stats; se cambian en `GemasConfig` (`Piezas`, `DefensaMagicaPorNivel`).

Son 500 recetas, así que la ventana de la mesa muestra **solo las de lo que llevás encima**: las de tallado si tenés esa
piedra en bruto y las de engarce si tenés esa gema tallada.

## Equipo y defensas

| Grupo | Ranuras | Suma |
| --- | --- | --- |
| Armadura | Casco, Pechera, Pantalón, Cinturón, Botas, Guantes | defensa física |
| Joyería | Anillo 1–4, Aro 1–2, Collar, Brazalete 1–2 | defensa mágica |
| Armas | Arma, Secundaria | como antes |
| Herramienta | pico, hoz o caña | sin stats de combate |

Un anillo, aro o brazalete cae en la primera ranura libre de su grupo. Si están todas ocupadas reemplaza la primera, y
si se lo arrastra sobre una ranura concreta del grupo va ahí. En la Mochila las 18 ranuras van en dos columnas.

**Defensa.** Cada personaje trae defensa física y mágica propias, con o sin equipo: las de su clase y nivel (el mismo
valor que antes daba la defensa única, así que nadie quedó más débil). Encima suman la armadura (`DefensaFisica` del
ítem) y la joyería (`DefensaMagica`). Un golpe de escuela `Fisico` se reduce con la física y uno `Magico` con la
mágica, con la fórmula de siempre: defensa / (defensa + 100). Lo que antes decía «+Defensa» (gemas de la Forja,
efectos secundarios) sigue sumando a las dos. Por ahora ninguna pieza de armadura trae `DefensaFisica`: los stats se
definen después.

**Datos.** Los perfiles guardados pasan de la versión 6 a la 7: `Accesorio1` y `Accesorio2` pasan a `Anillo1` y
`Anillo2` (si la nueva ya estuviera ocupada, el accesorio vuelve a la mochila).

## Probado

- Pruebas puras (`gemas-joyeria.spec.luau`, `migraciones.spec.luau`): las 100 gemas, la curva, niveles, ítems,
  recetas, ranuras y la migración.
- Studio, `-Solo Gemas`, 17/17:
  - la E del diamante con Minería 1 avisa que hace falta el nivel 50;
  - la pómez entrega y agota la veta;
  - el diamante forzado a fallar no da nada, agota la veta y da media XP;
  - con Minería 50 la E ya no pide nivel;
  - tallar y hacer un anillo en la Mesa de Joyero, y que el Diamante pida nivel de Joyería;
  - las 18 ranuras de la Mochila;
  - 5 anillos, el soltado sobre el Anillo 3 y el collar;
  - la defensa mágica sube y la física no;
  - un golpe mágico real pega menos en la proporción de la fórmula.
- Studio, `-Solo Recoleccion`: la E de cada veta de gema de prueba aparece junto a ella.

Sin probar en Studio: la tirada al azar real (las pruebas la fuerzan; la curva está probada aparte) y la migración de
un perfil viejo guardado.
