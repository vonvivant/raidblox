# Bardo y Bufón

Clase jugable de 30 habilidades: *Juglar del Caos / Maestro de las Artes
Escénicas*. Canta para proteger a su Party, baila para potenciarla, debilita
al enemigo como Bufón y pega con daño físico o mágico según el arma.

**Estado: Implementado sin verificar. NO-GO para producción.** Nada de esto
se probó en Roblox Studio ni con dos clientes. Ver §6 (estado por habilidad)
y §8 (guion de Studio, sin ejecutar).

Fuente: `RAIDBLOX_BARDO_BUFON_PROMPT_MAESTRO_INTEGRADO_V2.md` (12/12). Su
tabla I.3A (Cantos DEFENSIVOS, Bailes OFENSIVOS, mixtos físico/mágico)
reemplaza los nombres y efectos de los 14 Cantos/Bailes del catálogo
original; las otras 16 habilidades conservan los del original.

## 1. Reglas que no se negocian

- **Los 14 Cantos y Bailes son buffs de Party de exactamente 120 s**
  (`BardoBufonConfig.Balance.DuracionBuff`). No son auras permanentes ni se
  renuevan por estar cerca, por cambiar de postura, de barra o de arma.
- **La duración no es la recarga.** Cat I 2–3 s; Cat II 120 s; Cat III
  600 s; Cat IV 1200 s, exactas (`RecargaExacta`: ni talentos ni prisa).
- Cantos = defensa (4 mágicos + 3 físicos). Bailes = ataque (3 mágicos + 4
  físicos). La afinidad del buff la decide la tabla, no el nombre de la clase
  del receptor.
- El cliente no elige receptores, porcentajes, duración, escuela del arma,
  daño ni crítico. Pide habilidad, objetivo y postura; el servidor decide.

## 2. Catálogo

Orden fijo: `Numero` = número del SkillId (`BARDO_001`…`BARDO_030`) y es el
índice que viaja por la red. Los ids internos están en
`BardoBufonConfig.luau`; la prueba `tests/bardo-catalogo.spec.luau` los
compara con el documento.

| N.º | Id | Pilar | Cat. | Recarga | Qué hace (valores iniciales) |
| ---: | --- | --- | ---: | ---: | --- |
| 1 | `BaladaBastionArcano` | Canto · mágico | I | 3 s | +20 % defensa mágica, 120 s |
| 2 | `HimnoMuroBronce` | Canto · físico | I | 3 s | +20 % defensa física, 120 s |
| 3 | `DanzaFilo` | Baile · físico | I | 3 s | +15 % ataque físico, 120 s |
| 4 | `ZapateoChispas` | Baile · mágico | I | 3 s | +15 % ataque mágico, 120 s |
| 5 | `BurlaDesconcertante` | Bufón | I | 3 s | −15 % precisión efectiva, 6 s |
| 6 | `ZancadillaGrotesca` | Bufón | I | 3 s | −30 % movimiento, 4 s |
| 7 | `AcordeAsalto` | Daño | I | 2 s | golpe directo adaptativo |
| 8 | `MalabarismoOfensivo` | Daño | I | 2,5 s | tres objetos rápidos adaptativos |
| 9 | `AriaRefugioAstral` | Canto · mágico | II | 120 s | +30 % defensa mágica, 120 s |
| 10 | `SinfoniaGuardianHierro` | Canto · físico | II | 120 s | +35 % defensa física, +20 % resistencia al empuje, 120 s |
| 11 | `DanzaBerserker` | Baile · físico | II | 120 s | +30 % ataque físico, +20 % velocidad de ataque, 120 s |
| 12 | `BalletConjuroAcelerado` | Baile · mágico | II | 120 s | +30 % ataque mágico, +20 % velocidad de casteo, 120 s |
| 13 | `RisaSardonica` | Bufón | II | 120 s | +20 % daño recibido (élite, jefe o jugador), 8 s |
| 14 | `ImitacionBurlesca` | Bufón | II | 120 s | silencio de habilidades mágicas/verbales, 4 s |
| 15 | `OndasChoqueSonicas` | Daño | II | 120 s | cono adaptativo |
| 16 | `CorteArmonico` | Daño | II | 120 s | golpe adaptativo, crítico seguro si hay debuff del Bufón |
| 17 | `CantoArchimagoProtector` | Canto · mágico | III | 600 s | ×2 regeneración de maná, −15 % daño mágico recibido, 120 s |
| 18 | `DanzaDiosGuerra` | Baile · físico | III | 600 s | ×2 cadencia física, +15 pp crítico físico, 120 s |
| 19 | `BromaMacabra` | Bufón | III | 600 s | defensas al 50 %, 10 s |
| 20 | `FintaHumillante` | Bufón | III | 600 s | anula el próximo crítico garantizado |
| 21 | `ConciertoRuina` | Daño | III | 600 s | área adaptativa de 12 studs |
| 22 | `DanzaCuchillosAcordes` | Daño | III | 600 s | cinco golpes rápidos adaptativos |
| 23 | `OdaCorazonMontana` | Canto · físico | III | 600 s | escudo SOLO físico (25 % vida máx.) + 1 % vida cada 5 s, 120 s |
| 24 | `ZapateoArcanista` | Baile · mágico | III | 600 s | +15 pp crítico mágico, −20 % maná, −10 % recarga de hechizos no exactos, 120 s |
| 25 | `SinfoniaCelestialGranJuglar` | Canto · mágico | IV | 1200 s | +20 % vida máx. y escudo SOLO mágico (25 %), 120 s |
| 26 | `BalletEpicoHorda` | Baile · físico | IV | 1200 s | +50 % daño físico infligido, 120 s |
| 27 | `BanqueteBufon` | Bufón | IV | 1200 s | bloquea acciones, defensas y curas 6 s (matriz por rango) |
| 28 | `CaosAbsolutoJuglar` | Bufón · área | IV | 1200 s | zona de 25 studs, 8 s |
| 29 | `GranFinale` | Daño | IV | 1200 s | descarga lineal x4 adaptativa |
| 30 | `DanzaMuerteAcordes` | Daño | IV | 1200 s | canal de 6 s + vulnerabilidad posterior |

