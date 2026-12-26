# Changelog

Qué cambió y por qué, de lo más nuevo a lo más viejo. Lo que está en una rama se dice que está en una rama: acá
nada figura como fusionado, publicado o desplegado si no lo está.

**Estado del repositorio:** se genera con `./tools/estado.sh` y se lee en `docs/estado-git.md` — rama, último commit, estado de los dos PR y sello de versión. Acá no se
copia, para que no envejezca. Lo estable: PR #1 y #2 **abiertos, sin fusionar**; en `main` solo las fases 1 y 2;
nada publicado desde la sesión de pruebas del 08/11.

---


## 25/12 — Profeta: bendiciones de 10 min, íconos y ventana de buffs

- 32 bendiciones de 10 min estilo Lineage 2 (PROFETA_031–062): sin selección a la Party, con selección a ese jugador.
- Motor: Dormir y Miedo, resistencia mental, daño crítico, defensa contra críticos, elemento del arma (Sagrado, Oscuridad), control por tipo y respiración bajo el agua.
- Íconos en vector armados con EditableImage, y ventana de buffs recibidos. Studio `-Solo Profeta` 67/67.

## 25/12 — Profeta (antes Buffer)

- El Buffer pasa a ser el Profeta, con 30 habilidades (`docs/profeta.md`). Datos v9: el perfil Buffer migra a Profeta con barras, recargas y talentos. El Buffer del Summoner no cambia.
- Motor: precisión, esquiva extra, regeneración de vida, resistencia elemental extra, duración de controles, curas hechas, vida máxima que conserva la vida absoluta e `ImpactoEnCurso`. Todos genéricos y apagados para las demás clases.
- Studio: `-Solo Profeta` 34/34 (un jugador).

## 25/12 — Guerrero

- 30 habilidades GUERRERO_001–030 con Furia, combos propios y hemorragias del motor (`docs/guerrero.md`). Tajo, Golpe Brutal, Torbellino y Grito de Guerra conservan números y recargas; Grito pasa a ser solo de Party.
- HUD de Furia y combos. Migración v8 de los ids viejos del Guerrero (barras, barras visuales, recargas).
- Sin armas a dos manos en el catálogo: doble arma = Dagas Gemelas.
- Studio: `-Solo Guerrero` 33/33.

## 25/12 — Archimago (antes Mago)

- El Mago pasa a ser el Archimago, con 30 hechizos (`docs/archimago.md`). Datos v8: el perfil Mago migra a Archimago con barras, recargas y talentos.
- Motor: casteo instantáneo, costo cero, maná máximo temporal, invulnerabilidad de clase e impactos marcados, todos genéricos y apagados para las demás clases.
- Studio: `-Solo Archimago` 34/34; Paladín de un jugador 156/0 tras los cambios del motor.
- Barra de casteo sobre la cabeza y efectos en las manos del Mago Elemental.
## Sin fusionar — rama `fase-4-economia`

### 2026-12-25 · VFX del Mago Elemental

- Las 80 habilidades tienen efecto propio en el cliente:
  - carga del casteo y proyectiles con estela;
  - explosiones con ondas, escombros, luz, sacudida y pulso de pantalla;
  - rayos quebrados, zonas vivas (tormentas, tornado, lluvia, terremoto, árbol, noche, plaga);
  - meteorito, tsunami, sombras y muro que sube.
  [VFX](docs/vfx.md).
- Paquete de 13 texturas propias para subir (`assets/vfx`). Mientras no se suban, se usan las de Roblox.
- Arreglo: el remote de habilidades aceptaba solo los índices 1 a 40. Las 40 habilidades de Electricidad, Vida,
  Muerte y Veneno del Mago Elemental no se podían usar nunca.
- Studio `-Solo VfxMago`: las 80 lanzadas por el remote real, con lo que dibujó el cliente en cada una.

### 2026-12-25 · Gemas, Joyería y equipo de 18 ranuras

- 100 piedras para extraer con pico, del Diamante (nivel 100) a la Piedra pómez (nivel 1). Con Minería N se extrae
  hasta la N×2. La extracción falla más cuanto más alta la piedra (100% → 2%) y la veta se agota igual.
- Profesión nueva, Joyería (Mesa de Joyero): talla las gemas y las engarza en anillo, aro, brazalete o collar.
- Equipo: 6 piezas de armadura (defensa física) y 9 de joyería (defensa mágica). Defensa física y mágica separadas.
  Los perfiles pasan Accesorio 1/2 a Anillo 1/2.
- Studio: `-Solo Gemas` 17/17. [Gemas y joyería](docs/gemas-joyeria.md).

### 2026-12-25 · Guerra: los nodos entregan siempre

- Árboles, rocas y vetas de la arena entregan materiales haya o no partida y juegues o no. En partida y en un
  equipo, como siempre (carga del equipo); si no, a la mochila (Madera, Piedra, Mineral de Hierro), con espera
  personal por nodo y sin agotarlo para los demás. Studio `-Solo Recoleccion`: los tres recursos entregan y
  respetan la espera. [Guerra de Arquitectos](docs/guerra-arquitectos.md).

### 2026-12-22 · Chamán · Sanador sin maná · Arcanista

- **Chamán** (clase nueva `Chaman`): 30 habilidades CHAMAN_001–030 (8/8/8/6, calidades del catálogo). Tótems
  reales con vida (cupo 2, 4 en Avatar, reemplazo del más viejo en una decisión), maldiciones sobre estadísticas
  derivadas, controles del motor en PvE y PvP, y legendarias (Avatar, Apocalipsis, Congelar, Juicio, Cúpula,
  Legado con escudo desde el daño evitado medido). Extensiones genéricas del motor (modificadores nuevos,
  confusión, penalización de recarga). Studio `-Solo Chaman`: 34 de 34. [Chamán](docs/chaman.md).
- **Sanador**: ya no da, restaura, regenera ni transfiere maná (orden de separación con el Arcanista). 008, 010,
  013 y 018 reconvertidas (Impulso Vital, Manto de Consuelo, Juramento de Rescate, Manantial de Vida); 024, 025,
  028 y 030 sin su parte de maná; las resurrecciones devuelven sin recurso. Studio `-Solo Sanador`: 11 de 11.
- **Arcanista** (clase nueva): transferencia de maná con las reglas firmes (120 % / 80 % en Sobrecarga / 120 %
  a otro Arcanista), Energía Arcana y Sobrecarga, controles y tres proyectiles de afinidad. Studio
  `-Solo Arcanista`: 28 de 28. [Arcanista](docs/arcanista.md).

### 2026-12-22 · Barras: arrastrar desde Habilidades (K) · Ventanas: el arrastre vuelve a andar

- Con el candado abierto, una habilidad se arrastra desde K a cualquier casilla visible de las barras (vacía o
  ocupada); una tarjeta soltada sobre K se quita de la barra. Mismo pedido validado por el servidor. Studio:
  6 de 6 (BAR-K-*).
- El arreglo del 21/12 de las ventanas comparaba el objeto de entrada del clic, que Roblox reusa en cada clic
  del mouse: solo andaba el primer arrastre. Ahora se descarta solo un aviso repetido en el mismo instante.
  Studio `-Solo Ventanas`: 34 aprobados, 0 fallas.

### Sanador

- Catálogo de 30 técnicas con los cuatro identificadores históricos del perfil, recargas exactas de categoría y soporte de Party en el motor compartido.
- Los marcos muestran vida, recurso y efectos con selección por clic, toque o mando. Se sumaron pruebas locales y una suite de humo en Studio.
- Las 30 técnicas quedan **Implementado sin verificar** hasta completar su validación en Studio. [Sanador](docs/sanador.md).

### 2026-12-21 · Summoner en PvP

- Todo lo que el Summoner y sus invocaciones le hacen a un NPC vale contra un jugador en PvP (decisión del
  dueño). Nuevo: Nova corre 6 studs a un jugador (provisional) y el Rugido provoca a un jugador: sus
  habilidades a un enemigo van a la invocación mientras dure. Solo para lo que lanza una invocación.
- En Studio (`ejecutar-multi.ps1 -Solo Summoner -SinMenu`): 26 de 26. Detalle en `docs/summoner.md` §8.2.

### 2026-12-21 · Ventanas: un clic en el título ya no maximiza

- El clic llegaba a la franja de agarre y al texto del título a la vez y contaba como doble clic: la ventana
  se agrandaba y no se arrastraba. Ahora escucha solo la franja. El botón ⋮ se dibuja con tres puntos (el
  carácter no está en la fuente), el contenido se recorta adentro de la ventana y el Chat de voz tiene un
  mínimo en el que entra. Studio `-Solo Ventanas`: 28 aprobados, 0 fallas.

### 2026-12-21 · Ventanas: organización rápida para tablet, móvil y consola (validación con una persona pendiente)

- Un solo botón **⋮** junto a la X (reemplaza a ✥ ▢ ⟲) con posiciones (izquierda, centro, derecha, original) y
  tamaños (compacto, mediano, pantalla completa). En tablet y escritorio, izquierda/derecha dejan dos ventanas
  lado a lado si cada mitad es legible; en el teléfono no hay mitades ni compacto.
- Los presets usan la misma geometría y el mismo guardado que un arrastre (`Ajustes.Ventanas`, perfiles
  Escritorio y Movil; perfil de consola evaluado y no agregado).
- Doble clic o doble toque en el título: pantalla completa y vuelta. Toda la barra de título se agarra; en
  táctil la esquina ◢ de redimensionar se ve.
- Modo ajuste con mando o teclado: LT/RT (Z/C) recorre los presets, LB/RB (Q/E) pasa a otra ventana; la ayuda
  muestra solo los controles del dispositivo en uso.
- En Studio (`ejecutar.ps1 -Solo Ventanas`): 26 aprobados, 0 fallas, 3 pendientes de entrada real (tarea T-021).
  La suite completa del Paladín después del cambio: 156 aprobados, 0 fallas.

### 2026-12-20 · Geómetra: cierre funcional en Studio (validación con una persona pendiente)

- **Simetría de Protección (023):** al morir o irse un Geómetra solo se borra la reserva que sigue siendo la
  suya. Antes, con dos Geómetras sobre el mismo aliado, la muerte del primero borraba también la del segundo.
- **Efectos:** un daño en el tiempo cuyo tipo empieza con «Sangrado» (el del Geómetra y el del Summoner) se ve
  como Sangrado, no como Veneno.
- **Desplazamiento:** la caja del cuerpo en el destino ya no baja del suelo (se recorta abajo; nunca rechaza algo
  que antes se aceptaba). Antes, con un cuerpo de 6 studs o más (el Geómetra con báculo) se rechazaban destinos
  llanos y libres; afectaba a todo desplazamiento validado. Las suites del Paladín (156/0 y 37/0, con Alas de Custodia)
  pasaron con el arreglo final.
- **QA en Studio:** el Geómetra con un enemigo real (EnemyManager, R15 sin anclar): las 30 en las dos runas con
  costo, recarga y efecto observable, el Impulso (007) en 10 casos, seguridad, recargas largas y limpieza; y una
  suite de cinco jugadores (`ejecutar-multi.ps1 -Solo Geometra -SinMenu`, sin paso a mano) con la Simetría
  (023), la Ascensión (027) y el Impulso en PvP: 38 de 38.
- Pruebas puras nuevas para la Simetría (tope, vencimiento, dos Geómetras) y dos mutantes más (15, 14
  detectados; «reembolso doble» sigue equivalente y está razonado en `docs/geometra.md`).
- Falta lo que mira una persona y la reconexión con DataStore (T-020). Producción: NO-GO.

### 2026-12-20 · Gestor universal de ventanas (implementado; validación con una persona pendiente)

- Toda ventana de contenido se mueve por el título, se redimensiona desde los cuatro bordes y las cuatro
  esquinas, queda siempre dentro de la pantalla, pasa al frente al tocarla y trae ✥ (ajustar con mando o
  teclado), ▢ (maximizar) y ⟲ (original) junto a la X. Lo hace `VentanaManager` sobre la matemática pura de
  `ReglasVentanas`; `UIKit.Ventana` registra sola sus 29 ventanas y el Mapa se registra a mano.
- Posición y tamaño se guardan normalizados en `Ajustes.Ventanas` (escritorio y móvil por separado) al
  soltar, una vez por ventana cada 1,5 s, validados en el servidor; «Restablecer posiciones y tamaños de
  ventanas» en Personaje. Sin DataStore nuevo ni cambio de versión de datos.
- Habilidades (K) y Mochila se reacomodan cuando quedan angostas. Mover una ventana nunca arrastra una
  tarjeta ni un objeto. Muerte, ganzúa y arrastre de tarjetas quedaron por encima de las ventanas.
- Corregido por la QA: Habilidades no se dibujaba al abrirse por un camino que no fuera K o el +.
- Pruebas: 24 puras, regla estática 26. **En el motor de Roblox** (`ejecutar.ps1 -Solo Ventanas`): 19
  aprobados y 0 fallas (las 9 ventanas clave en bordes, esquinas, 8 redimensiones, maximizar, reabrir,
  cancelar y cerrar durante el arrastre; 9 resoluciones; EscalaUI; foco; persistencia con una sola escritura
  por arrastre; reinicio del personaje; contenido responsivo; modo ajuste; restablecer). Pendientes: mouse,
  dedo y mando reales (tarea T-021).

### 2026-12-20 · Geómetra: clase nueva de 30 técnicas (código completo, validación funcional pendiente)

- Clase **Geómetra** («Arquitecto Arcano / Maestro de Vectores»), `GEOMETER_001…030`, categorías 8/8/8/6,
  recargas exactas de 120/600/1200 s persistidas por SkillId. Runas duales decididas por el servidor con el arma
  del perfil: física (espada, daga, sin arma; escala con Ataque) o mágica (báculo; Poder); arco, ballesta,
  escudo o arma rota no sirven.
- Nodos, conexiones y figuras (triángulo, cuadrilátero, hexágono) validados con matemática real
  (`ReglasGeometria`), en un registro autoritativo por jugador (`PlanoGeometra`) con dueño, instancia y
  generación; consumo único; nodos móviles que suspenden la figura que deforman; nada se persiste.
- Construcción rápida transaccional por `AccionClase`: valida cada vértice como un anclaje manual y cobra
  exactamente n × 001 + n × 004 con `CombatManager.CobrarCompuesto` (nuevo, todo o nada).
