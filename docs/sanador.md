# Sanador

La clase conserva la clave de perfil `Healer`. El HUD y el selector muestran «Sanador». Las 30 técnicas están disponibles en el catálogo sin requisitos de arma o composición de Party. El HUD compartido ofrece 16 tarjetas iniciales, cuatro por categoría. Los identificadores de las primeras cuatro técnicas se conservan para perfiles, tarjetas y recargas existentes.

Los números nuevos son provisionales hasta medir rendimiento, costes y tiempos en el motor. Las recargas de categorías II, III y IV son exactas y se guardan con el mecanismo de recargas largas de combate. Las de categoría I usan las reglas normales. Las 30 técnicas conservan el estado **Implementado sin verificar** hasta contar con evidencia en Studio de su comportamiento completo.

## Catálogo y criterios de prueba

El coste está expresado en maná, la recarga y el casteo en segundos y el alcance en studs. En áreas centradas en quien lanza se indica el radio. Los campos muestran alcance de colocación y radio, en ese orden. «Vivo» exige un personaje y combatiente vigentes. El tamaño efectivo queda limitado por la Party configurada.

| Referencia | SkillId y nombre | Categoría | Coste | Recarga | Objetivo y alcance | Casteo | Efecto y magnitud base | Manejador | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| HEALER_001 | `Castigo` · Castigo | 1 | 3 | 2,5 | Enemigo · 35 | 0 | Rayo de luz que daña a un enemigo. 8 + 0,6 × Poder | `Motor` | Implementado sin verificar |
| HEALER_002 | `Sanar` · Sanar | 1 | 15 | 2 | Propio o Party · 40 | 1,2 | Cura directa sobre vos o un miembro de tu Party. 25 + 1,4 × Poder | `HE_Cura` | Implementado sin verificar |
| HEALER_003 | `Renovar` · Renovar | 1 | 15 | 3 | Propio o Party · 40 | 0 | Cura en cinco pulsos cada 2 s. 6 + 0,4 × Poder · 5 pulsos cada 2 s | `HE_HoT` | Implementado sin verificar |
| HEALER_004 | `Plegaria` · Plegaria | 1 | 40 | 3 | Party viva · 25 | 1,5 | Cura a tu Party cercana. 20 + 1 × Poder · hasta 6 según Party | `HE_CuraGrupo` | Implementado sin verificar |
| HEALER_005 | `HEALER_005` · Toque de Pureza | 1 | 9 | 3 | Propio o Party · 35 | 0 | Quita un debilitamiento menor elegible. nivel 1, 1 por objetivo | `HE_Disipar` | Implementado sin verificar |
| HEALER_006 | `HEALER_006` · Alivio Espiritual | 1 | 22 | 3 | Propio o Party · 35 | 0 | Cura de emergencia instantánea. 18 + 0,85 × Poder | `HE_Cura` | Implementado sin verificar |
| HEALER_007 | `HEALER_007` · Rezo Reconfortante | 1 | 12 | 2,5 | Propio o Party · 35 | 0 | Curación corta en tres pulsos. 4 + 0,25 × Poder · 3 pulsos cada 1 s | `HE_HoT` | Implementado sin verificar |
| HEALER_008 | `HEALER_008` · Chispa de Maná | 1 | 11 | 3 | Propio o Party · 35 | 0 | Restaura una cantidad pequeña de maná. 8 MP | `HE_Mana` | Implementado sin verificar |
| HEALER_009 | `HEALER_009` · Onda de Sanación Mayor | 2 | 45 | 120 | Party viva · 30 | 1,4 | Cura a los compañeros con menos vida proporcional. 45 + 1,5 × Poder · hasta 4 según Party | `HE_CuraGrupo` | Implementado sin verificar |
| HEALER_010 | `HEALER_010` · Fuente de Maná | 2 | 38 | 120 | Campo · 35 / 17 | 1 | Campo que recupera maná en pulsos acotados. 7 MP · 6 pulsos cada 2 s · tope total 100 · tope 24 por pulso · hasta 6 según Party | `HE_Zona` | Implementado sin verificar |
| HEALER_011 | `HEALER_011` · Purificación de Grupo | 2 | 35 | 120 | Party viva · 28 | 0 | Disipa debilitamientos menores y avanzados en tu Party. nivel 2, 2 por objetivo · hasta 4 según Party | `HE_DisiparGrupo` | Implementado sin verificar |
| HEALER_012 | `HEALER_012` · Marca de Rejuvenecimiento | 2 | 32 | 120 | Propio o Party · 40 | 0 | Curación reforzada durante 12 s. 13 + 0,6 × Poder · 6 pulsos cada 2 s | `HE_HoT` | Implementado sin verificar |
| HEALER_013 | `HEALER_013` · Sacrificio de Esencia | 2 | 10 | 120 | Otro miembro de Party · 35 | 0 | Transfiere parte de tu maná real a un compañero. 30 MP | `HE_Transferir` | Implementado sin verificar |
| HEALER_014 | `HEALER_014` · Resucitación Milagrosa | 2 | 50 | 120 | Caído seleccionado · 35 | 2,6 | Devuelve a la vida al compañero caído seleccionado. 35 % de PV máximo · 20 % de MP al volver · hasta 1 según Party | `HE_Resucitar` | Implementado sin verificar |
| HEALER_015 | `HEALER_015` · Escudo Reparador | 2 | 30 | 120 | Propio o Party · 38 | 0 | Absorbe daño hasta agotar el escudo o su duración. 30 + 0,7 × Poder · 25 % de PV máximo · 8 s | `HE_Escudo` | Implementado sin verificar |
| HEALER_016 | `HEALER_016` · Círculo de Recuperación | 2 | 42 | 120 | Campo · 35 / 17 | 1 | Cura en pulsos a tu Party dentro del círculo. 9 + 0,4 × Poder · 5 pulsos cada 2 s · tope total 350 · hasta 6 según Party | `HE_Zona` | Implementado sin verificar |
| HEALER_017 | `HEALER_017` · Oleada de Vida | 3 | 60 | 600 | Party viva · 35 | 1,6 | Curación potente para toda la Party cercana. 75 + 1,7 × Poder · hasta 6 según Party | `HE_CuraGrupo` | Implementado sin verificar |
| HEALER_018 | `HEALER_018` · Manantial de Maná | 3 | 50 | 600 | Party viva · 33 | 0 | Restaura maná de varios compañeros con un presupuesto común. 26 MP · tope total 115 · hasta 6 según Party | `HE_ManaGrupo` | Implementado sin verificar |
| HEALER_019 | `HEALER_019` · Purificación Superior | 3 | 38 | 600 | Propio o Party · 40 | 0 | Disipa efectos superiores elegibles en un compañero. nivel 3, 3 por objetivo | `HE_Disipar` | Implementado sin verificar |
| HEALER_020 | `HEALER_020` · Vínculo de Sanación | 3 | 42 | 600 | Party viva · 32 | 0 | Distribuye parte de tus curas efectivas entre compañeros enlazados. 14 s · tope total 135 · tope 36 por s · factor 0,25 · hasta 3 según Party | `HE_Vinculo` | Implementado sin verificar |
| HEALER_021 | `HEALER_021` · Santuario Vital | 3 | 52 | 600 | Campo · 38 / 20 | 1 | Cura y resiste debilitamientos elegibles dentro del santuario. 13 + 0,5 × Poder · 7 pulsos cada 2 s · nivel 2 · tope total 580 · factor 0,3 · hasta 6 según Party | `HE_Zona` | Implementado sin verificar |
| HEALER_022 | `HEALER_022` · Último Aliento | 3 | 46 | 600 | Propio o Party · 38 | 0 | Impide una caída por daño letal mientras la protección siga activa. 18 % de PV máximo · 12 s | `HE_Prevencion` | Implementado sin verificar |
| HEALER_023 | `HEALER_023` · Oración de Emergencia | 3 | 48 | 600 | Propio o Party · 42 | 0,8 | Curación intensa para un aliado con vida crítica. 86 + 1,85 × Poder · 30 % de PV máximo | `HE_CuraCritica` | Implementado sin verificar |
| HEALER_024 | `HEALER_024` · Bendición de la Aurora | 3 | 47 | 600 | Party viva · 32 | 0 | Mejora la sanación recibida y la regeneración de maná. 1.25 MP · 16 s · factor 1,15 · hasta 6 según Party | `HE_Aura` | Implementado sin verificar |
| HEALER_025 | `HEALER_025` · Avatar de la Gracia | 4 | 50 | 1200 | Propio · 0 | 0 | Potencia tu apoyo, tu casteo y la resistencia a interrupciones elegibles. 1.2 MP · 22 s · nivel 2 · factor 1,25 · casteo ×1,2 | `HE_Avatar` | Implementado sin verificar |
| HEALER_026 | `HEALER_026` · Resurrección Masiva de Party | 4 | 85 | 1200 | Caídos de Party · 40 | 3,2 | Intenta devolver a la vida a hasta cinco compañeros caídos. 45 % de PV máximo · 25 % de MP al volver · hasta 5 según Party | `HE_Resucitar` | Implementado sin verificar |
| HEALER_027 | `HEALER_027` · Milagro de Restauración Plena | 4 | 85 | 1200 | Party viva · 37 | 1,4 | Restaura hasta el máximo de vida a los integrantes vivos cerca. hasta 6 según Party | `HE_Plena` | Implementado sin verificar |
| HEALER_028 | `HEALER_028` · Paraíso de Rejuvenecimiento | 4 | 80 | 1200 | Campo · 42 / 24 | 1,4 | Campo de curación, maná y purificación selectiva. 18 + 0,65 × Poder · 9 MP · 8 pulsos cada 2 s · nivel 2, 1 por objetivo · tope total 900 · tope de MP 165 · tope 36 por pulso · hasta 6 según Party | `HE_Zona` | Implementado sin verificar |
| HEALER_029 | `HEALER_029` · Manto de la Vida Eterna | 4 | 82 | 1200 | Party viva · 36 | 0 | Protege una vez a cada integrante elegible contra daño letal. 20 % de PV máximo · 14 s · hasta 6 según Party | `HE_PrevencionGrupo` | Implementado sin verificar |
| HEALER_030 | `HEALER_030` · El Legado del Primer Sanador | 4 | 88 | 1200 | Party viva · 36 | 1,2 | Bendición de Party con curación, maná, escudo, purificación y mitigación. 28 + 0,45 × Poder · 1.3 MP · 20 % de PV máximo · 18 s · nivel 3, 1 por objetivo · factor 1,18 · hasta 6 según Party | `HE_Legado` | Implementado sin verificar |

