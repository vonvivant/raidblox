# Modelos provisionales y reemplazo visual

**Propuesto, pendiente de tu aprobación. No hay ningún placeholder entregado todavía.**

Esto responde a la excepción que autorizaste: que yo construya modelos funcionales provisionales para poder probar
el software sin esperar el arte. Con dos condiciones que son el eje de todo el diseño: **tenés que poder abrirlos y
editarlos en Studio**, y **tus modelos definitivos tienen prioridad y el software no los puede sobrescribir.**

---

## 0. Lo que ya está resuelto por cómo está escrito el código

Buena noticia antes del plan, porque cambia el tamaño del trabajo.

**La separación entre lo funcional y lo visual ya existe en los enemigos.** Verificado: `EnemyManager.Crear(modelo,
params)` recibe un modelo y guarda todo lo funcional —estadísticas, IA, amenaza, aportes, facción, botín— en una
tabla del servidor indexada por ese modelo. El modelo es solo el cuerpo. Y lo que el software le toca es poquísimo:
`Humanoid`, `HumanoidRootPart` o `PrimaryPart`, `DisplayName`, `WalkSpeed` y la escala.

Eso significa que **reemplazar el rig completo ya funciona**, no solo cambiar un MeshPart: mientras el modelo traiga
un `Humanoid` y una raíz, el software no mira nada de su interior. No hay que rediseñar nada; hay que agregar un
paso de búsqueda antes de crear el modelo procedural.

Hoy `crearModelo` llama a `Players:CreateHumanoidModelFromDescription` con un color, y si eso falla arma una figura
simple. O sea que ya hay un rig R15 de verdad: el placeholder no arranca de cero.

---

## 1. Dónde viven los modelos

Dos carpetas con dueños distintos. Esto es lo que garantiza que Rojo no pueda borrar tu trabajo.

```
ReplicatedStorage/
├── Plantillas/              ← MÍA. Viene del repo, Rojo la maneja y la sobrescribe.
│   ├── NPC/                   No editar acá: el próximo sync lo deshace.
│   ├── MOB/
│   ├── BOSS/
│   └── OBJETO/
│
└── ModelosRaidBlox/         ← TUYA. Fuera del proyecto de Rojo: Rojo no la conoce.
    ├── NPC/                   Acá ponés los modelos definitivos.
    ├── MOB/                   Tienen PRIORIDAD sobre Plantillas.
    ├── BOSS/
    └── OBJETO/
```

El orden de búsqueda del software, para cada id lógico:

1. `ModelosRaidBlox/<categoria>/<IdLogico>` → **si está, usa ese y no mira más.**
2. `Plantillas/<categoria>/<IdLogico>` → el placeholder que entregué yo.
3. El modelo procedural de hoy, como último recurso.

Por qué dos carpetas y no una: si fueran la misma y vos reemplazaras un placeholder con su mismo nombre, el próximo
`rojo serve` lo volvería a escribir encima, porque ese archivo lo maneja Rojo. Con carpetas separadas no hay
colisión posible: **Rojo no tiene ninguna ruta a `ModelosRaidBlox`.**

`ReplicatedStorage.CustomizableItems` ya funciona con la variante suave de esto (`$ignoreUnknownInstances: true`,
que protege lo que agregás pero no lo que reemplazás). Para los modelos conviene la separación completa.

### Formato de los placeholders en el repo

`.rbxmx`, no `.rbxm`. <cite index="19-1">Rojo soporta modelos binarios (`.rbxm`) y XML (`.rbxmx`) generados por
Roblox Studio u otra herramienta</cite>, pero <cite index="27-1">el soporte de `rbxmx` es muy bueno, mientras el de
`rbxm` todavía es temprano, con fallas y le faltan funciones</cite>. Y como `.rbxmx` es XML, git lo versiona y se
puede diffear, igual que los respaldos de [respaldos-visuales.md](respaldos-visuales.md).

Irían en `src/ReplicatedStorage/Plantillas/<CATEGORIA>/<IdLogico>.rbxmx`, y Rojo los convierte en Models.

---

## 2. Qué tiene que tener un modelo para que el software lo acepte

El contrato, igual para un placeholder mío y para tu modelo definitivo:

| Requisito | Por qué |
| --- | --- |
| Ser un `Model` | el software lo clona y lo parenta |
| Tener `Humanoid` | de ahí salen vida, velocidad y muerte |
| Tener `PrimaryPart` **o** un hijo `HumanoidRootPart` | es la posición; sin eso no se registra |
| **Ningún script adentro** (`Script`, `LocalScript`, `ModuleScript`) | tu punto 4.9: nada de código no auditado |
| Nombre de la instancia = el id lógico | es cómo lo encuentra la búsqueda de arriba |
| Atributo `Visual` | `"Placeholder"`, `"Provisional"` o `"Definitivo"` |
| Atributo `EscalaFijada` (opcional) | `true` = "este modelo ya tiene el tamaño que quiero, no lo escales" |

