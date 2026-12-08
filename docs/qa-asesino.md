# QA del Asesino

**Estado: completo en código, sin validar en Roblox Studio.** Las 30 habilidades están implementadas en el servidor y
pasan las verificaciones automáticas que se pueden correr fuera de Roblox. Nada de lo que sigue se probó en Studio:
**la validación quedó postergada por decisión del propietario**. Hasta hacerla y registrar la evidencia, el Asesino
**no está listo para producción**.

Este documento es la matriz de QA (qué se probó, cómo y qué falta) y el procedimiento para validarlo en Studio. El
diseño, las decisiones y el estado por habilidad están en [asesino.md](asesino.md); el contrato de la tabla de estado
lo vigila la regla estática 11.

> **No confundir** con la validación visual del NPC `HerreroGeneral` (tarea T-015 de
> [tareas-studio.md](tareas-studio.md)). Son tareas separadas: esta es del Asesino (T-016).

---

## 1. Niveles de prueba, y qué se corrió de verdad

Resultado registrado el 08/12 (cierre del hito 6, con el menú radial y la resistencia de los jefes), con `./tools/verificar.sh` en un entorno Linux con las herramientas de
`rokit.toml` y el intérprete `luau`:

| Nivel | Qué es | Qué hay | Resultado real |
| --- | --- | --- | --- |
| **Pruebas puras** | Reglas sin Roblox, en Luau, con `tests/run.py` | `asesino-catalogo`, `efectos-combate`, `geometria-combos`, `mecanismos`, `talentos-asesino`, `barras-por-clase`, `radial-l3` (más las del resto del juego) | ✅ todas pasan (292 en total en el repo) |
| **Estáticas y de tipos** | Leen el código, no lo ejecutan | `luau-lsp` estricto, `selene`, StyLua y 13 reglas de `tests/estaticas.py` (la 10 especiales registrados, la 11 tabla de estado, la 12 contratos de seguridad, la 13 acciones de clase y L3) con su autoprueba | ✅ 0 errores de tipo, 0 de lint (selene con la **biblioteca mínima** de Roblox: sin red para bajar la completa), 13 reglas y 52 chequeos de autoprueba |
| **Integración ejecutada** | Varios módulos reales encadenados, ejecutados | `tests/integracion-mecanismos.spec.luau`: Mecanismos + Ganzua + MecanismosConfig en el orden de los managers (7 escenarios: forzar y reclamar, desafío vencido, «acerté» falso, spam, carrera, trampa durante un desarme, arca sellada) | ✅ pasan. **Alcance**: módulos sin Roblox. No ejecutan `CombatManager`, `AsesinoManager` ni los managers con instancias |
| **Requiere Roblox Studio** | Humanoid, física, red, prompts, UI, IA | todo lo de la sección 4 | ⬜ **no hecho** (postergado) |
| **Multijugador** | Dos o más clientes a la vez | sección 4.F | ⬜ **no hecho** (postergado) |

**Verificación de la revisión integrada del 08/12 en Windows.** Pasaron 295
pruebas de Luau, 13 reglas estáticas, 52 chequeos de autoprueba, el formato de
StyLua y la comparación de documentos generados. `luau-lsp analyze` pasó en
178 archivos de aplicación y Rojo generó un place temporal local. Selene pasó
sin avisos en los archivos modificados. El lint general registró las mismas 31
advertencias que `be96569`, con la biblioteca completa de Roblox. Los ensayos
con Studio, mando real y multijugador siguen pendientes.

Las **mutaciones** (romper el código a propósito y comprobar que una prueba falla) se hicieron en cada hito sobre
las reglas de mayor riesgo; el registro está en los mensajes de commit de cada hito.

**Lo que ningún nivel automático cubre**: que `CombatManager`, `EnemyManager`, `AsesinoManager`, `ZonasCombate`,
`CerradurasManager`, `TrampasManager`, `DesafiosGanzua` y `MazmorraManager` se comporten bien con instancias reales;
la regla 12 solo comprueba que ciertas garantías sigan escritas en su lugar.

---

## 2. Matriz de las 30 habilidades

Columnas: **Puras** = pruebas de reglas puras que la cubren · **Estática** = contrato o regla estática ·
**Integ.** = integración ejecutada · **Studio** y **Multi** = validación pendiente (paso del procedimiento).
Estado de todas: *Implementado sin verificar*.

