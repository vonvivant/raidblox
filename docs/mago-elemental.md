# Mago Elemental

Duodécima clase jugable (13/12), del prompt maestro «Mago Elemental» revisado
para el repo. Es una clase **independiente** del Mago tradicional, que no
cambió. Clave: `MagoElemental`. Arquetipo: Maestro de los Ocho Elementos /
Peregrino de los Templos.

**Estado: IMPLEMENTADO y VALIDADO AUTOMÁTICAMENTE (pruebas puras, reglas
estáticas, tipos, lint). NO PROBADO EN STUDIO ni en multijugador. Los ocho
templos están BLOQUEADOS POR CONTENIDO (no hay ciudades ni places). NO-GO.**

## 1. Reglas del producto y dónde están en el código

| Regla | Dónde |
|---|---|
| 8 elementos × 10 habilidades = 80, orden fijo (índice de `UsarHabilidad`) | `Configs/MagoElementalConfig.luau` |
| Solo se lanzan las 10 del elemento consagrado; sin consagración, ninguna | `ReglasElementales.Autoriza`, llamada en `CombatManager.intentarHabilidad` antes de cobrar |
| Un casteo empezado con otro elemento no sale | `Casteo.GenElemental` + revalidación en `completarCasteo` |
| Sin Equipar/Quitar ni cupos: la barra no autoriza | `ClassConfig.HabilidadesVista`, `BarrasVisuales` (presentación) |
| El elemento cambia SOLO en un altar físico validado | `Systems/TemplosElementales.luau` (único que llama `DataManager.Consagrar`) |
| La consagración no reinicia vida, maná, recargas, ítems ni equipo | `DataManager.Consagrar` (solo escribe `MagoElemental`) y contratos estáticos |
| HUD de siempre (6 × 16), una disposición por elemento | Clave de vista `MagoElemental/<ELEMENTO>` |
| Soportes sin afinidad de clase/raza/arma/rol | `MagoElementalManager.partyEn` → `ReglasBardo.Receptores` |

`ELEMENTAL_MAGE` es solo el alias de diseño del documento anterior
(`MagoElementalConfig.AliasDiseno`): no es otra clase ni se guarda en perfiles.

## 2. Elemento activo, generación y perfil

- Perfil: campo **opcional** `MagoElemental = { Elemento, Generacion }`
  (como `SummonerSkins`: no sube `VersionEsquema`; un perfil viejo es «sin
  consagración»). Se sanea al leer (`ReglasElementales.Sanear`): un elemento
  desconocido vuelve a nil, la generación se acota a un entero ≥ 0. Nunca se
  inventa un elemento ni se regala Fuego.
- `Generacion` crece con cada consagración y nunca baja. Lo que actúa después
  de lanzar (zonas, sombras, muro, meteorito, ola) guarda la generación y se
  corta si cambió. Un daño en el tiempo ya aplicado por un hechizo completado
  termina solo, como cualquier efecto del motor (política documentada).
- El atributo del jugador `ElementoActivo` es **solo visual** (lo publica
  `TemplosElementales`; regla estática 20: el servidor no lo lee).
- El campo no se toca al cambiar de clase: vuelve a valer si el jugador vuelve
  al Mago Elemental.
- Disposición visual: `BarrasVisualesPorClase["MagoElemental/<ELEMENTO>"]`, una
  por elemento. Volver a un elemento restaura la suya; las de los otros
  quedan guardadas.

## 3. Recargas

- Cat II–IV (120/600/1200 s) son exactas (`RecargaExacta`) y pasan el umbral
  `ClassConfig.CooldownLargo` (60 s): se guardan en `CooldownsLargos` por
  SkillId y sobreviven muerte, reconexión, teleport y cambio de elemento. Al
  volver a un templo anterior, cada habilidad tiene el vencimiento que le
  quedaba (los SkillIds son únicos por elemento).
- Cat I (2,5–3 s) queda en memoria de la sesión, como en todas las clases; no
  se reinicia al consagrar. Entre sesiones o servidores NO se guarda: dura
  menos que una reconexión, así que no se agregó escritura de DataStore cada
  2–3 s (límite declarado).
- Las tarjetas repetidas comparten recarga (es por SkillId).

## 4. Templos y consagración

