# RAIDBLOX

MMORPG multiplataforma (PC, móviles y consolas) para Roblox, inspirado en los clásicos del género.
Todo el código está en Luau con tipado estricto (`--!strict`) y sigue un modelo **server-authoritative**:
el cliente solo pide y muestra; el servidor valida y decide.

## Estado

| Fase | Contenido | Estado |
| --- | --- | --- |
| 1 | Guardado de datos, red segura, anti-cheat | ✅ Lista |
| 2 | Zonas y teletransporte, Guerra de Arquitectos | ✅ Lista |
| 3 | Combate tab-targeting y con mira, 8 clases, jefes RaidBlox, rarezas | ✅ Lista |
| 4 | Inventario, crafteo, subastas y comercio | ✅ Lista |
| 5 | Voz, misiones, grupos, hermandades y mazmorras | ✅ Lista |
| 6 | Pases, tienda y cajas, pase de batalla, transmog, mascotas | ✅ Lista |
| 7 | HUD, números de combate, minimapa, mapa y panel de admin | ✅ Lista |
| + | Clase Chatarrero (30 habilidades), esquiva y fallo | ✅ Lista |
| + | Asesino rehecho: 30 habilidades, cerraduras, cofres y trampas | 🟡 Completo en código, **sin validar en Studio** ([QA](docs/qa-asesino.md)) |
| + | Arquero (30 habilidades) | 🟡 Completo en código, sin validar en Studio ([doc](docs/arquero.md)) |
| + | Summoner (30 habilidades, cuatro entidades) | 🟡 Completo en código, sin validar en Studio, congelado ([doc](docs/summoner.md)) |
| + | Bardo y Bufón (30 habilidades) | 🟡 Completo en código, sin validar en Studio ([doc](docs/bardo-bufon.md)) |
| + | Mago Elemental (80 habilidades, ocho templos) | 🟡 Completo en código, sin validar en Studio; templos sin mapa ([doc](docs/mago-elemental.md)) |
| + | Paladín (30 habilidades, Fe, redirección, resurrecciones) | 🟢 **Cerrado técnicamente**, probado en el motor de Roblox con suites automáticas; falta la parte con una persona ([QA](docs/qa-paladin-studio.md)) |
| + | Ventanas flotantes: movibles, redimensionables, persistentes y siempre dentro de la pantalla | 🟡 Implementado; 19 de 21 casos ejecutados en el motor de Roblox; falta probarlo con mouse, dedo y mando reales ([doc](docs/interfaz.md)) |
| + | Geómetra (30 técnicas, nodos y figuras, construcción rápida) | 🟡 **Código completo**; 29 de 30 ejecutadas en el motor de Roblox con la suite automática; validación funcional pendiente ([doc](docs/geometra.md)) |
| + | Sanador (30 técnicas, campos de Party y uso del coordinador de vida) | 🟡 Implementado sin verificar en Studio ([doc](docs/sanador.md)) |
| + | Muerte, resurrección y reaparición | 🟡 Completo en código; una parte ejecutada en el motor ([doc](docs/combate.md)) |

Las 7 fases del diseño están programadas y pasan `./tools/verificar.sh`: formato, tipos estrictos, linter,
reglas estáticas con su autoprueba y pruebas de reglas fuera de Roblox (las cifras al día salen al correr el script).
**Casi nada se probó todavía en Studio con una persona.** Lo único ejecutado dentro del motor es el Paladín, el
Geómetra y el gestor de ventanas (20/12), las facciones y una parte del ciclo de muerte, con las suites automáticas de [`tools/qa-studio`](tools/qa-studio/README.md) (19–20/12):
interfaz, mando, táctil, efectos visuales y persistencia real siguen sin mirar. Por eso ningún NPC figura como
"Probado" en la [matriz](docs/npcs-matriz.md): **los 40 están implementados** (sin verificar en Studio).
**Producción: NO-GO.**

