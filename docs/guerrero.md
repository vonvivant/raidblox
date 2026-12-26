# Guerrero

Orden del 25/12 («RAIDBLOX_GUERRERO_PROMPT_IMPLEMENTACION_CORREGIDO»). Berserker y duelista de filo:
- **Rol:** daño físico cuerpo a cuerpo con Furia, combos, hemorragias, críticos y penetración.
- **Lo que no tiene:** provocar ni tanquear (eso es del Protector), sigilo, curar, revivir ni dar maná.

## Archivos

| Qué | Dónde |
| --- | --- |
| Catálogo (30, 8/8/8/6) y mapa de ids viejos | `ReplicatedStorage/Configs/GuerreroConfig.luau` |
| Todos los números | `ReplicatedStorage/Configs/GuerreroBalanceConfig.luau` |
| Cuentas puras (Furia, combos, remate, penetración, topes, detonación) | `ReplicatedStorage/Modules/ReglasGuerrero.luau` |
| Manejadores, Furia, combos y estados | `ServerScriptService/Systems/Combate/GuerreroManager.luau` |
| HUD de Furia y combos | `StarterPlayerScripts/GuerreroUI.client.luau` (atributos `FuriaGuerrero`, `CombosGuerrero`) |
| Migración de ids | `MigracionesDatos` paso 7 (v7 → v8) |

## Reglas

- **Furia (0–100):** solo golpes del Guerrero que sacan vida (nunca ticks, golpes bloqueados ni aliados). 6 por golpe, +4 con crítico, tope 24 por segundo. Decae 5 por segundo tras 8 s sin golpear y fuera de combate. Se cobra en el mismo paso que la habilidad: dos pedidos no gastan la misma Furia.
- **Combos (0–5):** propios del Guerrero, separados de los del Asesino. Vencen a los 10 s. Los finalizadores (014, 026) consumen todos en el mismo paso.
- **Hemorragia:** el daño en el tiempo del motor, con nombre `HemorragiaGuerrero` y hasta 5 dosis por Guerrero. La detonación (029) extrae las propias del motor: no repite ticks ni detona dos veces.
- **Estados propios:** no se multiplican entre sí; vale el mayor. El Juramento de la Party sí se suma aparte. Renovar no suma duración.
- **Armas:** una mano (Espada, Daga). Doble arma = las Dagas Gemelas (`DagaDoble`): ataque ×0,9 de tiempo y habilita 015. **No hay armas a dos manos en el catálogo de ítems**, así que no hay modo a dos manos.
- **Jefes:** sin aturdir (008), penetración reducida (020, 028) y topes de daño (026: 8 %, 029: 6 % de la vida máxima).

## Ids viejos

| Viejo | Nuevo | Qué cambia |
| --- | --- | --- |
| Tajo | GUERRERO_001 | nada: mismos números, 1,5 s |
| GolpeBrutal | GUERRERO_002 | nada: 6 s, 15 maná |
| Torbellino | GUERRERO_003 | nada: 10 s, 20 maná |
| GritoGuerra | GUERRERO_004 | ahora solo la Party (antes cualquier aliado cerca) |

Barras, barras visuales y recargas largas migran en v8; talentos con los mismos ids.

## Matriz

| # | Nombre | Cat | Qué hace | Caso QA | Studio |
| --- | --- | --- | --- | --- | --- |
| 001 | Tajo | I | Daño físico; motor (histórica, 1,5 s) | GUE-001 | pendiente |
| 002 | Golpe Brutal | I | Daño físico fuerte; motor (6 s, 15 maná) | GUE-002 | pendiente |
| 003 | Torbellino | I | Área propia 10 studs; motor (10 s) | GUE-003 | pendiente |
| 004 | Grito de Guerra | I | +25 % ataque 8 s, solo Party (25 s) | GUE-004 | pendiente |
| 005 | Estocada Encadenada | I | Daño + 1 combo | GUE-005 | pendiente |
| 006 | Corte Desgarrante | I | Daño + 1 dosis de hemorragia | GUE-006 | pendiente |
| 007 | Paso Ofensivo | I | Desplazamiento seguro hasta 12 studs al objetivo | GUE-007 | pendiente |
| 008 | Corte Ascendente | I | Daño + aturdir 0,4 s (no a jefes) | GUE-008 | pendiente |
| 009 | Herida Profunda | II | 20 Furia: daño + 3 dosis | GUE-009 | pendiente |
| 010 | Frenesí de Acero | II | 10 s: ataque ×0,75 de tiempo, Furia ×1,5 | GUE-010 | pendiente |
| 011 | Barrido de Media Luna | II | Cono 120°, 10 studs, hasta 6 | GUE-011 | pendiente |
| 012 | Rompearmaduras | II | Daño + −20 % defensa 10 s | GUE-012 | pendiente |
| 013 | Embestida del Duelista | II | 10 Furia: carga y golpe al llegar | GUE-013 | pendiente |
| 014 | Remate Sangriento | II | Consume todos los combos: +40 % por combo | GUE-014 | pendiente |
| 015 | Cruce de Filos | II | Solo con Dagas Gemelas: 2 golpes | GUE-015 | pendiente |
| 016 | Golpe Interruptor | II | Daño + interrupción | GUE-016 | pendiente |
| 017 | Danza de los Filos | III | 40 Furia: 6 golpes alrededor | GUE-017 | pendiente |
| 018 | Furia Desatada | III | 15 s: daño ×1,2, ataque ×0,8, Furia ×1,5 | GUE-018 | pendiente |
| 019 | Tormenta de Sangre | III | 30 Furia: 4 pulsos, ≤2 dosis por objetivo | GUE-019 | pendiente |
| 020 | Ejecución Perforante | III | 30 Furia: penetra 40 % (20 % jefes) | GUE-020 | pendiente |
| 021 | Postura del Duelista Perfecto | III | 12 s: +15 % crítico, +1 combo | GUE-021 | pendiente |
| 022 | Remolino Devastador | III | 35 Furia: área 14 studs, empuje 6 | GUE-022 | pendiente |
| 023 | Quebrantahuesos | III | 20 Furia: daño + −40 % velocidad 6 s | GUE-023 | pendiente |
| 024 | Juramento de Acero | III | Party 12 s: daño físico ×1,15 (no se suma consigo) | GUE-024 | pendiente |
| 025 | Avatar del Berserker | IV | 20 s: daño ×1,35, Furia ×2, resiste interrupción | GUE-025 | pendiente |
| 026 | El Corte del Fin | IV | ≥50 Furia: gasta Furia y combos; tope 8 % vida de jefe | GUE-026 | pendiente |
| 027 | Tormenta de los Mil Filos | IV | 60 Furia: 10 pulsos, ≤3 dosis | GUE-027 | pendiente |
| 028 | Dominio Absoluto del Duelo | IV | Marca 15 s: penetración 30 %, crítico, +1 combo | GUE-028 | pendiente |
| 029 | Apocalipsis de Hemorragias | IV | 40 Furia: detona hemorragias propias una vez; tope 6 % jefe | GUE-029 | pendiente |
| 030 | El Legado del Primer Guerrero | IV | 20 s: daño ×1,3, +combo, +dosis, crítico | GUE-030 | pendiente |

`-Solo Guerrero` corre los 30 casos más GUE-00 (elección de clase) y GUE-31 (limpieza del HUD). La columna Studio se llena solo con una ejecución real.
