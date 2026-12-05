# Auditoría del Workspace: cómo correrla

La herramienta de la **etapa C**. Lee el mundo que armaste en Studio y te dice, objeto por objeto, qué le falta para
que el software lo reconozca y qué nombre técnico le correspondería.

**No modifica nada.** No crea, no renombra, no etiqueta, no mueve, no redimensiona, no borra. Lo único que hace es
leer y escribir en la consola.

---

## Cómo se corre

No hace falta darle Play. Funciona en modo edición, que es lo más seguro: el juego no está corriendo, así que no
hay nada que pueda cambiar de estado mientras mira.

1. Abrí el place en Studio con **Rojo conectado** (`./rojo.exe serve` → *Connect*). Sin eso la herramienta no está
   en el árbol, porque viene del repositorio.
2. Abrí la **barra de comandos**: pestaña *Vista* → **Barra de comandos** (*Command Bar*). Es una línea de texto
   que aparece abajo.
3. Pegá esto y apretá Enter:

   ```lua
   require(game.ServerScriptService.Herramientas.AuditorWorkspace).Correr()
   ```

4. Abrí la **Salida**: pestaña *Vista* → **Salida** (*Output*). Ahí está el informe.

Hay tres variantes, según lo que necesites:

| Comando | Qué imprime |
| --- | --- |
| `.Correr()` | todo: versión, hallazgos, resumen y el CSV |
| `.Validar()` | solo los hallazgos y el resumen, sin el CSV. Más corto para leer |
| `.Inventario()` | solo el CSV, para copiar |

> **Si lo corrés dos veces y no cambia nada:** Studio recuerda el módulo la primera vez que lo pedís
> (`require` guarda en caché). Si editaste el código o sincronizaste una versión nueva, cerrá y abrí el place, o
> desconectá y reconectá Rojo.

## Cómo traer el resultado al repositorio

1. En la Salida, buscá la línea `===RAIDBLOX-INVENTARIO-INICIO===`.
2. Seleccioná desde ahí hasta la línea `===RAIDBLOX-INVENTARIO-FIN:N===` (incluidas las dos), clic derecho →
   *Copiar selección*. Si te resulta más fácil, copiá **toda** la salida: el importador descarta lo que sobra.
3. Pegalo en un archivo de texto, por ejemplo `C:\Users\VonViVant\Desktop\auditoria.txt`.
4. En Git Bash, parado en la carpeta del repo:

   ```bash
   python3 tools/importar-inventario.py /c/Users/VonViVant/Desktop/auditoria.txt
   ```

   Eso genera `docs/inventario-workspace.md`.
5. Commitealo: `git add docs/inventario-workspace.md && git commit -m "Inventario del Workspace del <fecha>"`.

**Si la consola cortó la salida**, el importador lo detecta: la marca de cierre dice cuántos objetos había y él
cuenta cuántos leyó. Si no coinciden, avisa y conviene usar `.Inventario()` solo, que imprime mucho menos.

---

## Qué significa cada hallazgo

| Código | Qué pasa | Cómo se arregla |
| --- | --- | --- |
| `SIN_ATRIBUTO:<clave>` | el objeto tiene la etiqueta pero le falta un atributo obligatorio | *Propiedades* → sección **Atributos** → agregarlo. Los valores válidos están en [inventario-contenido.md](inventario-contenido.md) |
| `ID_INVALIDO:<valor>` | el atributo tiene un valor que no existe en la configuración | corregir el valor, o pedirme que agregue ese id a la config |
| `FACCION_INVALIDA:<valor>` | la facción no es `Rojo`, `Azul` ni `Neutral` | hoy un NPC con `Violeta` da este aviso, y es correcto: ver [plan-migracion-neutral.md](plan-migracion-neutral.md) |
| `CLASE_INCORRECTA:esperaba_X` | la etiqueta va en otra clase de objeto (p. ej. un `Model` etiquetado como nodo, que tiene que ser `BasePart`) | mover la etiqueta a la parte, o cambiar el objeto |
| `SIN_RAIZ` | un `Model` sin `PrimaryPart` ni `HumanoidRootPart` | ponerle `PrimaryPart` en *Propiedades*, o agregarle un `HumanoidRootPart` |
| `SCRIPT_ADENTRO` | hay un script dentro del modelo | sacarlo. La lógica va en el software, que es auditable; un modelo funcional no lleva código |
| `RIG_SIN_ANIMATOR` | el `Humanoid` no tiene un `Animator` | sin eso **no se reproduce ninguna animación**. Insertar un `Animator` dentro del `Humanoid` |
| `RIG_SIN_MOTOR6D` | no hay articulaciones | el modelo se va a deslizar sin animarse. Suele pasar al importar un mesh suelto en vez de un rig |
| `RIG_MOTOR_SUELTO:<nombre>` | un `Motor6D` con `Part0` o `Part1` vacío | reconectarlo, o borrarlo si quedó de más |
| `RIG_ANCLADO` | la parte raíz tiene `Anchored` en true | **no se va a poder mover.** Destildar `Anchored` |
| `RIG_RAIZ_SIN_COLISION` | la raíz tiene `CanCollide` en false | puede atravesar el piso. Revisar si es a propósito |
| `RIG_TIPO_DUDOSO:...` | el `Humanoid` declara un tipo de rig y las partes no se corresponden | un R15 sin `UpperTorso` o un R6 sin `Torso` camina mal |
| `NOMBRE_NO_CONVENCION` | el nombre no sigue la convención | **no rompe nada**: el software no lee `Instance.Name`. Es para que puedas encontrarlo. La columna *Nombre propuesto* dice cuál sería |
| `PLACEHOLDER_PENDIENTE` | el atributo `Visual` dice `Placeholder` o `Provisional` | es un recordatorio, no un error: ese modelo espera el definitivo |
| `ID_DUPLICADO` | dos objetos con la misma etiqueta y el mismo id lógico | puede ser legítimo (tres árboles de roble) o un error. Lo listo para que lo mires |

