# Deuda técnica

> **RAIDBLOX — 13/12/2026, pociones en barras como tarjetas (NO-GO):** integración InventarioUI → EventosCliente → CombatClient → BarrasVisuales → BarrasManager. Las referencias `item:<ItemId>` son estables y solo se crean para pociones existentes en el perfil; no persisten posiciones de pila ni consumen al arrastrar. Al usarlas se busca inventario actual y se pide `UsarItem`. Pendiente probar en Studio: mouse/táctil e inset, interacción entre ventanas y barra, candado cerrado, barra 1–6 con scroll, gamepad, cambios de clase, stack split/merge, poción agotada, visibilidad de cooldown, persistencia y validación con dos clientes. Los tests nuevos aún no fueron ejecutados aquí.


> **RAIDBLOX — 13/12/2026, barra de habilidades centrada sin utilidades (NO-GO):** retiradas del HUD las cuatro tarjetas F/5/6/G (Parry, pociones, montura), manteniendo sus atajos independientes. Barra principal centrada en PC/táctil; separador final retirado y barras extra alineadas. Pendiente validar en Roblox Studio resoluciones estrechas, UIScale, zurdo/derecho, controles del candado, 16/4 habilidades, 6 barras, atajos F/5/6/G y gamepad. Conserva algunas ramas históricas de renderizado de tipos de ranura de utilidad sin instanciarlas, a limpiar solo tras validar compatibilidad.


> **RAIDBLOX — 13/12/2026, Bardo sin filtros de afinidad (NO-GO):** el servidor incluye al Bardo vivo y a compañeros válidos de Party, sin restricciones por raza, clase, profesión, arma o afinidad. Removidas las tablas de afinidad por clase/arma y corregidos los textos del catálogo. Falta validar en Studio canto/baile solo, Party de Magos con buff físico, Party de Guerreros con buff mágico, varios Bardos, rango, instancia, escudos, regeneración y duración de los 14 buffs. Tests estáticos y de configuración actualizados sin ejecución real en este entorno.


> **RAIDBLOX — 13/12/2026, candado abierto/cerrado (NO-GO):** sustituido FIJA/LIBRE por icono nativo, sin emoji dependiente de fuente. Candado cerrado oculta todos los + (casillas y controles de filas), deja K solo lectura e impide clic derecho, arrastre, intercambio y alta desde Colocar. Candado abierto recupera edición completa. **Pendiente probar en Studio** con mouse, táctil, mando, escalas, cancelaciones y cambios de clase. El bloqueo es UX local: un cliente modificado podría llamar remotes visuales; el servidor valida clase, SkillId y límites pero no persiste un estado de candado. Si se exige bloqueo como política anti-manipulación, desarrollar estado autoritativo y migración por perfil antes de producción. Los tests automáticos aún no fueron ejecutados en este entorno.

> **RAIDBLOX — 13/12/2026, click directo en + y colocación automática (NO-GO):** el menú K permite asignar desde una casilla o colocar en primer hueco; `AsignarVacia` y `ColocarPrimera` validan en servidor que no se reemplacen posiciones ocupadas. Pendiente ejecutar pruebas de UI con mouse, táctil, mando, UIScale, barras desplazables, HUD de clases básicas y reconexión; los tests automáticos aún no están ejecutados en este entorno.

> **RAIDBLOX — 13/12/2026, catálogo siempre disponible (NO-GO):** ya no hay equipamiento manual de habilidades ni límite 4/4. `ClassConfig.HabilidadesDisponibles` ignora `Barras`/`BarrasPorClase` del perfil, cuyos campos históricos permanecen para compatibilidad de lectura; evaluar migración de datos/versionado con backups antes de eliminarlos del esquema. Revisar las dependencias de documentación y validar en Roblox Studio todas las habilidades de las clases, incluida la entidad activa del Summoner. Tests Luau y Studio pendientes de ejecución.


Lo que está a medias, lo que anda pero conviene cambiar, y lo que falta de afuera. No hay `TODO` sueltos en el
código a propósito: lo que queda pendiente se anota acá, donde se puede leer completo y con el motivo.

Para lo que falta **de diseño** (features que todavía no existen), el lugar es el [roadmap](roadmap.md). Esto es
lo otro: lo que ya existe y tiene filo.

## Lo que más duele

| Deuda | Por qué pasa | Qué haría falta |
| --- | --- | --- |
| **Nada se probó en Studio** | No hay acceso a Roblox Studio desde donde se escribe el código | Correr la guía de [instalación](instalacion.md) y marcar en la [matriz](npcs-matriz.md) lo que se verifique |
| **Falta arte** | Varios sistemas quedaron listos esperando imágenes y modelos | Texturas de decals (imágenes planas), pares ColorMap+NormalMap de las marcas, accesorios de peinado del barbero y modelos `.glb` de armas y armaduras |
| **Faltan ids del Creator Hub** | Los productos hay que crearlos en la cuenta del juego | Developer Products de las tres skins premium, pases y productos de la tienda; con `Id = 0` figuran como "próximamente" |
| **El equipo se dibuja con piezas de código** | Nunca hubo modelos | Modelos con partes con nombre y UV; hasta entonces las marcas de normal map casi no se ven, porque necesitan MeshParts |

## Cosas que andan pero tienen filo

- **El índice de subastas lee las 200 publicaciones más baratas** de cada página del MemoryStore (hasta 1.000).
  Con mucho volumen, buscar un ítem caro y raro puede no encontrarlo. Lo prolijo sería un índice por tipo de ítem.
- **Los vencimientos se procesan cuando alguien los toca**, no con un proceso global: el vendedor al entrar, el
  ganador de una puja al entrar, o cualquiera que intente comprar o pujar después de la hora. Es a propósito (un
  recorredor global sería caro), pero significa que una publicación puede quedar "Activa" en el DataStore un rato
  después de su hora. Ningún jugador puede comprarla ni pujarla en ese estado: la condición se revisa adentro del
  `UpdateAsync`.
- **El buzón reintenta al volver a entrar.** Si el inventario estaba lleno cuando llegó algo, no se reintenta
  hasta la próxima sesión.
- **Las pujas (de subasta y de parcela) y la reparación de campo gastan escrituras de DataStore.** Si alguna vez el presupuesto queda
  corto, lo primero a subir son los enfriamientos por jugador de `AuctionManager.ESPERAS`.
- **El remate de una parcela dura 6 horas** (10 minutos en Studio). Con pocos jugadores puede sentirse lento,
  porque ya no hay compra directa: la perilla es `ParcelasConfig.Remate.Horas`. Si alguna vez molesta de verdad,
  la salida prolija es cerrar antes un remate con una sola puja, no volver a la compra directa.
- **Los remates de parcela se cierran cuando alguien los toca** (el panel, el refresco de carteles cada 45 s, u
  otra puja), igual que los vencimientos de subasta. Un remate puede quedar vencido y abierto en el DataStore un
  rato; nadie puede ganarlo en ese estado, porque la condición se revisa dentro del `UpdateAsync`.
- **El viaje del Navegante no se ve**: el vehículo no se mueve. Se sube, se espera la salida y se llega, con la
  pantalla de carga del teleport en el medio. Con los mapas reales conviene que el carro o el barco hagan el
  recorrido, aunque sea corto, porque hoy la parte "vehículo" es decorado.
- **Los castillos son un bloque sobre una base**: el núcleo funciona, pero no hay murallas, ni puertas, ni nada
  que defender además del núcleo. Cuando existan los mapas reales se reemplaza el modelo; lo único que el código
  necesita es que el núcleo conserve su tag y su atributo.
- **Las máquinas de asedio siguen siendo datos**: catapulta, ariete y barril figuran en los parámetros del NPC-039
  pero no se construyen ni hacen nada. El asedio hoy se gana pegándole al núcleo.
- **El `SoloLoAtaca` del núcleo se apoya en la hermandad del atacante en este servidor.** Si alguien se cambia de
  hermandad en medio del asedio, deja de poder pegarle en el momento, que es lo correcto, pero no hay aviso: el
  jugador solo ve que no puede seleccionar el núcleo.
- **Los talentos no están balanceados contra nada**: los números por punto (−4% de recarga, +3% de potencia…)
  son razonables sobre el papel, pero nadie jugó 60 niveles con ellos. El primer ajuste de verdad va a salir de
  ver el combate andando, y como son datos del config, cambiarlos no toca código.
- **El Chatarrero tiene talentos genéricos** (`Habilidad = "*"`) porque sus 30 habilidades no caben en un árbol
  de 9. Funciona, pero se siente menos específico que el de las otras clases; lo prolijo sería un árbol por barra.
- **El alquiler entre jugadores no se renueva solo.** Ya avisa (a un día, a una hora y al vencer, al inquilino; al
  vencer también al dueño), pero solo a quien esté **en este servidor** en ese momento: el aviso sale del ciclo de
  45 s que refresca los carteles del barrio. Quien no esté conectado no se entera. Mandarlo por buzón sería ruido en
  la bandeja para algo que es una cortesía, no un derecho; si alguna vez se quiere garantizado, el lugar es el buzón
  con un id fijo por umbral.
- **`Meta.Pers` va por la versión 3** y las tres versiones se siguen leyendo. Cada campo nuevo suma una rama;
  cuando haya arte definitiva conviene una migración que reescriba todo a la última y borre las ramas viejas.
- **Barras expandibles (13/12), sin probar en Studio.** El arrastre compara
  `InputObject.Position` con `AbsolutePosition` (mismo espacio si la
  interfaz no ignora el inset de la barra superior): hay un paso del guion
  para confirmarlo. Sin animación al desplegar (era opcional).
  Con mando no hay arrastre (no hay cursor): se elige con A. La disposición viaja en la sección `Cosmeticos`,
  que llega seguido (cada XP del pase): el cliente compara una firma y solo
  rearma si cambió, pero el saneo se hace en cada sincronización. Rearmar
  destruye y crea las tarjetas visibles (hasta 96): no es por frame, pero si
  algún día molesta, se puede rearmar solo la fila tocada. En móvil, 5 filas
  extra son una grilla larga con desplazamiento.