Los ocho registros (`ElementalTempleConfig.Templos`): `TEMPLE_FIRE`,
`TEMPLE_AIR`, `TEMPLE_EARTH`, `TEMPLE_WATER`, `TEMPLE_LIGHTNING`,
`TEMPLE_LIFE`, `TEMPLE_DEATH`, `TEMPLE_POISON`. **Todos `Enabled = false`,
`Estado = "PendingPlacement"`, sin `ZoneId` y con `PlaceId = 0`**: no hay
ciudades ni places reales para ellos (ZoneConfig tiene todos los PlaceId en 0
y `docs/registro-places.md` no tiene templos). No se inventaron ciudades,
coordenadas ni assets.

### Matriz de los ocho altares

| Templo | REGISTRADO | ALTAR_COLOCADO | PLACE_CONFIGURADO | PROBADO |
|---|---|---|---|---|
| TEMPLE_FIRE | sí | no | no | no |
| TEMPLE_AIR | sí | no | no | no |
| TEMPLE_EARTH | sí | no | no | no |
| TEMPLE_WATER | sí | no | no | no |
| TEMPLE_LIGHTNING | sí | no | no | no |
| TEMPLE_LIFE | sí | no | no | no |
| TEMPLE_DEATH | sí | no | no | no |
| TEMPLE_POISON | sí | no | no | no |

### Contrato del altar (para el diseñador)

Ver `docs/contratos-visuales.md` («Altar elemental»). Resumen: una `BasePart`
con la etiqueta `AltarElemental` y los atributos `TempleId` y `ElementId` (y
`ZoneId` opcional). En `ElementalTempleConfig`: `ZoneId` real, `PlaceId` del
place publicado y `Enabled = true`, `Estado = "Enabled"`. El servidor lo
valida al descubrirlo y otra vez en cada uso (`ValidarAltar`); si no es
legítimo, lo ignora con un aviso en la salida. El software **descubre** los
altares; no crea ni mueve nada del mapa (el ProximityPrompt se agrega en
ejecución, marcado `Temporal`).

### Altares de prueba

En la zona `Pruebas` (Studio o `ModoPruebas`) el servidor crea ocho altares
**temporales** de software en una fila desde `(60, 0, −72)` (al sur del
Banquero y el Mercader de pruebas), carpeta `AltaresElementalesPrueba`, solo
para el creador y `ConfigServidor.Probadores`. No llevan la etiqueta del mapa
y no cuentan como templos colocados.

### Flujo

`ProximityPrompt.Triggered` (servidor) → `validar`: Mago Elemental, perfil,
altar legítimo para este place, sin viaje en curso, vivo, fuera de combate,
raíz del personaje a ≤ radio + 2 studs, visión sin pared → oferta
(`ReglasElementales.Ofrecer`): token GUID de un solo uso, 20 s, ligado al
jugador, altar, elemento y generación → el cliente confirma o rechaza
(`ConsagracionResponder`) → `validar` otra vez + `Confirmar` (token, vencimiento,
generación) → **Committing sin ceder el hilo**: corta el casteo, limpia lo
del elemento anterior, `DataManager.Consagrar` (atómico contra la
generación) → atributo visual → aviso → guardado (`SaveNowAsync`) en otro
hilo, con el resultado en la salida. Estados: `Idle → Validating →
Consecrating → Committing → Completed`, o `Cancelled`/`Failed`. Una sola
consagración por jugador a la vez; doble confirmación, oferta vencida o de
otra generación no hacen nada. Sin remote para elegir un elemento.

Recuperación: si el servidor cae después del commit y antes del guardado, el
perfil en memoria se pierde con él y el jugador vuelve con el elemento
anterior (ProfileStore guarda en el autosave y al salir; no hay escritura
parcial). Si `SaveNowAsync` falla, el cambio queda en memoria y sale en el
próximo guardado.

## 5. HUD

- Las barras son las del HUD compartido (`CombatClient`): una barra principal
  de 16 y hasta 5 más (96 casillas), candado, K, `+`, arrastrar y soltar, mando
  y pociones `item:<ItemId>`. No hay otra barra.
