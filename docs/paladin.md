# Paladín — «El Protector Absoluto» (13–14/12)

Clase `Paladin`, 30 habilidades `PALADIN_001` … `PALADIN_030`. Protege a su Party sin
depender de la composición: no ataca, no tiene proyectiles ofensivos y no se transforma
en DPS. Todo está en la rama `fase-4-economia`, **sin fusionar y sin publicar**.

> **CERRADO TÉCNICAMENTE (19/12) — VALIDACIÓN FUNCIONAL EN STUDIO: PENDIENTE. Producción: NO-GO.**
> Las 30 habilidades se ejecutaron en el motor de Roblox (Studio, un jugador y cinco
> jugadores, suites automáticas: `docs/qa-paladin-studio.md`). Falta lo que necesita una
> persona: interfaz, táctil, mando, VFX, persistencia real y los modos que dependen del mapa.
> Ninguna habilidad figura como `STUDIO_APROBADA`.

## 1. Archivos

| Archivo | Qué hace |
|---|---|
| `Configs/PaladinConfig.luau` | Catálogo de 30 en orden fijo (índices de `UsarHabilidad` 1…30), categorías, manejador por habilidad. |
| `Configs/PaladinBalanceConfig.luau` | Todos los números: una ficha por habilidad (maná, Fe, amplificación, rango, radio, casteo, duración, magnitudes). Valores **provisionales**. |
| `Modules/ReglasPaladin.luau` | Reglas puras: Fe, escudos, mitigación, bloqueo, reparto de redirección, prevención letal. |
| `Modules/ReglasResurreccion.luau` | Máquina de estados pura de una caída (DeathId, reserva, consumo). |
| `Systems/Combate/Resurrecciones.luau` | Coordinador **único** de resurrecciones (lo usan el Paladín y el Chatarrero). |
| `Systems/Combate/PaladinManager.luau` | Manejadores `PA_*`, hooks del motor, Fe de sesión, limpieza. |
| `Systems/Combate/CombatManager.luau` | Extensiones mínimas del pipeline (§3). |
| `StarterPlayerScripts/PaladinUI.client.luau` | Cinco segmentos de Fe. |
| `Configs/ItemCatalog.luau` | `EscudoRoble` (TipoArma `Escudo`, mano secundaria); lo vende el herrero y se entrega uno al elegir la clase. |

No se crearon servicios paralelos de clase, equipamiento, daño ni amenaza: todo va
por los módulos reales (ClassConfig, CombatManager, EnemyManager, GrupoManager, DataManager,
BarrasVisuales/BarrasManager).

## 2. Disponibilidad, barras y recargas

- Las 30 están disponibles sin equipar (`ClassConfig.HabilidadesDisponibles`). La barra
  6×16 es solo presentación: la primera fila arranca con 4 tarjetas por categoría y el
  resto se coloca desde K. El servidor decide si se puede lanzar (maná, Fe, recarga,
  objetivo, escudo físico, estados).
- Recargas: I entre 2 y 3 s (en memoria), II 120 s, III 600 s, IV 1200 s exactas
  (`RecargaExacta`), persistidas por SkillId con `DataManager.SetCooldownLargo` (el
  mecanismo vigente; contrato estático en `cobrar`). Ni morir, ni revivir, ni reconectar,
  ni cambiar de clase las borra.

## 3. Pipeline de daño (orden efectivo en `aplicarDanio`)

1. **Invulnerable** del encuentro → nada; resultado `Inmune`.
2. **Parry** → anula y devuelve (regla común previa, no es del Paladín); resultado `Parry`.
3. **Redirección** (solo si el golpe no es ya una porción redirigida, `origen == nil`): el
   hook elige **un** vínculo (el de mayor porcentaje, apto: guardián vivo, Paladín, misma
   instancia, en alcance, en la Party, distinto del atacante y **atacable por esa fuente**
   según zona y bando: a un guardián en zona segura o Violeta no se le pasa daño). La porción se resta del
   golpe y entra como **golpe aparte** contra el guardián con `Original = id del golpe`.
   100 con 40 % ⇒ 40 al Paladín y 60 al aliado, antes de las mitigaciones de cada uno.
   Sin clonación, sin recursión, con presupuesto y tope por golpe.
