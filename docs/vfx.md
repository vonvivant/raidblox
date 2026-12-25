# Efectos visuales (VFX) del Mago Elemental

Pedido del 25/12: «todos los efectos lo más parecido a AAA para el Mago Elemental». Las 80 habilidades tienen efecto
propio. Todo se dibuja en el cliente y es solo visual: el daño, el alcance y los tiempos los decide el servidor.

| Archivo | Qué tiene |
| --- | --- |
| `ReplicatedStorage/Modules/VfxKit.luau` | Las piezas: partículas, ráfagas, luces, esferas, discos en el suelo, ondas, haces, estelas, rayos quebrados, escombros con física, sacudida de cámara, pulso de post-proceso, seguir y lanzar |
| `ReplicatedStorage/Configs/VfxElementalConfig.luau` | Paleta por elemento, receta por habilidad, texturas, sonidos y escala por categoría |
| `StarterPlayer/StarterPlayerScripts/VfxMagoElemental.client.luau` | Dibuja cada receta y viste las piezas del servidor |
| `tools/vfx/generar_texturas.py` → `assets/vfx/*.png` | El paquete de texturas propio (13), para subir |

## Cómo está armado un efecto

Cada habilidad tiene una **receta**: forma (proyectil, área, haz, impacto, aura, Party o pieza del servidor), estilo y
escala. La **categoría** agranda el efecto y suma sacudida de cámara (Cat III y IV) y un pulso de luz en pantalla (las
legendarias). Cada elemento tiene su paleta (núcleo, principal, oscuro, acento) y su lenguaje:

| Elemento | Lo que lo identifica |
| --- | --- |
| Fuego | llamas, brasas que caen con gravedad, humo oscuro, luz cálida que parpadea |
| Aire | trazos de viento que giran, polvo, anillos de remolino |
| Tierra | roca con física local, polvo, grietas en el suelo, púas que asoman |
| Agua | gotas alargadas con gravedad, burbujas, bruma, anillos en el suelo |
| Electricidad | rayos quebrados con ramas que parpadean, chispas, destellos |
| Vida | hojas que caen girando, motas doradas que suben, brotes que crecen |
| Muerte | humo negro que no brilla, almas, sellos, oscuridad en pantalla |
| Veneno | burbujas, niebla ácida, moscas, charco brillante |

Tres tiempos por habilidad: **carga** mientras castea (runa que gira bajo los pies, energía que se junta en la mano,
luz que crece, y en las grandes una columna y el cuerpo que brilla), **acción** (lo que sale) y **lo que queda**
(quemadura, escarcha, sello, prisión…).

**Piezas del servidor.** Las zonas, los rayos de cadena y de línea, los dash, el meteorito, la ola, las sombras, el
árbol, la reacción y el muro son piezas reales que pone el servidor. El cliente las **oculta solo para sí**
(`LocalTransparencyModifier`) y las viste con el efecto, siguiéndolas mientras existan. El servidor les pone el
atributo `Habilidad`. Si el script de VFX fallara, la pieza del servidor se seguiría viendo como antes.

**Rendimiento.**
- Un solo `Heartbeat` mueve todo.
- Tope de 900 piezas vivas y nada a más de 320 studs de la cámara.
- La cantidad de partículas sigue la calidad gráfica del jugador; en celular, a lo sumo el 60%.
- El post-proceso se apaga con calidad baja.
- Todo se destruye solo.

## Texturas propias (para subir)

Hoy se usan las texturas que trae Roblox (`rbxasset://textures/particles/...`). El paquete propio en `assets/vfx`
mejora mucho la nitidez: brillo suave, anillo fino, círculo rúnico, grietas, chispa, gota, hoja, burbuja, viento,
espíritu y tres flipbooks de 4×4 (llama, humo, rayo). Son blancas con transparencia: el color lo pone el juego.

1. En Studio: **Ver → Gestor de recursos → Importar** y elegir los PNG de `assets/vfx` (o Creator Hub → Desarrollar →
   Decals).
2. Copiar el Id de cada uno (`rbxassetid://...`).
3. Pegarlo en `VfxElementalConfig.Texturas`, en la línea de su nombre. Las que queden vacías siguen con la de Roblox.

Para regenerarlas: `python3 tools/vfx/generar_texturas.py`.

**Sonidos:** Roblox trae pocos (explosión y agua, que ya se usan). En `VfxElementalConfig.Sonidos` hay lugar para los
propios (rayo, viento, roca, magia, cura, sombra, veneno): vacíos no suenan.

## En el que castea: las manos (25/12)

Toda habilidad del Mago Elemental tiene algo en las manos del que la lanza, pegado a la mano para que siga la
animación:
- un núcleo de energía que late y un halo que gira en la palma;
- el elemento saliendo de los dedos:
  - Fuego: llama que sube.
  - Agua: gotas que caen.
  - Tierra: piedritas.
  - Aire: remolino.
  - Electricidad: chisporroteo y arcos entre las dos manos.
  - Vida: hojas y motas.
  - Muerte: humo negro que chorrea.
  - Veneno: burbujas.
- una estela al mover el brazo, y luz que crece con la carga;
- con dos manos y de categoría II para arriba, energía entre ellas.

Durante el casteo dura lo que el casteo. Al salir el hechizo hay un destello y una onda en la mano, chispas, y un resto
que se apaga en medio segundo. Las instantáneas también tienen esa salida. Sirve con R15 (manos) y R6 (punta del
brazo).

## Barra de casteo sobre la cabeza (25/12)

`BarraCasteoCabeza.client.luau`, para todos los que castean (jugadores y NPC, cualquier clase):
- una barra que se llena de a poco, con el nombre de la habilidad y los segundos que faltan;
- el color es el del elemento (Mago Elemental), el del círculo mágico de la habilidad, o oro.
- Si sale: queda llena, destella y se apaga. Si se corta o muere: roja, «Interrumpido», tiembla y se apaga.

La altura está en `ALTURA` y `ALTURA_CON_TITULO`, al principio del archivo. Studio (`-Solo BarraCasteo`): 8 de 8
(se ve sobre la cabeza con el nombre, se llena de 0,31 a 0,74, sale llena, se corta al moverse).

## Probado

Studio, `ejecutar.ps1 -Solo VfxMago`: 82 de 82. Las 80 se lanzaron por el remote real contra un muñeco, sin un solo
error ni aviso del cliente. De cada una se registró:
- que el evento llegó al cliente;
- cuánto creó (piezas, emisores, luces, haces);
- cuántas piezas del servidor ocultó.

Lo más pesado es la Tormenta de Rayos Orbital, con unas 400 piezas en un segundo y medio. Antes de reusar los tramos
de cada rayo eran 1.300.

**Arreglos que salieron de esta QA:**
- El remote de habilidades aceptaba índices de 1 a 40. Las habilidades 41 a 80 del Mago (Electricidad, Vida, Muerte y
  Veneno) se descartaban sin aviso y no se podían usar.
- El rayo de los dash (Paso del Céfiro, Corriente Ascendente, Salto de Voltaje) se dibujaba con largo 0.

**Sin mirar todavía:** cómo se ven. La QA corre con Studio oculto, y la captura de pantalla desde acá no ve el 3D.
Para mirarlas, de a un elemento y tres veces cada una:

```powershell
cd C:\Users\VonViVant\raidblox
.\tools\qa-studio\ejecutar.ps1 -Solo VfxMago:FIRE:lento -Visible
```

(`FIRE`, `AIR`, `EARTH`, `WATER`, `LIGHTNING`, `LIFE`, `DEATH`, `POISON`; sin `:ELEMENTO` van las 80.)
