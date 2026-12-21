# Summoner (Invocador / Nexo de Entidades)

> **Estado: hitos A a K hechos (12/12).** Las 30 habilidades están
> **implementadas sin verificar** (matriz de la sección 6). La clase está
> **congelada funcionalmente** y sigue **NO-GO para producción** hasta correr
> el guion de Studio de la sección 10 (sin ejecutar) y probarla en
> multijugador. Las secciones 1 a 5 son la auditoría y el diseño del hito A, y
> se conservan como estaban.

Origen: pedido del dueño del 12/12/2026, que contiene la orden de integración
(Parte I) y el documento maestro del Summoner (Parte II). Este documento
registra lo que hay en el repositorio, cómo encaja el Summoner en el motor
existente y qué se decidió en cada punto que el maestro deja abierto.

## 1. Punto de partida verificado

| | |
| --- | --- |
| Rama | `fase-4-economia` |
| HEAD al empezar | `a79e814603c7e483b83714a3623d3554c6e67bb4` (local igual al remoto, árbol limpio) |
| Verificación de partida | `RESULTADO: APROBADO`: 429 pruebas puras en 36 archivos, 0 fallas; 14 reglas estáticas; 0 errores de tipo; lint 0 hallazgos con la biblioteca **mínima** de selene (sin la API de Roblox: este entorno no tiene red) |
| Esquema de datos | v5 (`GameConfig.Datos.VersionEsquema`) |
| Clases | 9 en `ClassConfig.Orden`; Chatarrero, Asesino y Arquero con 4 barras y 30 habilidades |
| Arquetipos de NPC | 39 numerados (`NpcArquetiposConfig`); el 40 está libre |
| Activos de arte del Summoner | **ninguno** en el repo: sin modelos, animaciones, sonidos ni íconos |

## 2. Del maestro al motor real

El maestro habla de servicios genéricos (ClassService, DamageService,
SummonService y otros). RaidBlox no tiene esos nombres; tiene sus propios
módulos, y el Summoner se arma sobre ellos sin un segundo motor.

| Contrato del maestro | Módulo real | API confirmada | Extensión necesaria | Riesgo | Prueba | Estado |
| --- | --- | --- | --- | --- | --- | --- |
| ClassService, registro de clases | `ClassConfig`, `Shared/Types.luau` (`Clase`) | `ClassConfig.Clases`, `ClassConfig.Orden`, `DefinicionClase` | clave `Summoner` en los tres; barras derivadas (ver H10) | romper el orden o los defaults de otras clases | catálogo, orden, regresión de barras | Implementado sin verificar (hito B) |
| SkillService, catálogo | `HabilidadTipos`, `ClassConfig.Clases[x].Habilidades` | índice de catálogo en `UsarHabilidad` | campos del Summoner (dueño, arquetipo, ref) | índices inestables | catálogo de 30 | Pendiente (B) |
| SkillLoadoutService, barras | `BarrasManager`, `DataManager.Barras`, `ClassConfig.BarrasDe` | `CombatManager` rechaza lo que no está en las barras | autorizador por clase (H1) | dejar pasar habilidades de otro arquetipo | barras derivadas, rechazo | Pendiente (H) |
| SkillExecutionService | `CombatManager` (`intentarHabilidad`, `ejecutar`, `RegistrarEspecial`) | `Puede`/`Hacer` antes y después de cobrar | lanzador distinto del jugador (H2) | cobrar a la entidad y perder la recarga | ejecución por invocación | Pendiente (C/E) |
| CooldownService | `CombatManager` (`Cooldowns`, `cooldownsLargos`) + `DataManager.SetCooldownLargo` | largos ≥ `CooldownLargo` (60 s) se guardan | titular de la recarga = dueño (H2) | reiniciar al reemplazar | continuidad entre reemplazos | Pendiente (G) |
| ResourceService | `CombatManager` (`Mana`, `costoDe`, `Reembolsar`) | maná del combatiente que lanza | maná propio de la entidad | doble débito | costos y reembolsos | Pendiente (C) |
| DamageService, curas, escudos | `CombatManager` (`aplicarDanio`, `curar`, efecto `Escudo`) | señales `DanioAplicado`, `CuraAplicada`, `Murio` | ninguna para el daño en sí | — | daño y cura de invocación | Pendiente (C) |
| BuffService, DebuffService, StatusEffectService | efectos `Aura` (porcentaje sobre `Ataque`/`Poder`/`Defensa`), `QuitarAuras`, `Ralentizar`, `Silenciar`, `Inmovilizar`, `DanioTiempo` | `QuitarAuras(c, fuente)` quita por fuente | tope de reducción de defensa; velocidad de ataque y de casteo (H8) | debuffs que se apilan sin techo | apilado y tope | Pendiente (E/F) |
| BleedService | `DanioTiempo` con `Veneno`/`Dosis` (Asesino) | dosis máximas por nombre | ninguna: el sangrado es un `DanioTiempo` con nombre y dosis | acumulación infinita | tope de dosis | Pendiente (E) |
| CrowdControlService | `CombatManager.Aturdir`, `Inmovilizar`, `Silenciar`, `EfectosCombate.InmunePorRango` | jefes inmunes a inmovilizar y empujar | derribo como aturdir corto | — | CC contra jefes | Pendiente (E/F) |
| PartyService | `GrupoManager` | `MismoGrupo`, `MiembrosDe`, `GrupoDe` | ninguna | aplicar a todo el servidor | solo grupo y radio | Pendiente (F) |
| ThreatService, EnemyAIService | `EnemyManager` (`Amenaza`, `Aportes`, `Recompensar`) | atribuye solo si `fuente.Player` existe | atribución por dueño (H4) | recompensas dobles o ninguna | atribución | Pendiente (C) |
| ProjectileService, AreaEffectService | `ProyectilesManager`, `ZonasCombate` | presupuestos por jugador y servidor | dueño de la flecha = invocación, presupuesto del dueño | — | proyectiles de la entidad | Pendiente (E) |
| NPCService, Grand Master | `NpcManager`, `NpcArquetiposConfig` | `RegistrarAccion`, `Cerca(player, npcId, arquetipo)` | arquetipo 40 | permiso por cercanía a cualquier NPC | cercanía estricta | Pendiente (I) |
| Modelos | `ValidadorModelo`, `NpcFactory` | validación de modelos de ServerStorage | rig procedural de prueba | clonar modelos con scripts | validación | Pendiente (C/I) |
| PersistenceService | `DataManager` (ProfileStore, `PLANTILLA`, `MIGRACIONES`, `AntesDeLiberar`) | campos opcionales sin subir versión (como `Talentos`, `Pvp`) | campo opcional `Summoner` | escribir sobre un perfil sin cargar | carga y migración | Pendiente (I) |
| Remotes | `NetworkBridge` | `UsarHabilidad` (índice), `AccionClase` (acción + dato) | uno de estado de la invocación (servidor → cliente) | inundar al cliente | validación de payloads | Pendiente (C/H) |
| Mando | `ModificadorGamepad`, `ControlesGamepad`, `CombatClient` | R1 modificador (regla 14) | selector y órdenes por navegación de interfaz | pisar combinaciones | regla 14 | Pendiente (H) |
| Mascotas | `MascotaManager` | mascotas recolectoras, sin combate | ninguna: quedan aparte | que reciban crédito | sin crédito | — |
| SummonService genérico | **no existe** | — | gestor de invocaciones propio sobre `CombatManager` | — | ciclo de vida | Pendiente (C) |

## 3. Hallazgos que condicionan el diseño

**H1. Las barras se validan por clase en `CombatManager`.** `intentarHabilidad`
rechaza lo que no está en `DataManager.Barras(datos)` si la clase tiene
`Barras`. El Summoner no usa barras guardadas: las deriva de la invocación
activa. Se agrega un **autorizador por clase** registrable en `CombatManager`.
Las demás clases siguen con la regla de siempre; el Summoner autoriza:
- las cuatro invocaciones (ruta del selector);
- Transferencia Vital y Sobrecarga del Nexo;
- las seis del arquetipo **activo**, solo con una invocación viva.

**H2. `ejecutar` cobra en el combatiente que lanza.** Maná y recarga van a
`c`, y la recarga larga se guarda para `c.Player`. Una habilidad de invocación
la lanza la entidad (la fuente del daño es ella), pero la recarga es **del
dueño y del SkillId**. Se agrega un «titular de recarga»: la invocación
devuelve a su dueño. El maná sí sale de la entidad. Así, reemplazar la
invocación no reinicia nada.

**H3. PvP resuelto con `c.Player`.** `puedeAtacar`, `sonRivales` y
`enemigosEnRadio` comparan jugadores con `c.Player`. Una invocación es del
bando `Jugadores` y no tiene `Player`: hoy no podría pegarle a nadie en PvP
autorizado, y cualquier regla que mire solo el bando le daría vía libre. Se
agrega `jugadorDe(c)`: el `Player` propio o, en una invocación ofensiva
registrada, el de su dueño. Los señuelos y las mascotas no entran.

**H4. Atribución en `EnemyManager`.** Aportes y amenaza se cuentan solo si
`fuente.Player` existe. Con una invocación:
- la **amenaza** va a la entidad (es la que tanquea y la que los NPC atacan);
- los **aportes** van al `UserId` del dueño, con el mismo piso de
  `EnemigosConfig.AporteMinimo` y una sola vez por dueño.

`Recompensar` no cambia. Al retirar la entidad se borran sus claves de
amenaza: es la señal `Murio`, que ya lo hace.

**H5. Instancias.** `CombatManager.MismaInstancia` ya resuelve con `Duenio`.
La invocación usa `Duenio` como el señuelo, pero con su propia marca
(`EsInvocacion`): no es un señuelo.

**H6. Rango.** `jerarquiaDe` da «Comun» a quien no tiene atributo `Rango`; la
invocación queda Común (sin inmunidades de jefe).