- La vista se pide con la clave `MagoElemental/<ELEMENTO>`: el catálogo (K) y
  las barras muestran solo las diez del elemento. Inicial: 4/3/2/1 tarjetas en
  sus bloques de categoría y **seis huecos libres** (no se inventan hechizos).
- Sin consagración: barra sin habilidades (las pociones sí se pueden poner) y
  un aviso en K.
- Al consagrar se redibuja solo (aunque el candado esté cerrado: no es una
  edición del jugador). Un layout guardado con habilidades de otro elemento se
  filtra al leerlo, sin borrar lo demás.
- `MagoElementalUI`: insignia «Consagrado: X» y el panel de confirmación de la
  oferta del altar (cerrar = rechazar).

## 6. Mecánicas

`Handler = "Motor"`: las resuelve `CombatManager` con sus efectos (daño con
elemento, venenos con dosis, aturdir, silenciar, inmovilizar, ralentizar,
empujar, interrumpir, auras, curas). El resto, `MagoElementalManager`:

| Manejador | Qué hace | Límites |
|---|---|---|
| `ME_Zona` | Área que pulsa: efectos a enemigos (los más cercanos), curas/escudos a la Party dentro, arrastre, aturdir/interrumpir cada N pulsos | 3 zonas por Mago; objetivos por pulso; impactos por enemigo; generación; muere con el dueño |
| `ME_Party` | Cura, regeneración, escudo y purificación al Mago y su Party elegible | `ReglasBardo.Receptores`; nadie revive |
| `ME_Escudo` | Escudo de absorción `Base + Factor × Poder` | tope por habilidad |
| `ME_Limpiar` | Quita UN debilitamiento (`CombatManager.PurificarUno`) | no toca controles ni consumibles propios |
| `ME_Cadena` | Rayo que salta al más cercano no visitado con visión | tope de 5; caída por salto |
| `ME_Linea` | Línea perforante que frena en paredes | máx. de enemigos |
| `ME_Dash` | Desplazamiento a un lugar seguro (`Desplazamiento.LugarSeguro`) | no atraviesa paredes; inmovilizado no puede; reembolsa si no hay lugar |
| `ME_Muro` | Pared temporal con colisión (barrera del motor) | mismas reglas que el muro del Arquero; 1 por Mago; se va con la generación |
| `ME_Marca` | Críticos de fuego extra del marcador contra el marcado | tope de crítico del motor |
| `ME_Conductividad` | +% a golpes eléctricos contra los marcados | una marca por objetivo |
| `ME_Lazo` | Cura recibida ×0,6 | no se apila |
| `ME_Pacto` | Sacrifica vida (no letal) por +30 % de daño de Muerte | nunca baja del 10 % |
| `ME_Drenaje` | Daño y robo de vida sobre la vida que el objetivo **perdió** | tope por vida máxima |
| `ME_Detonar` | Consume la Toxina PROPIA y hace daño | tope 900; sin dosis no se cobra |
| `ME_Epidemia` | Contagia la Toxina saltando | sin recursión, dosis ≤ 3 |
| `ME_Debilitar` | −cadencia y −defensa a un envenenado | exige Toxina propia |
| `ME_Meteoro` | Aviso de 1,5 s, impacto revalidado y campo residual | generación, instancia, fases protegidas |
| `ME_Ola` | Ola que avanza por tramos y golpea una vez a cada enemigo | pared la corta; empuje solo NPC |
| `ME_Sombras` | 5 sombras temporales (no Combatientes) que atacan al más cercano | 15 s; no son invocaciones del Summoner |

Resistencias: un solo lugar en el motor (`Resistencia<Elemento>` del modelo,
`EfectosCombate.FactorElemental`). Se agregaron `Aire`, `Tierra`, `Agua`,
`Vida` y `Muerte` sin cambiar los de siempre. El daño de Tierra usa la escuela
de `Balance.EscuelaTierra` (mágica).

Visuales: procedurales y provisionales (VisualConfig por elemento y piezas
temporales del servidor en `Workspace.EfectosElementales`). **No son el arte
final** ni se inventaron AssetIds.

## 7. Matriz 80/80

«Validado automáticamente» = el catálogo (nombre, maná, categoría, recarga,
calidad, elemento del daño, parámetros del manejador) y la regla pura del
manejador tienen prueba. Que el golpe salga, pegue y se vea en un servidor de
Roblox **no está probado**.