## Objetivos, efectos y cobro

- Castigo usa el daño mágico común y exige un enemigo elegible en la misma instancia. El soporte individual acepta el propio personaje o un miembro vigente de Party. Un objetivo explícito inválido se rechaza antes del cobro. El motor vuelve a resolver el objetivo y la condición de Oración de Emergencia al terminar el casteo.
- Las áreas de Party usan bandos y restricciones PvP del servidor. Su prioridad es menor proporción de vida o maná, según la técnica, con `UserId` como desempate. Los campos tienen una posición validada y usan los pulsos de `ZonasCombate`. En cada pulso se verifica instancia, alcance, línea de visión y pertenencia. El Santuario solo reduce la duración de debilitamientos **elegibles** aplicados mientras el aliado está dentro. Los controles protegidos siguen con sus reglas.
- `CombatManager.Curar` acota la sanación a la vida faltante y al presupuesto aplicable, emite el efecto y notifica una vez a la ruta de amenaza por cura efectiva. La cura puede hacer crítico en los casos configurados. El Vínculo reparte una fracción de las curas elegibles sin volver a propagar el resultado.
- Renovar, Rezo y Marca reinician su propio calendario desde el recasteo. Cada uno espera su intervalo inicial. Distintas fuentes y técnicas conviven hasta seis efectos por objetivo. La potencia base se captura al lanzar. Avatar se evalúa al aplicar el pulso. Los HoTs se invalidan al perder el personaje, la clase, la Party o la instancia.
- La restauración y transferencia comprueban el tipo de recurso real. Chispa devuelve menos que su coste incluso con Avatar. Sacrificio cobra la activación y cede únicamente lo que cabe y puede pagar el lanzador. El débito y el crédito se aplican juntos antes de sincronizar ambos saldos. El libro de cobros existente compensa un rechazo que llegue después del cobro mediante la secuencia de esa ejecución.
- Disipación por nivel con permiso explícito y orden de aplicación. Toxina y Lentitud marcadas son menores, Quemadura, Toxina elemental y Sangrado invocado son avanzados, y las marcas necróticas, el aura de defensa reducida marcada y el silencio registrado del Arquero son superiores. El rango Raid Boss protege el efecto al aplicarlo. Se preservan estados sin metadata, efectos positivos, aturdimientos, controles de encuentro y rendimientos decrecientes. La purificación histórica de otras clases conserva sus reglas.
- Escudo Reparador y Legado usan la absorción central. Una versión menor o igual conserva el escudo activo sin extenderlo. Las auras del Sanador eligen la mayor mejora de cada factor o la mayor mitigación y quedan acotadas mientras el receptor sea elegible y siga al alcance. Avatar acorta casteos y puede resistir interrupciones directas dentro del tope. La protección de Último Aliento y Manto ocupa un solo estado por destinatario, entra en el orden de registro del motor y se consume antes de llegar a cero. Tras activarse abre una ventana de 20 s contra una segunda prevención.
- Resucitación Milagrosa identifica al caído de Party por selección del marco. Resurrección Masiva busca en el servidor hasta cinco elegibles, con el límite real de Party menos el lanzador. Ambas reservan el `DeathId` central durante el casteo y entregan cada token a la operación del coordinador. Cada callback cuenta una vez. Con cero éxitos se devuelve el cobro si la secuencia sigue vigente. Con éxito parcial o total se mantiene el coste. La máquina compartida decide la revivibilidad, la ventana, la generación y el resultado de cada carga.