Y una sección aparte: **etiquetas que ningún sistema conoce**. Si pusiste una etiqueta para organizarte, está bien y
aparece ahí. Si le erraste a una letra de una que sí importa (`NodoRecolección` con acento, digamos), también
aparece ahí, y eso explicaría por qué ese objeto no funciona.

---

## Ejemplo de salida

**Esto es un ejemplo inventado para que veas el formato, no datos reales.** Todavía no corriste la herramienta, así
que `docs/inventario-workspace.md` no existe en el repositorio.

```
========================================
 RaidBlox — auditoría del Workspace
 SOLO LECTURA: no modifica nada
========================================
--- Versión que está corriendo ---
  rama:        fase-4-economia
  commit:      abccdff
  etiqueta:    sin-etiqueta
  sellado:     2026-12-05T20:25Z
  ORIGEN:      sincronización en vivo de Rojo (no es una versión publicada)
  PlaceId:     0
  JobId:       (Studio)
  en Studio:   true
  corriendo:   false
  ModoPruebas: true
  esquema:     v5
  ServerStorage.ModelosRaidBlox: no existe todavía
--- Hallazgos ---
  Workspace.Mapa.Arboles.Part
      SIN_ATRIBUTO:Nodo
      NOMBRE_NO_CONVENCION
  Workspace.Plaza.Herrero
      FACCION_INVALIDA:Violeta
      RIG_SIN_ANIMATOR
      NOMBRE_NO_CONVENCION
--- Resumen ---
  objetos con contrato: 5
  objetos con algo que corregir: 3
  FACCION_INVALIDA: 1
  NOMBRE_NO_CONVENCION: 3
  RIG_SIN_ANIMATOR: 1
  SIN_ATRIBUTO: 1

===RAIDBLOX-INVENTARIO-INICIO===
Ruta;Nombre;Clase;Categoria;IdLogico;Faccion;Etiquetas;Atributos;Scripts;Visual;Problemas;NombrePropuesto
Workspace.Mapa.Arboles.Part;Part;Part;NODE;;;NodoRecoleccion;;;sin_declarar;SIN_ATRIBUTO:Nodo NOMBRE_NO_CONVENCION;NODE_001
Workspace.Plaza.Herrero;Herrero;Model;NPC;Herrero;Violeta;NpcArquetipo NpcServicio;Arquetipo=Herrero Faccion=Violeta;;sin_declarar;FACCION_INVALIDA:Violeta RIG_SIN_ANIMATOR NOMBRE_NO_CONVENCION;NPC_VIOLETA_HERRERO_001
===RAIDBLOX-INVENTARIO-FIN:5===
```

Fijate en `NPC_VIOLETA_HERRERO_001`: el nombre propuesto sale de la facción que el objeto tiene **hoy**. Después de
la migración a Neutral, el mismo NPC propondría `NPC_NEUTRAL_HERRERO_001`. Conviene no renombrar NPC por facción
hasta que esa migración esté hecha, para no hacer el trabajo dos veces.

---

## La sección de versión, y por qué está primera

Un log de F9 no se puede interpretar sin saber qué código lo produjo. El repositorio tiene `main` con las fases 1 y
2, y las demás funcionalidades en ramas de desarrollo: "esto funciona" no significa nada hasta saber qué commit
estaba corriendo.

Por eso el informe arranca con el sello. Y hay dos estados que conviene distinguir:

- **`commit: <sha>`** — el place está corriendo una versión sellada con `./tools/sellar-version.sh`.
- **`commit: sin-sellar`** más la línea `ORIGEN: sincronización en vivo de Rojo` — el place tiene lo que Rojo le
  está pasando en este momento desde tu disco. Sirve para desarrollar; **no sirve para afirmar que algo funciona**,
  porque no hay forma de volver a ese estado exacto.
- **`commit: <sha>+sucio`** — se selló con cambios sin commitear. Lo que corre no coincide con ningún commit.

Para sellar antes de publicar:

```bash
./tools/sellar-version.sh
```

Y una regla que vale para los dos: **no doy por probada una funcionalidad si la versión que corrió no la
contiene.** Si me pasás un log, lo primero que voy a mirar es esa sección.

---

## Lo que esta herramienta NO puede hacer

Vale escribirlo para que no se le pida lo que no da:

- **No prueba que nada funcione.** Lee estructura. Que un rig se anime, que un enemigo camine hacia vos, que una
  habilidad pegue: eso se ve con Play y lo tiene que informar una persona.
- **No lee código.** Cuando encuentra un script adentro de un modelo informa su clase y su nombre, nunca su
  contenido.
- **No mira el perfil de ningún jugador**, ni los DataStores, ni nada que no esté en el Workspace.
- **No arregla nada.** Propone nombres y lista lo que falta; renombrar y etiquetar lo hacés vos.
- **No ve lo que no esté en el Workspace.** Las plantillas de `ReplicatedStorage` y los modelos de `ServerStorage`
  quedan afuera a propósito: esto es un inventario de lo colocado en el mundo.