Después del catálogo se sumaron los 39 NPC, la [bóveda global](docs/vault.md), el
[personalizador 3D](docs/personalizador.md) con stencils y marcas, las [razas](docs/razas.md), las
[parcelas](docs/parcelas.md) con sus remates, el NPC de [cosméticos](docs/cosmeticos.md) y las pujas en la Casa
de Subastas.
Falta armar los mapas reales, cargar los Ids de pases, productos y skins, subir el arte que todavía no existe
(texturas de decals y marcas, modelos `.glb`) y probar todo en Studio: ver el final de
[docs/roadmap.md](docs/roadmap.md).

## Por dónde entrar

| | |
| --- | --- |
| **Vas a diseñar en Studio** | [docs/contratos-visuales.md](docs/contratos-visuales.md): qué poner en el mundo y cómo etiquetarlo |
| **Vas a programar** | [docs/deuda-tecnica.md](docs/deuda-tecnica.md), sección "trampas conocidas del entorno" |
| **Querés verificar un cambio** | `./tools/verificar.sh` — ver [tools/README.md](tools/README.md) |
| **Buscás un documento** | [docs/README.md](docs/README.md), el índice |

Detalle por fase y pendientes en [docs/roadmap.md](docs/roadmap.md).

## Vista general

```mermaid
flowchart LR
    subgraph Cliente
        UI[Interfaces<br/>HUD · Minimapa · Mapa · Mochila<br/>Tienda · Hermandad · Chat · Admin]
        CC[Controladores<br/>CombatClient · VisualesCombate<br/>EstadoCliente · Hud · Radar]
    end
    subgraph Compartido[ReplicatedStorage]
        NB[NetworkBridge]
        CFG[Configs]
        TY[Types]
    end
    subgraph Servidor[ServerScriptService]
        MAIN[Main]
        DM[DataManager]
        AC[AntiCheat]
        MU[Mundo<br/>Zonas · Bandos · Guerra · Mazmorras]
        CB[Combate<br/>CombatManager · Enemigos<br/>RaidBlox · Botín · Chatarrero]
        EC[Economía<br/>Inventario · Crafteo · Recolección<br/>Subastas · Comercio]
        SO[Social<br/>Grupos · Hermandades · Voz · Misiones]
        MO[Monetización<br/>Pases · Productos · Pase de batalla<br/>Monturas · Mascotas · Transmog]
        AD[AdminManager]
    end
    MS[(MemoryStore<br/>subastas · en línea · mazmorras)]
    DS[(DataStores<br/>ProfileStore · hermandades<br/>subastas · baneos)]
    TS[[TeleportService]]
    MP[[MarketplaceService]]

    CC <-->|remotes validados| NB
    UI --> CC
    NB <--> MAIN
    MAIN --> DM & AC & MU & CB & EC & SO & MO & AD
    CB & EC & SO & MO --> DM
    EC & SO & MU --> MS
    DM --> DS
    SO & EC & AD --> DS
    MU --> TS
    MO --> MP
```

## Documentación

