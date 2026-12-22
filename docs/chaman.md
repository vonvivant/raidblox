# Chamán

Decimosexta clase (orden del 22/12, «RAIDBLOX_CHAMAN_PROMPT_IMPLEMENTACION_CORREGIDO»). Clave de perfil `Chaman`,
nombre visible «Chamán». Maestro de maldiciones y oráculo del caos: control, maldiciones, tótems destructibles,
debilitamiento y protección indirecta de la Party. **No es DPS, no cura, no revive y no da maná a nadie.** La única
fuente de daño de su catálogo es el daño leve del Tótem del Cataclismo (CHAMAN_017).

No existía ningún Chamán previo en la rama (ni módulos ChamanData o ChamanServer ni otro ClassId): no hubo migración. El
único «chamán» del repositorio es un NPC de restablecimiento de talentos (`NpcArquetiposConfig`), que no se tocó.

## Mapa de integración

| Pieza | Qué es | Dónde |
| --- | --- | --- |
| Catálogo | 30 habilidades tipadas, calidad, categoría, forma de lanzar | `ChamanConfig` |
| Balance | todos los números, marcados «catálogo» o «propuesta» | `ChamanBalanceConfig` |
| Reglas puras | cupos, maldiciones, cadena, éxtasis, daño evitado, libro del Legado | `ReglasChaman` |
| Servidor | especiales, tótems, campos, Avatar, canal, Legado, modificadores | `ChamanManager` |
| Interfaz | línea de estado (tótems x/cupo, Avatar, Legado, canal) y oscuridad de las Tinieblas | `ChamanUI` |

Se **reutiliza**, sin servicios paralelos: el motor de combate (`CombatManager`: objetivo, alcance, PvP, instancia,
costo, recarga, casteo, controles, daño, escudo común, efectos visibles), `ZonasCombate` como planificador único
de pulsos (tótems y campos), `RegistrarInvocacion` para que cada tótem sea un combatiente real, `Desplazamiento`
para mover jugadores, `GrupoManager` para la Party y la IA de `EnemyManager`.

Se **extendió el motor**, con campos genéricos (ninguna otra clase cambia de comportamiento):

- Modificadores nuevos: `DefensaFactor` (defensa efectiva por escuela, vale el menor), `NeutralizarDefensa`
  (ignora mejoras positivas de defensa), `CriticoRecibido` (× al daño crítico de una fuente), `BloqueaCura` (cura
  externa), `CasteoLento` (lentitud de casteo), `SinRecarga` (excepción temporal sin escribir recargas),
  `IgnorarResistenciaElemental`, `BloqueaSigilo`. `RegenMana` admite ahora factores 0,5–3.
- El resultado de cada golpe (`Impacto`) trae `Modificado`: el daño tras los modificadores, para medir lo evitado.
- `PenalizarProximaRecarga` / `ConsumirPenalizacionRecarga` (Torpeza), `Confundir` / `Confundido` (Hex), y
  `Aturdir(c, d, ignorarResistencia)` (Dominio del Tiempo).
- `EnemyManager`: un monstruo confundido elige objetivo al azar cada segundo; uno cegado no detecta ocultos ni
  descubre objetivos nuevos; su próximo ataque consume la penalización de Torpeza.

## Reglas transversales

- **Tótems** (001, 004, 009, 013, 017 y 021, este último con **dos** entidades): combatientes del motor con vida
  propia (25 % de la vida del Chamán los menores, 40 % los mayores), destructibles por la tubería común; las
  recompensas y el PvP son del dueño. Cupo **2** (**4** en Avatar). Si una invocación no entra, salen primero los
  más viejos y entran los nuevos en una sola decisión (nunca se supera el cupo). Pulso de 1 s en `ZonasCombate`.
  Un tótem destruido, vencido, de otra instancia o con el dueño caído no pulsa más. Morir, salir o cambiar de
  clase retira todo. Ritmo mínimo entre invocaciones: 0,75 s, también en Avatar.
