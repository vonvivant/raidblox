# Profeta (antes Buffer)

Orden del 25/12 («RAIDBLOX_PROFETA_PROMPT_IMPLEMENTACION_FINAL»). El Profeta es el Buffer renombrado, no una clase más:
- **Rol:** Maestro de Auras y Oráculo. Potencia por bendiciones individuales, auras largas y profecías de Party.
- **Lo que no hace:** transferir ni dar maná a otros (eso es del Arcanista), revivir, prevenir la muerte ni usar Fe (Paladín), tótems (Chamán), cantos (Bardo).
- **Estadísticas y amenaza:** las del Buffer, sin cambios.

## Archivos

| Qué | Dónde |
| --- | --- |
| Catálogo (30, 8/8/8/6) y mapa de ids viejos | `ReplicatedStorage/Configs/ProfetaConfig.luau` |
| Números, familias, topes y whitelists | `ReplicatedStorage/Configs/ProfetaBalanceConfig.luau` |
| Cuentas puras (StrongestWins, overlay, Pacto, costo, Legado, targeting) | `ReplicatedStorage/Modules/ReglasProfeta.luau` |
| Aplicaciones, targeting, legendarias y modificadores | `ServerScriptService/Systems/Combate/ProfetaManager.luau` |
| Alias de clase y de habilidades | `ClassConfig.Canonica` (`Buffer` → `Profeta`), `ClassConfig.HabilidadCanonica` |
| Migración del perfil v8 → v9 | `MigracionesDatos` paso 8 |

## Migración Buffer → Profeta (datos v9)

- Alias exacto `"Buffer"` → `"Profeta"`. El Buffer del Summoner (`InvocarBuffer`, `AuraBuffer`, `BufferBase`), `buffer` y cualquier otro uso de la palabra no se tocan.
- Clase, barras, barras visuales y recargas largas pasan a los ids nuevos con las reglas del Archimago: no pisa barras canónicas, llena huecos sin duplicar, guarda lo que no entra en `_Legado_Buffer`, vale la recarga más tardía y descarta lo corrupto. Idempotente.
- Talentos: el árbol del Buffer es el del Profeta, con los mismos ids, apuntando a las habilidades nuevas.

| Viejo | Nuevo | Qué cambia (decisión de la orden) |
| --- | --- | --- |
| GolpeRunico | PROFETA_001 | recarga 1,5 → 2 s; mismo daño, costo y alcance |
| AuraFuerza | PROFETA_009 | +20 % igual; 12 s → 10 min de duración, recarga 20 → 120 s |
| AuraProteccion | PROFETA_010 | +25 % igual; 12 s → 10 min, recarga 20 → 120 s |
| Inspiracion | PROFETA_011 | +30 % y cura 10 + 0,5 × Poder igual; 10 → 45 s, recarga 30 → 120 s |

## Reglas implementadas

- **Aplicaciones:** cada bendición es una aplicación por (habilidad, emisor) sobre el receptor, con vencimiento absoluto, linaje y overlay. Renovar no suma duración ni magnitud.
- **Stacking (StrongestWins por familia):** dentro del Profeta vale la más fuerte de cada familia. Ejemplo: Fuerza, Aura de Fuerza, Supremacía y Victoria dan +35 % de ataque, no +100 %. Si vence la fuerte, vuelve la inferior con su vencimiento original. Entre profesiones, el motor suma cada módulo y aplica sus topes (crítico, esquiva, velocidad, costo, vida).
- **Receptores (política «aura aplicada»):** el Profeta y su Party vivos, en la misma instancia y dentro del radio AL LANZAR.
  - Salir del radio no la quita; entrar después o sumarse a la Party no la da.
  - La muerte del receptor la quita y no vuelve.
  - La muerte del emisor solo quita su Avatar.
  - Si el emisor se va, cambia de clase o sale de la Party, o el receptor sale de la Party o de la instancia, se quita en la revisión siguiente (cada 0,5 s).
- **Bendiciones individuales (002–008):** un objetivo explícito válido se respeta; uno inválido (enemigo, fuera de la Party, lejos) se rechaza sin gastar.
  - Sin selección, elige el servidor: primero a quien le falta el efecto, después por necesidad (físico, mágico, herido o defensor), menos duración restante, más cerca y UserId.
  - Solo, cae en el Profeta.
- **Maná:**
  - Las regeneraciones de 013/020/028/030 solo valen para el emisor.
  - Los descuentos de costo (013/028/030 y el Avatar) son modificadores de lanzamiento: vale el mayor, con tope del 50 %. Nunca tocan la Transferencia del Arcanista (`ARC_Transferir`, que cobra aparte) ni lo que es gratis.