- Campos con topes por pulso y por objetivo, muros sobre conexiones, desvío de proyectiles
  (`ProyectilesManager.RegistrarDesvio`, nuevo) y la Ascensión (027) por `Resurrecciones` con reserva,
  revalidación al terminar el casteo y reembolso único.
- `GeometraUI`: panel y vista previa de la construcción rápida (teclado y mouse, táctil y mando).
- Pruebas: reglas, plano, catálogo, servidor real con dobles y una matriz con un caso por técnica (1103 en total,
  0 fallas); regla estática 25; 13 mutaciones, 12 detectadas y 1 equivalente documentada.
- **En el motor de Roblox** (Studio, un jugador, `ejecutar.ps1 -Solo Geometra`): 39 aprobados; 29 técnicas con
  maná y recarga iguales a la ficha; 023 y 027 rechazan bien sin cobro (falta la activación con dos jugadores);
  007 pendiente (el muñeco de QA no es un cuerpo desplazable). La QA encontró y se corrigió un falso «dentro de
  algo» al anclar junto a un escalón. Falta lo que mira una persona (tarea T-020). Detalle en
  [docs/geometra.md](docs/geometra.md).

### 2026-12-19 · Facciones: Neutral en blanco, datos v6 y equipos de Roblox (etapas D y E)

- Tus tres decisiones: la neutral se llama **Neutral** y se ve **blanca**; renombre, migración y equipos en la
  misma tanda; un solo tipo `Types.Faccion` para jugadores y NPC.
- Antes de tocar nada, la tabla de hostilidad quedó congelada contra el `BandoManager` real
  (`tests/facciones.spec.luau`); pasó el renombre y los equipos sin cambios.
- **Datos v6**: `Violeta` → `Neutral` en cada perfil al cargarlo (`MigracionesDatos`, sacado de `DataManager` para
  probarlo). Idempotente; un valor corrupto queda Neutral. **Hay que republicar todos los places juntos.**
- Blanco en aura, panel, chat, nombre (⚪), estandarte y tienda.
- `FaccionesManager`: equipos Neutral (White), Rojo (Really red) y Azul (Really blue). La Guerra toma al jugador
  prestado y al soltarlo lo devuelve a su facción (antes quedaba sin equipo). `GuerraUI` ya no confunde el equipo
  de facción con el reino.
- Reglas estáticas 23 (sin «Violeta» en `src/`) y 24 (un solo dueño de `Player.Team`); el autodiagnóstico avisa si
  falta un equipo. 24 pruebas nuevas; 19 de 19 mutaciones detectadas.
- **En el motor de Roblox** (Studio, suite automática `ejecutar.ps1 -Solo Facciones`): 11 de 11 aprobados, 0
  errores del servidor; el aura sale 235,235,240 y el nombre con ⚪. Falta que lo mire una persona (tarea T-019).

### 2026-12-19 · Revisión de documentación y comentarios

- README: el estado ya no dice que nada se probó en Studio; suma las clases de 30 habilidades, el Mago Elemental,
  el Paladín y el ciclo de muerte, cada una con su estado real. Producción sigue NO-GO.
- Índice de `docs/`: sin la cuenta fija (decía 40, son 60) y con los cinco documentos que faltaban (Summoner, las
  dos QA y dos históricos).
- `summoner.md` decía en el encabezado que no había código: ahora dice hitos A a K hechos y congelado.
  `combate.md` contaba 7 clases: son 13.
- `instalacion.md`: cuenta de pruebas al día y sección nueva de QA automática dentro de Studio. `tools/README.md`:
  las herramientas que faltaban en la tabla (`estado.sh`, `sellar-version.sh`, `importar-inventario.py`,
  `qa-studio/`).
- `tareas-studio.md`: T-017 (confirmar el `SpawnLocation` neutral del place publicado) y T-018 (lo del Paladín que
  solo puede mirar una persona).
- Comentarios: quién usa `Desplazamiento`, qué revisa el autodiagnóstico, el estado del `PaladinManager`, y por
  qué las suites de QA son `--!nonstrict`. Sin cambios de comportamiento.

### 2026-12-19 · Paladín en el motor de Roblox (CERRADO TÉCNICAMENTE — VALIDACIÓN FUNCIONAL PENDIENTE)

- QA dentro de Roblox Studio, sin dobles (`tools/qa-studio`): una suite de un jugador (modo Play por
  `StudioTestService`) y una de cinco jugadores (servidor local con 5 clientes). Las 30 habilidades activadas por
  el remote real y aprobadas; Fe, defensas, redirección, prevención letal, resurrecciones, Chatarrero, muerte y
  reaparición, estrés y simulador de cargas. Informe en `docs/qa-paladin-studio.md`.
- Corregido (alta): Alas de Custodia (`PALADIN_018`) no se podía usar nunca: aterrizaba dentro del cuerpo del
  aliado. Ahora se separa lo que miden los dos cuerpos y `Desplazamiento.LugarSeguro` acepta `Ignorar` (opcional).
- Autodiagnóstico: avisa si el place no tiene ningún `SpawnLocation` neutral (sin él, quien no tiene equipo
  reaparece sobre el origen del mapa).
- Sin cambios de balance. **Interfaz, táctil, mando, VFX y persistencia real: pendientes. Producción: NO-GO.**

### 2026-12-15 · Cierre técnico del Paladín (CÓDIGO COMPLETO — STUDIO PENDIENTE)

- Banco del servidor: el `PaladinManager` real ejecutado con dobles del motor (`tests/paladin-servidor.spec.luau`,
  57 casos): las 30 habilidades con éxito, rechazo y bordes; Fe; combinaciones; Escudo de Roble; limpieza y estrés.
  Regla estática nueva: un caso por SkillId.
- Correcciones: el Escudo de Roble se regala una vez por cuenta (campo opcional `RegalosClase`, sin subir la versión
  de datos); la Purificación no cobra sin nada que quitar; la Guardia Devota no cobra si el escudo se desequipó antes
  de aplicar; la Cúpula respeta `MaxObjetivos`; 001, 004 y 007 pasan por el cobro de Fe; Alas devuelve toda la Fe.
- Corredor de pruebas: dobles opcionales de servicios y globales de Roblox para ejecutar módulos de servidor.
- 47 mutaciones detectadas. Sin cambios de balance. **Sin probar en Studio. Producción: NO-GO.**

### 2026-12-15 · Estabilidad de incidentes y reservas de mazmorras derrotadas

- **Incidentes:** se cierran tras 20 s seguidos con 3 o menos cargas colgadas
  (`EstabilidadIncidente`); si vuelven a ser 4 o más, sigue el mismo episodio. Una apertura y un
  cierre por episodio; protegidas las cargas del episodio durante la observación.
- **Mazmorra derrotada:** las muertes de esa instancia dejan de ser resucitables (mismo DeathId),
  se cancelan sus reservas con aviso a los reanimadores y reaparecen a los 5 s fuera de ella. Una
  resurrección ya cargando no se cancela con otra carga: se rechaza al validar, con su resultado y
  reembolso una vez.
- **Grupo entero caído con intentos:** 5 s y se cancelan solo las reservas que ya no se pueden
  completar.
- Pruebas: 916 en 74 archivos (17 nuevas); 29 mutaciones nuevas detectadas. Guion de Studio con 51
  casos, todos PENDIENTES. **Sin probar en Studio. Producción: NO-GO.**

### 2026-12-15 · Resurrecciones reservadas antes del vencimiento, incidentes de plataforma y simulador de cargas

- **Reservas:** crear una reserva exige la ventana abierta (`ahora < Vence`); completarla vale
  hasta `min(ReservaHasta, Vence + EsperaReservaMax)` si se tomó antes de `Vence`
  (`ReglasVida.Reservar`, `ReglasVida.LimiteReserva`, `Caida.ReservadaEn`). Un casteo empezado
  en el 119 termina en el 121; nada posterga la reaparición en modos sin resurrección. La
  pantalla de muerte muestra «Terminando la resurrección…» durante esa espera.
- **Incidentes de plataforma:** un episodio con inicio, diagnóstico cada 30 s y cierre; cada
  invocación cuenta una vez por episodio. Métricas nuevas y definidas en `docs/combate.md`;
  `SesionesIrrecuperables` pasa a llamarse `ExpulsionesSolicitadas`. Un cliente insistente
  ya no llena el registro de eventos.
- **Simulador de cargas lentas (solo Studio):** `Systems/Pruebas/SimuladorCargas.luau` y
  `Invoke("Carga", ...)` en `ServerStorage.RaidBloxDebug`; sin remotes, apagado fuera de Studio.
- Guion de Studio con 11 casos nuevos (46 en total, todos PENDIENTES).
- Pruebas: 899 en 73 archivos (42 nuevas); 22 reglas con contratos nuevos; 35 mutaciones
  detectadas. **Sin probar en Studio. Producción: NO-GO.**

### 2026-12-15 · Cierre técnico del ciclo de vida: single-flight físico de LoadCharacterAsync

- Separación de la operación lógica y la invocación física: nunca dos `LoadCharacterAsync`
  pendientes por jugador, sin techos de tiempo; el vencimiento avisa una vez y no suelta la
  física; una carga que no vuelve termina en una expulsión con aviso a los 90 s (no si es la
  plataforma la que está caída).
- Reconciliación explícita y exclusiva del personaje que crea una carga obsoleta (no pisa
  estados más nuevos); hilo de carga protegido; métricas y eventos estructurados.
- Transiciones explícitas; muerte atada a su generación; validación final con instancia y sin
  física competidora; Consumida e Invalida terminales.
- Arranque en dos fases y modo degradado explícito (solo sin coordinador activo ni cargas
  propias); el autodiagnóstico informa el sistema de personajes.
- Lugar de regreso seguro: suelo firme, espacio, techo, materiales mortales, `SinReaparicion`,
  trampas armadas, línea de vista y desnivel; anillos cercanos, punto de la mazmorra o spawn.
- Espectador con `StreamingEnabled` (`ReplicationFocus`, `RequestStreamAroundAsync`, remote
  `EspectarObjetivo`) y degradación «Compañero fuera del alcance de visualización».
- Pruebas: 857 en 70 archivos (41 nuevas); 22 reglas; 39 mutaciones detectadas. Revisión de
  seguridad independiente: 1 alto, 4 medios y 6 bajos corregidos (otro bajo, evaluado y aceptado).
- Roblox Studio: NO PROBADO (guion de 35 pasos en `docs/combate.md`). Producción: NO-GO.

### 2026-12-14 · Muerte, resurrección y reaparición centralizadas

- `CharacterAutoLoads` apagado; `Resurrecciones` es la única autoridad que carga
  personajes (regla estática 22): primera aparición con el perfil cargado, resurrección,
  «Reaparecer ahora» (desde 5 s), vencimiento (120 s, 150 con la Guardia de los Caídos) y
  forzada (admin, anticheat, inicio de Guerra).
- Máquina de estados pura (`ReglasVida`) y orquestador puro (`CoordinadorVida`) con
  exclusión mutua por jugador, generación, una sola `LoadCharacterAsync` en vuelo,
  validación final del personaje y resultado exactamente una vez.
- Pantalla de muerte (`MuerteUI`): temporizador, estado de rescate, Espectar Party y
  Reaparecer ahora con confirmación; estado privado por `EstadoVida`.
- Arena y Guerra conservan su reaparición de 5 s; la mazmorra caída entera reaparece a los
  5 s y no reubica a un revivido; la llegada por teleport espera al perfil.
- Paladín y Chatarrero sin cambios de balance; reembolsos con el resultado real.
- Pruebas: `vida-reglas` y `coordinador-vida` (31 nuevas); 22 mutaciones detectadas.
  Revisión de seguridad independiente: 12 de 13 hallazgos corregidos.
- Roblox Studio: NO PROBADO (guion en `docs/combate.md`). Producción: NO-GO.

### 2026-12-14 · Paladín: decimotercera clase (30 habilidades defensivas) y resurrecciones compartidas

- Clase `Paladin` («El Protector Absoluto»): `PALADIN_001` … `PALADIN_030`, 8/8/8/6, recargas
  2–3/120/600/1200, ninguna con daño; todas disponibles sin equipar.
- Cargas de Fe 0..5 de sesión, ganadas solo con golpes hostiles reales (deduplicadas, con
  intervalo y presupuesto), costo explícito por habilidad y cobro atómico.
- Motor: `ImpactoResuelto`, modificador `Bloqueo`, redirección 60/40 sin clonar ni recursión,
  escudos del Paladín integrados con los del Bardo y el común, prevención letal.
- Coordinador único de resurrecciones (DeathId, reserva, `LoadCharacterAsync`); el
  Chatarrero migrado a él. `PALADIN_013` y `PALADIN_026` con fallo parcial y reembolso.
- `PaladinUI` (cinco segmentos), `EscudoRoble`, visuales provisionales.
- 3 specs nuevas, regla estática 21, contratos; 20 mutaciones detectadas.
- Revisión de seguridad independiente: sin altos; 4 medios y 5 bajos corregidos (revive que
  cobraba sin revivir, redirección a un guardián no atacable, tope de escudos al renovar,
  reservas colgadas, retención de estado); el Chatarrero ahora recupera su recarga si su
  revive no llega a completarse.
  Docs: `docs/paladin.md` (matriz 30/30, guion de Studio sin ejecutar).
- Roblox Studio: NO PROBADO. Producción: NO-GO.

### 2026-12-13 · Mago Elemental: duodécima clase (80 habilidades, templos y consagración)

- Clase `MagoElemental`, independiente del Mago: 8 elementos × 10 habilidades
  (`FIRE_001` … `POISON_010`) con el catálogo del diseñador (nombres, 4/3/2/1,
  recargas 2–3/120/600/1200, maná propuesto, ocho legendarias). Solo se
  lanzan las diez del elemento consagrado del perfil, sin equipar nada.
- Consagración en el altar de un templo, validada en el servidor (oferta
  con token de un solo uso, revalidación, commit atómico). Los ocho templos
  quedan registrados y pendientes de mapa (sin ciudades ni PlaceIds
  inventados); ocho altares temporales en la zona de pruebas.
- HUD compartido con una disposición por elemento (clave
  `MagoElemental/<ELEMENTO>`), insignia y panel de confirmación.
- 5 specs nuevas, regla estática 20 y contratos; mutaciones detectadas.
  Docs: `docs/mago-elemental.md` (matriz 80/80, guion de Studio).
- Revisión independiente: puntos apuntados acotados y cortados en paredes;
  la clase no se puede elegir sin templos habilitados (salvo probadores);
  soporte a un aliado sin cruzar instancias.