- **Maldiciones**: estados temporales sobre estadísticas derivadas; nada persistente. Misma fuente (jugador +
  habilidad) renueva sin acumular; entre fuentes vale la más fuerte. Lo que deja un pulso dura 1,5 s y vence solo
  al salir del área o caer el tótem.
- **Objetivos**: solo enemigos atacables según el motor (bando, PvP real, misma instancia, visibles). Fase
  protegida (`Invulnerable`) rechaza todo. Los jefes siguen la tabla de inmunidades del motor (raíz, empuje y
  desarme no; aturdir y cegar a la mitad), salvo lo que el catálogo dice expresamente (015, 027, 028).
- **PvP**: todo lo que el Chamán hace a un NPC vale contra un jugador hostil donde el PvP está permitido. La
  confusión de un jugador no toca su entrada: la mitad de sus golpes directos fallan. La ceguera le oscurece la
  pantalla solo a él, translúcida y sin bloquear clics.
- **Avatar (025)**: 20 s; cupo 4; radios de tótems y maldiciones de I–III ×2; los tótems no ponen ni esperan
  recarga (sin escribir nada en las recargas guardadas: la que ya corría sigue). Costo de maná, ritmo mínimo,
  alcance y cupo se mantienen. Al terminar quedan los dos tótems más nuevos.
- **Legado (030)**: durante 15 s, el daño que una maldición del Chamán (−15 % de daño infligido de 004 y 006) le
  evita **de verdad** a un miembro de su Party se vuelve escudo de absorción para ese aliado. Se mide como
  contrafáctico en el golpe real: lo que habría sacado sin la maldición (mismo bloqueo, mismo escudo disponible,
  tope de la vida) menos lo que sacó. Una sola vez por golpe (`Impacto.Id`); conversión 0,5; tope por aliado 600 y
  total 2000 por Legado. Con varias maldiciones vale la más fuerte y el crédito es de su Chamán (sin doble
  crédito). El escudo generado no cuenta como daño evitado.

## Matriz de las 30 habilidades

Recargas: Cat I la del catálogo; II/III/IV 120/600/1200 s exactas y guardadas por SkillId. Maná: propuesta.
Estado «Studio» = caso aprobado en `ejecutar-multi.ps1 -Solo Chaman` (22/12); «Pura» = solo pruebas puras.

