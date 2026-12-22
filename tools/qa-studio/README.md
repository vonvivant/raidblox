# QA del Paladín en Roblox Studio (sin clics)

Herramienta para ejecutar la validación del Paladín **dentro del motor de
Roblox**, no con dobles. Nada de esto entra en el juego: vive en
`tools/qa-studio/` y solo se arma en un place aparte.

## Qué hay

| Archivo | Qué es |
| --- | --- |
| `qa.project.json` | El juego entero (mismas rutas que `default.project.json`) más la suite, la marca `ServerStorage.RaidBloxQA_Auto` y una plataforma con un `SpawnLocation` neutral en el origen. |
| `qa-multi.project.json` | Igual, con la marca `RaidBloxQA_Multi` (servidor local con 5 jugadores). |
| `servidor/QAPaladin.server.luau` | Suite de un jugador. Solo corre si `StudioTestService:GetTestArgs()` trae `Suite = "Paladin"`. |
| `servidor/QAMulti.server.luau` | Suite multijugador. Solo corre con la marca `RaidBloxQA_Multi`. |
| `cliente/QAPaladinCliente.client.luau` | Cliente de QA: usa los remotes **reales** (`ElegirClase`, `EquiparItem`, `UsarHabilidad`), lee `PlayerGui.PaladinUI` y captura las notificaciones de rechazo. |
| `plugin/RaidBloxQA.lua` | Plugin local temporal: en un place con `RaidBloxQA_Auto` lanza el modo Play con `StudioTestService:ExecutePlayModeAsync`. |
| `ejecutar.ps1` | Arma el place, instala el plugin, abre Studio, espera `[QA] FIN`, junta el informe, cierra ese Studio y quita el plugin. |

## Cómo se corre

```powershell
powershell -ExecutionPolicy Bypass -File tools\qa-studio\ejecutar.ps1
```

