#!/usr/bin/env python3
"""Pruebas de las reglas 7 a 13 de estaticas.py, sobre texto inventado.

Una regla estática que nunca se probó contra un caso que debería fallar no es
una regla: es una función que devuelve una lista vacía. Esto la ejercita con
documentos sintéticos, en los dos sentidos.

Las tres reglas se probaron además mutando el repo real, para verificar que el
cableado encuentra el error y no solo la función pura: un id inexistente en un
documento, la cotización del Cambista sin registrar, y el MemoryStore de
mazmorras sin sufijo. Las tres fallaron como debían.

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

# ------------------------------------------ regla 8: cotizaciones completas
CONFIG_SERVICIOS = """
Servicios = {
	{ Id = "Reparar", Accion = "RepararTodo", Cotiza = true },
	{ Id = "Gratis", Accion = "Saludar" },
}
"""
if e.revisar_cotizaciones(CONFIG_SERVICIOS, {"RepararTodo"}):
    fallas.append("un servicio con su cotización registrada no debería quejarse")

q = e.revisar_cotizaciones(CONFIG_SERVICIOS, set())
if not any("Reparar" in x and "RepararTodo" in x for x in q):
    fallas.append(f"una cotización que falta tendría que ser rechazada: {q}")
if len(q) != 1:
    fallas.append(f"solo el servicio que cotiza debería quejarse, hubo {len(q)}: {q}")

# El caso del Cambista: los servicios los arma una función, no son literales.
CONFIG_ARMADO = """
local function servicioCambio(id: string, lote: number): Servicio
	return {
		Id = id,
		Accion = "CambiarHonor",
		Cotiza = true,
		Lote = lote,
	}
end
"""
if not e.revisar_cotizaciones(CONFIG_ARMADO, set()):
    fallas.append("un servicio armado por una función también tiene que revisarse")
if e.revisar_cotizaciones(CONFIG_ARMADO, {"CambiarHonor"}):
    fallas.append("un servicio armado por una función, con su cotización, no debería quejarse")

sin_accion = e.revisar_cotizaciones('{ Id = "Roto", Cotiza = true }', {"Lo", "Que", "Sea"})
if not any("no dice qué acción" in x for x in sin_accion):
    fallas.append(f"un Cotiza = true sin acción tendría que ser rechazado: {sin_accion}")

# ---------------------------------- regla 9: almacenes conscientes de Studio
# Las cuatro formas que usa el proyecto de verdad.
BIEN = {
    # El condicional escrito en la propia llamada (EditorPiedra, ParcelaManager).
    "a.luau": 'DataStoreService:GetDataStore("Cosas" .. (if RunService:IsStudio() then "_Studio" else ""))',
    # El condicional en la constante, no en la llamada (AdminManager). Es la
    # forma que me hizo dar un falso hallazgo cuando lo revisé a mano.
    "b.luau": """local NOMBRE_STORE = if RunService:IsStudio() then "Baneos_Studio" else "Baneos"
DataStoreService:GetDataStore(NOMBRE_STORE)""",
    # Un sufijo aparte, interpolado en el nombre (HermandadManager).
    "c.luau": """local SUFIJO = if RunService:IsStudio() then "_Studio" else ""
MemoryStoreService:GetSortedMap(`{CFG.Indice}{SUFIJO}_{gid}`)""",
    # El perfil del jugador, que entra por ProfileStore (DataManager).
    "d.luau": """local nombre = GameConfig.Datos.NombreStore .. (if RunService:IsStudio() then "_Studio" else "")
ProfileStore.New(nombre, PLANTILLA)""",
}
q = e.revisar_almacenes(BIEN)
if q:
    fallas.append(f"las cuatro formas que usa el proyecto deberían pasar: {q}")

MAL = {
    "x.luau": 'DataStoreService:GetDataStore("Perfiles")',
    "y.luau": "MemoryStoreService:GetHashMap(CFG.NombreMemoria)",
    # Una constante que no mira a IsStudio no alcanza: hay que seguirla.
    "z.luau": """local NOMBRE = CFG.Store