**H7. Estadísticas.** El motor tiene `Ataque`, `Poder`, `Defensa`, `Critico`,
`VidaMax`, `ManaMax` y `RegenMana`; no distingue defensa física de mágica.
Ningún poder del maestro trata distinto P.Def y M.Def: Égida (+20 %),
Fragilidad (−20 %) y Dominio del Abismo (−70 %) mueven las dos por igual.
Por eso P.Atk se mapea a `Ataque`, M.Atk a `Poder`, y P.Def y M.Def a
`Defensa`. No se agregan defensas separadas mientras nada las necesite.

**H8. Velocidades.** Movimiento: `AplicarFactorVelocidad`. Velocidad de
ataque: `AceleracionAtaque` (factor sobre recargas de ataque y bloqueo
global, con piso en `GCDMinimo`). La **velocidad de casteo** (+35 % del
Cántico) no existe: es una extensión pequeña del motor (factor sobre
`TiempoCasteo`, con regresión para las demás clases). La **reducción** de
velocidad de ataque (Miasma, −30 %) se implementa como un factor de
aceleración menor que 1, con su propio tope.

**H9. El clic con mira.** `CombatClient` manda `usarHabilidad(1)` con el clic
izquierdo en modo mira. Para el Summoner el índice 1 es una invocación: ese
clic no puede invocar ni atacar en persona. En el Summoner el clic se
convierte en la orden «Atacar» al objetivo bajo la mira.

**H10. Barras por defecto.** Dos pruebas exigen que toda clase con `Barras`
traiga cuatro habilidades por categoría (`barras-por-clase`, `regresion-clases`).
El Summoner tiene 12 de Cat I (4 invocaciones y 8 de invocación), y su barra
I muestra 2. Se marca la clase con barras **derivadas en sesión**:
- `BarrasPorDefecto` y `BarrasDe` devuelven la lista **vacía** para ella;
- `BarrasManager` rechaza guardar barras del Summoner;
- `barras-por-clase.spec` la excluye con su motivo (`BarrasDerivadas`) y
  `summoner-catalogo.spec` cubre su regla. `regresion-clases.spec` no
  necesitó excepción: el Summoner declara 4 barras y 4 categorías.

No se toca `BarrasPorClase` de ninguna otra clase.

**H11. Talentos.** `tests/talentos.spec.luau` exige un árbol para toda clase.
El Summoner tiene su árbol de 9 sobre habilidades propias y básicos de las
entidades (hito B, `TalentosConfig`): ninguno da un ataque personal. Los
modificadores de recarga no tocan Cat II–IV (recarga exacta), como en el
Arquero.

**H12. Mascotas.** `MascotaManager` sigue igual. Una mascota no es invocación
de combate, no cuenta para el límite de una y no recibe crédito.

**H13. StreamingEnabled.** No está declarado en `default.project.json`: depende
del place. El cliente no puede suponer que el modelo de la invocación está
replicado. El estado (vida, maná, arquetipo, generación) le llega por evento,
y la interfaz no lee el modelo.

## 4. Diseño

### 4.1 Identidad

- Clase persistida: **`Summoner`**, como `Tanque` o `Arquero`. `SUMMONER` es solo
  el alias del maestro; no se guarda ni existe una segunda clase.
- Sin ataques personales. El catálogo del jugador tiene seis habilidades y
  ninguna hace daño. El clic con mira da una orden (H9).
- Arquetipos: `PHYSICAL`, `MAGICAL`, `BUFFER`, `DEBUFFER` (identificadores
  estables del maestro).

### 4.2 Catálogo: 30 habilidades, índices estables

Las 30 viven en una configuración propia (como `ArqueroConfig`):
- **SkillId del maestro** en el campo `Ref` (`SUMMONER_001`…`SUMMON_DEBUFFER_006`);
- id interno PascalCase en `Id`, como las demás clases.

El orden del catálogo es fijo (1–6 personales, 7–12 Físico, 13–18 Mágico,
19–24 Buffer, 25–30 Debuffer), así que el índice de `UsarHabilidad` nunca
cambia de significado. Un paquete viejo con el índice de una habilidad de
otro arquetipo se rechaza: no pertenece al activo.

### 4.3 Barras y selector

| Lugar | Contenido |
| --- | --- |
| Selector (fuera de las barras) | las 4 invocaciones, Cat I, 3 s |
| Barra I | 2 Cat I del arquetipo activo + 2 vacías |
| Barra II | 2 Cat II del arquetipo + Transferencia Vital + 1 vacía |
| Barra III | 1 Cat III del arquetipo + 3 vacías |
| Barra IV | 1 Cat IV del arquetipo + Sobrecarga del Nexo + 2 vacías |

Son 8 habilidades en barras y 4 en el selector. Las órdenes van aparte y no
son habilidades.

- **Sin invocación activa**, las barras muestran solo Transferencia y
  Sobrecarga (deshabilitadas) y el selector.
- **Recarga compartida de reemplazo:** las cuatro invocaciones conservan su
  recarga propia de 3 s, y además invocar cualquiera bloquea las otras tres
  esos 3 s. Sin esto, alternar arquetipos burlaría la recarga.

### 4.4 Ciclo de vida

Un coordinador por jugador con estados `None`, `Summoning`, `Active`,
`Replacing`, `Dismissing`, `Dead` y `Destroyed`, y una **generación**
monótona. La lógica de transiciones es un módulo puro con pruebas.

1. **Prevalidación, sin cobrar:**
   - clase;
   - plantilla válida;
   - maná y recargas;
   - lugar seguro (`Desplazamiento.LugarSeguro`);
   - que no haya otra operación en curso.
2. **Reserva:** generación nueva y estado `Summoning`/`Replacing`. Una segunda
   invocación en el mismo instante encuentra la reserva y se rechaza (política
   determinista: gana la primera).
3. **Retiro de la anterior:**
   - IA cancelada y órdenes y objetivo borrados;
   - auras dependientes quitadas (`QuitarAuras` por fuente);
   - escudos dependientes quitados;
   - `Murio` sin asesino (limpia amenaza);
   - modelo destruido.
4. **Creación:**
   - rig de combate clonado;
   - estadísticas del arquetipo;
   - registro en `CombatManager` como invocación del dueño;
   - IA atada a la generación.
5. **Falla después de cobrar:** reembolso idempotente (una vez por
   generación) y estado `None`. Nunca se revive una generación invalidada.

Se retira la invocación en todos estos casos:
- reemplazo;
- orden «Retirar»;
- muerte de la entidad;
- muerte del dueño;
- desconexión (`PlayerRemoving`);
- `AntesDeLiberar`;
- cambio de clase;
- cambio de instancia o viaje;
- remoción administrativa;
- destrucción del modelo.

Los daños periódicos ya aplicados siguen su curso con su duración, pero la
entidad retirada no genera efectos nuevos.

### 4.5 Combate y atribución

`CombatManager` recibe una API dedicada para registrar una invocación. **No**
se reutilizan `RegistrarNpc` (bando enemigo) ni `RegistrarSenuelo` (sin
ataque). La invocación queda así:
- del bando del dueño, con `Duenio` y la marca de invocación;
- con las estadísticas de su arquetipo y su generación.

Lo que cambia en el motor:
- `jugadorDe(c)` resuelve el PvP (H3);
- el titular de recarga es el dueño (H2);
- `EnemyManager` toma el dueño para los aportes y deja la amenaza en la
  entidad (H4).

Las curas de la entidad también acreditan al dueño.

### 4.6 IA y órdenes

Una IA del servidor para los cuatro arquetipos.

**Estados:** Idle, Following, MovingToTarget, Attacking, Casting, Defending,
Returning, CrowdControlled, Dead y Despawning.

**Órdenes** (no son habilidades): Seguir, Atacar, Defender al dueño, Defender
aliado, Mantener posición, Pasivo, Volver y Retirar.

**Movimiento:**
- `Humanoid:MoveTo` con recálculo por intervalo y `PathfindingService` solo
  cuando el camino directo está bloqueado, con reintentos limitados y
  detección de atasco;
- distancias configurables: seguir a 8, enganchar hasta 60 y correa de 90
  studs;
- recuperación a un lugar seguro cerca del dueño solo en la misma instancia.

**Autoridad:** red del servidor (`SetNetworkOwner(nil)`), y nada del cliente
como verdad.

**Política de lanzamiento:**
- autoataque básico automático en Físico y Mágico;
- Buffer y Debuffer sin autoataque ofensivo;
- las habilidades 001–006 de cada arquetipo las lanza **el jugador** desde
  las barras, sin autolanzamiento de ultis.

### 4.7 Recursos

- Invocaciones y Sobrecarga: maná del Summoner.
- Transferencia Vital:
  - modo cura: 25 % de la vida **actual** del dueño, nunca hasta matarlo
    (con menos de 2 de vida no se puede);
  - modo sacrificio: retira la entidad una vez y devuelve una cantidad de maná
    configurable.

  Los dos modos son exclusivos por activación: el modo viaja como dato de
  `AccionClase` y la habilidad lo lee del servidor.
- Habilidades de la invocación: maná propio de la entidad, con su pool y su
  regeneración por arquetipo. Los ataques básicos no cuestan.

### 4.8 Sobrecarga del Nexo

- 20 s de escala **visual** ×2: el rig de combate y la hitbox no cambian; se
  escala solo el modelo cosmético.
- Inmunidad a control elegible: `InmuneControlHasta`, que ya existe.
- Recarga ×0,5 para las habilidades **de la invocación** que empiezan durante
  la Sobrecarga, con allowlist explícita; nada retroactivo y respetando
  `GCDMinimo`.
- No reduce su propia recarga (1200 s).
- No se apila.
- Se cancela si la entidad muere o se retira.

### 4.9 Grand Master y skins

