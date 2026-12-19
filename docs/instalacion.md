# Instalación y pruebas

Cómo cargar el proyecto en Roblox Studio y qué probar en cada fase. Para el diseño de cada sistema, ver el
[README](../README.md).

## Dónde va cada archivo

| Archivo | Tipo en Studio | Ubicación en Studio |
| --- | --- | --- |
| `Shared/Types` | ModuleScript | ReplicatedStorage > Shared |
| `Configs/GameConfig` | ModuleScript | ReplicatedStorage > Configs |
| `Configs/ItemCatalog` | ModuleScript | ReplicatedStorage > Configs |
| `Modules/NetworkBridge` | ModuleScript | ReplicatedStorage > Modules |
| `Modules/Signal` | ModuleScript | ReplicatedStorage > Modules |
| `Main` | **Script** | ServerScriptService |
| `Systems/DataManager` | ModuleScript | ServerScriptService > Systems |
| `Systems/AntiCheat` | ModuleScript | ServerScriptService > Systems |
| `Packages/ProfileStore` | ModuleScript | ServerScriptService > Packages |
| `ClientMain` | **LocalScript** | StarterPlayer > StarterPlayerScripts |
| `Configs/ZoneConfig` | ModuleScript | ReplicatedStorage > Configs |
| `Configs/GuerraConfig` | ModuleScript | ReplicatedStorage > Configs |
| `Modules/PantallaCarga` | ModuleScript | ReplicatedStorage > Modules |
| `Modules/Avisos` | ModuleScript | ReplicatedStorage > Modules |
| `LlegadaTeleport` | **LocalScript** | ReplicatedFirst |
| `Systems/ZoneManager` | ModuleScript | ServerScriptService > Systems |
| `Systems/Guerra/ArenaGuerra` | ModuleScript | ServerScriptService > Systems > Guerra (Folder) |
| `Systems/Guerra/ArchitectWarManager` | ModuleScript | ServerScriptService > Systems > Guerra (Folder) |
| `TeleportClient` | **LocalScript** | StarterPlayer > StarterPlayerScripts |
| `GuerraUI` | **LocalScript** | StarterPlayer > StarterPlayerScripts |
| `Configs/ClassConfig` | ModuleScript | ReplicatedStorage > Configs |
| `Configs/ItemRarityConfig` | ModuleScript | ReplicatedStorage > Configs |
| `Configs/EnemigosConfig` | ModuleScript | ReplicatedStorage > Configs |
| `Configs/RaidBloxConfig` | ModuleScript | ReplicatedStorage > Configs |
| `Systems/Combate/*` (5 módulos) | ModuleScript | ServerScriptService > Systems > Combate (Folder) |
| `CombatClient` | **LocalScript** | StarterPlayer > StarterPlayerScripts |
| `CombatEffectsClient` | **LocalScript** | StarterPlayer > StarterPlayerScripts |
| `Health` (vacío) | **Script** | StarterPlayer > StarterCharacterScripts |
| `Configs/ProfesionesConfig` | ModuleScript | ReplicatedStorage > Configs |
| `Modules/EstadoCliente`, `Modules/UIKit`, `Modules/ItemInfo` | ModuleScript | ReplicatedStorage > Modules |
| `Systems/Buzon` | ModuleScript | ServerScriptService > Systems |
| `Systems/BandoManager`, `Systems/AparienciaManager` | ModuleScript | ServerScriptService > Systems |
| `Systems/Pruebas/NpcsPrueba` | ModuleScript | ServerScriptService > Systems > Pruebas |
| `Systems/Economia/*` (5 módulos) | ModuleScript | ServerScriptService > Systems > Economia (Folder) |
| `InventarioUI`, `CrafteoUI`, `SubastaUI`, `ComercioUI` | **LocalScript** | StarterPlayer > StarterPlayerScripts |

Las carpetas (`Shared`, `Configs`, `Modules`, `Systems`, `Packages`) son objetos **Folder**.
`ProfileStore` es la librería de loleris (licencia Apache 2.0, incluida en `ProfileStore.LICENSE.txt`).

## Opción A: Rojo (recomendada)