DataStoreService:GetDataStore(NOMBRE)""",
}
q = e.revisar_almacenes(MAL)
if len(q) != 3:
    fallas.append(f"los tres almacenes sin sufijo tendrían que ser rechazados, hubo {len(q)}: {q}")
if not any("x.luau:1" in x for x in q):
    fallas.append(f"tendría que informar archivo y línea: {q}")

# El código de terceros no se revisa: quien lo usa pasa el nombre ya resuelto.
if e.revisar_almacenes({"src/ServerScriptService/Packages/ProfileStore.luau": 'GetDataStore("____PS")'}):
    fallas.append("el código de Packages/ no debería revisarse")

# ---------------------------------- regla 10: especiales registrados
CFG_ESPECIALES = """
local Habilidades = {
	{ Numero = 1, Id = "Lista", Especial = "Hecha" },
	{ Numero = 2, Id = "Falta", Especial = "SinEscribir" },
	{ Numero = 3, Id = "Espera", Especial = "TampocoEscrita" },
}
local PENDIENTES: { [string]: string } = {
	Espera = "hito 4",
}
"""
q = e.revisar_especiales({"X.luau": CFG_ESPECIALES}, {"Hecha"})
if len(q) != 1 or "Falta" not in q[0]:
    fallas.append(f"solo la disponible sin especial registrado tendría que fallar: {q}")
if e.revisar_especiales({"X.luau": CFG_ESPECIALES}, {"Hecha", "SinEscribir"}):
    fallas.append("con todo registrado no tendría que quejarse")
if e.pendientes_de(CFG_ESPECIALES) != {"Espera"}:
    fallas.append(f"no leyó bien la tabla PENDIENTES (la anotación de tipo tiene llaves): {e.pendientes_de(CFG_ESPECIALES)}")

# ---------------------------------- regla 11: estado del Asesino
CFG_ESTADO = """
	{ Numero = 1, Id = "Uno" },
	{ Numero = 2, Id = "Dos" },
