#!/usr/bin/env python3
"""Pruebas de las reglas 7 a 12 de estaticas.py, sobre texto inventado.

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

# Arquero: `Ref` entre Numero e Id, y hitos con letra ("hito B").
CFG_ARQ = """
	{ Numero = 1, Ref = "ARCHER_001", Id = "Uno", Especial = "Disparo" },
	{ Numero = 2, Ref = "ARCHER_002", Id = "Dos" },
local PENDIENTES: { [string]: string } = {
	Dos = "hito C",
}
"""
def doc_arq(uno: str, dos: str) -> str:
    return doc_estado(uno, dos).replace("estado-asesino", "estado-arquero")

if e.revisar_estado_arquero(CFG_ARQ, doc_arq("Implementado sin verificar", "Pendiente")):
    fallas.append("arquero: un estado coherente no tendría que quejarse")
q = e.revisar_estado_arquero(CFG_ARQ, doc_arq("Implementado sin verificar", "Probado"))
if not any("todavía la rechaza" in x for x in q):
    fallas.append(f"arquero: un 'hito C' tendría que contar como pendiente: {q}")
q = e.revisar_estado_arquero(CFG_ARQ, doc_arq("Implementado sin verificar", "Pendiente").replace("`Dos`", "`Tres`"))
if not any("Dos" in x for x in q):
    fallas.append(f"arquero: con Ref intercalado tendría que encontrar el id Dos: {q}")
if e.pendientes_de(CFG_ARQ) != {"Dos"}:
    fallas.append(f"arquero: pendientes_de no lee 'hito C': {e.pendientes_de(CFG_ARQ)}")

# Bardo: catálogo armado con funciones (`buff(1, "Id", …)`), 30 exactas.
CFG_BARDO = "\n".join(
    f'\tbuff({i}, "H{i}", "Nombre", 1, "Comun", "Desc", 10),' for i in range(1, 31)
) + '\nlocal PENDIENTES: { [string]: string } = {\n\tH2 = "hito C",\n}\n'


def doc_bardo(estado2: str) -> str:
    filas = "\n".join(
        f"| {i} | `H{i}` | {estado2 if i == 2 else 'Implementado sin verificar'} | x |" for i in range(1, 31)
    )
    return f"<!-- estado-bardo:inicio -->\n{filas}\n<!-- estado-bardo:fin -->"


if e.revisar_estado_bardo(CFG_BARDO, doc_bardo("Pendiente")):
    fallas.append("bardo: un estado coherente no tendría que quejarse")
q = e.revisar_estado_bardo(CFG_BARDO, doc_bardo("Probado"))
if not any("H2" in x and "todavía la rechaza" in x for x in q):
    fallas.append(f"bardo: H2 pendiente documentada como Probado tendría que fallar: {q}")
q = e.revisar_estado_bardo(CFG_BARDO.replace('buff(30, "H30"', "-- quitada"), doc_bardo("Pendiente"))
if not any("30 habilidades" in x for x in q):
    fallas.append(f"bardo: un catálogo de 29 tendría que fallar: {q}")

# Regla 18: sin posturas del Bardo.
CFG = 'agregar({ Id = "X", Ficha = { Handler = "ME_Zona" } })'
MGR = 'CombatManager.RegistrarEspecial("ME_Zona", {})'
if e.revisar_mago_elemental({"src/MagoElementalConfig.luau": CFG, "src/MagoElementalManager.luau": MGR}):
    fallas.append("mago: manejador registrado tendría que pasar")
if not e.revisar_mago_elemental({"src/MagoElementalConfig.luau": CFG, "src/MagoElementalManager.luau": ""}):
    fallas.append("mago: manejador sin registrar tendría que fallar")
if not e.revisar_mago_elemental({"src/ServerScriptService/Combate/X.luau": 'local e = player:GetAttribute("ElementoActivo")'}):
    fallas.append("mago: el servidor leyendo ElementoActivo tendría que fallar")
if not e.revisar_mago_elemental({"src/ServerScriptService/Otro.luau": 'player:SetAttribute("ElementoActivo", "FIRE")'}):
    fallas.append("mago: otro escribiendo ElementoActivo tendría que fallar")
if e.revisar_mago_elemental({"src/ServerScriptService/Systems/TemplosElementales.luau": 'player:SetAttribute("ElementoActivo", e)'}):
    fallas.append("mago: TemplosElementales sí puede publicar ElementoActivo")
if not e.revisar_mago_elemental({"src/ServerScriptService/Otro.luau": "datos.MagoElemental = { Elemento = 'FIRE' }"}):
    fallas.append("mago: escribir el perfil fuera de DataManager tendría que fallar")
if e.revisar_mago_elemental({"src/StarterPlayer/X.client.luau": 'local e = jugador:GetAttribute("ElementoActivo")'}):
    fallas.append("mago: el cliente sí puede leer ElementoActivo para dibujar")
if not e.revisar_mago_elemental({"src/ReplicatedStorage/Modules/NetworkBridge.luau": "\tCambiarElemento = { Tipo = \"Event\" },"}):
    fallas.append("mago: un remote para cambiar el elemento tendría que fallar")
# Regla 22: una sola autoridad de carga (sobre el código real + una mutación).
_BASE = {a.relative_to(e.RAIZ).as_posix(): a.read_text(encoding="utf-8") for a in (e.RAIZ / "src").rglob("*.luau")}
def _con(extra=None, **reemplazos):
    copia = dict(_BASE)
    for fin, (viejo, nuevo) in reemplazos.items():
        clave = next(r for r in copia if r.endswith(fin.replace("__", "/").replace("_dot_", ".")))
        assert viejo in copia[clave], (fin, viejo)
        copia[clave] = copia[clave].replace(viejo, nuevo, 1)
    for r, txt in (extra or {}).items():
        copia[r] = txt
    return copia
if e.revisar_reaparicion(_BASE):
    fallas.append("reaparición: el código real solo tendría que pasar")
if not e.revisar_reaparicion(_con({"src/ServerScriptService/Systems/Otro.luau": "task.spawn(player.LoadCharacterAsync, player)"})):
    fallas.append("reaparición: otro sistema cargando personajes tendría que fallar")
if not e.revisar_reaparicion(_con({"src/ServerScriptService/Systems/Otro.luau": "p:LoadCharacter()"})):
    fallas.append("reaparición: LoadCharacter suelto tendría que fallar")
if not e.revisar_reaparicion(_con({"src/ServerScriptService/Systems/Otro.luau": "Players.CharacterAutoLoads = true"})):
    fallas.append("reaparición: prender CharacterAutoLoads tendría que fallar")
if not e.revisar_reaparicion(_con(**{"Main_dot_server_dot_luau": ("Resurrecciones.Emergencia()", "")})):
    fallas.append("reaparición: Main sin emergencia tendría que fallar")
_main = next(r for r in _BASE if r.endswith("Main.server.luau"))
_tarde = dict(_BASE)
_tarde[_main] = _BASE[_main].replace("Players.CharacterAutoLoads = false", "", 1) + "\nPlayers.CharacterAutoLoads = false\n"
if not e.revisar_reaparicion(_tarde):
    fallas.append("reaparición: apagarlo tarde tendría que fallar")
if not e.revisar_reaparicion(_con(**{"Combate__Resurrecciones_dot_luau": ('OnInvoke("Reaparecer", function(player: Player): any', 'OnInvoke("Reaparecer", function(player: Player, x: unknown): any')})):
    fallas.append("reaparición: Reaparecer con argumentos tendría que fallar")
_cd = dict(_BASE)
_k = next(r for r in _cd if r.endswith("Modules/CoordinadorVida.luau"))
_cd[_k] += "\nlocal x = c.Cooldowns"
if not e.revisar_reaparicion(_cd):
    fallas.append("reaparición: el coordinador tocando recargas tendría que fallar")
if e.revisar_reaparicion(_con({"src/ServerScriptService/Systems/Otro.luau": "-- antes: player:LoadCharacterAsync()"})):
    fallas.append("reaparición: un comentario no cuenta")

# Regla 22 (orden del 15/12): contratos del ciclo de vida sobre los archivos reales.
import pathlib as _pl
_REAL = {a.relative_to(e.RAIZ).as_posix(): a.read_text(encoding="utf-8") for a in (e.RAIZ / "src").rglob("*.luau")}
if e.revisar_reaparicion(_REAL):
    fallas.append("reaparición: el código real tendría que pasar")

def _quitar(ruta_fin, viejo, nuevo=""):
    copia = dict(_REAL)
    clave = next(r for r in copia if r.endswith(ruta_fin))
    assert viejo in copia[clave], (ruta_fin, viejo)
    copia[clave] = copia[clave].replace(viejo, nuevo, 1)
    return copia

_casos = [
    ("Modules/CoordinadorVida.luau", "if self:FisicaPendiente(jugador) or self.Reconciliando[jugador] then", "if false then", "carga física encima de otra"),
    ("Modules/CoordinadorVida.luau", "if self.Fisicas[jugador] == inv then", "if true then", "soltar la física ajena"),
    ("Modules/CoordinadorVida.luau", "if f and f.Pendiente then", "if false then", "arrancar con la física pendiente"),
    ("Modules/ReglasVida.luau", "if not ch.HumanoidVivo then", "if false then", "confirmar con el Humanoid muerto"),
    ("Modules/ReglasVida.luau", "or c.DeathId ~= op.DeathId", "", "ignorar el DeathId"),
    ("Modules/ReglasResurreccion.luau", "\tif c.Estado == \"Consumida\" then\n\t\treturn\n\tend\n\tc.Estado = \"Invalida\"", "\tc.Estado = \"Invalida\"", "invalidar una consumida"),
    ("Combate/Resurrecciones.luau", "if activo or degradado then", "if degradado then", "emergencia con el coordinador activo"),
    ("Combate/Resurrecciones.luau", "SeleccionEspectador.ValidarObjetivo(objetivo, espectables(player))", "SeleccionEspectador.ValidarObjetivo(objetivo, {objetivo :: any})", "espectar a cualquiera"),
    ("Combate/Resurrecciones.luau", "Resurrecciones.PosicionSeguraParaReaparecer(caida.Posicion, co, caida.Instancia)", "CFrame.new(caida.Posicion)", "volver sin validar el lugar"),
    ("Modules/ReglasPosicion.luau", "cfg.MaterialesMortales", "{}", "ignorar materiales mortales"),
    ("MazmorraManager.luau", "and not Resurrecciones.Reviviendo(player)", "", "la mazmorra mueve a un revivido"),
    ("MuerteUI.client.luau", "personaje:WaitForChild(\"Humanoid\", 10)\n\trestaurarCamara()", "personaje:WaitForChild(\"Humanoid\", 10)", "no restaurar la cámara"),
    ("Combate/ChatarreroManager.luau", "Resurrecciones.Candidatas(", "GrupoManager.MiembrosDe(c.Player) or Resurrecciones.Candidatas(", "el Chatarrero exige Party"),
    # Orden del 15/12 18:31: reservas, incidentes y simulador.
    ("Modules/ReglasVida.luau", "\tif not ReglasVida.PuedeReservar(v, caida, ahora) then\n\t\treturn false\n\tend\n", "", "reservar después del vencimiento"),
    ("Modules/ReglasVida.luau", "v.Vence + math.max(0, cfg.EsperaReservaMax))", "v.Vence + 999)", "completar fuera del margen"),
    ("Modules/ReglasVida.luau", "and v.Revivible and v.Caida == caida and v.Carga == nil and ahora < v.Vence", "and v.Revivible and v.Caida == caida and v.Carga == nil and ahora < v.Vence + cfg.EsperaReservaMax", "ampliar Resucitable con la espera"),
    ("Combate/Resurrecciones.luau", "ReglasVida.Reservar(v, caida, token, ejecutor, ahora(), ttl, CFG.MaxReservas)", "ReglasResurreccion.Reservar(caida, token, ejecutor, ahora(), ttl, CFG.MaxReservas)", "reservar sin la regla de la ventana"),
    ("Modules/CoordinadorVida.luau", "if not incidente.Afectadas[f.Id] then", "if true then", "contar la invocación en cada pulso"),
    ("Modules/CoordinadorVida.luau", "\t\tself.Incidente = nil\n", "\n", "no cerrar el incidente"),
    ("Modules/CoordinadorVida.luau", "if calma == nil or t - calma < self.Cfg.EstabilidadIncidente then", "if calma == nil then", "cerrar el incidente sin estabilidad"),
    ("Modules/CoordinadorVida.luau", "and (incidente.CalmaDesde == nil or incidente.Afectadas[f.Id] == true)", "and true", "proteger en la observación a cargas ajenas al episodio"),
    ("Pruebas/SimuladorCargas.luau", "\t\tif not self.Ctx.EsStudio() then\n\t\t\treturn real(jugador)\n\t\tend\n", "", "simular fuera de Studio"),
    ("Pruebas/SimuladorCargas.luau", "\tif not self.Ctx.EsStudio() then\n\t\treturn false, \"SoloStudio\"\n\tend\n", "", "programar fuera de Studio"),
    ("Combate/Resurrecciones.luau", "\t\treturn RunService:IsStudio()\n\tend,\n\tAhora = ahora,", "\t\treturn true\n\tend,\n\tAhora = ahora,", "el simulador sin mirar Studio"),
    ("Systems/DebugStudio.luau", "\tif not RunService:IsStudio() then\n\t\treturn\n\tend\n\tlocal bindable", "\tlocal bindable", "comandos de prueba fuera de Studio"),
    # Orden del 15/12 19:37: mazmorras.
    ("MazmorraManager.luau", "\tResurrecciones.DerrotaDeInstancia(jugadoresDe(inst), claveMecanismos(inst))\n", "\n", "derrota sin anular las resurrecciones"),
    ("MazmorraManager.luau", "\tResurrecciones.CaidaTotal(jugadoresDe(inst))", "\tfor _, p in jugadoresDe(inst) do\n\t\tResurrecciones.Acortar(p, 5)\n\tend", "caída total sin cancelar reservas imposibles"),
    ("Combate/Resurrecciones.luau", "\t\tand CombatManager.InstanciaDe(co) == caida.Instancia\n", "\n", "reanimador fuera de la instancia como si pudiera terminar"),
    ("Combate/Resurrecciones.luau", "\t\tlocal a = coord:AnularResurreccion(player, instancia, CFG.Rapida)\n", "\t\tlocal a = coord:AnularResurreccion(player, instancia, CFG.Rapida)\n\t\tcoord:Forzar(player)\n", "derrota que lanza otra carga"),
]
for _ruta, _viejo, _nuevo, _que in _casos:
    if not e.revisar_reaparicion(_quitar(_ruta, _viejo, _nuevo)):
        fallas.append(f"reaparición: {_que} tendría que fallar")
_pub = dict(_REAL)
_pub["src/ServerScriptService/Systems/Otro.luau"] = 'player:SetAttribute("VidaEstado", "Caido")'
if not e.revisar_reaparicion(_pub):
    fallas.append("reaparición: estado de muerte en atributos públicos tendría que fallar")
_cli = dict(_REAL)
_cli["src/StarterPlayer/StarterPlayerScripts/X.client.luau"] = "local SimuladorCargas = nil"
if not e.revisar_reaparicion(_cli):
    fallas.append("reaparición: el simulador usado fuera de Resurrecciones/DebugStudio tendría que fallar")
_res = dict(_REAL)
_res["src/ServerScriptService/Systems/Otro.luau"] = "ReglasResurreccion.Reservar(c, t, e, 0, 5, 3)"
if not e.revisar_reaparicion(_res):
    fallas.append("reaparición: una reserva por fuera de ReglasVida.Reservar tendría que fallar")
_rem = _quitar("Pruebas/SimuladorCargas.luau", "local SimuladorCargas = {}", "local SimuladorCargas = {}\nlocal r = Instance.new(\"RemoteEvent\")")
if not e.revisar_reaparicion(_rem):
    fallas.append("reaparición: un remote en el simulador tendría que fallar")
_tiempo = dict(_REAL)
_k = next(r for r in _tiempo if r.endswith("Modules/CoordinadorVida.luau"))
_tiempo[_k] += "\nlocal techo = Cfg.TimeoutCarga * 2"
if not e.revisar_reaparicion(_tiempo):
    fallas.append("reaparición: un techo por tiempo tendría que fallar")

# Regla 21: matriz del banco del servidor (una fila por SkillId).
_cfg = "".join(f'Id = "PALADIN_{i:03d}",' for i in range(1, 31))
_banco = "".join(f'caso("{i:03d} x"' for i in range(1, 31))
if e.revisar_matriz_paladin(_cfg, _banco):
    fallas.append("paladín: matriz completa tendría que pasar")
if not e.revisar_matriz_paladin(_cfg, _banco.replace('caso("013 x"', "")):
    fallas.append("paladín: una habilidad sin caso en el banco tendría que fallar")
if not e.revisar_matriz_paladin(_cfg.replace('Id = "PALADIN_030",', ""), _banco):
    fallas.append("paladín: un catálogo de 29 tendría que fallar")
# Regla 21: Paladín.
PCFG = '{ Id = "PALADIN_001", Handler = "PA_Guardia" },'
PMGR = 'R("PA_Guardia", {})'
PB = {"src/ReplicatedStorage/Configs/PaladinConfig.luau": PCFG, "src/ServerScriptService/Systems/Combate/PaladinManager.luau": PMGR}
if e.revisar_paladin(PB):
    fallas.append("paladín: manejador registrado tendría que pasar")
if not e.revisar_paladin({**PB, "src/ServerScriptService/Systems/Combate/PaladinManager.luau": 'R("PA_Otro", {})'}):
    fallas.append("paladín: manejador sin registrar tendría que fallar")
if not e.revisar_paladin({**PB, "src/ReplicatedStorage/Configs/PaladinConfig.luau": PCFG + '\nEfectos = { { Tipo = "Danio", Base = 10 } }'}):
    fallas.append("paladín: un efecto de daño tendría que fallar")
if not e.revisar_paladin({**PB, "src/ServerScriptService/Otro.luau": 'if player:GetAttribute("FeCargas") >= 2 then end'}):
    fallas.append("paladín: el servidor decidiendo con FeCargas tendría que fallar")
if not e.revisar_paladin({**PB, "src/ServerScriptService/Otro.luau": 'player:SetAttribute("FeCargas", 5)'}):
    fallas.append("paladín: otro publicando FeCargas tendría que fallar")
if e.revisar_paladin({**PB, "src/StarterPlayer/P.client.luau": 'local n = jugador:GetAttribute("FeCargas")'}):
    fallas.append("paladín: el cliente sí puede leer FeCargas para dibujar")
if not e.revisar_paladin({**PB, "src/ReplicatedStorage/Modules/NetworkBridge.luau": "\tFijarFe = { Tipo = \"Event\" },"}):
    fallas.append("paladín: un remote de Fe tendría que fallar")
if e.revisar_composicion_bardo({"src/BardoBufonManager.luau": "-- antes había AfinidadClase\nlocal a = 1"}):
    fallas.append("composición: un comentario no es código")
if not e.revisar_composicion_bardo({"src/BardoBufonConfig.luau": "local AfinidadClase = {}"}):
    fallas.append("composición: la afinidad por clase tendría que fallar")
if not e.revisar_composicion_bardo({"src/BardoBufonManager.luau": 'return "Nadie de tu Party cerca tiene afinidad mágica."'}):
    fallas.append("composición: el mensaje de afinidad tendría que fallar")
if not e.revisar_composicion_bardo({"src/BardoBufonManager.luau": 'avisar(p, "Necesitás un mago en el grupo")'}):
    fallas.append("composición: «necesitás un mago» tendría que fallar")
if e.revisar_composicion_bardo({"src/SummonerManager.luau": "local HYBRID = 1"}):
    fallas.append("composición: solo mira los archivos del Bardo")
if e.revisar_sin_posturas({"src/x.luau": "-- antes había SONG y DANCE\nlocal a = 1"}):
    fallas.append("sin posturas: un comentario no tendría que fallar")
if not e.revisar_sin_posturas({"src/x.luau": 'local p = "SONG"'}):
    fallas.append("sin posturas: SONG en código tendría que fallar")
if not e.revisar_sin_posturas({"src/UI.client.luau": 'Fire("AccionClase", "CambiarPostura")'}):
    fallas.append("sin posturas: CambiarPostura fuera del manager tendría que fallar")
if e.revisar_sin_posturas({"src/Combate/BardoBufonManager.luau": 'Registrar("BardoBufon", "CambiarPostura", f)'}):
    fallas.append("sin posturas: el descarte en el manager está permitido")
if not e.revisar_sin_posturas({"src/Combate/BardoBufonManager.luau": 'p:SetAttribute("PosturaBardo", "SONG")'}):
    fallas.append("sin posturas: el atributo PosturaBardo no vuelve, ni en el manager")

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
# Frases con cadenas: se exige la cadena real, en orden.
LITERAL = [("A.luau", "M.Pedir", ['pedir("X", a)', "listo()"], [], "literal")]
if e.revisar_contratos({"A.luau": 'function M.Pedir()\n\tpedir("X", a)\n\tlisto()\nend\n'}, LITERAL):
    fallas.append("contratos: una frase con cadena correcta tendría que pasar")
if not e.revisar_contratos({"A.luau": 'function M.Pedir()\n\tpedir("Y", a)\n\tlisto()\nend\n'}, LITERAL):
    fallas.append("contratos: una cadena distinta tendría que fallar")
if not e.revisar_contratos({"A.luau": 'function M.Pedir()\n\t-- pedir("X", a)\n\tpedir("Y", a)\n\tlisto()\nend\n'}, LITERAL):
    fallas.append("contratos: la cadena en un comentario no cuenta")
if not e.revisar_contratos({"A.luau": 'function M.Pedir()\n\tlisto()\n\tpedir("X", a)\nend\n'}, LITERAL):
    fallas.append("contratos: el orden se respeta también con cadenas")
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

# ---------------------------------- regla 23: sin Violeta
if not e.revisar_sin_violeta({"src/BandoManager.luau": 'if b == "Violeta" then'}):
    fallas.append("sin Violeta: una comparación contra Violeta tendría que fallar")
if not e.revisar_sin_violeta({"src/X.luau": "-- un violeta no tiene rivales"}):
    fallas.append("sin Violeta: también en comentarios")
if e.revisar_sin_violeta({"src/ServerScriptService/Systems/MigracionesDatos.luau": 'datos.Faccion = "Violeta"'}):
    fallas.append("sin Violeta: el registro histórico de migraciones está permitido")
if e.revisar_sin_violeta({"src/MinimapaUI.client.luau": "--   amarillo), portales (violeta)."}):
    fallas.append("sin Violeta: el color de los portales no es la facción")
if e.revisar_sin_violeta({"src/TiendaUI.client.luau": "local VIOLETA = Color3.fromRGB(140, 90, 220)"}):
    fallas.append("sin Violeta: la constante de color premium de la tienda no es la facción")

# ---------------------------------- regla 24: equipos de facción
GUERRA_BIEN = (
    "local function ponerEnEquipo(player, estado)\n\tFaccionesManager.Reclamar(player, \"Guerra\")\n\tplayer.Team = estado.Team\nend\n"
    "local function sacarDeEquipo(player)\n\tFaccionesManager.Soltar(player)\nend\n"
)
if e.revisar_equipos({"src/Guerra/ArchitectWarManager.luau": GUERRA_BIEN}):
    fallas.append("equipos: la Guerra que reclama y suelta tendría que pasar")
if not e.revisar_equipos({"src/Guerra/ArchitectWarManager.luau": GUERRA_BIEN + "local function x(p)\n\tp.Team = nil\nend\n"}):
    fallas.append("equipos: `.Team = nil` tendría que fallar, aun en la Guerra")
if not e.revisar_equipos({"src/ArenaManager.luau": "p.Team = equipo"}):
    fallas.append("equipos: asignar Team fuera de los dueños tendría que fallar")
if e.revisar_equipos({"src/X.luau": "if p.Team == otro.Team then end"}):
    fallas.append("equipos: comparar no es asignar")
if not e.revisar_equipos({"src/Guerra/ArchitectWarManager.luau": GUERRA_BIEN.replace("FaccionesManager.Soltar(player)", "player.Neutral = true")}):
    fallas.append("equipos: sacarDeEquipo sin Soltar tendría que fallar")
if not e.revisar_equipos({"src/Guerra/ArchitectWarManager.luau": GUERRA_BIEN.replace("\tFaccionesManager.Reclamar(player, \"Guerra\")\n\tplayer.Team = estado.Team", "\tplayer.Team = estado.Team\n\tFaccionesManager.Reclamar(player, \"Guerra\")")}):
    fallas.append("equipos: reclamar después de asignar tendría que fallar")

# ---------------------------------- regla 25: Geómetra
GCFG = "".join(f'{{ Id = "GEOMETER_{i:03d}", Handler = "GE_Anclaje" }},' for i in range(1, 31))
GMGR = 'R("GE_Anclaje", {})\nlocal d = DataManager.GetData(p)\n'
GBANCO = "".join(f'caso("{i:03d} x"' for i in range(1, 31))
GB = {"src/ReplicatedStorage/Configs/GeometraConfig.luau": GCFG, "src/ServerScriptService/Systems/Combate/GeometraManager.luau": GMGR}
GM_RUTA = "src/ServerScriptService/Systems/Combate/GeometraManager.luau"
if e.revisar_geometra(GB, GBANCO):
    fallas.append("geómetra: el caso bueno tendría que pasar")
if not e.revisar_geometra({**GB, GM_RUTA: 'R("GE_Otro", {})'}, GBANCO):
    fallas.append("geómetra: un manejador sin registrar tendría que fallar")
for malo in (
    "player:LoadCharacterAsync()",
    "c.Humanoid.Health = 0",
    "hum:TakeDamage(10)",
    "store:SetAsync(k, nodos)",
    "DataManager.SetData(p, plano)",
):
    if not e.revisar_geometra({**GB, GM_RUTA: GMGR + malo}, GBANCO):
        fallas.append(f"geómetra: «{malo}» tendría que fallar")
if e.revisar_geometra({**GB, GM_RUTA: GMGR + "if c.Humanoid.Health == 0 then end -- LoadCharacterAsync no"}, GBANCO):
    fallas.append("geómetra: comparar la vida (o un comentario) no es fijarla")
if not e.revisar_geometra(GB, GBANCO.replace('caso("027 x"', "")):
    fallas.append("geómetra: una habilidad sin caso en la matriz tendría que fallar")

# ---------------------------------- regla 26: ventanas
VM = 'local Banda = { Base = 50, Tope = 89 }\nInvoke("GuardarVentana", a)\nInvoke("GuardarVentana", "*Restablecer*")\n'
VB = {
    "src/ReplicatedStorage/Modules/VentanaManager.luau": VM,
    "src/ServerScriptService/Systems/DataManager.luau": "ReglasVentanas.Escribir(x)",
    "src/a.luau": 'UIKit.Ventana(gui, "Mochila", tam, { Id = "Inventario" })\nUIKit.Gui("MuerteUI", 95)',
    "src/b.luau": 'VentanaManager.Registrar(marco, { Id = "MapaMundo" })\nUIKit.Gui("GanzuaUI", 94)\nUIKit.Gui("ArrastreTarjetasUI", 96)',
}
if e.revisar_ventanas(VB):
    fallas.append(f"ventanas: el caso bueno tendría que pasar: {e.revisar_ventanas(VB)}")
for clave, malo, motivo in (
    ("src/c.luau", 'UIKit.Ventana(gui, "Otra", tam, { Id = "Inventario" })', "id repetido"),
    ("src/c.luau", 'UIKit.Ventana(gui, "Otra", tam, { Id = "con espacio" })', "id inválido"),
    ("src/ReplicatedStorage/Modules/VentanaManager.luau", VM + 'Invoke("GuardarVentana", b)', "guardado por fuera del limitador"),
    ("src/ServerScriptService/Systems/DataManager.luau", "perfil.Data.Ajustes.Ventanas = valor", "escritura sin validar"),
    ("src/a.luau", 'UIKit.Gui("MuerteUI", 60)', "muerte dentro de la banda"),
):
    if not e.revisar_ventanas({**VB, clave: malo}):
        fallas.append(f"ventanas: {motivo} tendría que fallar")

# ----------------------------------------------------------------- resultado
if fallas:
    print(f"✗ autoprueba de las reglas 7 a 12: {len(fallas)} problemas")
    for f in fallas:
        print(f"    {f}")
    sys.exit(1)
print("ok autoprueba de las reglas 7 a 12")
sys.exit(0)
