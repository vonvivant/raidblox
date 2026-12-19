# Herramientas

Todo lo de esta carpeta corre **en tu máquina**, sin servicios externos ni cuentas pagas.

## Una sola orden

```bash
./tools/verificar.sh
```

Eso corre, en orden: versiones contra `rokit.toml`, formato (StyLua), tipos estrictos (luau-lsp), lint (selene), las
reglas estáticas (con su autoprueba), la autoprueba del propio verificador, las pruebas de reglas puras y la
comprobación de que los documentos generados estén al día.

### Resultado

| Resultado | Código | Cuándo |
| --- | --- | --- |
| `RESULTADO: APROBADO` | 0 | todos los pasos obligatorios corrieron y pasaron |
| `RESULTADO: FALLIDO` | 1 | algún paso terminó con código distinto de cero, dio hallazgos o una salida inconsistente |
| `RESULTADO: INCOMPLETO` | 3 | nada falló, pero algún paso no corrió (falta una herramienta, `--rapido`), corrió con otra versión que la de `rokit.toml` o no dejó un resumen legible |

Cada paso se juzga por su **código de salida y** por su resumen legible por máquina (`RESULTADO_ESTATICAS`,
`RESULTADO_PRUEBAS`, `RESULTADO_AUTOPRUEBA_VERIFICADOR`), nunca solo buscando un texto. Hasta el 09/12 el paso de
pruebas buscaba «0 fallas», que también aparece dentro de «10 fallas», y un paso salteado terminaba con código 0.
Las pruebas puras exigen además que cada archivo `.spec.luau` registre al menos una prueba: un archivo vacío o que
falla al cargar es una falla.

**Lint:** sin red, selene no puede bajar la API de Roblox y usa `roblox_min.yml`. Ese resultado se informa como
«biblioteca MÍNIMA (sin la API de Roblox)» en un aviso aparte; con `--exigir-api-completa` cuenta como INCOMPLETO.
**luau** (el intérprete de las pruebas puras) no está en `rokit.toml`: su versión no se compara y se avisa.

**Autoprueba del verificador** (`tests/autoprueba_verificar.py`): arma un repositorio de juguete con stubs de cada
herramienta y de cada script, simula que cada uno falla, falta, miente en su salida o tiene otra versión, y exige el
resultado correcto. También comprueba que `publicar.sh` no commitea ni empuja si la verificación no sale APROBADO,
ni cuando el remoto tiene commits nuevos.

Variantes:

| | |
| --- | --- |
| `./tools/verificar.sh --formatear` | además reescribe los archivos mal formateados (y después los revisa) |
| `./tools/verificar.sh --rapido` | saltea las pruebas puras: el resultado queda INCOMPLETO |
| `./tools/verificar.sh --exigir-api-completa` | el lint con la biblioteca mínima cuenta como INCOMPLETO |

## Commitear y empujar

```bash
./tools/publicar.sh -m "mensaje"     # o -F archivo-con-el-mensaje
```

Commitea todo el árbol y empuja a `fase-4-economia` **solo** si: la rama es esa, hay cambios, el HEAD local es igual
al remoto (no pisa cambios de otro) y `verificar.sh` sale APROBADO. FALLIDO, INCOMPLETO o cualquier otro código lo
detienen sin commit. Después del push comprueba que el remoto quedó en el commit nuevo. No fusiona ni publica.

Además, `tools/hooks/pre-push` corre la verificación antes de cualquier `git push` y lo cancela si no sale APROBADO
(o si hay cambios sin commitear). Se activa una vez por clon:

```bash
git config core.hooksPath tools/hooks
```

**Excepciones:** no hay opción para saltear la verificación. Si el dueño autoriza por escrito publicar con un
resultado INCOMPLETO (por ejemplo, sin `luau` en una máquina), se hace a mano y se deja constancia del motivo y de
la autorización en `CHANGELOG.md`.

## Instalación en Windows

1. **Git Bash** — viene con [Git para Windows](https://git-scm.com/download/win). Es la consola desde la que se
   corre `./tools/verificar.sh`. En la carpeta del repo: clic derecho → *Git Bash Here*.
2. **rokit** — el instalador de herramientas: https://github.com/rojo-rbx/rokit. Una vez instalado, parado en la
   carpeta del repo:

   ```bash
   rokit install
   ```

   Eso baja Rojo, StyLua, selene y luau-lsp en las versiones exactas de `rokit.toml`. Tu `rojo.exe` suelto en la
   carpeta sigue funcionando igual; rokit no lo toca.
3. **luau** (opcional, para las pruebas de reglas puras) — un único ejecutable de
   https://github.com/luau-lang/luau/releases. Ponelo en el PATH o en la carpeta del repo. Sin él, las pruebas
   se saltean y el resto corre igual.
4. **Python 3** (opcional, para las reglas estáticas y los documentos generados) —
   https://www.python.org/downloads/. Marcá "Add python.exe to PATH" en el instalador.

Con solo el punto 1 y el 2 ya tenés formato, tipos y lint, que es donde se atrapan la mayoría de los errores.

## Qué hay acá

| Archivo | Para qué |
| --- | --- |
| `verificar.sh` | el portón de calidad: lo único que hace falta recordar |
| `publicar.sh` | commit + push solo con verificación APROBADO |
| `hooks/pre-push` | cancela el push si la verificación no sale APROBADO |
| `globalTypes.d.luau` | definiciones de la API de Roblox para luau-lsp, **incluidas en el repo** para que el chequeo de tipos funcione sin red |
| `roblox_min.yml` | biblioteca mínima de selene, respaldo para cuando no hay red. Cobertura menor: no conoce la API de Roblox, y el script lo avisa cuando la usa |
| `gensourcemap.py` | genera `sourcemap.json` sin Rojo. Es un respaldo: si Rojo está, se usa Rojo, que es la fuente de verdad del árbol |
| `estado.sh` | genera `docs/estado-git.md` (rama, commit, remoto, PR, sello) desde git. Lo corre `verificar.sh`; el archivo no se commitea |
| `sellar-version.sh` | escribe el commit actual en `Version.luau` antes de sincronizar y publicar (`--limpiar` lo vuelve a `sin-sellar`) |
| `importar-inventario.py` | trae al repo la salida del auditor del Workspace de Studio (`docs/inventario-workspace.md`) |
| `qa-studio/` | QA dentro de Roblox Studio, en Windows: suites automáticas del Paladín con un jugador (`ejecutar.ps1`, sin clics) y con cinco (`ejecutar-multi.ps1`, un clic). Arma un place aparte con Rojo y nunca toca el publicado. Ver [qa-studio/README.md](qa-studio/README.md) |

### Mantenimiento

`globalTypes.d.luau` describe la API de Roblox y envejece con cada actualización del motor. Para refrescarlo:

```bash
curl -L -o tools/globalTypes.d.luau \
  https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau
```

Conviene hacerlo cuando luau-lsp empiece a marcar como desconocida una clase o propiedad que sabés que existe.

## Lo que todavía no hay, a propósito

**Integración continua.** Un `.github/workflows/ci.yml` que corra `tools/verificar.sh` en cada push es diez líneas
y GitHub Actions es gratis en repos privados hasta cierto límite de minutos. No está porque pediste no depender de
eso: la verificación local es la obligatoria, y la de CI sería una red de más, no la red. Cuando lo quieras, se
agrega sin cambiar nada de acá.