local PENDIENTES: { [string]: string } = {
	Dos = "hito 3",
}
"""
def doc_estado(uno: str, dos: str) -> str:
    return (
        "<!-- estado-asesino:inicio -->\n| N.º | Id | Estado | Nota |\n| --- | --- | --- | --- |\n"
        f"| 1 | `Uno` | {uno} | x |\n| 2 | `Dos` | {dos} | x |\n<!-- estado-asesino:fin -->"
    )

if e.revisar_estado_asesino(CFG_ESTADO, doc_estado("Implementado sin verificar", "Pendiente")):
    fallas.append("un estado coherente no tendría que quejarse")
q = e.revisar_estado_asesino(CFG_ESTADO, doc_estado("Implementado sin verificar", "Probado"))
if not any("todavía la rechaza" in x for x in q):
    fallas.append(f"declarar probada una pendiente tendría que fallar: {q}")
q = e.revisar_estado_asesino(CFG_ESTADO, doc_estado("Pendiente", "Pendiente"))
if not any("ya la deja usar" in x for x in q):
    fallas.append(f"dejar como pendiente una disponible tendría que fallar: {q}")
q = e.revisar_estado_asesino(CFG_ESTADO, "sin marcas")
if not q:
    fallas.append("un documento sin la tabla tendría que fallar")

# ---------------------------------- regla 12: contratos
CONTRATOS_PRUEBA = [
    ("A.luau", "M.Abrir", ["Cobrar", "Confirmar"], ["Instance.new"], "orden"),
]
BIEN = "function M.Abrir()\n\tCobrar()\n\tConfirmar()\nend\n"
if e.revisar_contratos({"A.luau": BIEN}, CONTRATOS_PRUEBA):
    fallas.append("un contrato cumplido no tendría que quejarse")
q = e.revisar_contratos({"A.luau": "function M.Abrir()\n\tConfirmar()\n\tCobrar()\nend\n"}, CONTRATOS_PRUEBA)
if not any("fuera de orden" in x for x in q):
    fallas.append(f"el orden dado vuelta tendría que fallar: {q}")
q = e.revisar_contratos({"A.luau": "function M.Abrir()\n\tCobrar()\n\tConfirmar()\n\tInstance.new('Part')\nend\n"}, CONTRATOS_PRUEBA)
if not any("no puede contener" in x for x in q):
    fallas.append(f"lo prohibido tendría que fallar: {q}")
q = e.revisar_contratos({"A.luau": "-- Cobrar()\nfunction M.Abrir()\n\tConfirmar()\nend\n"}, CONTRATOS_PRUEBA)
if not q:
    fallas.append("un comentario no cumple un contrato")
q = e.revisar_contratos({"A.luau": "function M.Otra()\nend\n"}, CONTRATOS_PRUEBA)
if not any("no encontré" in x for x in q):
    fallas.append(f"una función que no existe tendría que fallar: {q}")
q = e.revisar_contratos({}, CONTRATOS_PRUEBA)
if not any("no existe" in x for x in q):
    fallas.append(f"un archivo que no existe tendría que fallar: {q}")
# El cuerpo termina en el `end` de su sangría, no en el primero que aparece.
cuerpo = e.cuerpo_funcion("function M.Abrir()\n\tif x then\n\t\tCobrar()\n\tend\n\tConfirmar()\nend\nfunction N()\nend\n", "M.Abrir")
if not cuerpo or "Confirmar" not in cuerpo or "function N" in cuerpo:
    fallas.append(f"cuerpo_funcion cortó mal: {cuerpo!r}")

# ---------------------------------- regla 13: acciones de clase y L3
CONF = 'X.PorClase = {\n\tAsesino = {\n\t\t{ Id = "Sigilo" },\n\t\t{ Id = "Desarmar" },\n\t},\n}\n'
SERV_BIEN = ['AccionesClase.Registrar("Asesino", "Sigilo", f)\nAccionesClase.Registrar("Asesino", "Desarmar", g)']
if e.revisar_acciones(CONF, SERV_BIEN, {"AccionesRadialUI.client.luau": "Enum.KeyCode.ButtonL3"}):
    fallas.append("acciones registradas y L3 en su dueño no tendrían que fallar")
q = e.revisar_acciones(CONF, ['AccionesClase.Registrar("Asesino", "Sigilo", f)'], {})
if not any("Asesino/Desarmar" in x for x in q):
    fallas.append(f"una acción sin manejador tendría que fallar: {q}")
q = e.revisar_acciones(CONF, ['-- AccionesClase.Registrar("Asesino", "Desarmar", g)\nAccionesClase.Registrar("Asesino", "Sigilo", f)'], {})
if not any("Asesino/Desarmar" in x for x in q):
    fallas.append("un registro comentado no cuenta")
q = e.revisar_acciones(CONF, SERV_BIEN, {"MonturaChatUI.client.luau": "Enum.KeyCode.G, Enum.KeyCode.ButtonL3"})
if not any("ButtonL3" in x for x in q):
    fallas.append(f"otro script con L3 tendría que fallar (regresión de la montura): {q}")
if e.revisar_acciones(CONF, SERV_BIEN, {"MonturaChatUI.client.luau": "-- ButtonL3 lo maneja el radial"}):
    fallas.append("una mención en un comentario no enlaza L3")
if not e.revisar_acciones("X = {}", SERV_BIEN, {}):
    fallas.append("una config sin acciones tendría que fallar")

# ----------------------------------------------------------------- resultado
if fallas:
    print(f"✗ autoprueba de las reglas 7 a 13: {len(fallas)} problemas")
    for f in fallas:
        print(f"    {f}")
    sys.exit(1)
print("ok autoprueba de las reglas 7 a 13 (52 chequeos)")
sys.exit(0)