- **NPC:** arquetipo 40 `SummonerGrandMaster`, con la interfaz y la acción de
  `NpcManager`. La cercanía se valida con `NpcManager.Cerca(player, npcId,
  "SummonerGrandMaster")`.
- **Disponibilidad:**
  - en `ModoPruebas`, un NPC procedural;
  - en el mapa real, con la etiqueta `NpcArquetipo`.
- **Skins:**
  - solo estéticas, aplicadas al modelo cosmético;
  - política **B**: se aplican en la **próxima** invocación;
  - se guarda la elegida por arquetipo y los desbloqueos, de forma
    idempotente.
- **Arte:** como no hay arte, cada arquetipo tiene **una** apariencia por
  defecto procedural y distinguible. Las doce skins de ejemplo del maestro
  quedan **registradas como bloqueadas y «arte pendiente»**: no se inventan
  AssetIds ni se dice que existan.

### 4.10 Persistencia

Campo opcional `Summoner` en los datos del jugador. Guarda:
- la skin elegida por arquetipo;
- los desbloqueos;
- una versión de sección;
- preferencias de órdenes.

No guarda modelos, posiciones, objetivos, buffs ni la Sobrecarga activa.

Sin subir `VersionEsquema` (es opcional, como `Talentos`): se reconcilia al
cargar. Las recargas largas usan `CooldownsLargos`, que ya existe, por
SkillId. Al reconectar no se reconstruye la invocación.

### 4.11 Red

- Se reutilizan `UsarHabilidad` (índice estable) y `AccionClase`, que lleva:
  - invocación por el selector;
  - órdenes;
  - modo de Transferencia;
  - skin.
- Se agrega **un** evento servidor → cliente con el estado de la invocación:
  arquetipo, generación, vida, maná, estado de IA y objetivo. Se manda solo
  al cambiar, con tope por segundo, y hay una foto inicial al entrar.
- Toda petición lleva la generación que el cliente ve; si es vieja, se
  rechaza.

### 4.12 Mando

No se toca el modificador R1 ni ninguna combinación existente:
- las barras I–IV se usan como en las demás clases;
- el selector y el panel de órdenes se navegan con la interfaz
  (`GuiService.SelectedObject`), como la mochila;
- R1 + ↓ y R1 + → siguen sin acción para el Summoner salvo que se decida
  asignarlas (en ese caso, por `ControlesGamepad` y la regla 14).

## 5. Interpretaciones y valores provisionales

| Punto | Decisión | Por qué |
| --- | --- | --- |
| Transferencia Vital, 25 % | 25 % de la vida **actual** del dueño; no se puede con menos de 2 de vida | el maestro pide esta interpretación y que no mate |
| Sacrificio | maná devuelto configurable (provisional: 30 % del maná máximo) | el maestro no fija la cantidad |
| Recargas Cat I de invocación | 2,5 s y 3 s («propuesto» en el maestro) | se respetan; provisionales |
| Costos de maná | todos provisionales, en la configuración | el maestro no los fija |
| Calidad | sin calidad aprobada; campo configurable | el maestro no la especifica |
| Sangrado | tope de 5 dosis por fuente (provisional) | «no permitir acumulaciones infinitas» |
| Tope de reducción de defensa | −80 % sumando fuentes (provisional) | «no acumular reducciones sin límite» |
| Jefes | Singularidad no atrae jefes; el empuje respeta `InmuneEmpuje`; Dominio del Abismo a jefes y Raid Bosses a la mitad (provisional) | reglas de Raid Boss del maestro |
| Sobrecarga y Cat II–IV | ×0,5 solo sobre habilidades de la invocación que empiezan durante la Sobrecarga | única excepción expresa a la recarga exacta |
| Skins | política B | recomendación del maestro |
| Velocidades de IA | seguir 8, enganchar 60, correa 90 studs | propuesta del maestro, configurables |

## 6. Matriz de las 30 habilidades

Estados posibles:
- Pendiente
- En desarrollo
- Implementado sin verificar
- Probado
- Integrado y validado
- Bloqueado

Todas empezaron **Pendiente** en el hito A; hoy las 30 están en «Implementado
sin verificar».

| # | SkillId | Nombre | Dueño | Arquetipo | Cat | Recarga | Objetivo | Efecto del maestro | Pieza del motor | Hito | Estado |
| ---: | --- | --- | --- | --- | :---: | ---: | --- | --- | --- | :---: | --- |
| 1 | SUMMONER_001 | Invocar: Entidad Física | jugador | — | I | 3 s | propio | invoca o reemplaza | gestor de invocaciones | C/G | Implementado sin verificar |
| 2 | SUMMONER_002 | Invocar: Entidad Mágica | jugador | — | I | 3 s | propio | invoca o reemplaza | gestor | C/G | Implementado sin verificar |
| 3 | SUMMONER_003 | Invocar: Entidad Buffer | jugador | — | I | 3 s | propio | invoca o reemplaza | gestor | C/G | Implementado sin verificar |
| 4 | SUMMONER_004 | Invocar: Entidad Debuffer | jugador | — | I | 3 s | propio | invoca o reemplaza | gestor | C/G | Implementado sin verificar |
| 5 | SUMMONER_005 | Transferencia Vital | jugador | — | II | 120 s | invocación | cura (25 % de la vida actual) o sacrificio (maná) | especial | G | Implementado sin verificar |
| 6 | SUMMONER_006 | Sobrecarga del Nexo | jugador | — | IV | 1200 s | invocación | 20 s: ×2 visual, inmune a control, recarga ×0,5 | especial + titular de recarga | G | Implementado sin verificar |
| 7 | SUMMON_PHYSICAL_001 | Zarpazo Brutal | invocación | PHYSICAL | I | 2,5 s | enemigo | golpe en arco frontal | `Cono` + `Danio` físico | E | Implementado sin verificar |
| 8 | SUMMON_PHYSICAL_002 | Desgarro Profundo | invocación | PHYSICAL | I | 3 s | enemigo | sangrado acumulativo | `DanioTiempo` con dosis | E | Implementado sin verificar |
| 9 | SUMMON_PHYSICAL_003 | Embestida Sísmica | invocación | PHYSICAL | II | 120 s | enemigo | carga y derribo 1,5 s | desplazamiento seguro + `Aturdir` | E | Implementado sin verificar |
| 10 | SUMMON_PHYSICAL_004 | Rugido Intimidante | invocación | PHYSICAL | II | 120 s | área enemigos | amenaza en área | `Provocar` (amenaza real) | E | Implementado sin verificar |
| 11 | SUMMON_PHYSICAL_005 | Frenesí de la Bestia | invocación | PHYSICAL | III | 600 s | propio | velocidad de ataque ×2, 10 s | `AceleracionAtaque` con piso | E | Implementado sin verificar |
| 12 | SUMMON_PHYSICAL_006 | Cataclismo Telúrico | invocación | PHYSICAL | IV | 1200 s | área enemigos | onda de daño físico masivo | área + `Danio` | E | Implementado sin verificar |
| 13 | SUMMON_MAGICAL_001 | Descarga Etérea | invocación | MAGICAL | I | 2,5 s | enemigo | proyectil rápido | golpe directo con línea de visión (sin proyectil simulado) | E | Implementado sin verificar |
| 14 | SUMMON_MAGICAL_002 | Chispa en Cadena | invocación | MAGICAL | I | 3 s | enemigo | rebota hasta 3 sin repetir | cadena propia (`SummonerHabilidades`) | E | Implementado sin verificar |
| 15 | SUMMON_MAGICAL_003 | Nova Elemental | invocación | MAGICAL | II | 120 s | área propia | explosión que repele | área + `Empujar` (respeta inmunes) | E | Implementado sin verificar |
| 16 | SUMMON_MAGICAL_004 | Lluvia Arcana | invocación | MAGICAL | II | 120 s | suelo | 5 s de pulsos | `ZonasCombate` con visión e instancia | E | Implementado sin verificar |
| 17 | SUMMON_MAGICAL_005 | Sobrecarga de Maná | invocación | MAGICAL | III | 600 s | propio | 10 s: básicos explotan en área | proc acotado, sin recursión | E | Implementado sin verificar |
| 18 | SUMMON_MAGICAL_006 | Singularidad Astral | invocación | MAGICAL | IV | 1200 s | suelo | atrae y daña | atracción segura, sin jefes | E | Implementado sin verificar |
| 19 | SUMMON_BUFFER_001 | Pulso de Vigor | invocación | BUFFER | I | 2,5 s | grupo | +15 % P.Atk y M.Atk, hasta 120 s, dependiente | `Aura` Ataque y Poder | F | Implementado sin verificar |
| 20 | SUMMON_BUFFER_002 | Aura de Égida | invocación | BUFFER | I | 3 s | grupo | +20 % P.Def y M.Def, hasta 120 s, dependiente | `Aura` Defensa | F | Implementado sin verificar |
| 21 | SUMMON_BUFFER_003 | Onda Revitalizante | invocación | BUFFER | II | 120 s | grupo, 25 studs | 20 % de vida máxima + maná | `Cura` + `Recurso` | F | Implementado sin verificar |
| 22 | SUMMON_BUFFER_004 | Velo Protector | invocación | BUFFER | II | 120 s | dueño + aliado más herido | escudos, sin duplicar | `Escudo` | F | Implementado sin verificar |
| 23 | SUMMON_BUFFER_005 | Cántico de Celeridad | invocación | BUFFER | III | 600 s | grupo | +35 % movimiento y casteo, 12 s | velocidad + casteo (extensión) | F | Implementado sin verificar |
| 24 | SUMMON_BUFFER_006 | Bendición del Nexo Eterno | invocación | BUFFER | IV | 1200 s | grupo | 15 s inmune a estados + regeneración | `InmuneControlHasta` + `CuraTiempo` | F | Implementado sin verificar |
| 25 | SUMMON_DEBUFFER_001 | Toque de Fragilidad | invocación | DEBUFFER | I | 2,5 s | enemigo | −20 % P.Def y M.Def, 8 s | `Aura` Defensa negativa con tope | F | Implementado sin verificar |
| 26 | SUMMON_DEBUFFER_002 | Miasma Ralentizador | invocación | DEBUFFER | I | 3 s | enemigo | −30 % movimiento y ataque, 5 s | `Ralentizar` + `RalentizarAtaques` | F | Implementado sin verificar |
| 27 | SUMMON_DEBUFFER_003 | Grito Silenciador | invocación | DEBUFFER | II | 120 s | área 15 studs | silencio 4 s | `Silenciar` con rendimientos | F | Implementado sin verificar |
| 28 | SUMMON_DEBUFFER_004 | Vínculo de Torpeza | invocación | DEBUFFER | II | 120 s | enemigo | inmoviliza 3,5 s | `Inmovilizar` | F | Implementado sin verificar |
| 29 | SUMMON_DEBUFFER_005 | Plaga de Corrupción | invocación | DEBUFFER | III | 600 s | enemigo + cercanos | propaga debuffs transferibles | copia acotada, sin recursión | F | Implementado sin verificar |
| 30 | SUMMON_DEBUFFER_006 | Dominio del Abismo | invocación | DEBUFFER | IV | 1200 s | zona 30 studs | −70 % defensas, 10 s | zona + `Aura` con tope | F | Implementado sin verificar |

