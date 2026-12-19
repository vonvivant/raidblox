# Roadmap

## Fases

```mermaid
flowchart LR
    F1[Fase 1<br/>Datos, red, anti-cheat]:::hecho --> F2[Fase 2<br/>Zonas, Guerra de Arquitectos]:::hecho
    F2 --> F3[Fase 3<br/>Combate, 8 clases,<br/>RaidBlox, rarezas]:::hecho
    F3 --> F4[Fase 4<br/>Inventario, crafteo,<br/>subastas, comercio]:::hecho
    F4 --> F5[Fase 5<br/>Voz, misiones,<br/>hermandades, dungeons]:::hecho
    F5 --> F6[Fase 6<br/>Monetización<br/>y cosméticos]:::hecho
    F6 --> F7[Fase 7<br/>HUD, combat text,<br/>minimapa, admin]:::hecho
    F7 --> L[Lanzamiento<br/>mapas reales,<br/>pruebas, Ids]:::siguiente

    classDef hecho fill:#2e7d32,color:#fff,stroke:#1b5e20
    classDef siguiente fill:#f9a825,color:#000,stroke:#f57f17
```

| Fase | Sistemas | Estado |
| --- | --- | --- |
| 1 | DataManager (ProfileStore), NetworkBridge, AntiCheat | ✅ |
| 2 | ZoneManager, pantalla de carga, Guerra de Arquitectos | ✅ |
| 3 | CombatManager (FSM, tab-targeting, parry), 8 clases, EnemyManager, RaidBloxManager, rarezas, botín | ✅ |
| 4 | Inventario drag & drop, profesiones (crafteo y recolección), AuctionManager, comercio 1v1 | ✅ |
| 5 | VozManager, misiones, grupos, hermandades, mazmorras | ✅ |
| 6 | Pases, productos y cajas, pase de batalla, transmog, mascotas, códigos | ✅ |
| 7 | HUD, target frame con buffs, combat text, ajustes y zurdos, minimapa, panel de admin | ✅ |

El detalle de cada prompt de diseño está en el documento de catálogo del proyecto.

## Decisiones tomadas