- Sin probar en Studio. Producción: NO-GO.

### 2026-12-13 · Bardo sin restricciones de composición: regla pura, pruebas y verificación

- La selección de receptores de Cantos y Bailes (ya sin afinidad desde los
  commits de vonvivant) pasa a una regla pura, `ReglasBardo.Receptores`: el
  Bardo vivo siempre y una sola vez, aunque no tenga grupo; su Party
  elegible (viva, aliada, misma instancia, radio, piso, línea de visión),
  sin mirar raza, clase, arma ni afinidad. Mismo comportamiento.
- `bardo-sin-composicion.spec.luau` (11 pruebas, los 14 Cantos y Bailes en
  cada escenario del pedido) y regla estática 19 «Bardo sin restricciones de
  composición» (sin afinidad por clase o arma, raza ni mensajes de
  composición en el código del Bardo).
- Texto del panel del Bardo: «Siempre disponibles: a vos y a toda tu Party,
  solo o en grupo.»
- `./tools/verificar.sh` volvió a APROBADO (estaba FALLIDO en cc03e3e):
  formato, un tipo y contratos con cadenas, sin cambiar comportamiento.

### 2026-12-13 · Pociones del inventario a cualquier casilla del HUD

- Nuevo arrastre de pociones desde InventarioUI (mouse/táctil) a las casillas de la barra principal o adicionales. Se incorpora el evento local `EventosCliente.SoltarPocionEnBarra`; no se añade ningún remoto para gestionar inventario.
- Las barras admiten referencias seguras `item:<ItemId>` a pociones de `ItemCatalog` y las persisten en la disposición v2, sin UIDs de pila. Arrastrar, intercambiar, quitar y persistir funcionan como una tarjeta de skill.
- Un acceso rápido muestra nombre y stock total `xN`, incluido `x0`. Clic, tecla o mando ejecutan `UsarItem` contra la primera pila actual disponible y respetan el cooldown de consumibles; no duplican ni consumen al colocar.
- El servidor valida que la poción exista en el inventario al crear el acceso y rechaza materiales, equipos y referencias inventadas. El candado cerrado impide agregar/modificar desde la interfaz.
- Pruebas puras, contratos estáticos, documentación y guion de Roblox Studio actualizados; ejecución runtime y Studio pendiente (**NO-GO**).



### 2026-12-13 · Barra de habilidades centrada sin tarjetas de utilidades

- Eliminado del armado de `CombatClient` el bloque de cuatro tarjetas F Parry, 5 Poción de vida, 6 Poción de maná y G Montura. Solo quedan las tarjetas de habilidades de la clase (16 en clases con categorías; 4 en las básicas).
- La barra se centra en PC y ahora también en táctil; la cuadrícula táctil conserva 4 columnas. Se elimina el separador sobrante al final de la categoría IV para mantener centrado exacto. Barras extra y candado siguen anclados a la barra principal.
- Los controles funcionales de parry, pociones y montura no se eliminan: permanecen mediante atajos independientes y, en el caso de montura, el botón del menú lateral.
- Actualizados guion de Studio, documentación y contratos estáticos. **Pruebas en Roblox Studio pendientes: NO-GO.**



### 2026-12-13 · Bardo: Cantos y Bailes universales (sin afinidad de receptores)

- Eliminado el rechazo «Nadie de tu Party cerca tiene afinidad mágica/física»: `puedeBuff` no consulta la Party, y el propio Bardo vivo siempre recibe sus buffs (también estando solo).
- Los 14 Cantos/Bailes afectan a cualquier integrante elegible de la Party, sin filtros por raza, clase, arma ni afinidad. Se mantienen distancia, altura, instancia, alianzas, visión, expiración, maná y recargas.
- Retiradas `AfinidadClase`, `AfinidadArma` y `AfinidadDe`. `Orientacion` solo expresa el atributo físico/mágico potenciado, nunca al destinatario.
- Actualizados tooltips, tests, contratos estáticos y guion de Studio. **Sin pruebas runtime/Studio, NO-GO.**



### 2026-12-13 · Candado gráfico y bloqueo completo de barras

- El botón FIJA/LIBRE se reemplazó por un candado abierto o cerrado dibujado con `Frame`, `UICorner` y `UIStroke`; sin depender de soporte de emojis en fuentes Roblox.
- **Cerrado:** no permite agregar, eliminar, intercambiar, mover ni ocultar/expandir filas. Los + en las casillas y los botones +/- de filas desaparecen. K sigue visible como catálogo de consulta, sin acción Colocar ni filas interactivas; tampoco acepta pedidos de edición visual el cliente.
- **Abierto:** reaparecen los +, Colocar desde K, clic derecho, arrastres e intercambios. Al cerrar se cancelan selección/arrastre y se cierra el catálogo abierto.
- Guardas en punto de entrada, catálogo y función común `pedir` evitan cambios visuales desde la interfaz bloqueada. El candado es un estado UX local, no autorización de servidor adicional.
- Pruebas estáticas actualizadas. **Pruebas Luau y Roblox Studio pendientes — NO-GO.**



### 2026-12-13 · Restaurar botón de bloqueo y desbloqueo de barras

- El antiguo símbolo ✎ aparecía como un cuadro ilegible en Gotham. El control ahora muestra estados ASCII **FIJA** (bloqueada) y **LIBRE** (desbloqueada, ámbar), y expone el atributo local `Bloqueada` para diagnóstico.
- Con FIJA se bloquean arrastre, intercambio y clic derecho para quitar; las habilidades se usan normalmente. Con LIBRE se vuelve a permitir edición y vaciado. Cerrar edición cancela conexiones de arrastre y selección pendiente.
- Se mantienen el + para abrir Habilidades (K) y Colocar desde K aun con FIJA, conforme a las reglas anteriores. El bloqueo protege tarjetas colocadas; no elimina la incorporación directa desde K.
- Contratos estáticos y documentación actualizados. **Pendiente validar interacción real con mouse, táctil y mando en Studio — NO-GO.**



### 2026-12-13 · Click en + y colocación automática desde Habilidades (K)

- Cada hueco `+` visible es interactivo incluso sin modo ✎; al pulsarlo abre automáticamente K con ese destino seleccionado. Clic en cualquier fila/nombre de habilidad la coloca en la casilla y cierra K.
- Cuando K se abre normalmente, «Colocar» inserta la tarjeta en el primer hueco de barras visibles (barra 1 primero y luego 2–6), o muestra aviso claro si no quedan huecos. No expande filas ocultas ni reemplaza habilidades existentes.
- Dos acciones de servidor nuevas y validadas: `AsignarVacia` para un + concreto (rechaza OCUPADA) y `ColocarPrimera` para buscar el hueco libre autoritativamente (rechaza SIN_ESPACIO). `BarraVisualEditar` conserva identificación de clase y rate limiting.
- Catálogo K disponible también para clases básicas con cuatro habilidades. El Summoner conserva su barra derivada.
- Pruebas puras y contratos estáticos ampliados; queda pendiente ejecutar test runner Luau y Roblox Studio. **NO-GO**.



### 2026-12-13 · Habilidades de clase disponibles automáticamente — sin límite 4/4

- Eliminados los botones **Equipar/Quitar** y el contador 4/4 del catálogo Habilidades (K); «Colocar» únicamente posiciona tarjetas en el HUD.
- `ClassConfig.HabilidadesDisponibles` publica todas las habilidades válidas de una clase sin depender de los antiguos loadouts del perfil; `DataManager.Barras` y la interfaz usan el catálogo completo.
- Eliminado el remote y handler `BarraAlternar` y el mutador `DataManager.SetBarras`; `CombatManager` deja de exigir una habilidad seleccionada entre cuatro por categoría. Conservadas las validaciones de maná, cooldowns y la autorización derivada de la invocación activa del Summoner.
- Pruebas unitarias y contratos actualizados; **sin ejecutar Roblox Studio ni runner Luau: NO-GO**.


### 2026-12-13 · Quitar tarjetas de las barras con clic derecho o arrastre exterior

- Clic derecho sobre una tarjeta ocupada vacía solo su casilla visual **con edición LIBRE**. Arrastrarla fuera de todas las barras con ✎ activo hace lo mismo; gestos cancelados y catálogo externo no borran nada.
- `BarrasVisuales.VaciarTarjeta` usa `Quitar` con SkillId esperado; el servidor rechaza pedidos obsoletos, validando la clase y sin cambiar qué habilidades están equipadas.
- Pruebas puras y guion Studio ampliados. Roblox Studio y el runner Luau todavía no ejecutados; **NO-GO**.

### 2026-12-13 · Edición directa de barras v2 (sin ejecutar en Studio)

- Eliminado el modal duplicado «Barras: dónde va cada tarjeta»; ✎ habilita edición sobre las casillas, incluidos movimientos mediante dos clics (hueco primero o tarjeta primero).
- Arrastre e intercambio universal entre barras 1–6 y categorías, sin alterar el equipamiento. Habilidades (K) incluye acción «Colocar» para la casilla seleccionada.
- Persistencia visual versión 2 con huecos explícitos en barra 1; lectura compatible de versión 1. Barra derivada del Summoner conservada.
- Pruebas puras ajustadas a las nuevas reglas; el entorno de esta edición no permite ejecutar Roblox Studio ni el runner local. **NO-GO**.


### 2026-12-13 · Barras expandibles: casillas visibles y arrastrar y soltar

- Las 16 casillas de cada barra desplegada se ven siempre; fuera del editor
  las vacías no toman clics.
- **Arrastrar y soltar** en el editor ✎: tarjetas entre casillas (mueve o
  intercambia, con las reglas de siempre: la barra 1 solo dentro de su
  bloque, nada entre la 1 y las extra) y habilidades de la lista a las
  barras 2 a 6 (pone, reemplaza, repite). Tarjeta flotante, origen marcado,
  destinos en verde y rechazos en rojo; umbral de 8 px; desplazamiento
  automático; se cancela al cerrar el editor, cambiar de clase, morir o
  perder el foco. Con mando se sigue eligiendo con A.
- Sin cambios en el servidor: el arrastre usa `BarraVisualEditar` y la misma
  regla pura (`BarrasVisuales.Arrastre` → `Aplicar`). Pruebas puras
  (`barras-arrastre.spec.luau`, `ArrastreTarjetas`), contratos y guion de
  Studio ampliado a 33 pasos. **Sin verificar en Studio; NO-GO.**

### 2026-12-13 · Bardo y Bufón, hito L.11: reembolsos seguros y cambio de clase

- **Arreglado:** cambiar de clase con la Danza de la Muerte antes del primer
  pulso acreditaba su costo en el recurso de la clase nueva y borraba del
  perfil su recarga de 20 min. Ahora `ElegirClase` cierra la clase anterior
  **antes** de cambiarla (casteo cortado, cobros olvidados, Danza cortada
  sin reembolso) y al cambiar de clase no se devuelve nada.
- **Motor:** `LibroCobros` anota cada cobro por ejecución (costo efectivo,
  clase y generación del pagador, recarga). `Reembolsar` devuelve una vez lo
  cobrado; sin cobro anotado, nada (antes recalculaba un costo hipotético);
  la recarga solo se borra si es la de esa ejecución. Muertos y
  desconectados no reciben reembolsos.
- Revisión independiente: sin críticos ni altos. Corregido lo que encontró:
  sin número, el reembolso toma el cobro más nuevo (no el más viejo); elegir
  la misma clase no hace nada; series y Gran Finale en vuelo se cortan si
  cambió la generación de clase.
- Pruebas puras (`reembolsos-cambio-clase.spec.luau`), contratos y guion de
  Studio ampliado a 84 pasos. **Sin verificar en Studio; NO-GO.**

### 2026-12-13 · Barras de habilidades expandibles (hasta 6)

- **+ / − / ✎** al costado de la barra: hasta 5 filas de 16 tarjetas encima
  de la de siempre, que no cambia. − oculta sin borrar; + devuelve cada
  tarjeta a su botón. Filas extra sin teclas, de cualquier categoría, con
  tarjetas repetibles (misma recarga por SkillId).
- **Presentación separada del equipamiento:** nuevo campo opcional del
  perfil `BarrasVisualesPorClase` (por clase, SkillIds con claves string,
  ProfileStore vía `DataManager.Mutar`). ⚙ Habilidades sigue equipando; lo no
  equipado se ve apagado («No equipada»). La fila 1 recuerda posiciones y se
  reordena dentro de cada bloque.
- **Remote `BarraVisualEditar`** (registro central): clase de la sesión,
  validación pura en `BarrasVisuales`, pedidos repetidos seguros, frecuencia
  limitada, réplica solo al dueño. `CombatManager` no cambió: sigue
  rechazando lo no equipado.
- Pruebas puras (`barras-visuales.spec.luau`), contratos estáticos y guion
  de Studio de 18 pasos en `docs/interfaz.md`. **Sin verificar en Studio ni
  con varios jugadores; NO-GO.**

### 2026-12-13 · Bardo y Bufón, hito L: sin posturas

- **Cantos y Bailes se usan directo** desde sus ranuras: sin SONG/DANCE, sin
  bloqueo entre pilares ni recarga artificial al alternar. Validación de
  siempre (barra, maná efectivo, recarga, GCD, casteo, silencio, controles)
  y receptores elegibles. Los 14 buffs siguen durando 120 s y conviven.
- Fuera el estado, la config, el panel de selección y el selector del mando
  (R1 + ↓ del Bardo queda sin acción). `CambiarPostura` de clientes viejos se
  descarta sin efectos; el atributo de postura ya no existe.
- Pruebas nuevas, regla estática 18 «sin posturas del Bardo» y guion de
  Studio ampliado a 73 pasos. **Sin verificar en Studio; NO-GO.**

### 2026-12-13 · Bardo y Bufón, hito K: correcciones y cierre funcional

- **Costo efectivo de maná (motor, todas las clases):** la validación previa
  usaba el costo de la ficha y rechazaba a quien tenía un descuento (talento
  o Zapateo del Arcanista) y sí podía pagar. Validación, cobro, cobro
  diferido y reembolso usan ahora el mismo costo efectivo.
- **Debuffs resistidos:** un control resistido (inmunidad) o bloqueado (fase
  protegida) ya no queda anotado ni habilita el crítico seguro del Corte
  Armónico. `CombatManager.ResultadoControl`; `Silenciar` devuelve si entró.
