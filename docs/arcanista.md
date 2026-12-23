# Arcanista

Decimoquinta clase (orden del 22/12). Clave de perfil `Arcanista`. Soporte arcano de maná: transfiere maná a
cualquier jugador al instante, cura en segundo plano, controla a un enemigo y ataca con tres proyectiles de su
afinidad. No resucita, no tiene áreas y no se roba maná a sí mismo. Regeneración de maná estándar, sin bonus de
clase.

Código: `ArcanistaConfig` (catálogo y balance), `ReglasArcanista` (aritmética pura en centésimas),
`ArcanistaManager` (servidor), `ArcanistaUI` (barra de Energía Arcana). Pruebas puras:
`tests/arcanista-reglas.spec.luau`. Studio: `tools/qa-studio/ejecutar-multi.ps1 -Solo Arcanista`.

## Reglas firmes del dueño

- **Transferencia (ARC_001)**: 1 de maná por nivel; los bonos porcentuales se suman, sin tope global. Costo 120 %
  de lo entregado; 80 % en Sobrecarga hacia quien no es Arcanista; hacia otro Arcanista, **siempre 120 %**. El
  descuento de equipo solo baja el 120 % normal. Receptor parcial: se entrega lo que falta y se cobra sobre eso.
  Receptor lleno: se cobra el nominal íntegro, se entrega 0 y hay recarga. Sin maná para el costo entero: no
  cambia nada, pero hay recarga. Objetivo inválido, fuera de alcance o tras una pared: sin cobro, con recarga.
  Alcance 40, recarga 3 s, línea de visión, se puede usar en movimiento, al objetivo seleccionado; jugadores o
  invocaciones de jugador con maná; nunca a uno mismo. Precisión de 2 decimales; el número flotante lo ven solo
  emisor y receptor.
- **Energía Arcana**: 0–100 %; 90 s caminando o nadando (~60 s combinada con acciones). Criterio A
  (provisional): suman los controles, limpiezas y mitigaciones efectivos; no las curas, ataques,
  transferencias ni el daño recibido. Decae solo fuera de combate e inactivo. «Lista» se sostiene. La Sobrecarga
  se activa a mano (barra o R1 + ↓), dura 15 s, no carga durante ella y vuelve a 0. Morir, salir o cambiar de
  clase la deja en 0. Barra junto a vida y maná; aura visible para todos; morado y azul.
- **Control**: lentitud −20 % 5 s (recarga 15, renueva, no se suma); raíz 2 s (recarga 10, queda la mayor);
  interrupción solo de hechizos con casteo (recarga 20; el hechizo cortado toma su recarga completa y 1 s sin
  poder empezar otro). Jefes inmunes. PvP igual que PvE.
- **Curación**: 20 % de «Sanar» del Sanador con el mismo Poder (recarga 5, solo jugadores); HoT 25 % en dos
  pulsos a los 2 s y 6 s (recarga 20, jugadores e invocaciones, no se acumula).
- Exactamente **tres** habilidades de daño individual, con proyectil del elemento de afinidad (ARC_002, 009, 017).

## Catálogo