| N.º | Id | Dependencias | Puras | Estática | Integ. | Studio | Multi | Pendiente |
| ---: | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | `EstocadaRapida` | combos, espalda, daga, `AtaqueBasico` | catálogo, combos | 10, 11 | — | ⬜ B1 | — | animación |
| 2 | `GolpeBajo` | `Ralentizar` | ralentizar | 11 | — | ⬜ C1 | ⬜ F4 (PvP) | — |
| 3 | `PasoSombra` | geometría, anti-cheat | puntos detrás | 10, 11 | — | ⬜ B6 | — | ajustar caja si cambian los personajes |
| 4 | `CorteVenenoso` | venenos con nombre | dosis | 11 | — | ⬜ C2 | — | — |
| 5 | `PosturaEvasiva` | `Bono`, agotamiento | probabilidades, topes | 10, 11 | — | ⬜ C3 | — | — |
| 6 | `ArrojadizaDaga` | interrupción, obstáculos | catálogo | 11 | — | ⬜ B7 | — | — |
| 7 | `GolpePuntosVitales` | combos, finalizador | multiplicador | 10, 11 | — | ⬜ B5 | — | — |
| 8 | `ReflejoVeloz` | `LimpiarRalentizaciones` | ralentizar | 11 | — | ⬜ C1 | — | — |
| 9 | `DesbloqueoMaestro` | cerraduras, minijuego, cobro diferido | mecanismos, ganzúa | 10, 11, 12 | ✅ 7 escenarios | ⬜ E2–E6 | ⬜ F1 | — |
| 10 | `DesarmeTactico` | trampas, minijuego, grupo | mecanismos | 10, 11, 12 | ✅ | ⬜ E7–E9 | ⬜ F2 | «alarma» no implementada |
| 11 | `ToxinaParalizante` | aturdir, rango por metadatos | rangos | 10, 11 | — | ⬜ C4 | — | — |
| 12 | `CorteTendon` | `Inmovilizar`, rango | rangos | 11 | — | ⬜ B8 | — | — |
| 13 | `BombaHumoTactica` | `Cegar` | ceguera, control por rango | 11 | — | ⬜ C5 | — | — |
| 14 | `DobleDagaGiratoria` | área | catálogo | 11 | — | ⬜ B9 | — | — |
| 15 | `PozoAcidoCorrosivo` | `ZonasCombate` | catálogo | 10, 11 | — | ⬜ C6 | — | — |
| 16 | `InstintoAsesino` | `Bono` | topes | 11 | — | ⬜ C7 | — | — |
| 17 | `Vanish` | sigilo con opciones, amenaza, TrueSight | detección | 11 | — | ⬜ C8 | ⬜ F3 | — |
| 18 | `EjecucionSombria` | espalda ×3 | catálogo | 11 | — | ⬜ B10 | — | — |
| 19 | `TormentaCuchillasVenenosas` | cono, venenos | catálogo | 11 | — | ⬜ C9 | — | — |
| 20 | `MantoSombras` | — (hito 1) | catálogo | 11 | — | ⬜ B11 | — | — |
| 21 | `AsesinatoCadena` | recorrido, obstáculos, instancia, anti-cheat | recorrido | 10, 11, 12 | — | ⬜ D1 | — | — |
| 22 | `SifonVidaOscuro` | `GolpeResuelto`, `AtaqueBasico` | cura, básicos | 10, 11, 12 | — | ⬜ D2 | — | — |
| 23 | `CriptoAnalisis` | cerraduras | mecanismos | 10, 11 | ✅ arca | ⬜ E10 | — | — |
| 24 | `SombraPersistente` | señuelo, provocar, TrueSight | catálogo | 10, 11 | — | ⬜ D3 | — | modelo definitivo |
| 25 | `DanzaSombrasSuprema` | estados por tiempo, piso | aceleración | 10, 11 | — | ⬜ D4 | — | — |
| 26 | `AsesinatoEclipse` | vida máxima por rango, invulnerable | eclipse, rangos | 10, 11 | — | ⬜ D5 | ⬜ F4 (PvP) | — |
| 27 | `CampoEjecucionOculto` | `ZonasCombate`, ceguera, instancia | catálogo | 10, 11 | — | ⬜ D6 | — | — |
| 28 | `FestinMilVenenos` | venenos, política de fuentes, grupo | extraer, política | 10, 11, 12 | — | ⬜ D7 | ⬜ F5 | — |
| 29 | `DominioSilencioAbsoluto` | silencio con opciones, instancia | rendimientos | 11 | — | ⬜ D8 | ⬜ F4 (PvP) | — |
| 30 | `LegadoAsesino` | prevención de muerte | golpe letal, protección | 10, 11, 12 | — | ⬜ D9 | — | reposicionar (sin política) |

