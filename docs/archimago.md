# Archimago (antes Mago)

Orden del 25/12 («RAIDBLOX_ARCHIMAGO_PROMPT_IMPLEMENTACION_FINAL»). El Archimago es la evolución del Mago, no una clase más:
- **Rol:** daño mágico a distancia y control arcano.
- **Elementos:** fuego, hielo, electricidad y magia arcana, en un catálogo de 30 hechizos.
- **Lo que no tiene:** consagración ni templos (eso es del Mago Elemental) y maná para otros (eso es del Arcanista). No cura ni revive.

## Archivos

| Qué | Dónde |
| --- | --- |
| Catálogo (30, 8/8/8/6) y mapa de ids viejos | `ReplicatedStorage/Configs/ArchimagoConfig.luau` |
| Todos los números (catálogo / propuesta) | `ReplicatedStorage/Configs/ArchimagoBalanceConfig.luau` |
| Cuentas puras (barrera, frío, cataclismo, reparto, reflejo, topes, pozo) | `ReplicatedStorage/Modules/ReglasArchimago.luau` |
| Los 30 manejadores y los estados de clase | `ServerScriptService/Systems/Combate/ArchimagoManager.luau` |
| Alias de clase y de habilidades | `ClassConfig.Canonica`, `ClassConfig.HabilidadCanonica` |
| Migración del perfil v7 → v8 | `MigracionesDatos` paso 7 |
| Efectos visuales | recetas `ARCHIMAGO_*` en `VfxElementalConfig`; oveja, prisión y elemental en `VfxMagoElemental.client.luau` |

## Migración Mago → Archimago

- Un solo alias, exacto: `"Mago"` → `"Archimago"`. `MagoElemental`, `mago`, `Mago ` y cualquier otra clase no se tocan.
  - Lo usan la elección de clase: un cliente viejo que pide `Mago` recibe el Archimago.
  - Lo usa también la migración del perfil.
- **Datos v8** (hay que republicar todos los places juntos):
  - `Clase` pasa a `Archimago`.
  - `BarrasPorClase.Mago` y `BarrasVisualesPorClase.Mago` pasan a `Archimago` con los ids nuevos.
    - Si ya había barras del Archimago, valen esas. Las del Mago solo llenan huecos, sin duplicar, y lo que no entra queda en `_Legado_Mago`.
  - Las recargas largas guardadas cambian de id. Si dos caen en el mismo, vale la que vence más tarde. Lo corrupto se descarta.
  - Nivel, experiencia, inventario, equipo, oro y talentos no se tocan.
  - Idempotente.
- **Talentos:** el árbol del Mago es ahora el del Archimago, con los mismos ids (los rangos guardados siguen valiendo). Apuntan a los hechizos que reemplazan a los viejos.
- **Ids viejos:** ninguno es una equivalencia exacta. Son reemplazos planificados, que trasladan tarjetas, recargas y talentos; nunca ejecutan nada viejo.

  | Viejo | Nuevo | Qué cambia |
  | --- | --- | --- |
  | ProyectilArcano | ARCHIMAGO_007 Misil Arcano Rápido | 1 proyectil → 3 misiles |
  | BolaFuego | ARCHIMAGO_001 Descarga de Fuego | casteo 1,5 → 1 s, más quemadura |
  | NovaEscarcha | ARCHIMAGO_006 Nova de Escarcha Menor | 12 → 5 studs, sin daño, congela 1,5 s |
  | Meteoro | ARCHIMAGO_009 Meteorito | 20 → 120 s exactos, casteo 2,5 s |
- Las estadísticas de la clase son las del Mago, sin cambios.

## Motor: extensiones genéricas

Todas son retrocompatibles: sin un modificador que las prenda, nada cambia para ninguna clase.
- **Modificadores nuevos:**
  - `Instantaneo`: casteo instantáneo (Claridad, Legado). Nunca en una habilidad con `CasteoFijo`.
  - `CostoCero`: costo de lanzamiento cero (Legado). No es crédito.
  - `ManaMaxima`: factor 1..2 (Avatar). Al cambiar el factor se conserva el maná **absoluto**; solo se recorta lo que sobra.
  - `Invulnerable`: lo mismo que la fase protegida de un encuentro.