| SkillId | Nombre | Cat | Calidad | Recarga (s) | Maná | Tipo | Objetivo | Manejador | Validado automáticamente | Estado | Studio | VFX |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `FIRE_001` | Chispa Ígnea | I | Común | 2,5 | 12 | Daño mágico | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `FIRE_002` | Ascua Persistente | I | Común | 3 | 20 | Burn | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `FIRE_003` | Abanico de Chispas | I | Inusual | 2,5 | 25 | AoE frontal | AreaEnemigos | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `FIRE_004` | Marca Incandescente | I | Inusual | 3 | 30 | Debuff ofensivo | Enemigo | `ME_Marca` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `FIRE_005` | Explosión Escarlata | II | Rara | 120 | 80 | AoE explosivo | AreaEnemigos | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `FIRE_006` | Lanza de Magma | II | Rara | 120 | 95 | Proyectil perforante | Enemigo | `ME_Linea` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `FIRE_007` | Corona de Cenizas | II | Rara | 120 | 110 | Área persistente | AreaEnemigos | `ME_Zona` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `FIRE_008` | Tormenta de Fuego | III | Épica | 600 | 190 | AoE sostenido | AreaEnemigos | `ME_Zona` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `FIRE_009` | Corazón de la Supernova | III | Épica | 600 | 230 | Burst mágico | AreaEnemigos | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `FIRE_010` | Meteorito Cataclísmico | IV | Legendaria | 1200 | 400 | Ultimate AoE | AreaEnemigos | `ME_Meteoro` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `AIR_001` | Ráfaga Cortante | I | Común | 2,5 | 12 | Proyectil mágico | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `AIR_002` | Paso del Céfiro | I | Común | 3 | 20 | Movilidad | Propio | `ME_Dash` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `AIR_003` | Empuje de Viento | I | Inusual | 2,5 | 25 | Knockback | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `AIR_004` | Silbido Mudo | I | Inusual | 3 | 30 | Interrupción | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `AIR_005` | Vendaval de Repulsión | II | Rara | 120 | 80 | Knockback AoE | AreaEnemigos | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `AIR_006` | Corriente Ascendente | II | Rara | 120 | 90 | Movilidad avanzada | Propio | `ME_Dash` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `AIR_007` | Cárcel de Vacío | II | Rara | 120 | 105 | Silence / Control | AreaEnemigos | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `AIR_008` | Cuchillas del Huracán | III | Épica | 600 | 185 | AoE mágico | AreaEnemigos | `ME_Zona` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `AIR_009` | Ojo del Ciclón | III | Épica | 600 | 220 | Zona de control | AreaEnemigos | `ME_Zona` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `AIR_010` | Tornado Incontrolable | IV | Legendaria | 1200 | 400 | Ultimate de control masivo | AreaEnemigos | `ME_Zona` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `EARTH_001` | Guijarro Teledirigido | I | Común | 2,5 | 12 | Proyectil | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `EARTH_002` | Piel de Granito | I | Común | 3 | 20 | Buff defensivo | Propio | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `EARTH_003` | Grilletes de Roca | I | Inusual | 3 | 25 | Root | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `EARTH_004` | Espina de Basalto | I | Inusual | 2,5 | 30 | Daño lineal | Enemigo | `ME_Linea` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `EARTH_005` | Muralla Tectónica | II | Rara | 120 | 80 | Estructura temporal | Propio | `ME_Muro` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `EARTH_006` | Caparazón de Obsidiana | II | Rara | 120 | 95 | Escudo | Propio | `ME_Escudo` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `EARTH_007` | Prisma Sísmico | II | Rara | 120 | 110 | Stun frontal | AreaEnemigos | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `EARTH_008` | Bastión Continental | III | Épica | 600 | 190 | Protección grupal | Propio | `ME_Party` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `EARTH_009` | Sepultura de Piedra | III | Épica | 600 | 230 | Control AoE | AreaEnemigos | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `EARTH_010` | Terremoto Tectónico | IV | Legendaria | 1200 | 400 | Ultimate de control y daño | AreaEnemigos | `ME_Zona` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `WATER_001` | Chorro Presurizado | I | Común | 2,5 | 12 | Proyectil | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `WATER_002` | Bruma Reparadora | I | Común | 3 | 20 | Heal over Time menor | Aliado | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `WATER_003` | Corriente de Arrastre | I | Inusual | 2,5 | 25 | Slow | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `WATER_004` | Escarcha Superficial | I | Inusual | 3 | 30 | Control | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `WATER_005` | Marea Curativa | II | Rara | 120 | 80 | Heal AoE | Propio | `ME_Party` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `WATER_006` | Oleada Repulsora | II | Rara | 120 | 95 | Knockback AoE | AreaEnemigos | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `WATER_007` | Prisión de Agua | II | Rara | 120 | 110 | Root | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `WATER_008` | Lluvia Restauradora | III | Épica | 600 | 190 | Campo de soporte | AreaEnemigos | `ME_Zona` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `WATER_009` | Abismo de Corrientes | III | Épica | 600 | 230 | Control AoE | AreaEnemigos | `ME_Zona` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `WATER_010` | Tsunami Abisal | IV | Legendaria | 1200 | 400 | Ultimate AoE | AreaEnemigos | `ME_Ola` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIGHTNING_001` | Chispa Estática | I | Común | 2,5 | 12 | Daño mágico | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIGHTNING_002` | Arco Bifásico | I | Común | 3 | 20 | Chain Damage | Enemigo | `ME_Cadena` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIGHTNING_003` | Descarga Paralizante | I | Inusual | 3 | 25 | Stun | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIGHTNING_004` | Salto de Voltaje | I | Inusual | 2,5 | 30 | Movilidad | Propio | `ME_Dash` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIGHTNING_005` | Relámpago Trifurcado | II | Rara | 120 | 80 | Chain Damage | Enemigo | `ME_Cadena` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIGHTNING_006` | Jaula de Iones | II | Rara | 120 | 95 | Control | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIGHTNING_007` | Campo de Conductividad | II | Rara | 120 | 110 | Debuff de zona | AreaEnemigos | `ME_Conductividad` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIGHTNING_008` | Red de Rayos | III | Épica | 600 | 190 | Chain Damage masivo | Enemigo | `ME_Cadena` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIGHTNING_009` | Tempestad de Sobrecarga | III | Épica | 600 | 230 | AoE sostenido | AreaEnemigos | `ME_Zona` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIGHTNING_010` | Tormenta de Rayos Orbital | IV | Legendaria | 1200 | 400 | Ultimate de daño en área | AreaEnemigos | `ME_Zona` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIFE_001` | Brote de Sanación | I | Común | 2,5 | 15 | Heal individual | Aliado | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIFE_002` | Savia Regeneradora | I | Común | 3 | 20 | Heal over Time | Aliado | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIFE_003` | Escudo de Semilla | I | Inusual | 3 | 25 | Escudo | Aliado | `ME_Escudo` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIFE_004` | Luz Depuradora | I | Inusual | 2,5 | 30 | Cleanse menor | Aliado | `ME_Limpiar` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIFE_005` | Jardín de Revitalización | II | Rara | 120 | 90 | Zona de regeneración | AreaAliados | `ME_Zona` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIFE_006` | Raíz Protectora | II | Rara | 120 | 100 | Escudo grupal menor | Propio | `ME_Party` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIFE_007` | Purga de Esporas | II | Rara | 120 | 115 | Cleanse AoE | Propio | `ME_Party` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIFE_008` | Árbol de la Restauración | III | Épica | 600 | 200 | Estructura de soporte | AreaAliados | `ME_Zona` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIFE_009` | Latido Primordial | III | Épica | 600 | 240 | Heal masivo | Propio | `ME_Party` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `LIFE_010` | Resurgimiento de la Naturaleza | IV | Legendaria | 1200 | 420 | Ultimate de soporte | Propio | `ME_Party` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `DEATH_001` | Drenaje Umbrío | I | Común | 2,5 | 15 | Daño necrótico / Lifesteal | Enemigo | `ME_Drenaje` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `DEATH_002` | Sello de Decadencia | I | Común | 3 | 20 | Curse | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `DEATH_003` | Aguja Necrótica | I | Inusual | 2,5 | 25 | Proyectil | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `DEATH_004` | Susurro de la Tumba | I | Inusual | 3 | 30 | Debuff | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `DEATH_005` | Cosecha de Esencias | II | Rara | 120 | 85 | AoE / Lifesteal | AreaEnemigos | `ME_Drenaje` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `DEATH_006` | Lazo Mortuorio | II | Rara | 120 | 100 | AntiHeal | Enemigo | `ME_Lazo` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `DEATH_007` | Sudario de Ruina | II | Rara | 120 | 115 | AoE Debuff | AreaEnemigos | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `DEATH_008` | Noche Necrosante | III | Épica | 600 | 200 | DoT masivo | AreaEnemigos | `ME_Zona` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `DEATH_009` | Pacto de la Guadaña | III | Épica | 600 | 230 | Sacrificio / Burst | Propio | `ME_Pacto` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `DEATH_010` | Ejército de Sombras | IV | Legendaria | 1200 | 420 | Ultimate de invocación temporal | AreaEnemigos | `ME_Sombras` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `POISON_001` | Dardo Tóxico | I | Común | 2,5 | 12 | Poison | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `POISON_002` | Nube de Esporas | I | Común | 3 | 20 | AoE menor | AreaEnemigos | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `POISON_003` | Corrosión de Armadura | I | Inusual | 2,5 | 25 | Debuff | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `POISON_004` | Aguja Hemotóxica | I | Inusual | 3 | 30 | Poison / Stacks | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `POISON_005` | Charco Venenoso | II | Rara | 120 | 85 | Ground AoE | AreaEnemigos | `ME_Zona` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `POISON_006` | Toxina de Parálisis | II | Rara | 120 | 100 | Control | Enemigo | `Motor` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `POISON_007` | Debilitamiento Sistémico | II | Rara | 120 | 115 | Debuff | Enemigo | `ME_Debilitar` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `POISON_008` | Reacción Química | III | Épica | 600 | 200 | Detonación | Enemigo | `ME_Detonar` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `POISON_009` | Epidemia Encadenada | III | Épica | 600 | 240 | Propagación de debuffs | Enemigo | `ME_Epidemia` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |
| `POISON_010` | Plaga Pestilente Global | IV | Legendaria | 1200 | 420 | Ultimate de infección masiva | AreaEnemigos | `ME_Zona` | catálogo y regla pura | IMPLEMENTADO | NO PROBADO | placeholder |

## 8. Revisión independiente (13/12)

Una revisión de seguridad aparte (agente revisor, solo lectura) sobre el
commit `0e846c3`. Dos hallazgos altos y uno medio, corregidos:

- **Alto, punto apuntado:** las zonas, el meteorito, las sombras y la
  conductividad tomaban el punto crudo del cliente (se podía lanzar detrás de
  una pared o en otra sala). Ahora `centroDe` lo acota al alcance, a ±12 studs
  de altura y lo corta en la primera pared desde los ojos del Mago; el punto
  guardado al empezar un casteo vence con ese casteo.
- **Alto, clase sin salida:** sin templos habilitados, un jugador nuevo podía
  elegir la clase y quedarse sin poder lanzar nada ni cambiar de clase. Ahora
  `ElegirClase` la rechaza si ningún templo está habilitado
  (`ElementalTempleConfig.AlgunoHabilitado`), salvo a los probadores en
  pruebas (que tienen los altares temporales).
- **Medio, aliado de otra instancia:** las curas y escudos a un aliado del
  Mago Elemental no se aplican a alguien de otra instancia (vuelven sobre el
  propio Mago). Las demás clases no cambiaron.
- Bajos: el prompt de un altar se borra si le sacan la etiqueta; la visión al
  altar no la tapan el modelo del altar ni otros personajes; estado de ofertas
  limpiado en todos los rechazos.
- Decisión documentada: Marca, Conductividad y Lazo ya aplicados siguen hasta
  vencer después de consagrarse (no son daño nuevo del elemento anterior); la
  Conductividad potencia golpes eléctricos de cualquiera contra el marcado,
  como toda vulnerabilidad.
- Descartado tras revisar: el contagio conserva el nombre de la Toxina (el
  motor lo toma del efecto, no de la habilidad).

## 9. Pruebas

- `tests/mago-elemental-catalogo.spec.luau`: el catálogo contra el contrato
  del diseñador.
- `tests/mago-elemental-reglas.spec.luau`: autorización 8 × 80, saneo,
  generación, cadenas, contagio, detonación, robo de vida, sacrificio,
  escudos, pulsos, arrastre.
- `tests/mago-elemental-templos.spec.luau`, `tests/mago-elemental-consagracion.spec.luau`,
  `tests/mago-elemental-hud.spec.luau`.
- Regla estática 20 y contratos (`tests/estaticas.py`): autorización antes de
  cobrar, generación al terminar el casteo, consagración atómica que no toca
  recargas/maná/vida/ítems, validación del altar y del token.
- Mutaciones verificadas (todas detectadas): sin filtro de elemento (regla y
  motor), recarga de 1200 a 0, sin recarga exacta, consagrar borrando
  `CooldownsLargos`, altar con otro elemento o deshabilitado aceptado,
  servidor sin validar el altar, generación ignorada (regla y casteo), token
  ajeno, doble confirmación, manejador sin registrar, punto apuntado sin
  cortar en la pared y clase elegible sin templos.

## 10. Guion de Studio (NO ejecutado)

Pruebas que solo valen hechas en Roblox Studio; hasta entonces, todo lo de
abajo es **PENDIENTE**.

1. Arranque: `[Autodiagnostico] Todo enganchado`; ningún `[Templos] altar
   ignorado` inesperado; en Pruebas aparecen 8 altares en la fila de (60, −72).
2. Como no probador y sin templos habilitados: el selector rechaza la clase
   con «todavía no está disponible». Como probador: elegir Mago Elemental: barra vacía, K con el aviso de sin consagración;
   cualquier habilidad por id/teclas/mando → «Todavía no te consagraste…».
3. Altar de Fuego: prompt → panel → Consagrarme. Insignia «Consagrado: Fuego»,
   barra 4/3/2/1 con 6 huecos, K con las 10 de Fuego.
4. Fuera del radio, detrás de una pared, en combate, muerto, sin ser
   probador: el altar rechaza con su motivo.
5. Panel abierto 20 s: vence; cerrar con X = rechazar; doble clic en
   Consagrarme: un solo cambio.
6. Dos clientes a la vez en el mismo altar; uno se desconecta con el panel
   abierto; teleport con el panel abierto.
7. Castear `FIRE_008` y consagrarse a Aire durante el casteo: no sale.
8. `FIRE_010` en recarga → Aire → Fuego: misma recarga restante. Repetir con
   muerte y reconexión.
9. Cada una de las 80 contra un blanco elegible y uno inmune (jefe), con
   la salida del servidor: daño, duración, objetivos, limpieza y visual.
10. Zonas, sombras, muro: se van al consagrar, morir, salir o cambiar de clase.
11. Soporte: solo, con Party de 2/3 jugadores de clases distintas: curas y
    escudos a todos los de la Party elegibles; nadie fuera de la Party ni de
    otra instancia.
12. Candado cerrado/abierto, K, `+`, primer hueco, arrastrar, 96 casillas,
    tarjetas repetidas, pociones; UI escalada; táctil; mando.
13. Regresión: Bardo sin afinidades, Summoner, Arquero, Asesino, Guerrero y
    Mago tradicional sin cambios.
14. Presupuesto: varios Magos con zonas, rayos y sombras a la vez; medir.

## 11. Pendientes y bloqueos

| Pendiente | Estado | Motivo |
|---|---|---|
| Colocar los 8 altares en ciudades reales | BLOQUEADO POR CONTENIDO | no hay ciudades ni places para templos |
| Probar las 80 en Studio | NO PROBADO | requiere Roblox Studio |
| Multijugador y latencia | NO PROBADO | requiere varios clientes |
| VFX finales | placeholder | sin assets ni animaciones propias |
| Escarcha Superficial: deslizamiento | no simulado | falta física de superficies (solo ralentiza) |
| Arrastre y empuje de jugadores | no se aplica | por diseño del motor solo NPC; los jugadores solo se ralentizan |
| Cat I entre sesiones | no persiste | dura menos que una reconexión (ver §3) |
| Balance | provisional | daños, radios y duraciones no fijados por el catálogo |