| Decisión | Motivo |
| --- | --- |
| ProfileStore en lugar de ProfileService | Sucesor del mismo autor; session locking y mensajes entre servidores |
| Rareza dentro de cada ítem | Es una propiedad del ítem, no del jugador |
| `MonedasRobux` → `MonedasPremium` | Solo la toca la monetización; nombre neutro |
| Ranuras de inventario con clave de texto | JSON corta los arrays con huecos |
| Expulsar si el perfil no carga en 60 s | Jugar con un perfil vacío pisaría los datos reales |
| Anti-cheat basado en lo que ve el servidor | Velocidad y FloorMaterial los reporta el cliente |
| Sin chequeo de atravesar paredes | Da falsos positivos; las acciones valiosas ya validan distancia |
| Nivel mínimo validado al llegar al place | El cliente puede iniciar teleports por su cuenta |
| Almacén por equipo en la Guerra | Ningún recurso es inútil; nadie se traba con la carga llena |
| Partida cancelada si un equipo queda vacío | Evita ganar solo con una cuenta alternativa |
| Botín personal (bolsa que solo ve su dueño) | Nadie puede robar; cumple "instanciado" y muestra el haz de rareza |
| Botín nunca se pierde | Se entrega solo a los 120 s o va al buzón si se desconecta |
| Stats y efectos del ítem guardados en su `Meta` | Cada copia es única y no cambia si se rebalancea la config |
| Vida/maná actuales no se guardan | Se aparece con vida y maná completos (simplifica la persistencia) |
| Parry solo contra golpes cuerpo a cuerpo de NPCs | Las zonas rojas de los jefes se esquivan saliendo |
| Subastas: DataStore como verdad, MemoryStore como índice | MemoryStore es rápido pero no durable; la compra la arbitra `UpdateAsync` |
| Entregas de subasta por el buzón | Llegan aunque el destinatario esté offline o en otro servidor |
| Vencimientos procesados al entrar el vendedor | No hace falta un proceso global que recorra todas las publicaciones |
| Comercio sin custodia intermedia | Los ítems no salen del inventario hasta el intercambio síncrono final: nada queda "en el aire" |
| Herramientas en un slot de equipo propio | "Requiere herramienta equipada" sin afectar las stats de combate |
| El servidor equipa sola la herramienta del nodo | Un slot y tres profesiones: cambiar de pico a hoz a mano en cada nodo se leía como un bug |
| Un prompt encendido solo cuando el sistema puede atender | Si aparece la E, apretarla tiene que hacer algo o decir por qué no |
| `EstadoCliente` como único receptor de datos | Ninguna interfaz pierde el snapshot inicial por cargar tarde |
| Diario en el perfil para lo que cruza DataStores | Un corte a mitad de una subasta o del banco de hermandad no duplica ni pierde nada |
| Campos nuevos del perfil como opcionales | No hace falta subir la versión ni republicar para sumar un sistema |
| Pases y productos con Id 0 simulables en pruebas | Se prueba toda la tienda antes de crear nada en el Creator Hub |
| Cajas con probabilidades visibles y PolicyService | Lo exige Roblox para ítems aleatorios pagos |
| Cosméticos sin stats (transmog, mascotas, skins) | Lo que se paga no da ventaja en combate |
| HUD en píxeles con `UIScale` | Un solo diseño para PC, celular y consola, con tamaño ajustable y modo zurdo |
| Minimapa como radar 2D, no ViewportFrame | No hay que clonar ni redibujar el mapa; con muchos jugadores cuesta casi lo mismo |
| Chatarrero dentro del combate existente | Comparte validación, mira, marco de objetivo y reglas de PvP en vez de duplicarlas |
| Asesino de 30 habilidades sobre el mismo motor | Las mecánicas nuevas (sigilo con opciones, venenos con nombre, zonas, prevención de muerte, señuelos) son del motor y sirven a cualquier clase |
| Recargas largas guardadas en el perfil | Morir o reconectar no saltea una ulti de 20 minutos |
| Casa de Subastas única, sin separar por bando | Separarla dejaría a los Neutrales, que son pocos, sin mercado real |
| El oro de una puja se cobra al pujar | Si solo se reservara, la misma moneda podría pujar en diez subastas a la vez |
| El reembolso del superado se anota en la publicación | Lo reintenta cualquier servidor que la toque, con id fijo: nunca paga dos veces |
| Una subasta con pujas no se puede retirar | Si no, el vendedor mira la oferta y cancela cuando no le gusta |
| Pujar sobre el final corre el cierre (con tope) | No se gana apareciendo un segundo antes, ni se estira para siempre |
| Una parcela libre se remata, no se compra directo | Con 30 parcelas en todo el juego, la contestada va al que más la valora, no al que hace clic primero |
| El remate de parcelas mira sus reglas con SubastaConfig | El paso de puja, los montos válidos y la extensión existen una sola vez en el código |
| Parcelas ganadas estando desconectado en `Ganados_<userId>` | El dueño de verdad es el DataStore; el perfil es la copia que se pone al día al entrar |
| Alquilar a otro jugador: nunca más días de los que hay pagos al barrio | La parcela podría vencer con el inquilino adentro y la perderían los dos |
| Comisión del 10% en el alquiler entre jugadores | Es oro entre jugadores: conviene que el circuito pierda algo, como el impuesto de subastas |
| Con inquilino adentro no se abandona ni se fusiona | Le cobraste por unos días: lo pactado vale hasta que se le termine |
| Cupos separados para contratos diarios y semanales | Tomar el semanal no tiene por qué gastar un contrato del día |
| PvP: una derrota solo paga si la víctima peleó | Una cuenta que se deja matar quieta no da reputación ni contratos |
| Los talentos modifican habilidades, no estadísticas | Las pasivas de porcentaje hacen que el árbol lleno le pegue mucho más fuerte a un personaje nuevo |
| El árbol no entra completo al nivel máximo | Si entrara, no habría nada que elegir y el Borrador de Recuerdos no tendría oficio |
| Subir un talento no se deshace de a uno | O seguís, o reseteás todo: así una decisión del árbol vale algo |
| Resetear talentos: gratis una vez, después el doble | Mismo criterio que deshacer en Cosméticos |
| Un castillo no da poder de combate, solo renta y prestigio | Si además pegara más fuerte, nadie se lo podría sacar al primero que lo tomó |
| El asedio lo paga el oficial que lo declara, no el banco | El banco es de todos y la guerra la decide quien manda |
| Un asedio se agenda con 12 h de aviso | Sin aviso, los castillos se tomarían de madrugada contra nadie |
| Dueños de castillo en un DataStore global | Un castillo es de una hermandad en todos los servidores a la vez |
| El núcleo solo lo golpea la hermandad atacante | Un asedio es entre dos hermandades; el resto del servidor mira |
| Fuera de la ventana el núcleo no es un combatiente | Más simple y más seguro que hacerlo invulnerable: no se lo puede ni seleccionar |
| El pasaje del Navegante es más barato que el portal | Si costara lo mismo, nadie esperaría la salida y el NPC no tendría sentido |
| Las salidas caen en múltiplos del reloj, no del arranque | "Sale cada 5 minutos" significa lo mismo en todos los servidores |
| El pasaje no se guarda en el perfil | Se paga y se usa en el mismo minuto: no hay nada que reconciliar, y hay devolución |
| El premio del asedio es acceso exclusivo al castillo | Un premio que no toca el combate, y que se cae durante el asedio siguiente |
| A quien no puede entrar al recinto se lo empuja afuera | Menos brusco que un teleport a la ciudad, y no se puede abusar para viajar |
| La ficha de cambio de bando se saca de la tienda | Cambiar de bando ya es gratis en el panel Personaje |
| El Maestro Personalizador pasa a ser el #40 | Dos formas de nombrar a un NPC (número o etiqueta) era una de más |
| El Yunque Portátil también es la bóveda de su dueño | Es un taller portátil: la bóveda ahí es la pieza que le faltaba |
| Desmantelar un equipo roto rinde la mitad | Un umbral y no una rampa: con una rampa habría que calcular si repararlo antes deja ganancia |
| Contratos de PvP: espera por víctima y tope diario | Los otros dos frenos para que no se los arreglen entre dos cuentas |
| Un contrato de PvP pide bando | Un Neutral no tiene rivales: no podría completarlo nunca, mejor no dejarlo tomarlo |
| El Tablón de misiones y el NPC-026 valen igual | Es el mismo oficio en dos lugares; dos tablones con reglas distintas serían un error |
| Dueños de parcela en un DataStore global | Una parcela es de un jugador en todos los servidores a la vez |
| Cobrar y después escribir, con devolución | El orden inverso dejaría la parcela trabada para todos si falla |
| Arranque del servidor tolerante a fallas | Un sistema que explota en Init() no se lleva puestos los que vienen después |
| Arte faltante con Id 0 y aviso "próximamente" | El sistema se prueba completo y se enciende solo al pegar el id |
| Sacar una gema cuesta más que ponerla | Si no, mover gemas de un ítem a otro saldría casi gratis |
| La vista previa de la reforja no muestra el resultado | El sorteo pasa en el servidor al confirmar: no se puede espiar el premio |
| Deshacer en Cosméticos: una foto, un paso atrás | Guardar el historial completo por ítem crecería sin límite |