| SkillId | Nombre | Cat | Maná | Recarga (s) | Objetivo | Efecto |
| --- | --- | --- | --- | --- | --- | --- |
| ARC_001 | Transferencia de Maná | I | 120 % de lo entregado | 3 | Seleccionado | Regla firme de arriba |
| ARC_002 | Proyectil de Afinidad | I | 4 | 2,5 | Enemigo | Proyectil esquivable, 4 + 0,38 × Poder |
| ARC_003 | Curación Arcana | I | 8 | 5 | Cualquier jugador | 20 % de Sanar, casteo 1 s |
| ARC_004 | Reparación Persistente | I | 10 | 20 | Jugador o invocación | 25 % en pulsos a 2 s y 6 s |
| ARC_005 | Bruma Lenta | I | 6 | 15 | Enemigo | −20 % velocidad 5 s |
| ARC_006 | Grillete Arcano | I | 8 | 10 | Enemigo | Raíz 2 s |
| ARC_007 | Corte de Conjuro | I | 6 | 20 | Enemigo | Interrupción + 1 s de bloqueo |
| ARC_008 | Activar Sobrecarga Arcana | I | 0 | 0 | Propio | 15 s de Sobrecarga (energía 100 %) |
| ARC_009 | Lanza de Afinidad | II | 18 | 120 | Enemigo | Proyectil, 14 + 0,8 × Poder |
| ARC_010 | Drenaje de Reserva | II | 14 | 120 | Enemigo | Destruye hasta 15 % del maná máximo; no devuelve |
| ARC_011 | Purificación Arcana | II | 10 | 120 | Cualquier jugador | Quita un debilitamiento leve |
| ARC_012 | Velo de Mitigación | II | 12 | 120 | Propio | −20 % daño recibido 8 s |
| ARC_013 | Ahorro de Conjuros | II | 15 | 120 | Aliado | −20 % maná de hechizos 15 s |
| ARC_014 | Paso Ligero | II | 10 | 120 | Propio | +25 % velocidad 6 s |
| ARC_015 | Claridad del Lanzador | II | 12 | 120 | Propio | +30 % velocidad de casteo 12 s |
| ARC_016 | Guarda Arcana | II | 14 | 120 | Cualquier jugador | −25 % daño recibido 8 s |
| ARC_017 | Saeta de Afinidad Superior | III | 30 | 600 | Enemigo | Proyectil, 25 + 1,4 × Poder, casteo 1,5 s |
| ARC_018 | Sigilo del Andar Inerte | III | 18 | 600 | Enemigo | −35 % velocidad 8 s (no se suma con la Bruma) |
| ARC_019 | Ruptura de Ritual | III | 16 | 600 | Enemigo, 55 | Interrupción que ignora la resistencia |
| ARC_020 | Prisión de Convergencia | III | 20 | 600 | Enemigo | Raíz 4 s |
| ARC_021 | Amparo Profundo | III | 22 | 600 | Cualquier jugador | −40 % daño recibido 10 s |
| ARC_022 | Resguardo del Viajero | III | 20 | 600 | Propio | −50 % daño recibido 6 s |
| ARC_023 | Limpieza Selectiva | III | 18 | 600 | Cualquier jugador | Quita un debilitamiento leve o moderado |
| ARC_024 | Sello de Desvío | III | 24 | 600 | Enemigo | −30 % velocidad 6 s, raíz 2 s, interrupción |
| ARC_025 | Trascendencia Arcana | IV | 35 | 1200 | Propio | 20 s: casteo +25 %, daño recibido −15 %, daño +20 % |
| ARC_026 | Manto de Resistencia | IV | 30 | 1200 | Propio | −60 % daño recibido 8 s |
| ARC_027 | Bendición de Eficiencia | IV | 30 | 1200 | Aliado | −35 % maná de hechizos 20 s |
| ARC_028 | Camino Acelerado | IV | 25 | 1200 | Propio | +50 % velocidad 8 s |
| ARC_029 | Refugio Individual | IV | 30 | 1200 | Cualquier jugador | −50 % daño recibido 8 s |
| ARC_030 | Condena de Quietud | IV | 40 | 1200 | Enemigo | −40 % velocidad 10 s, raíz 3 s, interrupción |

Las mitigaciones no se multiplican: vale la más fuerte. Lo no firme (costos de maná, magnitudes de II–IV, daño
de los proyectiles, ritmo de la energía por acción, decaimiento) es **provisional** y está marcado en
`ArcanistaConfig.Balance`.

## Decisiones de implementación

- Afinidad: el elemento consagrado del perfil (Templos). Sin consagración, daño mágico sin elemento.
- Transferencia sin objetivo o a uno mismo: se rechaza sin recarga (no hubo lanzamiento). Interrupción sin
  hechizo en curso y controles a jefes: se rechazan antes de cobrar (sin costo ni recarga).
- Los dos saldos de la transferencia se escriben sin ceder el hilo; dos pedidos simultáneos son dos ejecuciones
  en serie y la recarga de la primera frena la segunda.
- El enganche de bonos de equipo (`ItemCatalog[...].Arcanista = { Cantidad, Descuento, Sobrecarga }`) existe;
  hoy ningún ítem lo trae.

## Estado

Studio `-Solo Arcanista` (22/12, `7060116`): **28 de 28**. Las fallas de las corridas anteriores eran de la
prueba (regeneración natural del maná y de la vida durante las mediciones, el muro de prueba sin registrar
como obstáculo y la caminata medida con intervalos fijos). Producción: **NO-GO** hasta cerrar la QA manual de
interfaz (barra, sonido, aura, mando) y la medición del balance provisional.
