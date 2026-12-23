# QA del Paladín en Roblox Studio (19/12)

Primera validación del Paladín **dentro del motor de Roblox**: el juego real, sin dobles,
ejecutado en Roblox Studio en la PC del dueño (Windows, Studio 0.751), con dos suites
automáticas y el log de Studio como evidencia. Herramienta y procedimiento en
`tools/qa-studio/README.md`.

**Lo que esto es y lo que no:** son pruebas de servidor y de remotes reales en el motor, con
un jugador (modo Play) y con cinco (servidor local de Studio con 5 clientes). No reemplazan
la parte que necesita una persona mirando la pantalla, tocando o usando un mando (§6).

## 1. Entorno

| | |
| --- | --- |
| Rama / HEAD probado | `fase-4-economia`, código de `31f15a2` más las correcciones de esta QA |
| Place | armado con Rojo desde el repo (`tools/qa-studio/qa.project.json` y `qa-multi.project.json`), con una plataforma y un `SpawnLocation` neutral en el origen; **no** es el place publicado |
| Datos | place sin publicar: perfiles en memoria (ningún perfil real tocado); sin DataStore |
| Un jugador | `ejecutar.ps1`: plugin local temporal → `StudioTestService:ExecutePlayModeAsync` → la suite corre en el servidor y un cliente de QA usa los remotes reales |
| Cinco jugadores | `ejecutar-multi.ps1`: servidor local con `Player1`…`Player5` (A Paladín, B Chatarrero fuera de la Party, C víctima, D segundo Paladín, E compañero) |
| Evidencia | `%USERPROFILE%\raidblox-qa\informe-*.txt` (una línea `[QA] CASO` por caso) y el log completo de Studio de cada corrida |

## 2. Resultados

| Corrida | Aprobados | Fallas | Observados | Pendientes | Errores del servidor |
| --- | --- | --- | --- | --- | --- |
| Un jugador, final (16:19) | 155 | 1 (de la prueba, corregida: §4) | 4 | 9 (necesitan otro jugador: cubiertas en la de cinco) | 0 |
| Un jugador, repetición de 002, 015 y 024 con la medición corregida | 48 | 0 | 4 | 0 | 0 |
| Cinco jugadores, con la corrección de Alas (v6) | 34 | 0 | 9 | 0 | 0 |
| Cinco jugadores, con la 023, la ventana de 150 s y el vencimiento (v7) | 37 | 0 | 9 | 0 | 0 |
| Un jugador, completa, con los equipos de facción (19:31, commit `4cc4b69`) | 156 | 0 | 4 | 9 (las mismas, cubiertas en la de cinco) | 0 |
| Solo facciones (`-Solo Facciones`, 19:23) | 11 | 0 | 1 | 0 | 0 |

Cada una de las **30 habilidades** tuvo su activación real (caso A) aprobada en el motor:
21 en la de un jugador y las 9 que exigen a otro jugador (003, 011, 013, 014, 018, 019, 023,
026, 028) en la de cinco. La matriz por SkillId está en `docs/paladin.md` §8 bis.

### Qué se comprobó en el motor

- **Arranque:** `CharacterAutoLoads` apagado; el coordinador carga el primer personaje; catálogo 30, reparto 8/8/8/6.
- **Clase y Escudo de Roble:** `ElegirClase` por el remote real; el escudo se regala una vez por cuenta y queda equipado; volver a elegir Paladín no regala otro.
- **Fe:**
  - un golpe hostil real da 1; un segundo a 0,2 s no da;
  - desde 0, golpes cada 0,8 s durante 5,2 s dan exactamente 4 (ventana deslizante de 6 s);
  - tope 5; vuelve a 0 al morir y al cambiar de clase;
  - la barra de la pantalla muestra 5 segmentos con los mismos encendidos que el servidor;
  - un `FeCargas = 99` puesto por el cliente no llega al servidor.
- **Las 30 habilidades:**
  - sin Fe y sin maná: rechazo sin recarga ni cobro, con el motivo que ve el jugador;
  - activación por `UsarHabilidad`: cobra lo de la ficha y entra en recarga, con el efecto medido con un golpe controlado de 100;
  - repetir en recarga no cobra;
  - objetivo inválido (sin aliado, aliado a 200 studs, nadie caído): rechazo con motivo y sin cobro.
- **Defensas:**
  - Bastión −20 %, Manto −15 %, Bastión Inquebrantable −40 %, Avatar −30 %;
  - escudos de 151 a 327 que absorben el golpe, el mágico solo contra lo mágico;
  - topes por Paladín y total (dos Paladines sobre la misma persona: 302 de 2 × 300; la Égida Celestial llegó a 685, la vida máxima: el tope total actuó).
- **Redirección:** 100 de daño a la víctima se reparte 60/40, 70/30, 30/70, 50/50 y 75/25 según la habilidad. La suma es 100 y el Paladín gana 1 de Fe.
- **Prevención letal:** el Corazón de Mártir salva una vez, el segundo golpe letal mata y `DanioInevitable` no se previene. Dos Paladines sobre la misma persona: dos salvadas (la decisión documentada).
- **Provocación:** provoca al enemigo y no le hace daño.
- **Purificación:** quita un debilitamiento real (−30 % Defensa).
- **Resurrecciones:**
  - individual: un personaje, cobra 80 de maná y 1 de Fe;
  - masiva con 2 caídos: vuelven los dos;
  - masiva con uno que se desconecta durante el casteo: vuelve el otro;
  - nadie caído: no cobra;
  - reservada antes de vencer y terminada después: vuelve;
  - con la ventana vencida: no se reserva;
  - «Reaparecer ahora» durante un rescate: se rechaza (`Rescate`) y el rescate termina;
  - muerte vieja (reapareció solo): no se puede resucitar ni cobra;
  - Paladín y Chatarrero a la vez: un solo regreso;
  - el Chatarrero revive a alguien fuera de su Party (regla del desfibrilador).
