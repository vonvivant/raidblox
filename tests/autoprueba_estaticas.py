#!/usr/bin/env python3
"""Pruebas de la regla 7 de estaticas.py, sobre texto inventado.

Una regla estática que nunca se probó contra un caso que debería fallar no es
una regla: es una función que devuelve una lista vacía. Esto la ejercita con
documentos sintéticos, en los dos sentidos.

El caso que más importa es `herrero_no_es_un_nodo`. El chequeo 7a mira si el
token existe en algún lugar del código, y `Herrero` existe: es un arquetipo de
NPC. Un documento que lo cite como nodo de recolección pasaría limpio por 7a y
le diría a una persona que ponga un atributo que el juego va a rechazar. Ese es
el error que 7b existe para encontrar, y la razón de que valga su complejidad.

Corre con: python3 tests/autoprueba_estaticas.py
"""

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import estaticas as e  # noqa: E402  (depende del sys.path de arriba)

NODOS = {"VetaHierro", "VetaPlata", "HierbaSanadora"}
ZONAS = {"Bosque", "CapitalRoja"}
TABLAS: dict[str, set[str] | None] = {
    "ProfesionesConfig.Nodos": NODOS,
    "ZoneConfig.Zonas": ZONAS,
    "GameConfig.Datos.VersionEsquema": None,  # un número, no una tabla
}
# Lo que "el código menciona": incluye Herrero (un arquetipo) a propósito.
# `Nodo` y `Destino` son nombres de atributo que en el repo real sí están en
# el código; van acá para que el fixture se parezca a la realidad.
SIMBOLOS = NODOS | ZONAS | {"Herrero", "NpcManager", "Humanoid", "Model", "Nodo", "Destino"}
REGISTRO = {"ArbolRoble": "el id inexistente que encontró T-011"}

fallas: list[str] = []


def caso(nombre: str, docs: dict[str, str], espero: int, en_el_mensaje: str = "") -> None:
    """Corre la regla y verifica cuántas quejas da y qué dicen."""
    salida = e.revisar_identificadores(docs, SIMBOLOS, TABLAS, {})
    if len(salida) != espero:
        fallas.append(f"{nombre}: esperaba {espero} quejas y hubo {len(salida)}: {salida}")
        return
    if en_el_mensaje and not any(en_el_mensaje in q for q in salida):
        fallas.append(f"{nombre}: ninguna queja menciona {en_el_mensaje!r}: {salida}")


# ---------------------------------------------------------------- positivos
caso(
    "un nodo válido como ejemplo pasa",
    {"d.md": "El atributo `Nodo` sale de `ProfesionesConfig.Nodos`, p. ej. `VetaHierro`."},
    0,
)
caso(
    "varios ejemplos encadenados pasan",
    {"d.md": "Claves de `ProfesionesConfig.Nodos`, p. ej. `VetaHierro`, `VetaPlata` o `HierbaSanadora`."},
    0,
)
caso(
    "los nombres técnicos en mayúsculas no son identificadores",
    {"d.md": "El nombre técnico `NODE_VETA_HIERRO_001`, el marcador `SPAWN` y el `TRIGGER`."},
    0,
)
caso(
    "una clase de Roblox o un módulo del proyecto pasan",
    {"d.md": "Un `Model` con `Humanoid` que `NpcManager` adopta."},
    0,
)
caso(
    # `Herrero` existe en el código pero no sería clave de esa ruta: si 7b
    # se metiera donde no sabe, acá se quejaría.
    "una ruta de config que no es una tabla se saltea sin chistar",
    {"d.md": "Mirá `GameConfig.Datos.VersionEsquema`, p. ej. `Herrero`."},
    0,
)
caso(
    "un atributo nombrado antes del ejemplo no se confunde con el valor",
    {"d.md": "| `Destino` (string): la zona en `ZoneConfig.Zonas`, p. ej. `Bosque` |"},
    0,
)