- **Vida máxima:** conserva la vida absoluta (50/100 pasa a 50/110), sin curar al subir ni al renovar. Es un factor nuevo del motor (`VidaMaximaAbsoluta`); la Sinfonía del Bardo sigue conservando el porcentaje.
- **Motor (genérico, apagado para las demás clases):** se agregaron `Precision`, `Esquiva`, `RegenVida`, `ResistenciaElemental`, `DuracionControl`, `CuraHecha`, `VidaMaximaAbsoluta` y `ImpactoEnCurso`.
  - **Precisión:** resta a la falla por nivel y a la esquiva, nunca más de la mitad de cada una.
  - **Resistencia elemental extra:** nunca llega a la inmunidad (tope 0,9).
  - **Regeneración de vida:** es la natural fuera de combate (la única que tiene el motor).
- **Daño final (022):** un solo factor por golpe, nunca sobre reflejos.
- **Control (023):** −15 % de duración de aturdir, inmovilizar y silenciar. No se suma con la protección de la Purificación.
- **Purificación (021):** quita hasta 3 debuffs disipables por receptor con la disipación selectiva del motor, en orden de aplicación. No toca jefes ni no disipables. Los nuevos debuffs disipables duran ×0,75 durante 30 s.
- **Avatar (025):**
  - Las bendiciones nuevas de la whitelist valen ×1,25 relativo (+15 → +18,75) hasta que termina, y llegan ×1,5 más lejos.
  - Quien solo alcanzó por el alcance extra la pierde al terminar el Avatar.
  - Las habilidades de soporte propias cuestan −50 %.
  - No toca auras largas ni legendarias.
- **Pacto (029):** a las bendiciones ordinarias de la Party les suma el 50 % de lo que les queda, con tope de 1,5 × su duración base. Una vez por linaje (renovar no lo devuelve). Las protege 30 s de la disipación ordinaria (`ProfetaManager.Disipar`). No toca auras largas, legendarias ni el Avatar.
  - Hoy ningún sistema disipa buffs positivos, así que la protección solo se ejercita en la QA.
- **Legado (030):** un perfil por receptor, sin buffs temporales:
  - defensivo, por rol Defensor o amenaza mayor a 1;
  - soporte, por rol de sanador, apoyo o soporte;
  - físico o mágico, por ataque contra poder;
  - híbrido 50/50 si la diferencia es ≤ 0,10 y las dos pasan 0,35.

  Nunca da los cuatro paquetes. Un solo Legado por receptor.

## Bendiciones de 10 minutos (031–062, pedido del 25/12)

Estilo Lineage 2, en una categoría V sin barra propia: se ponen en las barras 2 a 6 y se ven en K.
- **A quién:** sin selección, a vos y tu Party (40 studs). Con una selección válida (vos o cualquier jugador aliado, misma instancia, 40 studs), solo a ese. Un enemigo seleccionado se rechaza sin gastar.
- **Reglas:** duran 10 min, recarga 4 s, sin acumular (vale la más fuerte por familia, como las demás).
- **Excluyentes:** Greater Might y Greater Shield se excluyen entre sí.
- **Berserker Spirit:** resta 10 % de defensa (física y mágica: el motor no tiene un debuff negativo por escuela) y 4 pp de evasión.
- **Ninguna entra en el Avatar ni en el Pacto.**

| # | Nombre | Efecto (provisional) |
| --- | --- | --- |
| 031 | Might | +15 % ataque |
| 032 | Shield | +15 % defensa física |
| 033 | Wind Walk | +20 % movimiento |
| 034 | Concentration | 30 % de no cortar el casteo |
| 035 | Focus | +5 pp crítico físico |
| 036 | Mental Shield | 40 % de resistir Dormir, Miedo e Inmovilizar |
| 037 | Kiss of Eva | doble de aire bajo el agua |
| 038 | Regeneration | +20 % regeneración de vida |
| 039 | Resist Aqua | +15 % resistencia al agua |
| 040 | Acumen | +20 % casteo |
| 041 | Haste | +20 % velocidad de ataque |
| 042 | Death Whisper | +30 % daño crítico |
| 043 | Guidance | +8 pp precisión |
| 044 | Bless the Body | +15 % vida máxima (no cura) |
| 045 | Bless the Soul | +15 % maná máximo (no da maná) |
| 046 | Berserker Spirit | +8 % ataque, +16 % poder, +8 % ataque/casteo/movimiento; −10 % defensa, −4 pp evasión |
| 047 | Magic Barrier | +20 % defensa mágica |
| 048 | Agility | +4 pp evasión |
| 049 | Invigor | −30 % daño de sangrado |
| 050 | Vitalize | cura 30 + Poder y quita veneno y sangrado (recarga 10 s) |
| 051 | Return | 5 s de casteo, al punto de aparición neutral más cercano; solo en el mundo abierto y fuera de combate (recarga 60 s) |
| 052 | Resist Fire | +15 % fuego |
| 053 | Resist Wind | +15 % viento |
| 054 | Resist Poison | +15 % veneno |
| 055 | Resist Shock | −30 % duración de aturdimientos |
| 056 | Holy Weapon | golpes físicos de elemento Sagrado |
| 057 | Greater Might | +25 % ataque (excluye 058) |
| 058 | Greater Shield | +25 % defensa física (excluye 057) |
| 059 | Elemental Protection | +10 % fuego, agua, viento y tierra |
| 060 | Arcane Protection | −20 % duración de debuffs; la mitad de lo que te disipen |
| 061 | Divine Protection | +15 % Sagrado y Oscuridad |
| 062 | Counter Critical | −30 % daño crítico recibido; un golpe ≥ 10 % de la vida dobla tu daño crítico 8 s |