4. Modificadores de escuela (`Infligido`, `Recibido`: aquí entra la reducción del Paladín).
5. **Bloqueo** (solo con fuente): escudo físico equipado y daño físico.
6. **Absorber** por escuela: primero los del Bardo, después los del Paladín (orden de
   registro), con prioridad y vencimiento.
7. Reducción común y **escudo común** (`DarEscudo`).
8. **Prevención letal** (`RegistrarPrevencionMuerte`): Asesino/Arquero se registran antes;
   después el Paladín (protecciones de un uso, luego Cúpula una vez por persona).
9. Vida final. Cada golpe emite **una vez** `ImpactoResuelto` con id, daño a vida,
   bloqueado, absorbido, redirigido, parry, prevenido e inmune.

**Daño inevitable:** si el atacante tiene el atributo `DanioInevitable = true`, ninguna
prevención del Paladín lo evita (escudos y reducciones sí aplican).

## 4. Cargas de Fe

- Entero 0..5, solo en memoria del servidor; se publica como atributo `FeCargas` del
  jugador para la UI. Nunca se persiste ni viaja del cliente (regla estática 21).
- Se gana **solo** con un `ImpactoResuelto` hostil contra el Paladín (atacante distinto,
  otro jugador o NPC, y `PuedeAtacarA`) que sacó vida, fue bloqueado o fue un parry real.
  El daño absorbido por escudo **no** da Fe (`Fe.PorAbsorcion = false`).
- Anti-farm: deduplicación por golpe original (la porción redirigida del mismo golpe no
  vuelve a dar), intervalo mínimo 0,75 s, como mucho 4 por ventana de 6 s, tope 5.
- Costo: cada ficha declara `Fe` (obligatoria, 0..5) y `FeAmp` (adicional opcional que
  potencia por `FeAmpPor`). El cobro es atómico (sin ceder el hilo), se hace una vez; si la
  habilidad no puede hacer nada, se devuelve.
- Vuelve a 0 al morir, al cambiar de clase y al salir. Teleport entre places = salida.

## 5. Escudos, mitigación, vida máxima

- Instancias con Id, Fuente, Skill, escuela (o universal), capacidad, restante, prioridad y
  vencimiento. Misma fuente y habilidad: queda la mayor y se renueva. Máx. 4 por personaje,
  y el restante total no pasa del 100 % de la vida máxima. Nunca recuperan capacidad.
- Amplificación (Fe, Avatar del lanzador, Legado del receptor) se aplica **una vez al crear**
  el escudo, con tope ×2; no se propaga.
- Reducción: habilidades distintas suman, la misma no apila; tope 60 %.
- Vida máxima temporal: suma ≤ +50 %, conserva el porcentaje de vida al subir y al vencer
  (el motor ya preserva el porcentaje; tope global ×1,5).

## 6. Resurrecciones compartidas

- `Resurrecciones` registra cada muerte de jugador con un **DeathId** (GUID del servidor),
  posición, instancia y hora. La marca se invalida si el jugador reaparece solo, sale o
  muere otra vez.
- Reservar exige token; solo un reanimador por caída. `Revivir` comprueba antes, sin ceder
  el hilo, que el jugador siga conectado y muerto; pasa a «Reviviendo» una sola vez, vuelve
  a comprobar, recarga el personaje con `LoadCharacterAsync`, da gracia al AntiCheat, lo
  lleva al lugar de la caída **si hay suelo** (si no, queda donde lo puso Roblox) y fija la
  vida y el maná (a las clases con otro recurso no se les regala nada). Nunca sube la vida
  de un Humanoid muerto. El resultado real llega por `AlTerminar(ok)`.
- `PALADIN_013` revive a 1; `PALADIN_026` hasta 4 en 40 m. Reservan al empezar el casteo y
  revalidan Party, instancia y distancia al terminar. Fallo parcial: un inválido no anula
  a los demás. Si al final no vuelve nadie (también si la recarga del personaje falla
  después), se devuelven Fe, maná y recarga, una sola vez. La reserva dura el casteo más
  2 s, se suelta al reintentar, al morir, al cambiar de clase y al salir.