Transversales: **sigilo básico** (B2–B4), **barras por clase** (A4, F6), **recargas largas** (D10),
**cambio de clase** (D11), **desconexión** (F7), **jefes por metadatos** (C10, C11), **gamepad y montura** (G1–G6).

---

## 3. Antes de empezar (una sola vez)

1. **Abrí el proyecto.** En una consola, en la carpeta del repo: `rojo serve` (en Windows, si `rojo.exe` está en la
   carpeta: `./rojo.exe serve`). Dejala abierta.
2. **Abrí Roblox Studio** con el place de pruebas. En la pestaña *Plugins*, botón *Rojo* → *Connect*. Tiene que decir
   conectado.
3. **Abrí la consola de salida**: pestaña *View* → *Output*. Ahí aparecen los mensajes del servidor y del cliente.
   Durante el juego también sirve **F9** (pestañas *Server* y *Client*).
4. **Para cada prueba**, anotá en la tabla de la sección 5: la fecha, si salió como dice «Esperado» y, si no, qué pasó.
   Una captura de pantalla o una línea copiada de la consola vale como evidencia.

Cómo se juega en Studio, para estas pruebas:

| Qué | Cómo |
| --- | --- |
| Empezar a jugar solo | pestaña *Home* → **Play** (F5) |
| Jugar con 2 o 3 jugadores | pestaña *Test* → *Clients and Servers* → elegí 2 o 3 → **Start**. Se abre una ventana por jugador y una del servidor |
| Ser Asesino | panel **Personaje** → *Cambiar clase* → Asesino. Al entrar te dan una Daga de Hierro equipada |
| Elegir habilidades | **K** abre las barras. Por defecto: barra I = 1 a 4, II = 9 a 12, III = 17 a 20, IV = 25 a 28. Las demás se ponen desde K |
| Teclas de las barras | I: 1 2 3 4 · II: Z X C V · III: 7 8 9 0 · IV: Y U H J |
| Sigilo básico | **B** · Desarmar una trampa detectada: **N** |
| Enemigos para practicar | hacia −Z del spawn: muñecos, lobos, bandidos |
| Un Raid Boss | botón 🛡 **Admin** → *Invocar RaidBlox de prueba* |
| La mazmorra | portal violeta de la zona de pruebas (Cripta del Guardián) |

---

## 4. Procedimiento

Cada paso tiene **Hacer** y **Esperado**. Si algo no coincide, anotalo y seguí con el siguiente.

### A. Arranque

| # | Hacer | Esperado |
| --- | --- | --- |
| A1 | Play. Mirá la Output | `[RaidBlox] Servidor iniciado` y ningún error en rojo que mencione `AsesinoManager`, `CerradurasManager`, `TrampasManager`, `DesafiosGanzua`, `ZonasCombate` o `MecanismosComun` |
| A2 | Cambiá a Asesino | aviso «Te dimos una Daga de Hierro…»; la daga queda equipada |
| A3 | Abrí K | 30 habilidades en cuatro barras, con sus nombres originales |
| A4 | Cambiá a Chatarrero, K, volvé a Asesino, K | cada clase conserva sus propias barras; no se mezclan |

### B. Golpes, sigilo y combos (hito 2)

| # | Hacer | Esperado |
| --- | --- | --- |
| B1 | Tab a un lobo, Estocada (1) por delante y por la espalda | por la espalda: crítico y 2 marcas de combo; por delante: 1 |
| B2 | Fuera de combate, **B** | «Estás en las sombras», caminás más lento, cuenta regresiva |
| B3 | En combate, **B** | rechazo que menciona Vanish |
| B4 | Oculto, acercate a un lobo de frente a menos de 6 studs | te revela; de espalda, no |
| B5 | Golpe a Puntos Vitales sin combos, y con 5 | sin: rechazo sin gastar maná; con 5: golpe grande, crítico, marcas a cero |
| B6 | Paso Sombra con el lobo contra una pared, y en campo abierto | contra la pared: rechazo sin cobrar; abierto: aparecés detrás, mirándolo, sin que el anti-cheat te devuelva |
| B7 | Daga Arrojadiza a un bandido mientras castea | lo interrumpe |
| B8 | Corte de Tendón a un lobo y al Raid Boss | el lobo queda quieto 4 s; el Raid Boss, «Inmune» |
| B9 | Doble Daga entre tres lobos | daña a los tres una vez |
| B10 | Ejecución Sombría por la espalda y por delante | por la espalda, el triple |
| B11 | Manto de Sombras y dejate pegar por un lobo | 8 s recibiendo la mitad del daño |