### 6.1 Estado contra el servidor

Esta tabla la compara la regla estática 11 con `SummonerConfig.Pendientes`:
una habilidad que el servidor deja usar no puede figurar «Pendiente», y una
pendiente no puede figurar como disponible.

<!-- estado-summoner:inicio -->
| N.º | Id | Estado | Detalle |
| ---: | --- | --- | --- |
| 1 | `InvocarFisica` | Implementado sin verificar | SUMMONER_001, hito C |
| 2 | `InvocarMagica` | Implementado sin verificar | SUMMONER_002, hito C |
| 3 | `InvocarBuffer` | Implementado sin verificar | SUMMONER_003, hito C |
| 4 | `InvocarDebuffer` | Implementado sin verificar | SUMMONER_004, hito C |
| 5 | `TransferenciaVital` | Implementado sin verificar | SUMMONER_005, hito G |
| 6 | `SobrecargaNexo` | Implementado sin verificar | SUMMONER_006, hito G |
| 7 | `ZarpazoBrutal` | Implementado sin verificar | SUMMON_PHYSICAL_001, hito E |
| 8 | `DesgarroProfundo` | Implementado sin verificar | SUMMON_PHYSICAL_002, hito E |
| 9 | `EmbestidaSismica` | Implementado sin verificar | SUMMON_PHYSICAL_003, hito E |
| 10 | `RugidoIntimidante` | Implementado sin verificar | SUMMON_PHYSICAL_004, hito E |
| 11 | `FrenesiBestia` | Implementado sin verificar | SUMMON_PHYSICAL_005, hito E |
| 12 | `CataclismoTelurico` | Implementado sin verificar | SUMMON_PHYSICAL_006, hito E |
| 13 | `DescargaEterea` | Implementado sin verificar | SUMMON_MAGICAL_001, hito E |
| 14 | `ChispaCadena` | Implementado sin verificar | SUMMON_MAGICAL_002, hito E |
| 15 | `NovaElemental` | Implementado sin verificar | SUMMON_MAGICAL_003, hito E |
| 16 | `LluviaArcana` | Implementado sin verificar | SUMMON_MAGICAL_004, hito E |
| 17 | `SobrecargaMana` | Implementado sin verificar | SUMMON_MAGICAL_005, hito E |
| 18 | `SingularidadAstral` | Implementado sin verificar | SUMMON_MAGICAL_006, hito E |
| 19 | `PulsoVigor` | Implementado sin verificar | SUMMON_BUFFER_001, hito F |
| 20 | `AuraEgida` | Implementado sin verificar | SUMMON_BUFFER_002, hito F |
| 21 | `OndaRevitalizante` | Implementado sin verificar | SUMMON_BUFFER_003, hito F |
| 22 | `VeloProtector` | Implementado sin verificar | SUMMON_BUFFER_004, hito F |
| 23 | `CanticoCeleridad` | Implementado sin verificar | SUMMON_BUFFER_005, hito F |
| 24 | `BendicionNexo` | Implementado sin verificar | SUMMON_BUFFER_006, hito F |
| 25 | `ToqueFragilidad` | Implementado sin verificar | SUMMON_DEBUFFER_001, hito F |
| 26 | `MiasmaRalentizador` | Implementado sin verificar | SUMMON_DEBUFFER_002, hito F |
| 27 | `GritoSilenciador` | Implementado sin verificar | SUMMON_DEBUFFER_003, hito F |
| 28 | `VinculoTorpeza` | Implementado sin verificar | SUMMON_DEBUFFER_004, hito F |
| 29 | `PlagaCorrupcion` | Implementado sin verificar | SUMMON_DEBUFFER_005, hito F |
| 30 | `DominioAbismo` | Implementado sin verificar | SUMMON_DEBUFFER_006, hito F |
<!-- estado-summoner:fin -->

## 7. Otras matrices

### Arquetipos

| Arquetipo | Rol | IA | Autoataque | Apariencia por defecto | Estado |
| --- | --- | --- | --- | --- | --- |
| PHYSICAL | cuerpo a cuerpo, tanque secundario | protege al dueño, amenaza alta | sí, cuerpo a cuerpo | procedural (pendiente de arte) | Implementado sin verificar |
| MAGICAL | daño mágico a distancia | mantiene distancia | sí, a distancia | procedural | Implementado sin verificar |
| BUFFER | apoyo del grupo | solo aliados del grupo | no | procedural | Implementado sin verificar |
| DEBUFFER | control y maldiciones | solo enemigos elegibles | no | procedural | Implementado sin verificar |

### Órdenes

| Orden | Efecto | Validación | Estado |
| --- | --- | --- | --- |
| Seguir | vuelve a seguir al dueño | dueño, generación | Implementado sin verificar |
| Atacar | ataca al objetivo indicado | objetivo atacable, distancia, instancia, PvP | Implementado sin verificar |
| Defender al dueño | ataca a quien ataca al dueño | — | Implementado sin verificar |
| Defender aliado | ídem con un aliado del grupo | `GrupoManager.MismoGrupo` | Implementado sin verificar |
| Mantener posición | no se mueve, ataca al alcance | — | Implementado sin verificar |
| Pasivo | no ataca | — | Implementado sin verificar |
| Volver | vuelve junto al dueño | — | Implementado sin verificar |
| Retirar | retira la invocación | dueño, generación | Implementado sin verificar |

### Ciclo de vida, recargas, skins y persistencia

| Caso | Política | Estado |
| --- | --- | --- |
| Dos invocaciones a la vez | gana la primera; la segunda se rechaza sin cobrar | Implementado sin verificar |
| Paquete con generación vieja | rechazado | Parcial: lo interno (modelo, muerte, reembolso, Sobrecarga) se ata a la generación; las órdenes del cliente no la llevan y se aplican a la entidad vigente |
| Reemplazo | la anterior se retira entera antes de activar la nueva | Implementado sin verificar |
| Falla tras cobrar | reembolso una vez, estado `None` | Implementado sin verificar |
| Muerte, desconexión, clase, instancia | retiro completo | Implementado sin verificar (instancia desde el hito K.1) |
| Recarga al reemplazar, cambiar skin, morir, reconectar | se conserva (dueño + SkillId) | Implementado sin verificar |
| Skin elegida | se aplica en la próxima invocación (B) | Implementado sin verificar |
| Skin bloqueada o de otro arquetipo | rechazada | Implementado sin verificar |
| Reconexión | sin invocación; skins y recargas intactas | Implementado sin verificar |

## 8. Hitos

**Hito B (12/12).** Lo que quedó escrito:

- `SummonerConfig`: las 30 en orden fijo con `Ref` = SkillId del maestro,
  los cuatro arquetipos (perfil, IA, skin por defecto, sus 6), `Balance`
  (valores del maestro y provisionales marcados), 16 skins (4 procedurales
  por defecto; los 12 ejemplos del maestro registrados, deshabilitados y con
  `ArtePendiente`, sin plantilla ni AssetId) y `Pendientes`.
- `HabilidadTipos`: campos `Dueno`, `Arquetipo`, `Invoca`, `Selector`.
- `Types.Clase` y `ClassConfig` (`Clases`, `Orden`) con `BarrasDerivadas` y
  `SinAtaquePersonal`; `BarrasPorDefecto`/`BarrasDe` devuelven `{}` para
  ella y `BarrasManager.Alternar` rechaza editar.
- `TalentosConfig`: árbol de 9.
- Pruebas: `summoner-catalogo.spec` (10 pruebas) y la regla estática 11
  ampliada a la tabla de §6.1.

**Hito C (12/12).**

- Motor (`CombatManager`): campo `EsInvocacion`; `RegistrarInvocacion` y
  `QuitarInvocacion` (API propia); `jugadorDe` (el dueño responde por la
  invocación en PvP, talentos y recompensas) y `titularRecarga` (la recarga
  es del dueño y del SkillId: sobrevive a reemplazo, muerte, skin y
  reconexión porque las largas se persisten como siempre). Nadie ataca a su
  propia invocación ni ella a su dueño. Las del selector (`Selector`) no
  pasan por las barras; las de la entidad (`Dueno = "Invocacion"`) las lanza
  la entidad activa de ese arquetipo (gancho `SetLanzadorInvocacion`).
  Ganchos `SetBarrasDe` y `SetLanzadorInvocacion` para los hitos siguientes.