- **Caos Absoluto:** inversión real de los controles de movimiento en el
  cliente (teclado, mando, táctil) sobre el `ControlModule`, con el estado
  decidido y acotado por el servidor; sin verificar en Studio. La
  penalización garantizada sigue siendo la del servidor.
- **Resistencia al empuje:** `CombatManager.FactorEmpuje`, auditada; sin
  efecto observable hoy sobre jugadores (documentado).
- Regresiones de las 11 clases, diagnóstico `DiagnosticoBardo` (apagado),
  revisión de seguridad independiente y guion de Studio ampliado a 63 pasos.
- **Bardo y Bufón — desarrollo funcional consolidado.** 30/30 implementado
  sin verificar; Studio y multijugador pendientes; **NO-GO**.

### 2026-12-12 · Bardo y Bufón: clase de 30 habilidades (hitos A–J)

- **Clase nueva** `BardoBufon` (Juglar del Caos): 7 Cantos defensivos, 7
  Bailes ofensivos (tabla I.3A: 4M+3F y 3M+4F), 8 debuffs del Bufón y 8
  ataques que cambian de escuela según el arma. Recargas 2–3/120/600/1200
  (exactas en Cat II–IV).
- **14 buffs de Party de exactamente 120 s**, con snapshot de receptores en
  el servidor (grupo, aliados, instancia, radio, piso, afinidad por clase o
  arma). Misma habilidad de varios Bardos: cuenta la mayor; distintas se
  suman, con topes. Escudos solo físicos (023) y solo mágicos (025).
- **Motor:** `CombatManager.RegistrarModificadores` (defensa, crítico, daño
  y escudos por escuela; cadencia, casteo, costo, recarga no exacta, maná,
  vida máxima, curas, empuje, restricciones). Neutro sin modificadores;
  `AcumulacionAuras` y la política del Summoner no cambiaron.
- **Interfaz:** `BardoBufonUI` (postura, arma, canal, buffs de la Party con
  120 → 0) y mando R1+↓ / R1+→.
- Pruebas puras nuevas, regla estática del estado del Bardo y contratos.
  **Sin verificar en Studio; NO-GO.**

### 2026-12-12 · Summoner: decisiones de cierre del hito K

- **Auras (aprobado):** entre el Pulso de Vigor o el Aura de Égida de varios
  Summoners cuenta solo el más potente (`PoliticaAurasRepetidas =
  "MayorPorEfecto"`), delimitado explícitamente a esas dos auras
  (`SummonerConfig.AurasNoAcumulables`). Las auras de las demás clases, los
  consumibles y los debilitamientos no cambian. Cinco Summoners pasan de
  +75/+100 % a +15/+20 %.
- **Zonas (aprobado):** ninguna zona nueva sin invocaciones; mecanismo
  conservado.
- **Skins (aprobado):** 4 procedurales; 12 de ejemplo deshabilitadas hasta
  tener modelos y desbloqueo.
- Summoner congelado funcionalmente. **Sin verificar en Studio; NO-GO.**

### 2026-12-12 · Summoner, hito K: cierre funcional y accesibilidad

- **K.1 Navegación:** `PathfindingService` solo cuando el camino directo
  está bloqueado, con presupuesto global, intervalo mínimo, backoff y
  cancelación por objetivo, orden, generación o instancia; la reubicación
  queda como recuperación excepcional; cambiar de instancia retira la
  entidad.
- **K.2 Mando:** R1 + ↓ abre el selector y R1 + → las órdenes; cruceta o
  stick, A confirma, B cierra; con un panel abierto el mando no usa
  habilidades ni abre el mapa. Asesino sin cambios.
- **K.3 Panel de estado:** vida, maná, nivel, IA, orden, objetivo,
  distancia, efectos y ciclo, enviados por el servidor con foto y cambios,
  descartando lo de otra entidad o generación.
- **K.4 Skins:** se guardan por `DataManager.Mutar` y el cliente recibe solo
  las efectivas; elección explícita junto al NPC-040.
- **K.5 Zonas:** mecanismo `SinInvocaciones` (zona y etiqueta) sin nada
  marcado; la entidad ya no aparece del otro lado de una pared.
- **K.6 Auras:** se mide la acumulación (cinco Summoners, +100 % de
  Defensa) y se deja preparada, sin activar, la regla «solo el mayor».
- **K.7:** diagnóstico opcional `DiagnosticoSummoner`; revisión
  independiente.
- Guion de Studio ampliado a 71 pasos, **sin ejecutar**. La clase sigue
  **NO-GO**.

### 2026-12-12 · Summoner, hito J: auditoría, revisión independiente y guion

- Revisión de seguridad independiente (solo lectura): 9 hallazgos, 8
  corregidos (regla del Violeta con invocaciones, combate del dueño,
  control del dueño, regeneración de las entidades, Plaga con jefes y sin
  duplicar, modelo huérfano, escudo ajeno, nil en el Gran Maestro). Uno
  abierto y documentado.
- Guion de Studio de 44 pasos en `docs/summoner.md` §10, **sin
  ejecutar**. La clase queda **NO-GO**.

### 2026-12-12 · Summoner, hito I: Gran Maestro, skins y persistencia

- NPC-040 Gran Maestro Invocador (40 arquetipos de NPC), skins con
  política B validadas al leer, campo opcional `SummonerSkins` en el
  perfil. Las 12 skins de ejemplo siguen sin arte. **Sin verificar en
  Studio; NO-GO.**

### 2026-12-12 · Summoner, hito H: barras, selector y órdenes

- Barras derivadas de la entidad (servidor y cliente), selector de
  invocaciones y panel de órdenes (`SummonerUI`); el clic con mira es la
  orden «Atacar». Sin bindings nuevos del mando (abierto). **Sin verificar
  en Studio; NO-GO.**

### 2026-12-12 · Summoner, hito G: personales y recargas

- Transferencia Vital (Cura / Sacrificio, modo por `AccionClase`) y
  Sobrecarga del Nexo (escala cosmética ×2, inmune a control, ×0,5 a lo
  que la entidad empieza durante ella). Las 30 quedan habilitadas en el
  servidor. 5 contratos nuevos. **Sin verificar en Studio; NO-GO.**

### 2026-12-12 · Summoner, hito F: Buffer y Debuffer

- Las 12 del Buffer y el Debuffer; auras y escudos dependientes de la
  entidad; apoyo solo al dueño y su grupo.
- Motor (vale para todas las clases): tope de reducción de defensa del
  80 %, velocidad de casteo, lentitud de ataque (también en NPC), copia
  de debuffs sin cadena. 5 contratos nuevos. **Sin verificar en Studio;
  NO-GO.**

### 2026-12-12 · Summoner, hito E: Físico y Mágico

- Las 12 habilidades de las entidades Física y Mágica, seis por la
  tubería normal y seis con mecánica propia en `SummonerHabilidades`
  (Embestida, Frenesí, Chispa, Lluvia Arcana, Sobrecarga de Maná,
  Singularidad). 5 contratos nuevos. **Sin verificar en Studio; NO-GO.**

### 2026-12-12 · Summoner, hito D: IA y órdenes

- `IAInvocacion` (puro) con las ocho órdenes y la decisión por paso;
  IA del servidor en `SummonerManager`; órdenes por `AccionClase` validadas
  en el servidor; `CombatManager.AutoataqueInvocacion` y `PuedeAtacarA`.
  Sin pathfinding todavía (MoveTo + reubicación por atasco). **Sin
  verificar en Studio; NO-GO.**

### 2026-12-12 · Summoner, hito C: la invocación en el motor

- `CombatManager.RegistrarInvocacion`/`QuitarInvocacion`; el dueño responde
  por la invocación (PvP, talentos, recompensas) y guarda sus recargas.
- `EnemyManager`: amenaza sobre la invocación, aporte al dueño.
- `CicloInvocacion` (puro) y `SummonerManager`: invocar, reemplazar (la
  saliente se va antes), fallar con reembolso único, y limpieza en todas
  las salidas. Rig procedural, sin arte.
- Las cuatro invocaciones salen de pendientes. **Sin verificar en Studio;
  NO-GO.**

### 2026-12-12 · Summoner, hitos A y B: auditoría, clase y catálogo

- **Hito A:** `docs/summoner.md` con la auditoría del motor (H1–H13), el
  diseño, las interpretaciones provisionales y las matrices.
- **Hito B:** la clase `Summoner` registrada (`Types`, `ClassConfig`) con
  `SummonerConfig`: 30 habilidades en orden fijo con los SkillIds del
  maestro, cuatro arquetipos, balance provisional, 16 skins (12 con arte
  pendiente, sin AssetIds inventados) y árbol de talentos. Barras derivadas:
  sin barras por defecto y `BarrasManager` no deja editarlas. Las 30 están
  `Deshabilitada` hasta su hito: el servidor las rechaza antes de cobrar.
  Pruebas: `summoner-catalogo.spec` (10) y la regla 11 sobre su tabla de
  estado. **Implementado sin verificar en Studio; la clase es NO-GO.**

### 2026-12-11 · Cierre del hito G: mando con cuatro barras y Muro aprobado

- **Mando:** R1 es el modificador. X/Y/B/↑ usan la barra activa; R1 +
  X/Y/B/↑ eligen la I–IV; R1 + ↓/→ son acciones de clase (Asesino: Sigilo y
  UNTRAP, este solo con una trampa detectada); R1 solo abre el mapa al
  soltar y sin combinación. L1, L2/R2, L3, R3, la mochila (↓) y las
  pociones (←/→) no cambian. No se restauró el menú radial de L3. Teclado y
  táctil no cambian.
  - `ModificadorGamepad` (puro, 13 pruebas): el soltar corresponde al
    inicio (sin disparos dobles), las repeticiones se ignoran, con chat,
    interfaz o menú abiertos los botones son de la interfaz, y al
    desconectar el mando o perder el foco se cancela todo.
  - Indicador de la barra activa en el HUD; el editor de 4 por barra es el
    mismo.
  - Regla estática 14: las acciones de clase del mando existen en el
    servidor y solo CombatClient enlaza R1 (MapaMundoUI lo dejó).
  - Revisión de seguridad de los bindings: sin altos ni medios. Corregido el
    leve: el aviso del Asesino decía «B: sigilo» también en el mando. Una
    posición vacía deja pasar el botón (ProximityPrompt), a confirmar en
    Studio.
  - **Sin probar en un mando real:** pasos 56–66 del guion.
- **Muro de Estacas:** aprobado por el dueño que jefes y Raid Bosses peguen
  a través (solo el golpe; la pieza sigue sólida, sin atravesar geometría,
  puertas ni arenas). `EfectosCombate.BarreraFrena` con prueba de
  regresión.
- **Rendimiento:** M2 queda abierto a propósito; presupuestos sin cambios.
  Diagnóstico opcional de proyectiles (`DiagnosticoProyectiles`): una línea
  cada 5 s; apagado no registra nada. Mediciones pendientes de Studio.
- Las 30 del Arquero siguen «Implementado sin verificar»; NO-GO para
  producción.

### 2026-12-11 · Arquero, hito G: correcciones de la revisión independiente

Revisión de seguridad, ciclo de vida y rendimiento: 0 altos, 4 medios, 6
leves. Corregidos, con contratos comprobados por mutación:
- **M1:** el tope de empujes del Dominio cuenta intentos.
- **M2 (parcial):** `MaxSubpasos` baja de 16 a 4; el recorrido de
  combatientes por flecha queda como deuda.
- **M3:** el Muro no anula el cuerpo a cuerpo de jefes (a confirmar).
- **M4:** id único (GUID) para la munición enviada al buzón; la ráfaga se
  cierra antes de liberar el perfil.
- **Leves:**
  - L1: Zen sin Voltereta ni gancho.
  - L2: Instinto fuera al cambiar de clase.
  - L3: la explosión lleva la potencia del Ojo.
  - L4: el Bombardeo filtra antes de elegir los 25.
  - L5: limpieza por desconexión por jugador.
  - L6: el movimiento fallido del Legado se registra.

### 2026-12-11 · Arquero, hito G.6–G.8: guion de Studio, auditoría e indicadores

- `docs/arquero.md` §8: guion reproducible preparado y **sin ejecutar**:
  preparación, controles por plataforma (teclado, móvil, gamepad), latencia,
  dos clientes, escenarios (R6/R15/NPC grandes, jefes, PvP, arco/ballesta y
  munición, obstáculos, instancias, recargas y reconexión, Legado
  concurrente, Dominio, saturación) e índice de las 30 habilidades → pasos
  1–55. §9: resultados separados en seis niveles. §10: auditoría habilidad
  por habilidad, defectos corregidos, riesgos y valores provisionales.
- `ArqueroUI`: muestra el tiempo que queda de Dominio, Ojo del Caza-Dioses y
  Legado (antes el servidor publicaba los atributos y ningún cliente los
  leía). Solo visual.
- Las 30 siguen «Implementado sin verificar»; NO-GO para producción hasta
  las pruebas reales en Studio.

### 2026-12-09 · Arquero, hito G.3: auditoría de las 30 habilidades

- `tests/arquero-auditoria.spec.luau`: una fila por habilidad con los
  valores del documento (categoría, recarga exacta, arma, munición y el
  número que la define); lista todas las que difieran.
- Defectos menores corregidos: Voltereta (002) reembolsa si el destino
  desaparece entre `Puede` y `Hacer`; Lluvia/Gran Bombardeo devuelven las
  flechas con respaldo al buzón si la zona no se crea.

### 2026-12-09 · Arquero, hito G.4/G.5: ciclo de vida y rendimiento

- **Legado (030):** `EfectosCombate.ResolverLegado` consume la protección
  una vez, calcula la vida antes y corre cada paso secundario protegido;
  probado con una falla controlada en cada paso (la muerte se previene igual
  y un segundo golpe letal ya no la encuentra). Sin yields.
- **Munición devuelta:** sin lugar en el inventario o con el perfil ya
  cerrado (desconexión), va al buzón con id fijo por disparo. Antes se
  perdía (nunca se duplicaba).
- **Presupuestos configurables** (`ArqueroConfig.Balance`): subpasos por
  flecha y frame (`MaxSubpasos`), trayectorias de flechas guiadas por
  flecha y por servidor (`IntervaloRumbo`, `RumbosPorSegundo`,
  `RafagaRumbos`), empujes del Dominio por pulso (`MaxEmpujes`) y candidatos
  de la búsqueda del Legado (`MaxIntentos`). Pruebas de carga puras que
  cuentan operaciones (no miden CPU, memoria ni red de Roblox).