- **Casteo que termina después del vencimiento (15/12):** una reserva tomada antes de que
  venza la ventana del caído (120 s, o 150 con `PALADIN_023`) se puede completar hasta
  `min(fin de la reserva, vencimiento + 10 s)`. Empezar en el 119 y terminar en el 121
  revive; empezar en el 120 ya no reserva; terminar en el 130 o después no revive y se
  devuelve todo como siempre. Nada de esto cambia costos, Fe, recargas ni la ventana sin
  reserva (`docs/combate.md`, «Reservas y vencimiento»).
- **Mazmorras (15/12, 19:37):** si la mazmorra queda derrotada mientras castea, la reserva se
  cancela y el Paladín recibe el aviso «Se canceló la resurrección de …: la mazmorra fue
  derrotada.»; al terminar el casteo no revive y se le devuelven Fe, maná y recarga una vez,
  como cualquier revive que no arranca. Si muere todo el grupo (con intentos), su reserva se
  cancela solo si él ya no puede terminarla. Sin cambios de balance.
- El Chatarrero usa el mismo coordinador (sin registro propio): un Paladín y un
  Chatarrero no pueden revivir la misma muerte. Si su revive no llega a completarse, ahora
  se le devuelve la recarga. Su filtro de quién puede revivir (cualquiera que no sea rival,
  sin exigir Party) es el de antes y no se cambió.
- **15/12:** la carga del revivido usa el single-flight físico; si vence, el Paladín recibe el
  fallo (y el reembolso) enseguida y la carga vieja nunca confirma después.
- **Resuelto el 14/12:** `CharacterAutoLoads` está apagado y la muerte espera 120 s (150 con
  la Guardia de los Caídos) antes de reaparecer sola. Toda carga de personaje pasa por un
  coordinador con exclusión mutua (`docs/combate.md`, «Muerte, resurrección y
  reaparición»): un revive, una reaparición voluntaria o un vencimiento nunca cargan dos
  veces ni resucitan dos veces la misma muerte. Si la carga de un revivido falla después de
  arrancar, el resultado llega como fallo y se aplica el reembolso de siempre.
- No hay autorresurrección.

## 7. Variante de `PALADIN_023` (no existe estado Downed)

El proyecto no tiene Downed. La variante: mientras dura, el aliado con 35 % de vida o menos
recibe una reducción adicional (dentro del tope global), y si muere en ese lapso su marca de
caída gana ventana extra (`Resurrecciones.ExtenderVentana`). No revive a nadie.

## 8. Matriz de las 30 habilidades

Columnas comunes a todas, para no repetirlas: **solo/Party** = el Paladín siempre recibe lo
suyo; los efectos grupales llegan a cualquier miembro de su Party en radio, altura y visión,
sin filtro de clase, raza o rol. **Jefes/PvP** = respeta `Invulnerable`, `DanioInevitable`,
inmunidad a provocar y `PuedeAtacarA`. **Recarga persistente** = sí en categorías II–IV.
**UI** = barra común + K; Fe en `PaladinUI`. **VFX** = dorado procedural **provisional**.
**Ejecución en runtime** = implementada, sin ejecutar en Roblox. **Studio** = **NO PROBADO**.
Todas están cubiertas además por `paladin-catalogo.spec.luau` (catálogo, costos, recargas,
sin daño, disponibilidad).