## Pendientes conocidos

El detalle, con el motivo de cada uno, está en [deuda técnica](deuda-tecnica.md). Lo principal:

- El buzón de ítems reintenta recién al volver a entrar si el inventario estaba lleno.
- Vender una herramienta del kit y volver a entrar regala otra: las piezas que faltan se reponen a propósito, para
  que nadie quede sin poder recolectar. Son 8 de oro contra un callejón sin salida.
- **Casi nada se probó en Roblox Studio con una persona.** Lo que se verifica fuera de Roblox es
  `./tools/verificar.sh`: tipado estricto, lint, reglas estáticas y pruebas puras (las cifras al día las imprime el
  script). Dentro del motor corrieron las suites automáticas del Paladín y de parte del ciclo de muerte
  ([qa-paladin-studio.md](qa-paladin-studio.md), 19/12). Ningún NPC figura como "Probado" en la
  [matriz](npcs-matriz.md).
- **La auditoría del Workspace es la primera pieza probada funcionalmente en Studio** (05/12, T-010 + T-011). Se le
  plantaron tres objetos conocidos —uno bien puesto y dos con errores a propósito— y encontró los tres, con el
  diagnóstico correcto en cada uno y el nombre técnico derivado como predecía la regla. Es la primera cosa del
  proyecto que pasó de "validada localmente" a "probada": todo lo demás sigue en esa brecha.
  La protección de `ServerStorage` también quedó confirmada (T-009), aunque la mitad visual de esa prueba sigue
  pendiente (T-012). Hay **un place real** registrado (`124089919373231`), que no corresponde a ninguna zona de la
  config y por eso corre como `Pruebas`. Detalle y alcance exacto en [tareas-studio.md](tareas-studio.md).