- **`CasteoFijo`** en la habilidad: ninguna velocidad ni modificador instantáneo lo toca (la Meditación).
- **`Impacto.Periodico` e `Impacto.Reflejo`:** marcan los ticks y los daños reflejados. Nadie los vuelve a reflejar ni reaccionan a ellos.
- **`DanioDirecto(..., { Reflejo = true })`** y **`CombatManager.QuitarAturdimiento`** (la Polimorfia se rompe con daño).

## Decisiones de esta revisión (provisionales donde se indica)

- **Pozo de Maná:**
  - El maná acelerado es solo del Archimago que lo puso, dentro de la runa.
  - Su Party dentro recarga un 10 % más rápido los hechizos básicos no exactos, con piso de 2 s. No acumula, no toca los de 120/600/1200 s ni la Meditación.
- **Meditación:**
  - Canal fijo de 3 s.
  - El 30 % del máximo vigente llega al completar, y la recarga de 3 s cuenta después.
  - Moverse, morir o un control la cortan sin dar nada.
- **Barrera de Invulnerabilidad:** solo el Archimago. Inmune a daño y a control 6 s.
- **Polimorfia:** se rompe con vida perdida de verdad (también un tick). Una absorción o una inmunidad no la rompen. Los jefes son inmunes.
- **Espejo:** devuelve el 40 % de la vida que de verdad sacó un golpe directo, después de mitigaciones y escudos. No refleja ticks ni reflejos.
- **Avatar:**
  - Maná máximo ×2 sin rellenar. Al terminar se recalcula y se recorta solo el excedente.
  - Costo ×0,5 de sus hechizos.
  - ×1,75 a fuego, hielo y electricidad, una vez por golpe. El arcano no.
  - La absorción de la Barrera Arcana se sigue pagando.
- **Legado:** el emisor y los Archimagos de su Party a 30 studs. Costo cero e instantáneo. No toca recargas, canales ni la Barrera.
- **Dominio Temporal:**
  - El emisor y su Party a 35 studs, al activar: +50 % de ataque, +50 % de casteo y +30 % de movimiento.
  - No acumula con una aceleración de ataque más fuerte. No acelera canales ni recargas exactas.
- **Apocalipsis:** un solo presupuesto de daño (base + factor·Poder), repartido 40/30/30 entre fuego, hielo y electricidad. Cada parte se mitiga con su resistencia.
- **Proyectiles:** se simulan en el servidor: vuelo según la distancia y vida máxima de 1,5 s. Al llegar se revalida todo, también que no haya una pared; un disparo que no llega se pierde.
- **Daño, costos y radios** que la orden no da: propuesta en `ArchimagoBalanceConfig`, a medir.

## Matriz (30)

Leyenda:
- CD = recarga base.
- Estado: **Studio** = probado en Studio por el remote real con el efecto medido (`ejecutar.ps1 -Solo Archimago`).
- Todos: manejador `AR_*` en `ArchimagoManager`, VFX por receta.