### 2026-12-09 · Arquero, hito G.1: decisiones del dueño

- **Legado (030):** la ventana de 15 s queda aprobada como balance inicial
  (ajustable después de probar en Studio), con 5 s de invisibilidad y el
  100 % de la vida. Solo previene muertes de la tubería de combate: no
  vacío, `Reset`, zonas de muerte ni eliminación administrativa.
- **Dominio (027):** los golpes cuerpo a cuerpo de jefes y Raid Bosses
  siguen haciendo daño y no se los empuja; rechazo y repulsión para los
  enemigos elegibles con las reglas de PvP. Sin cambios de código: ya era
  el comportamiento; deja de figurar como pendiente.

### 2026-12-09 · Arquero, hito F.3: Dominio de la Distancia y Legado del Bosque Eterno

- **027 Dominio de la Distancia:** campo de 12 s y 8 studs. Rechaza golpes
  cuerpo a cuerpo de atacantes dentro del radio (`RegistrarRechazoCuerpoACuerpo`,
  en `AtaqueNpc` y `aplicarEfecto`) y empuja hacia afuera, con destinos
  seguros, a los enemigos desplazables. Nunca jefes ni Raid Bosses; respeta
  inmunidad al empuje y PvP. No frena hechizos, flechas ni daño ambiental.
- **030 El Legado del Bosque Eterno:** protección de 15 s (provisional) por
  `RegistrarPrevencionMuerte`, consumida una vez; ~30 studs a un lugar
  seguro de la misma sala sin ceder el hilo (o se queda, registrado), 100 %
  de vida e invisible 5 s. Sin revivir ni reaparecer.
- **Revisión de seguridad independiente del hito F** (corregido, con
  pruebas de regresión): el Dominio ahora también rechaza los giros cuerpo
  a cuerpo alrededor del atacante (Torbellino, Doble Daga Giratoria) en PvP,
  pero no los hechizos (`EfectosCombate.EsCuerpoACuerpo`); la zona de
  rechazo y la de empuje coinciden (9 studs, empuja a 10); el Legado es por
  jugador y atado al personaje que lo activó (una reaparición forzada sin
  muerte no deja una protección huérfana) y se limpia al reaparecer y al
  desconectarse sin depender del orden de los manejadores; el guiado del
  Ojo sin objetivo exige alcance y línea de visión desde el arco, y el
  Railgun no se curva. Pendiente de confirmar por el dueño: el Dominio no
  rechaza el golpe de jefes ni Raid Bosses.
- Las 30 habilidades del Arquero habilitadas, todas «Implementado sin
  verificar». El Arquero no está listo para producción.

### 2026-12-09 · Arquero, hito F.2: Juicio Celestial y Ojo del Caza-Dioses

- **026 Flecha del Juicio Celestial:** casteo quieto de 1,5 s, flecha real
  de 100 studs, daño supremo por el motor. Al impactar, si es un élite con
  ≤10 % de vida (umbral provisional), lo ejecuta con daño directo por la
  tubería normal (escudos, fases, prevención de muerte, una muerte y un
  botín). Nunca jefes, Raid Bosses ni jugadores (`PuedeEjecutar`, puro).
- **029 El Ojo del Caza-Dioses:** 15 s en los que cada flecha lanzada lleva
  crítico forzado (sin tocar la probabilidad ni el tope del 75 %), defensa
  ignorada (solo la mitigación) y guiado (al objetivo elegido o al enemigo
  más cercano a la mira). La potencia se fija al lanzar y viaja con la
  flecha (`Balistica.PotenciaAlLanzar`).
- Motor: `ImpactoBalistico` con potencia por impacto, `Jerarquia` pública.

### 2026-12-09 · Arquero, hito F.1: Gran Bombardeo y Ráfaga de Mil Soles

- **025 Gran Bombardeo:** zona lógica de 20 s y 30 studs reutilizando la de
  la Lluvia: oleada cada 2 s, presupuesto de 25 enemigos por oleada (los más
  cercanos, `Balistica.MasCercanos`), 10 golpes como máximo a cada uno, línea
  de visión, franja de altura e instancia en cada oleada; 20 flechas por
  activación (provisional); sin flechas físicas.
- **028 Ráfaga de Mil Soles:** cono de 25 studs y 50° a cada lado (medio
  ángulo, convención del motor); fuego, hielo y electricidad con sus
  controles; cada componente con su resistencia (`AdmiteElemento`: los
  controles elementales los frena la inmunidad a su elemento); línea de
  visión, altura, instancia, una vez por enemigo.
- Motor: `ResuelveEspecial`, `Zona.MaxObjetivos`, `Elemento` en Aturdir e
  Inmovilizar.

### 2026-12-09 · Arquero, hito E.2: Muro, Zen, Baliza y Desarme

Las 24 de Cat I a III quedan «Implementado sin verificar»; las 6 de Cat IV
siguen Pendientes. Nada probado en Studio.

- **020 Muro de Estacas:** barricada temporal real (10 s, una por Arquero),
  colocada por el servidor con suelo; no se mete en paredes, no atrapa a
  nadie, no va en puertas ni zonas `SinBarreras`, no sirve de escalón y no
  sella pasillos. Frena la línea de visión y el golpe cuerpo a cuerpo de los
  NPC (`CombatManager.RegistrarBarrera`).
- **021 Concentración Zen:** 4 s de inmovilidad voluntaria (no purificable),
  inmunidad al empuje (`CombatManager.InmuneEmpuje`) y recargas de ataque a
  la mitad con el piso del motor.
- **023 Baliza de Marcaje:** solo a jefes, solo si pega; marca 12 s; +15 %
  al grupo en la misma instancia, revalidado en cada golpe; no se acumula.
- **024 Disparo de Desarme:** estado compartido `Desarmar` (3 s): el servidor
  rechaza habilidades con arma, ataques básicos, parry, casteos y ráfagas en
  curso; un NPC desarmado no golpea; jefes e inmunes no; el equipo intacto.
- Decisiones del propietario registradas: trampa visible solo para su dueño
  y enemigos con UNTRAP; Festín en «Propios»; 600 s exactos.
- Revisión de seguridad independiente, corregido: la Lluvia pegaba a través
  de paredes y pisos (ahora línea de visión y franja de altura, y la zona
  queda del lado de acá de la pared); el Muro podía sellar un pasillo; el
  desarme no cortaba casteos ni ráfagas en curso; marcas y flechas
  sobrevivían a un cambio de clase y las marcas de jefes quitados quedaban
  colgadas; la devolución de la Lluvia era silenciosa; el guiado ignoraba la
  distancia de adquisición.
- Pruebas puras: 381. Integración con managers reales: no viable con el
  ejecutor actual (documentado). Studio: sin ejecutar.

### 2026-12-09 · Arquero, hito E.1: Lluvia, Railgun, Cadena y Guiado

- **017 Lluvia de Flechas:** zona lógica de 6 s en `ZonasCombate` (pulso por
  segundo, máx. 6 golpes por enemigo, revalidación en cada pulso), costo de 6
  flechas por activación, sin proyectiles físicos; conserva el id y los
  talentos.
- **018 Disparo Perforante Supremo:** casteo quieto de 1,2 s, línea recta al
  doble de velocidad, hasta 9 enemigos; atraviesa solo piezas con
  `AtravesablePorFlechas = true` (política explícita en `ProyectilesManager`).
- **019 Flecha Eléctrica en Cadena:** flecha real + saltos hasta 5 enemigos
  distintos (`Balistica.Cadena`, puro), con línea de visión e instancia; daño
  eléctrico y aturdir 0,75 s del motor.
- **022 Flecha de Sombra:** `Balistica.Guiado` real en `ProyectilesManager`
  (giro limitado `Balistica.Girar`, se pierde si el objetivo deja de ser
  elegible); el cliente recibe la trayectoria autorizada cada 0,1 s.
- Motor: `Zona` (no aplica nada al lanzar), `RadioDe`.
- Pruebas puras: 376 (11 nuevas). Studio: sin ejecutar.

### 2026-12-08 · Arquero, hito D: Categoría II completa

Las 16 de Cat I y II quedan «Implementado sin verificar»; las 14 de Cat III y
IV siguen Pendientes. Nada probado en Studio.

- **009 Flecha de Fuego Explosiva:** se detiene al tocar y explota (6 studs):
  daño de fuego y quemadura a cada enemigo con línea de visión. Sin tocar
  nada, no explota.
- **010 Trampa de Red Raíz:** oculta de verdad en `TrampasManager`
  (`RegistrarOculta`), de la instancia donde se pone, lugar elegido por el
  servidor, máx. 2, vence a los 90 s, salta una vez; UNTRAP de un Asesino
  enemigo la detecta y desarma.
- **011 Hielo** (inmoviliza 3 s), **013 Veneno** (8 s, 2 dosis),
  **015 Ojo de Halcón** (+35 pp 10 s, se va al cambiar de clase),
  **016 Silenciadora** (interrumpe y silencia 3 s): efectos del motor, solo
  al impactar.
- **012 Disparo Multitudinario:** `Balistica.Rafaga` implementada; cobra 5,
  revalida cada flecha, devuelve las no disparadas una vez
  (`Municion.Usar`/`Cerrar`).
- **014 Salto de Péndulo:** gancho a pared o suelo (nunca techo), destino
  seguro antes de cobrar, gracia anclada.
- Motor: daño elemental con resistencia por atributo
  (`EfectosCombate.FactorElemental`); las balísticas con objetivo obligatorio
  lo validan pero no aplican nada al lanzar; `PuedeImpactar`, `QuitarBonos`.
- Revisión de seguridad independiente, corregido: montar o desmontar daba
  1 s de gracia común (borraba el ancla y aceptaba cualquier posición) —
  ahora `AntiCheat.GraciaEnSitio`; un reembolso dejaba la recarga larga en el
  perfil; un disparo balístico cambiaba el bando de un Violeta sin pegar; la
  ráfaga devolvía flechas tarde al desconectarse.
- Pruebas puras: 365 (antes 346). Integración ejecutada: ninguna. Studio:
  sin ejecutar.

### 2026-12-08 · Seguridad: gracia anclada para los desplazamientos cortos (hito D.0)

- El Paso Sombra y el Asesinato en Cadena del Asesino pasan de
  `AntiCheat.Mover` a `AntiCheat.MoverAnclado`: durante el segundo de gracia
  el jugador solo puede estar a lo que se camina desde el destino que eligió
  el servidor; si aparece más lejos, vuelve al destino. Mismos destinos y
  mismas condiciones que antes.
- La regla pasó a un módulo puro (`Modules/Ancla`, 5 pruebas). Una gracia
  común (reaparición, viaje) borra el ancla; cada salto reemplaza al
  anterior.
- Sin tocar: piedras, pergaminos, viajes entre zonas, empujón de asedios,
  reaparición (auditoría aparte). Documentado en `docs/red-y-seguridad.md`.

### 2026-12-08 · Arquero, hito C: Categoría I completa y munición a la venta

Las ocho habilidades de Cat I quedan «Implementado sin verificar»; las 22 de
Cat II–IV siguen Pendientes. Nada probado en Studio.

