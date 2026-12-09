#!/usr/bin/env python3
"""Autoprueba del verificador y del script de publicación.

Arma un repositorio de juguete en una carpeta temporal con una copia de
`tools/verificar.sh` y `tools/publicar.sh`, y reemplaza cada herramienta
(stylua, luau-lsp, selene, rojo, luau) y cada script de pruebas por un stub
que hace lo que diga una variable de entorno. Después simula, uno por uno, que
cada comando falla, no está, miente en su salida o tiene otra versión, y exige
el resultado correcto:

    APROBADO (0) · FALLIDO (1) · INCOMPLETO (3)

También comprueba que `publicar.sh` no commitea ni empuja si la verificación
no sale APROBADO.

No toca el repositorio real. Imprime `RESULTADO_AUTOPRUEBA_VERIFICADOR
casos=N fallas=M` y termina con código distinto de cero si algo no da.
"""
import os
import shutil
import subprocess
import sys
import tempfile

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

STUB_HERRAMIENTA = r"""#!/usr/bin/env bash
# stub de {nombre}: lo controla STUB_{var}_*
if [ "${{1:-}}" = "--version" ]; then
	echo "{nombre} ${{STUB_{var}_VERSION:-{version}}}"
	exit 0
fi
{extra}
printf '%b' "${{STUB_{var}_OUT:-{salida}}}"
exit "${{STUB_{var}_RC:-0}}"
"""

HERRAMIENTAS = {
    # nombre: (variable, versión por defecto, salida por defecto, extra)
    "stylua": ("STYLUA", "2.6.0", "", ""),
    "luau-lsp": ("LSP", "1.70.1", "", ""),
    "selene": (
        "SELENE",
        "0.31.0",
        r"Results:\n0 errors\n0 warnings\n0 parse errors\n",
        # Sin red: el primer intento (sin roblox_min.yml al lado) no consigue la
        # biblioteca; el segundo, en la carpeta temporal con la mínima, sí.
        'if [ "${STUB_SELENE_SIN_RED:-0}" = 1 ] && [ ! -f roblox_min.yml ]; then\n'
        '\techo "Could not collect standard library"; exit 1\nfi',
    ),
    "rojo": (
        "ROJO",
        "7.7.1",
        "",
        'if [ "${1:-}" = "sourcemap" ]; then\n'
        '\twhile [ $# -gt 0 ]; do if [ "$1" = "--output" ]; then echo "{}" > "$2"; fi; shift; done\n'
        '\texit "${STUB_ROJO_RC:-0}"\nfi',
    ),
    "luau": ("LUAU", "0.700.0", "", ""),
}

# Scripts del repo reemplazados por stubs de Python.
STUB_SCRIPT = """import os, sys
sys.stdout.write(os.environ.get("STUB_{var}_OUT", {salida!r}).replace("\\\\n", "\\n"))
sys.exit(int(os.environ.get("STUB_{var}_RC", "0")))
"""

SCRIPTS = {
    "tests/estaticas.py": ("ESTATICAS", "ok regla\nRESULTADO_ESTATICAS reglas=13 fallas=0\n"),
    "tests/autoprueba_estaticas.py": ("AUTOEST", "ok autoprueba de las reglas 7 a 12\n"),
    "tests/autoprueba_verificar.py": ("AUTOVER", "RESULTADO_AUTOPRUEBA_VERIFICADOR casos=1 fallas=0\n"),
    "tests/run.py": (
        "RUN",
        "10 pruebas, 0 fallas\nRESULTADO_PRUEBAS archivos=2 pruebas=10 fallas=0 vacios=0\n",
    ),
    "tests/matriz.py": ("MATRIZ", ""),
    "tests/inventario.py": ("INVENTARIO", ""),
    "tools/gensourcemap.py": ("GENSM", ""),
}