Deja en `%USERPROFILE%\raidblox-qa\`:

- `informe-paladin-<fecha>.txt`: una línea `[QA] CASO|<id>|<estado>|<detalle>` por caso;
- `studio-<fecha>.log`: el log completo de Studio, como evidencia.

Estados: `APROBADO`, `FALLA`, `PENDIENTE` (necesita otro jugador u otro
escenario), `OBSERVADO` (dato medido sin criterio de aprobación),
`NO_APLICA`.

Multijugador (servidor local con 5 jugadores):

```powershell
powershell -ExecutionPolicy Bypass -File tools\qa-studio\ejecutar-multi.ps1
```

Abre el place en Studio y pide **un paso a mano**: Prueba > Start Test Session > Servidor y
clientes. Studio solo le pasa el place nuevo a un servidor local si en esa sesión se lanzó una
vez desde el menú; si no, reutiliza la copia de la prueba anterior (lo mostró una marca de
versión). El script cierra ese primer servidor, levanta otro con 5 jugadores con las mismas
opciones que usa Studio (`-task StartServer -localProjectFile … -numTestServerPlayersUponStartup 5`),
espera `[QA] FIN` y deja `informe-multi-<fecha>.txt`.

**Sin el paso a mano** (20/12): `-SinMenu` copia el place armado a la copia local que abre el
servidor (`%LOCALAPPDATA%\Roblox\server.rbxl`) y lo lanza directo. La línea `[QA] VERSION|multi N`
del informe confirma qué place corrió. **`-Solo Geometra`** corre solo la suite del Geómetra
(Simetría 023, Ascensión 027 e Impulso 007 en PvP; roles en `QAMulti.server.luau`):

```powershell
powershell -ExecutionPolicy Bypass -File tools\qa-studio\ejecutar-multi.ps1 -Solo Geometra -SinMenu
```

Para correr solo algunas habilidades en la suite de un jugador: atributo `Habilidades`
(`"PALADIN_015,PALADIN_024"`) en `ServerStorage.RaidBloxQA_Auto` de una copia de `qa.project.json`.

Para correr solo el bloque de **facciones** (19/12), en un par de minutos:

```powershell
powershell -ExecutionPolicy Bypass -File tools\qa-studio\ejecutar.ps1 -Solo Facciones
```

Comprueba los tres equipos (`FAC-01`), el perfil nuevo en Neutral, que la Guerra toma al jugador y que «Ignorar
Guerra» lo devuelve a su facción, el aura blanca y el equipo vistos desde el cliente, el cambio de bando por el
remote real del panel (y que «Violeta» ya no se acepta), la migración v5 → v6 ejecutada en el motor y la línea del
autodiagnóstico (`FAC-02` a `FAC-10`).

Para correr solo el bloque del **Geómetra** (20/12), en poco más de un minuto:

```powershell
powershell -ExecutionPolicy Bypass -File tools\qa-studio\ejecutar.ps1 -Solo Geometra
```

Lanza las 30 técnicas por el remote real (`UsarHabilidad`) contra un muñeco y mide el maná descontado (mínimo
frame a frame), la recarga puesta, el daño y el plano (`GEOMETER_001` … `030`); la construcción rápida por
`AccionClase` (costo exacto, solicitud repetida, cargas hostiles, sin maná: `GEO-RAP-01…04`); el panel
(`GEO-UI-01`); el arma (`GEO-ARMA-01/02`) y la limpieza al morir (`GEO-LIMP-01`). 023 y 027 solo comprueban el
rechazo sin cobro: la activación válida necesita otro jugador.

Para correr solo el bloque del **gestor de ventanas** (20/12), en menos de un minuto:

```powershell
powershell -ExecutionPolicy Bypass -File tools\qa-studio\ejecutar.ps1 -Solo Ventanas
```

Recorre las 9 ventanas clave (bordes, esquinas, las 8 redimensiones, maximizar, reabrir sin sumar conexiones,
cancelar y cerrar durante el arrastre: `VEN-REC-*`), 9 resoluciones forzadas con todas abiertas (`VEN-RES`),
persistencia con una sola escritura por arrastre y tras reiniciar el personaje (`VEN-PER-01/02`), EscalaUI
(`VEN-ESC`), foco y banda de orden (`VEN-FOCO`), contenido de Habilidades y Mochila angostas (`VEN-CONT`), modo
ajuste (`VEN-AJUSTE`) y restablecer (`VEN-REST`). Mouse, dedo y mando reales quedan `PENDIENTE`.

## Qué cubre la suite de un jugador

- **Arranque:** `CharacterAutoLoads` apagado, coordinador activo, primera aparición, catálogo 30 y reparto 8/8/8/6.
- **Clase y Escudo de Roble:** `ElegirClase` por el remote real, regalo una vez por cuenta, equipado en `ArmaSecundaria`.
- **Fe:** golpe hostil real, intervalo de 0,75 s, ventana de 4 cada 6 s, tope 5, cinco segmentos en pantalla con los mismos encendidos que el servidor, y el cliente no puede fabricar Fe.
- **Las 30 habilidades, aisladas** (cada una empieza con una muerte y una reaparición, que borran lo del Paladín):
  - B: Fe insuficiente y maná insuficiente, sin cobro ni recarga, con el motivo que ve el jugador;
  - A: activación por el remote real, cobro de maná y Fe, recarga y efecto medido con un golpe controlado de 100;
  - C: objetivo inválido (sin aliado o sin caído): rechazo con motivo y sin cobro;
  - D: repetición en recarga y cambio de clase.
- **Específicos:** topes de escudo al renovar, Corazón de Mártir con un golpe letal común, un segundo letal y `DanioInevitable`, y la Purificación con un debilitamiento real.
- **Vida:** muerte, política fuera de la Guerra (ventana de 120 s, «Reaparecer ahora» desde los 5 s), un solo personaje y muerte durante un casteo.
- **Estrés:** 50 usos seguidos y 20 cambios de clase ida y vuelta, contando los errores del servidor; la memoria se reporta solo como dato.
- **Simulador de cargas:** `Concurrentes`, `Informe` y `Diagnostico`.

## Qué cubre la suite de cinco jugadores

- Party A+C+D+E y el Chatarrero B afuera; todos Neutrales y con «Ignorar Guerra».
- Las habilidades de aliado de A sobre C: cobro, recarga, efecto, y el aliado a 200 studs se rechaza sin cobro.
- La redirección de las cinco habilidades (suma 100 y Fe del Paladín) y el Corazón de Mártir (uno y dos Paladines).
- La Guardia de los Caídos: el efecto y la ventana de 150 s. Topes de escudo con dos Paladines.
- Las resurrecciones (individual, masiva, desconexión, reserva al límite, ventana vencida, rescate en curso, muerte vieja) y el Chatarrero (compite con el Paladín y revive fuera de la Party).
- Los traslados pasan por `AntiCheat.Mover`: un `CFrame` asignado a mano lo revierte el anti-cheat.

## Límites conocidos

- La zona de pruebas mete a todos en un equipo de la Guerra, y ahí la muerte es rápida (5 s, sin resurrección). La suite activa «Ignorar Guerra» para probar la muerte común. Un probador humano tiene que hacer lo mismo (panel Personaje) antes de probar resurrecciones.
- Un place sin publicar no tiene DataStore: `ParcelaManager` no arranca y la Subasta queda sin handlers. Los perfiles son de memoria: no se toca ningún perfil real.
- La interfaz táctil, el mando, las resoluciones y lo visual (VFX, animaciones) necesitan una persona.
- La memoria que se informa es la del proceso de Studio: no sirve como cifra de producción.

## Sanador

```powershell
powershell -ExecutionPolicy Bypass -File tools/qa-studio/ejecutar.ps1 -Solo Sanador
```

Usa el cliente real del place temporal para probar Clase Healer, Castigo, Sanar con y sin objetivo explícito, pulso de Renovar, disipación normal frente a protección Raid Boss, escudo y prevención letal. La suite usa datos en memoria.

Para correr el bloque de cinco clientes, usar `powershell -ExecutionPolicy Bypass -File tools/qa-studio/ejecutar-multi.ps1 -Solo Sanador`. El caso multijugador verifica objetivo fuera de Party, maná y stamina, salida de un campo, plazo de caída y resurrecciones concurrentes con éxito parcial. Los resultados y las pruebas manuales están en [Sanador](../../docs/sanador.md#verificación).