1. Instalá Rojo (https://rojo.space) y su plugin de Studio.
2. En la raíz del repo: `rojo serve` (en Windows, si `rojo.exe` está en la carpeta del repo y no instalado en el PATH: `./rojo.exe serve`).
3. En Studio: plugin Rojo > Connect. Los archivos se sincronizan solos.

Con Rojo además podés usar `selene` (lint) y `stylua` (formato); ya están configurados.

## Opción B: a mano en Studio

1. Creá las carpetas de la tabla con *Insert Object > Folder*.
2. Para cada archivo, creá el objeto del tipo indicado, poné el nombre **sin** la extensión
   (`DataManager`, no `DataManager.luau`) y pegá el contenido.
3. Los archivos `.server.luau` van en un **Script** y los `.client.luau` en un **LocalScript**; todo lo demás es **ModuleScript**.

## Antes de probar

- *Game Settings > Security > Enable Studio Access to API Services*: activalo para que Studio guarde datos de verdad.
  Sin eso, ProfileStore funciona en modo simulado y no guarda nada entre sesiones.
- Publicá el place al menos una vez: los DataStores necesitan un juego publicado.

## Cómo comprobar que funciona

1. Play en Studio. En la consola tiene que aparecer `[RaidBlox] Servidor iniciado (zona: Pruebas)`
   y, del cliente, `Datos cargados: nivel 1, oro 0`.
2. En la barra de comandos (vista de **Servidor**: *Prueba → Cambiar vista de cliente*) podés probar la API.
   Ojo: un `require` desde la barra de comandos crea **otra copia** de los módulos, sin tu perfil. Por eso en Studio
   el juego expone `ServerStorage.RaidBloxDebug`, que ejecuta las funciones de `DataManager` con la copia real:
   ```lua
   local D = game.ServerStorage.RaidBloxDebug
   D:Invoke("AddGold", 500)
   D:Invoke("AddItem", "Madera", 150)   -- llena una pila de 99 y abre otra de 51
   D:Invoke("AddExperience", 1000)       -- sube varios niveles
   D:Invoke("Ver")                       -- imprime todos tus datos
   ```
   Se aplica al primer jugador. Para otro: `D:Invoke("@NombreDeUsuario", "AddGold", 500)`.
   Cada cambio aparece en la consola del cliente (`Cambió Oro: 500`, etc.).
3. Pará y volvé a darle Play: el oro, la madera y el nivel tienen que seguir ahí.

## Probar con amigos (juego publicado)

Casi todo el contenido de prueba (zona de práctica con enemigos y el Gólem, estaciones de crafteo, nodos de
recolección, Casa de Subastas y arena de la Guerra) se crea solo en Studio... salvo que `GameConfig.ModoPruebas` esté
en `true`: en ese caso también aparece en los servidores publicados, y se puede cambiar de clase libremente.

1. Con Rojo conectado, *Archivo → Publicar en Roblox*.
2. *Archivo → Configuración de experiencia → Permisos*: dejá el juego para amigos o agregá a cada uno.
3. Entrá desde Roblox (no desde Studio) y que tus amigos se unan a tu servidor.

Notas:
- El progreso es el mismo que en Studio (comparten el guardado).
- Con `ModoPruebas`, la Guerra arranca con 1 jugador, usa los requisitos reducidos y no se cancela si un equipo queda
  vacío (la gente entra y sale mientras prueba). Para probar otras cosas sin ella: `GuerraConfig.ProbarEnStudio = false`.
- Si algo falla en el juego publicado, apretá F9: la consola muestra los errores del servidor y del cliente.
- Los comandos de prueba (`ServerStorage.RaidBloxDebug`) **no** existen en servidores publicados.
- Junto a las estaciones de crafteo hay dos NPCs de prueba: el **Banquero** (+10.000 de oro por clic) y el
  **Mercader de materiales** (cualquier material a 1 de oro, de a 1, 10 o 99). Solo aparecen con `ModoPruebas` o en
  Studio. En un servidor publicado solo los puede usar el creador del juego y los UserIds anotados en
  `ServerScriptService/Systems/ConfigServidor` (`Probadores`), una lista que los clientes no ven.
- **Studio usa un guardado aparte** (`RaidBlox_Jugadores_v1_Studio` y la subasta `_Studio`): lo que hagas probando en
  Studio no llega a tu perfil del juego publicado, y al revés.
- Cuando estén los mapas reales: `ModoPruebas = false`.

## Probar la Fase 2 en Studio

**Portales (2.1).** Al darle Play aparecen dos portales cerca del spawn: *Bosque Susurrante* (nivel 1+) y *Reino de Fuego* (nivel 20+).
- Tocá el del Bosque: sale la pantalla de carga verde, el aviso `[Studio] Teleport simulado` y la pantalla se va.
- Tocá el de Fuego con nivel 1: aparece un aviso rojo "Necesitás nivel 20...". Subí de nivel con
  `DM.AddExperience(p, 100000)` y probá de nuevo.
- El teleport real solo funciona en un juego publicado. Creá los places en *Asset Manager > Places*, copiá sus
  PlaceId a `ZoneConfig` y probá desde Roblox (no desde Studio).

**Guerra de Arquitectos (2.2).** En Studio se genera sola una arena a unos 220 studs del spawn (hacia +Z):
dos castillos holográficos, nodos de recursos en el medio y depósitos.
1. Con 1 jugador la partida arranca a los 5 segundos y te lleva a la base de tu equipo. **Hasta que arranque, los
   nodos de la arena no muestran la E**: solo sirven con la partida en curso y no tiene sentido que la ofrezcan antes.
2. Mantené presionado el botón sobre árboles (Madera), rocas (Piedra) y vetas (Hierro). Abajo a la izquierda ves la
   carga. Si un nodo rechaza la recolección, el aviso dice el motivo (no empezó, sos espectador, agotado o lejos).
3. Llevá los recursos al depósito de tu base. Todo va al **almacén del equipo**, que completa sola la etapa actual y las siguientes, así que ningún recurso se desperdicia. Arriba se ve el progreso y lo que hay en el almacén.
4. Al completar una etapa, el holograma se vuelve sólido con partículas. En Studio los requisitos se dividen por 5 para que la partida dure pocos minutos.
5. Al colocar el Estandarte ganás: +500 de oro, +100 de honor y el título "Gran Arquitecto".
- Para probar las skins: `DM.UnlockSkinEstructura(p, "Jade"); DM.SetSkinEstructura(p, "Jade")` y completá una etapa.
- Con 2 jugadores (*Test > Clients and Servers > 2 Players*) se prueba el reparto de equipos.
- Para no generar la arena mientras probás otras cosas: `GuerraConfig.ProbarEnStudio = false`.
- Las recompensas de Studio se guardan en tu perfil real. Para probar sin tocarlo: `GuerraConfig.DarRecompensasEnStudio = false`.
- Fuera de Studio, si un equipo queda vacío, la partida se cancela sin recompensas (evita ganar solo con una cuenta alternativa).

**Mapa propio.** Si armás la arena a mano, seguí la convención del comentario de `ArenaGuerra` (carpeta
`GuerraArquitectos` con `Base_Azul`, `Base_Rojo` y `Recursos`). Si existe, se usa esa en vez de generar una.

## Probar la Fase 3 en Studio

Elegí una clase en el selector y andá hacia −Z del spawn: hay muñecos de práctica, lobos, bandidos y el RaidBlox
Gólem de Obsidiana. La guía completa está en [combate.md](combate.md#probar-en-studio).

## Probar la Fase 4 en Studio

Abrí la mochila con I. Cerca del spawn hay estaciones de crafteo, nodos de recolección y la Casa de Subastas. La guía
completa está en [economia.md](economia.md#probar-en-studio).

## Probar las fases 5 a 7 y el Chatarrero en Studio

| Qué | Cómo |
| --- | --- |
| Misiones | Hablá con los NPCs con "!" cerca del spawn. Guía: [misiones.md](misiones.md) |
| Grupo y hermandad | Botones del menú lateral. Para probar con otro jugador: *Prueba → Clientes y servidores → 2 jugadores*. [grupos.md](grupos.md), [hermandades.md](hermandades.md) |
| Voz | Botón Voz; necesita la voz activada en la experiencia. [voz.md](voz.md) |
| Mazmorra | Entrada de la Cripta en la zona de pruebas. [mazmorras.md](mazmorras.md) |
| Tienda | Botón 🛒. Con Id 0, los pases y productos se **simulan**. Pestaña Pase: simulá "Pase de Batalla" en Pases y reclamá el nivel 1 Premium para tener la mascota Lumi. Códigos: `RAIDBLOX`, `BIENVENIDA`. [monetizacion.md](monetizacion.md) |
| Montura | G o el botón de la barra |
| HUD y ajustes | Panel Personaje → Interfaz: mano (zurdo), tamaño, números de daño, minimapa. [interfaz.md](interfaz.md) |
| Minimapa y mapa | Zoom con + y −; **M** abre el mapa del mundo |
| Panel de admin | Botón 🛡 Admin (en Studio lo tiene cualquiera). Probá "Invocar RaidBlox" |
| Chatarrero | Personaje → Cambiar clase → Chatarrero. **K** abre "Habilidades". Marcá un lobo con Extracción Rápida (3), matalo y volvé a usarla al lado de los restos. Los muñecos de práctica no dan Spoil. Poné el **Yunque Portátil**: tiene que servir para fabricar, para desmantelar y como **bóveda** tuya (a otro jugador no se le tiene que abrir ahí). Desmantelá un equipo roto: tiene que rendir la mitad. [chatarrero.md](chatarrero.md) |

Teclas: 1-4 habilidades · F parry · 5 y 6 pociones · G montura · Q mira · Tab objetivo · I mochila · M mapa ·
K habilidades (Asesino y Chatarrero: además Z X C V, 7 8 9 0 y Y U H J) · Asesino: B sigilo, N desarmar · / chat.

**Asesino:** el procedimiento completo de validación en Studio está en [qa-asesino.md](qa-asesino.md). Todavía no se
hizo: la validación quedó postergada por decisión del propietario.

## API del servidor (resumen)

**DataManager**
- `GetData(player)`, `WaitForData(player, timeout?)`, `IsLoaded(player)`, `SaveNowAsync(player, timeout?)` (espera a que se escriba)
- `AddGold`, `SpendGold` (falla sin tocar nada si no alcanza)
- `AddExperience(player, n)`: devuelve los niveles ganados
- `AddItem(player, itemId, cantidad, rareza?, meta?)`: todo o nada; si no entra, devuelve `false, "INVENTORY_FULL"`
- `RemoveItem`, `RemoveItemByUid`, `HasItem`, `CountItem`, `SetMaxSlots`
- `EnviarOroOffline(userId, cantidad, motivo)`: buzón para jugadores desconectados (lo usa la Casa de Subastas)
- `AddPremium`, `SpendPremium`, `ReciboYaProcesado`, `MarcarRecibo`: **solo** para la monetización (`ProductosManager`)
- Señales: `PerfilCargado(player, datos)`, `DatosCambiados(player, seccion)`

**NetworkBridge**
- Registrar remotes nuevos en la tabla `DEFINICIONES` del módulo (marcando `Critico` para ataques/uso de ítems).
- Servidor: `OnEvent`, `OnInvoke`, `FireClient`, `FireAll`, `FireList`
- Cliente: `Fire`, `Invoke` (devuelve siempre `{ Success, ErrorCode, Data }`), `OnEvent`
- `Guard.Number / Integer / String / Boolean / OneOf / InstanceOf`: validar **todo** argumento del cliente

- `AddHonor`, `AddTitulo`, `UnlockSkinEstructura`, `SetSkinEstructura`

**ZoneManager**
- `Teleportar(player, zonaId, spawnId?)`: valida nivel y avisa al jugador si no puede
- El nivel mínimo se valida también al llegar al place: si alguien entra sin nivel, se lo manda a la Ciudad Principal (o se lo expulsa si esa zona no está configurada)
- Portales: Part con tag `Portal` y atributo `Destino` (opcional `Spawn`, que tiene que ser un Part dentro de la carpeta `PuntosDeLlegada` del place de destino)

**AntiCheat**
- `Gracia(player, segundos)`: llamalo antes de mover al jugador desde el servidor (teleports, empujones)
- `SetVelocidadPermitida(player, n)`: monturas y buffs de velocidad
- Atributos del jugador `Montado` / `Volando` = `true` para vuelo legítimo
- Señal `Infraccion(player, tipo, detalle)` para logs

## Cambios respecto al prompt original

- **ProfileStore en vez de ProfileService**: es el sucesor del mismo autor, con session locking incluido, y su
  sistema de mensajes resuelve el buzón offline.
- **La rareza vive en cada ítem**, no en el jugador.
- **`MonedasRobux` pasó a llamarse `MonedasPremium`** y no se puede modificar desde la API general.
- **Anti-noclip**: se detecta levitación (más de 3 s en el aire). Atravesar paredes no se chequea con rayos porque
  da falsos positivos al doblar esquinas. Igual no sirve de nada, porque cada acción valiosa valida la distancia en el servidor.

## Chat de voz

`default.project.json` pone `VoiceChatService.EnableDefaultVoice = false` y
`UseAudioApi = Enabled` (el juego arma sus propios canales). Si Rojo no los
aplica, ponelos a mano: **Explorador → VoiceChatService → Propiedades**. Además
activá la voz en **Configuración del juego → Comunicación**. Detalle en
[voz.md](voz.md).

## Interfaz: menú lateral y chat

- Los botones (Personaje, Grupo, Hermandad, Tienda, Voz, Mira, Montura, Mochila
  y Admin) van en una **columna vertical** a la izquierda
  (`Modules/MenuLateral.luau`), o a la derecha con el ajuste "Zurdo". El resto
  del HUD está en [interfaz.md](interfaz.md).
- El **chat** es una ventana propia (`ChatUI.client.luau`): se **mueve**
  arrastrando la barra de arriba y se **agranda o achica** desde la esquina ◢.
  Posición, tamaño y minimizado se guardan en los ajustes. Usa TextChatService
  (mensajes ya filtrados por Roblox, envío por el canal general); el chat de
  Roblox queda apagado y los globos sobre la cabeza siguen. `/` abre el chat.

## Pruebas automáticas de datos (fuera de Roblox)

```bash
python3 tests/run.py
```

Necesita el intérprete [`luau`](https://github.com/luau-lang/luau/releases) en el PATH. Carga los módulos de
`ReplicatedStorage/Configs` con un entorno mínimo y revisa que los catálogos cierren entre sí: que lo que venden
los NPC exista y no se pueda revender con ganancia, que las recetas usen ítems reales, que los consumibles tengan
efecto, que haya 40 arquetipos, etc. (`tests/datos.spec.luau`). Los demás `tests/*.spec.luau` cubren las reglas
puras de cada sistema nuevo: arenas, pesca y cocina, minijuegos, parcelas, construcción, pergaminos, razas,
stencils, cosméticos, subastas, talentos, asedios, rutas y recolección, más los bancos de cada clase y del ciclo
de muerte. La cuenta al día la imprime el script (el 19/12 eran 973 pruebas en 75 archivos).

Hay además revisiones estáticas que no necesitan `luau` ni Studio:

```bash
python3 tests/estaticas.py
```

Cada regla salió de un bug que ya pasó y que ninguna prueba de reglas puras podía ver, porque no son cuestión de
números sino de quién le avisa a quién:

- **Nadie mueve a un jugador sin avisarle al anti-cheat.** Mover el personaje a mano (`raiz.CFrame = …`,
  `PivotTo`) sin pedir gracia hace que el chequeo de velocidad lo **devuelva al punto de partida** y le anote una
  infracción: así se rompieron las piedras teleport y dos de los tres pergaminos.
- **Todo código de error está clasificado**: o tiene un texto para el jugador en `TEXTO_RECHAZO`, o figura en
  `CODIGOS_SILENCIOSOS` con su motivo. Un código sin clasificar es un rechazo que el jugador no ve.
- **Ningún remote tiene dos handlers.** `OnInvoke` sobreescribe `OnServerInvoke` y el primero se pierde en
  silencio; `OnEvent` los acumula, con lo que un `UsarItem` se ejecutaría dos veces por disparo. El `assert` del
  puente solo salta si los dos registros llegan a correr; esta regla lo ve sin arrancar nada.

Esas son las tres primeras; hoy son 22, cada una con el bug que la originó en `tests/estaticas.py`.

No reemplaza las pruebas dentro de Studio: red, DataStore, física e interfaz solo se pueden probar ahí.

## Pruebas automáticas dentro de Studio (Windows)

`tools/qa-studio` corre suites dentro del motor de Roblox, sin tocar el place publicado ni ningún DataStore real:
arma con Rojo un place aparte (con su plataforma y un `SpawnLocation` neutral) y lo prueba con los remotes reales.
Hoy cubre el Paladín y parte del ciclo de muerte.

```powershell
powershell -ExecutionPolicy Bypass -File tools\qa-studio\ejecutar.ps1        # un jugador, sin clics
powershell -ExecutionPolicy Bypass -File tools\qa-studio\ejecutar-multi.ps1  # cinco jugadores, un clic
```

El informe queda en `%USERPROFILE%\raidblox-qa`. Qué prueba cada caso y qué no puede probar (la interfaz vista
por una persona, el mando, el táctil, los efectos visuales y la persistencia real) está en
[qa-paladin-studio.md](qa-paladin-studio.md) y en [`tools/qa-studio/README.md`](../tools/qa-studio/README.md).

## Probar los NPC y los consumibles

1. En Studio, los NPC de prueba están en la **PLAZA DE NPC** (al oeste y un poco al sur del spawn), cada uno con
   su número sobre la cabeza y como punto celeste en el minimapa. `Invoke("Npcs")` los lista y `Invoke("Ir", "<nombre>")`
   te lleva.
2. **Alquimista Experimental** o **Barista de Tés**: comprá un elixir o un té y usalo desde la mochila. Tiene que
   aparecer el efecto en tu marco de vida. Tomá otro de la misma categoría: tiene que reemplazarlo.
3. Morí o reconectate con un elixir activo: tiene que seguir, con el tiempo que le quedaba.
4. **Banquero**: abrí la bóveda, guardá y sacá ítems, alejate y probá operar (tiene que rechazarlo).
5. **Forja:** morí unas veces y mirá la durabilidad en el detalle del equipo; reparalo con el **Reparador**.
   Con un equipo Raro o mejor en la mochila probá **Desencantador**, **Reforjador** y **Maestro Encantador**
   (las gemas las vende el Mercado Negro). En el Reforjador, antes de pagar tiene que mostrarse qué efectos tiene
   el ítem y qué puede salir; en el Encantador, **Sacar gema** tiene que devolverla a la mochila. Lejos de
   cualquier NPC, abrí la mochila: al pie del equipo tiene que aparecer **Reparación de campo** con el triple del
   precio, y al usarla una segunda vez tiene que decir cuántos minutos faltan.
6. **Casa de Subastas con pujas:** publicá algo en modo "subasta por pujas" y, con un segundo jugador
   (Test → Clients and Servers), pujá desde la otra cuenta. El oro tiene que salir al pujar; al superarte, tiene
   que volver por el buzón. Probá cancelar la subasta con una puja hecha: tiene que rechazarlo. Con
   `ModoPruebas` las subastas duran 30 min, así que para ver el cierre conviene bajar `DuracionEnStudioMinutos`.
7. **Remate de parcelas (Arquitecto, #33):** en Studio el remate dura 10 min. Pujá por una parcela libre: el oro
   tiene que salir en el momento y el cartel de la parcela tiene que decir "EN REMATE" con tu nombre. Con un
   segundo jugador, superá la puja: al primero le tiene que volver el oro por el buzón. Esperá el cierre (o bajá
   `Remate.MinutosEnStudio`) y la parcela tiene que quedar a nombre del que más ofreció, con 7 días pagos.
8. **Alquilar tu parcela:** con la parcela ganada, ofrecela en alquiler (por ejemplo 100 de oro por día, 3 días,
   como Socio). Con el segundo jugador, tomala por 1 día: al dueño le tiene que llegar el neto (90) y al
   inquilino le tiene que alcanzar para construir. Probá abandonar o fusionar con el inquilino adentro: tiene
   que rechazarlo. Ofrecé más días de los que tenés pagos al barrio: el tope tiene que bajarlo solo.
9. **Contratos del Tablón (#26):** hablale al NPC-026 o al tablón de la plaza (valen los dos). Tomá tres
   contratos diarios: el cuarto tiene que rechazarse diciendo cuántas horas faltan. Tomá un semanal: no tiene
   que gastarte un contrato del día, y la recompensa que muestra tiene que ser seis veces la base. Con un
   personaje Neutral, un contrato de guerra tiene que rechazarse; con bando, derrotá a un rival y tiene que
   sumar (la misma víctima no vuelve a contar por 10 minutos).
10. **Talentos (#28 Entrenador de Clase y #4 Borrador de Recuerdos):** con un personaje de nivel 10 o más
    (`Invoke("SetNivel", 30)` si existe, o subí con el Banquero y enemigos), hablale al Entrenador y subí un
    talento de recarga de tu primera habilidad: la barra de acción tiene que quedar lista antes que sin él.
    Subí uno de alcance y probá atacar desde más lejos. Después andá al Borrador: el primer "olvidar" tiene que
    ser gratis y el segundo tiene que cobrar 3.000. Pedí olvidar desde el panel abierto por el Entrenador: tiene
    que rechazarlo.
11. **Castillos (#39 Estratega de Asedio):** con una hermandad de 4 miembros o más (o bajando
    `AsedioConfig.MiembrosMinimos`), hablale al Estratega y mirá los tres castillos. Declarale asedio a uno: te
    tiene que cobrar 25.000, anunciarlo a todo el servidor y agendarlo (3 min en Studio). Probá declarar otro:
    tiene que rechazarlo porque ya tenés uno. Con un castillo tomado a mano en el DataStore, la renta tiene que
    caer en el banco de la hermandad una vez por día. Esperá a que empiece la ventana (3 min en Studio): el
    núcleo se tiene que poner rojo y solo lo tienen que poder golpear los de la hermandad atacante. Rompelo y el
    castillo tiene que cambiar de dueño con anuncio global; dejalo en pie y, al cerrar la ventana, tiene que
    curarse y volver a ser intocable. Con el castillo tomado, entrá al recinto con un personaje de otra
    hermandad: lo tiene que empujar afuera con un aviso. Durante la ventana del siguiente asedio, en cambio,
    tiene que poder entrar.
12. **Rutas (#22 Navegante):** hablale al Navegante y mirá los horarios. Probá subir lejos de la salida: tiene
    que rechazarlo diciendo cuánto falta. Esperá la ventana (el último minuto), parate en el muelle y subí: te
    tiene que cobrar el pasaje. Alejate del muelle y esperá la salida: te tiene que devolver el pasaje y
    quedarte en tierra. Repetilo quedándote arriba: te tiene que teleportar.
13. **NPC Cosméticos (#30):** con un arma equipada, entrá y mirá que la cámara enfoque al personaje. Cambiá un
   color y mirá la vista previa **antes** de aplicar; cerrá sin aplicar y tiene que volver a como estaba. Aplicá,
   deshacé una vez (gratis) y deshacé de nuevo: lo segundo tiene que cobrar oro.
14. **Guardián de Portales** de cada color con un personaje de cada bando: el contrario te tiene que rechazar.
15. **Informe de arranque:** en F9 → Server, al iniciar tiene que aparecer el resumen `[RaidBlox]` con el modo, la
   cuenta de nodos, estaciones, NPC, piedras y bóvedas, y la lista de sistemas que fallaron (idealmente vacía).
   Si algún sistema figura ahí, ese es el primer lugar a mirar: su error no frena a los demás, pero sus funciones
   no van a andar. El síntoma del lado del jugador es "apreté y no pasó nada" con un aviso rojo genérico, y en el
   log aparece `[NetworkBridge] <remote> no contestó una Respuesta: ¿su sistema arrancó bien?`.

   Abajo del resumen sale el **autodiagnóstico**, que es la línea más importante del arranque:

   ```
   [Autodiagnostico] Todo enganchado: remotes, NPC y mundo.
   ```

   Que un `Init` no tire error no quiere decir que haya enganchado todo lo que tenía que enganchar. El
   autodiagnóstico revisa lo que solo se puede ver con un servidor andando: que **cada remote que el cliente puede
   disparar tenga quién lo atienda**, que cada servicio que promete un NPC tenga su acción registrada, que cada
   nodo etiquetado tenga su cartel y un atributo válido, y que no haya una etiqueta esperada vacía. Si lista algo,
   ese es el problema: no hace falta reproducir nada. Junto al resumen salen dos líneas que valen para cualquier reporte de "los nodos no dan nada":
   `[Recoleccion] N de M nodos listos para recolectar` (si N < M, los nodos de la diferencia tienen la etiqueta
   pero su atributo `Nodo` no está en `ProfesionesConfig.Nodos`, y cada uno sale con su propio warn) y
   `[Guerra] arena lista: N nodos de recursos`.
16. **Recolección de profesiones:** recolectá **tres veces seguidas** la misma veta sin pausa: la barra del
   minijuego (arriba del centro) no tiene que quedar tapada por el aviso "+Mineral …" del golpe anterior.
   Después apretá E en una veta sin equipar nada. Tiene que equiparse el pico solo,
   con el aviso "Equipaste Pico de Hierro", y pagar al acertar la zona verde. Pasá a una hierba y a la orilla sin
   tocar el inventario. Soltá la E dos veces rápido sobre un nodo: el primer toque no tiene que gastar el intento.
   Si algo rechaza el golpe, **siempre** tiene que decir por qué (lejos, agotado, sin herramienta, inventario lleno).
17. **Viajes dentro de la zona:** usá una **piedra teleport** y quedate quieto 3 segundos donde llegaste: no tenés
   que volver a la piedra de la que salías. Lo mismo con el **Pergamino de Reunión** (junto al líder del grupo) y
   con el de **Regreso**. En F9 → Server no tiene que aparecer ningún `[AntiCheat] Velocidad`.
18. **Nodos de la Guerra de Arquitectos:** sin partida en curso, los árboles, rocas y vetas de la arena (al norte,
   hacia +Z) **no tienen que mostrar la E**. Entrá solo en Studio, esperá la cuenta regresiva y recién ahí tienen
   que encenderse. Al terminar la partida se apagan de nuevo.

## Probar el vendedor personalizador

1. En Studio, abrí la barra de comandos (vista de **Servidor**) y corré
   `game.ServerStorage.RaidBloxDebug:Invoke("Ir", "Personalizador")`, o caminá hasta la **PLAZA DE NPC** (al
   oeste y un poco al sur del spawn). Tocá "Probar y comprar" en el **Maestro Personalizador**.
2. Elegí la Espada de Hierro: tiene que aparecer en tu mano, con el cartel VISTA PREVIA.
3. Arrastrá para girar la cámara. Tocá la hoja: tiene que resaltarse y quedar elegida en la lista de piezas.
4. Cambiale el material (por ejemplo, Neon) y el color. Abajo tiene que actualizarse el precio.
5. COMPRAR → revisá el resumen → Confirmar. La espada tiene que aparecer en la mochila con la línea
   "Personalizada" y el oro tiene que bajar exactamente el precio mostrado.
6. Equipala: se tiene que ver igual que en el probador. Con dos jugadores (Test → Clients and Servers), el otro
   también la tiene que ver así.
7. Salí y volvé a entrar: la espada tiene que seguir personalizada.
8. Alejate del vendedor con el probador abierto: se tiene que cerrar y devolverte la cámara.

Para probar un modelo propio: ponelo en `ReplicatedStorage.CustomizableItems.Armas` con los atributos `ItemID`
(por ejemplo `EspadaHierro`) y `BasePrice`, y una pieza `Handle`. Si algo falta, la consola del servidor lo dice.