| SkillId | Nombre | Cat. | Calidad | Recarga (s) | Maná | Fe | Fe opcional (máx.) | Escudo físico | Objetivo | Rango / radio | Casteo (s) | Duración (s) | Manejador | Mecánica | Apilamiento | Límite | Prueba pura |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `PALADIN_001` | Guardia Devota | I | Comun | 2.5 | 10 | 0 | 0 | Sí | Propio/Party | — / — | 0 | 6 | `PA_Guardia` | Bloqueo físico con escudo equipado (prob./eficiencia) | refresca | prob. ≤ 60 %, ef. ≤ 80 % | Pura: Bloquear |
| `PALADIN_002` | Escudo de Fe | I | Comun | 3 | 15 | 0 | 2 | No | Aliado (o sí mismo) | 35 / — | 0 | — | `PA_Escudo` | Escudo de absorción real (escuela o universal) | misma fuente+skill: mayor y refresca | 4 por personaje; total ≤ 100 % vida máx. | Pura: escudos |
| `PALADIN_003` | Interposición Rápida | I | Inusual | 3 | 15 | 0 | 0 | No | Aliado (o sí mismo) | 25 / — | 0 | — | `PA_Redireccion` | Vínculo: parte del golpe va al Paladín antes de mitigar | un vínculo por golpe (el de mayor %) | presupuesto, tope por golpe, sin recursión | Pura: redirección |
| `PALADIN_004` | Bendición de Vitalidad | I | Comun | 3 | 20 | 0 | 0 | No | Aliado (o sí mismo) | 35 / — | 0 | 10 | `PA_VidaMax` | Vida máxima temporal (conserva el %) | misma skill no apila | +50 % total | — |
| `PALADIN_005` | Imposición de Manos Menor | I | Comun | 2.5 | 20 | 0 | 2 | No | Aliado (o sí mismo) | 35 / — | 0 | — | `PA_Cura` | Cura por el circuito común (amenaza normal) | — | tope vida máx. | — |
| `PALADIN_006` | Postura del Bastión | I | Inusual | 3 | 12 | 0 | 0 | No | Propio/Party | — / — | 0 | 5 | `PA_Mitigacion` | Reducción de daño recibido | misma skill no apila | 60 % total | Pura: mitigación |
| `PALADIN_007` | Purificación Sagrada Menor | I | Inusual | 3 | 15 | 0 | 0 | No | Aliado (o sí mismo) | 35 / — | 0 | — | `PA_Limpiar` | Limpieza de perjudiciales (PurificarUno/Purificar) | — | no quita estados de encuentro | — |
| `PALADIN_008` | Provocación Protectora | I | Comun | 2.5 | 10 | 0 | 0 | No | Enemigo | 25 / — | 0 | — | `Motor` | Provocar del motor (EnemyManager) | — | respeta jefes inmunes | Pura: sin daño |
| `PALADIN_009` | Barrera de los Justos | II | Rara | 120 | 60 | 1 | 2 | No | Propio/Party | — / 30 | 0 | — | `PA_Party` | Efecto a la Party en radio (cualquier clase) | como cada efecto | MaxObjetivos, radio, altura, visión | Pura: party |
| `PALADIN_010` | Manto de Gracia | II | Rara | 120 | 55 | 0 | 0 | No | Propio/Party | — / 30 | 0 | 10 | `PA_Party` | Efecto a la Party en radio (cualquier clase) | como cada efecto | MaxObjetivos, radio, altura, visión | Pura: party |
| `PALADIN_011` | Vínculo del Custodio | II | Rara | 120 | 50 | 1 | 0 | No | Aliado (o sí mismo) | 30 / — | 0 | — | `PA_Redireccion` | Vínculo: parte del golpe va al Paladín antes de mitigar | un vínculo por golpe (el de mayor %) | presupuesto, tope por golpe, sin recursión | Pura: redirección |
| `PALADIN_012` | Consagración Protectora | II | Rara | 120 | 70 | 0 | 0 | No | Punto (zona) | 30 / 12 | 0.8 | 10 | `PA_Zona` | Zona con pulsos (ZonasCombate) | una zona por skill y Paladín | radio, duración | Pura: party |
| `PALADIN_013` | Resurrección Sagrada | II | Rara | 120 | 80 | 1 | 2 | No | Propio/Party | 30 / 30 | 2 | — | `PA_Revivir` | Revive por el coordinador (DeathId, reserva, LoadCharacterAsync) | una reserva por caída | ventana 120 s, misma instancia, Party | Pura: resurrección |
| `PALADIN_014` | Juramento de Guardia | II | Rara | 120 | 45 | 1 | 0 | No | Aliado (o sí mismo) | 30 / — | 0 | — | `PA_Redireccion` | Vínculo: parte del golpe va al Paladín antes de mitigar | un vínculo por golpe (el de mayor %) | presupuesto, tope por golpe, sin recursión | Pura: redirección |
| `PALADIN_015` | Égida de Luz | II | Epica | 120 | 55 | 0 | 2 | No | Aliado (o sí mismo) | 35 / — | 0 | — | `PA_Escudo` | Escudo de absorción real (escuela o universal) | misma fuente+skill: mayor y refresca | 4 por personaje; total ≤ 100 % vida máx. | Pura: escudos |
| `PALADIN_016` | Expiación Protectora | II | Rara | 120 | 50 | 0 | 0 | No | Propio/Party | — / 30 | 0 | — | `PA_Party` | Efecto a la Party en radio (cualquier clase) | como cada efecto | MaxObjetivos, radio, altura, visión | Pura: party |
| `PALADIN_017` | Bastión Inquebrantable | III | Epica | 600 | 90 | 1 | 2 | No | Propio/Party | — / — | 0 | 8 | `PA_Mitigacion` | Reducción de daño recibido | misma skill no apila | 60 % total | Pura: mitigación |
| `PALADIN_018` | Alas de Custodia | III | Epica | 600 | 80 | 1 | 0 | No | Aliado (o sí mismo) | 40 / — | 0 | — | `PA_Alas` | Desplazamiento seguro al aliado + escudo | — | distancia, sin atravesar paredes | — |
| `PALADIN_019` | Voto de Sacrificio | III | Epica | 600 | 100 | 2 | 0 | No | Propio/Party | — / 25 | 0 | — | `PA_Redireccion` | Vínculo: parte del golpe va al Paladín antes de mitigar | un vínculo por golpe (el de mayor %) | presupuesto, tope por golpe, sin recursión | Pura: redirección |
| `PALADIN_020` | Llama de Redención | III | Epica | 600 | 110 | 1 | 2 | No | Propio/Party | — / 30 | 1 | — | `PA_Party` | Efecto a la Party en radio (cualquier clase) | como cada efecto | MaxObjetivos, radio, altura, visión | Pura: party |
| `PALADIN_021` | Ciudadela de la Fe | III | Epica | 600 | 120 | 1 | 0 | No | Punto (zona) | 30 / 14 | 1 | 12 | `PA_Zona` | Zona con pulsos (ZonasCombate) | una zona por skill y Paladín | radio, duración | Pura: party |
| `PALADIN_022` | Corazón de Mártir | III | Epica | 600 | 90 | 2 | 0 | No | Aliado (o sí mismo) | 35 / — | 0 | 15 | `PA_Prevencion` | Prevención letal de un uso | una por fuente | un uso; no evita daño inevitable | Pura: prevención |
| `PALADIN_023` | Guardia de los Caídos | III | Epica | 600 | 80 | 1 | 0 | No | Aliado (o sí mismo) | 35 / — | 0 | 12 | `PA_GuardiaCaidos` | Variante sin Downed: reducción bajo 35 % vida + ventana de revive extendida | misma skill no apila | tope de reducción global | — |
| `PALADIN_024` | Égida Celestial | III | Epica | 600 | 100 | 2 | 3 | No | Aliado (o sí mismo) | 35 / — | 1 | — | `PA_Escudo` | Escudo de absorción real (escuela o universal) | misma fuente+skill: mayor y refresca | 4 por personaje; total ≤ 100 % vida máx. | Pura: escudos |
| `PALADIN_025` | Avatar del Protector Absoluto | IV | Legendaria | 1200 | 150 | 2 | 3 | No | Propio/Party | — / — | 0 | 15 | `PA_Avatar` | Transformación: reducción, bloqueo, inmune a empuje y control, escudos + | no apila | duración fija | — |
| `PALADIN_026` | Resurrección Masiva Sagrada | IV | Legendaria | 1200 | 200 | 2 | 3 | No | Propio/Party | — / 40 | 3 | — | `PA_Revivir` | Revive por el coordinador (DeathId, reserva, LoadCharacterAsync) | una reserva por caída | ventana 120 s, misma instancia, Party | Pura: resurrección |
| `PALADIN_027` | Cúpula de Salvación | IV | Legendaria | 1200 | 180 | 3 | 0 | No | Punto (zona) | 30 / 15 | 1 | 8 | `PA_Cupula` | Cúpula: prevención letal una vez por persona y cúpula | una por Paladín | duración 8 s | — |
| `PALADIN_028` | Juramento de Eternidad | IV | Legendaria | 1200 | 160 | 3 | 0 | No | Propio/Party | — / 35 | 0 | — | `PA_Redireccion` | Vínculo: parte del golpe va al Paladín antes de mitigar | un vínculo por golpe (el de mayor %) | presupuesto, tope por golpe, sin recursión | Pura: redirección |
| `PALADIN_029` | Milagro de la Última Luz | IV | Legendaria | 1200 | 200 | 2 | 3 | No | Propio/Party | — / 40 | 1.5 | — | `PA_Party` | Efecto a la Party en radio (cualquier clase) | como cada efecto | MaxObjetivos, radio, altura, visión | Pura: party |
| `PALADIN_030` | El Legado del Primer Paladín | IV | Legendaria | 1200 | 180 | 3 | 0 | No | Propio/Party | — / 40 | 0 | 15 | `PA_Legado` | Vida máx., reducción y amplificación de escudos a la Party | no apila; la amplificación no se propaga | topes globales | — |