- Atribución: `EnemyManager` deja la amenaza sobre la invocación y acredita
  el aporte al dueño (`CombatManager.JugadorDe`); el crédito de PvP de
  `ProgresionSocialManager` también va al dueño.
- `CicloInvocacion` (puro, 11 pruebas): generaciones monótonas, una
  operación a la vez, bloqueo de reemplazo compartido (3 s), reembolso una
  vez por generación, lo tardío se descarta, `Destroyed` es final. Decisión:
  en un reemplazo la saliente se destruye **al iniciar** (nunca hay dos); si
  la nueva no puede aparecer, el jugador queda sin entidad y se le devuelve
  lo cobrado.
- `SummonerManager`: especial `Invocar` (rechaza antes de cobrar con el
  motivo), rig procedural de bloques con el color del arquetipo (sin
  AssetIds; red del servidor), aparición sobre el piso al costado del dueño
  (sin piso: falla y reembolsa). Limpieza en: muerte de la entidad, muerte
  o reaparición del dueño, cambio de clase, salida del jugador y cierre.
- Contratos estáticos nuevos (5) sobre lo anterior; dos verificados por
  mutación.

Lo que falta a propósito: la entidad todavía no se mueve ni ataca (IA y
órdenes, hito D); zonas donde no se puede invocar (santuarios, eventos) no
están definidas en el repo y quedan abiertas.

**Hito D (12/12).**

- `IAInvocacion` (puro, 10 pruebas): las ocho órdenes (no son habilidades),
  su validación y la decisión de cada paso (seguir, acercarse, atacar,
  volver, soltar, reubicar por correa). Orden inicial: «Defender al dueño».
- `SummonerManager`: IA en el servidor cada 0,25 s; objetivo revalidado
  cada paso con `CombatManager.PuedeAtacarA` (vivo, atacable, PvP por el
  dueño, visible, misma instancia); «Defender» usa el último que le pegó al
  dueño, al aliado o a la entidad en los últimos 6 s; correa a 90 studs y
  atasco de 3 s → se reubica junto al dueño en la misma instancia (si no,
  se retira). Las IA y sus objetivos viven dentro de la entidad: se van con
  ella y una orden nunca toca una generación vieja.
- Órdenes por `AccionClase` (una acción por orden; espera 0,25 s); el
  objetivo llega como `Model` y el servidor lo valida (registrado, atacable,
  a ≤ 60 studs del dueño; el aliado, de su grupo).
- `CombatManager.AutoataqueInvocacion`: el ataque básico (Físico y Mágico)
  por la tubería normal de daño, con línea de visión y alcance.

Simplificaciones de este hito (resueltas en el K.1): movimiento con
`Humanoid:MoveTo` directo y reubicación por atasco. La interfaz para dar
órdenes llegó en el hito H.

**Hito E (12/12).** Las 12 del Físico y el Mágico salen de pendientes.
Zarpazo (cono), Desgarro (sangrado hasta 5 dosis), Rugido (provocar),
Cataclismo, Descarga Etérea (golpe directo con línea de visión; sin
proyectil simulado) y Nova (con empuje, que el motor no aplica a jefes ni
jugadores) usan la tubería normal. Con mecánica propia
(`SummonerHabilidades`): Embestida (carga por camino libre con
`Desplazamiento.LugarSeguro`; sin camino no se cobra), Frenesí (×2 al ataque
básico, 10 s), Chispa (3 enemigos sin repetir ni atravesar paredes),
Lluvia Arcana (zona de 5 s con tope por pulso y por enemigo), Sobrecarga de
Maná (el básico estalla 10 s, con tope y sin encadenar) y Singularidad
(daño y atracción por camino libre; jefes no se mueven; jugadores por el
anti-cheat). Todo lo de la entidad se limpia al retirarla.

**Hito F (12/12).** Las 12 del Buffer y el Debuffer salen de pendientes.

- Toque de Fragilidad, Grito Silenciador y Vínculo de Torpeza: tubería
  normal (aura negativa, silencio con rendimientos y mitad a jefes,
  inmovilizar).
- Buffer (`SummonerHabilidades`): «grupo cercano» = el dueño y su grupo de
  `GrupoManager`, en la misma instancia. Pulso de Vigor y Aura de Égida son
  auras **dependientes** (se quitan cuando la entidad se va) con fuente
  única por Summoner; Onda (20 % de vida + maná); Velo (escudo al dueño y
  al más herido, sin duplicar; también dependiente); Cántico (+35 %
  movimiento y casteo, 12 s); Bendición (inmune a control y regeneración,
  15 s; no es invulnerabilidad).
- Debuffer: Miasma suma −30 % de velocidad de ataque; Plaga copia una vez
  auras negativas y daños en el tiempo (las copias no se copian, tope de
  objetivos); Dominio es una zona de 10 s que renueva −70 % de defensa
  (la mitad a jefes).
- Cambios compartidos del motor, documentados: tope global de reducción de
  defensa (`ClassConfig.ReduccionDefensaMaxima` = 80 %),
  `AcelerarCasteo`, `RalentizarAtaques`/`FactorCadencia` (también estira la
  cadencia de los NPC en `EnemyManager`), `CopiarDebuffs` y `ReducirEscudo`.

**Hito G (12/12).** Las 30 habilidades están habilitadas en el servidor.

- Transferencia Vital: el modo viaja por `AccionClase`
  (`ModoTransferencia`, «Cura» o «Sacrificio»; por defecto «Cura») y lo
  lee el servidor. Cura: 25 % de la vida actual del dueño, nunca hasta
  morir (queda con al menos 1; con menos de 2 no se puede) y la entidad se
  cura eso, sin pasar su máximo; se rechaza si la entidad está entera.
  Sacrificio: se retira la entidad una sola vez (si ya no estaba, no hay
  maná y se devuelve lo cobrado) y el dueño recupera el 30 % de su maná
  máximo (provisional).
- Sobrecarga del Nexo: 20 s; escala ×2 solo de las piezas cosméticas (la
  raíz, que es la hitbox, no cambia); inmune a control; las habilidades de
  la entidad que **empiezan** durante ella recargan a la mitad (al cobrar,
  con piso `GCDMinimo`; nada retroactivo; su propia recarga de 1200 s no
  cambia). No se apila; se cancela si la entidad se va o muere y vence
  solo para su misma generación.
- Recargas: todas son del dueño y del SkillId (`titularRecarga`); las de
  60 s o más se persisten como en las demás clases, así que sobreviven a
  reemplazo, muerte, cambio de skin y reconexión.

**Hito H (12/12).**

- `SummonerConfig.BarrasDerivadas(arquetipo)` (pura, probada): Barra I = 2
  Cat I de la entidad; II = 2 Cat II + Transferencia; III = 1 Cat III;
  IV = 1 Cat IV + Sobrecarga; el resto vacío. Sin entidad, solo las dos
  personales. Las invocaciones nunca están en una barra.
- Servidor: el gancho `SetBarrasDe` deriva las barras del Summoner de su
  entidad activa (las guardadas no cuentan); las del selector pasan sin
  barra.
- Cliente (`CombatClient`): dibuja las barras derivadas y las rehace al
  cambiar `InvocacionArquetipo`; sin botón ni ventana de edición (K) para
  el Summoner; el clic con mira manda la orden «Atacar» a lo que está bajo
  la mira o al objetivo seleccionado, nunca `usarHabilidad(1)`.
- `SummonerUI` (nuevo): selector de las cuatro invocaciones, las ocho
  órdenes (las que piden objetivo usan el seleccionado) y el modo de la
  Transferencia.
- Mando: las barras derivadas funcionan con el esquema existente (X/Y/B/↑
  y R1 + X/Y/B/↑). **No** se agregaron botones del mando para el selector
  ni las órdenes, para no pisar combinaciones: hoy se usan con puntero o
  táctil. Queda abierto.

**Hito I (12/12).**

- NPC-040 `SummonerGrandMaster` («Gran Maestro Invocador», neutral, en la
  zona de pruebas en (−30, 0, 112), creado por código: no toca el mapa).
  Servicios: un consejo y «Apariencia de la entidad …» para cada arquetipo
  (pasa a la siguiente habilitada). NpcManager valida cercanía y facción.
  Estado «Listo» en la matriz: lo que falta es contenido (arte de las 12
  skins de ejemplo), anotado en `Requiere`.
- Skins (política B, puro y probado): `SkinValida`, `SkinDe`,
  `SiguienteSkin`. Lo guardado se valida al leer; lo inválido vuelve al
  default. Solo estética: el atributo `Skin` del modelo, sin efecto en
  estadísticas, alcance ni hitbox. Hoy hay una sola habilitada por
  arquetipo, así que el servicio contesta que no hay otra.
- Persistencia: campo opcional `SummonerSkins` en el perfil (sin
  DataStore nuevo ni migración: nil = todo por defecto). Las recargas ya se
  persistían (hito G).
- Cambios de pruebas documentados: `datos.spec` pasa de 39 a 40
  arquetipos.

Consecuencia hasta el hito H: la clase aparece en el selector, pero un
Summoner no tiene nada en las barras, y el servidor rechaza las 30 (fuera de
barra o `Deshabilitada`) antes de cobrar. Es esperado: la clase sigue
**NO-GO**.

| Hito | Contenido | Estado |
| --- | --- | --- |
| A | auditoría, diseño y matrices (este documento) | **hecho** |
| B | clase, catálogo de 30, configuración, talentos, pruebas de catálogo | **hecho** (sin verificar en Studio) |
| C | registro de invocación en el motor, ciclo de vida, atribución, PvP, rig procedural | **hecho** (sin verificar en Studio) |
| D | IA y órdenes | **hecho** (sin verificar en Studio) |
| E | 12 del Físico y del Mágico | **hecho** (sin verificar en Studio) |
| F | 12 del Buffer y del Debuffer | **hecho** (sin verificar en Studio) |
| G | 6 personales, recursos, Sobrecarga, recargas | **hecho** (sin verificar en Studio) |
| H | barras derivadas, selector, órdenes, estado, mando | **hecho** (sin verificar en Studio) |
| I | Grand Master, skins, persistencia | **hecho** (sin verificar en Studio) |
| J | auditoría, revisión independiente, guion de Studio, documentación | **hecho** (guion sin ejecutar) |