- **Webhook de Discord**: necesita un proxy y la URL en `ConfigServidor.WebhookAdmin` (ver [interfaz](interfaz.md)).
- **PlaceId de prueba** en `ZoneConfig`: hay que poner los reales cuando existan los places.

## Invariantes verificados (para no volver a dudarlos)

Cosas que varios sistemas dan por hechas y que **se comprobaron**, con el lugar donde se cumplen. Si alguna se
rompe, se rompen todos los que dependen de ella a la vez.

- **`NpcManager` valida distancia, facción y perfil antes de llamar a cualquier acción registrada** (`validar`,
  llamado desde el handler de `NpcServicio`), y el servicio se busca en la lista del arquetipo de ese NPC, así que
  no se puede invocar el oficio de uno estando frente a otro. Por eso la compra de monturas y mascotas no
  revalida cercanía por su cuenta: lo hereda. Está escrito también en el comentario de `RegistrarAccion`, que es
  donde lo va a leer quien registre la próxima.

- **`BuffManager.Usar` y `CombatManager.RecuperarJugador` no ceden el hilo.** Por eso los consumibles comunes se
  pueden consumir por ranura, sin el baile del `Uid` que necesitan los usos propios. Si alguno llega a ceder, los
  tres caminos de `InventarioManager.usar` pasan a necesitar lo mismo.
- **Un solo vocabulario de facciones (19/12).** Jugadores y NPC usan `Types.Faccion` (`"Neutral" | "Rojo" |
  "Azul"`) y `NpcManager.FaccionDe` es la identidad. Antes eran dos tipos (`Types.Bando` con Violeta y
  `NpcArquetiposConfig.Faccion` con Neutral) y esa función los traducía; por eso el renombre no cambió el
  comportamiento de ningún NPC. La tabla de hostilidad está congelada en `tests/facciones.spec.luau`.
- **La única facción persistida es `DatosJugador.Faccion`.** Revisados los almacenes de parcelas, hermandades,
  subastas y los MemoryStore: ninguno guarda un valor de facción. El `actual.Bando = nil` de `ParcelaManager` limpia
  un campo que nada escribe. El atributo `Bando` del Player es derivado y se reescribe en cada carga.
- **`nuevoCombatiente` no cede el hilo.** De eso depende que la guarda de reentrada de `alAparecer` alcance: los
  dos disparadores (`CharacterAdded` y `PerfilCargado`) esperan hasta 70 s en `WaitForData`, y el segundo en
  despertar se va al ver que el personaje ya tiene combatiente.

## Deuda que generan las decisiones del 05/12 (planificadas, no ejecutadas)

Anotada antes de ejecutar nada, para que el precio de cada decisión esté a la vista cuando se pague.

- **Dos fuentes de posición** mientras dure la migración a marcadores (etapa H del
  [plan-maestro.md](plan-maestro.md)): la config y el marcador colocado. Es el precio de que la migración sea
  gradual en vez de un día de mudanza. Mientras dure, saber de dónde salió cada cosa exige leer el informe de
  arranque, que lo imprime.
- **Dos carpetas de modelos** (`Plantillas` del repo y `ModelosRaidBlox` del propietario) con un orden de
  precedencia que hay que recordar. Mitigado por la línea del log que lo dice en cada arranque. La alternativa
  —una sola carpeta— era peor: el sync de Rojo sobrescribiría un modelo definitivo que reemplace a un placeholder
  con el mismo nombre.
- **Si se unifican `Types.Bando` y `NpcArquetiposConfig.Faccion`** en un solo tipo, el compilador deja de distinguir
  una facción de jugador de una de NPC; hoy las distingue porque son uniones distintas. Decisión abierta.
- **El nombre técnico y el identificador lógico pueden separarse** si alguien renombra un objeto en el Explorador.
  No rompe nada —el software no lee `Instance.Name`— pero confunde a quien lee el Explorador. Lo detecta la
  herramienta de validación de la etapa C.

### Barras compartidas entre clases (07/12) — corregido

La generalización del mismo día cubrió el default, pero no el caso que importa:
las barras **guardadas** eran una sola lista para todas las clases. Cambiar de
Chatarrero a Asesino dejaba equipadas habilidades del Chatarrero, y el servidor
no deja lanzar lo que no está en las barras. Ahora se guardan por clase
(`BarrasPorClase`); detalle en [asesino.md](asesino.md) §3.1.

**Lo que esto enseña sobre la corrección de ayer:** arreglé el valor por
defecto porque era lo que vi, y di el problema por resuelto. El caso que
importaba era el dato guardado, que es el que tiene cualquier jugador que ya
jugó. Una corrección que solo cubre al jugador nuevo no es una corrección.

### Asesino, hito 2: lo que queda con filo (07/12)

- La interfaz del Asesino es provisional y no tiene evidencia en Studio.
- El nombre del objetivo de los combos viaja como atributo (`CombosObjetivo`)
  solo para la interfaz; el servidor nunca lo lee.
- ~~`ColmilloReina` sin tipo de arma~~: resuelto el 07/12, es una daga.
- Paso Sombra mide el espacio libre con una caja de 2 × 4,5 × 2; si los
  personajes definitivos son más grandes hay que ajustarla.

### Bardo y Bufón, hitos A a J (12/12)

- **Sin Studio ni multijugador.** 30 habilidades «Implementado sin
  verificar», NO-GO. Guion de 48 pasos en [bardo-bufon.md](bardo-bufon.md) §8.
- **Caos (028), hito K.3:** inversión de controles en el cliente
  (`ControlModule`), decidida y acotada por el servidor; sin verificar en
  ninguna plataforma; no invierte con clic para moverse ni con un
  `PlayerModule` ajeno; el servidor no puede comprobar la inversión (la
  penalización garantizada sigue siendo la del servidor).
- **Arte e ítems:** sin instrumentos (laúd, tambor), animaciones ni sonidos.
- **Empuje a jugadores (K.4):** la resistencia del 010 solo la consulta
  `Empujar` (NPC). Los desplazamientos forzados que sí mueven jugadores son
  del Arquero y del Summoner (congelados) y no la consultan: sin efecto
  observable hoy, a decidir por el dueño.
- **Hito L (13/12):** posturas SONG/DANCE eliminadas. `CambiarPostura`
  queda registrada como acción obsoleta que no hace nada (solo la mandaría
  un cliente modificado: los scripts del cliente vienen del servidor), con su
  propio reloj para no gastar el turno compartido. R1 + ↓ del Bardo quedó
  libre, sin asignar.
- **Resuelto en el hito L.11 (13/12):** cambiar de clase con la Danza de la
  Muerte en curso acreditaba su costo en el recurso de la clase nueva y
  borraba su recarga de 20 min del perfil; y `Reembolsar` sin cobro anotado
  regalaba el costo de la ficha. Ahora cada cobro se anota por ejecución
  (`LibroCobros`), `ElegirClase` cierra la clase anterior antes de cambiarla
  y al cambiar de clase no se devuelve nada. Probado con
  `tests/reembolsos-cambio-clase.spec.luau` y contratos (sin Studio). Queda
  como decisión: un jugador muerto o desconectado no recibe reembolsos
  (también un disparo del Arquero que falla en el instante de morir).
- **Resuelto en el hito K:** costo efectivo de maná en la validación previa
  (afecta a todas las clases con descuentos de talento: ahora pueden lanzar
  con el maná justo del costo rebajado) y debuffs resistidos que habilitaban
  el crítico del Corte Armónico.
- **Motor compartido:** `RegistrarModificadores` toca el camino de cada golpe
  de todas las clases. Sin modificadores es neutro (contratos y pruebas),
  pero la regresión real de las demás clases necesita Studio.
- Balance provisional: ver [bardo-bufon.md](bardo-bufon.md) §5 y §7.

### Summoner, hitos A a K (12/12)

Todo «Implementado sin verificar»; la clase es **NO-GO** hasta el guion de
`docs/summoner.md` §10. Lo que queda con filo, a propósito:

- **Sin Studio:** ni la IA, ni las rutas de `PathfindingService`, ni el
  mando, ni el panel se ejecutaron nunca. Los parámetros del agente (2 × 5
  studs, sin saltar) son de los rigs procedurales.
- **Arte:** rigs de bloques y 12 skins de ejemplo sin modelo ni AssetId.
- **Balance provisional:** costos, daños, perfiles, escudo del Velo,
  regeneración de la Bendición. Auras de varios Summoners: decidido (12/12)
  que no se acumulan (cuenta la mayor), delimitado a Pulso de Vigor y Aura
  de Égida.
- **Zonas sin invocaciones:** decidido (12/12) no marcar ninguna; el
  mecanismo queda para una decisión posterior.
- **Skins:** decidido (12/12): las 12 de ejemplo siguen deshabilitadas
  hasta tener modelo y comprobación de desbloqueo (hoy no existe ninguna
  comprobación de propiedad: `SkinValida` rechaza cualquier skin con
  `Desbloqueo`).
- **Órdenes sin generación:** una orden que llega después de un reemplazo
  se aplica a la entidad nueva (el estado del panel y lo interno sí van
  atados a la generación).
- **Cambios compartidos del motor:** tope de −80 % de Defensa, velocidad de
  casteo, lentitud de ataque en la cadencia de los NPC, `marcarCombate` que
  marca al dueño, regla del Neutral con invocaciones. Tocan a todas las
  clases; las pruebas estáticas los cubren, Studio no.
- **Línea de visión del ataque básico:** usa los obstáculos registrados del
  motor (como el resto de las habilidades), no toda la geometría.
- **M2 del Arquero** sigue abierto: no se tocó la búsqueda compartida de
  combatientes sin mediciones (para medir: `DiagnosticoSummoner` y
  `DiagnosticoProyectiles`).

### Arquero, hitos A a F (08–09/12)

- Nada del Arquero está probado en Studio ni en multijugador. Las 30 están
  «Implementado sin verificar». **El Arquero no está listo para producción.**
  Guion preparado: docs/arquero.md §8 (pasos 1–55); auditoría: §10.