## Marcos y controles

Los marcos compartidos muestran nombre, profesión, vida, recurso, caída y estados con su tiempo restante. La vida y el recurso provienen del personaje y los atributos que sincroniza el servidor. Los estados disipables indican su nivel. El coordinador envía el plazo de caída solo a la Party. Ese plazo es informativo. Ayuda a elegir al compañero y no concede la resurrección.

Elegí un compañero con clic o toque. En mando, **R1 + ↓** enfoca los marcos, la cruceta desplaza el foco, **A** elige y **B** cancela el foco. Volver a activar el mismo marco limpia la selección. Elegir un objetivo en el mundo vuelve al targeting normal. Las zonas toman el punto de mira si está disponible y, si falta, se colocan alrededor del Sanador. El HUD general conserva los controles de las barras y las notificaciones del servidor.

## Verificación

| Entorno | Resultado del 21/12/2026 | Evidencia |
| --- | --- | --- |
| Local | 1.150 pruebas en 85 archivos y 26 reglas estáticas aprobadas. El tipado estricto y el armado con Rojo pasaron. | `tests/run.py`, `tests/estaticas.py`, `luau-lsp`, `rojo build`. |
| Studio individual | 10 aprobados, 0 fallas y 0 errores de ejecución de la suite. | Casos `HE-ARR` a `HE-022`, informe `informe-paladin-20261221-225849.txt`. |
| Studio con cinco clientes | 11 aprobados y 0 fallas. | Casos `MP-JUG`, `MP-00` y `HE-MP-00` a `HE-MP-08`, informe `informe-multi-20261221-230722.txt`. |

