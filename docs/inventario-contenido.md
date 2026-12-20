# Inventario de contenido

**Documento generado. No lo edites a mano:** lo regenera `python3 tests/inventario.py` desde las configuraciones, y
`tools/verificar.sh` falla si quedó viejo. Para cambiar algo de acá, cambiá la config correspondiente.

Esto es qué existe en el juego como contenido y con qué números. Para saber **qué tenés que poner en Studio y cómo
etiquetarlo**, el documento es [contratos-visuales.md](contratos-visuales.md). Para los NPC, la lista completa con
su estado está en [npcs-matriz.md](npcs-matriz.md).

Una advertencia que vale para casi todo lo que sigue: **las posiciones viven en las configs, no en el Workspace.**
Los puestos de aparición de enemigos, los jefes y los puntos de exploración tienen su `Vector3` escrito en un
archivo de configuración. Eso choca con la división de responsabilidades —el posicionamiento es tuyo— y está
anotado como decisión pendiente en [contratos-visuales.md](contratos-visuales.md#posiciones-en-config-vs-en-el-mundo).


## Enemigos

Hoy todos los modelos son procedurales (`crearModelo` en `EnemyManager`): una figura simple con la escala y el color de la config. Reemplazarlos por modelos tuyos es trabajo de diseño pendiente.

| ID | Nombre | Nivel | Vida | Daño | Defensa | Radio agro | Radio correa | Escala | Pasivo |
|---|---|---|---|---|---|---|---|---|---|
| Bandido | Bandido | 4 | 220 | 14 | 8 | 35 | 80 | 1 | no |
| Lobo | Lobo Gris | 2 | 120 | 8 | 4 | 30 | 70 | 1 | no |
| Muneco | Muñeco de Práctica | 1 | 2000 | 0 | 0 | 0 | 999 | 1.2 | sí |

## Puestos de aparición de enemigos

Cada puesto crea `Cantidad` enemigos repartidos en un círculo de radio `Dispersión` alrededor de la posición, y los repone `Reaparición` segundos después de morir.

| # | Enemigo | Zona | Posición (x, y, z) | Cantidad | Dispersión | Reaparición (s) |
|---|---|---|---|---|---|---|
| 1 | Muneco | Pruebas | -20, 0, -110 | 2 | 8 | 5 |
| 2 | Lobo | Pruebas | 30, 0, -130 | 3 | 12 | 15 |
| 3 | Bandido | Pruebas | -40, 0, -150 | 2 | 10 | 25 |
| 4 | Lobo | Bosque | 0, 0, 60 | 6 | 30 | 20 |
| 5 | Bandido | Bosque | 80, 0, 120 | 4 | 20 | 30 |

## Jefes de mundo (RaidBlox)

| ID | Nombre | Nivel | Vida | Daño | Zona | Posición | Reaparición |
|---|---|---|---|---|---|---|---|
| GolemObsidiana | Gólem de Obsidiana | 10 | 4000 | 25 | Pruebas | 60, 0, -200 | 900 |
| ReinaArana | Reina Araña del Bosque | 12 | 6000 | 30 | Bosque | -150, 0, 200 | 1200 |

## Nodos de recolección

Cada nodo es una `BasePart` que vos colocás, con la etiqueta `NodoRecoleccion` y el atributo `Nodo` igual al ID de esta tabla.

| ID del nodo | Nombre | Profesión | Nivel | Herramienta | Da | Cantidad | Reaparición |
|---|---|---|---|---|---|---|---|
| FlorLunar | Flor Lunar | Herboristeria | 2 | Hoz | FlorLunar | 1 | — |
| HierbaSanadora | Hierba Sanadora | Herboristeria | 1 | Hoz | HierbaSanadora | 1 | — |
| LagoProfundo | Lago Profundo | Pesca | 5 | Cana | SalmonPlateado | 1 | — |
| Lino | Planta de Lino | Herboristeria | 1 | Hoz | Lino | 1 | — |
| OrillaRio | Orilla del Río | Pesca | 1 | Cana | Trucha | 1 | — |
| VetaHierro | Veta de Hierro | Mineria | 1 | Pico | MineralHierro | 1 | — |
| VetaPlata | Veta de Plata | Mineria | 3 | Pico | MineralPlata | 1 | — |

## Estaciones de crafteo

Cada estación es una `BasePart` con la etiqueta `EstacionCrafteo` y el atributo `Estacion` igual al tipo de esta tabla.

| Tipo (atributo `Estacion`) | Recetas que la usan |
|---|---|
| Fogon | 5 |
| MesaAlquimia | 15 |
| Telar | 6 |
| Yunque | 8 |

## Zonas

`PlaceId = 0` significa **place no creado**. Ver [registro-places.md](registro-places.md).

| ID | Nombre | PlaceId | Nivel mínimo | Territorio |
|---|---|---|---|---|
| Bosque | Bosque Susurrante | 0 | 1 | Neutral |
| CapitalAzul | Ciudadela Azur | 0 | 1 | Azul |
| CapitalRoja | Bastión Carmesí | 0 | 1 | Rojo |
| CiudadPrincipal | Ciudad Principal | 0 | 1 | Neutral |
| GuerraArquitectos | Guerra de Arquitectos | 0 | 5 | Neutral |
| ReinoFuego | Reino de Fuego | 0 | 20 | Neutral |

## Mazmorras

| ID | Nombre | PlaceId | Nivel mínimo | Salas | Jefe final | Intentos |
|---|---|---|---|---|---|---|
| CriptaDelGuardian | Cripta del Guardián | 0 | 3 | 2 | Guardián de la Cripta | 3 |

## Barrios de parcelas

Cada barrio es una grilla de parcelas que el servidor arma desde `Origen`. Las parcelas no son objetos que coloques: las dibuja `ParcelaManager`.

| ID | Nombre | Zona | Origen | Grilla | Parcelas | Lado (studs) | Calle | Precio |
|---|---|---|---|---|---|---|---|---|
| CiudadNorte | Barrio Norte | CiudadPrincipal | 220, 0, -220 | 3x4 | 12 | 48 | 12 | 12000 |
| CiudadRibera | La Ribera | CiudadPrincipal | 220, 0, 120 | 3x4 | 12 | 48 | 12 | 7000 |
| BosqueClaro | Claro del Bosque | Bosque | -180, 0, 180 | 2x3 | 6 | 64 | 16 | 4500 |

## Puntos de exploración

Las piedras llevan la etiqueta `PiedraTeleport`; los lugares de interés, `PuntoInteres`. Si no colocás la parte, el sistema crea una procedural en la posición de la config.

| Tipo | ID | Nombre | Zona | Posición | Icono |
|---|---|---|---|---|---|
| Piedra de teleport | PiedraBosque | Piedra del Claro | Pruebas | -60, 0, -90 | — |
| Piedra de teleport | PiedraMinas | Piedra de las Minas | Pruebas | 90, 0, -60 | — |
| Piedra de teleport | PiedraNpc | Piedra de los Mercaderes | Pruebas | -30, 0, 4 | — |
| Piedra de teleport | PiedraPlaza | Piedra de la Plaza | Pruebas | 14, 0, 10 | — |
| Punto de interés | CampoPractica | Campo de práctica | Pruebas | 40, 0, -30 | ⚔ |
| Punto de interés | ClaroHierbas | Claro de hierbas | Pruebas | -70, 0, -100 | 🌿 |
| Punto de interés | PlazaMercaderes | Plaza de mercaderes | Pruebas | -30, 0, 37 | ⚖ |
| Punto de interés | TorreGuerra | Arena de la Guerra | Pruebas | 120, 0, 120 | 🏰 |
| Punto de interés | VetasHierro | Vetas de hierro | Pruebas | 100, 0, -70 | ⛏ |

---

**40 entradas** en 9 categorías.