| SkillId | Nombre | Calidad | Cat | CD (s) | Maná | Forma | Radio / alcance | Duración | Efecto | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| CHAMAN_001 | Tótem de Ralentización | Común | I | 2,5 | 8 | Tótem | 12 | tótem 15 s | Lentitud −30 % por pulso | Studio (CH-TOTEM) |
| CHAMAN_002 | Maldición de Fragilidad | Inusual | I | 2,5 | 6 | Enemigo, 35 | — | 8 s | Defensa física efectiva −20 % | Studio (CH-FRAGILIDAD) |
| CHAMAN_003 | Pulso de Torpeza | Común | I | 2,5 | 7 | Propio | 12 | 10 s | Próxima recarga corta ×1,3, una vez | Studio (CH-TORPEZA) |
| CHAMAN_004 | Tótem de Supresión Mágica | Inusual | I | 3 | 9 | Tótem | 12 | tótem 15 s | Daño mágico −15 %, regeneración −15 % | Studio (CH-SUPRESION) |
| CHAMAN_005 | Hex de Desorientación | Inusual | I | 3 | 8 | Enemigo, 35 | — | 2,5 s | Confusión (IA al azar; PvP: 50 % de fallo) | Studio (CH-HEX) |
| CHAMAN_006 | Maldición de Debilidad Física | Común | I | 2,5 | 6 | Enemigo, 35 | — | 6 s | Daño físico infligido −15 % | Studio (CH-LEGADO) |
| CHAMAN_007 | Onda de Desplazamiento | Inusual | I | 3 | 7 | Propio | 11 | — | Empuje (NPC por el motor; jugador 7 studs por lugar seguro; jefes no) | Studio (CH-ONDA) |
| CHAMAN_008 | Marca del Cazador de Espíritus | Inusual | I | 3 | 6 | Suelo, 30 | 10 | 10 s | Revela ocultos y bloquea el sigilo | Studio (CH-MARCA) |
| CHAMAN_009 | Tótem de Silenciamiento | Rara | II | 120 | 28 | Tótem | 15 | tótem 12 s | Silencio 1,5 s renovado por pulso (jefes a la mitad) | Studio (CH-SILENCIO) |
| CHAMAN_010 | Cadena de Maldiciones | Rara | II | 120 | 26 | Enemigo, 35 | saltos de 12 | 8 s | −30 % velocidad de ataque, hasta 4 distintos | Pura |
| CHAMAN_011 | Prisión de Raíces Espirituales | Rara | II | 120 | 30 | Suelo, 30 | 10 | 4 s | Raíz | Studio (CH-PRISION) |
| CHAMAN_012 | Vórtice de Corrupción | Rara | II | 120 | 32 | Suelo, 30 | 14 | 8 s | Defensa física y mágica −35 % dentro | Studio (CH-VORTICE) |
| CHAMAN_013 | Tótem de Desarme | Rara | II | 120 | 28 | Tótem | 12 | tótem 12 s | Desarme 4 s por aplicación (otra al vencer) | Studio (CH-DESARME) |
| CHAMAN_014 | Maldición de Fatiga Extrema | Épica | II | 120 | 34 | Propio | 12 | 6 s | Movimiento y casteo −50 % | Studio (CH-FATIGA) |
| CHAMAN_015 | Inversión de Estadísticas | Épica | II | 120 | 30 | Enemigo élite o jefe | — | 5 s | Neutraliza sus mejoras de defensa (no las borra) | Studio (CH-INVERSION) |
| CHAMAN_016 | Pulso de Conmoción | Rara | II | 120 | 32 | Cono 70° | 25 | 2 s | Aturdimiento | Studio (CH-CONMOCION) |
| CHAMAN_017 | Tótem del Cataclismo Ancestral | Épica | III | 600 | 55 | Tótem mayor | 25 | 10 s | Lentitud −30 %, defensa física −25 %, daño leve 3 + 0,12 × Poder | Pura |
| CHAMAN_018 | Dominio del Vacío Espiritual | Épica | III | 600 | 58 | Suelo, 30 | 16 | 12 s | Cura externa bloqueada, defensas −50 % | Studio (CH-VACIO) |
| CHAMAN_019 | Maldición Masiva de las Tinieblas | Épica | III | 600 | 52 | Propio | 20 | 5 s | Ceguera (percepción de la IA, fallo físico, aviso al cegado) | Studio (CH-TINIEBLAS) |
| CHAMAN_020 | Tormenta de Relámpagos Entorpecedores | Épica | III | 600 | 55 | Canal 5 s | 12 por tótem | 5 s | Raíz 1,2 s por pulso; necesita un tótem | Studio (CH-TORMENTA) |
| CHAMAN_021 | Tótems Gemelos de Supresión | Épica | III | 600 | 60 | 2 tótems | 30 | 10 s | −60 % velocidad de ataque | Studio (CH-GEMELOS) |
| CHAMAN_022 | Rompe-Escudos Absoluto | Épica | III | 600 | 50 | Propio | 30 | — | Escudo común de absorción a 0 (protegidos no) | Studio (CH-ROMPE) |
| CHAMAN_023 | Campo de Éxtasis Negativo | Épica | III | 600 | 56 | Suelo, 30 | 17 | 6 s | Moverse paraliza 1 s; recarga interna 2,5 s por objetivo | Studio (CH-EXTASIS) |
| CHAMAN_024 | Aura de Vulnerabilidad Suprema | Épica | III | 600 | 54 | Propio | 20 | 10 s | +40 % al daño crítico de la Party del Chamán | Studio (CH-VULNERABILIDAD) |
| CHAMAN_025 | Avatar del Chamán del Caos | Legendaria | IV | 1200 | 80 | Propio | — | 20 s | Cupo 4, tótems sin recarga, radios ×2 | Studio (CH-AVATAR, CH-AVATAR-FIN) |
| CHAMAN_026 | Apocalipsis de las Plagas Ancestrales | Legendaria | IV | 1200 | 95 | Encuentro | 120 | 15 s | Parálisis (una vez) y defensas −80 % | Studio (CH-APOCALIPSIS) |
| CHAMAN_027 | Dominio Absoluto del Tiempo y el Espacio | Legendaria | IV | 1200 | 90 | Propio | 40 | 8 s | Congela; ignora la resistencia común, no la fase | Studio (CH-CONGELAR) |
| CHAMAN_028 | El Juicio de los Espíritus Ancestrales | Legendaria | IV | 1200 | 85 | Jefe, 40, casteo 6 s | — | 12 s | Defensas y resistencias efectivas en 0 | Studio (CH-JUICIO) |
| CHAMAN_029 | Cúpula de Anulación Universal | Legendaria | IV | 1200 | 90 | Propio | 35 | 12 s | Sin habilidades ni hechizos, movimiento al 10 % | Studio (CH-CUPULA) |
| CHAMAN_030 | El Legado del Primer Chamán | Legendaria | IV | 1200 | 80 | Propio | Party | 15 s | Escudo desde el daño evitado real | Studio (CH-LEGADO) |