- Mando: resuelto el 11/12. R1 es el modificador (R1 + X/Y/B/↑ elige la
  barra I–IV; R1 solo, el mapa al soltar); falta probarlo con un mando real
  (docs/arquero.md §8, pasos 56–66). Riesgo a mirar ahí: un ProximityPrompt
  con `GamepadKeyCode = ButtonY` (comercio) compite con Y, que el combate ya
  tomaba antes de este cambio.
- Lint con la API completa de Roblox: pendiente de una máquina con red (en
  este entorno corre con la biblioteca mínima de selene, y se informa).
- Proyectiles: cada flecha recorre todos los combatientes por frame
  (`EnemigosEnRadio`); falta una grilla espacial compartida por frame
  (revisión del hito G, M2). Medir primero (guion, pasos 51–52).
- Muro de Estacas: no frena el cuerpo a cuerpo de jefes ni Raid Bosses
  (aprobado por el dueño el 11/12, igual que el Dominio). Solo el golpe: la
  pieza sigue sólida y no se atraviesa geometría, puertas ni límites de
  arena. Comunes y élites siguen frenados.
- Presupuestos de rendimiento (`MaxSubpasos`, `RumbosPorSegundo`,
  `RafagaRumbos`, `IntervaloRumbo`, `Dominio.MaxEmpujes`,
  `Legado.MaxIntentos`): topes de seguridad sin medir; se ajustan con los
  pasos 51 y 52 del guion.
- Legado (030): la ventana de 15 s está aprobada (09/12) como balance
  inicial; se revisa después de las pruebas de balance en Studio. Por
  decisión del dueño solo previene muertes de la tubería de combate: no
  protege de caídas al vacío, `Reset`, zonas de muerte ni de la eliminación
  administrativa del personaje (`Health = 0` de otros sistemas). Con varios sistemas de
  prevención registrados (Asesino y Arquero) gana el primero que responde.
- Dominio (027): no rechaza los golpes de jefes ni Raid Bosses ni los
  empuja (decisión del dueño, 09/12); el empujón a un
  NPC por `PivotTo` no avisa a su IA. «Cuerpo a cuerpo» se deduce de la
  habilidad (sin proyectil, sin daño solo mágico, alcance o giro ≤ 10): una
  marca explícita de golpe cuerpo a cuerpo en el catálogo sería más clara.
- Legado (030): corregido en el hito G. Cada paso secundario (buscar
  destino, mover, invisibilidad, anuncio) corre protegido dentro de
  `EfectosCombate.ResolverLegado` y la vida nueva se calcula antes: una
  falla secundaria se registra y la muerte se previene igual.
- Gran Bombardeo (20 flechas por activación) y el umbral de ejecución del
  Juicio (10 %) son provisionales.
- Sin pruebas de integración con managers reales: el ejecutor solo carga
  `ReplicatedStorage`. Haría falta un entorno con el motor (Studio o un
  ejecutor tipo Lune con simulación de Workspace) para correrlas.
- Railgun: ninguna pieza del mapa tiene `AtravesablePorFlechas`; la política
  existe pero hoy no atraviesa nada.
- Muro de Estacas: recurso visual temporal (pieza de madera); falta el
  modelo definitivo. La IA de los NPC no lo rodea a propósito: la física la
  frena y el golpe a través se anula.
  Procedimiento: docs/arquero.md §8.
- Resistencias elementales: solo el atributo `Resistencia<Elemento>` del
  modelo; ningún NPC ni equipo lo pone todavía.
- Munición devuelta (ráfaga cortada, disparo que no sale): al inventario; si
  no hay lugar o el perfil ya se cerró (desconexión), al buzón con id fijo
  por disparo (`arquero:municion:<id>`), sin duplicar. Corregido en el hito
  G: antes se perdía. Riesgo que queda: si DataManager acepta el `AddItem`
  sobre un perfil que ya hizo su guardado final, se perdería; el orden de
  `PlayerRemoving` entre managers no está medido en Studio.
- Trampa de Red Raíz: la ve solo su dueño (ni su grupo); si el grupo debería
  verla es una decisión de diseño pendiente.
- Precio de la munición (2 y 3 de oro) y fabricación en la Herrería: valores
  iniciales; la receta queda para después de revisar la economía.
- Desplazamiento: la caja de barrido (80 % del ancho, 60 % del alto del
  cuerpo), la caída máxima (6) y la subida (3) no están medidas en Studio.
  El retroceso a un NPC por `PivotTo` no avisa a su IA.
- Gracia anclada: la usan los desplazamientos cortos del Arquero y del
  Asesino (Paso Sombra, Cadena). Piedras, pergaminos, viajes de zona, el
  empujón de asedios y la reaparición siguen con la gracia común (aceptan
  cualquier posición durante la ventana): auditoría aparte pendiente.
- Instinto: la «visión» es la distancia máxima de cámara del cliente; no
  tiene efecto de servidor (no hay niebla ni detección por distancia).
- Todo `ArqueroConfig.Balance` y los ítems nuevos son provisionales.
- El barrido usa `Workspace:Spherecast` y la geometría de personaje es un eje
  con radio fijo: sin medir en Studio contra personajes R6/R15 y NPC grandes.
- Tocar el botón táctil de Disparo Preciso tensa y suelta solo a los 0,8 s:
  en móvil no hay «mantener».
- El origen y la mirada del personaje son del cliente (física de Roblox): el
  límite de 100° de desvío no frena a quien gira la raíz con un exploit.
  Es la misma deuda de anti-cheat de todo el juego.
- La «visión» de Instinto de Cazador (008) no tiene significado de servidor.
- Desarme (024), cadenas (019), campo repelente (027) y barricada (020) son
  piezas nuevas sin equivalente en el motor.

### Asesino, hito 6: consolidación (08/12)

**Corregido** (con prueba o contrato que lo vigila):