Ninguna fila está «terminada»: la lógica está escrita y cubierta por reglas puras y
contratos, pero ninguna se ejecutó contra personajes reales.

## 8 bis. Matriz de QA (15/12; motor de Roblox 19/12)

Estados: `IMPLEMENTADA` (manejador real con su mecánica), `AUTOMATIZADA_APROBADA` (casos de éxito, rechazo y bordes ejecutados por el banco del servidor y aprobados), `MOTOR_APROBADA` (19/12: rechazos, activación por el remote real, cobro, recarga, efecto medido, repetición y cambio de clase ejecutados **dentro de Roblox Studio** por `tools/qa-studio`, sin fallas; la columna dice en qué suite), `UI_PENDIENTE` (lo que se ve, se toca o se usa con mando sigue sin mirar). **Ninguna está `STUDIO_APROBADA` ni en `FALLA`.** La 018 estuvo en FALLA en el motor y se corrigió (QA-PAL-01).

| SkillId | Nombre | Implementada | Automatizada | Motor de Roblox (19/12) | Casos del banco (`paladin-servidor.spec.luau`) |
|---|---|---|---|---|---|
| `PALADIN_001` | Guardia Devota | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 jugador) · UI_PENDIENTE | con/sin escudo, solo físico, desequipar corta, desequipar antes de aplicar no cobra, vence |
| `PALADIN_002` | Escudo de Fe | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 y 5 jugadores) · UI_PENDIENTE | absorción real, sin recuperarse, amplificación ≤ ×2, Fe una vez, muerto y otra instancia rechazados |
| `PALADIN_003` | Interposición Rápida | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (5 jugadores) · UI_PENDIENTE | reparto 40/60, zona segura, alcance, guardián atacante, otra instancia |
| `PALADIN_004` | Bendición de Vitalidad | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 y 5 jugadores) · UI_PENDIENTE | valor, tope +50 % (forzado), vencimiento |
| `PALADIN_005` | Imposición de Manos Menor | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 y 5 jugadores) · UI_PENDIENTE | cantidad, amplificación, muerto rechazado |
| `PALADIN_006` | Postura del Bastión | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 jugador) · UI_PENDIENTE | valor, no apila consigo misma, tope 60 %, vence |
| `PALADIN_007` | Purificación Sagrada Menor | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 y 5 jugadores) · UI_PENDIENTE | quita uno, sin nada no cobra, otra instancia |
| `PALADIN_008` | Provocación Protectora | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 jugador) · UI_PENDIENTE | efecto Provocar del motor, sin daño, enemigo, misma instancia (sin manejador propio) |
| `PALADIN_009` | Barrera de los Justos | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 jugador) · UI_PENDIENTE | Fe obligatoria, Party en radio, fuera de radio, ajeno, otra instancia |
| `PALADIN_010` | Manto de Gracia | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 jugador) · UI_PENDIENTE | reducción a la Party, vence |
| `PALADIN_011` | Vínculo del Custodio | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (5 jugadores) · UI_PENDIENTE | presupuesto exacto que se agota |
| `PALADIN_012` | Consagración Protectora | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 jugador) · UI_PENDIENTE | pulso cura y reduce, se apaga al dejar la clase |
| `PALADIN_013` | Resurrección Sagrada | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (5 jugadores) · UI_PENDIENTE | una caída, la más cercana al apunte, vida/recurso, Party, instancia, reembolso |
| `PALADIN_014` | Juramento de Guardia | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (5 jugadores) · UI_PENDIENTE | solo golpe peligroso, un uso |
| `PALADIN_015` | Égida de Luz | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 y 5 jugadores) · UI_PENDIENTE | escuela del escudo |
| `PALADIN_016` | Expiación Protectora | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 jugador) · UI_PENDIENTE | purifica a la Party, no a ajenos |
| `PALADIN_017` | Bastión Inquebrantable | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 jugador) · UI_PENDIENTE | reducción e inmunidad al empuje |
| `PALADIN_018` | Alas de Custodia | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (5 jugadores) · UI_PENDIENTE | movimiento seguro y escudo, sin camino, lejos, inmóvil, Mover fallido devuelve |
| `PALADIN_019` | Voto de Sacrificio | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (5 jugadores) · UI_PENDIENTE | vínculo a cada compañero, no a sí mismo, sin nadie no cobra |
| `PALADIN_020` | Llama de Redención | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 jugador) · UI_PENDIENTE | cura y purifica |
| `PALADIN_021` | Ciudadela de la Fe | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 jugador) · UI_PENDIENTE | escudo y reducción por pulso, renovación sin sumar, fuera de la zona |
| `PALADIN_022` | Corazón de Mártir | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 y 5 jugadores) · UI_PENDIENTE | un uso, no contra daño inevitable, solo Party, dos Paladines = dos |
| `PALADIN_023` | Guardia de los Caídos | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (5 jugadores) · UI_PENDIENTE | reducción solo bajo 35 %, ventana +30, no cura, vence |
| `PALADIN_024` | Égida Celestial | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 y 5 jugadores) · UI_PENDIENTE | amplificación hasta 3 Fe con tope ×2 |
| `PALADIN_025` | Avatar del Protector Absoluto | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 jugador) · UI_PENDIENTE | reducción, control, empuje, escudos amplificados, se apaga al morir |
| `PALADIN_026` | Resurrección Masiva Sagrada | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (5 jugadores) · UI_PENDIENTE | hasta 4, éxito parcial, nadie vuelve = un reembolso, salida de un objetivo, dos Paladines |
| `PALADIN_027` | Cúpula de Salvación | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 jugador) · UI_PENDIENTE | una vez por persona, Party, Paladín muerto, MaxObjetivos, vence |
| `PALADIN_028` | Juramento de Eternidad | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (5 jugadores) · UI_PENDIENTE | grupal con tope por golpe |
| `PALADIN_029` | Milagro de la Última Luz | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 jugador) · UI_PENDIENTE | cura, purifica y escuda a vivos; no revive |
| `PALADIN_030` | El Legado del Primer Paladín | IMPLEMENTADA | AUTOMATIZADA_APROBADA | MOTOR_APROBADA (1 jugador) · UI_PENDIENTE | vida, reducción, amplificación de escudos recibidos sin propagarse |