# ---------------------------------------------------------------- negativos
caso(
    "ArbolRoble sin registrar: lo agarran los dos chequeos",
    {"d.md": "El atributo `Nodo` sale de `ProfesionesConfig.Nodos`, p. ej. `ArbolRoble`."},
    2,
    "no es una clave de esa tabla",
)
caso(
    "un identificador inventado en prosa, sin tabla nombrada, lo agarra 7a",
    {"d.md": "Poné el nodo `ArbolRoble` en el árbol."},
    1,
    "no existe en src/",
)
caso(
    "herrero_no_es_un_nodo: existe en el código pero no en esa tabla",
    {"d.md": "El atributo `Nodo` sale de `ProfesionesConfig.Nodos`, p. ej. `Herrero`."},
    1,
    "no es una clave de esa tabla",
)
caso(
    "una zona inventada en un contrato (el bug real de contratos-visuales)",
    {"d.md": "`Destino`: el id de la zona en `ZoneConfig.Zonas`, p. ej. `BosqueSusurrante`."},
    2,
    "ZoneConfig.Zonas",
)
caso(
    "el número de línea que informa es el de verdad",
    {"d.md": "linea uno\nlinea dos\nel nodo `ArbolRoble` acá."},
    1,
    "d.md:3",
)

# --------------------------------------------- el registro apaga las quejas
if e.revisar_identificadores(
    {"d.md": "El nodo `ArbolRoble` no existe, y por eso lo nombramos."}, SIMBOLOS, TABLAS, REGISTRO
):
    fallas.append("un token registrado con motivo debería dejar de quejarse")

# ------------------------------------------------- el registro se valida solo
_, quejas = e.leer_registro_ids("[planificados]\nUnModulo = porque sí\n")
if quejas:
    fallas.append(f"un registro bien formado no debería quejarse: {quejas}")

_, quejas = e.leer_registro_ids("[planificados]\nUnModulo =\n")
if not any("no tiene motivo" in q for q in quejas):
    fallas.append("un token sin motivo tendría que ser rechazado")

_, quejas = e.leer_registro_ids("[inventada]\nUnModulo = x\n")
if not any("sección desconocida" in q for q in quejas):
    fallas.append("una sección desconocida tendría que ser rechazada")

_, quejas = e.leer_registro_ids("UnModulo = x\n")
if not any("fuera de toda sección" in q for q in quejas):
    fallas.append("un token fuera de sección tendría que ser rechazado")

# ------------------------------------------- el lector de tablas de Luau
CONFIG_FALSA = """
local Config = {}
Config.Nodos = {  -- asignación por campo, como diez configs del repo
\tVetaHierro = {
\t\tNombre = "Veta de Hierro", -- un comentario con { llave suelta
\t\tProfesion = "Mineria",
\t},
\tVetaPlata = {
\t\tNombre = "Veta } con llave en la cadena",
\t},
}
return Config
"""
claves = e.claves_de_ruta(CONFIG_FALSA, ["Nodos"])
if claves != {"VetaHierro", "VetaPlata"}:
    fallas.append(f"las llaves en comentarios y cadenas rompieron el lector: {claves}")

anidada = e.claves_de_ruta("local C = {\n\tA = {\n\t\tB = {\n\t\t\tHoja = 1,\n\t\t},\n\t},\n}", ["A", "B"])
if anidada != {"Hoja"}:
    fallas.append(f"no supo bajar por una ruta anidada: {anidada}")

if e.claves_de_ruta("local C = {}", ["NoExiste"]) is not None:
    fallas.append("una tabla que no existe tendría que dar None, no un conjunto vacío")

# ----------------------------------------------------------------- resultado
if fallas:
    print(f"✗ autoprueba de la regla 7: {len(fallas)} problemas")
    for f in fallas:
        print(f"    {f}")
    sys.exit(1)
print("ok autoprueba de la regla 7 (22 casos)")
sys.exit(0)