- **Jefes de mazmorra sin reglas de jefe.** «Es jefe» se deducía de
  `ReduccionAturdir < 1`, que solo ponía `RaidBloxManager`: el jefe de la Cripta
  podía ser inmovilizado y empujado, sufría ceguera y silencio completos,
  perdía la amenaza cuando alguien se ocultaba y detectaba con radio de élite.
  Ahora lo decide el atributo explícito `Rango`
  (`EfectosCombate.RangoDe` / `CombatManager.EsJefe`). `ReduccionAturdir`
  queda solo como resistencia numérica al aturdimiento, **sin cambios de
  balance**. Esto también afecta a las otras clases contra jefes de mazmorra
  (por ejemplo, la Trampa de Oso del Chatarrero ya no inmoviliza al jefe de la
  Cripta), que es la regla de jefe que siempre debió valer; tabla completa en
  [combate.md](combate.md#quién-es-jefe).
- **Fases protegidas incompletas.** `Invulnerable` anulaba el daño pero no los
  controles; ahora rechaza todo efecto hostil.
- **Minijuego a medias tras morir o cambiar de clase.** Se cancela y libera la
  reserva al instante (antes esperaba al vencimiento).
- **Teclas en conflicto.** El sigilo usaba `ButtonL3` (la montura) y el
  desarme `G` (la montura) y `ButtonX` (la habilidad 1). Ahora: B y N, más los
  botones en pantalla.
- **Documentación obsoleta.** `combate.md` describía al Asesino con sus cuatro
  habilidades viejas; también estaban desactualizados `datos.md`
  (`BarrasPorClase`), `chatarrero.md`, `talentos.md`, `interfaz.md`,
  `instalacion.md`, `red-y-seguridad.md`, `mazmorras.md`, `arquitectura.md`,
  `roadmap.md` y el README.
- **Motor más probable.** La extracción de venenos, la política del Festín y la
  resolución del golpe letal salieron a funciones puras (`EfectosCombate`) que
  el motor usa; ahora tienen pruebas directas.

**Sigue pendiente** (técnico):

- **Validación en Studio**: todo el Asesino (T-016, [qa-asesino.md](qa-asesino.md)).
  Postergada por decisión del propietario; no se declara listo sin ella.
- **Integración de managers sin ejecución**: no hay arnés que corra
  `CombatManager` y compañía fuera de Roblox. La integración ejecutada cubre
  los módulos puros encadenados, no los managers.
- **Pruebas multijugador**: ninguna se corrió (sección F de qa-asesino.md).

**Requiere tu decisión**:

- **Sigilo en gamepad.** Resuelto el 11/12 con el modificador R1: R1 + ↓
  (acción de clase 1). Sin menú radial. Falta probar en un mando real.
- **Aturdimiento de los jefes de mazmorra.** Siguen aturdiéndose la duración
  completa (los Raid Bosses, la mitad). Darles `ReduccionAturdir = 0.5` es un
  cambio de balance para todas las clases: no lo hice sin tu visto bueno.

### Asesino, hito 5: lo que queda con filo (08/12)

- **Nada del Asesino está validado en Studio.** Las 30 habilidades están
  implementadas y figuran como «Implementado sin verificar». Los guiones de
  prueba están en `docs/asesino.md` (7bis a 7quinto). Hasta correrlos y
  registrar evidencia, el Asesino no está listo para producción.
- **Integración sin ejecución**: `AsesinoManager`, los cambios de
  `CombatManager` y `ZonasCombate` del hito 5 dependen de instancias de
  Roblox. Las cuentas (cadena, eclipse, sifón, festín, rendimientos, piso de
  la Danza, consumo del Legado) tienen pruebas puras; las garantías de orden
  (cobrar antes de abrir, consumir antes de dañar, prevenir antes de bajar la
  vida, trampas ocultas sin pieza...) las vigila la regla estática 12, que
  lee el código: no es una prueba del juego.
- **Legado fuera de `aplicarDanio`**: una muerte que no pasa por el motor
  (caída del mapa, reset, un `TakeDamage` de otro sistema) no se intercepta,
  a propósito. Si algún sistema daña con `TakeDamage`, conviene pasarlo por
  `CombatManager.DanioEntorno`.
- **Reposicionar al activar el Legado**: el documento lo pide «si la política
  lo requiere»; no hay política que lo requiera y no se implementó.
- **Señuelo sin animación ni modelo definitivo**: una figura de partes
  temporales. El diseño visual es del diseñador.
- **Festín «de la sala»**: se aproxima con 40 studs dentro de la misma
  instancia; las salas generadas no tienen un registro de límites propio.
- **`Invulnerable`** existe pero ningún encuentro lo usa todavía.
- ~~**Dominio del Silencio y jefes de mazmorra**~~: corregido en el hito 6 (los
  jefes se identifican por el atributo `Rango`).

### Asesino, hito 4: lo que queda con filo (07/12)

- **Minijuego determinista**: la barra se dibuja en el cliente, así que un
  cliente modificado puede calcular instantes perfectos. El servidor impide
  apurar la espera, reusar desafíos, pulsar más rápido que una persona y
  saltarse costo, recarga y distancia; no impide un bot paciente. Si hiciera
  falta, se puede revelar cada ventana recién al acertar la anterior.
- **Integración sin pruebas automáticas**: `CerradurasManager`,
  `TrampasManager`, `DesafiosGanzua` y la integración en `MazmorraManager`
  dependen de instancias de Roblox. Las reglas que deciden (Mecanismos, Ganzua)
  tienen pruebas de concurrencia, recompensas y permisos; el resto lo cubren el
  chequeo de tipos estricto y el guion de Studio (asesino.md, 7quater).
- **Trampas: «alarma» no implementada**. Fallar un desarme deja la trampa
  armada o la activa; no atrae enemigos.
- **Cripto-Análisis no desarma trampas**, por decisión documentada.
- **Mecanismos de prueba solo en la Cripta**: no hay cerraduras ni trampas en
  el mundo abierto; las de jugador (Chatarrero) son las únicas fuera de una
  mazmorra.
- **Bomba de Humo del Chatarrero**: sigue aturdiendo («ceguera» de 2 s) en vez
  de usar el efecto `Cegar`. Se mantuvo sin cambios por pedido (07/12); queda
  para revisar.
- **Trampa de Oso y bandos**: un Asesino puede desarmar la de un Chatarrero
  enemigo (BandoManager.SonHostiles). Si se quisiera excluir el PvP, se apaga en
  `TrampasManager.Detectar`.

### Asesino, hito 3: lo que queda con filo (07/12)

- Las cuentas puras (ralentización, bonos, topes, dosis, controles sobre
  jefes) tienen pruebas; la integración en `CombatManager`, `EnemyManager` y
  `ZonasCombate` depende de instancias de Roblox y solo la cubren el chequeo de
  tipos estricto y el guion de Studio (docs/asesino.md, 7ter).
- El Pozo de Ácido debilita pero no genera amenaza: un enemigo debilitado no
  se entera de quién fue hasta que recibe un golpe.
- El agotamiento de la Postura Evasiva solo se ve en el mensaje de rechazo; no
  aparece en la lista de efectos.
- La Bomba de Humo del Chatarrero: ver hito 4 (se mantuvo sin cambios).

### Pendientes del Asesino que no dependen de mí

- **Consumibles de prisa frente a recargas exactas.** Acortan la recarga de
  cualquier habilidad de cualquier clase, hasta 90 %, también las Cat II–IV del
  Asesino que el documento fija exactas. Es un sistema compartido; hacer inmune
  a una sola clase es una decisión tuya.
- **La ceguera del Chatarrero es un aturdimiento.** Ahora existe `Cegar`, que es
  ceguera de verdad. Cambiar la Bomba de Humo del Chatarrero es una decisión de
  diseño sobre otra clase.
- ~~**`BandoManager` todavía habla de "Violeta"** en los mensajes de PvP.~~
  Resuelto el 19/12 con la migración a Neutral (datos v6).

### Barras por defecto atadas al Chatarrero (07/12) — corregido

La regla de las barras por defecto vivía en `ChatarreroConfig` y la leían
`DataManager` y `CombatClient` para **cualquier** clase. Hoy no se notaba porque
el Chatarrero es la única clase con barras, pero `CombatManager` no deja lanzar
una habilidad que no esté en las barras del jugador: el día que una segunda
clase tuviera 30 habilidades, un jugador nuevo de esa clase habría recibido los
ids del Chatarrero y no habría podido lanzar **nada propio**. Era un bug latente
que el pedido de la clase Asesino iba a activar.

Corregido: `ClassConfig.BarrasPorDefecto(clase)` deriva la lista de las
habilidades de la clase, y `Calidades` pasó a `HabilidadTipos`. Seis pruebas
nuevas recorren todas las clases y fallan si se restaura el comportamiento
viejo. Detalle en [auditoria-asesino.md](auditoria-asesino.md).

**La lección, que no es la primera vez:** un valor por defecto tomado de un caso
particular funciona mientras ese caso sea el único. Es la misma forma del
`ArbolRoble` y del MemoryStore sin sufijo: algo correcto por coincidencia, que
deja de serlo en silencio cuando aparece el segundo caso.

### La regla 7 y lo que encontró al nacer (05/12)

La regla que verifica los identificadores citados en la documentación
(`convenciones-nombres.md` la explica) encontró dos cosas el mismo día que se
escribió, y las dos valen más que la regla:

- **Una zona inventada en una tabla de contrato.** `contratos-visuales.md`
  decía que el atributo `Destino` de un portal lleva el id de la zona "p. ej.
  `BosqueSusurrante`", y esa zona no existe: las seis reales son
  `CiudadPrincipal`, `CapitalRoja`, `CapitalAzul`, `Bosque`, `ReinoFuego` y
  `GuerraArquitectos`. Es el mismo error que el `ArbolRoble` y en el mismo
  archivo: una tabla que le dice a una persona qué escribir en Studio, con un
  valor que el juego habría rechazado. Corregido, y ahora el documento lista
  las seis para que no haya que adivinar.
- **Un agujero de cobertura en la propia regla.** Su lector de configuraciones
  entendía `Zonas = {` pero no `Config.Castillos = {`, que es la forma que
  usan **diez** de los treinta y ocho archivos de configuración. Esas diez
  tablas resolvían a "no existe" y el segundo chequeo las salteaba en
  silencio, que es la peor clase de falla: una herramienta que informa cero
  problemas porque no está mirando. Lo encontró la autoprueba de la regla, no
  yo. Hoy el chequeo vigila 19 tablas con claves reales.

Lo que la regla **no** puede ver, para que nadie le pida más de lo que da: una
ruta como `GameConfig.Datos.VersionEsquema` apunta a un número, no a una tabla
de claves, y la regla la saltea sin chistar. Quejarse de esas daba veinte
falsos positivos y un falso positivo repetido enseña a ignorar la
verificación. El precio es que un documento que nombre una tabla renombrada
pasa limpio por el segundo chequeo; lo cubre el primero, que exige que el
nombre exista en el código.

### Hallazgos de la primera sesión de pruebas en Studio (05/12)

Todo lo que sigue está **verificado en el código**, no deducido de un log que no tengo.

> **Los tres primeros se corrigieron el 06/12**, con las reglas estáticas 8 y 9 que cierran sus clases de error.
> El detalle de qué se cambió, y de las cuatro cosas que salieron distinto de lo planeado, está en
> **[plan-correcciones-gameplay.md](plan-correcciones-gameplay.md)**. Falta la validación en Studio del
> autodiagnóstico, que es T-014. Dejo los hallazgos escritos porque el motivo de cada corrección sigue siendo
> la mejor explicación de por qué el código quedó como quedó.

- ✅ **Corregido el 06/12. El Cambista (`Prestamista`) tenía tres servicios que declaraban cotización y nadie la
  registraba.** El arreglo: la tasa y la fórmula viven en una sola función (`OroDeLote`) de la que salen las tres
  cosas que tienen que coincidir —la descripción que lee el jugador, la cotización que informa el servidor y el oro
  que entrega la operación—, así que divergir dejó de ser posible. La regla 8 exige desde ahora que todo servicio
  con `Cotiza = true` tenga su cotización. Lo que sigue es el hallazgo original: Los tres
  (`Cambiar10`, `Cambiar100`, `Cambiar1000`) tienen `Cotiza = true` y `Accion = "CambiarHonor"`. La **acción sí
  está registrada** (`NpcManager.luau:574`) y el cambio funciona: valida el honor, entrega el oro y lo descuenta.
  Lo que falta es la **cotización**: `cotizaciones["CambiarHonor"]` no existe, así que en
  `NpcManager.luau:635` el `cotizar` queda nil y el cliente no recibe el número calculado. Es lo que el
  autodiagnóstico avisa, y avisa bien.
  *El riesgo real no es lo que se ve hoy:* las tres descripciones dicen "Recibís 5 / 50 / 500 de oro" escrito a
  mano, y el oro verdadero sale de `NpcArquetiposConfig.Cambio.OroPorHonor`. **El día que alguien toque esa
  constante, las tres descripciones mienten** y nada lo detecta. El arreglo que propongo es registrar la cotización
  (`lote * OroPorHonor`), que de paso hace imposible la divergencia. La alternativa —poner `Cotiza = false`— calla
  el aviso y deja el texto a mano, o sea deja el problema.
- ✅ **Corregido el 06/12. El aviso de `NpcArquetipo` era correcto y no servía para decidir nada.** Ahora el
  autodiagnóstico informa dos números distintos —cuántos NPC hay colocados a mano y cuántos quedaron registrados— y
  avisa solo cuando hay un modelo colocado que no llegó a registrarse, que es la falla real. Cero colocados pasó a
  ser información. Falta probarlo en Studio (T-014). Lo que sigue es el hallazgo original: `adoptar()` en `NpcManager` pone
  `NpcServicio`, `EstacionCrafteo` y los tags del arquetipo, pero **nunca pone `NpcArquetipo`**: esa etiqueta es un
  contrato de **lectura**, para encontrar los NPC que el diseñador coloca a mano. Los NPC que crea la plaza de
  prueba se adoptan directo, sin pasar por la etiqueta. Entonces `Autodiagnostico` encuentra cero objetos con esa
  etiqueta y avisa "¿arrancó el sistema que los crea?", que es la pregunta equivocada: el sistema arrancó y los NPC
  existen. El chequeo **no puede distinguir** "el diseñador no colocó ninguno" (lo esperado hoy) de "el sistema de
  adopción falló" (una falla real), y eso lo vuelve ruido. Un chequeo que avisa siempre enseña a ignorarlo, que es
  peor que no tenerlo. El arreglo: contar los NPC **registrados** (`NpcManager` sabe cuántos tiene) en vez de los
  etiquetados, y dejar la etiqueta como lo que es.
- **Datos durante las pruebas con Play: están aislados, y lo verifiqué store por store.** Perfiles, subastas (store
  y MemoryStore), hermandades (store, MemoryStore y tópico), parcelas, asedios, códigos de uso, config del mundo y
  baneos: todos llevan `_Studio` en Studio. El de baneos me hizo dudar porque la llamada no tiene el condicional,
  pero está en la constante (`Baneos_Studio`), así que está bien.
  ✅ **Corregido el 06/12: el MemoryStore de mazmorras ya lleva sufijo en Studio**, y la regla 9 exige que todo
  almacén del proyecto use un nombre que dependa de `IsStudio()`. En producción el nombre no cambió, así que los
  datos reales no se tocaron. Lo que sigue es el hallazgo original:
  **La única excepción era el MemoryStore de mazmorras** (`MazmorrasReservadas`), que no lleva sufijo. Hoy no se
  puede alcanzar desde Studio porque `MazmorraManager.luau:812` hace
  `local esLocal = def.PlaceId == 0 or RunService:IsStudio()`, y el camino local nunca escribe. O sea: **la
  protección está en el comportamiento y no en el nombre.** El día que alguien saque ese `or IsStudio()` para
  probar servidores reservados desde Studio —que es justo lo que uno querría hacer— Studio empieza a escribir en
  el espacio de nombres de producción sin que nada lo avise. Vale ponerle el sufijo antes de que llegue ese día, no
  después.
- **Lo que sí persiste entre pruebas:** el perfil de Studio. El oro, los ítems y el estado que te des probando
  quedan guardados en `_Studio` y aparecen en la próxima sesión. No es un riesgo para los datos reales, pero sí una
  fuente de confusión: una prueba puede pasar por algo que quedó de la anterior. Cuando haga falta, lo limpio con
  el panel de admin o reseteando ese perfil.
- **Un ejemplo en la documentación es una afirmación sobre el código, y nadie la verificaba.** La prueba T-011
  encontró que siete lugares de los documentos citaban un nodo (`ArbolRoble`) que no existe. Están corregidos, pero
  el agujero de proceso sigue: propongo una regla estática que compruebe que todo identificador citado en `docs/`
  existe en las configs. No la escribí todavía porque esa tanda era solo documental.

### Lo que la etapa C dejó pendiente

- **Un resultado de cero es ambiguo, y conviene no olvidarlo.** T-010 corrió con 0 objetos etiquetados y devolvió 0
  hallazgos. Eso es exactamente lo que devolvería también un auditor roto: si `CollectionService:GetTagged`
  fallara en silencio, la salida sería idéntica. Vale para cualquier herramienta de inspección que escribamos:
  **una herramienta que no encuentra nada no está probada**, hace falta plantarle algo conocido. Está anotado como
  T-011 en [tareas-studio.md](tareas-studio.md), y la lección aplica a las herramientas que vengan.

- **El sello de versión no lo lee el arranque todavía.** Lo lee solo el auditor, porque enganchar
  `ReplicatedStorage.Version` en `Main.server.luau` es modificar un sistema y eso no estaba autorizado. Mientras
  tanto, el informe `[RaidBlox]` del arranque **no dice qué commit lo produjo**: hay que correr el auditor para
  saberlo. Es una línea de código y espera aprobación.
- **La validación de compatibilidad de rigs es estructural, no funcional.** Dice si falta el `Animator` o el
  `Motor6D`; no dice si la animación se ve bien ni si el enemigo camina. Eso lo tiene que informar una persona con
  Play, y hasta que llegue ese informe un modelo queda como "compatibilidad sin verificar".
- **La salida del auditor viaja copiando y pegando.** Un script de Studio no puede escribir archivos, así que el
  CSV sale por la consola. Si la consola corta la salida, el importador lo detecta comparando con la marca de
  cierre, pero no lo puede arreglar: hay que copiar de nuevo con `.Inventario()`, que imprime menos.
- **Las colisiones de un rig no se pueden validar estáticamente.** El motor reescribe `CanCollide` en las partes
  del personaje en tiempo de ejecución, así que leerlo en modo edición no predice nada. El validador no las revisa
  —marcarlas daba falsos positivos y recomendaba lo contrario de lo correcto— y la pregunta se contesta con Play,
  en los criterios de la prueba manual. Si algún día hace falta responderla desde el código, tendría que ser en
  tiempo de ejecución y no antes.
- **`ValidadorModelo` no lo llama ningún sistema de gameplay todavía.** Lo usa el auditor, que solo informa. La
  etapa F tiene que integrarlo en **todas** las rutas de resolución de modelos: una ruta que no pase por
  `ClonarSiAprueba` es un agujero por donde entra un modelo sin revisar, y el agujero no lo ve nadie porque las
  otras rutas sí funcionan. Mientras tanto la garantía vive en la forma de la API y tiene 25 pruebas automáticas
  que la cubren, pero ningún camino del juego la ejerce.
- **El validador no cubre el momento de la importación.** Protege el camino de una carpeta de almacenamiento al
  mundo. Si alguien arrastra un modelo del Creator Store directo al Workspace, sus scripts corren antes de que el
  validador exista para esa instancia. Eso no se puede arreglar con código: es un procedimiento (importar siempre
  a `ServerStorage`, que no ejecuta, y revisar después) y está escrito en `docs/placeholders.md`.
- **La verificación de la copia completa compara cuentas de descendientes.** Detecta que falten instancias, no que
  una instancia salió con una propiedad distinta. Para lo que importa acá —`Archivable` omitiendo partes en
  silencio— alcanza, y una comparación profunda de propiedades en el camino de creación de cada enemigo costaría
  más de lo que daría.
- **El auditor solo mira el Workspace.** Las plantillas de `ReplicatedStorage` y los modelos de `ServerStorage`
  quedan afuera a propósito (es un inventario de lo *colocado*), así que no valida un modelo definitivo hasta que
  esté puesto en el mundo.

## Lo que queda con filo (a propósito)

- **`ArenaManager` lee y escribe `Pvp`, y `PersonalizadorManager` `Stencils`, por `(datos :: any)`**, aunque los dos
  campos **sí** están tipados en `Types.DatosJugador`. Un renombre o un cambio de forma en `Types` no rompería la
  compilación de ninguno de los dos, que es justo lo que la trampa del `:: any` advierte. No se tocó porque es
  código de persistencia que funciona y el refactor tiene más riesgo que valor hoy; cuando haya que cambiar la
  forma de `Pvp` o de `Stencils`, el primer paso es sacarles el `:: any`.

## Decisiones de la auditoría del 29/11 que quedaron como están

- **Subir un talento no exige estar al lado del NPC-028, resetear sí.** No es un olvido: gastar un punto es una
  decisión del jugador sobre su propio árbol, como repartir estadísticas, y se hace desde el panel. Borrar lo hecho
  es el oficio del **Borrador de Recuerdos**, y por eso se paga y hay que ir hasta él.
- **El minijuego de recolección se juzga con la hora que informa el cliente** (acotada por el ping medido). Un bot
  que informe siempre el centro de la zona verde no falla nunca. No duplica nada y el nodo se agota igual, así que
  lo único que se gana es saltear la prueba de habilidad; cerrarlo del todo pediría exigir que la hora de recepción
  del servidor también caiga en la zona, y eso castiga a cualquiera con latencia real.
- **Si `capturar` no logra escribir, el núcleo se cura y el castillo no cambia de dueño.** El repaso lo reabre con
  vida completa en menos de 60 s, así que hay que volver a tirarlo con lo que quede de ventana. Es recuperable y
  ahora se le avisa a la hermandad atacante (antes creía que había ganado), pero sigue siendo una ventana perdida.

## Decisiones de la auditoría del núcleo que quedaron como están

- **La recompensa de un enemigo no se reparte proporcionalmente.** Se puso un piso de aporte
  (`EnemigosConfig.AporteMinimo`, 1% de la vida máxima) porque un golpe de 1 de daño no puede pagar la recompensa
  entera, pero el que llega al piso cobra completo. Repartir por fracción castigaría al grupo: un jefe pensado para
  diez daría una décima parte a cada uno, y "todos los que pelearon cobran completo" es el diseño, no un descuido.
  La tirada de botín por participante es botín personal por la misma razón.
- **Tampoco se exige estar cerca cuando el enemigo muere.** Sería la red natural contra el "pegá y andate", pero
  castiga a quien murió en la pelea y reapareció en el cementerio, que es el caso legítimo más común. El piso de
  aporte corta el abuso sin ese daño colateral.
- **`WaitForData` y `esperarPersonaje` siguen sondeando** (cada 0,1 s y cada 0,2 s) aunque existan
  `PerfilCargado` y `CharacterAdded`. Con 50 jugadores entrando a la vez son cientos de `task.wait` por segundo,
  pero solo mientras cargan. `WaitForData` está en el camino de **cada** aparición de personaje, con timeout de
  70 s: un encuentro a mano entre señal, timeout y jugador que se va, escrito ahí, tiene más riesgo que valor.
  Cuando haya que tocarlo, primero una prueba que cubra los tres finales.
- **`validar` no mira si el arquetipo del NPC está en estado `Pendiente`.** Los NPC de oficios sin implementar se
  pueden saludar; el servicio igual responde "todavía no está disponible". Dejar que se les hable es útil para
  probar colocación de mapa.

## Resuelto el 29/11 (quedan anotadas por qué se decidieron así)

- **La espera de la reparación de campo pasó al perfil.** Estaba en memoria con `os.clock`, así que cambiar de
  servidor la reiniciaba y el recargo del triple era el único freno real. Ahora usa el mismo mapa de recargas largas
  que el combate (`CooldownsLargos`, clave `forja:campo`), que ya sobrevive a morir y a reconectar.
- **El alquiler entre jugadores avisa antes de caerse** (a un día, a una hora y al vencer). Lo que queda anotado
  arriba es que el aviso solo llega a quien esté en ese servidor.
- **Premio del asedio:** la hermandad que gana se queda con el **acceso exclusivo** al castillo hasta el próximo
  asedio, además de la renta. No se sumó honor ni botín: el exclusivo y la renta no tocan el combate, y eso es lo
  que hace que un castillo no sea una ventaja de poder.
- **La ficha de cambio de bando se sacó de la tienda:** cambiar de bando es gratis en el panel Personaje, así que
  vender una ficha para eso era vender algo que ya es gratis. A quien le quedó alguna comprada se le sigue
  mostrando para que la pueda usar.
- **El Maestro Personalizador es el #40.** Antes llevaba la etiqueta "A MEDIDA" por no ser uno de los 39; ahora
  lleva número como cualquier otro, así no hay dos formas de nombrar a un NPC.
- **El Chatarrero quedó conectado:** su Yunque Portátil también es su **bóveda** mientras dura (solo para él), y
  desmantelar un equipo **roto** rinde la mitad.

- **Las herramientas del kit inicial se reponen al entrar.** El kit se entrega una sola vez, pero las piezas que
  falten vuelven en la próxima sesión: así nadie queda sin forma de recolectar si el kit crece o si vendió su pico.
  Eso significa que vender una herramienta y volver a entrar regala una nueva de 8 de oro. Se aceptó a propósito: el
  callejón sin salida (nodos con la E que no dan nada) cuesta mucho más que esos 8 de oro. Si alguna vez molesta, el
  arreglo prolijo es versionar el kit en el perfil en lugar de un booleano.

## Trampas conocidas del entorno

Cosas que ya rompieron algo una vez y conviene no repetir.

- **Un `pcall` que falta en una limpieza quema el recurso para siempre.** Si `devolver` tiraba error a mitad del
  bucle, `limpiar` no corría, y es el único lugar que libera el Lugar de una partida de arena: con
  `PartidasSimultaneas` lugares quemados, el emparejador deja de armar partidas **sin decir nada**.
- **Un `PlayerAdded` no alcanza para los que ya estaban.** Las conexiones que se arman por jugador (la muerte del
  personaje, en las arenas) necesitan además el bucle sobre `Players:GetPlayers()` en el `Init`, como hace
  `MazmorraManager`. Si no, el primer jugador del servidor queda sin esa conexión.
- **`Pruebas.Activas()` no es "soy probador".** Con `ModoPruebas` prendido en un servidor publicado — así está hoy,
  a propósito — es true para **todos**. Saltear un requisito de juego con ese flag solo (pasaba con el nivel para
  fundar hermandad y el de las mazmorras) lo desactiva para el juego entero. Lo que es para probadores se pregunta
  con `NpcsPrueba.Permitido(player)`.
- **"La acción no cede el hilo" es un comentario, no una garantía.** `NpcManager.RegistrarAccion` es una API
  pública que usan media docena de sistemas, y el cobro iba después de llamar a la acción confiando en ese
  comentario: una sola acción que cediera, hoy o en un año, y dos pedidos simultáneos entregaban los dos con un
  solo pago. Donde haya una verificación y un cobro con código ajeno en el medio, cobrar primero y devolver si
  falló; `SpendGold` es atómico y no pide nada a nadie.
- **Revalidar "¿hay algo en la ranura?" no es revalidar "¿está el mismo ítem?".** Los usos propios de
  `InventarioManager` ceden el hilo, y en esos segundos el jugador puede mover el ítem con `MoverItem`: el consumo
  se comía lo que hubiera quedado en la ranura. Después de una pausa, lo que identifica un ítem es su `Uid`.
- **Una sola baja en una tabla indexada por instancia es una fuga.** `EnemyManager` solo borraba de `npcs` en el
  handler de `Murio`, así que un enemigo cuyo modelo se destruye sin morir quedaba en la tabla para siempre: la IA
  lo seguía pensando cada tick y retenía su Modelo, su Humanoid y las tablas de amenaza. Toda tabla indexada por
  instancia necesita su `Destroying`, y si de esa baja depende algo más (la reaparición del puesto), un hook que lo
  haga.
- **Una tabla indexada por Player se puede volver a poblar después del `PlayerRemoving`.** El contador de avisos
  del puente se incrementaba sin mirar si el jugador seguía: un aviso emitido en los milisegundos que siguen a la
  salida creaba una clave con un Player retirado, que mantenía viva esa instancia hasta cerrar el servidor. El
  `PlayerRemoving` limpia; la escritura tiene que negarse.
- **`Siguiente += Intervalo` con `Intervalo = 0` es el servidor colgado.** El bucle de efectos periódicos corre
  dentro del Heartbeat. No es explotable (el valor sale de config) pero un cero de dedo en `ClassConfig` cuelga el
  juego, así que se pone el piso donde el efecto entra, no donde se ejecuta.
- **Un contador por jugador no distingue dos pedidos del mismo jugador.** El aviso automático de rechazo se
  tapaba entre pedidos solapados: si A avisaba durante su pausa, B se callaba. Lo que es por pedido se marca por
  hilo.
- **Un atributo de contrato no sirve si nadie lo escribe.** La exención de vuelo del anti-cheat miraba `Montado`;
  MonturaManager escribe `Montura`. Nunca se activó. Si un módulo documenta un atributo, hay que verificar que
  alguien lo esté escribiendo de verdad.
- **Una clave vacía no quiere decir "no hay nada en camino".** Entre la muerte de un jefe de mundo y su
  reaparición, `jefes[id]` está vacío: el panel de admin podía invocar ese mismo jefe en la ventana y quedaban dos
  vivos con el mismo id. Lo que está agendado también se anota.

- **Un `PlayerRemoving` tardío no puede escribir en el perfil.** El de `DataManager` corre primero (su `Init` es el
  primero), y después de `EndSession` el perfil está inactivo: `Mutar` devuelve false sin hacer nada **y sin un
  warn**. Así la arena no le cobraba la derrota a quien se desconectaba. Lo que tenga que persistir al irse va en
  `DataManager.AntesDeLiberar`.
- **Validar un permiso antes de escribir no alcanza si entre las dos cosas hay una pausa.** `disolver` cerraba el
  banco de la hermandad y recién después verificaba que quien pedía fuera el líder: cualquier Recluta podía
  invocar el remote y dejar el banco inusable durante cada ida y vuelta de DataStore. Y si la escritura siguiente
  salía "no se sabe", el banco quedaba cerrado sin que **ningún** camino del código lo reabriera.
- **Un flag en memoria no cierra nada.** `limpiar` de las mazmorras destruía la carpeta y sacaba la instancia del
  registro, pero los `task.delay` pendientes seguían mirando `Estado == "Jugando"` y creaban los enemigos de la
  sala siguiente fuera de una carpeta ya destruida: quedaban con su IA corriendo para siempre y atacaban al
  próximo grupo que reusara el Lugar. Lo que se limpia se **marca** cerrado, y todo callback diferido mira la marca.
- **Un `UnaVez` por tipo de producto.** El tope de "una sola vez" lo declaran cuatro productos, pero el chequeo
  miraba un solo campo del perfil (`PackInicio`): las tres skins quedaban a la venta aunque el jugador ya las
  tuviera. Y el tope hay que hacerlo cumplir también en `ProcessReceipt`, porque el cliente puede disparar
  `PromptProductPurchase` por su cuenta.

- **Mover un personaje sin avisarle al anti-cheat lo devuelve al punto de partida.** El chequeo de velocidad lee el
  salto como imposible, lo manda a su última posición válida y además le anota una infracción (tres seguidas fuerzan
  un respawn). Se reportó como "usás una piedra, te hace viajar pero volvés a la piedra donde warpeaste", y al
  buscarlo aparecieron cuatro sistemas con el mismo olvido: las piedras, **dos de los tres pergaminos**, el empujón
  del recinto de un castillo (que devolvía al intruso **adentro**) y el "Ir" de depuración. La forma correcta es
  `AntiCheat.Mover(player, cframe)`, que pide la gracia en el mismo paso; `python3 tests/estaticas.py` falla si
  algún archivo mueve un personaje sin nombrar al anti-cheat.

- **`AntiCheat.SetVelocidadPermitida` tiene un solo cupo.** Montura, adrenalina y buffs escriben en el mismo lugar,
  así que quien quiera **devolver** el permiso tiene que mirar primero si el que está puesto sigue siendo el suyo
  (`AntiCheat.VelocidadPermitida`). Apagar la adrenalina sin mirar le saca el permiso a la montura y el anti-cheat
  empieza a rubberbandear a un jugador montado que no hizo nada; y al revés, devolverlo solo cuando no hay montura
  dejaba el umbral alto el resto de la sesión si el jugador se montaba antes de que se terminara.
- **Un bucle que corrige cada medio segundo no puede avisar cada medio segundo.** El recinto del castillo empujaba
  y avisaba juntos: parado en el borde eran dos remotes por segundo, para siempre. El empujón sigue a 0,5 s; el
  aviso tiene enfriamiento por jugador.
- **Una foto para "deshacer" se guarda después de que el cambio entró, no antes.** En Cosméticos se guardaba al
  entrar, así que un pedido que fallaba o que no cambiaba nada igual encendía el deshacer, y el próximo cobraba (y
  duplicaba el precio) por restaurar lo mismo que ya estaba.
- **Un `FireAll` periódico tiene que comparar antes de mandar.** El estado de la Guerra se difundía cada segundo
  incluso en "Esperando", sin cambios: un remote por segundo a todo el servidor para no decir nada. Ahora se compara
  con el último y el que entra fuerza una difusión, porque necesita el estado aunque no haya cambiado.
- **Preparar dos veces el mismo objeto deja dos conexiones.** Un nodo de recolección al que se le vuelve a poner la
  etiqueta abría dos minijuegos por apretada, y el segundo rebotaba contra el primero. Las tablas indexadas por
  `Instance` también se sueltan en `Destroying`, o crecen para siempre.

- **Una escritura que falla no siempre es una escritura que no entró.** Un `UpdateAsync` puede escribir y devolver
  error igual (timeout después del commit). Un camino de devolución que confía en ese error regala lo que acaba de
  vender: pasó con la puja de parcela, el alquiler, la toma de un alquiler y los 25.000 de declarar un asedio. Antes
  de devolver hay que releer y buscar la **prueba** de que la operación entró. La Casa de Subastas lo resuelve con
  un token, porque ninguna otra transición toca la publicación después; en las parcelas el token no sirve (otro
  servidor escribe encima), así que la prueba es el estado mismo: quién es el pujador, hasta cuándo está pagada,
  quién es el inquilino.
- **`DataManager.AddGold` puede devolver `false`** (perfil ya inactivo, o monto sobre el tope, donde es todo o nada
  y no recorta). Ignorarlo destruye el oro en silencio: sin buzón y sin un aviso en el log. La regla práctica:
  **una devolución sin ninguna pausa desde el cobro no puede fallar** (mismo oro, mismo perfil, mismo tick) y puede
  usar `AddGold` directo; **después de una pausa** — un teleport, una escritura de DataStore — tiene que ir por
  `Buzon.DarOro` o por un helper con id fijo, porque el jugador puede haberse ido en el medio. Lo mismo vale para
  cualquier oro que se **gana** y no se devuelve (recompensa de mazmorra, oro de combate): ahí el que falla es el
  tope, y lo que no entra va al buzón. Lo mismo con los **ítems**: `AddItem` falla con la mochila llena, así que un
  ítem que se devuelve después de una pausa va por `Buzon.EnviarItem` con id fijo (pasó con la semilla al plantar).
  Los `AddItem` y `AddGold` directos que quedan en el repo son todos del caso sin pausas, donde no pueden fallar.
- **Un id fijo de buzón tiene que ser único para siempre, no por ronda.** `parcela:{id}:puja:1` era el mismo id en
  todos los remates de esa parcela, así que el primer superado del segundo remate perdía la puja entera: el buzón lo
  descartaba como repetido. Los ids llevan ahora la generación del remate.
- **Un `:: any` sobre una tabla incompleta esconde un campo faltante hasta que explota en producción.** Guardar un
  `Remate` recortado "solo con los reembolsos" dejaba un `Remate = {}` que al releerse es una tabla verdadera sin
  `Cierra` ni `Base`: rompía el panel de parcelas para todos, impedía volver a rematar esa parcela y hacía fallar el
  `Init()` entero del sistema. Si una tabla necesita un `:: any` para compilar, el tipo está mintiendo.
- **Un tope que cruza varias claves no se puede validar dentro de una sola.** El "un asedio por hermandad" se
  contaba afuera del `UpdateAsync` del castillo y adentro se revalidaba con un 0 fijo. La hermandad tiene ahora su
  propia clave y se reserva antes de escribir el castillo.
- **Todo DataStore global necesita su variante `_Studio`.** Faltaba en las parcelas, así que probar en Studio con
  acceso a la API escribía sobre las parcelas reales de los jugadores.

- **La franja de los avisos no se comparte.** Las pastillas de `Avisos` ocupan desde y = 0,6 hacia abajo, 520 px de
  ancho, y se dibujan sobre todo (`DisplayOrder` 900). La barra del minijuego de recolección estaba en y = 0,68: el
  aviso "+Mineral de Hierro x3" del golpe anterior la tapaba durante sus 4 segundos, y con la barra escondida no se
  puede acertar la zona verde. Fue la otra mitad del mismo reporte de "recolectás y no te dan nada". Al poner una
  ventana con la que haya que interactuar, mirar esa franja primero.
- **Un `Fail(...)` no se ve.** Solo 6 de las 40 pantallas miran el `ErrorCode` de la respuesta, y las que lo miran
  casi siempre revisan un código puntual. Así que un handler que rechaza sin llamar a `avisar` deja al jugador sin
  ninguna señal. Está resuelto en el puente (manda el aviso él si el handler no mandó ninguno), pero la lección
  sirve igual: **el valor de retorno de un remote no es un canal para el jugador**, es un canal para la pantalla, y
  la pantalla tiene que querer leerlo.
- **Un ProximityPrompt encendido es una promesa.** Si aparece la E, apretarla tiene que hacer algo o decir por qué
  no. Rompió dos veces el mismo síntoma ("apretás, recolectás y no te dan nada"): los nodos de la Guerra de
  Arquitectos ofrecían la E sin partida en curso y para espectadores, y la recolección de profesiones tenía tres
  retornos mudos (nodo agotado, jugador lejos, herramienta cambiada) más un intento que podía quedar colgado y
  bloquear todos los siguientes. Regla: el prompt se apaga cuando el sistema no puede atender, y **ningún rechazo
  es silencioso**. La fase de la Guerra pasa toda por `setFase()` para que los carteles no queden desfasados.
- **Un slot y tres herramientas no se resuelven con un cartel.** Con un solo slot de herramienta y tres profesiones
  de recolección, pedirle al jugador que vaya al inventario a cambiar de pico a hoz en cada nodo se leía como un
  bug. El servidor equipa sola la que el nodo pide. Para que eso funcione, el kit inicial tiene que traer una pieza
  de cada tipo que pida un nodo de nivel 1: faltaba la caña, y las orillas quedaban inrecolectables para todo
  jugador nuevo. Las pruebas lo vigilan en `tests/recoleccion.spec.luau`.
- **`Enum.Material.Water` y `Air` son materiales de terreno.** Asignarlos a una `Part` tira error. Pasó: estaba
  en las orillas de prueba de la pesca, el error ocurría dentro de `RecoleccionManager.Init()` y dejaba **todos**
  los nodos del juego sin recolectar, en Studio y en el servidor publicado. Desde entonces el arranque de
  `Main.server` es tolerante a fallas (cada sistema en su `pcall`) e imprime un informe con lo que falló.
- **`SurfaceAppearance` reemplaza el aspecto del material** y solo funciona en MeshParts. Por eso las marcas de
  normal map no tienen escala ni opacidad, y una pieza con `SurfaceAppearance` de base casi no muestra el cambio
  de material que elige el jugador.
- **Las texturas PBR de Roblox topan en 1024×1024**, y el importador acepta `.fbx`, `.gltf` y `.obj`, pero el
  recomendado es `.glb`: trae jerarquía, nombres y texturas embebidas, que es lo que hace falta para que cada
  pieza sea un MeshPart editable. Detalle completo en [personalizador](personalizador.md).
- **JSON corta los arrays con huecos**, por eso las ranuras del inventario tienen clave de texto y las gemas se
  corren al sacar una.
- **No se puede ceder el hilo dentro de `DataManager.Mutar` ni de un `UpdateAsync`.** El valor nuevo se calcula
  sincrónicamente y se devuelve.

## Cómo se verifica hoy

```bash
./tools/verificar.sh       # formato, tipos, lint, reglas estáticas, pruebas y docs generados
```

Eso es todo: una orden, dentro del repo, sin servicios externos. Corre en este orden y ninguno de los pasos se
cuenta como aprobado si se salteó por falta de una herramienta:

| Paso | Qué |
| --- | --- |
| Formato | StyLua sobre `src` y `tests` |
| Tipos | luau-lsp `--!strict` sobre `src`, con las definiciones de Roblox incluidas en `tools/` |
| Lint | selene sobre `src` |
| Reglas estáticas | `python3 tests/estaticas.py` — 4 reglas que no son de números |
| Pruebas | `python3 tests/run.py` — 147 pruebas de reglas puras |
| Docs generados | regenera la matriz de NPC y el inventario, y falla si quedaron viejos |

Hasta el 05/12 el portón vivía **fuera del repo**, en una máquina, con rutas absolutas: el propietario no podía
verificar un cambio antes de seguir. Eso era la primera deuda real del proyecto y está cerrada.

Los seis pasos pasan limpios. Y hay una quinta verificación que corre **dentro del juego**, al final del arranque: el
**autodiagnóstico** (`Systems/Autodiagnostico.luau`), que revisa lo que ninguna de las cuatro puede ver — si cada
sistema llegó a engancharse. Remotes sin handler, servicios de NPC sin acción registrada, nodos sin cartel,
etiquetas esperadas vacías. Es la red contra la falla que ya rompió el juego dos veces: un `Init` que tira error, el
`pcall` de `Main.server` que lo contiene para que no se lleve a los demás, y nada que lo diga salvo el jugador
apretando un botón que no responde. Lo que **no** cubren: nada que necesite Roblox de verdad (DataStore, MemoryStore,
ProximityPrompt, render, física, replicación). Eso es exactamente la primera deuda de la tabla de arriba.

## Mago Elemental (13/12)

- **Templos sin mundo:** los ocho están registrados pero deshabilitados (sin
  ciudad ni place). Hasta colocarlos, solo se consagra en los altares de
  prueba (probadores, zona Pruebas).
- **Sin probar en Studio** ninguna de las 80 habilidades ni la consagración.
- **Cat I entre sesiones:** no se guarda (dura menos que una reconexión). Si
  algún día se exige, sumar a `CooldownsLargos` un snapshot al salir, sin
  escribir cada 2–3 s.
- **Escarcha Superficial:** solo ralentiza; el deslizamiento no se simula.
- **Arrastres y empujes:** solo NPC desplazables (regla del motor); a los
  jugadores solo los ralentiza.
- **Críticos extra (Marca, Supernova):** se implementan como crítico forzado
  con la probabilidad justa para no pasar `CriticoMaximo`; la Finta
  Humillante del Bardo los puede anular (anula críticos forzados).
- **VFX:** procedurales y provisionales.
- **Talento «Brote generoso»** usa el modificador de potencia (`Danio`), que
  el motor aplica también a curas.

## Paladín (13–14/12; cierre técnico 15/12; motor de Roblox 19/12)

Estado: **CERRADO TÉCNICAMENTE — VALIDACIÓN FUNCIONAL EN STUDIO PENDIENTE** (matriz en
`docs/paladin.md` §8 bis; QA en el motor en `docs/qa-paladin-studio.md`).

- **Sin estado Downed:** `PALADIN_023` es una variante defensiva (ver `docs/paladin.md` §7).
- **Sin durabilidad de equipo:** la Guardia Devota solo exige el escudo equipado.
- **Las 30 se ejecutaron en el motor** (19/12, sin fallas tras corregir Alas de Custodia);
  **falta la parte con una persona**: interfaz, táctil, mando, resoluciones, VFX y persistencia
  con DataStore en el place publicado.
- **Cambio de clase:** las protecciones que el Paladín se dio a sí mismo (y la reducción del
  Avatar) duran hasta vencer con la clase nueva. Es el diseño («lo recibido queda»), y hoy solo
  cambian de clase los probadores. Decidir si cambia cuando se abra a todos.
- **Texto del desfibrilador:** con la única caída ya reservada por otro, dice «No hay ningún
  aliado caído cerca» en vez de «Otro ya lo está resucitando» (baja).
- **`SpawnLocation` neutral:** sin uno, quien no tiene equipo reaparece sobre el origen (en el
  place de QA, el vacío). El autodiagnóstico lo avisa desde el 19/12; falta revisar el place
  publicado.
- **Balance provisional** en `PaladinBalanceConfig` (incluidos los 40 %/75 % de revive). Hoy el
  tope de +50 % de vida máxima no se alcanza con el balance (solo la 004 y la 030 la suben).
- **Filtro del desfibrilador del Chatarrero:** revive a cualquiera que no sea rival, sin
  exigir Party (regla aprobada, protegida por un contrato estático).
- **Revive en el lugar de la caída:** resuelto el 14–15/12 (lugar de regreso seguro con lava,
  agua, vacío, trampas armadas, `SinReaparicion`, línea de vista y desnivel; una mazmorra
  derrotada anula las resurrecciones de su instancia). El reaparecer automático de Roblox
  también está resuelto: `CharacterAutoLoads` apagado y ventana de 120/150 s.
- **Decisiones a confirmar con balance real:** la Ciudadela de la Fe (021) renueva el escudo
  de cada aliado al máximo en cada pulso (como mucho 150 cada 2 s durante 12 s); dos Paladines
  con Corazón de Mártir sobre la misma persona salvan dos veces (una por fuente; confirmado en
el motor); la
  Provocación (008) respeta `Invulnerable` pero el proyecto no tiene un atributo de «jefe inmune
  a provocar».
- **VFX, animaciones y sonidos:** procedurales y provisionales.

## Gestor de ventanas (20/12)

Estado: **implementado y ejecutado en el motor con la suite automática (19 de 21); validación con una persona
pendiente** (`docs/interfaz.md`, «Gestor de ventanas»).

- **Sin puntero físico ni mando real en la QA:** la suite mueve y redimensiona por el mismo código que el
  puntero (empezar, mover por eventos, soltar), pero no con un mouse, un dedo ni un mando de verdad.
- **Sin cursores de redimensionar:** Roblox no trae los de flecha doble; el borde se reconoce por la zona.
- **Contenido responsivo dedicado solo en Habilidades y Mochila.** Las demás ventanas están armadas en
  proporciones y con scroll y se adaptan, pero con un tamaño muy chico el texto escalado se achica hasta su
  límite: los mínimos por ventana lo evitan; revisarlas a ojo (T-021).
- **Ids derivados del título** en las ventanas sin `Id`: cambiar el título pierde la disposición guardada.
- **Resoluciones probadas forzando el área** (`VentanaManager.ForzarArea`), no cambiando la ventana de Studio.
- **Ventanas por encima de otras capas:** al enfocarse, una ventana sube su ScreenGui dentro de la banda 50–89.
  Lo que vive en la misma ScreenGui que una ventana (atajos) sube con ella.
- **Organización rápida (21/12):** suite 26 de 29 (los 3 pendientes son entrada real). La clase de pantalla
  (escritorio, tablet, teléfono) se decide con `TouchEnabled` y el lado corto del área: Studio no es táctil,
  así que la suite probó las áreas de tablet y teléfono como escritorio (los presets y el menú sí; lo que se
  ofrece en un teléfono lo cubren las pruebas puras). Un monitor táctil con teclado cuenta como escritorio
  para el perfil guardado y como táctil para el menú: es a propósito (se agarra con el dedo, guarda con el
  monitor).
- **Sin perfil de consola:** evaluado y no agregado (razón en `docs/interfaz.md`).
- **Navegación con mando hasta el ⋮:** depende de la selección de interfaz de Roblox (no hay un atajo propio
  para no chocar con el combate).

## Geómetra (20/12, cierre funcional)

Estado: **VALIDACIÓN AUTOMÁTICA EN STUDIO CASI COMPLETA / VALIDACIÓN FUNCIONAL PENDIENTE**
(`docs/geometra.md` §9–§11). Sin defectos funcionales abiertos conocidos.

Pendiente de validación (no son defectos):

- **Una persona (T-020):** mouse, táctil, mando, escala, VFX y convivencia con las ventanas.
- **Reconexión y cambio de servidor con DataStore** (las suites usan almacenes `_Studio`).
- **024 mágica:** el motor no expone la velocidad de casteo (`AcelerarCasteo` sin lectura).

Decisiones del dueño:

- **Festín de los Mil Venenos y sangrados con tipo:** el Sangrado Vectorial (y el `Sangrado`
  del Summoner) lleva tipo para el tope de acumulación, así que el Festín lo puede detonar.
- **Aceleración del Continuo física:** hoy acelera poco al propio Geómetra.

Mejoras futuras: muros con vida estructural, VFX, selección de nodo con el mando, balance
(provisional), rangos I–V, pasivas y encantamientos (fuera del alcance).

Conservado a propósito: la guarda `devuelto` de la Ascensión (mutante equivalente, razón en
`docs/geometra.md` §10). `CobrarCompuesto` sigue sin prueba pura; lo cubre la QA en el motor.

## Desplazamiento (20/12)

- **Resuelto:** la caja del cuerpo en el destino se centraba en la raíz y, con un cuerpo de
  6 studs o más, rozaba el piso y rechazaba destinos llanos. Ahora la caja va centrada en la raíz, pero la parte que bajaría del suelo del destino se recorta (subconjunto de la caja anterior: nunca rechaza algo que antes se aceptaba). Un primer intento que la apoyaba en el suelo rompió Alas de Custodia del Paladín en la QA multijugador y se corrigió.
- **Sigue:** el cuerpo sale de `GetExtentsSize` del modelo, que cambia con la pose y con lo
  que lleva en la mano (un báculo lo agranda). Acotado a 2–12 × 4,5–20 × 2–12.

## Muerte y reaparición (14/12)

- **Sin probar en Studio** el ciclo completo (guion en `docs/combate.md`).
- **La caída no viaja entre places:** al teleportarse, la muerte se pierde y en el destino
  se aparece de cero.
- **Una carga colgada más de 25 s** pierde el turno; si esa `LoadCharacterAsync` vuelve
  después, Roblox ya reemplazó al personaje y su resultado se descarta (nunca confirma).
- **Lugar de regreso:** no detecta lava ni partes dañinas sin la etiqueta `SinReaparicion`.
- **Espectar con `StreamingEnabled`:** resuelto el 15/12 con `ReplicationFocus` y
  `RequestStreamAroundAsync`; el alcance de lo que se transmite lo decide Roblox y no se puede
  ampliar. Si no llega, la interfaz degrada (sin probar en Studio).
- **Carga que no vuelve:** Roblox no permite cancelar una `LoadCharacterAsync`. A los 90 s se
  expulsa con aviso (sesión nueva) en vez de lanzar otra encima.
- **Personaje reconciliado:** si una carga vencida termina creando el personaje, se lo
  incorpora como una reaparición (vida completa, en el spawn), sin el regreso del revive.
- **Peligros del lugar de regreso:** materiales del terreno, la etiqueta `SinReaparicion` y
  las trampas armadas. No hay en el juego otro sistema de lava o daño por zona; uno nuevo tiene
  que registrarse con `Resurrecciones.RegistrarPeligro` o llevar la etiqueta.
- **Costo del lugar de regreso:** hasta 25 lugares × (2 raycasts + 2 consultas de volumen) por
  resurrección; solo al revivir.
- **Simulador de cargas lentas (15/12):** existe (`Systems/Pruebas/SimuladorCargas.luau`,
  solo Studio). Simula latencia **alrededor** de `LoadCharacterAsync`, no un bloqueo interno de
  Roblox: un cuelgue real del servicio de avatares solo se observa si ocurre.
- **Cierre de un incidente de plataforma:** resuelto el 15/12 (19:37) con
  `EstabilidadIncidente` (20 s de calma seguidos; la oscilación sigue el mismo episodio). Queda:
  las colgadas que sigan al cerrarse se expulsan con aviso (la única recuperación sin cargas
  superpuestas).
- **Reservas en mazmorras caídas:** resuelto el 15/12 (19:37): la derrota anula las
  resurrecciones de la instancia y la caída total cancela las reservas que no se pueden
  completar. Queda: una reserva de un reanimador **vivo** en la instancia (no debería existir con
  el grupo entero caído) todavía puede esperar hasta 10 s, a propósito: esa resurrección es
  legítima.
- **Guion de Studio:** 51 casos (35 + 11 de las 18:31 + 5 de las 19:37), todos PENDIENTES.
- **Filtro de Party del Chatarrero:** sigue reviviendo a cualquiera que no sea rival (decisión
  vigente; la orden del 14/12 pidió conservarla).

## Sanador

- Verificar las 30 habilidades y su balance provisional en Studio con varios jugadores. Cubrir coexistencia de campos, HoTs y enlaces de dos Sanadores y restricciones de facción e instancia.
- La reserva simultánea entre dos Sanadores y el éxito parcial pasaron en Studio. Completar la certificación cruzada con Paladín, Geómetra y Chatarrero. Registrar derrota, cambio de instancia, desconexión y expiración de reservas.
- Validar marcos con entradas físicas de PC, móvil, tableta y mando. Medir rendimiento, legibilidad de estados y persistencia real de recargas largas. [Catálogo y criterios](sanador.md).