def preparar(base):
    repo = os.path.join(base, "repo")
    os.makedirs(os.path.join(repo, "tools"))
    os.makedirs(os.path.join(repo, "tests"))
    os.makedirs(os.path.join(repo, "src"))
    os.makedirs(os.path.join(repo, "docs"))
    for archivo in ("tools/verificar.sh", "tools/publicar.sh", "tools/roblox_min.yml", "rokit.toml"):
        shutil.copy(os.path.join(RAIZ, archivo), os.path.join(repo, archivo))
    with open(os.path.join(repo, "tools/globalTypes.d.luau"), "w") as f:
        f.write("-- stub\n")
    with open(os.path.join(repo, "default.project.json"), "w") as f:
        f.write("{}\n")
    with open(os.path.join(repo, "src/a.luau"), "w") as f:
        f.write("return nil\n")
    with open(os.path.join(repo, "docs/x.md"), "w") as f:
        f.write("x\n")
    with open(os.path.join(repo, "tools/estado.sh"), "w") as f:
        f.write('#!/usr/bin/env bash\nexit "${STUB_ESTADO_RC:-0}"\n')
    os.chmod(os.path.join(repo, "tools/estado.sh"), 0o755)
    for ruta, (var, salida) in SCRIPTS.items():
        with open(os.path.join(repo, ruta), "w") as f:
            f.write(STUB_SCRIPT.format(var=var, salida=salida))
    bin_dir = os.path.join(base, "bin")
    os.makedirs(bin_dir)
    for nombre, (var, version, salida, extra) in HERRAMIENTAS.items():
        ruta = os.path.join(bin_dir, nombre)
        with open(ruta, "w") as f:
            f.write(STUB_HERRAMIENTA.format(nombre=nombre, var=var, version=version, salida=salida, extra=extra))
        os.chmod(ruta, 0o755)
    os.makedirs(os.path.join(base, "home"))
    git(repo, "init", "-q", "-b", "fase-4-economia")
    git(repo, "add", "-A")
    git(repo, "commit", "-q", "-m", "inicial")
    return repo, bin_dir


def git(repo, *args):
    return subprocess.run(
        ["git", "-c", "user.name=t", "-c", "user.email=t@t", *args],
        cwd=repo,
        capture_output=True,
        text=True,
        check=True,
    ).stdout


def entorno(base, bin_dir, extra):
    # PATH sin las herramientas reales: solo los stubs, python, git y lo básico.
    python_dir = os.path.dirname(shutil.which("python3"))
    git_dir = os.path.dirname(shutil.which("git"))
    env = {
        "PATH": os.pathsep.join([bin_dir, python_dir, git_dir, "/usr/local/bin", "/usr/bin", "/bin"]),
        "HOME": os.path.join(base, "home"),
        "GIT_AUTHOR_NAME": "t",
        "GIT_AUTHOR_EMAIL": "t@t",
        "GIT_COMMITTER_NAME": "t",
        "GIT_COMMITTER_EMAIL": "t@t",
    }
    env.update(extra)
    return env


def correr(repo, env, args=()):
    r = subprocess.run(
        ["bash", os.path.join(repo, "tools/verificar.sh"), *args],
        cwd=repo,
        env=env,
        capture_output=True,
        text=True,
        timeout=60,
    )
    return r.returncode, r.stdout + r.stderr


