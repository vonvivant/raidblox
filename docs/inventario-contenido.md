# Inventario de contenido

**Documento generado. No lo edites a mano:** lo regenera `python3 tests/inventario.py` desde las configuraciones, y
`tools/verificar.sh` falla si quedó viejo. Para cambiar algo de acá, cambiá la config correspondiente.

Esto es qué existe en el juego como contenido y con qué números. Para saber **qué tenés que poner en Studio y cómo
etiquetarlo**, el documento es [contratos-visuales.md](contratos-visuales.md). Para los NPC, la lista completa con
su estado está en [npcs-matriz.md](npcs-matriz.md).

Una advertencia que vale para casi todo lo que sigue: **las posiciones viven en las configs, no en el Workspace.**
Los puestos de aparición de enemigos, los jefes y los puntos de exploración tienen su `Vector3` escrito en un
archivo de configuración. Eso choca con la división de responsabilidades —el posicionamiento es tuyo— y está
anotado como decisión pendiente en [contratos-visuales.md](contratos-visuales.md#posiciones-en-config-vs-en-el-mundo).


## Enemigos

Hoy todos los modelos son procedurales (`crearModelo` en `EnemyManager`): una figura simple con la escala y el color de la config. Reemplazarlos por modelos tuyos es trabajo de diseño pendiente.

| ID | Nombre | Nivel | Vida | Daño | Defensa | Radio agro | Radio correa | Escala | Pasivo |
|---|---|---|---|---|---|---|---|---|---|
| Bandido | Bandido | 4 | 220 | 14 | 8 | 35 | 80 | 1 | no |
| Lobo | Lobo Gris | 2 | 120 | 8 | 4 | 30 | 70 | 1 | no |
| Muneco | Muñeco de Práctica | 1 | 2000 | 0 | 0 | 0 | 999 | 1.2 | sí |

## Puestos de aparición de enemigos

Cada puesto crea `Cantidad` enemigos repartidos en un círculo de radio `Dispersión` alrededor de la posición, y los repone `Reaparición` segundos después de morir.

| # | Enemigo | Zona | Posición (x, y, z) | Cantidad | Dispersión | Reaparición (s) |
|---|---|---|---|---|---|---|
| 1 | Muneco | Pruebas | -20, 0, -110 | 2 | 8 | 5 |
| 2 | Lobo | Pruebas | 30, 0, -130 | 3 | 12 | 15 |
| 3 | Bandido | Pruebas | -40, 0, -150 | 2 | 10 | 25 |
| 4 | Lobo | Bosque | 0, 0, 60 | 6 | 30 | 20 |
| 5 | Bandido | Bosque | 80, 0, 120 | 4 | 20 | 30 |

## Jefes de mundo (RaidBlox)

| ID | Nombre | Nivel | Vida | Daño | Zona | Posición | Reaparición |
|---|---|---|---|---|---|---|---|
| GolemObsidiana | Gólem de Obsidiana | 10 | 4000 | 25 | Pruebas | 60, 0, -200 | 900 |
| ReinaArana | Reina Araña del Bosque | 12 | 6000 | 30 | Bosque | -150, 0, 200 | 1200 |

## Nodos de recolección

Cada nodo es una `BasePart` que vos colocás, con la etiqueta `NodoRecoleccion` y el atributo `Nodo` igual al ID de esta tabla.

| ID del nodo | Nombre | Profesión | Nivel | Herramienta | Da | Cantidad | Reaparición |
|---|---|---|---|---|---|---|---|
| FlorLunar | Flor Lunar | Herboristeria | 2 | Hoz | FlorLunar | 1 | — |
| HierbaSanadora | Hierba Sanadora | Herboristeria | 1 | Hoz | HierbaSanadora | 1 | — |
| LagoProfundo | Lago Profundo | Pesca | 5 | Cana | SalmonPlateado | 1 | — |
| Lino | Planta de Lino | Herboristeria | 1 | Hoz | Lino | 1 | — |
| OrillaRio | Orilla del Río | Pesca | 1 | Cana | Trucha | 1 | — |
| VetaAgata | Veta de Ágata | Mineria | 14 | Pico | AgataBruto | 1 | — |
| VetaAgataAzul | Veta de Ágata azul | Mineria | 24 | Pico | AgataAzulBruto | 1 | — |
| VetaAgataBotsuana | Veta de Ágata botsuana | Mineria | 24 | Pico | AgataBotsuanaBruto | 1 | — |
| VetaAgataFuego | Veta de Ágata fuego | Mineria | 25 | Pico | AgataFuegoBruto | 1 | — |
| VetaAgataMusgo | Veta de Ágata musgo | Mineria | 23 | Pico | AgataMusgoBruto | 1 | — |
| VetaAguamarina | Veta de Aguamarina | Mineria | 45 | Pico | AguamarinaBruto | 1 | — |
| VetaAlejandrita | Veta de Alejandrita | Mineria | 48 | Pico | AlejandritaBruto | 1 | — |
| VetaAmatista | Veta de Amatista | Mineria | 35 | Pico | AmatistaBruto | 1 | — |
| VetaAmatrino | Veta de Amatrino | Mineria | 34 | Pico | AmatrinoBruto | 1 | — |
| VetaAmazonita | Veta de Amazonita | Mineria | 20 | Pico | AmazonitaBruto | 1 | — |
| VetaAmbar | Veta de Ámbar | Mineria | 37 | Pico | AmbarBruto | 1 | — |
| VetaAndalucita | Veta de Andalucita | Mineria | 28 | Pico | AndalucitaBruto | 1 | — |
| VetaApatito | Veta de Apatito | Mineria | 31 | Pico | ApatitoBruto | 1 | — |
| VetaArenisca | Veta de Arenisca | Mineria | 3 | Pico | AreniscaBruto | 1 | — |
| VetaAventurina | Veta de Cuarzo aventurina | Mineria | 16 | Pico | AventurinaBruto | 1 | — |
| VetaAzabache | Veta de Azabache | Mineria | 21 | Pico | AzabacheBruto | 1 | — |
| VetaAzurita | Veta de Azurita | Mineria | 33 | Pico | AzuritaBruto | 1 | — |
| VetaBaritina | Veta de Baritina | Mineria | 9 | Pico | BaritinaBruto | 1 | — |
| VetaBasalto | Veta de Basalto | Mineria | 3 | Pico | BasaltoBruto | 1 | — |
| VetaBrecha | Veta de Brecha | Mineria | 2 | Pico | BrechaBruto | 1 | — |
| VetaCalcedonia | Veta de Calcedonia | Mineria | 15 | Pico | CalcedoniaBruto | 1 | — |
| VetaCalcitaOptica | Veta de Calcita óptica | Mineria | 18 | Pico | CalcitaOpticaBruto | 1 | — |
| VetaCaliza | Veta de Caliza | Mineria | 2 | Pico | CalizaBruto | 1 | — |
| VetaCavansita | Veta de Cavansita | Mineria | 30 | Pico | CavansitaBruto | 1 | — |
| VetaCelestina | Veta de Celestina | Mineria | 18 | Pico | CelestinaBruto | 1 | — |
| VetaCharoita | Veta de Charoita | Mineria | 39 | Pico | CharoitaBruto | 1 | — |
| VetaCianita | Veta de Cianita | Mineria | 29 | Pico | CianitaBruto | 1 | — |
| VetaCircon | Veta de Circón | Mineria | 42 | Pico | CirconBruto | 1 | — |
| VetaCitrino | Veta de Citrino | Mineria | 35 | Pico | CitrinoBruto | 1 | — |
| VetaConglomerado | Veta de Conglomerado | Mineria | 1 | Pico | ConglomeradoBruto | 1 | — |
| VetaCoral | Veta de Coral | Mineria | 40 | Pico | CoralBruto | 1 | — |
| VetaCornalina | Veta de Cornalina | Mineria | 22 | Pico | CornalinaBruto | 1 | — |
| VetaCrisoberilo | Veta de Crisoberilo | Mineria | 46 | Pico | CrisoberiloBruto | 1 | — |
| VetaCrisocola | Veta de Crisocola | Mineria | 27 | Pico | CrisocolaBruto | 1 | — |
| VetaCrisoprasa | Veta de Crisoprasa | Mineria | 34 | Pico | CrisoprasaBruto | 1 | — |
| VetaCuarcita | Veta de Cuarcita | Mineria | 5 | Pico | CuarcitaBruto | 1 | — |
| VetaCuarzoAhumado | Veta de Cuarzo ahumado | Mineria | 17 | Pico | CuarzoAhumadoBruto | 1 | — |
| VetaCuarzoCristal | Veta de Cuarzo cristal | Mineria | 15 | Pico | CuarzoCristalBruto | 1 | — |
| VetaCuarzoRosa | Veta de Cuarzo rosa | Mineria | 16 | Pico | CuarzoRosaBruto | 1 | — |
| VetaCuarzoRutilado | Veta de Cuarzo rutilado | Mineria | 25 | Pico | CuarzoRutiladoBruto | 1 | — |
| VetaDiamante | Veta de Diamante | Mineria | 50 | Pico | DiamanteBruto | 1 | — |
| VetaEsmeralda | Veta de Esmeralda | Mineria | 49 | Pico | EsmeraldaBruto | 1 | — |
| VetaEspinela | Veta de Espinela | Mineria | 47 | Pico | EspinelaBruto | 1 | — |
| VetaEsteatita | Veta de Esteatita | Mineria | 7 | Pico | EsteatitaBruto | 1 | — |
| VetaFluorita | Veta de Fluorita | Mineria | 19 | Pico | FluoritaBruto | 1 | — |
| VetaFulgurita | Veta de Fulgurita | Mineria | 30 | Pico | FulguritaBruto | 1 | — |
| VetaGalena | Veta de Galena | Mineria | 10 | Pico | GalenaBruto | 1 | — |
| VetaGneis | Veta de Gneis | Mineria | 4 | Pico | GneisBruto | 1 | — |
| VetaGranate | Veta de Granate | Mineria | 41 | Pico | GranateBruto | 1 | — |
| VetaGranito | Veta de Granito | Mineria | 5 | Pico | GranitoBruto | 1 | — |
| VetaHeliodoro | Veta de Heliodoro | Mineria | 43 | Pico | HeliodoroBruto | 1 | — |
| VetaHeliotropo | Veta de Heliotropo | Mineria | 22 | Pico | HeliotropoBruto | 1 | — |
| VetaHematita | Veta de Hematita | Mineria | 11 | Pico | HematitaBruto | 1 | — |
| VetaHierro | Veta de Hierro | Mineria | 1 | Pico | MineralHierro | 1 | — |
| VetaJadeita | Veta de Jadeíta | Mineria | 49 | Pico | JadeitaBruto | 1 | — |
| VetaJaspe | Veta de Jaspe | Mineria | 14 | Pico | JaspeBruto | 1 | — |
| VetaJaspePaisaje | Veta de Jaspe paisaje | Mineria | 13 | Pico | JaspePaisajeBruto | 1 | — |
| VetaJaspeRojo | Veta de Jaspe rojo | Mineria | 13 | Pico | JaspeRojoBruto | 1 | — |
| VetaKunzita | Veta de Kunzita | Mineria | 44 | Pico | KunzitaBruto | 1 | — |
| VetaKyanitaNegra | Veta de Kyanita negra | Mineria | 29 | Pico | KyanitaNegraBruto | 1 | — |
| VetaLabradorita | Veta de Labradorita | Mineria | 32 | Pico | LabradoritaBruto | 1 | — |
| VetaLapislazuli | Veta de Lapislázuli | Mineria | 37 | Pico | LapislazuliBruto | 1 | — |
| VetaLarimar | Veta de Larimar | Mineria | 40 | Pico | LarimarBruto | 1 | — |
| VetaMagnetita | Veta de Magnetita | Mineria | 10 | Pico | MagnetitaBruto | 1 | — |
| VetaMalaquita | Veta de Malaquita | Mineria | 33 | Pico | MalaquitaBruto | 1 | — |
| VetaMarmol | Veta de Mármol | Mineria | 6 | Pico | MarmolBruto | 1 | — |
| VetaMoldavita | Veta de Moldavita | Mineria | 36 | Pico | MoldavitaBruto | 1 | — |
| VetaMorganita | Veta de Morganita | Mineria | 45 | Pico | MorganitaBruto | 1 | — |
| VetaNacar | Veta de Nácar | Mineria | 17 | Pico | NacarBruto | 1 | — |
| VetaNefrita | Veta de Nefrita | Mineria | 38 | Pico | NefritaBruto | 1 | — |
| VetaObsidiana | Veta de Obsidiana | Mineria | 9 | Pico | ObsidianaBruto | 1 | — |
| VetaObsidianaCaoba | Veta de Obsidiana caoba | Mineria | 8 | Pico | ObsidianaCaobaBruto | 1 | — |
| VetaObsidianaCopoNieve | Veta de Obsidiana copo de nieve | Mineria | 8 | Pico | ObsidianaCopoNieveBruto | 1 | — |
| VetaOjoHalcon | Veta de Ojo de halcón | Mineria | 26 | Pico | OjoHalconBruto | 1 | — |
| VetaOjoTigre | Veta de Ojo de tigre | Mineria | 26 | Pico | OjoTigreBruto | 1 | — |
| VetaOnix | Veta de Ónix | Mineria | 21 | Pico | OnixBruto | 1 | — |
| VetaOpalo | Veta de Ópalo | Mineria | 47 | Pico | OpaloBruto | 1 | — |
| VetaPeridoto | Veta de Peridoto | Mineria | 41 | Pico | PeridotoBruto | 1 | — |
| VetaPerla | Veta de Perla | Mineria | 43 | Pico | PerlaBruto | 1 | — |
| VetaPiedraLuna | Veta de Piedra luna | Mineria | 36 | Pico | PiedraLunaBruto | 1 | — |
| VetaPiedraPomez | Veta de Piedra pómez | Mineria | 1 | Pico | PiedraPomezBruto | 1 | — |
| VetaPiedraSol | Veta de Piedra sol | Mineria | 31 | Pico | PiedraSolBruto | 1 | — |
| VetaPirita | Veta de Pirita | Mineria | 11 | Pico | PiritaBruto | 1 | — |
| VetaPizarra | Veta de Pizarra | Mineria | 4 | Pico | PizarraBruto | 1 | — |
| VetaPlata | Veta de Plata | Mineria | 3 | Pico | MineralPlata | 1 | — |
| VetaRodocrosita | Veta de Rodocrosita | Mineria | 32 | Pico | RodocrositaBruto | 1 | — |
| VetaRodonita | Veta de Rodonita | Mineria | 27 | Pico | RodonitaBruto | 1 | — |
| VetaRosaDesierto | Veta de Rosa del desierto | Mineria | 12 | Pico | RosaDesiertoBruto | 1 | — |
| VetaRubi | Veta de Rubí | Mineria | 50 | Pico | RubiBruto | 1 | — |
| VetaSardonice | Veta de Sardónice | Mineria | 23 | Pico | SardoniceBruto | 1 | — |
| VetaSelenita | Veta de Selenita | Mineria | 12 | Pico | SelenitaBruto | 1 | — |
| VetaSerpentina | Veta de Serpentina | Mineria | 7 | Pico | SerpentinaBruto | 1 | — |
| VetaShungita | Veta de Shungita | Mineria | 19 | Pico | ShungitaBruto | 1 | — |
| VetaSodalita | Veta de Sodalita | Mineria | 20 | Pico | SodalitaBruto | 1 | — |
| VetaSugilita | Veta de Sugilita | Mineria | 39 | Pico | SugilitaBruto | 1 | — |
| VetaTanzanita | Veta de Tanzanita | Mineria | 46 | Pico | TanzanitaBruto | 1 | — |
| VetaTectita | Veta de Tectita | Mineria | 28 | Pico | TectitaBruto | 1 | — |
| VetaTopacio | Veta de Topacio | Mineria | 42 | Pico | TopacioBruto | 1 | — |
| VetaTravertino | Veta de Travertino | Mineria | 6 | Pico | TravertinoBruto | 1 | — |
| VetaTurmalina | Veta de Turmalina | Mineria | 44 | Pico | TurmalinaBruto | 1 | — |
| VetaTurquesa | Veta de Turquesa | Mineria | 38 | Pico | TurquesaBruto | 1 | — |
| VetaZafiro | Veta de Zafiro | Mineria | 48 | Pico | ZafiroBruto | 1 | — |

## Estaciones de crafteo

Cada estación es una `BasePart` con la etiqueta `EstacionCrafteo` y el atributo `Estacion` igual al tipo de esta tabla.

| Tipo (atributo `Estacion`) | Recetas que la usan |
|---|---|
| Fogon | 5 |
| MesaAlquimia | 15 |
| MesaJoyero | 500 |
| Telar | 6 |
| Yunque | 8 |

## Zonas

`PlaceId = 0` significa **place no creado**. Ver [registro-places.md](registro-places.md).

| ID | Nombre | PlaceId | Nivel mínimo | Territorio |
|---|---|---|---|---|
| Bosque | Bosque Susurrante | 0 | 1 | Neutral |
| CapitalAzul | Ciudadela Azur | 0 | 1 | Azul |
| CapitalRoja | Bastión Carmesí | 0 | 1 | Rojo |
| CiudadPrincipal | Ciudad Principal | 0 | 1 | Neutral |
| GuerraArquitectos | Guerra de Arquitectos | 0 | 5 | Neutral |
| ReinoFuego | Reino de Fuego | 0 | 20 | Neutral |

## Mazmorras

| ID | Nombre | PlaceId | Nivel mínimo | Salas | Jefe final | Intentos |
|---|---|---|---|---|---|---|
| CriptaDelGuardian | Cripta del Guardián | 0 | 3 | 2 | Guardián de la Cripta | 3 |

## Barrios de parcelas

Cada barrio es una grilla de parcelas que el servidor arma desde `Origen`. Las parcelas no son objetos que coloques: las dibuja `ParcelaManager`.

| ID | Nombre | Zona | Origen | Grilla | Parcelas | Lado (studs) | Calle | Precio |
|---|---|---|---|---|---|---|---|---|
| CiudadNorte | Barrio Norte | CiudadPrincipal | 220, 0, -220 | 3x4 | 12 | 48 | 12 | 12000 |
| CiudadRibera | La Ribera | CiudadPrincipal | 220, 0, 120 | 3x4 | 12 | 48 | 12 | 7000 |
| BosqueClaro | Claro del Bosque | Bosque | -180, 0, 180 | 2x3 | 6 | 64 | 16 | 4500 |

## Puntos de exploración

Las piedras llevan la etiqueta `PiedraTeleport`; los lugares de interés, `PuntoInteres`. Si no colocás la parte, el sistema crea una procedural en la posición de la config.

| Tipo | ID | Nombre | Zona | Posición | Icono |
|---|---|---|---|---|---|
| Piedra de teleport | PiedraBosque | Piedra del Claro | Pruebas | -60, 0, -90 | — |
| Piedra de teleport | PiedraMinas | Piedra de las Minas | Pruebas | 90, 0, -60 | — |
| Piedra de teleport | PiedraNpc | Piedra de los Mercaderes | Pruebas | -30, 0, 4 | — |
| Piedra de teleport | PiedraPlaza | Piedra de la Plaza | Pruebas | 14, 0, 10 | — |
| Punto de interés | CampoPractica | Campo de práctica | Pruebas | 40, 0, -30 | ⚔ |
| Punto de interés | ClaroHierbas | Claro de hierbas | Pruebas | -70, 0, -100 | 🌿 |
| Punto de interés | PlazaMercaderes | Plaza de mercaderes | Pruebas | -30, 0, 37 | ⚖ |
| Punto de interés | TorreGuerra | Arena de la Guerra | Pruebas | 120, 0, 120 | 🏰 |
| Punto de interés | VetasHierro | Vetas de hierro | Pruebas | 100, 0, -70 | ⛏ |

---

**141 entradas** en 9 categorías.