- **Etapa F, hito 1 (06/12): la apariencia de los NPC se puede reemplazar por tus modelos.** Los NPC ya existían y
  funcionaban —más de veinte en la plaza de pruebas, herrero y comerciante incluidos—; lo que faltaba era poder
  sustituir la apariencia. Ahora un `Model` tuyo en `ServerStorage.ModelosRaidBlox.Npc` reemplaza al provisional, y
  si no pasa la validación el NPC aparece igual con el provisional y se avisa el motivo. Falta probarlo en Studio
  (T-015). Detalle en [placeholders.md](placeholders.md).
- **Las tres correcciones de gameplay pendientes están hechas** (06/12): el Cambista cotiza con la misma fórmula
  con la que paga, el MemoryStore de mazmorras está aislado por nombre y no por una condición de flujo, y el
  autodiagnóstico distingue "nadie colocó NPC" de "la adopción falló". Las acompañan las reglas 8 y 9, que cierran
  sus clases de error. Falta validar el autodiagnóstico en Studio (T-014).
- **(06/12) La verificación local llegó a 9 reglas estáticas, 31 chequeos de autoprueba y 177 pruebas puras.** La regla 7
  (identificadores citados en la documentación) cerró la clase de error del `ArbolRoble` y encontró otros
  dos al nacer: una zona inventada en una tabla de contrato y un agujero de cobertura en su propio lector de
  configs. Las tres correcciones de gameplay pendientes tienen plan con prioridades y dependencias en
  [plan-correcciones-gameplay.md](plan-correcciones-gameplay.md); ninguna está implementada.
- **Esa misma prueba encontró un error de documentación de siete lugares:** los ejemplos citaban un nodo
  (`ArbolRoble`) que no existe, y de paso no existe ningún nodo de árbol ni de madera. Corregido. La lección quedó
  anotada en [deuda-tecnica.md](deuda-tecnica.md): un ejemplo en la documentación es una afirmación sobre el código
  y nadie la estaba verificando.
- **La planificación está más adelantada que la verificación en el mundo real**, y eso es una forma de deuda. El
  plan por etapas vive en [plan-maestro.md](plan-maestro.md) con sus dependencias y su orden recomendado; las
  decisiones de integración visual, en [contratos-visuales.md](contratos-visuales.md),
  [convenciones-nombres.md](convenciones-nombres.md) y [placeholders.md](placeholders.md). Lo más valioso que puede
  pasar ahora no es otra etapa de plan: es una sesión de Play con el log pegado.
- **El servidor pasó tres auditorías independientes** (29/11, 04/12 y 05/12): los once sistemas de la semana de la
  Fase 4, los veinte que faltaban, y el núcleo del que todos dependen. 4 críticos, 12 altos, 19 medios y 32 bajos;
  todos arreglados menos ocho, anotados con su motivo en [deuda técnica](deuda-tecnica.md).
- Falta arte y faltan ids: texturas de decals, pares ColorMap+NormalMap de las marcas, accesorios de peinado del
  barbero, modelos `.glb` de armas y armaduras, y los Developer Products de las tres skins premium.
- Las pujas y la reparación de campo gastan presupuesto de escrituras de DataStore; si alguna vez el presupuesto
  queda corto, lo primero a tocar son los enfriamientos por jugador de `AuctionManager.ESPERAS`.
- La búsqueda de subastas lee las 200 publicaciones más baratas del índice; con mucho volumen conviene un índice por
  tipo de ítem.
- Webhook de Discord: necesita un proxy y la URL en `ConfigServidor.WebhookAdmin` (ver [interfaz](interfaz.md)).
- Configurar los PlaceId reales en `ZoneConfig` cuando se creen los places.
- El texto de diseño del Prompt 7.4 llegó cortado en el punto 4 (logs de Discord); se implementó lo que se lee.
- Antes de lanzar: crear pases y productos en el Creator Hub, PlaceId reales, apagar `ModoPruebas`, cargar `ConfigServidor.Admins`.

## Después del catálogo

**Asesino (hitos 1 a 6):** completo en código, 30 habilidades, cerraduras, cofres y trampas, preparado para QA en
Studio ([asesino.md](asesino.md), [qa-asesino.md](qa-asesino.md)). **No validado**: la prueba en Studio quedó
postergada por el propietario, y no se lo considera listo para producción sin ella.