Además, para todas: catálogo, índice, categoría, recarga exacta, costo y que ninguna hace daño (`paladin-catalogo.spec.luau`); manejador registrado (regla 21); y una regla estática que exige un caso por SkillId en el banco. El banco cubre también la Fe (ganancia, deduplicación, intervalo, ventana, tope, reinicio, cobro único), combinaciones de Avatar, Legado, Égida y Bastión con dos Paladines, el Escudo de Roble, la limpieza y el estrés (50 lanzamientos, 20 ciclos). **Simulado**: el motor de daño, la red, la física y Roblox son dobles.

## 9. Verificación automática

- Specs: `paladin-catalogo`, `paladin-reglas`, `paladin-resurreccion` y, desde el 15/12,
  `paladin-servidor` (el `PaladinManager` real con dobles: 57 casos).
- Regla estática 21 (manejadores registrados, sin daño, `FeCargas` solo del servidor, sin
  remote de Fe) y contratos de `aplicarDanio`, `Resurrecciones.Revivir`,
  `PaladinManager.revivir`, `pagarFe`, `cobrar` y el Chatarrero.
- Mutaciones detectadas (14/12): Fe > 5; doble ganancia por el mismo golpe; doble gasto;
  escudo infinito; redirección recursiva; revivir el mismo DeathId dos veces; revivir a un
  vivo (reglas y servidor); revivir entre instancias (reglas y manejador); recarga larga
  borrada (config) y sin persistir (motor); tarjeta de barra sin validar; barra de otra
  clase; Fe sin reembolso si nadie revive; Chatarrero con registro propio; renovar un
  escudo por encima del tope; ignorar el resultado asíncrono del revive; no avisar un fallo
  de recarga; redirigir a un guardián no atacable. Son 20 en total.