## Decisiones de implementación (a revisar por el dueño)

- **Torpeza** solo alarga recargas cortas (menores de 60 s): alargar en un 30 % una recarga de 10 o 20 minutos
  sería desproporcionado. En un monstruo alarga su próximo ataque.
- **Inversión (015)** neutraliza (no invierte) las mejoras positivas de defensa: más segura contra buffs de jefe.
- **Rompe-Escudos (022)** actúa sobre el escudo común del motor. Los escudos por escuela de otras clases y las
  barreras protegidas (`Invulnerable`, atributo `EscudoProtegido`) quedan.
- **Cúpula (029)**: a un monstruo le anula el ataque con desarme (si su rango lo admite); a un jugador, toda
  habilidad.
- **Tormenta (020)** se corta si el Chamán se mueve más de lo que permite un casteo, queda aturdido o silenciado,
  o se queda sin tótems; mientras canaliza no lanza otras habilidades.
- **Apocalipsis (026)**: «encuentro» es su instancia, hasta 120 studs del Chamán (propuesta).
- **Legado**: el escudo va al aliado que recibió el golpe; refresca la duración del escudo común que tenga.
- **Daño leve de 017**: lo inflige el tótem (la amenaza de los monstruos va a la entidad).

## Pruebas

- Puras: `tests/chaman-reglas.spec.luau` (7) y `tests/chaman-servidor.spec.luau` (11, con el servidor real y el
  motor de mentira: cupos, destrucción, Avatar, maldiciones, Legado con UserId negativo, restricciones, canal,
  congelar y «ninguna cura ni da maná»).
- Studio: `tools/qa-studio/ejecutar-multi.ps1 -Solo Chaman` (VERSION multi 11). 22/12 en `7060116` y otra vez
  en `26297e6` (línea de visión al colocar): **34 de 34**. Antes, en `46da818`, la QA encontró que el Legado descartaba los UserId negativos de los jugadores de
  prueba de Studio (corregido en `d83e568`) y tres mediciones propias de la prueba (ritmo entre tótems, muñeco
  sin defensa, crítico al azar).
- Regresión en el mismo HEAD: Arcanista 28/28, Sanador 11/11, Paladín con cinco jugadores 37/0 (9 observados de
  siempre) y Paladín de un jugador 156/0.

## Pendiente (NO-GO a producción)

- Studio: Cadena (010) y Cataclismo (017) solo con pruebas puras.
- QA manual de interfaz y efectos: línea de estado, oscuridad de las Tinieblas, aura del Avatar, tótems vistos
  por otros clientes y con StreamingEnabled.
- Rendimiento con decenas de Chamanes y tótems (sin medición todavía).
- Balance: todo lo marcado «propuesta» en `ChamanBalanceConfig`.