## 8.1 Hito K (12/12): cierre funcional

### K.1 Navegación

- `NavegacionInvocacion` (puro, 12 pruebas) decide cada paso: **directo**
  si dos rayos (pies y pecho, con `RespectCanCollide`) no encuentran pared
  hasta el destino; si no, **ruta** de `PathfindingService`. Una puerta
  cerrada o un límite de mazmorra con colisión bloquean; la decoración sin
  colisión, no.
- Pedidos de ruta: uno en vuelo por entidad, mínimo 1 s entre pedidos,
  backoff exponencial 1-2-4-8 s si falla, y un **presupuesto global** de 6
  por segundo (ráfaga 4) para todo el servidor. `ComputeAsync` corre en su
  propio hilo; nada por cuadro (la IA corre cada 0,25 s).
- La ruta caduca a los 6 s o si el destino se movió más de 6 studs; si la
  entidad no avanza 0,5 studs en 2 s con ruta, se cancela y cuenta como
  fallo.
- **Cancelación:** la clave `generación|orden|objetivo|instancia` cambia
  con cualquiera de esas cosas y tira la ruta; una respuesta con otro número
  de pedido, o para una entidad que ya no está, se descarta. Retirar o morir
  destruye la `Path`.
- **Recuperación** (reubicar junto al dueño) solo tras 3 fallos seguidos y
  a más de 16 studs del dueño; cerca, espera el backoff. La correa de 90
  studs sigue igual. El destino es un lugar con suelo junto al dueño.
- **Instancia:** se guarda al invocar; si el dueño cambia de instancia, la
  entidad se retira (antes `MismaInstancia` entre la entidad y su dueño era
  siempre verdadero, porque la entidad toma la instancia del dueño).
- Física: se reafirma `SetNetworkOwner(nil)` en cada paso si algo la
  cambió.
- `EnemyManager` no se tocó.

### K.4 Sincronización cosmética

- La sección «Cosmeticos» del perfil lleva `SummonerSkins`: la skin
  **efectiva** de cada arquetipo (`SummonerConfig.SkinsEfectivas`), nunca lo
  guardado crudo. Un perfil viejo (sin el campo), un tipo equivocado o una
  skin bloqueada salen como la de por defecto.
- Guardado: `DataManager.ElegirSkinSummoner` valida con
  `SummonerConfig.ResolverEleccion` (arquetipo existente, skin habilitada y
  de ese arquetipo; las de arte pendiente no) y guarda por
  `DataManager.Mutar`, que persiste en ProfileStore y avisa al cliente.
  Idempotente: el mismo pedido dos veces da lo mismo, y al guardar se limpia
  la basura que hubiera.
- Dos caminos, ambos con la clase Summoner y junto al NPC-040: el servicio
  del NPC (pasa a la siguiente) y la acción `ElegirSkin`
  (`"ARQUETIPO:SkinId"`, máx. 64 caracteres, espera 0,5 s) que valida la
  cercanía con `NpcManager.CercaDeArquetipo`.
- Política B sin cambios: se aplica en la próxima invocación. Sin AssetIds
  nuevos ni skins habilitadas sin modelo.

### K.3 Estado del Summon

- `EstadoInvocacion` (puro, 10 pruebas) define los paquetes (Foto,
  Cambio, Ciclo, Fin) con `SummonId` (`UserId-generación`), `Generacion` y
  `Secuencia`. El servidor arma los campos; el cliente solo los aplica y
  muestra. Números redondeados (un decimal no manda un paquete), efectos
  con tope de 6, un Cambio por jugador cada 0,5 s como mucho (los cambios
  se juntan); Foto, Ciclo y Fin salen siempre.
- El cliente rechaza: otra entidad, una generación anterior, una secuencia
  ya vista, un Cambio sin Foto y paquetes mal formados.
- Remote `EstadoInvocacion` solo servidor → cliente y solo al dueño.

### K.2 Mando

- `ControlesGamepad.AccionesClase.Summoner`: ranuras de tipo `Interfaz`
  («Selector», «Ordenes»). La regla estática 14 comprueba que alguna
  interfaz del cliente las atienda, y ahora distingue enlazar R1 (prohibido
  fuera de `CombatClient`) de leer su estado.
- `PanelGamepad` (puro, 11 pruebas con `ModificadorGamepad`): combinación,
  pérdida de foco, ventanas superpuestas, desconexión, cambio de clase, A una
  vez por pulsación, bordes de la grilla, stick con zona muerta.
- `InterfazModal` (cliente): con un panel abierto, `CombatClient` considera
  el mando bloqueado. El panel enlaza sus botones a prioridad alta y los
  toma todos (también X e Y) mientras está abierto; los suelta al cerrar.

### K.5 Zonas y lugar de aparición

- Auditoría: el juego marcaba el PvP por zona (`ZoneConfig.Zonas[…].PvP`) y
  por área (partes con la etiqueta `ZonaPvP`, `BandoManager`). Mazmorras, la
  Guerra y las zonas PvP no tenían ninguna regla para invocaciones.
- Mecanismo nuevo con las mismas dos formas: `ZoneConfig.Zonas[…]
  .SinInvocaciones` y la etiqueta `SinInvocaciones` (registrada en el
  auditor del Workspace; «estar dentro» con `BandoManager.DentroDeArea`, la
  misma regla que `ZonaPvP`). **Nada está marcado**, por decisión
  **aprobada** del dueño (12/12): todas las zonas actuales (mapas, ciudades,
  mazmorras, PvP) siguen sin prohibiciones. Marcar una zona o un área nueva
  necesita otra decisión del dueño.
- Con una marca: no se puede invocar (rechazo antes de cobrar) y entrar con
  la entidad activa la retira, con aviso.
- Aparición (`ReglasInvocacion`, puro, 7 pruebas): cuatro lugares
  alrededor del dueño en orden; el primero con línea libre desde el dueño
  (una pared o una puerta cerrada con colisión lo descarta), suelo debajo y
  hasta 6 studs de desnivel. Antes la entidad podía aparecer del otro lado
  de una pared a 4 studs. Si no hay ninguno, falla y se reembolsa. La
  recuperación de la navegación usa el mismo lugar.

### K.6 Auras de varios Summoners

- `AcumulacionAuras` suma las auras de porcentaje; la usa `statEfectivo`.
- Medido con la política anterior («Sumar»): un Summoner, +15 % (Pulso) y
  +20 % (Égida); cinco en un grupo, +75 % de Ataque y Poder y +100 % de
  Defensa, sin tope positivo.
- **Decisión aprobada por el dueño (12/12):** entre auras positivas
  idénticas de varios Summoners cuenta solo la más potente.
  `ClassConfig.PoliticaAurasRepetidas = "MayorPorEfecto"`.
  - **Delimitación explícita:** la regla del mayor solo alcanza a
    `SummonerConfig.AurasNoAcumulables` (Pulso de Vigor y Aura de Égida, las
    habilidades con `Especial = "AuraBuffer"`), y solo a fuentes con la
    marca de un Summoner (`Habilidad#UserId`). Las auras de las demás clases
    (Guerrero, Buffer, Chatarrero…), los consumibles y los debilitamientos
    se suman exactamente como antes; una prueba lo comprueba para cada aura
    de cada clase de `ClassConfig`.
  - Cada fuente conserva su expiración: si vence o se quita la mayor
    (muerte, desconexión, reemplazo o cambio de clase de ese Summoner quitan
    sus auras dependientes), cuenta la siguiente.
  - Auras distintas (Pulso + Grito de Guerra + Aura de Fuerza) se siguen
    sumando; el tope de −80 % de Defensa no cambió.
  - Ahora: dos o cinco Summoners dan +15 % de Ataque y Poder y +20 % de
    Defensa, como uno solo (o el mayor, si alguno tiene talentos).
  - Pruebas: 13 en `summoner-auras.spec.luau` y la regla estática 16, que
    ata el formato de la fuente (`fuenteDe` arma `Habilidad#UserId`,
    `auraBuffer` la anota para `Limpiar`, `AcumulacionAuras` reconoce el
    efecto antes de `#`); comprobada con una mutación.
  - Revisión de seguridad independiente de la política (lectura estática):
    sin defectos de seguridad ni de corrección. Tres observaciones menores
    corregidas: sin tabla nueva por llamada en el camino caliente de
    `statEfectivo`, `Total` genérico en el tipo del stat (sin `:: any`) y la
    regla 16.

### K.7 Diagnóstico y revisión independiente

- `workspace:SetAttribute("DiagnosticoSummoner", true)`: una línea cada 5 s
  en F9 → Server (el mismo `MedidorRendimiento` del Arquero) con
  invocaciones activas, pasos de IA, búsquedas de objetivo, rutas pedidas,
  fallidas y sin presupuesto, la duración máxima de una ruta,
  recuperaciones y envíos al panel. Apagado no cuenta nada. Las
  invocaciones no tienen proyectiles simulados. M2 (la búsqueda compartida
  de combatientes) no se tocó.
- Revisión de seguridad independiente (lectura estática; el revisor no pudo
  usar la terminal y leyó los archivos enteros): 3 medios, 2 bajos y 1
  latente, todos corregidos:

| # | Gravedad | Hallazgo | Corrección |
| ---: | --- | --- | --- |
| 1 | Media | Alternar órdenes cada 0,25 s forzaba un pedido de ruta por paso y agotaba el presupuesto global; dos cálculos a la vez en la misma `Path` | cambiar de clave ya no reinicia el intervalo ni los fallos; presupuesto propio por entidad (1/s, ráfaga 2) dentro del global; no se empieza otro cálculo hasta que termina el anterior (`Nav.Termino`) |
| 2 | Media | Mientras esperaba una ruta, la entidad seguía caminando hacia el último destino directo; el rig no chocaba | se frena mientras no hay camino; la raíz tiene colisión |
| 3 | Media | El camino «directo» no miraba el suelo (pozos, cornisas) | muestras de suelo cada 4 studs (máx. 12) con el desnivel máximo |
| 4 | Baja | Un campo que pasaba a vacío (objetivo muerto) quedaba en el panel | los `Cambio` llevan `Borrados` |
| 5 | Baja | Una recuperación sin lugar se reintentaba cada 0,25 s | backoff también para la recuperación (`RecuperacionFallida`) |
| 6 | Latente | Una skin con requisito se podría elegir gratis el día que se habilite | `SkinValida` exige `Desbloqueo == nil` hasta que haya una comprobación de propiedad |

Lo que el revisor no pudo confirmar sin Studio: que Roblox mande `Cancel`
a la acción de menor prioridad cuando el panel enlaza un botón que ya
estaba apretado (es lo que deja limpio el estado del modificador).

## 8.2 PvP (21/12, decisión del dueño)

**Todo lo que el Summoner y sus invocaciones le hacen a un NPC, monstruo o
RaidBoss vale contra un jugador**, con las reglas de PvP de siempre resueltas
por el dueño (bando, zona PvP o Guerra, Neutral intocable). El Summoner sigue
sin ataques personales: el daño es de sus invocaciones.

- Ya lo hacía el motor: golpe básico de la entidad, daño de las 24
  habilidades de entidad, sangrado, aturdimiento, silencio, inmovilizar,
  ralentizar, auras negativas, Plaga (copia debuffs también a jugadores) y la
  atracción de la Singularidad (desplazamiento validado con la gracia del
  anti-cheat). Un rival también le puede pegar a la invocación.
- Agregado el 21/12, solo para lo que lanza una invocación (las demás clases
  no cambian):
  - **Nova** a un jugador: no se le puede dar velocidad (su física es del
    cliente), así que se lo corre `Balance.Nova.EmpujeJugador` = 6 studs
    (provisional) por `Desplazamiento.LugarSeguro`. Sin lugar seguro no se
    mueve; respeta la inmunidad al empuje y a control.
  - **Rugido** a un jugador: mientras dure (4 s), sus habilidades a un
    enemigo van a la invocación si sigue atacable y a su alcance. Respeta la
    inmunidad a control.
- Las auras del Buffer siguen siendo solo para el grupo: nunca un rival.

**En el motor de Roblox** (`ejecutar-multi.ps1 -Solo Summoner -SinMenu`, D
Summoner Rojo, Bj rival Azul, C del grupo de D): **26 de 26**. Fuera de zona
PvP la orden Atacar y el Zarpazo no hacen nada; en zona PvP, básico, las 11
ofensivas de Físico y Mágico, las 6 del Debuffer y la provocación con
redirección pegan o se aplican a Bj; C nunca recibe daño; el Pulso de Vigor
potencia a C y no a Bj. Nova movió a Bj 6,0 studs y la Singularidad 4,9.
Pendiente con una persona: verlo con dos jugadores reales (efectos, cámara
al ser empujado, aviso de provocación).

## 9. Riesgos conocidos

- **Arte:** no hay modelos, animaciones, sonidos ni íconos. Todo será
  procedural y quedará marcado como pendiente de arte.
- **Studio y multijugador:** nada se ejecuta en Studio hasta que el dueño
  diga «retomemos la validación».
- **Cambios compartidos del motor (H1–H4, H8):** tocan la base de todas las
  clases, así que cada uno lleva regresiones para el Asesino, el Arquero y el
  Chatarrero.
- **M2 del Arquero** (búsqueda de candidatos por flecha) sigue abierto. Las
  invocaciones mágicas suman proyectiles dentro de los mismos presupuestos.
- **Pathfinding (K.1):** rutas de `PathfindingService` con agente de 2 × 5
  studs, sin saltar ni trepar. Un rig con arte de otro tamaño necesitará
  otros parámetros (`Balance.Navegacion`).
- **Mando (K.2):** el selector y las órdenes se abren con R1 + ↓ / →; nada
  de esto se probó con un mando real.
- **Zonas sin invocaciones (K.5):** decisión aprobada: ninguna zona ni área
  marcada; el mecanismo queda listo para una decisión posterior.
- **Auras de varios Summoners (K.6):** decisión aprobada: no se acumulan
  entre Summoners (cuenta la mayor), solo para Pulso de Vigor y Aura de
  Égida.
- **Skins:** decisión aprobada: las 4 procedurales habilitadas; las 12 de
  ejemplo deshabilitadas hasta tener modelos definitivos y la comprobación
  de desbloqueo; sin AssetIds; el cambio se ve en la próxima invocación.

## 10. Guion de Studio (preparado, **sin ejecutar**)

Nada de esta sección se ejecutó. Es el procedimiento para la primera pasada
en Roblox Studio, cuando el dueño diga «retomemos la validación». Cada paso
se anota con fecha, commit y quién lo corrió; solo entonces una habilidad
pasa de «Implementado sin verificar» a «Probado». Una falla se anota con el
paso, lo esperado y lo visto, y se abre un hallazgo.

### 10.0 Preparación

1. `git checkout` del commit a probar; `./tools/verificar.sh` tiene que dar
   `RESULTADO: APROBADO`. Rojo sincronizado.
2. F9 → *Server* abierto: los avisos `[Summoner]` y `[Combate]` son parte
   del resultado.
3. Multijugador: *Test → Clients and Servers* con **2 clientes** para los
   pasos **[2C]**; latencia de 250 ms para los **[L]**.
4. Dummies (NPC común, élite, jefe y Raid Boss) creados en tiempo de
   ejecución; nada se guarda en el mapa.

### 10.1 Pasos

Ciclo de vida (hito C):

1. Elegir Summoner. Barras: solo Transferencia (barra II) y Sobrecarga
   (barra IV); sin botón «⚙ Habilidades» ni ventana con K.
2. Selector «Física»: aparece una entidad marrón al costado, sobre el
   piso; cobra 20 de maná. Barras: Zarpazo y Desgarro en la I, Embestida y
   Rugido en la II, Frenesí en la III, Cataclismo en la IV.
3. Otra vez «Física»: «Esa entidad ya está invocada», sin cobrar.
4. «Mágica» antes de 3 s: «Esperá un momento…», sin cobrar. Después: la
   física desaparece antes de que aparezca la mágica; nunca hay dos.
5. Invocar al borde de un precipicio sin suelo: falla, se devuelve el maná
   y la recarga.
6. Morir con la entidad activa: la entidad desaparece. Reaparecer: sin
   entidad, barras solo con las personales.
7. Salir del juego con la entidad activa: el modelo no queda en
   `Workspace.Invocaciones` (verlo desde el otro cliente **[2C]**).
8. Cambiar de clase (probador): la entidad se va.

Órdenes e IA (hito D):

9. Con la Física y un NPC común: el NPC le pega al dueño → la entidad lo
   ataca sola («Defender» por defecto).
10. Clic con mira sobre otro enemigo: la entidad cambia de objetivo; el
    Summoner no hace ningún ataque personal ni invoca nada.
11. Botones Pasivo, Seguir, Volver: suelta el objetivo y vuelve al dueño.
    Mantener: no se mueve, ataca solo lo que tenga al alcance.
12. Alejarse a más de 90 studs: la entidad aparece junto al dueño.
13. «Def. aliado» con un compañero de grupo seleccionado **[2C]**: defiende
    a ese aliado; con alguien que no es del grupo, no pasa nada.
14. Atacar a un jugador de otro bando fuera de zona PvP **[2C]**: la orden
    se rechaza. En zona PvP: la entidad pelea y el crédito va al dueño.
15. La entidad no ataca nunca a su dueño ni a un aliado.
16. Matar un NPC solo con la entidad: la experiencia y el botín son del
    dueño (una vez).

Físico y Mágico (hito E):

17. Zarpazo: daño en cono frontal de la entidad. Desgarro: sangrado que
    llega a 5 dosis y no más.
18. Embestida con una pared en el medio: «Hay una pared…», sin cobrar.
    Sin pared: la entidad carga y el objetivo queda aturdido 1,5 s (un
    jefe, según su regla).
19. Rugido: los enemigos a 15 studs atacan a la entidad.
20. Frenesí: el ataque básico va al doble de rápido 10 s.
21. Cataclismo: daño a 20 studs, sin empujar.
22. Descarga Etérea a 40 studs con línea de visión; detrás de una pared,
    rechazada.
23. Chispa: tres enemigos distintos, nunca el mismo dos veces, nunca a
    través de una pared.
24. Nova: empuja comunes (no jefes); en zona PvP corre 6 studs a un jugador rival.
25. Lluvia Arcana: zona de 5 s; ningún enemigo recibe más de 5 golpes.
26. Sobrecarga de Maná: 10 s de básicos que estallan, con tope de 6.
27. Singularidad: atrae comunes hacia el centro sin meterlos en paredes;
    los jefes no se mueven.

Buffer y Debuffer (hito F):

28. Pulso de Vigor y Aura de Égida sobre el grupo **[2C]**: +15 % y +20 %.
    Retirar la entidad: las auras se van enseguida.
29. Un jugador del mismo bando que no es del grupo no recibe nada.
30. Onda: cura 20 % de vida y devuelve maná. Velo: escudo al dueño y al más
    herido; se va con la entidad.
31. Cántico: +35 % de movimiento y casteo 12 s (medir un casteo de otra
    clase del grupo).
