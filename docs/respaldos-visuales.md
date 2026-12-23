# Respaldos del trabajo visual

El riesgo más grande del proyecto hoy no es un bug: es que **el mapa, el terreno, los modelos y los materiales
existen en un solo archivo `.rbxl` que no está en control de versiones**. `.gitignore` excluye `*.rbxl` y `*.rbxlx`,
y con razón —son binarios enormes que harían el repo impracticable—, pero eso deja todo el trabajo de diseño sin
red de la que el repo sí tiene.

Esto no lo puedo hacer yo: no tengo acceso a tu archivo ni a tu Studio. Es un procedimiento tuyo, y por eso está
escrito acá en vez de automatizado.

---

## Qué está en riesgo y qué no

| Qué | Dónde vive | ¿Respaldado hoy? |
| --- | --- | --- |
| Todo el software (155 archivos Luau) | el repo de git | **sí**, con historial completo |
| Mapa, terreno, modelos, posiciones | el `.rbxl` local + versiones del place en Roblox | **parcialmente** |
| MaterialVariant (PiedraCastillo y los que vengan) | el `.rbxl` local + el place publicado | **parcialmente** |
| Texturas e imágenes subidas | la cuenta de Roblox (asset ids) | sí, mientras la cuenta exista |

"Parcialmente" significa: el historial de versiones del place en Roblox te cubre si publicás seguido y si el
problema es "rompí algo ayer". No te cubre si el problema es una cuenta suspendida, un borrado accidental de la
experiencia, o que querés volver a una versión de hace tres meses y Roblox ya rotó el historial.

---

## Las tres capas, de la más barata a la más completa

### Capa 1 — Publicar seguido (lo que ya hacés)

Cada vez que publicás, Roblox guarda una versión del place. En el Creator Hub, en la experiencia → *Versiones*,
podés volver a cualquiera. **Es gratis y ya está funcionando.** La única disciplina que agrega valor: publicar
también cuando el software no cambió pero el mapa sí, para que el historial tenga la versión visual.

Limitación: el historial lo administra Roblox, no vos.

### Capa 2 — Exportar las áreas terminadas como `.rbxmx` al repo

Cuando una zona, un edificio o un conjunto de modelos queda terminado:

1. En Studio, seleccioná el Model o la carpeta en el Explorador.
2. Clic derecho → **Guardar en archivo…** (*Save to File…*), elegí formato `.rbxmx`.
3. Guardalo en `assets/mundo/` dentro de la carpeta del repo, con un nombre que diga qué es:
   `assets/mundo/ciudad-principal-plaza.rbxmx`.
4. `git add assets/mundo/ && git commit -m "Respaldo visual: plaza de la Ciudad Principal"` y `git push`.

`.rbxmx` es **XML**, no binario: git lo versiona bien y se puede diffear. Un edificio pesa unos cientos de KB; un
terreno completo no se exporta así, pero un terreno completo tampoco es lo que se pierde por accidente.

> **Corregido el 05/12.** La primera versión de este documento decía que `.rbxmx` no estaba en el `.gitignore`, y
> estaba: la regla `*.rbxmx` lo ignoraba junto con los binarios. O sea que el `git add assets/mundo/` de abajo
> **no habría agregado nada, en silencio**, y vos habrías quedado creyendo que tenías respaldos. Ahora hay dos
> excepciones explícitas (`!assets/mundo/**/*.rbxmx` y las plantillas) y lo verifiqué con `git check-ignore`. Los
> `.rbxl` siguen ignorados, que es correcto.

Después de agregar un respaldo, conviene confirmarlo: `git status` tiene que listar el archivo. Si no aparece,
algo lo está ignorando y conviene avisarme antes de seguir.

Qué te da esta capa: historial propio, en tu repo, independiente de Roblox, por pedazo de mundo. Si mañana borrás
la plaza sin querer, la recuperás arrastrando el `.rbxmx` de vuelta al Explorador.

**Esto es lo que recomiendo y es la prioridad.** La carpeta `assets/mundo/` ya está creada con su propio README.

### Capa 3 — Copia del `.rbxl` completo, fuera del repo

Una vez por hito (no por sesión): *Archivo → Guardar como…* a una carpeta sincronizada con OneDrive, Google Drive
o un disco externo, con fecha en el nombre: `RaidBlox-2026-12-05.rbxl`.

Fuera del repo porque un `.rbxl` de un mundo real pesa decenas o cientos de MB y git no perdona eso: cada guardado
sería una copia completa y el repo crecería sin techo.

---

## Qué NO hacer

- **No agregues `*.rbxl` al repo** "por las dudas". El `.gitignore` está bien como está. Un repo con cien versiones
  de un binario de 200 MB deja de poder clonarse.
- **No confíes solo en el autoguardado de Studio.** Es para recuperarse de un cierre inesperado, no un respaldo:
  se sobreescribe y vive en la misma máquina.
- **No respaldes el `.rbxl` como única capa.** Si solo tenés eso y el archivo se corrompe, no hay nada parcial que
  rescatar. Las tres capas son tres puntos de fallo independientes, que es de lo que se trata.

---

## Antes de cada sesión de software mía

Esto es lo que más protege tu trabajo, y es una sola cosa: **publicá antes de hacer `git pull`.**

Rojo sincroniza software sobre tu place abierto. Si algo sale mal en esa sincronización, la versión publicada de
Roblox es el punto al que volvés, y querés que ya tenga tu último trabajo visual adentro. El software, en cambio,
siempre se recupera del repo.

Ninguna sincronización de Rojo puede tocar hoy el Workspace, el Terrain, el Lighting ni el MaterialService: esos
servicios no figuran en `default.project.json` y están fuera de su alcance. Los dos riesgos que **sí** existen
están explicados en [rojo-sincronizacion.md](rojo-sincronizacion.md) y todavía no se corrigieron, porque pediste
no tocar la configuración de Rojo hasta aprobarla.