**Lo mínimo nuevo que pedían** (genérico, apagado sin el Profeta):
- **Dormir y Miedo:** usan el estado del aturdimiento; Dormir se corta con el primer daño.
- **Resistencia mental.**
- **Daño crítico y defensa contra críticos.**
- **Elemento del arma**, con los elementos nuevos Sagrado y Oscuridad.
- **Duración de control por tipo.**
- **Quitar daños en el tiempo.**
- **Respiración bajo el agua** (`Systems/Respiracion`, con su barra):
  - 30 s de aire con la cabeza en el agua del terreno;
  - sin aire, 10 % de la vida por segundo.

  Esto vale para todos los jugadores.
- Hoy ninguna habilidad duerme ni asusta: el estado existe para cuando se use.

## Íconos y ventana de buffs recibidos

- **62 íconos** dibujados en vector: `tools/iconos/render.py` y `catalogo.py`, con cairo a 256 px, reducidos a 64 px.
  - Tienen volumen, brillo, sombra y marco por categoría; las legendarias llevan gemas.
  - Los png y un atlas están en `assets/iconos-profeta`.
- **Cómo llegan al juego:** `tools/iconos/embeber.py` mete sus píxeles en `Modules/IconosDatos`, y el cliente los arma con EditableImage, sin subir nada.
  - En un juego **publicado**, EditableImage necesita la opción de las APIs de imagen y un dueño con ID verificada.
  - Si no está, se ven los íconos simples.
  - La otra salida es subir `atlas-64.png`.
- **Dónde se ven:** en la ventana K, en las tarjetas de las barras y en la **ventana de buffs recibidos** (`BuffsRecibidosUI`).
  - La ventana tiene ícono y tiempo de cada efecto que tenés, de cualquier fuente.
  - Muestra el nombre al pasar el mouse o tocar, y se arrastra por el título.
- **Studio `-Solo Profeta`:** 67/67, con la ventana (3 buffs con su ícono) y 19 íconos armados con píxeles. Regresión del motor (Paladín de un jugador): 156/0, igual que la línea base.

## Provisional (no aprobado expresamente)

Costos propuestos, topes del Profeta (descuento 50 %, mitigación 30 %, precisión 0,25, evasión 0,15, vida 30 %), nivel de disipación 3, umbrales del Legado, pesos del targeting, la regla de precisión del motor y la política «aura aplicada».

## Matriz

