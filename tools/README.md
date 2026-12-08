# Herramientas

Todo lo de esta carpeta corre **en tu máquina**, sin servicios externos ni cuentas pagas.

## Una sola orden

```bash
./tools/verificar.sh
```

Eso corre, en orden: formato (StyLua), tipos estrictos (luau-lsp), lint (selene), las reglas estáticas (con su autoprueba), las
pruebas de reglas puras y la comprobación de que los documentos generados estén al día. Termina con
`Todo verificado.` o con la lista de lo que falló.

Variantes:

| | |
| --- | --- |
| `./tools/verificar.sh --formatear` | además reescribe los archivos mal formateados |
| `./tools/verificar.sh --rapido` | saltea las pruebas que necesitan el intérprete `luau` |

Si falta una herramienta, el paso se **saltea con aviso** y el resumen final dice que la verificación quedó
incompleta. Un paso salteado nunca se cuenta como aprobado: eso era justo el problema de antes, cuando el portón de
calidad vivía fuera del repo y no había manera de saber si había corrido.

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
| `globalTypes.d.luau` | definiciones de la API de Roblox para luau-lsp, **incluidas en el repo** para que el chequeo de tipos funcione sin red |
| `roblox_min.yml` | biblioteca mínima de selene, respaldo para cuando no hay red. Cobertura menor: no conoce la API de Roblox, y el script lo avisa cuando la usa |
| `gensourcemap.py` | genera `sourcemap.json` sin Rojo. Es un respaldo: si Rojo está, se usa Rojo, que es la fuente de verdad del árbol |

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