- **Munición a la venta** (decisión del propietario): el Comerciante de
  Excedentes (#17) vende `Flecha` a 2 y `Virote` a 3 por el flujo `IVendor`
  existente. `PrecioVenta` sin cambios; sin ganancia por reventa.
- **002 Voltereta Evasiva:** 5 studs exactos hacia atrás; pared, suelo,
  caída y espacio validados antes de cobrar; mueve por el anti-cheat.
- **003 Flecha de Conmoción:** flecha balística; -40 % 3 s al impactar.
- **005 Flecha Perforante Menor:** dos enemigos distintos como máximo.
- **006 Disparo de Retroceso:** 4 studs pretendidos a un destino seguro
  (`Combate/Desplazamiento.luau`); jefes, anclados, invulnerables e inmunes
  no se mueven. No es `Empujar.Fuerza`.
- **007 Abanico de Tres Flechas:** tres flechas reales; cobra 3; salen las
  tres o ninguna (`ProyectilesManager.LanzarGrupo`).
- **008 Instinto de Cazador:** ×1,2 al alcance del ataque básico en el
  servidor (`CombatManager.RegistrarModificadorAlcance`) y a la cámara en el
  cliente (`ArqueroUI`), 6 s.
- La resolución de toques de una flecha (orden, pared, deduplicación,
  penetración) y el presupuesto pasaron a funciones puras de `Balistica`.
- Revisión de seguridad independiente, corregido: la gracia del anti-cheat
  tras un desplazamiento aceptaba cualquier posición (nuevo
  `AntiCheat.MoverAnclado`, solo para estos desplazamientos); el camino se
  barría con rayos finos (ahora caja del ancho del cuerpo, ida y vuelta, y
  rechazo si se parte desde adentro de una pared); el retroceso ponía a todo
  NPC a altura humana; un fallo del visual podía devolver munición de una
  flecha ya lanzada.
- Pruebas puras: 341 (antes 318): seis habilidades, objetivo móvil, dos
  enemigos alineados, pared, abanico, presupuesto saturado, munición,
  latencia, desconexión, economía y regresiones de barras, talentos,
  Asesino, Chatarrero y monturas. Ocho contratos estáticos nuevos.
  Integración ejecutada: ninguna. Studio: sin ejecutar.

### 2026-12-08 · Arquero, hito B: balística, munición y tensión

El Arquero pasa a sus 30 habilidades (cuatro barras); **dos habilitadas**,
Disparo Rápido (001) y Disparo Preciso (004), «Implementado sin verificar».
Las otras 28 siguen Pendientes y el servidor las rechaza antes de cobrar.

- **Proyectiles del servidor** (`ProyectilesManager`, genérico): gravedad,
  subpasos, barridos contra el mundo (las paredes paran flechas), impacto
  por geometría, penetración deduplicada, alcance y vida máximos,
  presupuesto por jugador y por servidor. El daño pasa por
  `CombatManager.ImpactoBalistico`, que revalida en el momento del impacto.
- **Munición**: `Flecha` y `Virote`; se cobra al confirmar el disparo, un
  rechazo previo no cobra, un fallo después de cobrar devuelve una sola vez
  (`Municion.Libro`).
- **Tensión real**: estados Idle/Drawing/Charged/Releasing/Cancelled/
  Recovering con tiempos del servidor; Disparo Preciso exige 0,8 s quieto;
  una sola flecha por tensión; se cancela por muerte, aturdimiento,
  silencio, cambio de arma o clase, movimiento y expiración. La ballesta
  usa su recarga.
- **Armas**: `ArcoCorto` y `BallestaLigera` (`TipoArma` Arco y Ballesta).
  Kit inicial único por recibo persistido (arco + 60 flechas).
- Habilidades con `Balistica` no resuelven objetivo al lanzar; el cliente
  dibuja la parábola del evento `Proyectil` (sin remote nuevo: `CombateEvento`).
- `AccionClase` acepta un dato y esperas propias por acción (tensar y
  cancelar); las acciones del Asesino no cambian.
- Talentos del Arquero reapuntados con los mismos ids.
- Pruebas: balística, tensión y munición (27), conexión y talentos del
  Arquero (5); seis contratos nuevos en la regla 12.

### 2026-12-08 · Arquero, hito A: auditoría y compatibilidad

Sin habilidades jugables nuevas: el Arquero sigue usando sus cuatro
habilidades viejas hasta el hito B.

- Nuevo `docs/arquero.md`: auditoría de dependencias, matriz S/P/E/N/B de las
  30 habilidades con motivos, mapa de migración de las cuatro viejas, reapuntado
  de los nueve talentos (mismos ids) y políticas de munición, tensión,
  proyectiles, empuje y recarga exacta.
- Nuevo `ArqueroConfig.luau` con las 30 del documento (nombres, calidades,
  categorías, recargas, duraciones y porcentajes), todas **Pendientes**: el
  servidor las rechaza antes de cobrar. Todavía no está conectado a
  `ClassConfig` (llega con el hito B, junto con los talentos).
- `HabilidadTipos`: `Ref`, `RecargaExacta` y `Balistica`.
- Recarga exacta: `EfectosCombate.Recarga` y `CombatManager.cobrar` ignoran
  talentos de recarga y prisa en las habilidades marcadas. Hoy solo las marca
  el Arquero (Cat II–IV); ninguna otra clase cambia.
- La regla estática 11 cubre también la tabla de estado del Arquero; la
  tabla `PENDIENTES` acepta hitos con letra.
- Pruebas: catálogo del Arquero contra el documento (8) y recarga exacta (1).

### 2026-12-08 · Asesino, hito 6: consolidación técnica y preparación de QA

Sin habilidades nuevas ni cambios de especificación. El Asesino queda completo
en código y preparado para validarse en Studio; **no está validado**.

- **Jefes por metadatos**: atributo `Rango` (Comun/Elite/Jefe/RaidBoss) en vez
  de deducirlo de `ReduccionAturdir`. Los jefes de mazmorra reciben por fin las
  reglas de jefe (inmovilizar, empujar, ceguera, silencio, amenaza, detección);
  el aturdimiento no cambia. Afecta a todas las clases contra esos jefes: ver
  `docs/combate.md`, «Quién es jefe».
- `Invulnerable` rechaza también los controles.
- Un minijuego a medias se cancela al morir o cambiar de clase.
- Teclas del Asesino sin conflictos: B sigilo, N desarmar.
- Venenos, política del Festín y golpe letal extraídos a `EfectosCombate` y
  probados; cuatro contratos nuevos en la regla 12.
- Integración ejecutada entre módulos (`tests/integracion-mecanismos.spec.luau`).
- Nuevo `docs/qa-asesino.md`: niveles de prueba, matriz de 30 y procedimiento
  de Studio. Tarea T-016, separada de T-015 (`HerreroGeneral`).
- Documentación corregida: `combate.md` (las cuatro habilidades viejas), datos,
  Chatarrero, talentos, interfaz, instalación, red y seguridad, mazmorras,
  arquitectura, roadmap y README.
- 282 pruebas de reglas puras, 12 reglas estáticas, 46 chequeos de autoprueba.

### 2026-12-08 · Asesino, hito 5: Categorías III y IV — las 30 implementadas

Habilitadas (implementadas sin verificar en Studio): Asesinato en Cadena,
Sifón de Vida Oscuro, Sombra Persistente, Danza de Sombras Suprema,
Asesinato Eclipse, Campo de Ejecución Oculto, Festín de los Mil Venenos,
Dominio del Silencio Absoluto y El Legado del Asesino. Con esto, las 30
habilidades del Asesino están implementadas en el servidor; **ninguna está
validada en Studio**.

- 5a, motor compartido: prevención de muerte dentro de `aplicarDanio`;
  estados por tiempo (crítico garantizado, inmunidad a control, ataques
  acelerados con piso `GCDMinimo`); `Silenciar` con opciones; `Curar`,
  `DanioDirecto`, `ConsumirVenenos`, señuelos; atributo `Invulnerable`;
  `MismaInstancia` (los NPC de mazmorra llevan el atributo `Instancia`).
- 5b, habilidades: ver `docs/asesino.md`, 7quinto. Limpieza ante muerte,
  cambio de clase y desconexión.
- **Corrección de una decisión anterior**: el Sifón ya no cura con
  «cualquier habilidad de Cat I», solo con ataques básicos explícitos
  (`AtaqueBasico`: Estocada Rápida), como pide el documento maestro.
- Eclipse pasa de «fracción y topes» a fracciones por categoría (común,
  élite, jefe, Raid Boss, jugador).
- Regla estática 12: contratos de seguridad de mecanismos y supremas
  (incluye los managers del hito 4, que siguen sin prueba en Studio).
- 270 pruebas de reglas puras y 46 chequeos de autoprueba de reglas.

### 2026-12-07 · Asesino, hito 4: cerraduras, cofres y trampas

Habilitadas (implementadas sin verificar en Studio): UNLOCK (Desbloqueo
Maestro), UNTRAP (Desarme Táctico) y Cripto-Análisis.

- Registros compartidos: `CerradurasManager` (puertas, cofres y mecanismos) y
  `TrampasManager`, con las reglas en el módulo puro `Mecanismos`
  (reservas, confirmación, reclamos una vez por jugador, fallos con espera y
  tope, desarme, disparo único) y `MecanismosComun` (instancias, fallos,
  receptores).
- Minijuego de precisión: módulo puro `Ganzua` y `DesafiosGanzua` (desafíos
  de un solo uso; el cliente manda instantes, nunca un «acerté»). Remotes
  `CerraduraDesafio`, `CerraduraRespuesta`, `TrampasDetectadas`.
- Motor: `CobroDiferido` (UNLOCK cobra maná y recarga al confirmar),
  `CobrarDiferido`, `IntentarPorId` (los prompts lanzan la habilidad real),
  `DanioEntorno`.
- `MazmorraManager`: la Cripta del Guardián trae dos cofres, un arca
  legendaria sellada por el jefe y dos trampas ocultas, todo opcional. Las
  cerraduras requeridas sin vía sin Asesino se rechazan (`Mecanismos.Validar`).
- Los cofres no entregan al abrirse: se reclaman y el botín lo da `LootManager`.
- La Trampa de Oso del Chatarrero se registra como trampa de jugador: un
  Asesino enemigo la puede desarmar. La Bomba de Humo del Chatarrero no cambió.
- `TrueSight`: los Raid Bosses ven a los ocultos, incluso en Vanish
  (`ClassConfig.DeteccionSigilo.TrueSight`, apagable por jefe).
- Cliente: `GanzuaUI` (minijuego) y marcas locales de trampas en `AsesinoUI`
  (tecla G para desarmar). Apariencia provisional.
- 254 pruebas (concurrencia, recompensas, permisos, regresiones).

### 2026-12-07 · Asesino, hito 3: control, venenos, Pozo y Vanish

Habilitadas (implementadas sin verificar en Studio): Golpe Bajo, Corte
Venenoso, Postura Evasiva, Reflejo Veloz, Toxina Paralizante, Bomba de Humo
Táctica, Pozo de Ácido Corrosivo, Instinto Asesino, Vanish y Tormenta de
Cuchillas Venenosas.

- Motor: efectos `Ralentizar`, `Cegar`, `Bono` y `LimpiarRalentizaciones`;
  venenos con nombre y dosis; probabilidades de crítico y esquiva con bonos y
  tope (`CriticoMaximo`, `EsquivaMaximaTemporal`); `EntrarSigilo` con opciones
  (`OpcionesSigilo`); `Invisible` acepta modo, amenaza de jefes e indetectable.
- Corrección compartida: cualquier invisibilidad le borraba la amenaza a los
  jefes (que se reiniciaban enteros). Ahora solo la pierden los comunes.
- `Purificar` también quita ralentizaciones y ceguera.
- Nuevo `ZonasCombate` (áreas que pulsan, con aviso visual temporal).
- `Colmillo de la Reina` es una daga (`TipoArma = "Daga"`), confirmado por el
  diseñador; sin otros cambios.
- Módulo puro `EfectosCombate`; 228 pruebas.

### 2026-12-07 · Asesino, hito 2: sigilo básico, combos y siete habilidades

Habilitadas (implementadas sin verificar en Studio): Estocada Rápida, Paso
Sombra, Arrojadiza de Daga, Golpe a Puntos Vitales, Corte de Tendón, Doble
Daga Giratoria y Ejecución Sombría.

- Motor: `GolpeResuelto`, `SigiloTerminado`, modificadores de golpe, factores
  de velocidad combinables, sigilo con modo, multiplicador de espalda por
  habilidad, chequeo de tipo de arma (`RequiereArma`).
- Nuevo `AsesinoManager` (sigilo básico, combos, apertura, Paso Sombra,
  finalizador, daga inicial) y `AccionesClase` (remote `AccionClase` con
  límite de frecuencia y despacho por clase).
- Los enemigos detectan a los ocultos por radio, cono y línea de visión.
- `AsesinoUI.client`: tecla B / L3 / botón táctil, marcas de combo y estado
  del sigilo (apariencia provisional).
- Módulos puros `Geometria` y `Combos`; 221 pruebas.

### 2026-12-07 · Asesino, hito 1: matriz, catálogo de 30 y barras por clase

Llegó el documento maestro con las 30 habilidades. Primero la matriz, después
el catálogo. **Ninguna habilidad está probada en Studio**; 29 de las 30 todavía
las rechaza el servidor, con motivo, porque su mecánica no está escrita.

- **`docs/asesino.md`**: la matriz de las 30 (3 soportadas por el motor, 6
  parciales, 9 que piden extensión, 12 que piden mecánica nueva, ninguna
  bloqueada), las trece incompatibilidades de integración y cómo se
  resolvieron, el diseño del sigilo básico antes de escribirlo, y las once
  decisiones que el documento no fijaba.
- **Un bug real, el de tu punto 7.** Las barras se guardaban en una sola lista
  para todas las clases. Un jugador que había acomodado sus barras de
  Chatarrero y se cambiaba a Asesino conservaba esa lista, y como el servidor
  no deja lanzar lo que no está en las barras, **no habría podido lanzar
  nada**. La generalización de ayer solo había cubierto el default. Ahora se
  guardan por clase; la lista vieja se sigue leyendo solo si todas sus
  habilidades son de la clase actual. Campo opcional: sin migración ni cambio
  de versión. De paso, al cambiar de clase el cliente no recibía las barras
  nuevas hasta el próximo cambio cosmético.
- **`BarraAlternar` salió de `ChatarreroManager`** a `BarrasManager`, que es de
  todas las clases.
- **El catálogo, en `AsesinoConfig`**: las 30 en el orden del documento, con
  `Numero`, nombres completos, calidades, categorías, recargas y duraciones
  exactas. Una prueba los compara uno por uno con el documento copiado a mano.
  Costos de maná iniciales y configurables.
- **Los nueve talentos, reapuntados sin perder progreso**: se guardan por id de
  talento, así que alcanza con cambiar la config. Ninguno de recarga toca Cat II
  a IV, y con el árbol lleno la Cat I queda en 2 s o más (verificado). **Sombra
  larga cambia de efecto**: su sucesora, Vanish, tiene recarga exacta, así que
  pasó de recarga a costo.
- **`Deshabilitada`**: una habilidad del catálogo sin mecánica escrita se
  rechaza con su motivo antes de cobrar, en vez de lanzarse sin hacer nada.
  Manto de Sombras es la única disponible: el motor ya tenía `Reduccion`.
- **Reglas 10 y 11.** La 10 exige que toda habilidad disponible con mecánica
  especial la tenga registrada (si no, cobra y no hace nada). La 11 compara la
  tabla de estado del documento con lo que el servidor rechaza: el documento ya
  no puede decir "implementada" de algo que no anda. Sacar una habilidad de
  pendientes dispara las dos a la vez.
- **La regla 11 encontró un bug en sí misma al nacer**: su lector de la tabla
  de pendientes cortaba en la `}` de la anotación de tipo y daba por
  disponibles a las 29. Es la tercera vez que una herramienta nueva informa
  "todo bien" porque no está mirando.

### 2026-12-07 · Asesino: auditoría del motor y generalización de barras

Primera parte del hito 1 de la clase Asesino. **Falta el insumo principal**: el
prompt dice que el documento adjunto define las 30 habilidades, pero solo llegó
la adaptación, y el catálogo no está en los documentos del proyecto. Sin esa
lista no se puede hacer la matriz del punto 3. Lo que no dependía de él está
hecho.

- **`docs/auditoria-asesino.md`**: el inventario de lo que el motor ya sabe
  hacer (17 tipos de efecto, más los ganchos `Especial` y `Pendiente`), el plan
  de migración de las cuatro habilidades actuales, la comprobación de ids y la
  matriz lista para llenar.
- **El dato que más ahorra trabajo: el Chatarrero es el precedente.** Ya es una
  clase de 30 habilidades en producción, con recurso propio, cuatro barras con
  categorías, calidades, manager propio y persistencia de equipadas. El Asesino
  no necesita un motor nuevo.
- **Generalización de barras (punto 2), con un bug latente de regalo.** La regla
  de las barras por defecto vivía en `ChatarreroConfig` y la leían el servidor y
  la interfaz para **cualquier** clase. Como `CombatManager` no deja lanzar una
  habilidad que no esté en las barras, el día que el Asesino tuviera 30
  habilidades un jugador nuevo de esa clase habría recibido ids del Chatarrero y
  **no habría podido lanzar nada propio, ni el ataque básico**. Ahora la regla se
  deriva de la lista de la clase, así que una clase nueva con 30 funciona sin
  agregar un dato. `Calidades` se fue a `HabilidadTipos`, donde corresponde: no
  tienen nada del Chatarrero. Seis pruebas nuevas recorren todas las clases;
  verificado que fallan si se restaura el comportamiento viejo.
- **El sigilo del Asesino está en riesgo y lo confirmé.** Vive entero dentro de
  `Sombras` (un efecto `Invisible`), es autoritativo en el servidor y los
  enemigos ignoran al invisible al elegir objetivo. Si el catálogo nuevo
  reemplaza las cuatro habilidades y ninguna lleva ese efecto, el Asesino pierde
  su mecánica de identidad **sin que falle ninguna prueba**. Propuse cerrarlo con
  una que lo exija.
- **Los talentos obligan a migrar, no a reemplazar.** Los nueve talentos del
  Asesino referencian las cuatro habilidades por id, así que cambiarlos deja el
  árbol apuntando a habilidades que no existen. Recomendación: que las cuatro
  sobrevivan con su id como las primeras del catálogo nuevo.
- **UNLOCK y UNTRAP no tienen sobre qué operar:** en `MazmorrasConfig` no hay
  cofres ni cerraduras ni trampas. No son dos habilidades: son dos habilidades
  más el registro de objetos del mundo, con estado, concurrencia y persistencia.
  Y como hoy las mazmorras no tienen puertas cerradas, si los mecanismos
  obligatorios pasaran a exigir UNLOCK, las otras ocho clases no podrían
  terminarlas.
- **Sobre los ids `ASSASSIN_001` a `ASSASSIN_030`:** el prefijo está libre, así
  que se puede. Pero el Chatarrero usa ids descriptivos, no hay un solo id
  numerado en el proyecto, y `convenciones-nombres.md` pide descriptivos. Dejé
  la recomendación y la decisión.

### 2026-12-06 · Etapa F, hito 1: la apariencia de los NPC se puede reemplazar

Primer paso de la integración de modelos. Al investigar resultó que el hito
estaba más cerca de lo que parecía: **los NPC ya existían y funcionaban**.
`NpcArquetiposConfig.DePrueba` ya crea más de veinte en la plaza de pruebas,
entre ellos el herrero (`HerreroGeneral`) y el comerciante
(`ComercianteExcedentes`), y `NpcFactory` ya era el único punto de apariencia,
usado por seis sistemas. Lo que no existía era la forma de poner un modelo
propio, que es lo que se construyó.

- **Tres orígenes de apariencia, en orden:** un modelo tuyo en
  `ServerStorage.ModelosRaidBlox.Npc` (buscando primero `<Arquetipo>_<Faccion>`
  y después `<Arquetipo>`), el provisional R15 de siempre, y una `Part` sola
  como último recurso. ServerStorage porque Rojo no tiene ninguna ruta ahí, así
  que la sincronización no toca ni borra tus modelos: es la opción 2 que ya
  estaba planificada en `placeholders.md` y verificada en T-009.
- **Fallback seguro, que es el punto.** Tu modelo pasa por `ValidadorModelo`,
  que lo rechaza **antes** de clonarlo si trae scripts, si no es archivable o
  si el rig no sirve. Rechazado, se avisa con el motivo y el NPC aparece con el
  provisional. Un NPC que no se ve es un NPC que nadie puede usar.
- **Desacoplado de verdad:** la fábrica devuelve modelo, raíz y prompt, y la
  conducta se engancha encima igual en los tres casos. El mismo herrero abre las
  mismas recetas con tu modelo o con el provisional.
- **Se puede auditar:** cada NPC lleva el atributo `OrigenApariencia`, y al
  arrancar la consola informa cuántos salieron de cada origen y qué modelos se
  rechazaron y por qué.
- **Los NPC que colocás a mano no pasan por el resolutor**, a propósito: ya son
  tu modelo, en el lugar que elegiste. El software les engancha la conducta y no
  les toca la apariencia.
- **Un costo que encontré al reestructurar:** la primera versión armaba el
  provisional igual cuando ya había modelo tuyo, o sea una llamada a
  `CreateHumanoidModelFromDescription` tirada por cada NPC. Ahora solo se arma
  si hace falta.
- **T-015** es la prueba en Studio: los tres NPC atendiendo, el reemplazo por un
  modelo propio, y un modelo con un script adentro que tiene que ser rechazado
  sin que el NPC desaparezca. Sin modificar Workspace, Terrain, Lighting ni
  MaterialService de forma persistente: todo lo que se crea son instancias
  temporales de la partida.

### 2026-12-06 · Las tres correcciones de gameplay, con las reglas que las cierran

Primer cambio de gameplay de esta tanda. Nueve reglas estáticas, 31 chequeos de
autoprueba, 177 pruebas puras. Sin publicar nada ni fusionar nada.

- **Cambista: la tasa y la fórmula viven en un solo lugar.** `OroDeLote` es
  ahora la única fórmula, y de ella salen las tres cosas que tienen que
  coincidir: la descripción que lee el jugador, la cotización que informa el
  servidor al abrir la ventana, y el oro que entrega la operación. Las tres
  descripciones se generan desde la constante y mantienen el importe visible.
  Divergir dejó de ser posible, que es mejor que detectarlo. La cotización que
  faltaba quedó registrada; para eso el registro ahora recibe el servicio, y
  **las cinco cotizaciones que ya existían no hubo que tocarlas** porque Luau
  acepta guardar una función de un parámetro donde se espera una de dos.
- **MemoryStore de mazmorras: aislado por nombre.** Antes lo protegía solo el
  `or RunService:IsStudio()` de `esLocal`, que es justo la condición que alguien
  iba a querer sacar para probar servidores reservados desde Studio. En
  producción el nombre no cambia: los datos reales no se tocaron.
- **Autodiagnóstico de NPC: dos números en vez de uno.** Informa cuántos NPC
  hay colocados a mano en el mapa y cuántos quedaron registrados, y avisa solo
  cuando hay un modelo colocado que no llegó a registrarse. Cero colocados pasó
  a ser información, no advertencia. `NpcArquetipo` salió de
  `ETIQUETAS_ESPERADAS`, donde nunca correspondió: ningún sistema la pone.
- **Regla 8 (cotizaciones completas)** y **regla 9 (almacenes conscientes de
  Studio)**, las dos con casos positivos y negativos en la autoprueba y las dos
  mutadas contra el repo real. La 9 convierte en permanente una auditoría que
  hice a mano sobre nueve almacenes; acepta las cuatro formas que usa el
  proyecto, incluida la de `AdminManager`, que tiene el condicional en la
  constante y no en la llamada, y que me había hecho dar un falso hallazgo.
- **`tests/cambista.spec.luau`**: 5 pruebas, los tres lotes a cinco tasas
  distintas, con los valores calculados a mano y no con la expresión que se
  prueba.
- **Dos cosas que salieron distinto de lo planeado, y las anoto porque el plan
  prometía otra cosa.** La prueba que comparaba la descripción con la fórmula
  resultó ser una **tautología**: la muté bajando la tasa a 0.3 y no falló,
  porque los dos valores salen de la misma expresión. Quedó, con su alcance
  corregido: atrapa a quien escriba una descripción a mano con el número
  equivocado. Y las tres combinaciones del autodiagnóstico **no se pueden
  probar en el arnés**, porque vive en `ServerScriptService` y haría falta
  inlinear unos cuarenta módulos de servidor; además la prueba ejercitaría tres
  `if` sobre dos enteros mientras el riesgo real —si `NpcId` es el marcador
  correcto, qué devuelve `GetTagged`— solo se ve en Roblox. Pasaron a ser los
  criterios de **T-014**.
- **La regla 7 encontró un error mío mientras implementaba esto.** Al armar los
  tres servicios con una función escribí `Id = `Cambiar{lote}`` y los ids
  dejaron de existir como texto en el repo. Tenía razón la regla: esos ids
  viajan por la red, son la clave de `Costos` y aparecen en los logs. Quedaron
  escritos; lo que no se repite es la fórmula.

### 2026-12-06 · Regla 7: los identificadores que la documentación cita tienen que existir

La regla que faltaba después del `ArbolRoble`. Corre en `./tools/verificar.sh`,
sin GitHub Actions, y encontró dos errores el mismo día que se escribió.

- **Dos chequeos, no uno.** El primero exige que todo token PascalCase entre
  backticks exista en `src/`, `tests/` o `tools/`: de los 795 que hay en los
  documentos, 23 no existían. El segundo exige que un valor dado como ejemplo
  de una tabla de configuración sea clave **de esa tabla**, leyendo las claves
  reales del archivo. El segundo existe porque el primero no alcanza:
  `Herrero` existe —es un arquetipo de NPC— así que un documento que lo cite
  como nodo de recolección pasaría limpio y le diría a una persona que ponga
  un atributo que el juego rechaza. Hoy vigila 19 tablas.
- **Encontró una zona inventada en una tabla de contrato.** `contratos-visuales.md`
  daba `BosqueSusurrante` como ejemplo del atributo `Destino` de un portal, y
  esa zona no existe. Mismo error que el `ArbolRoble`, mismo archivo, mismo
  tipo de tabla: la que le dice a una persona qué escribir en Studio.
  Corregido a `Bosque`, y ahora el documento lista las seis zonas reales.
- **Y encontró un agujero en sí misma.** Su lector de configuraciones entendía
  `Zonas = {` pero no `Config.Castillos = {`, la forma que usan diez de los
  treinta y ocho configs: esas diez resolvían a "no existe" y el segundo
  chequeo las salteaba **en silencio**. Lo encontró la autoprueba de la regla,
  no yo. Es la peor clase de falla —una herramienta que informa cero problemas
  porque no está mirando— y es la segunda vez en dos días que aparece.
- **Falsos positivos: ninguno, y costó diseño.** La primera versión se quejaba
  de `XxxConfig.luau` (un nombre de archivo) y de `NpcArquetiposConfig.Faccion`
  (un campo de cada arquetipo): veinte quejas falsas. Una ruta que no resuelve
  a una tabla de claves ahora se saltea sin chistar, porque un falso positivo
  repetido enseña a ignorar la verificación.
- **`tests/identificadores-documentados.txt`**: el registro de lo que los
  documentos nombran y el código no tiene, con motivo obligatorio y en cuatro
  categorías (planificados, históricos, contraejemplos, prosa). Terminó siendo
  útil por sí solo: es la lista de lo que el proyecto promete y todavía no
  escribió.
- **`tests/autoprueba_estaticas.py`**: 22 casos que ejercitan la regla sobre
  documentos inventados, en los dos sentidos. Integrada en `verificar.sh` como
  paso propio, porque una regla que nunca se probó contra un caso que debería
  fallar no es una regla, es una función que devuelve una lista vacía.
- **Plan de las tres correcciones de gameplay**, en
  `docs/plan-correcciones-gameplay.md`: Cambista, MemoryStore de mazmorras y
  autodiagnóstico de NPC, con alcance, riesgo, la prueba que demuestra cada
  una, prioridades y dependencias. Sin implementar. Verifiqué con el
  verificador de tipos que ensanchar la firma de las cotizaciones no obliga a
  tocar las cinco que ya existen, así que el arreglo del Cambista es chico y
  no mediano. Propongo dos reglas estáticas más junto con esas correcciones:
  cotizaciones completas, y almacenes conscientes de Studio.

### 2026-12-05 · T-011 aprobada: la auditoría del Workspace está probada en Studio

Solo documentación, más un comentario corregido en el auditor. Sin cambios de gameplay ni de Rojo.

- **T-011 ✅.** Tres objetos plantados, tres detectados, con el diagnóstico correcto en cada uno: la parte bien
  puesta limpia, la de sin atributo con `SIN_ATRIBUTO:Nodo`, la del id falso con `ID_INVALIDO`. El CSV salió con sus
  tres filas y el nombre propuesto fue `NODE_VETA_HIERRO_001`, exactamente lo que predecía la regla de derivación de
  PascalCase a `MAYUSCULA_CON_GUIONES` — la parte de la convención que no se había ejercido nunca. Con esto quedan
  cubiertos **los seis criterios** de T-010, y la auditoría del Workspace es **la primera pieza del proyecto que
  pasa de "validada localmente" a "probada funcionalmente"**.
- **Error mío corregido en siete lugares:** la documentación usaba `ArbolRoble` como ejemplo de nodo válido y **ese
  id no existe**. El auditor lo marcó `ID_INVALIDO` en la primera corrida y tenía razón. Peor: tampoco existe
  ningún nodo de árbol ni de madera — las profesiones de recolección son tres (Minería, Herboristería, Pesca) y sus
  siete nodos son vetas, hierbas, lino y orillas; la `Madera` sale del botín y de la arena de la Guerra, que es otro
  sistema. Quedó una nota en los contratos para que nadie la busque donde no está.
- **Cuatro hallazgos del punto 4, verificados en el código y documentados sin arreglar** (son gameplay):
  el Cambista declara cotización en sus tres servicios y nadie la registra —la acción sí funciona, lo que falta es
  el número calculado, y el riesgo de fondo es que las descripciones escritas a mano mientan si cambia
  `OroPorHonor`—; el aviso de `NpcArquetipo` es correcto pero no distingue "nadie colocó NPC" de "la adopción
  falló", así que es ruido; los datos de Play están aislados en **todos** los stores salvo el MemoryStore de
  mazmorras, que no lleva sufijo y hoy está protegido solo por un `or IsStudio()` en el comportamiento y no por el
  nombre; y el perfil de Studio persiste entre pruebas, lo que no es riesgo pero sí fuente de confusión.
- **Propuesta anotada, no hecha:** una regla estática que verifique que todo identificador citado en `docs/` existe
  en las configs. Es lo que habría atajado el `ArbolRoble` antes de que te costara una corrida.

### 2026-12-05 · Primeras pruebas en Roblox Studio: T-001, T-009 y T-010

Solo documentación: se registró la evidencia recibida. Ningún cambio de código, de configuración de Rojo ni de
datos.

- **T-001 ✅** PlaceId recibido: `124089919373231`. Queda una ambigüedad sin resolver, anotada como T-013: en la
  cuenta hay dos experiencias y el auditor informa el id del place abierto, no su nombre, así que **no se sabe cuál
  de las dos es**. No se supuso: escribir `servePlaceIds` con el id equivocado autorizaría justo el place que ese
  campo existe para excluir.
- **T-009 🟢 la mitad.** `ServerStorage.PRUEBA_PROTECCION` y su `Part` sobrevivieron al sync del commit `1c78982`:
  queda confirmado que `ServerStorage` está fuera del alcance de Rojo, y con eso se habilita que los modelos
  definitivos vivan ahí. Lo que **no** se probó: que la sincronización no haya modificado contenido visual (el
  propietario informó que no hizo la comparación, que es mejor que suponerla) → T-012.
- **T-010 🟢 corre, todavía no detecta.** El módulo se sincroniza, es alcanzable en la ruta documentada, corre en
  modo edición sin errores, no se cuelga con un mundo sin objetos, la sección de versión funciona y las marcas del
  CSV también. Pero con **0 objetos etiquetados no se detectó nada porque no había nada que detectar**, y ése es el
  mismo resultado que daría un auditor roto: de los seis criterios de T-010, **cuatro siguen sin probar**
  (detección, etiquetas y atributos, nombres propuestos, detección de problemas) → T-011, que son diez minutos con
  tres cubos y no necesita arte.
- **Place de desarrollo registrado** en `docs/registro-places.md` con su ficha completa, y explícitamente **sin
  asociarlo a ninguna zona** de la config: no corresponde a ninguna, y por eso el juego corre ahí como `Pruebas`.
  La decisión de si este place pasa a *ser* una zona queda abierta y no es de software.
- **Deuda técnica, lección anotada:** una herramienta de inspección que no encuentra nada **no está probada**. Vale
  para las que vengan, no solo para esta.

### 2026-12-05 · Endurecimiento del validador de modelos

Siete correcciones pedidas sobre `ValidadorModelo`. Las dos afirmaciones sobre la API de Roblox se verificaron
contra la documentación antes de escribir código.

- **Validación por categoría.** `Revisar(modelo, categoria)` con `NPC`/`MOB`/`BOSS`/`OBJETO`. A un personaje se le
  exige `Humanoid`, `Animator`, articulaciones y ninguna parte anclada —el software le maneja la vida y el
  movimiento por el `Humanoid`, así que sin eso no hay enemigo—; a un objeto, nada de eso. Sin categoría se deduce
  de la presencia de un `Humanoid` y queda un aviso diciendo que se dedujo. Un objeto que igual trae `Humanoid` no
  se rechaza: se informa como aviso.
- **Clonación segura.** `Clone()` devuelve `nil` si la instancia no es `Archivable`, y **omite en silencio** los
  descendientes que no lo sean: el clon se crea, parece bien y le faltan partes. Ahora se revisan las dos cosas
  antes de clonar, y después de clonar se compara la cuenta de descendientes; si falta alguno la copia se descarta
  y el resultado **no** queda aprobado. `Resultado.CopiaCompleta` solo lo puede afirmar `ClonarSiAprueba`, nunca
  `Revisar`, que no clona.
- **Rigs personalizados.** `Bone` hereda de `Attachment` y no de `Motor6D`, y un mesh con jerarquía de Bones anima
  igual que un R15; además los rigs híbridos Bone+Motor6D existen y se usan. La exigencia pasó a ser "al menos un
  mecanismo de articulación", y los nombres clásicos (`UpperTorso`, `Torso`) bajaron de rechazo a **aviso**: un rig
  skinneado puede no tenerlos y funcionar perfecto.
- **Seguridad de origen documentada.** El validador protege el camino de una carpeta de almacenamiento al mundo;
  **no** protege la importación. Un modelo arrastrado del Creator Store directo al Workspace corre sus scripts ahí
  mismo. De ahí que el procedimiento importe siempre a `ServerStorage` primero, donde los scripts no se ejecutan.
- **Integración pendiente, escrita en tres lugares.** Ningún sistema de gameplay llama al validador: lo usa el
  auditor, que solo informa. La etapa F tiene que integrarlo en **todas** las rutas de resolución, porque una ruta
  que no pase por ahí es un agujero que nadie ve.
- **25 pruebas automáticas** (`tests/validador-modelo.spec.luau`, total 172): rigs R15, R6 y skinneado con Bones;
  objetos sin rig; la misma pieza aprobada como objeto y rechazada como mob; scripts de las tres clases, también
  escondidos en un nieto; los cuatro tipos de canal; no archivable y descendiente no archivable; `Clone` que
  devuelve nil; copia que sale incompleta sin que `Archivable` lo delatara; `Animator` ausente; sin articulación;
  `Motor6D` suelto; parte anclada que no es la raíz; y una prueba que verifica que **no** se menciona ninguna
  colisión, para que nadie reponga el falso positivo. Verificadas con cinco mutaciones deliberadas del validador:
  cada una la atrapó la prueba correcta.
- **Arreglo en el arnés de pruebas:** el `Enum` simulado creaba una tabla nueva en cada acceso, así que
  `x == Enum.HumanoidRigType.R15` daba false siempre y cualquier prueba que dependiera de eso pasaba o fallaba por
  el motivo equivocado. Ahora memoriza, como un Enum real.

### 2026-12-05 · Correcciones de la etapa C

Dos correcciones técnicas pedidas, más la separación de estados.

- **`RIG_RAIZ_SIN_COLISION` eliminado: era un falso positivo.** En un rig lo normal es que
  `HumanoidRootPart.CanCollide` sea false y que colisionen las otras partes, así que el código marcaba lo correcto
  como error y recomendaba lo contrario. Peor: el motor **reescribe** `CanCollide` en las partes del personaje en
  tiempo de ejecución, así que ninguna lectura en modo edición predice el comportamiento. El validador ya no mira
  colisiones; en su lugar revisa `RIG_SIN_TORSO`, que sí es estructural, y la pregunta pasó a los diez criterios de
  la prueba manual.
- **`RIG_ANCLADO` generalizado a `RIG_PARTE_ANCLADA`:** se revisan todas las partes del rig y no solo la raíz, que
  era otro agujero — con una sola parte anclada el modelo no camina.
- **Rechazo antes de clonar, impuesto por la API.** `ReplicatedStorage/Modules/ValidadorModelo.luau`:
  `ClonarSiAprueba(origen)` revisa el **origen** y devuelve `nil` si no aprueba, así que un modelo con código
  adentro no llega a existir dentro de un contenedor que ejecuta. Nunca parentea. Sin yields entre revisión y clon.
  Detecta además `RemoteEvent`/`RemoteFunction`/`BindableEvent` propios, que un modelo visual no necesita. El
  auditor usa el mismo módulo: una sola implementación, así que lo que marca hoy es lo que rechazará mañana.
- **Sexta regla estática:** toda ruta `require(game.ServerScriptService...)` que aparece en la documentación
  corresponde a un archivo real. Es la ruta que una persona copia a la barra de comandos; si el archivo se mueve y
  el documento no, la verificación lo avisa antes de que alguien se encuentre con el error. Verificado que falla
  cuando debe.
- **Dos estados separados en toda la documentación:** *implementado y validado localmente* (compila, linter, reglas
  estáticas, 147 pruebas) vs. *probado funcionalmente en Roblox Studio* (alguien lo corrió y lo informó). El
  primero no implica el segundo, y el proyecto entero vive en esa brecha.
- Confirmada la ubicación del auditor: `src/ServerScriptService/Herramientas/AuditorWorkspace.luau` →
  `game.ServerScriptService.Herramientas.AuditorWorkspace`, sincronizado porque el nodo `ServerScriptService` tiene
  `$path` sobre la carpeta entera.

### 2026-12-05 · Etapa C: auditoría del Workspace, de solo lectura

- **`AuditorWorkspace.luau`**: inventario y validación del mundo colocado, corre desde la barra de comandos de
  Studio **sin darle Play**. No crea, renombra, etiqueta, mueve, redimensiona ni borra nada; cuando encuentra un
  script dentro de un modelo informa su clase y su nombre, **nunca su contenido**. Valida 19 contratos de etiqueta,
  revisa la compatibilidad estructural de rigs (Animator, Motor6D, anclaje, tipo de rig declarado) y propone el
  nombre técnico derivado del id lógico.
- **Sello de versión** (`src/ReplicatedStorage/Version.luau` + `tools/sellar-version.sh`): qué código está
  corriendo realmente un place. Distingue una versión sellada de una sincronización en vivo de Rojo, y marca
  `+sucio` cuando se sella con cambios sin commitear. Sin esto un log de F9 no se puede interpretar.
- **`tools/importar-inventario.py`**: trae la salida del auditor al repositorio, y detecta si la consola de Studio
  cortó la salida comparando la cuenta con la marca de cierre.
- **Quinta regla estática**: toda etiqueta de CollectionService que el código usa está en la tabla de contratos del
  auditor. Tenía un punto ciego (las etiquetas definidas como campo de tabla sin punto, como `TagZonaPvP`) que se
  cerró, y se verificó que la regla falla cuando debe.
- **`tools/estado.sh`** → `docs/estado-git.md` generado: rama, commit, remoto, PR y sello. Ningún otro documento
  repite esos datos, que era el origen de la inconsistencia detectada (el plan maestro citaba un commit que había
  dejado de ser el último).

### Correcciones de esta sesión

- **Error mío, corregido:** `placeholders.md` decía que una carpeta creada a mano en `ReplicatedStorage` quedaba
  fuera del alcance de Rojo. Es falso: ese nodo tiene `$path` y por lo tanto `$ignoreUnknownInstances` vale `false`,
  así que Rojo borra lo que se agregue. El diseño corregido manda los modelos definitivos a `ServerStorage`, donde
  Rojo **no tiene ninguna ruta**, con las tres opciones y sus riesgos documentados.
- **Afirmación de más, corregida:** había escrito que cualquier modelo con `Humanoid` y `HumanoidRootPart` servía.
  No alcanza: sin `Animator` no se anima, sin `Motor6D` se desliza, anclado no se mueve. De ahí el validador de
  compatibilidad por capas.
- **Bug encontrado en mi propia documentación:** `.gitignore` ignoraba `*.rbxmx`, así que el procedimiento de
  respaldo visual que había documentado —exportar a `assets/mundo/` y commitear— **no habría agregado nada, en
  silencio**. Dos excepciones explícitas lo arreglan, verificadas con `git check-ignore`. Los `.rbxl` siguen
  ignorados.
- **Distinción escrita:** generar, clonar, mover y destruir instancias **durante una partida** es ejecución normal
  y está permitido; lo prohibido es la edición persistente del mundo. La prueba práctica: ¿sobrevive al apagado del
  servidor?

### 2026-12-05 · Planificación: integración visual y colaboración con Studio

Sin ejecutar: solo documentación y planificación, por pedido explícito.

- **Plan maestro** ([docs/plan-maestro.md](docs/plan-maestro.md)): las etapas B a J con sus dependencias, criterios
  de aceptación, riesgos y el orden recomendado. Dice en la primera línea el dato que más importa del proyecto:
  hay ~57.700 líneas de Luau que nunca se ejecutaron.
- **Convención de nombres** ([docs/convenciones-nombres.md](docs/convenciones-nombres.md)): tres nombres con tres
  trabajos distintos (identificador lógico, nombre técnico, nombre visible) y una gramática verificable
  mecánicamente, porque el nombre técnico se deriva del id lógico con una regla fija.
- **Modelos provisionales** ([docs/placeholders.md](docs/placeholders.md)): la cadena `ModelosRaidBlox` (del
  propietario, fuera del alcance de Rojo) → `Plantillas` (del repo) → procedural; el contrato de modelo; el rechazo
  de modelos con scripts; `EscalaFijada` para que el software no reescale arte ajeno.
- **Tareas para Studio** ([docs/tareas-studio.md](docs/tareas-studio.md)): el formato de trece campos, las tres
  tareas abiertas y cinco que todavía no corresponden.
- Ampliados: contratos visuales (siete contratos de marcadores planificados), registro de places (ficha de doce
  campos por place), y el índice de documentación.

### 2026-12-05 · Fase A: el proyecto se puede verificar solo

Sin tocar `src/`.

- **`./tools/verificar.sh`**: una orden, seis pasos. Antes el portón de calidad vivía fuera del repo, con rutas a
  una sola máquina: el propietario no podía verificar un cambio antes de seguir.
- **`rokit.toml`** con las cuatro versiones fijadas, y las definiciones de la API de Roblox incluidas en el repo
  para que el chequeo de tipos funcione sin red.
- **Cuarta regla estática**: ningún place se declara creado con PlaceId 0. En su primera corrida atrapó cinco ids
  de zona inventados en el registro.
- **`tests/inventario.py`**: genera el inventario de contenido desde las configs.
- Documentación nueva: auditoría de arquitectura, contratos visuales, respaldos visuales, registro de places,
  plan de migración a Neutral, sincronización de Rojo, plan de interfaces, índice.

### 2026-12-05 · Auditoría del núcleo: 5 altas, 6 medias, 11 bajas

Tercera y última pasada, sobre lo que las dos anteriores no habían mirado. Lo más grave: `ElegirClase` era una cura
completa gratis e ilimitada en el servidor publicado; un pergamino se podía usar infinitas veces moviéndolo de
ranura durante su propio rezo; el pasaje del Guardián de Portales se cobraba y no volvía nunca si el jugador se
desconectaba durante el teleport. Detalle completo en el commit y en
[docs/deuda-tecnica.md](docs/deuda-tecnica.md).

### 2026-12-05 · Invariante de `NpcManager` documentado

Verificado y escrito en tres lugares: `NpcManager` valida distancia, facción y perfil antes de llamar a cualquier
acción registrada, y el servicio se busca en el arquetipo de ese NPC. Seis sistemas dependían de eso sin que
estuviera escrito en ninguna parte.

### 2026-11-29 y 2026-12-04 · Auditorías 1 y 2

Los once sistemas de la semana de la Fase 4 y los veinte que faltaban. Entre las tres auditorías: 4 críticos, 12
altos, 19 medios y 32 bajos; todos arreglados menos ocho, anotados con su motivo. Resumen en
[docs/auditoria-arquitectura.md](docs/auditoria-arquitectura.md) y en el doc de auditorías del proyecto.

### 2026-11-08 al 2026-11-13 · Fases 3 a 7 y todo lo posterior al catálogo

Combate, economía, voz, misiones, hermandades, mazmorras, monetización, interfaz y administración, más los 39 NPC,
la bóveda global, el personalizador 3D, las razas, las parcelas y las pujas. El detalle por fase está en el doc de
estado del proyecto.

---

## En `main`

### 2026-11-08 · Fase 2: mundo y mapa pasivo

### 2026-11-07 · Fase 1: core, datos y seguridad

Probada en Studio el 08/11: la persistencia aguanta entre sesiones. **Es lo único que se probó en Roblox hasta
hoy.**