### C. Control, venenos y Vanish (hito 3)

| # | Hacer | Esperado |
| --- | --- | --- |
| C1 | Golpe Bajo a un lobo; después hacé que te ralenticen y usá Reflejo Veloz | el lobo camina más lento 3 s; Reflejo te devuelve la velocidad (no quita un aturdimiento) |
| C2 | Corte Venenoso cuatro veces seguidas al mismo lobo | «Veneno x3» como máximo; los números de cada tick crecen |
| C3 | Postura Evasiva, y otra vez a los 5 s y a los 11 s | «+20 Esquiva»; a los 5 s «agotado»; a los 11 s funciona |
| C4 | Toxina al Raid Boss y a un lobo | al Raid Boss: rechazo sin gastar maná ni recarga; al lobo: aturdido 3 s |
| C5 | Bomba de Humo junto a varios enemigos | «Cegado»; fallan casi todos sus golpes 4 s |
| C6 | Pozo de Ácido | círculo verde 8 s; quien está adentro tiene «-30% Defensa» y lo pierde al salir |
| C7 | Instinto Asesino | «+30 Crítico» 8 s |
| C8 | Vanish peleando con lobos; después con el Raid Boss de frente y cerca | los lobos dejan de perseguirte; el Raid Boss (TrueSight) te sigue viendo |
| C9 | Tormenta de Cuchillas con enemigos delante y detrás | solo los de delante reciben daño y veneno |
| C10 | Entrá a la mazmorra, llegá al jefe, Corte de Tendón | «Inmune» (el jefe de mazmorra ahora es jefe por metadatos) |
| C11 | Con otra clase que aturda (la Toxina del Asesino no sirve: los jefes la rechazan), aturdí al jefe de la mazmorra y a un lobo | el jefe queda aturdido la mitad que el lobo (cambio de balance del 08/12) |

### D. Categorías III y IV (hito 5)

| # | Hacer | Esperado |
| --- | --- | --- |
| D1 | Asesinato en Cadena entre tres lobos; repetí con uno detrás de una puerta cerrada de la mazmorra | un golpe por lobo, apareciendo detrás de cada uno; el de detrás de la puerta se saltea |
| D2 | Sifón y después Estocadas; después Golpe Bajo | las Estocadas curan la mitad del daño; Golpe Bajo no cura |
| D3 | Sombra Persistente cerca de tres lobos; matala | la atacan hasta 5 s; no da experiencia ni botín; desaparece |
| D4 | Danza de Sombras y Estocadas | 25 s: todas críticas, el doble de seguido (nunca más que cada 0,4 s); Golpe Bajo de un enemigo dice «Inmune» |
| D5 | Eclipse a un lobo, al jefe de la mazmorra y al Raid Boss | −25 %, −4 % y −2 % de la vida máxima |
| D6 | Campo de Ejecución entre lobos | cúpula oscura 10 s; «Cegado» y cortes cada segundo; fuera de la cúpula, nada |
| D7 | Corte Venenoso x3 a dos lobos, Festín; Festín otra vez | detona; la segunda vez, «No hay venenos tuyos…» sin cobrar |
| D8 | Dominio del Silencio con lobos y con el Raid Boss | todos «Silenciado»; el Raid Boss, la mitad del tiempo |
| D9 | Legado; dejate pegar hasta morir; después otra vez | no morís: 50 % de vida e invisible 4 s. El segundo golpe letal sí mata |
| D10 | Usá Danza (1200 s). Salí del juego y volvé | la recarga sigue corriendo, no se reinició |
| D11 | Con Danza activa y una Sombra en pie, cambiá de clase | la sombra desaparece y la Danza termina |

### E. Cerraduras, cofres y trampas (hito 4), dentro de la Cripta