- **Muerte y reaparición:**
  - fuera de la Guerra: revivible, ventana de 120 s, «Reaparecer ahora» desde los 5 s, un solo personaje;
  - morir durante un casteo no deja la habilidad en recarga.
- **Estrés:** 50 usos seguidos y 20 cambios de clase ida y vuelta, sin errores del servidor. La memoria del proceso de Studio varió 3370 → 3365 MB (dato de Studio local, no de producción).
- **Simulador de cargas:** dos pedidos concurrentes dan `Ocupado`; nunca más de una carga física por jugador.

## 3. Defectos

| Id | Severidad | Habilidad o sistema | Reproducción | Esperado | Observado | Causa raíz | Corrección | Regresión | Nuevo ensayo |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| QA-PAL-01 | **Alta** | `PALADIN_018` Alas de Custodia | Party A (Paladín) + C; A lanza la 018 sobre C a 6, 10 o 20 studs en suelo plano | A se desplaza junto a C y le da el escudo | Siempre «No hay un camino libre hasta tu aliado.», sin cobro: la habilidad no se podía usar nunca | El punto de llegada quedaba a 3 studs del centro del aliado y la caja del cuerpo del Paladín (4,1 de ancho) tocaba el `HumanoidRootPart` y el `UpperTorso` del propio aliado; además el aliado contaba como obstáculo | La llegada se separa lo que miden los dos cuerpos (`max(3, (ancho A + ancho C)/2 + 0,5)`) y `Desplazamiento.LugarSeguro` acepta `Ignorar` (opcional; sin ella nada cambia) con el modelo del aliado | Caso 018 del banco: separación y aliado ignorado (las dos mutaciones se detectan) y `PALADIN_018-MP-A` en Studio | **APROBADO** en Studio: maná −80, Fe −1, escudo 118 sobre C, un golpe de 100 queda absorbido |
| QA-ENT-01 | Media (configuración) | Aparición | Place sin `SpawnLocation` neutral; un jugador sin equipo («Ignorar Guerra») muere y reaparece | Aparece en un lugar legítimo | Aparece en (0, 103, 0) sobre el vacío y muere a los 2,4 s; repetido, deja al jugador muriendo en bucle | Sin `SpawnLocation` neutral, Roblox usa el origen del mapa. El place publicado no se pudo revisar desde acá | El autodiagnóstico de arranque avisa si no hay ningún `SpawnLocation` neutral y habilitado; el place de QA trae uno | Línea del autodiagnóstico (no aparece en el place de QA, que tiene spawn) | Reapariciones seguidas sin muertes en todas las corridas. **Revisar el place publicado** |

## 4. Fallas de la prueba (no del juego), corregidas

- El maná se regenera durante el casteo y la espera: ahora el cobro se mide con el **mínimo** observado en cada frame. Hubo dos casos, la activación y la repetición en recarga de la 015.
- El anti-cheat devuelve al jugador a donde estaba si se le asigna un `CFrame` a mano. Por eso los traslados de la suite pasan por `AntiCheat.Mover` (el mismo camino que `DebugStudio`), y así se cayeron las fallas de distancia.
- La ventana de 6 s de la Fe es deslizante: la prueba arranca de 0.
- 40 cambios de clase seguidos activan `RATE_LIMITED`, que es la protección del puente. La prueba espera entre cambios.

## 5. Observaciones (no son defectos; algunas piden decisión)

- **Zona de pruebas y Guerra:** en Studio y con `ModoPruebas`, todos entran a un equipo de la Guerra, y ahí la muerte es rápida (5 s, sin resurrección). Para probar resurrecciones hay que activar «Ignorar Guerra».
- **Place sin publicar:** `ParcelaManager` no arranca y la Subasta queda sin handlers (no hay DataStore). Es esperable.
- **Cambio de clase:** las protecciones que el Paladín se dio a sí mismo (reducciones, escudos, vida extra) y la reducción del Avatar siguen activas hasta vencer con la clase nueva. Lo que sostiene (Avatar, zonas, vínculos, cúpula, Fe) se corta. Es el diseño documentado («lo recibido queda»); hoy solo los probadores pueden cambiar de clase. **Decisión pendiente** si se habilita el cambio de clase para todos.
- **Mensaje del desfibrilador:** cuando la única caída ya está reservada por otro, dice «No hay ningún aliado caído cerca» en vez de «Otro ya lo está resucitando». Es un detalle de texto (deuda baja).
- **Log del cliente:** «Datos cargados» sale dos veces. Es cosmético.
- **Herramienta de Studio:** un servidor local lanzado por línea de comandos reutiliza el place de la última prueba lanzada desde el menú. Por eso `ejecutar-multi.ps1` pide un paso manual por corrida.

## 6. Pendiente (necesita una persona o el place real)

- Interfaz: K, candado, 6×16 y barras extra, arrastrar habilidades y pociones, recargas visuales, pantalla de muerte, espectador, cámara restaurada.
- Táctil, mando, resoluciones y escalas de interfaz.
- VFX, animaciones y sonidos (provisionales).
- Persistencia real (DataStore): recargas largas y Escudo de Roble tras reconectar en el place publicado.
- Escenarios del guion del coordinador que dependen del mapa o del modo (Arena, Guerra, mazmorras, lava, vacío, trampas, teleport, incidentes de plataforma, `StreamingEnabled`): `docs/combate.md`.
- Jefes reales con `Invulnerable`/`DanioInevitable` (probado con un muñeco que lleva el atributo).
- Latencia real y FPS: no se miden con estas suites.