Sobre el script: el cargador **rechaza** el modelo y lo avisa en el log, en lugar de borrarle los scripts en
silencio. Borrar sería modificar tu trabajo sin permiso; rechazar te dice qué arreglar.

Sobre `EscalaFijada`: hoy el software hace `modelo:ScaleTo(params.Escala)` con el valor de la config. Sobre un
modelo tuyo eso sería el software cambiando tu arte, que es justo lo que pediste que no pase. Con ese atributo en
`true`, no lo toca.

---

## 3. Cómo reemplazar la apariencia (el procedimiento)

Lo escribo como te lo voy a entregar en cada tarea, asumiendo que estás aprendiendo Studio. Esto es un **borrador
del procedimiento**: todavía no hay placeholders, así que no hay nada que reemplazar.

**Objetivo:** cambiar el aspecto del Lobo sin perder sus estadísticas, su IA ni su botín.

1. En Studio, con Rojo conectado, abrí el **Explorador** (si no lo ves: pestaña *Vista* → *Explorador*).
2. Buscá `ReplicatedStorage` → `Plantillas` → `MOB` → `Lobo`. Ése es mi placeholder.
3. **No lo edites.** Hacé clic derecho → *Copiar*.
4. Si no existe, creá a mano: `ReplicatedStorage` → clic derecho → *Insertar objeto* → `Folder`, nombre
   `ModelosRaidBlox`. Adentro, otra `Folder` llamada `MOB`.
5. Clic derecho en `MOB` → *Pegar en*. Ahora tenés tu propia copia, que Rojo nunca va a tocar.
6. Reemplazá su apariencia: podés cambiarle las partes, el mesh, los colores, o **borrar todo adentro y pegar tu
   rig completo**. Lo único que tiene que quedar: un `Humanoid` y un `HumanoidRootPart` (o `PrimaryPart`).
7. Verificá que el `Model` se siga llamando exactamente `Lobo`, y que no haya ningún script adentro.
8. En *Propiedades*, abajo, sección **Atributos**: poné `Visual` = `Definitivo`. Si tu modelo ya tiene el tamaño
   correcto, agregá `EscalaFijada` = `true`.
9. Guardá el place y dale *Play*. En el log tiene que aparecer que el lobo salió de `ModelosRaidBlox`.
10. **Importante:** `ModelosRaidBlox` vive en el place, no en el repo. Respaldalo según
    [respaldos-visuales.md](respaldos-visuales.md) — exportá la carpeta como `.rbxmx` a `assets/mundo/`.

### Cómo verifica el software que lo reconoció

El informe de arranque va a imprimir, por categoría, de dónde salió cada modelo:

```
[Modelos] MOB/Lobo: ModelosRaidBlox (Definitivo)
[Modelos] MOB/Goblin: Plantillas (Placeholder)
[Modelos] BOSS/Guardian: procedural (no hay modelo)
[Modelos] MOB/Oso: RECHAZADO — tiene un Script adentro
```

Esa línea es el "validar que el software reconozca el modelo definitivo" de tu punto 4.7, y no requiere que
confíes en mi palabra: lo dice el juego.

---

## 4. Catálogo de placeholders

**Vacío.** No hay ninguno entregado. Cuando apruebes, el orden que propongo —de lo que más desbloquea pruebas a lo
que menos— es:

| Prioridad | Categoría | Qué | Por qué primero |
| --- | --- | --- | --- |
| 1 | MOB | los 3 enemigos del inventario | sin enemigos no se puede probar nada de combate |
| 2 | BOSS | los 2 jefes de mundo | el jefe es lo que más sistemas cruza (amenaza, fases, botín, recompensa) |
| 3 | NPC | 3 o 4 oficios representativos, no los 39 | con cuatro se prueba el patrón entero |
| 4 | OBJETO | nodo, estación, cofre, portal | hoy son partes sueltas; un modelo mínimo hace la prueba más legible |

Cuando haya placeholders, esta tabla pasa a listar cada uno con su id lógico, su estado visual y si ya tiene un
modelo definitivo tuyo. Y se va a generar desde el código y el mundo, no a mano: tu punto 13.

---

## 5. Lo que este diseño NO hace, a propósito

- **No coloca nada en tus mapas.** El software clona modelos desde `ReplicatedStorage` cuando un marcador tuyo o
  una config se lo pide. Nunca decide una posición.
- **No crea carpetas en el place publicado.** La carpeta `ModelosRaidBlox` la creás vos, en el paso 4. Si no
  existe, el software usa el placeholder y lo dice en el log; no la crea por su cuenta.
- **No modifica un modelo marcado `Definitivo`**, más allá de leer su `Humanoid` y su raíz. Sin escala, sin
  recolorear, sin reemplazar partes.
- **No borra scripts de tus modelos.** Los rechaza y avisa.