| # | Hacer | Esperado |
| --- | --- | --- |
| E1 | Con otra clase, prompt del Cofre de la Antesala | «Un Asesino podría abrirlo»; nada más |
| E2 | Con el Asesino, prompt «Forzar» | aparece el minijuego; el maná no bajó |
| E3 | Fallá a propósito; reintentá enseguida | sin cobro ni recarga; el reintento pide esperar |
| E4 | Acertá | recién ahí baja el maná y empieza la recarga de 120 s; el cofre dice «Reclamar» |
| E5 | Reclamar dos veces | bolsas la primera vez; la segunda, «Ya tomaste tu parte» |
| E6 | Empezá el minijuego y no hagas nada | a los segundos se cierra solo; la cerradura queda libre |
| E7 | UNTRAP en la Antesala | círculo rojo donde hay trampa; nada en el mapa antes |
| E8 | Acercate y N; acertá | «Trampa desarmada»; ya no se ve |
| E9 | Pisá una trampa no detectada | daño y «¡Trampa!»; no vuelve a saltar |
| E10 | Arca del Guardián con el jefe vivo; matalo; probá UNLOCK y Cripto | vivo: «Un poder la sella…»; muerto: UNLOCK la rechaza (legendaria) y Cripto la abre |

### F. Multijugador (Clients and Servers)

| # | Jugadores | Hacer | Esperado |
| --- | --- | --- | --- |
| F1 | 2 Asesinos en grupo | los dos «Forzar» el mismo cofre a la vez | el segundo recibe «Otro jugador la está forzando»; solo uno paga |
| F2 | 2 en grupo + 1 fuera | UNTRAP con uno | el del grupo ve los círculos; el de afuera no |
| F3 | 2 en grupo | uno tanquea al Raid Boss, el otro hace Vanish | el Raid Boss sigue con el tanque; no se reinicia |
| F4 | 2 rivales con PvP | Golpe Bajo, Eclipse (−20 %) y Dominio dos veces seguidas | el segundo silencio dice «Inmune» |
| F5 | 2 Asesinos | los dos envenenan al mismo lobo; uno hace Festín | solo detona su veneno; el del otro sigue |
| F6 | 1 | Asesino con barras armadas, cambia a Chatarrero y vuelve | sus barras de Asesino siguen ahí |
| F7 | 2 | uno empieza un minijuego y cierra su ventana | la cerradura se libera para el otro |

### G. Gamepad: L3 y menú radial

Conectá un control (o en Studio, pestaña *Test* → *Device* → emulador de control). Con el Asesino:

| # | Hacer | Esperado |
| --- | --- | --- |
| G1 | Tocá L3 rápido | monta; otro toque rápido, desmonta |
| G2 | Mantené L3 | a los 0,5 s aparece «Sigilo» y, si hay una trampa detectada, al alcance y disponible, «Desarmar Trampa» |
| G3 | Con el menú abierto, stick derecho hacia «Sigilo» y soltá L3 | te ocultás (mismas reglas que la tecla B); **no** montás |
| G4 | Abrí el menú, dejá el stick al centro y soltá | no pasa nada: ni acción ni montura |
| G5 | Con otra clase sin acciones, mantené L3 1 s y soltá | aparece «Sin acciones disponibles» y la montura conserva su estado |
| G6 | Con el menú abierto, abrí el chat o el menú de Roblox. Repetí cambiando de clase, muriendo y desconectando el mando. | El menú se cierra y la suelta no dispara una acción ni la montura |
| G7 | Abrí el radial junto a una trampa detectada. Salí del alcance, esperá que venza la marca o hacé que otro jugador la reserve antes de soltar. | Desarmar Trampa deja de estar disponible y la suelta cancela. Si vuelve a estar disponible, la acción abre el minijuego existente |
| G8 | Medí Terremoto (Tanque) y Nova de Escarcha (Mago) contra un enemigo normal, un jugador habilitado para PvP, el jefe de la Cripta y un Raid Boss. Reaplicá después de terminar el aturdimiento. | 1,5 s y 1 s contra el normal y en PvP, 0,75 s y 0,5 s contra cada jefe. Se conserva la inmunidad de 3 s tras el efecto |

Teclado (G, B, N) y móvil (botones en pantalla) tienen que seguir igual que antes.

---

## 5. Registro de resultados

Copiá la fila, completá y pegá la evidencia (captura o línea de la Output).

| Paso | Fecha | ¿Como se esperaba? | Evidencia / qué pasó |
| --- | --- | --- | --- |
| A1 | — | ⬜ sin hacer | — |

Cuando un paso salga bien con evidencia, la habilidad puede pasar de *Implementado sin verificar* a *Probado* en la
tabla de [asesino.md](asesino.md) (sección 9). Mientras falte alguno de sus pasos, no.
