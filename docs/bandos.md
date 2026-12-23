# Bandos, PvP y apariencia

## Bandos

Todo jugador empieza **Neutral**, que se ve **blanco**. Las tres facciones son Neutral, Rojo y Azul, con un solo tipo
(`Types.Faccion`) para jugadores y NPC. Se guardan en el perfil (`DatosJugador.Faccion`) y se replican como atributo
`Bando` del jugador (color del nombre, del aura y del marco de vida).

Hasta los datos v5 la neutral se llamaba **Violeta** y se veía violeta. La migración v5 → v6 (19/12,
`MigracionesDatos`) la renombra en cada perfil al cargarlo; Rojo y Azul no cambian, y un valor corrupto o ausente
queda Neutral. La regla estática 23 impide que el nombre viejo vuelva a `src/` fuera de ese registro histórico.

| Bando | Reglas |
|---|---|
| ⚪ Neutral | **Nadie lo puede atacar.** Puede atacar a Rojos y Azules en contexto PvP, y al hacerlo cambia de bando. |
| 🔴 Rojo | Pelea contra Azules en contexto PvP. |
| 🔵 Azul | Pelea contra Rojos en contexto PvP. |

**Contexto PvP**: dentro de una parte con la etiqueta `ZonaPvP`, en una zona con `PvP = true` en `ZoneConfig`, o
jugando una partida de la Guerra de Arquitectos (atributo `EnGuerra`). En modo de pruebas hay una **Arena PvP** al
oeste del spawn.

```mermaid
stateDiagram-v2
    [*] --> Neutral
    Neutral --> Azul: ataca a un Rojo
    Neutral --> Rojo: ataca a un Azul
    Neutral --> Rojo: aporta al Reino Rojo (Guerra)
    Neutral --> Azul: aporta al Reino Azul (Guerra)
    Neutral --> Rojo: lo elige en el panel Personaje
    Neutral --> Azul: lo elige en el panel Personaje
    Rojo --> Neutral: lo elige en el panel Personaje
    Azul --> Neutral: lo elige en el panel Personaje
    Rojo --> Azul: lo elige en el panel Personaje
    Azul --> Rojo: lo elige en el panel Personaje
```

- El jugador **elige su bando** (Neutral, Rojo o Azul) en el panel Personaje. Es gratis, pero no se puede en combate
  (10 s desde el último golpe), ni durante una partida de la Guerra, ni más de una vez cada
  `GameConfig.Bandos.EsperaEntreCambios` segundos (60). Ese enfriamiento **vive en el perfil**, en el mismo mapa de
  recargas largas que el combate y la forja: antes estaba en memoria con `os.clock()`, así que reconectar o cambiar
  de servidor lo reiniciaba. Ahora que cambiar de bando es gratis, es el único freno que queda, y un freno que se
  saltea reconectando no es un freno.
- En la Guerra, Rojos y Azules juegan para su reino; los Neutrales se reparten para emparejar los equipos y, al aportar,
  quedan en ese bando.
- Las curas de área y en un aliado no alcanzan a jugadores del bando rival. Un Neutral tampoco puede curar ni
  potenciar a un jugador que está en contexto PvP (sería intocable y decisivo a la vez).
- El daño en el tiempo entre jugadores se corta si dejan de poder pelear (por ejemplo, si la víctima sale de la zona).
- En la Guerra no se puede atacar ni convertir a un compañero de equipo.
- Dentro de una [arena clasificatoria](arenas.md) manda la partida y no el bando: ahí pelean hasta dos del mismo
  color o dos Neutrales, y solo contra el lado rival de esa partida. Fuera de la arena, nada cambia.

## Equipos de Roblox

Cada facción tiene su `Team` (19/12, `FaccionesManager`): **Neutral** (White), **Rojo** (Really red) y **Azul**
(Really blue), los tres sin autoasignar. El jugador entra al de su facción cuando carga su perfil y cambia de equipo
cuando cambia de bando, así la lista de jugadores muestra a qué facción pertenece cada uno.

En un place con la Guerra de Arquitectos el jugador juega en «Reino Azul» o «Reino Rojo»: la Guerra lo toma prestado
y, cuando lo suelta (por ejemplo, con «Ignorar Guerra»), vuelve al equipo de su facción **actual**. Antes quedaba
sin equipo.

Los equipos no deciden el PvP: lo decide la facción del perfil. La única regla que mira equipos es la de no pegarle
a un compañero de la Guerra, y solo entre dos que estén jugando la partida. La tabla completa está congelada en
`tests/facciones.spec.luau`.

`Teams.Neutral` (el equipo), `Player.Neutral` (sin equipo, propiedad de Roblox; con facción queda en false) y
`SpawnLocation.Neutral` (cualquier equipo puede aparecer ahí) son tres cosas distintas. Como no hay spawns por color
de facción, todos aparecen en los `SpawnLocation` neutrales: el autodiagnóstico avisa si no hay ninguno, y también
si falta alguno de los tres equipos.

Módulos: `Systems/BandoManager` (reglas, arena de prueba, remote `BandoElegir`), `Systems/FaccionesManager` (los
equipos) y `CombatManager`
(`puedeAtacar`, `enemigosEnRadio`, `aliadosEnRadio`; convierte al Neutral al concretar el ataque).

## Panel Personaje

Botón **Personaje** (a la izquierda, debajo del chat):

- **Clase**: abre el selector. En modo de pruebas se cambia libremente; fuera de pruebas, solo la primera vez.
- **Bando**: Neutral, Rojo o Azul, con el actual marcado y una ayuda que explica las reglas.
- **Género**: *Mi avatar* (sin cambios), *Masculino* o *Femenino*. Lo aplica `AparienciaManager` con
  `HumanoidDescription` (proporciones de `AparienciaConfig`; ahí se pueden poner ids de partes del Catálogo).
- **Chat**: posición (izquierda/derecha), tamaño (chico/normal/grande) y mostrar/minimizar, sobre la ventana de chat
  de Roblox (`ChatWindowConfiguration`).

Todo se guarda en `DatosJugador.Ajustes` con el remote `GuardarAjuste`, que valida clave y valor contra una lista
cerrada.

## Aura de bando

Cada jugador tiene un anillo de luz en el piso del color de su bando
(`GameConfig.Bandos.Colores`: blanco, rojo y azul). Lo dibuja cada cliente para todos los jugadores
(`AuraBando.client.luau`), así lo ven todos sin tráfico de red. El anillo son
24 tramos de neón, y cada uno se apoya donde pega un rayo hacia abajo, así
sigue rampas, escalones y terreno. No se dibuja para jugadores muertos, a más de
150 studs, ni para un pícaro invisible (salvo el tuyo).
