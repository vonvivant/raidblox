# Índice de la documentación

Esto es por dónde entrar según lo que estés haciendo.

## Si vas a diseñar en Studio

| | |
| --- | --- |
| [contratos-visuales.md](contratos-visuales.md) | **el principal.** Qué poner en el mundo, cómo etiquetarlo, qué atributos necesita, qué pasa si falta |
| [inventario-contenido.md](inventario-contenido.md) | qué contenido existe y con qué números *(generado)* |
| [npcs-matriz.md](npcs-matriz.md) | los 40 NPC (39 del pedido original + el Gran Maestro Invocador), su oficio y su estado *(generado)* |
| [respaldos-visuales.md](respaldos-visuales.md) | cómo respaldar mapas, modelos y materiales. **Prioridad** |
| [registro-places.md](registro-places.md) | qué place existe, está configurado, sincronizado y probado |
| [instalacion.md](instalacion.md) | instalar, sincronizar y la guía de pruebas en Studio paso a paso |
| [plan-interfaces.md](plan-interfaces.md) | las tres opciones para que diseñes las pantallas |
| [tareas-studio.md](tareas-studio.md) | **lo que hace falta de tus manos**, paso a paso |
| [auditoria-workspace.md](auditoria-workspace.md) | cómo correr la auditoría del mundo desde Studio |
| [convenciones-nombres.md](convenciones-nombres.md) | cómo nombrar lo que colocás, y por qué el software no lee esos nombres |
| [placeholders.md](placeholders.md) | modelos provisionales y cómo reemplazar su apariencia |

## Si vas a programar

| | |
| --- | --- |
| [arquitectura.md](arquitectura.md) | cómo está armado el juego |
| [auditoria-arquitectura.md](auditoria-arquitectura.md) | la auditoría completa del 05/12, con el plan por etapas |
| [deuda-tecnica.md](deuda-tecnica.md) | lo que está a medias, lo que tiene filo, **las trampas del entorno** y los invariantes verificados |
| [roadmap.md](roadmap.md) | decisiones con su motivo y la cola de trabajo |
| [red-y-seguridad.md](red-y-seguridad.md) | el puente de red, el anti-cheat y las superficies de ataque |
| [datos.md](datos.md) | el esquema del perfil, las migraciones y el guardado |
| [`../tools/README.md`](../tools/README.md) | el portón de calidad: `./tools/verificar.sh` |
| [`../CHANGELOG.md`](../CHANGELOG.md) | qué cambió, y qué está en una rama sin fusionar |
| estado-git.md | rama, commit, PR y sello de versión. **No está en el repo**: generalo con `./tools/estado.sh` |

Antes de escribir un sistema nuevo, las trampas del entorno de `deuda-tecnica.md` ahorran más tiempo que cualquier
otra cosa de esta lista: cada una nació de un bug que ya pasó.

## Planes pendientes de aprobación

| | |
| --- | --- |
| [plan-maestro.md](plan-maestro.md) | **el plan completo**: etapas B a J, dependencias, riesgos y orden |
| [plan-migracion-neutral.md](plan-migracion-neutral.md) | Violeta → Neutral: migración de datos, Teams, PvP y pruebas |
| [convenciones-nombres.md](convenciones-nombres.md) | la gramática de nombres técnicos |
| [placeholders.md](placeholders.md) | arquitectura de modelos provisionales y definitivos |
| [rojo-sincronizacion.md](rojo-sincronizacion.md) | riesgos de sincronización y la configuración propuesta |
| [plan-interfaces.md](plan-interfaces.md) | quién es dueño de las pantallas |

## Por sistema

**Combate y progresión:** [combate.md](combate.md) · [talentos.md](talentos.md) · [razas.md](razas.md) ·
[misiones.md](misiones.md) · [progresion-social.md](progresion-social.md) · [mazmorras.md](mazmorras.md)

**Clases:** [asesino.md](asesino.md) · [arquero.md](arquero.md) · [summoner.md](summoner.md) ·
[bardo-bufon.md](bardo-bufon.md) · [mago-elemental.md](mago-elemental.md) · [paladin.md](paladin.md) ·
[geometra.md](geometra.md) · [archimago.md](archimago.md) · [guerrero.md](guerrero.md) · [profeta.md](profeta.md)

**QA y validación:** [qa-paladin-studio.md](qa-paladin-studio.md) (el Paladín ejecutado en el motor de Roblox,
19/12, con [`tools/qa-studio`](../tools/qa-studio/README.md)) · [qa-asesino.md](qa-asesino.md) (matriz y
procedimiento; sin ejecutar)

**Históricos** (superados, se conservan por el razonamiento): [auditoria-asesino.md](auditoria-asesino.md) ·
[plan-correcciones-gameplay.md](plan-correcciones-gameplay.md)

**Economía:** [economia.md](economia.md) · [gemas-joyeria.md](gemas-joyeria.md) · [vfx.md](vfx.md) · [forja.md](forja.md) · [chatarrero.md](chatarrero.md) ·
[consumibles.md](consumibles.md) · [vault.md](vault.md) · [monetizacion.md](monetizacion.md)

**Mundo:** [zonas.md](zonas.md) · [exploracion.md](exploracion.md) · [rutas.md](rutas.md) ·
[parcelas.md](parcelas.md) · [npcs.md](npcs.md)

**PvP y social:** [bandos.md](bandos.md) · [arenas.md](arenas.md) · [asedios.md](asedios.md) ·
[guerra-arquitectos.md](guerra-arquitectos.md) · [hermandades.md](hermandades.md) · [grupos.md](grupos.md) ·
[voz.md](voz.md)

**Cosmética e interfaz:** [interfaz.md](interfaz.md) · [cosmeticos.md](cosmeticos.md) ·
[personalizador.md](personalizador.md) · [juegos.md](juegos.md)

## Documentos generados

No se editan a mano. Los regenera `./tools/verificar.sh`, que falla si quedaron viejos:

| Documento | Lo genera |
| --- | --- |
| [npcs-matriz.md](npcs-matriz.md) | `python3 tests/matriz.py` |
| [inventario-contenido.md](inventario-contenido.md) | `python3 tests/inventario.py` |
| [inventario-workspace.md](inventario-workspace.md) | el auditor en Studio + `tools/importar-inventario.py`. **Todavía no existe:** nadie corrió la auditoría |
| `docs/estado-git.md` | `./tools/estado.sh` — no se commitea: sería viejo en cuanto se commiteara |