| # | Nombre | Cat | Recarga | Objetivo | Caso QA | Studio |
| --- | --- | --- | --- | --- | --- | --- |
| 001 | Golpe Rúnico | I | 2–3 s | enemigo | PRO-001 | aprobado (un jugador) |
| 002 | Bendición de Fuerza | I | 2–3 s | self / Party (manual o inteligente, 40 studs) | PRO-002 | aprobado (un jugador) |
| 003 | Bendición de Sabiduría | I | 2–3 s | self / Party (manual o inteligente, 40 studs) | PRO-003 | aprobado (un jugador) |
| 004 | Bendición de Fortaleza | I | 2–3 s | self / Party (manual o inteligente, 40 studs) | PRO-004 | aprobado (un jugador) |
| 005 | Bendición de Resistencia Mágica | I | 2–3 s | self / Party (manual o inteligente, 40 studs) | PRO-005 | aprobado (un jugador) |
| 006 | Bendición de Agilidad | I | 2–3 s | self / Party (manual o inteligente, 40 studs) | PRO-006 | aprobado (un jugador) |
| 007 | Bendición de Precisión | I | 2–3 s | self / Party (manual o inteligente, 40 studs) | PRO-007 | aprobado (un jugador) |
| 008 | Bendición de Vitalidad | I | 2–3 s | self / Party (manual o inteligente, 40 studs) | PRO-008 | aprobado (un jugador) |
| 009 | Aura de Fuerza | II | 120 s | emisor + Party en radio (snapshot) | PRO-009 | aprobado (un jugador) |
| 010 | Aura de Protección | II | 120 s | emisor + Party en radio (snapshot) | PRO-010 | aprobado (un jugador) |
| 011 | Inspiración | II | 120 s | emisor + Party en radio (snapshot) | PRO-011 | aprobado (un jugador) |
| 012 | Aura de Celeridad | II | 120 s | emisor + Party en radio (snapshot) | PRO-012 | aprobado (un jugador) |
| 013 | Aura de Concentración | II | 120 s | emisor + Party en radio (snapshot) | PRO-013 | aprobado (un jugador) |
| 014 | Aura de Resistencia Elemental | II | 120 s | emisor + Party en radio (snapshot) | PRO-014 | aprobado (un jugador) |
| 015 | Bendición del Guerrero | II | 120 s | emisor + Party en radio (snapshot) | PRO-015 | aprobado (un jugador) |
| 016 | Bendición del Hechicero | II | 120 s | emisor + Party en radio (snapshot) | PRO-016 | aprobado (un jugador) |
| 017 | Aura de Supremacía Física | III | 600 s | emisor + Party en radio (snapshot) | PRO-017 | aprobado (un jugador) |
| 018 | Aura de Supremacía Arcana | III | 600 s | emisor + Party en radio (snapshot) | PRO-018 | aprobado (un jugador) |
| 019 | Aura de la Fortaleza Eterna | III | 600 s | emisor + Party en radio (snapshot) | PRO-019 | aprobado (un jugador) |
| 020 | Aura de Renovación Espiritual | III | 600 s | emisor + Party en radio (snapshot) | PRO-020 | aprobado (un jugador) |
| 021 | Purificación Colectiva | III | 600 s | emisor + Party en radio (snapshot) | PRO-021 | aprobado (un jugador) |
| 022 | Consagración de Batalla | III | 600 s | emisor + Party en radio (snapshot) | PRO-022 | aprobado (un jugador) |
| 023 | Profecía de Supervivencia | III | 600 s | emisor + Party en radio (snapshot) | PRO-023 | aprobado (un jugador) |
| 024 | Revelación del Destino | III | 600 s | emisor + Party en radio (snapshot) | PRO-024 | aprobado (un jugador) |
| 025 | Avatar del Profeta | IV | 1200 s | personal | PRO-025 | aprobado (un jugador) |
| 026 | Profecía de la Victoria | IV | 1200 s | emisor + Party en radio (snapshot) | PRO-026 | aprobado (un jugador) |
| 027 | Bendición de los Inmortales | IV | 1200 s | emisor + Party en radio (snapshot) | PRO-027 | aprobado (un jugador) |
| 028 | Comunión Divina | IV | 1200 s | emisor + Party en radio (snapshot) | PRO-028 | aprobado (un jugador) |
| 029 | Pacto de la Eternidad | IV | 1200 s | emisor + Party en radio (snapshot) | PRO-029 | aprobado (un jugador) |
| 030 | El Legado del Primer Profeta | IV | 1200 s | emisor + Party en radio (snapshot) | PRO-030 | aprobado (un jugador) |

**Sin ejecutar** (necesitan multijugador o sesiones reales):
- Party de 2–3 jugadores y 2–3 Profetas.
- Raid, PvP y salida de Party durante un aura.
- Transferencia del Arcanista con cada aura.
- Reconexión y cambio de servidor con recargas largas.
- UI táctil o de gamepad.
- Carga con muchas Parties.

La QA de un jugador (`-Solo Profeta`) cubre el camino propio de las 30. Ejecución real del 25/12: 34/34 aprobados, 0 errores. Regresión del motor (suite Paladín de un jugador, informe `informe-paladin-20261225-221546.txt`): 156 aprobados, 0 fallas (4 observados y 9 pendientes, igual que la línea base).

Cómo llegó a 34/34:
- La primera pasada no arrancó: un tipo de tabla que el Luau de Studio no acepta en el script de la QA.
- La segunda dio 28/34:
  - cuatro fallas venían de la regeneración de maná y de vida, que tapaba lo medido;
  - una venía de medir el aura después de disiparla;
  - una venía del ayudante de pruebas que terminaba el Avatar: no quitaba el overlay. Esto sí se corrigió en el código: el fin del Avatar antes de tiempo, por muerte, ahora usa la misma rutina.
- Además se agregó un piso de costo: el motor redondea para abajo, así que un costo positivo nunca queda en 0 por un descuento.