## 9 ter. Cierre técnico (15/12, 19:59)

- **Mutaciones:** 47 aplicadas y revertidas, 47 detectadas (Fe, escudos, mitigación, vida
  máxima, redirección, prevención, Cúpula, Guardia de los Caídos, resurrecciones, escudo físico,
  limpieza y mecánicas que dejan de aplicarse). Tres escaparon al principio (cobro doble de Fe
  con Fe sobrante, tope de vida que el balance no alcanza, bloqueo aleatorio medido con una sola
  tirada) y una por un texto mal escrito; se agregaron o endurecieron sus pruebas.
- **Correcciones:** el Escudo de Roble se regalaba de nuevo si se vendía y se volvía a elegir
  Paladín (ahora una vez por cuenta, campo opcional `RegalosClase`); la Purificación cobraba sin
  nada que purificar; la Guardia Devota cobraba si el escudo se desequipaba entre la validación y
  la aplicación; la Cúpula ignoraba `MaxObjetivos`; 001, 004 y 007 no pasaban por el cobro de Fe
  (hoy 0: robustez); Alas devolvía solo la Fe base.
- **Revisión de seguridad propia** (no independiente): sin altos ni medios abiertos. Verificado:
  la Fe no viaja del cliente (regla 21), cobros y reembolsos una vez, escudos con topes, sin daño
  duplicado ni redirección a zonas seguras, entre instancias o circular, sin resurrección de
  vivos ni doble, casteos cortados al cambiar de clase y revalidados al terminar, objetivos
  validados por el servidor, recargas persistentes intactas. Decisiones abiertas en §11.