# (nombre, variables, argumentos, código esperado, texto que tiene que aparecer, herramienta que se borra)
CASOS = [
    ("todo bien", {}, (), 0, "RESULTADO: APROBADO", None),
    ("stylua --check falla sin imprimir nada", {"STUB_STYLUA_RC": "1"}, (), 1, "FALLIDO", None),
    ("stylua con archivos sin formato", {"STUB_STYLUA_RC": "1", "STUB_STYLUA_OUT": "Diff in src/a.luau\\n"}, (), 1, "FALLIDO", None),
    ("luau-lsp con errores de tipo", {"STUB_LSP_RC": "1", "STUB_LSP_OUT": "src/a.luau(1,1): TypeError: x\\n"}, (), 1, "problemas de tipo", None),
    ("luau-lsp termina mal sin salida", {"STUB_LSP_RC": "2"}, (), 1, "sin informar problemas", None),
    ("luau-lsp imprime errores con código 0", {"STUB_LSP_OUT": "src/a.luau(1,1): TypeError: x\\n"}, (), 1, "problemas de tipo", None),
    ("selene con hallazgos", {"STUB_SELENE_RC": "1", "STUB_SELENE_OUT": "Results:\\n2 errors\\n0 warnings\\n0 parse errors\\n"}, (), 1, "2 problema", None),
    ("selene código 1 con resumen en 0", {"STUB_SELENE_RC": "1"}, (), 1, "aunque el resumen dice 0", None),
    ("selene sin resumen", {"STUB_SELENE_OUT": "panic\\n"}, (), 1, "sin resumen", None),
    ("selene sin red usa la mínima", {"STUB_SELENE_SIN_RED": "1"}, (), 0, "biblioteca MÍNIMA", None),
    ("sin red y --exigir-api-completa", {"STUB_SELENE_SIN_RED": "1"}, ("--exigir-api-completa",), 3, "INCOMPLETO", None),
    ("reglas estáticas fallan", {"STUB_ESTATICAS_RC": "1", "STUB_ESTATICAS_OUT": "RESULTADO_ESTATICAS reglas=13 fallas=2\\n"}, (), 1, "FALLIDO", None),
    ("reglas estáticas: código 1 y resumen en 0", {"STUB_ESTATICAS_RC": "1"}, (), 1, "FALLIDO", None),
    ("reglas estáticas: código 0 sin resumen", {"STUB_ESTATICAS_OUT": "ok\\n"}, (), 1, "FALLIDO", None),
    ("reglas estáticas: cero reglas", {"STUB_ESTATICAS_OUT": "RESULTADO_ESTATICAS reglas=0 fallas=0\\n"}, (), 1, "FALLIDO", None),
    ("autoprueba de reglas falla", {"STUB_AUTOEST_RC": "1"}, (), 1, "autoprueba de las reglas", None),
    ("autoprueba del verificador falla", {"STUB_AUTOVER_RC": "1"}, (), 1, "autoprueba del verificador", None),
    ("autoprueba del verificador con cero casos", {"STUB_AUTOVER_OUT": "RESULTADO_AUTOPRUEBA_VERIFICADOR casos=0 fallas=0\\n"}, (), 1, "autoprueba del verificador", None),
    # «10 fallas» contiene el texto «0 fallas»: el verificador viejo lo daba por bueno.
    ("10 fallas no es 0 fallas", {"STUB_RUN_RC": "1", "STUB_RUN_OUT": "10 pruebas, 10 fallas\\nRESULTADO_PRUEBAS archivos=2 pruebas=10 fallas=10 vacios=0\\n"}, (), 1, "FALLIDO", None),
    ("pruebas: dice 0 fallas pero termina con error", {"STUB_RUN_RC": "1"}, (), 1, "FALLIDO", None),
    ("pruebas: código 0 sin resumen", {"STUB_RUN_OUT": "0 fallas\\n"}, (), 1, "sin resumen legible", None),
    ("pruebas: ninguna prueba corrió", {"STUB_RUN_OUT": "RESULTADO_PRUEBAS archivos=0 pruebas=0 fallas=0 vacios=0\\n"}, (), 1, "FALLIDO", None),
    ("pruebas: un archivo sin pruebas", {"STUB_RUN_OUT": "RESULTADO_PRUEBAS archivos=2 pruebas=10 fallas=0 vacios=1\\n"}, (), 1, "FALLIDO", None),
    ("matriz.py falla", {"STUB_MATRIZ_RC": "1"}, (), 1, "matriz.py", None),
    ("inventario.py falla", {"STUB_INVENTARIO_RC": "1"}, (), 1, "inventario.py", None),
    ("estado.sh falla", {"STUB_ESTADO_RC": "1"}, (), 1, "estado.sh", None),
    ("rojo falla: cae al generador propio", {"STUB_ROJO_RC": "1"}, (), 0, "APROBADO", None),
    ("falta stylua", {}, (), 3, "INCOMPLETO", "stylua"),
    ("falta luau-lsp", {}, (), 3, "INCOMPLETO", "luau-lsp"),
    ("falta selene", {}, (), 3, "INCOMPLETO", "selene"),
    ("falta luau", {}, (), 3, "INCOMPLETO", "luau"),
    ("--rapido no es aprobado", {}, ("--rapido",), 3, "INCOMPLETO", None),
    ("stylua de otra versión", {"STUB_STYLUA_VERSION": "2.5.0"}, (), 3, "rokit.toml fija 2.6.0", None),
    ("selene de otra versión", {"STUB_SELENE_VERSION": "0.30.0"}, (), 3, "INCOMPLETO", None),
    ("luau-lsp de otra versión", {"STUB_LSP_VERSION": "1.60.0"}, (), 3, "INCOMPLETO", None),
    ("rojo de otra versión", {"STUB_ROJO_VERSION": "7.4.0"}, (), 3, "INCOMPLETO", None),
    ("falla gana a incompleto", {"STUB_STYLUA_RC": "1"}, ("--rapido",), 1, "FALLIDO", None),
]