32. Bendición: inmune a aturdir 15 s y regeneración; el daño sigue
    entrando.
33. Toque de Fragilidad + Dominio sobre el mismo enemigo: la defensa nunca
    baja más del 80 %. En un jefe, el Dominio baja la mitad.
34. Miasma: el NPC ataca más lento 5 s.
35. Grito: silencio 4 s (jefes, la mitad). Vínculo: inmóvil 3,5 s.
36. Plaga: los debuffs del objetivo pasan a hasta 4 cercanos una vez; una
    segunda Plaga sobre un afectado no vuelve a copiar las copias.

Personales y recargas (hito G):

37. Transferencia en modo Cura con 100 de vida: el dueño queda con 75 y la
    entidad se cura 25. Con 1 de vida: rechazada. Con la entidad entera:
    rechazada.
38. Modo Sacrificio: la entidad desaparece y el dueño recupera el 30 % de
    su maná máximo, una sola vez (doble clic rápido no da dos).
39. Sobrecarga del Nexo: la entidad se ve al doble, pero su alcance y su
    hitbox no cambian; inmune a aturdir 20 s; una Cat II lanzada durante
    ella queda con 60 s de recarga. Una segunda Sobrecarga: rechazada.
40. Recargas: usar una Cat II de la Física, reemplazar por la Mágica y
    volver: la Cat II sigue en recarga. Reconectar: sigue en recarga.

Gran Maestro y skins (hito I):

41. Gran Maestro (zona de pruebas, −30, 0, 112): «Apariencia…» contesta
    que no hay otra disponible (solo hay una habilitada por entidad).
42. Lejos del NPC, el servicio no responde.

Regresión:

43. Asesino, Arquero y Chatarrero: una habilidad de cada barra, sin cambios.
    Un NPC común ataca con su cadencia normal.
44. Mando: X/Y/B/↑ y R1 + X/Y/B/↑ con el Summoner usan las barras
    derivadas. (R1 + ↓/→ cambian en el hito K: ver 53–60.)

Navegación (hito K.1), con `workspace:SetAttribute("DiagnosticoSummoner",
true)` para leer la línea de F9 → Server:

45. Campo abierto: la entidad sigue directo; `rutas_pedidas` queda en 0.
46. Pasar una pared larga: la entidad la rodea por ruta (el panel dice
    «(ruta)»); nunca la atraviesa. `rutas_pedidas` sube, sin pasar de 6/s.
47. Puerta cerrada con colisión entre el dueño y la entidad: no la
    atraviesa; la rodea o espera. Abrir la puerta: vuelve al camino directo.
48. Encerrar a la entidad (cajas alrededor) lejos del dueño: tras 3 fallos
    seguidos se reubica junto al dueño (`recuperaciones` +1); cerca del
    dueño no se teletransporta.
49. Cambiar de objetivo o de orden en medio de una ruta: la ruta vieja se
    cancela (la entidad no sigue hacia el destino anterior).
50. Entrar a una mazmorra (otra instancia) con la entidad activa: se
    retira; no aparece dentro.
51. Dos clientes [2C] con una entidad cada uno peleando: el servidor no
    supera 6 rutas/s en total; `ruta_ms máx` anotado.
52. Mazmorra con pasillos: la entidad sigue al dueño por los pasillos sin
    quedar trabada; anotar cuántas recuperaciones hubo.

Mando del Summoner (hito K.2), con un mando real:

53. R1 + ↓: se abre el selector con foco en «Física» y la ayuda arriba; no
    se invoca nada al abrir. R1 + ↓ otra vez: se cierra.
54. Con el selector abierto: cruceta y stick mueven el foco; A invoca la
    del foco, una sola vez aunque se mantenga apretado.
55. R1 + → con el selector abierto: cambia a órdenes; A da la orden del
    foco. B cierra y vuelve al combate.
56. Con un panel abierto: X/Y/B no usan habilidades; soltar R1 no abre el
    mapa; ←/→ no toman pociones; ↓ no abre la mochila.
57. Abrir el chat o el menú de Roblox con un panel abierto: el panel se
    cierra y el mando queda normal.
58. Desconectar el mando con un panel abierto y reconectarlo: el panel está
    cerrado y X/Y/B usan habilidades.
59. Cambiar de clase (probador) con un panel abierto: se cierra y el panel
    del Summoner desaparece.
60. Asesino: R1 + ↓ sigue siendo Sigilo y R1 + → UNTRAP, sin cambios.

Panel de estado (hito K.3):

61. Invocar: el panel muestra nombre, nivel, skin, vida, maná, «Siguiendo»,
    la orden y la distancia. Recibir daño: la vida baja en menos de 1 s.
62. Reemplazar por otra: el panel pasa por «Reemplazando…» y muestra la
    nueva; nunca vuelve a aparecer la vida de la anterior.
63. Pulso de Vigor: aparece el efecto con su cuenta regresiva.
64. Retirar o morir la entidad: «Sin entidad».
65. Con latencia de 250 ms [L]: reemplazos rápidos no dejan datos de la
    anterior. [2C]: el otro cliente no recibe el estado de esta entidad.

Apariencias (hito K.4):

66. «Apariencias» lejos del Gran Maestro y elegir: «Elegí la apariencia
    junto al Gran Maestro…», sin cambios.
67. Junto al Gran Maestro: las 12 de ejemplo aparecen bloqueadas («arte
    pendiente»); la de por defecto marcada. Reconectar: la marca se
    conserva.

Zonas y aparición (hito K.5):

68. Invocar pegado a una pared, mirándola de costado: la entidad aparece
    del lado libre, nunca del otro lado de la pared.
69. Invocar en una cornisa con vacío a los lados: aparece donde hay suelo,
    o falla y devuelve el maná.
70. Marcar a mano (en Studio, sin guardar el place) una parte con la
    etiqueta `SinInvocaciones`: invocar dentro se rechaza sin cobrar;
    entrar con la entidad la retira con aviso. Borrar la parte.

Auras de varios Summoners (hito K.6), [2C] con dos Summoners Buffer:

71. Los dos usan Pulso de Vigor sobre el mismo aliado: el Ataque sube
    **+15 %**, no +30 % (política aprobada). Retirar la entidad del primero:
    sigue en +15 % (la del segundo). Retirar las dos: vuelve a 0.
72. Un Guerrero con Grito de Guerra en el mismo grupo: su bono se suma al
    Pulso como antes.

## 10.2 Decisiones del dueño al cierre del hito K (12/12)

Aprobadas; el Summoner queda **congelado funcionalmente** (solo correcciones
hasta la validación en Studio):

| Tema | Decisión | Estado en el código |
| --- | --- | --- |
| Auras idénticas de varios Summoners | no se acumulan: cuenta la más potente | `PoliticaAurasRepetidas = "MayorPorEfecto"`, delimitada a Pulso de Vigor y Aura de Égida |
| Zonas sin invocaciones | ninguna zona nueva prohibida | mecanismo `SinInvocaciones` conservado, sin marcas |
| Skins | 4 procedurales habilitadas; 12 de ejemplo deshabilitadas hasta tener modelos y desbloqueo | sin AssetIds; `SkinValida` exige habilitada y sin `Desbloqueo`; política B |

## 11. Auditoría final (hito J, 12/12)

### 11.1 Revisión de seguridad independiente

La hizo un revisor de solo lectura que no escribió el código (lectura
estática; no ejecutó nada en Studio). Encontró nueve problemas; se
corrigieron ocho en este hito:

| # | Gravedad | Hallazgo | Corrección |
| ---: | --- | --- | --- |
| 1 | Alta | Un Summoner Violeta (hoy Neutral) atacaba jugadores con su entidad sin pasar al bando contrario (y era intocable) | la regla del Violeta usa `jugadorDe` en `ejecutar` e `ImpactoBalistico`; `CombatManager.AgresionPvP` en el ataque básico y en las mecánicas propias |
| 2 | Alta | La pelea de la entidad no ponía en combate al dueño (regeneraba, viajaba, cambiaba de bando) | `marcarCombate` también marca al dueño |
| 3 | Media | El control sobre el dueño no frenaba las habilidades de la entidad | aturdido, silenciado, casteando o caído: rechazadas antes de delegar |
| 4 | Media | Las entidades no regeneraban maná | el pulso de regeneración incluye invocaciones |
| 5 | Media-baja | La Plaga copiaba −70 % a jefes, duplicaba daños en el tiempo y se quedaba con la autoría | `CopiarDebuffs` escala para jefes, no duplica y conserva la fuente original |
| 6 | Baja | Un error después de armar el rig dejaba el modelo en el mundo | el modelo se destruye fuera del `pcall` |
| 7 | Baja | Al irse la entidad, el Velo borraba un escudo mayor de otra clase | se resta solo lo que dio (`ReducirEscudo`) |
| 8 | Baja | El consejo del Gran Maestro podía fallar con el jugador caído | control de nil |
| 9 | Baja | La skin se escribe en el perfil sin notificar al cliente | corregido en el hito K.4: `DataManager.ElegirSkinSummoner` guarda por `Mutar` y la sección «Cosmeticos» lleva las skins efectivas |

Observación general (no del Summoner): la línea de visión del ataque
básico usa los obstáculos registrados del motor, igual que el resto de las
habilidades, no la geometría completa del mundo.

### 11.2 Estado

- Las 30 habilidades, las 8 órdenes, el ciclo de vida, las barras
  derivadas, el Gran Maestro y las skins: **Implementado sin verificar**.
- Pruebas automáticas: puras (catálogo, ciclo de vida, IA, barras, skins)
  y contratos estáticos sobre el servidor; nada de esto ejecuta el motor de
  Roblox.
- **NO-GO** para producción hasta correr la sección 10 en Roblox Studio y
  en multijugador, cuando el dueño diga «retomemos la validación».