| ID | Nombre | Cat | CD | Casteo | Mecánica (servidor) | Medido en Studio |
| --- | --- | --- | --- | --- | --- | --- |
| 001 | Descarga de Fuego | I | 2,5 s | 1 s | proyectil simulado, fuego + quemadura | casteo, daño, quemadura |
| 002 | Flecha de Hielo | I | 2,5 s | — | proyectil, hielo + −20 % movimiento | 16 → 12,8 |
| 003 | Orbe de Chispa | I | 2 s | — | cadena de 2 en total | exactamente 2 de 3 |
| 004 | Barrera Arcana | I | 3 s | — | absorbe 60 % pagando 0,5 maná por punto | 40 de 100; sin maná entra todo |
| 005 | Teletransporte Corto | I | 3 s | — | 8 studs, lugar seguro, se acorta ante una pared | 8,0; con pared a 4 → 2,4 sin cruzar |
| 006 | Nova de Escarcha Menor | I | 3 s | — | congela 1,5 s a 5 studs | cerca sí, a 16 no |
| 007 | Misil Arcano Rápido | I | 2 s | — | 3 misiles | 3 impactos |
| 008 | Meditación de Maná | I | 3 s | 3 s fijo | +30 % al completar | +348 de 858; cortado no da |
| 009 | Meteorito | II | 120 s | 2,5 s | aviso, caída y explosión | casteo y daño |
| 010 | Ventisca | II | 120 s | 1 s | zona 6 s, daño, lentitud, frío que congela una vez | daño y congela |
| 011 | Cadena de Relámpagos | II | 120 s | 1 s | hasta 5, daño decreciente | 3 de 3 |
| 012 | Escudo de Llamas | II | 120 s | — | −20 % mágico, quema al de cerca (1/s por atacante) | 80 de 100, quemado |
| 013 | Polimorfia | II | 120 s | 1 s | oveja 6 s, se rompe con daño, jefes inmunes | las tres cosas |
| 014 | Invisibilidad Arcana | II | 120 s | — | sigilo del motor 5 s | 4,7 s |
| 015 | Pozo de Maná | II | 120 s | — | runa 15 s: maná propio y −10 % de recarga básica | maná propio y recarga ×0,9 respecto de sin pozo |
| 016 | Onda de Choque Mágica | II | 120 s | — | empuje seguro a 10 studs | 6,5 → 16,4 |
| 017 | Tormenta de Fuego | III | 600 s | 1,5 s | zona 8 s, daño + quemadura, tope 8 | daño y quemadura |
| 018 | Prisión de Hielo Absoluto | III | 600 s | 1 s | aturdido 5 s | 4,6 s restantes |
| 019 | Sobrecarga de Rayo | III | 600 s | — | rayo extra por golpe eléctrico (2/s, 12 por uso) | rayo extra a otro |
| 020 | Cono de Frío Extremo | III | 600 s | — | cono 35°/16 studs, hielo + congela 2 s | adelante sí, atrás no |
| 021 | Elemental de Fuego | III | 600 s | 1,5 s | invocación del motor 25 s, uno a la vez | 1 elemental, 3 ataques |
| 022 | Singularidad Arcana | III | 600 s | — | atrae 3 s (no jefes, no a través de paredes) | 4,1 → 2,2 |
| 023 | Claridad Mental Suprema | III | 600 s | — | casteos instantáneos 10 s | meteorito instantáneo; meditación sigue en canal |
| 024 | Aura de Escudo Espejo | III | 600 s | — | refleja 40 % | 40 de 100 |
| 025 | Avatar del Archimago | IV | 1200 s | — | maná ×2, costo ×0,5, elemental ×1,75 | 858 → 1716 sin rellenar; flecha 10 → 5; vuelve a 858 |
| 026 | Apocalipsis Elemental | IV | 1200 s | 3 s | 18 studs, 3 elementos, un presupuesto | daño |
| 027 | Dominio Temporal | IV | 1200 s | — | +50/+50/+30 % a la Party a 35 studs | ataque ×0,67, 16 → 20,8 |
| 028 | Cataclismo de Meteoros | IV | 1200 s | 2 s | exactamente 5 meteoritos | 5 impactos |
| 029 | Barrera de Invulnerabilidad | IV | 1200 s | — | inmune a daño y control 6 s | 0 de 100, no se aturde |
| 030 | El Legado del Primer Hechicero | IV | 1200 s | — | costo cero e instantáneo para Archimagos de la Party | meteorito instantáneo y gratis |

## Pruebas

- **Puras** (`tests/archimago-catalogo.spec.luau`, `tests/archimago-reglas.spec.luau`, `tests/migraciones.spec.luau`):
  - el catálogo contra la orden;
  - el alias exacto;
  - talentos;
  - que el Mago Elemental y el Arcanista no cambiaron;
  - las cuentas;
  - la migración v7 → v8: perfil viejo, otras clases, idempotencia, barras ya puestas, recargas.
- **Studio** (`ejecutar.ps1 -Solo Archimago`): 34 de 34, sin errores del servidor. Los resultados medidos están en la tabla de arriba.

## Pendiente (NO-GO para publicar)

- **Con una persona:**
  - ver los efectos;
  - interfaz, táctil y mando;
  - la oveja y la prisión sobre un personaje real.
- **Con varios jugadores:** Legado y Dominio sobre la Party, PvP y reconexión.
- **Migración real:** un perfil guardado con la clase Mago en un DataStore. Las pruebas puras cubren el paso, no un perfil real de Studio.
- **Balance:** los números marcados «propuesta».