def casos_publicar(base, bin_dir):
    """publicar.sh: solo commitea y empuja con APROBADO."""
    fallas = []
    for rc, debe in ((1, False), (3, False), (7, False), (0, True)):
        d = tempfile.mkdtemp(dir=base)
        remoto = os.path.join(d, "remoto.git")
        subprocess.run(["git", "init", "-q", "--bare", "-b", "fase-4-economia", remoto], check=True)
        repo = os.path.join(d, "clon")
        os.makedirs(os.path.join(repo, "tools"))
        shutil.copy(os.path.join(RAIZ, "tools/publicar.sh"), os.path.join(repo, "tools/publicar.sh"))
        with open(os.path.join(repo, "tools/verificar.sh"), "w") as f:
            f.write(f"#!/usr/bin/env bash\nexit {rc}\n")
        os.chmod(os.path.join(repo, "tools/verificar.sh"), 0o755)
        git(repo, "init", "-q", "-b", "fase-4-economia")
        git(repo, "add", "-A")
        git(repo, "commit", "-q", "-m", "inicial")
        git(repo, "remote", "add", "origin", remoto)
        git(repo, "push", "-q", "origin", "fase-4-economia")
        with open(os.path.join(repo, "nuevo.txt"), "w") as f:
            f.write("x\n")
        antes = git(repo, "rev-parse", "HEAD").strip()
        r = subprocess.run(
            ["bash", "tools/publicar.sh", "-m", "prueba"],
            cwd=repo,
            env=entorno(base, bin_dir, {}),
            capture_output=True,
            text=True,
            timeout=60,
        )
        despues = git(repo, "rev-parse", "HEAD").strip()
        remoto_head = subprocess.run(
            ["git", "--git-dir", remoto, "rev-parse", "fase-4-economia"], capture_output=True, text=True
        ).stdout.strip()
        commiteo = despues != antes
        empujo = remoto_head == despues and commiteo
        if debe and not (commiteo and empujo and r.returncode == 0):
            fallas.append(f"publicar con APROBADO tendría que commitear y empujar: {r.stdout}{r.stderr}")
        if not debe and (commiteo or r.returncode == 0):
            fallas.append(f"publicar con verificación {rc} no tendría que commitear ni salir con 0")
    # Remoto adelantado: no se pisa.
    d = tempfile.mkdtemp(dir=base)
    remoto = os.path.join(d, "remoto.git")
    subprocess.run(["git", "init", "-q", "--bare", "-b", "fase-4-economia", remoto], check=True)
    repo = os.path.join(d, "clon")
    os.makedirs(os.path.join(repo, "tools"))
    shutil.copy(os.path.join(RAIZ, "tools/publicar.sh"), os.path.join(repo, "tools/publicar.sh"))
    with open(os.path.join(repo, "tools/verificar.sh"), "w") as f:
        f.write("#!/usr/bin/env bash\nexit 0\n")
    os.chmod(os.path.join(repo, "tools/verificar.sh"), 0o755)
    git(repo, "init", "-q", "-b", "fase-4-economia")
    git(repo, "add", "-A")
    git(repo, "commit", "-q", "-m", "inicial")
    git(repo, "remote", "add", "origin", remoto)
    git(repo, "push", "-q", "origin", "fase-4-economia")
    otro = os.path.join(d, "otro")
    subprocess.run(["git", "clone", "-q", "-b", "fase-4-economia", remoto, otro], check=True)
    with open(os.path.join(otro, "ajeno.txt"), "w") as f:
        f.write("y\n")
    git(otro, "add", "-A")
    git(otro, "commit", "-q", "-m", "ajeno")
    git(otro, "push", "-q", "origin", "fase-4-economia")
    with open(os.path.join(repo, "nuevo.txt"), "w") as f:
        f.write("x\n")
    antes = git(repo, "rev-parse", "HEAD").strip()
    r = subprocess.run(
        ["bash", "tools/publicar.sh", "-m", "prueba"],
        cwd=repo,
        env=entorno(base, bin_dir, {}),
        capture_output=True,
        text=True,
        timeout=60,
    )
    if git(repo, "rev-parse", "HEAD").strip() != antes or r.returncode == 0:
        fallas.append("publicar con el remoto adelantado no tendría que commitear")
    return 5, fallas


def main():
    fallas = []
    base = tempfile.mkdtemp(prefix="autoprueba-verificar-")
    try:
        repo, bin_dir = preparar(base)
        for nombre, variables, args, esperado, texto, borrar in CASOS:
            movida = None
            if borrar:
                movida = os.path.join(base, borrar + ".apartado")
                shutil.move(os.path.join(bin_dir, borrar), movida)
            try:
                rc, salida = correr(repo, entorno(base, bin_dir, variables), args)
            finally:
                if movida:
                    shutil.move(movida, os.path.join(bin_dir, borrar))
            if rc != esperado or texto not in salida:
                fallas.append(f"{nombre}: código {rc} (esperado {esperado}), ¿'{texto}'? {texto in salida}")
            else:
                print(f"ok {nombre}")
        n_pub, fallas_pub = casos_publicar(base, bin_dir)
        fallas += fallas_pub
        total = len(CASOS) + n_pub
    finally:
        shutil.rmtree(base, ignore_errors=True)
    for f in fallas:
        print(f"✗ {f}")
    print(f"RESULTADO_AUTOPRUEBA_VERIFICADOR casos={total} fallas={len(fallas)}")
    return 1 if fallas else 0


if __name__ == "__main__":
    sys.exit(main())