Las versiones viejas de 017/025/026 (crítico mágico, maná cero, casteo
instantáneo, inmunidad a control, daño maximizado) **no existen** en el
código: la prueba de catálogo exige que cada eje sea uno de la I.3A.

## 5. Balance provisional

Fijo por el maestro: 120 s de buff, recargas 2–3/120/600/1200, 25 % de vida
máxima de los escudos, radios 12 y 25, canal de 6 s, duraciones de los
debuffs. Todo lo demás de `BardoBufonConfig.Balance`, los porcentajes de la
I.3A, los costos de maná, los daños y las estadísticas de la clase son
**provisionales**, a ajustar con pruebas de balance.

- `Balance.RadioBuffParty` = 35 studs: el maestro no da radio; no es un
  valor original.
- Afinidad de cada clase para recibir buffs: `BardoBufonConfig.AfinidadClase`.
  Los híbridos (Druida, el propio Bardo) usan el arma principal validada
  (`AfinidadArma`); sin arma o con el arma rota no reciben (regla
  conservadora: nunca reciben las dos afinidades).

## 6. Estado por habilidad

<!-- estado-bardo:inicio -->
| N.º | Id | Estado | Detalle |
| ---: | --- | --- | --- |
| 1 | `BaladaBastionArcano` | Pendiente | BARDO_001, hito C |
| 2 | `HimnoMuroBronce` | Pendiente | BARDO_002, hito C |
| 3 | `DanzaFilo` | Pendiente | BARDO_003, hito D |
| 4 | `ZapateoChispas` | Pendiente | BARDO_004, hito D |
| 5 | `BurlaDesconcertante` | Pendiente | BARDO_005, hito E |
| 6 | `ZancadillaGrotesca` | Pendiente | BARDO_006, hito E |
| 7 | `AcordeAsalto` | Pendiente | BARDO_007, hito G |
| 8 | `MalabarismoOfensivo` | Pendiente | BARDO_008, hito G |
| 9 | `AriaRefugioAstral` | Pendiente | BARDO_009, hito C |
| 10 | `SinfoniaGuardianHierro` | Pendiente | BARDO_010, hito C |
| 11 | `DanzaBerserker` | Pendiente | BARDO_011, hito D |
| 12 | `BalletConjuroAcelerado` | Pendiente | BARDO_012, hito D |
| 13 | `RisaSardonica` | Pendiente | BARDO_013, hito E |
| 14 | `ImitacionBurlesca` | Pendiente | BARDO_014, hito E |
| 15 | `OndasChoqueSonicas` | Pendiente | BARDO_015, hito G |
| 16 | `CorteArmonico` | Pendiente | BARDO_016, hito G |
| 17 | `CantoArchimagoProtector` | Pendiente | BARDO_017, hito C |
| 18 | `DanzaDiosGuerra` | Pendiente | BARDO_018, hito D |
| 19 | `BromaMacabra` | Pendiente | BARDO_019, hito E |
| 20 | `FintaHumillante` | Pendiente | BARDO_020, hito E |
| 21 | `ConciertoRuina` | Pendiente | BARDO_021, hito G |
| 22 | `DanzaCuchillosAcordes` | Pendiente | BARDO_022, hito G |
| 23 | `OdaCorazonMontana` | Pendiente | BARDO_023, hito C |
| 24 | `ZapateoArcanista` | Pendiente | BARDO_024, hito D |
| 25 | `SinfoniaCelestialGranJuglar` | Pendiente | BARDO_025, hito C |
| 26 | `BalletEpicoHorda` | Pendiente | BARDO_026, hito D |
| 27 | `BanqueteBufon` | Pendiente | BARDO_027, hito F |
| 28 | `CaosAbsolutoJuglar` | Pendiente | BARDO_028, hito F |
| 29 | `GranFinale` | Pendiente | BARDO_029, hito G |
| 30 | `DanzaMuerteAcordes` | Pendiente | BARDO_030, hito G |
<!-- estado-bardo:fin -->

«Pendiente» = el servidor la rechaza con su motivo antes de cobrar maná o
recarga (`Deshabilitada`). Una prueba estática compara esta tabla con
`PENDIENTES` del config.