Hecho (ver [chatarrero](chatarrero.md), [combate](combate.md) e [interfaz](interfaz.md)): esquiva y fallo, clase
Chatarrero, minimapa con marco y mapa del mundo, una pasada de buenas prácticas sobre todo el código, los
[NPCs por arquetipo](npcs.md) (facciones, Guardián de Portales y los 38 arquetipos como datos), la
[bóveda global](vault.md), la elección de bando y el ajuste "Ignorar Guerra" en el panel Personaje, y las tarjetas
de misión que se expanden y se minimizan ([misiones](misiones.md)).

**En curso: los 39 NPC.** Avance y orden de trabajo en la [matriz](npcs-matriz.md), que se regenera desde la
config con `python3 tests/matriz.py`. Hoy: **los 39 implementados, sin verificar en Studio**.
Están hechos los grupos A ([consumibles](consumibles.md)), B ([forja](forja.md), con durabilidad del equipo),
C (economía), D ([exploración](exploracion.md)), E ([progresión social](progresion-social.md)),
F ([cosméticos](cosmeticos.md)), G ([parcelas](parcelas.md), cocina, pesca y [minijuegos](juegos.md)) y la parte
de H que no necesita castillos ([arenas](arenas.md)).

**Los tres pendientes están trabados por sistemas que no existen**, no por falta de trabajo:

| NPC | Qué necesita |
| --- | --- |
| Borrador de Recuerdos (004) y Entrenador de Clase (028) | Un sistema de talentos o puntos |
| Maestro de Asedio (039) | Castillos de hermandad |
| Navegante (022) | Mapas reales (hoy las zonas son de prueba) |

**Pedidos posteriores al catálogo, ya hechos** (sin probar en Studio):

- [NPC vendedor y personalizador 3D](personalizador.md): catálogo dinámico, probador sobre el avatar, material y
  color por pieza, **stencils** (tres libros que se desbloquean leyéndolos) y **marcas de normal map**.
- [Razas](razas.md): Humano y Artesano, con firma de autoría en lo que fabrica el Artesano.
- [Parcelas](parcelas.md): compra y alquiler sobre DataStore global, fusión de vecinas, permisos, construcción,
  huerta, patio de mascotas y muebles que se usan.
- [Cosméticos](cosmeticos.md) (#30): un solo NPC para la estética del equipo puesto, con cuatro pestañas, cámara
  de vista previa, deshacer que se encarece y skins premium por Robux.
- [Forja](forja.md): sacar gemas, reparación de campo con tarifa de emergencia y vista previa de la reforja.
- Pujas en la Casa de Subastas ([economía](economia.md)) y **remates de parcelas** con las mismas reglas.
- Alquilar tu parcela a otro jugador, con lo que el **NPC-033 quedó Listo**.
- Contratos **semanales** y **de guerra (PvP)** del Tablón, con lo que el **NPC-026 quedó Listo**.
- [Talentos](talentos.md): 9 por clase, 1 punto por nivel desde el 10, con lo que quedaron Listo el **NPC-028
  Entrenador de Clase** y el **NPC-004 Borrador de Recuerdos**.
- [Castillos de hermandad](asedios.md): propiedad en DataStore global, asedios agendados con aviso, el núcleo
  que solo puede golpear la hermandad atacante, la captura y la renta diaria al banco (NPC-039).
- [Rutas del Navegante](rutas.md): carros y barcos con horario sobre el reloj, más baratos que el portal, con lo
  que el **NPC-022 quedó Listo y la matriz llegó a 39/39**.
- Arreglo de la recolección: un material de terreno asignado a una Part tiraba error dentro de `Init()` y dejaba
  todos los nodos sin recolectar. Desde entonces el arranque es tolerante a fallas e imprime un informe.

**En cola:**

1. **Mapas de prueba** de la Ciudad y el Bosque (los arma el usuario). Con ellos llegan los castillos de verdad
   y el Navegante (#022), que es el último NPC.
2. **Rebuild de las profesiones**: falta que el usuario diga qué quiere cambiar.

Las cuatro decisiones que quedaban se tomaron el 29/11: el asedio ganado da **acceso exclusivo** al castillo, la
ficha de cambio de bando **se sacó** de la tienda, el Maestro Personalizador es el **#40**, y el *rebuild de las
profesiones* queda **sin cambios por ahora**.

Sigue faltando lo mismo que al principio para que varios de estos pedidos se vean bien: **modelos 3D con partes**
(hoy el equipo se dibuja con piezas simples hechas por código). Las razas, que eran el otro faltante, ya están.