- [Instalación y pruebas](docs/instalacion.md): cómo cargar el proyecto en Studio y qué probar.
- [Arquitectura](docs/arquitectura.md): estructura de carpetas, módulos, dependencias y arranque.
- [Datos del jugador](docs/datos.md): esquema del perfil, sesión, migraciones y buzón offline.
- [Red y seguridad](docs/red-y-seguridad.md): NetworkBridge, rate limiting, validación y anti-cheat.
- [Zonas y teletransporte](docs/zonas.md): portales, pantalla de carga y validaciones de llegada.
- [Guerra de Arquitectos](docs/guerra-arquitectos.md): ciclo de partida, recursos, construcción y recompensas.
- [Combate](docs/combate.md): máquina de estados, clases, mira, esquiva, enemigos, RaidBlox, rarezas y botín.
- [Chatarrero](docs/chatarrero.md): novena clase, 30 habilidades en 4 barras, Spoil y construcciones.
- [Asesino](docs/asesino.md): 30 habilidades en 4 barras, sigilo, combos, cerraduras y trampas; [QA y procedimiento de Studio](docs/qa-asesino.md).
- [Economía](docs/economia.md): inventario, profesiones, crafteo, recolección, Casa de Subastas (precio fijo y pujas) y comercio 1v1.
- [Bóveda global](docs/vault.md): banco personal con 8 pestañas, buscador y filtros.
- [Bandos](docs/bandos.md): Neutral (blanco), Rojo y Azul, PvP y cambio de bando.
- [NPCs](docs/npcs.md): 39 arquetipos, facciones Rojo / Azul / Neutral, vendedores, artesanos y Guardián de Portales.
- [Matriz de los 39 NPC](docs/npcs-matriz.md): qué funciona hoy, qué falta y el estado de cada uno.
- [Cosméticos](docs/cosmeticos.md): el NPC #30 (visual, colores, decals y marcas), barbero, mascotas y skins.
- [Descanso, contratos y reputación](docs/progresion-social.md): Tabernero, contratos diarios, semanales y de guerra del Tablón, y Emisario.
- [Viajes y exploración](docs/exploracion.md): piedras de viaje rápido, puntos de interés y establo.
- [Rutas del Navegante](docs/rutas.md): carros y barcos con horario, más baratos que el portal.
- [Arenas clasificatorias](docs/arenas.md): 1v1, 2v2 y 3v3 con rating, del Reclutador de Arenas.
- [Juegos del Crupier](docs/juegos.md): memoria de runas y pares, sin apuestas.
- [Parcelas](docs/parcelas.md): terrenos que se ganan en remate, se alquilan a otros jugadores, se comparten y se fusionan.
- [Razas](docs/razas.md): Humano y Artesano, con firma de autoría en lo que fabrica.
- [Talentos](docs/talentos.md): puntos que afinan tus habilidades, del Entrenador de Clase y el Borrador de Recuerdos.
- [Castillos y asedios](docs/asedios.md): tres castillos de hermandad con renta, y asedios agendados, del Estratega de Asedio.
- [Vendedor y personalizador 3D](docs/personalizador.md): probador sobre el avatar, material, color, decals y marcas por pieza.
- [Forja](docs/forja.md): durabilidad, reparación (incluida la de campo), desencantar, reforjar y gemas.
- [Consumibles y mejoras temporales](docs/consumibles.md): elixires, tónicos, infusiones y reglas de acumulación.
- [Misiones](docs/misiones.md): NPCs, objetivos y marcadores.
- [Grupos](docs/grupos.md): party de hasta 5.
- [Hermandades](docs/hermandades.md): rangos, permisos, banco de 4 pestañas y registro.
- [Chat de voz](docs/voz.md): canales de proximidad, grupo, hermandad y zona.
- [Mazmorras](docs/mazmorras.md): instancias para grupos, salas, jefe y modos local/reservado.
- [Monetización](docs/monetizacion.md): pases, tienda, cajas, pase de batalla, transmog y mascotas.
- [Interfaz y administración](docs/interfaz.md): HUD, ajustes y zurdos, minimapa, mapa del mundo, panel de admin y webhook.
- [Roadmap](docs/roadmap.md): fases, decisiones y pendientes.
- [Deuda técnica](docs/deuda-tecnica.md): lo que está a medias, lo que tiene filo y las trampas del entorno.

## Inicio rápido

1. Instalá [Rojo](https://rojo.space) y su plugin de Studio (o cargá los scripts a mano: ver [instalación](docs/instalacion.md)).
2. `rojo serve` en la raíz del repo (o `./rojo.exe serve` si tenés el ejecutable en la carpeta) y conectá desde Studio.
3. Publicá el place y activá *Game Settings > Security > Enable Studio Access to API Services*.
4. Play: en Output tiene que aparecer `[RaidBlox] Servidor iniciado (zona: Pruebas)`.

## Herramientas

| Herramienta | Uso | Config |
| --- | --- | --- |
| [Rojo](https://rojo.space) | Sincroniza `src/` con Studio | `default.project.json` |
| [luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) | Chequeo de tipos `--!strict` | — |
| [Selene](https://github.com/Kampfkarren/selene) | Lint | `selene.toml` |
| [StyLua](https://github.com/JohnnyMorganz/StyLua) | Formato | `stylua.toml` |

## Dependencias de terceros

- [ProfileStore](https://github.com/MadStudioRoblox/ProfileStore) de loleris (Apache 2.0), incluido en
  `src/ServerScriptService/Packages/` junto con su licencia.