El verificador integral en Windows encontró los mismos 31 avisos de Selene que la base, y su autoprueba de Bash quedó bloqueada al lanzar WSL. StyLua pasó al comprobar la copia con finales de línea LF.

- Las pruebas de Luau ejecutan el catálogo, la prioridad y los presupuestos, el cierre asíncrono y los manejadores del servidor con dependencias controladas. Los casos cubren objetivos inválidos, cambio de instancia durante casteo, HoTs, transferencia, compatibilidad con stamina, disipación selectiva, protección letal y reserva simultánea de resurrección.
- La suite `-Solo Sanador` del [place temporal](../tools/qa-studio/README.md) usa el cliente real para Castigo, Sanar, Renovar, Toque de Pureza, Escudo Reparador y Último Aliento.
- El servidor local de cinco clientes verificó la salida de un campo, el objetivo fuera de Party, la restauración de recursos compatibles, la visibilidad del plazo, dos Sanadores que compiten por una reserva y el éxito parcial de resurrección. Quedan por verificar las carreras entre clases, la derrota o desconexión, la separación entre instancias y la ventana de prevención compartida. Probar con entradas reales de mouse, pantallas táctiles y mando. Medir cifras, caducidad visual y persistencia de recargas entre sesiones en un entorno de prueba autorizado.

**Producción: NO-GO.**