## 9 bis. Revisión de seguridad independiente (14/12)

Sobre el commit `a14afdf`: sin hallazgos altos; 4 medios y 6 bajos. Corregidos: el revive
cobraba aunque fallara después (ahora `AlTerminar` y reembolso, también en el Chatarrero);
la redirección no miraba si el guardián era atacable; renovar un escudo pasaba el tope
total; reservas que quedaban colgadas al reintentar o cambiar de clase; la fuente no
quedaba en combate si la redirección se llevaba todo el golpe; estado por combatiente que
podía quedar retenido (se borra al morir y salir, con poda de vínculos cada 5 s); revive
sobre el vacío; el revive regalaba recurso a clases sin maná; trabajo extra por golpe en
`factorRecibido`. Queda como decisión el filtro del Chatarrero (§6).

## 10. Roblox Studio (19/12: motor ejecutado; interfaz pendiente)

Ejecutado en el motor (19/12), con evidencia en el log de Studio: personaje R15, las 30
con jugador y muñeco enemigo, solo y en Party de 5, dos Paladines, Paladín y Chatarrero
compitiendo, muerte y reaparición dentro y fuera de la ventana, `DanioInevitable`, 50
lanzamientos y 20 cambios de clase. Resultados, defectos y observaciones en
`docs/qa-paladin-studio.md`; cómo repetirlo en `tools/qa-studio/README.md`.

Pendiente (necesita una persona): latencia real;
Paladín y Chatarrero compitiendo por la misma caída; muerte/reaparición dentro y fuera de
la ventana; jefe con `Invulnerable`/`DanioInevitable`; K, candado y 6×16 con pociones;
mouse, táctil y mando; resoluciones y `UIScale`; 50 lanzamientos, 20 entradas/salidas y
cambios de clase sin fugas.

## 11. Pendientes

Estado: **CERRADO TÉCNICAMENTE — VALIDACIÓN FUNCIONAL EN STUDIO PENDIENTE.** No es «Paladín validado» ni producción GO.

- La parte del §10 que necesita una persona (interfaz, táctil, mando, resoluciones, VFX) y la persistencia con DataStore en el place publicado.
- Revisar que el place publicado tenga un `SpawnLocation` neutral (QA-ENT-01; el autodiagnóstico ahora lo avisa).
- Decidir si las protecciones que el Paladín se dio a sí mismo sobreviven a un cambio de clase (hoy sí, hasta vencer).
- Arte, animaciones y sonidos finales (los visuales son provisionales).
- Balance real de las 30 fichas (y confirmar: renovación de escudos por pulso de la 021; dos
  Corazones de Mártir de Paladines distintos salvan dos veces, confirmado en el motor; inmunidad de jefes a provocar).
- Durabilidad del escudo físico: el proyecto no tiene durabilidad de equipo.
- Resuelto y quitado de esta lista: el reaparecer automático de Roblox (14/12) y el lugar de
  regreso seguro (15/12).
